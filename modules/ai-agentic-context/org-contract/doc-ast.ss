;;; -*- Gerbil -*-
;;; SPDX-FileCopyrightText: 2026 tao3k team and Contributors
;;; SPDX-License-Identifier: Apache-2.0 AND LGPL-2.1-or-later

;;; Pure Single-Pass O(N) Org Native-Event AST & Document Context Kernel
;;; (`modules/ai-agentic-context/org-contract/doc-ast.ss`).
;;;
;;; Shared by BOTH base `org-contract/inline-rules.ss` (converged inline
;;; `#+BEGIN_SRC scheme :org-contract` POO evaluation) AND optional
;;; `(ai-agentic-context +document)` (`features/document/func.ss`), preserving
;;; strict Yuanxu INV-6 feature isolation with zero duplication.
;;;
;;; Invariant: ZERO filesystem I/O, ZERO regex, ZERO `eval`, ZERO
;;; `:orgize/.../org-elements/*` or `:orgize/.../org-contract/*` imports.

(import (only-in :clan/poo/object .ref .slot? object? object<-alist)
        (only-in :std/list/list filter find)
        (only-in :std/string/misc string-trim)
        (only-in :orgize/languages/org/modules/org-parser/event-runtime
                 parse-org-native-events))

(export parse-org-native-events
        utf8-slice-bytes
        org-native-events->context-indices
        org-doc-context-basic
        org-doc-records-basic
        org-doc-root-basic
        org-doc-children-basic
        org-doc-descendants-basic
        org-doc-field-basic
        org-doc-record-text-basic
        org-doc-root-property-basic
        org-doc-keyword-values-basic
        org-doc-diagnostic-basic
        org-doc-rule-basic
        org-doc-rule-value?)

(def (utf8-slice-bytes (bytes : :u8vector) (start : :fixnum) (end : :fixnum)) => :string
  (let ((n (u8vector-length bytes)))
    (if (and (>= start 0) (>= end start) (<= end n))
      (utf8->string (subu8vector bytes start end))
      "")))

(def (org-native-tag->kind tag)
  (case tag
    ((OrgFile) "org-data")
    ((OrgSection) "headline")
    ((OrgPropertyDrawer) "property-drawer")
    ((OrgNodeProperty) "node-property")
    ((OrgKeyword) "keyword")
    ((OrgLink) "link")
    ((OrgSourceBlock) "src-block")
    ((OrgExampleBlock) "example-block")
    ((OrgExportBlock) "export-block")
    ((OrgVerseBlock) "verse-block")
    ((OrgQuoteBlock) "quote-block")
    ((OrgCenterBlock) "center-block")
    ((OrgCommentBlock) "comment-block")
    ((OrgSpecialBlock) "special-block")
    ((OrgTable) "table")
    ((OrgDrawer) "drawer")
    ((OrgPlainList) "plain-list")
    ((OrgListItem) "item")
    ((OrgParagraph) "paragraph")
    (else #f)))

(def (strip-todo-shortcut-local (tok : :string)) => :string
  (let ((len (string-length tok)))
    (let loop ((i 0))
      (cond
        ((fx>= i len) tok)
        ((char=? (string-ref tok i) #\() (substring tok 0 i))
        (else (loop (fx+ i 1)))))))

(def (parse-todo-kw-local (raw : :string))
  (let* ((tokens (filter (lambda (s) (not (string-empty? s))) (string-split raw #\space)))
         (bar-tail (member "|" tokens)))
    (cond
      ((null? tokens) (values '() '()))
      (bar-tail
       (let loop ((rest tokens) (todos '()))
         (if (equal? (car rest) "|")
           (values (reverse todos)
                   (filter (lambda (w) (not (string-empty? w)))
                           (map strip-todo-shortcut-local (cdr rest))))
           (let ((w (strip-todo-shortcut-local (car rest))))
             (loop (cdr rest) (if (string-empty? w) todos (cons w todos)))))))
      (else
       (let* ((cleaned (filter (lambda (w) (not (string-empty? w)))
                               (map strip-todo-shortcut-local tokens)))
              (rev (reverse cleaned)))
         (if (null? rev)
           (values '() '())
           (values (reverse (cdr rev)) (list (car rev)))))))))

(def (first-token-local (s : :string)) => :string
  (let* ((trimmed (string-trim s))
         (len (string-length trimmed)))
    (let loop ((i 0))
      (cond
        ((fx>= i len) trimmed)
        ((char-whitespace? (string-ref trimmed i)) (substring trimmed 0 i))
        (else (loop (fx+ i 1)))))))

(def (link-protocol-local (path : :string))
  (let ((len (string-length path)))
    (let loop ((i 0))
      (cond
        ((fx>= i len) #f)
        ((char=? (string-ref path i) #\:)
         (and (fx> i 0) (substring path 0 i)))
        ((or (char=? (string-ref path i) #\/) (char-whitespace? (string-ref path i))) #f)
        (else (loop (fx+ i 1)))))))

(def (join-body-spans-local (bytes : :u8vector) (spans : :list)) => :string
  (if (null? spans)
    ""
    (string-join (map (lambda (sp) (utf8-slice-bytes bytes (car sp) (cdr sp))) spans) "")))

;; Single-pass O(N) AST & index construction directly from Orgize's native
;; `(start <Tag>)` / `(token <Tok> start end)` / `(finish)` event stream.
(def (org-native-events->context-indices (bytes : :u8vector) (events : :list))
  (let ((byte-len (u8vector-length bytes))
        (children-index (make-hash-table-eqv))
        (root-props (make-hash-table))
        (kw-index (make-hash-table))
        (todo-tbl (make-hash-table))
        (done-tbl (make-hash-table))
        (has-custom-todo? #f)
        (records-acc '())
        (headlines-acc '())
        (links-acc '())
        (root-rec #f)
        (root-id #f)
        (next-id 0)
        (stack '()))
    (hash-put! todo-tbl "TODO" #t)
    (hash-put! done-tbl "DONE" #t)
    ;; Frame layout: #(tag kind id parent-id start end fields extra)
    ;; For OrgSourceBlock: extra = #(header-keys-rev body-spans-rev)
    (def (update-span! frame s e)
      (let ((cur-s (vector-ref frame 4))
            (cur-e (vector-ref frame 5)))
        (when (or (not cur-s) (< s cur-s))
          (vector-set! frame 4 s))
        (when (or (not cur-e) (> e cur-e))
          (vector-set! frame 5 e))))
    (def (add-field! frame k v)
      (vector-set! frame 6 (cons (cons k v) (vector-ref frame 6))))
    (def (find-enclosing-tag tag)
      (let loop ((st stack))
        (cond
          ((null? st) #f)
          ((eq? (vector-ref (car st) 0) tag) (car st))
          (else (loop (cdr st))))))
    (for-each
     (lambda (ev)
       (when (pair? ev)
         (let ((op (car ev)))
           (cond
             ((eq? op 'start)
              (let* ((tag (cadr ev))
                     (kind (org-native-tag->kind tag))
                     (enclosing-id (if (pair? stack) (vector-ref (car stack) 2) #f)))
                (if kind
                  (let ((rid next-id)
                        (extra (if (eq? tag 'OrgSourceBlock) (vector '() '()) #f)))
                    (set! next-id (+ next-id 1))
                    (when (eq? tag 'OrgFile)
                      (set! root-id rid))
                    (set! stack (cons (vector tag kind rid enclosing-id #f #f '() extra) stack)))
                  (set! stack (cons (vector tag #f enclosing-id enclosing-id #f #f '() #f) stack)))))
             ((eq? op 'token)
              (when (pair? stack)
                (let* ((tok (cadr ev))
                       (s (caddr ev))
                       (e (cadddr ev))
                       (top (car stack)))
                  (update-span! top s e)
                  (case tok
                    ((PropertyKey)
                     (let ((np (find-enclosing-tag 'OrgNodeProperty)))
                       (when np (add-field! np "key" (string-trim (utf8-slice-bytes bytes s e))))))
                    ((PropertyValue)
                     (let ((np (find-enclosing-tag 'OrgNodeProperty)))
                       (when np (add-field! np "value" (string-trim (utf8-slice-bytes bytes s e))))))
                    ((KeywordKey)
                     (let ((kw (find-enclosing-tag 'OrgKeyword)))
                       (when kw (add-field! kw "key" (string-trim (utf8-slice-bytes bytes s e))))))
                    ((HeadlineLine)
                     (let ((hl (find-enclosing-tag 'OrgHeadline))
                           (sec (find-enclosing-tag 'OrgSection)))
                       (when hl (vector-set! hl 7 e))
                       (when sec (add-field! sec "level" (- e s)))))
                    ((LinkTarget)
                     (let ((lk (find-enclosing-tag 'OrgLink)))
                       (when lk
                         (let* ((p (string-trim (utf8-slice-bytes bytes s e)))
                                (proto (link-protocol-local p)))
                           (add-field! lk "path" p)
                           (when proto
                             (add-field! lk "protocol" proto))))))
                    ((SourceLanguage)
                     (let ((sb (find-enclosing-tag 'OrgSourceBlock)))
                       (when sb (add-field! sb "language" (string-trim (utf8-slice-bytes bytes s e))))))
                    ((SourceHeaderKey)
                     (let ((sb (find-enclosing-tag 'OrgSourceBlock)))
                       (when (and sb (vector? (vector-ref sb 7)))
                         (let ((ex (vector-ref sb 7)))
                           (vector-set! ex 0 (cons (string-trim (utf8-slice-bytes bytes s e))
                                                   (vector-ref ex 0)))))))
                    ((ListCheckboxValue)
                     (let ((it (find-enclosing-tag 'OrgListItem)))
                       (when it
                         (let ((raw (utf8-slice-bytes bytes s e)))
                           (when (and (string? raw) (not (string-empty? raw)))
                             (add-field! it "checkbox" (string-append "[" raw "]")))))))
                    ((ExportBackend)
                     (let ((eb (find-enclosing-tag 'OrgExportBlock)))
                       (when eb (add-field! eb "backend" (string-trim (utf8-slice-bytes bytes s e))))))
                    ((SpecialBlockName)
                     (let ((sp (find-enclosing-tag 'OrgSpecialBlock)))
                       (when sp (add-field! sp "type" (string-trim (utf8-slice-bytes bytes s e))))))
                    ((DrawerName)
                     (let ((dr (find-enclosing-tag 'OrgDrawer)))
                       (when dr (add-field! dr "name" (string-trim (utf8-slice-bytes bytes s e))))))))))
             ((eq? op 'finish)
              (when (pair? stack)
                (let* ((f (car stack))
                       (rest (cdr stack))
                       (tag (vector-ref f 0))
                       (kind (vector-ref f 1))
                       (rid (vector-ref f 2))
                       (pid (vector-ref f 3))
                       (f-start (vector-ref f 4))
                       (f-end (vector-ref f 5))
                       (fields (vector-ref f 6))
                       (extra (vector-ref f 7)))
                  (set! stack rest)
                  (when (and (pair? rest) f-start f-end)
                    (update-span! (car rest) f-start f-end))
                  (cond
                    ((and (eq? tag 'OrgHeadline) (pair? rest)
                          (eq? (vector-ref (car rest) 0) 'OrgSection))
                     (let* ((sec (car rest))
                            (raw-title (if (and (fixnum? extra) (fixnum? f-end) (>= f-end extra))
                                         (string-trim (utf8-slice-bytes bytes extra f-end))
                                         ""))
                            (tok (first-token-local raw-title))
                            (todo-type (cond
                                         ((string-empty? tok) #f)
                                         ((hash-get todo-tbl tok) "todo")
                                         ((hash-get done-tbl tok) "done")
                                         (else #f)))
                            (clean-title (if todo-type
                                           (string-trim (substring raw-title (string-length tok)
                                                                   (string-length raw-title)))
                                           raw-title)))
                       (add-field! sec "title" clean-title)
                       (add-field! sec "source-title" raw-title)
                       (when todo-type
                         (add-field! sec "todo-keyword" tok)
                         (add-field! sec "todo-type" todo-type))))
                    ((and (eq? tag 'OrgKeywordRawValue) (pair? rest)
                          (eq? (vector-ref (car rest) 0) 'OrgKeyword))
                     (let ((val (if (and (fixnum? f-start) (fixnum? f-end))
                                  (string-trim (utf8-slice-bytes bytes f-start f-end))
                                  "")))
                       (add-field! (car rest) "value" val)))
                    ((and (eq? tag 'OrgBlockBodyLine) f-start f-end)
                     (let ((sb (let loop ((st rest))
                                 (cond ((null? st) #f)
                                       ((eq? (vector-ref (car st) 0) 'OrgSourceBlock) (car st))
                                       (else (loop (cdr st)))))))
                       (when (and sb (vector? (vector-ref sb 7)))
                         (let ((ex (vector-ref sb 7)))
                           (vector-set! ex 1 (cons (cons f-start f-end) (vector-ref ex 1))))))))
                  (when kind
                    (let* ((final-start (if (eq? tag 'OrgFile) 0 (or f-start 0)))
                           (final-end (if (eq? tag 'OrgFile) byte-len (or f-end 0)))
                           (final-fields
                            (cond
                              ((and (or (eq? tag 'OrgNodeProperty) (eq? tag 'OrgKeyword))
                                    (not (assoc "value" fields)))
                               (cons (cons "value" "") fields))
                              ((and (eq? tag 'OrgSourceBlock) (vector? extra))
                               (cons (cons "header-keys" (reverse (vector-ref extra 0)))
                                     (cons (cons "body" (join-body-spans-local bytes (reverse (vector-ref extra 1))))
                                           fields)))
                              (else fields)))
                           (rec (object<-alist
                                 (list (cons 'id rid)
                                       (cons 'parent pid)
                                       (cons 'kind kind)
                                       (cons 'start final-start)
                                       (cons 'end final-end)
                                       (cons 'fields final-fields)))))
                      (set! records-acc (cons rec records-acc))
                      (when (eq? tag 'OrgFile)
                        (set! root-rec rec))
                      (when pid
                        (hash-put! children-index pid
                                   (cons rec (or (hash-get children-index pid) '()))))
                      (cond
                        ((eq? tag 'OrgSection)
                         (set! headlines-acc (cons rec headlines-acc)))
                        ((eq? tag 'OrgLink)
                         (set! links-acc (cons rec links-acc)))
                        ((eq? tag 'OrgKeyword)
                         (let ((kw-p (assoc "key" final-fields))
                               (val-p (assoc "value" final-fields)))
                           (when (and kw-p val-p)
                             (let ((up (string-upcase (cdr kw-p)))
                                   (tv (cdr val-p)))
                               (hash-put! kw-index up (cons tv (or (hash-get kw-index up) '())))
                               (when (or (string=? up "TODO")
                                         (string=? up "SEQ_TODO")
                                         (string=? up "TYP_TODO"))
                                 (unless has-custom-todo?
                                   (set! has-custom-todo? #t)
                                   (set! todo-tbl (make-hash-table))
                                   (set! done-tbl (make-hash-table)))
                                 (let-values (((tws dws) (parse-todo-kw-local tv)))
                                   (for-each (lambda (w) (hash-put! todo-tbl w #t)) tws)
                                   (for-each (lambda (w) (hash-put! done-tbl w #t)) dws)))
                               (when (string=? up "PROPERTY")
                                 (let ((parts (filter (lambda (s) (not (string-empty? s)))
                                                      (string-split tv #\space))))
                                   (when (pair? parts)
                                     (let* ((pkey (string-upcase (car parts)))
                                            (klen (string-length (car parts)))
                                            (pval (if (> (string-length tv) klen)
                                                    (string-trim (substring tv klen (string-length tv)))
                                                    "")))
                                       (unless (hash-key? root-props pkey)
                                         (hash-put! root-props pkey pval))))))))))
                        ((eq? tag 'OrgNodeProperty)
                         (when (and root-id (pair? rest)
                                    (eq? (vector-ref (car rest) 0) 'OrgPropertyDrawer)
                                    (equal? (vector-ref (car rest) 3) root-id))
                           (let ((pk-p (assoc "key" final-fields))
                                 (pv-p (assoc "value" final-fields)))
                             (when (and pk-p pv-p)
                               (hash-put! root-props (string-upcase (cdr pk-p)) (cdr pv-p))))))))))))))))
     events)
    (hash-for-each
     (lambda (k v) (hash-put! children-index k (reverse v)))
     children-index)
    (hash-for-each
     (lambda (k v) (hash-put! kw-index k (reverse v)))
     kw-index)
    (values root-rec
            (reverse records-acc)
            (reverse headlines-acc)
            (reverse links-acc)
            children-index
            root-props
            kw-index)))

;; ---------------------------------------------------------------------------
;; Minimal Pure `context.org-doc-context.v1` & `context.org-doc-rule.v1` Kernel
;; ---------------------------------------------------------------------------

(def (doc-basename (rel-path : :string)) => :string
  (let ((parts (string-split rel-path #\/)))
    (if (null? parts) "" (car (reverse parts)))))

(def (org-doc-context-basic (rel-path : :string) (source-text : :string))
  (let* ((bytes (string->utf8 source-text))
         (parsed
          (with-catch
            (lambda (err)
              (cons 'parse-error
                    (with-output-to-string (lambda () (display-exception err (current-output-port))))))
            (lambda ()
              (cons 'ok (parse-org-native-events source-text))))))
    (if (eq? (car parsed) 'parse-error)
      (object<-alist
       (list (cons 'kind 'context.org-doc-context.v1)
             (cons 'rel-path rel-path)
             (cons 'basename (doc-basename rel-path))
             (cons 'repo-root "")
             (cons 'owner-repo 'unknown)
             (cons 'source-text source-text)
             (cons 'bytes bytes)
             (cons 'parse-error (cdr parsed))
             (cons 'graph #f)
             (cons 'root #f)
             (cons 'records '())
             (cons 'headlines '())
             (cons 'links '())
             (cons 'children-index (make-hash-table-eqv))
             (cons 'root-props (make-hash-table))
             (cons 'kw-index (make-hash-table))))
      (let-values (((root-rec records headlines links children-index root-props kw-index)
                    (org-native-events->context-indices bytes (cdr parsed))))
        (object<-alist
         (list (cons 'kind 'context.org-doc-context.v1)
               (cons 'rel-path rel-path)
               (cons 'basename (doc-basename rel-path))
               (cons 'repo-root "")
               (cons 'owner-repo 'unknown)
               (cons 'source-text source-text)
               (cons 'bytes bytes)
               (cons 'parse-error #f)
               (cons 'graph #f)
               (cons 'root root-rec)
               (cons 'records records)
               (cons 'headlines headlines)
               (cons 'links links)
               (cons 'children-index children-index)
               (cons 'root-props root-props)
               (cons 'kw-index kw-index)))))))

(def (org-doc-records-basic ctx) (.ref ctx 'records))

(def (org-doc-root-basic ctx)
  (if (.slot? ctx 'root)
    (.ref ctx 'root)
    (find (lambda (r) (equal? (.ref r 'kind) "org-data")) (.ref ctx 'records))))

(def (org-doc-children-basic ctx record)
  (or (hash-get (.ref ctx 'children-index) (.ref record 'id)) '()))

(def (org-doc-descendants-basic ctx record)
  (let ((root (org-doc-root-basic ctx)))
    (if (and root record (equal? (.ref record 'id) (.ref root 'id)))
      (let ((rid (.ref root 'id)))
        (filter (lambda (r) (not (equal? (.ref r 'id) rid))) (.ref ctx 'records)))
      (let loop ((stack (org-doc-children-basic ctx record)) (acc '()))
        (if (null? stack)
          (reverse acc)
          (let* ((head (car stack))
                 (kids (org-doc-children-basic ctx head)))
            (loop (if (null? kids)
                    (cdr stack)
                    (let push ((ks (reverse kids)) (s (cdr stack)))
                      (if (null? ks) s (push (cdr ks) (cons (car ks) s)))))
                  (cons head acc))))))))

(def (org-doc-field-basic record field-name)
  (let ((fields (and (object? record) (.slot? record 'fields) (.ref record 'fields))))
    (cond
      ((pair? fields)
       (let ((entry (assoc field-name fields)))
         (and entry (cdr entry))))
      ((hash-table? fields)
       (hash-get fields field-name))
      (else #f))))

(def (org-doc-record-text-basic ctx record)
  (let* ((bytes (or (.ref ctx 'bytes) (string->utf8 (.ref ctx 'source-text))))
         (start (.ref record 'start))
         (end (.ref record 'end))
         (n (u8vector-length bytes)))
    (if (and (exact-integer? start) (exact-integer? end) (<= 0 start end n))
      (utf8->string (subu8vector bytes start end))
      "")))

(def (org-doc-root-property-basic ctx (key : :string))
  (let* ((upper (string-upcase key))
         (root-props (and (.slot? ctx 'root-props) (.ref ctx 'root-props))))
    (and root-props (hash-get root-props upper))))

(def (org-doc-keyword-values-basic ctx (key : :string))
  (let ((kw-index (and (.slot? ctx 'kw-index) (.ref ctx 'kw-index))))
    (if kw-index
      (or (hash-get kw-index (string-upcase key)) '())
      '())))

(def (org-doc-diagnostic-basic (rule-id : :string)
                               (severity : :symbol)
                               (message : :string)
                               fix: (fix : :string := "")
                               path: (path : :string := "")
                               element-id: (element-id #f)
                               element-kind: (element-kind #f)
                               byte-start: (byte-start #f)
                               byte-end: (byte-end #f)
                               subject: (subject #f))
  (object<-alist
   (list (cons 'kind 'context.org-doc-diagnostic.v1)
         (cons 'rule-id rule-id)
         (cons 'severity severity)
         (cons 'message message)
         (cons 'fix fix)
         (cons 'path path)
         (cons 'element-id element-id)
         (cons 'element-kind element-kind)
         (cons 'byte-start byte-start)
         (cons 'byte-end byte-end)
         (cons 'subject subject))))

(def (org-doc-rule-basic (id : :string) (check-fn : :procedure))
  (object<-alist
   (list (cons 'kind 'context.org-doc-rule.v1)
         (cons 'id id)
         (cons '.check check-fn))))

(def (org-doc-rule-value? value) => :boolean
  (if (and (object? value)
           (.slot? value 'kind)
           (eq? (.ref value 'kind) 'context.org-doc-rule.v1)
           (.slot? value 'id)
           (string? (.ref value 'id))
           (.slot? value '.check)
           (procedure? (.ref value '.check)))
    #t #f))
