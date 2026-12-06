;;; -*- Gerbil -*-
;;; SPDX-FileCopyrightText: 2026 tao3k team and Contributors
;;; SPDX-License-Identifier: Apache-2.0 AND LGPL-2.1-or-later

;;; Boundary: canonical single-pass O(N) Org structural scanners built directly
;;; over Orgize's parser-owned native event stream (`parse-org-native-events`).
;;; Invariant: ZERO filesystem I/O, ZERO hand-written Org grammar parsing, ZERO
;;; `:orgize/.../org-elements/*` transitive bloat, ZERO O(N^2) containment scans.

(import (only-in :clan/poo/object object<-alist .ref)
        (only-in :std/list/list filter)
        (only-in :std/string/misc string-trim string-split)
        (only-in :orgize/languages/org/modules/org-parser/event-runtime
                 parse-org-native-events))

(export utf8-slice-bytes
        org-prop-ref
        org-prop-ref-ci
        org-validate-parse!
        org-scan-has-inline-contract?
        org-scan-property-entries
        org-property-objects-from-entries
        org-scan-contract-and-import-signals
        parse-todo-keyword-value
        headline-first-token
        find-stack-tag
        join-body-spans
        org-scan-headlines
        org-scan-special-block-spans
        org-scan-src-blocks
        org-scan-anchor-declaration
        org-scan-descendant-tree)

(def (utf8-slice-bytes (bytes : :u8vector) (start : :fixnum) (end : :fixnum)) => :string
  (let ((n (u8vector-length bytes)))
    (if (and (fx>= start 0) (fx>= end start) (fx<= end n))
      (utf8->string (subu8vector bytes start end))
      "")))

(def (org-prop-ref (props : :list) (key : :string))
  (let ((pair (assoc key props)))
    (and pair (cdr pair))))

(def (org-prop-ref-ci (props : :list) (key : :string))
  (let loop ((rest props))
    (cond
      ((null? rest) #f)
      ((string-ci=? (caar rest) key) (cdar rest))
      (else (loop (cdr rest))))))

(def (strip-todo-shortcut (tok : :string)) => :string
  (let ((len (string-length tok)))
    (let loop ((i 0))
      (cond
        ((fx>= i len) tok)
        ((char=? (string-ref tok i) #\() (substring tok 0 i))
        (else (loop (fx+ i 1)))))))

(def (split-ws-nonempty (s : :string)) => :list
  (let ((len (string-length s)))
    (let loop ((i 0) (start #f) (acc '()))
      (cond
        ((fx>= i len)
         (reverse (if start (cons (substring s start len) acc) acc)))
        ((char-whitespace? (string-ref s i))
         (loop (fx+ i 1) #f (if start (cons (substring s start i) acc) acc)))
        (else
         (loop (fx+ i 1) (or start i) acc))))))

;; Parse one `#+TODO:` / `#+SEQ_TODO:` / `#+TYP_TODO:` value into
;; `(values todo-words done-words)` following Orgize / Org-mode conventions.
(def (parse-todo-keyword-value (raw : :string))
  (let* ((tokens (split-ws-nonempty raw))
         (bar-tail (member "|" tokens)))
    (cond
      ((null? tokens) (values '() '()))
      (bar-tail
       (let loop ((rest tokens) (todos '()))
         (if (equal? (car rest) "|")
           (values (reverse todos)
                   (filter (lambda (w) (not (string-empty? w)))
                           (map strip-todo-shortcut (cdr rest))))
           (let ((w (strip-todo-shortcut (car rest))))
             (loop (cdr rest) (if (string-empty? w) todos (cons w todos)))))))
      (else
       (let* ((cleaned (filter (lambda (w) (not (string-empty? w)))
                               (map strip-todo-shortcut tokens)))
              (rev (reverse cleaned)))
         (if (null? rev)
           (values '() '())
           (values (reverse (cdr rev)) (list (car rev)))))))))

(def (headline-first-token (title : :string)) => :string
  (let* ((trimmed (string-trim title))
         (len (string-length trimmed)))
    (let loop ((i 0))
      (cond
        ((fx>= i len) trimmed)
        ((char-whitespace? (string-ref trimmed i)) (substring trimmed 0 i))
        (else (loop (fx+ i 1)))))))

(def (classify-headline-todo (title : :string) (todo-tbl : :t) (done-tbl : :t))
  (let ((tok (headline-first-token title)))
    (cond
      ((string-empty? tok) (values #f #f))
      ((hash-get todo-tbl tok) (values tok "todo"))
      ((hash-get done-tbl tok) (values tok "done"))
      (else (values #f #f)))))

(def (update-frame-span! frame (s : :fixnum) (e : :fixnum))
  (let ((cur-s (vector-ref frame 3))
        (cur-e (vector-ref frame 4)))
    (when (or (not cur-s) (fx< s cur-s))
      (vector-set! frame 3 s))
    (when (or (not cur-e) (fx> e cur-e))
      (vector-set! frame 4 e))))

(def (find-stack-tag stack tag)
  (let loop ((st stack))
    (cond
      ((null? st) #f)
      ((eq? (vector-ref (car st) 0) tag) (car st))
      (else (loop (cdr st))))))

;;; ---------------------------------------------------------------------------
;;; 1. Single-pass Headline + Properties + Planning + Timestamp Scanner
;;; ---------------------------------------------------------------------------

;;; Returns `(values headlines all-node-props root-props)` in a single O(N) pass:
;;; - `headlines`: pre-order list of POO objects with slots:
;;;     `id`, `parent-id`, `level`, `start`, `end`, `title`,
;;;     `todo-keyword`, `todo-type`, `properties`, `plannings`
;;; - `all-node-props`: document-order list of `(key . value)` for EVERY
;;;     `OrgNodeProperty` in the document (root or section)
;;; - `root-props`: document-order list of `(key . value)` for direct root
;;;     `OrgFile` property drawer entries
(def (org-scan-headlines (org-text : :string))
  (let* ((bytes (string->utf8 org-text))
         (events (parse-org-native-events org-text))
         (sections-pre-rev '())
         (all-node-props-rev '())
         (root-props-rev '())
         (todo-kw-raws-rev '())
         (next-sec-id 1)
         (stack '()))
    ;; Frame layout: #(tag id parent-sec-id start end extra)
    ;; Indices:        0   1  2             3     4   5
    ;; Section extra:  #(level title props-rev plannings-rev)
    ;; NodeProp extra: #(key val)
    ;; Keyword extra:  #(key val)
    ;; Planning extra: #(keys-rev timestamps-rev)
    ;; Timestamp extra:#(years-rev months-rev days-rev hours-rev minutes-rev
    ;;                   has-repeater? has-range? has-time-range? has-delay?)
    (for-each
     (lambda (ev)
       (when (pair? ev)
         (let ((op (car ev)))
           (cond
             ((eq? op 'start)
              (let* ((tag (cadr ev))
                     (enclosing-sec (find-stack-tag stack 'OrgSection))
                     (parent-sec-id (and enclosing-sec (vector-ref enclosing-sec 1))))
                (case tag
                  ((OrgSection)
                   (let* ((sid next-sec-id)
                          (frame (vector 'OrgSection sid parent-sec-id #f #f
                                         (vector 0 "" '() '()))))
                     (set! next-sec-id (fx+ sid 1))
                     (set! sections-pre-rev (cons frame sections-pre-rev))
                     (set! stack (cons frame stack))))
                  ((OrgNodeProperty)
                   (set! stack (cons (vector 'OrgNodeProperty #f parent-sec-id #f #f (vector #f "")) stack)))
                  ((OrgKeyword)
                   (set! stack (cons (vector 'OrgKeyword #f parent-sec-id #f #f (vector #f "")) stack)))
                  ((OrgPlanning)
                   (set! stack (cons (vector 'OrgPlanning #f parent-sec-id #f #f (vector '() '())) stack)))
                  ((OrgTimestampActive OrgTimestampInactive)
                   (set! stack (cons (vector tag #f parent-sec-id #f #f
                                             (vector '() '() '() '() '() #f #f #f #f))
                                     stack)))
                  ((TimestampRepeater)
                   (let ((ts (or (find-stack-tag stack 'OrgTimestampActive)
                                 (find-stack-tag stack 'OrgTimestampInactive))))
                     (when ts (vector-set! (vector-ref ts 5) 5 #t)))
                   (set! stack (cons (vector tag #f parent-sec-id #f #f #f) stack)))
                  ((TimestampDelay)
                   (let ((ts (or (find-stack-tag stack 'OrgTimestampActive)
                                 (find-stack-tag stack 'OrgTimestampInactive))))
                     (when ts (vector-set! (vector-ref ts 5) 8 #t)))
                   (set! stack (cons (vector tag #f parent-sec-id #f #f #f) stack)))
                  (else
                   (set! stack (cons (vector tag #f parent-sec-id #f #f #f) stack))))))
             ((eq? op 'token)
              (when (pair? stack)
                (let* ((tok (cadr ev))
                       (s (caddr ev))
                       (e (cadddr ev))
                       (top (car stack)))
                  (update-frame-span! top s e)
                  (case tok
                    ((HeadlineLine)
                     (let ((sec (find-stack-tag stack 'OrgSection)))
                       (when sec
                         (vector-set! (vector-ref sec 5) 0 (fx- e s)))))
                    ((HeadlineTitle)
                     (let ((sec (find-stack-tag stack 'OrgSection)))
                       (when sec
                         (vector-set! (vector-ref sec 5) 1
                                      (string-trim (utf8-slice-bytes bytes s e))))))
                    ((PropertyKey)
                     (let ((np (find-stack-tag stack 'OrgNodeProperty)))
                       (when np
                         (vector-set! (vector-ref np 5) 0
                                      (string-trim (utf8-slice-bytes bytes s e))))))
                    ((PropertyValue)
                     (let ((np (find-stack-tag stack 'OrgNodeProperty)))
                       (when np
                         (vector-set! (vector-ref np 5) 1
                                      (string-trim (utf8-slice-bytes bytes s e))))))
                    ((KeywordKey)
                     (let ((kw (find-stack-tag stack 'OrgKeyword)))
                       (when kw
                         (vector-set! (vector-ref kw 5) 0
                                      (string-trim (utf8-slice-bytes bytes s e))))))
                    ((PlanningKey)
                     (let ((pl (find-stack-tag stack 'OrgPlanning)))
                       (when pl
                         (let ((ex (vector-ref pl 5)))
                           (vector-set! ex 0
                                        (cons (string-trim (utf8-slice-bytes bytes s e))
                                              (vector-ref ex 0)))))))
                    ((TimestampYear TimestampSecondYear)
                     (let ((ts (or (find-stack-tag stack 'OrgTimestampActive)
                                   (find-stack-tag stack 'OrgTimestampInactive))))
                       (when ts
                         (let ((ex (vector-ref ts 5)))
                           (vector-set! ex 0 (cons (utf8-slice-bytes bytes s e) (vector-ref ex 0)))))))
                    ((TimestampMonth TimestampSecondMonth)
                     (let ((ts (or (find-stack-tag stack 'OrgTimestampActive)
                                   (find-stack-tag stack 'OrgTimestampInactive))))
                       (when ts
                         (let ((ex (vector-ref ts 5)))
                           (vector-set! ex 1 (cons (utf8-slice-bytes bytes s e) (vector-ref ex 1)))))))
                    ((TimestampDay TimestampSecondDay)
                     (let ((ts (or (find-stack-tag stack 'OrgTimestampActive)
                                   (find-stack-tag stack 'OrgTimestampInactive))))
                       (when ts
                         (let ((ex (vector-ref ts 5)))
                           (vector-set! ex 2 (cons (utf8-slice-bytes bytes s e) (vector-ref ex 2)))))))
                    ((TimestampHour TimestampSecondHour)
                     (let ((ts (or (find-stack-tag stack 'OrgTimestampActive)
                                   (find-stack-tag stack 'OrgTimestampInactive))))
                       (when ts
                         (let ((ex (vector-ref ts 5)))
                           (vector-set! ex 3 (cons (utf8-slice-bytes bytes s e) (vector-ref ex 3)))))))
                    ((TimestampMinute TimestampSecondMinute)
                     (let ((ts (or (find-stack-tag stack 'OrgTimestampActive)
                                   (find-stack-tag stack 'OrgTimestampInactive))))
                       (when ts
                         (let ((ex (vector-ref ts 5)))
                           (vector-set! ex 4 (cons (utf8-slice-bytes bytes s e) (vector-ref ex 4)))))))
                    ((TimestampRangeSeparator)
                     (let ((ts (or (find-stack-tag stack 'OrgTimestampActive)
                                   (find-stack-tag stack 'OrgTimestampInactive))))
                       (when ts (vector-set! (vector-ref ts 5) 6 #t))))
                    ((TimestampTimeRangeSeparator)
                     (let ((ts (or (find-stack-tag stack 'OrgTimestampActive)
                                   (find-stack-tag stack 'OrgTimestampInactive))))
                       (when ts (vector-set! (vector-ref ts 5) 7 #t))))))))
             ((eq? op 'finish)
              (when (pair? stack)
                (let* ((f (car stack))
                       (rest (cdr stack))
                       (tag (vector-ref f 0))
                       (f-start (vector-ref f 3))
                       (f-end (vector-ref f 4))
                       (ex (vector-ref f 5)))
                  (set! stack rest)
                  (when (and (pair? rest) f-start f-end)
                    (update-frame-span! (car rest) f-start f-end))
                  (case tag
                    ((OrgHeadlineTitle)
                     (let ((sec (find-stack-tag rest 'OrgSection)))
                       (when (and sec f-start f-end)
                         (vector-set! (vector-ref sec 5) 1
                                      (string-trim (utf8-slice-bytes bytes f-start f-end))))))
                    ((OrgKeywordRawValue)
                     (when (and (pair? rest) (eq? (vector-ref (car rest) 0) 'OrgKeyword) f-start f-end)
                       (vector-set! (vector-ref (car rest) 5) 1
                                    (string-trim (utf8-slice-bytes bytes f-start f-end)))))
                    ((OrgKeyword)
                     (let ((k (vector-ref ex 0))
                           (v (vector-ref ex 1)))
                       (when (and (string? k)
                                  (or (string-ci=? k "TODO")
                                      (string-ci=? k "SEQ_TODO")
                                      (string-ci=? k "TYP_TODO")))
                         (set! todo-kw-raws-rev (cons v todo-kw-raws-rev)))))
                    ((OrgNodeProperty)
                     (let ((k (vector-ref ex 0))
                           (v (vector-ref ex 1)))
                       (when (string? k)
                         (let ((kv (cons k v)))
                           (set! all-node-props-rev (cons kv all-node-props-rev))
                           (when (and (pair? rest)
                                      (eq? (vector-ref (car rest) 0) 'OrgPropertyDrawer)
                                      (pair? (cdr rest)))
                             (let ((owner (cadr rest)))
                               (cond
                                 ((eq? (vector-ref owner 0) 'OrgSection)
                                  (let ((sex (vector-ref owner 5)))
                                    (vector-set! sex 2 (cons kv (vector-ref sex 2)))))
                                 ((eq? (vector-ref owner 0) 'OrgFile)
                                  (set! root-props-rev (cons kv root-props-rev))))))))))
                    ((OrgTimestampActive OrgTimestampInactive)
                     (let ((pl (find-stack-tag rest 'OrgPlanning)))
                       (when pl
                         (let* ((ts-obj
                                 (object<-alist
                                  (list (cons 'start (or f-start 0))
                                        (cons 'end (or f-end 0))
                                        (cons 'years (reverse (vector-ref ex 0)))
                                        (cons 'months (reverse (vector-ref ex 1)))
                                        (cons 'days (reverse (vector-ref ex 2)))
                                        (cons 'hours (reverse (vector-ref ex 3)))
                                        (cons 'minutes (reverse (vector-ref ex 4)))
                                        (cons 'has-repeater? (vector-ref ex 5))
                                        (cons 'has-range? (vector-ref ex 6))
                                        (cons 'has-time-range? (vector-ref ex 7))
                                        (cons 'has-delay? (vector-ref ex 8)))))
                                (plex (vector-ref pl 5)))
                           (vector-set! plex 1 (cons ts-obj (vector-ref plex 1)))))))
                    ((OrgPlanning)
                     (when (and (pair? rest) (eq? (vector-ref (car rest) 0) 'OrgSection))
                       (let ((sex (vector-ref (car rest) 5))
                             (plan-obj
                              (object<-alist
                               (list (cons 'start (or f-start 0))
                                     (cons 'end (or f-end 0))
                                     (cons 'keys (reverse (vector-ref ex 0)))
                                     (cons 'timestamps (reverse (vector-ref ex 1)))))))
                         (vector-set! sex 3 (cons plan-obj (vector-ref sex 3))))))))))))))
     events)
    ;; Finalize document-level TODO keyword tables
    (let ((todo-tbl (make-hash-table))
          (done-tbl (make-hash-table)))
      (if (null? todo-kw-raws-rev)
        (begin
          (hash-put! todo-tbl "TODO" #t)
          (hash-put! done-tbl "DONE" #t))
        (for-each
         (lambda (raw)
           (let-values (((tw dw) (parse-todo-keyword-value raw)))
             (for-each (lambda (w) (hash-put! todo-tbl w #t)) tw)
             (for-each (lambda (w) (hash-put! done-tbl w #t)) dw)))
         (reverse todo-kw-raws-rev)))
      ;; Materialize headlines in exact document (pre-)order
      (let ((headlines
             (map (lambda (f)
                    (let* ((ex (vector-ref f 5))
                           (title (vector-ref ex 1)))
                      (let-values (((todo-kw todo-type) (classify-headline-todo title todo-tbl done-tbl)))
                        (object<-alist
                         (list (cons 'id (vector-ref f 1))
                               (cons 'parent-id (vector-ref f 2))
                               (cons 'level (vector-ref ex 0))
                               (cons 'start (or (vector-ref f 3) 0))
                               (cons 'end (or (vector-ref f 4) 0))
                               (cons 'title title)
                               (cons 'todo-keyword todo-kw)
                               (cons 'todo-type todo-type)
                               (cons 'properties (reverse (vector-ref ex 2)))
                               (cons 'plannings (reverse (vector-ref ex 3))))))))
                  (reverse sections-pre-rev))))
        (values headlines (reverse all-node-props-rev) (reverse root-props-rev))))))

;;; ---------------------------------------------------------------------------
;;; 2. Single-pass Special Block Span Scanner (e.g. #+BEGIN_THINKING)
;;; ---------------------------------------------------------------------------

(def (org-scan-special-block-spans (org-text : :string) (target-name : :string)) => :list
  (let* ((bytes (string->utf8 org-text))
         (events (parse-org-native-events org-text))
         (blocks-pre-rev '())
         (stack '()))
    ;; Frame: #(tag name start end)
    (for-each
     (lambda (ev)
       (when (pair? ev)
         (let ((op (car ev)))
           (cond
             ((eq? op 'start)
              (let* ((tag (cadr ev))
                     (frame (vector tag #f #f #f)))
                (when (eq? tag 'OrgSpecialBlock)
                  (set! blocks-pre-rev (cons frame blocks-pre-rev)))
                (set! stack (cons frame stack))))
             ((eq? op 'token)
              (when (pair? stack)
                (let* ((tok (cadr ev))
                       (s (caddr ev))
                       (e (cadddr ev))
                       (top (car stack))
                       (cs (vector-ref top 2))
                       (ce (vector-ref top 3)))
                  (when (or (not cs) (fx< s cs)) (vector-set! top 2 s))
                  (when (or (not ce) (fx> e ce)) (vector-set! top 3 e))
                  (when (eq? tok 'SpecialBlockName)
                    (let ((sb (find-stack-tag stack 'OrgSpecialBlock)))
                      (when sb
                        (vector-set! sb 1 (string-trim (utf8-slice-bytes bytes s e)))))))))
             ((eq? op 'finish)
              (when (pair? stack)
                (let* ((f (car stack))
                       (rest (cdr stack))
                       (fs (vector-ref f 2))
                       (fe (vector-ref f 3)))
                  (set! stack rest)
                  (when (and (pair? rest) fs fe)
                    (let* ((p (car rest))
                           (ps (vector-ref p 2))
                           (pe (vector-ref p 3)))
                      (when (or (not ps) (fx< fs ps)) (vector-set! p 2 fs))
                      (when (or (not pe) (fx> fe pe)) (vector-set! p 3 fe)))))))))))
     events)
    (let loop ((rest (reverse blocks-pre-rev)) (acc '()))
      (if (null? rest)
        (reverse acc)
        (let* ((f (car rest))
               (nm (vector-ref f 1))
               (fs (vector-ref f 2))
               (fe (vector-ref f 3)))
          (if (and (string? nm) (string-ci=? nm target-name) fs fe)
            (loop (cdr rest) (cons (cons fs fe) acc))
            (loop (cdr rest) acc)))))))

;;; ---------------------------------------------------------------------------
;;; 3. Single-pass Source Block Scanner (language, header-keys, body)
;;; ---------------------------------------------------------------------------

(def (join-body-spans (bytes : :u8vector) (spans : :list)) => :string
  (cond
    ((null? spans) "")
    ((null? (cdr spans)) (utf8-slice-bytes bytes (caar spans) (cdar spans)))
    (else
     ;; Fast path: check if body line byte spans are contiguous -> single slice!
     (let loop ((prev-end (cdar spans)) (rest (cdr spans)))
       (cond
         ((null? rest)
          (utf8-slice-bytes bytes (caar spans) prev-end))
         ((fx= prev-end (caar rest))
          (loop (cdar rest) (cdr rest)))
         (else
          (let ((out (open-output-string)))
            (for-each
             (lambda (sp) (display (utf8-slice-bytes bytes (car sp) (cdr sp)) out))
             spans)
            (get-output-string out))))))))

(def (org-scan-src-blocks (org-text : :string)) => :list
  (let* ((bytes (string->utf8 org-text))
         (events (parse-org-native-events org-text))
         (blocks-pre-rev '())
         (stack '()))
    ;; Frame: #(tag lang header-keys-rev body-spans-rev start end)
    (for-each
     (lambda (ev)
       (when (pair? ev)
         (let ((op (car ev)))
           (cond
             ((eq? op 'start)
              (let* ((tag (cadr ev))
                     (frame (vector tag #f '() '() #f #f)))
                (when (eq? tag 'OrgSourceBlock)
                  (set! blocks-pre-rev (cons frame blocks-pre-rev)))
                (set! stack (cons frame stack))))
             ((eq? op 'token)
              (when (pair? stack)
                (let* ((tok (cadr ev))
                       (s (caddr ev))
                       (e (cadddr ev))
                       (top (car stack))
                       (cs (vector-ref top 4))
                       (ce (vector-ref top 5)))
                  (when (or (not cs) (fx< s cs)) (vector-set! top 4 s))
                  (when (or (not ce) (fx> e ce)) (vector-set! top 5 e))
                  (case tok
                    ((SourceLanguage)
                     (let ((sb (find-stack-tag stack 'OrgSourceBlock)))
                       (when sb
                         (vector-set! sb 1 (string-trim (utf8-slice-bytes bytes s e))))))
                    ((SourceHeaderKey)
                     (let ((sb (find-stack-tag stack 'OrgSourceBlock)))
                       (when sb
                         (vector-set! sb 2
                                      (cons (string-trim (utf8-slice-bytes bytes s e))
                                            (vector-ref sb 2))))))))))
             ((eq? op 'finish)
              (when (pair? stack)
                (let* ((f (car stack))
                       (rest (cdr stack))
                       (tag (vector-ref f 0))
                       (fs (vector-ref f 4))
                       (fe (vector-ref f 5)))
                  (set! stack rest)
                  (when (and (pair? rest) fs fe)
                    (let* ((p (car rest))
                           (ps (vector-ref p 4))
                           (pe (vector-ref p 5)))
                      (when (or (not ps) (fx< fs ps)) (vector-set! p 4 fs))
                      (when (or (not pe) (fx> fe pe)) (vector-set! p 5 fe))))
                  (when (and (eq? tag 'OrgBlockBodyLine) fs fe)
                    (let ((sb (find-stack-tag rest 'OrgSourceBlock)))
                      (when sb
                        (vector-set! sb 3 (cons (cons fs fe) (vector-ref sb 3)))))))))))))
     events)
    (map (lambda (f)
           (object<-alist
            (list (cons 'start (or (vector-ref f 4) 0))
                  (cons 'end (or (vector-ref f 5) 0))
                  (cons 'language (vector-ref f 1))
                  (cons 'header-keys (reverse (vector-ref f 2)))
                  (cons 'body (join-body-spans bytes (reverse (vector-ref f 3)))))))
         (reverse blocks-pre-rev))))

;;; ---------------------------------------------------------------------------
;;; 4. Single-pass Anchor Declaration Scanner (worktree-selection.ss)
;;; ---------------------------------------------------------------------------

;;; Scans `org-text` in one pass to locate the first record (`OrgFile` or
;;; `OrgSection`) with direct `property:ID = anchor`, its four
;;; `CONTEXT_ORIGIN_*` properties, and its `property:CUSTOM_ID` iff unique
;;; across all records in the document.
(def (org-scan-anchor-declaration (org-text : :string) (anchor : :string))
  (let-values (((headlines _all-props root-props) (org-scan-headlines org-text)))
    (let ((custom-id-counts (make-hash-table))
          (matched-props #f))
      (def (observe-props! props)
        (let ((cid (org-prop-ref props "CUSTOM_ID"))
              (pid (org-prop-ref props "ID")))
          (when cid
            (hash-put! custom-id-counts cid (fx+ 1 (or (hash-get custom-id-counts cid) 0))))
          (when (and (not matched-props) (equal? pid anchor))
            (set! matched-props props))))
      (observe-props! root-props)
      (for-each (lambda (h) (observe-props! (.ref h 'properties))) headlines)
      (and matched-props
           (let ((cid (org-prop-ref matched-props "CUSTOM_ID")))
             (object<-alist
              (list (cons 'id anchor)
                    (cons 'custom-id (and cid (fx= (or (hash-get custom-id-counts cid) 0) 1) cid))
                    (cons 'origin-fields
                          (list (org-prop-ref matched-props "CONTEXT_ORIGIN_MODULE")
                                (org-prop-ref matched-props "CONTEXT_ORIGIN_SOURCE")
                                (org-prop-ref matched-props "CONTEXT_ORIGIN_ID")
                                (org-prop-ref matched-props "CONTEXT_ORIGIN_GENERATION"))))))))))

;;; ---------------------------------------------------------------------------
;;; 5. Single-pass Descendant Tree Scanner (org-contract/descendants.ss)
;;; ---------------------------------------------------------------------------

(def (descendant-tag->kind tag)
  (case tag
    ((OrgFile) "org-data")
    ((OrgSection) "headline")
    ((OrgTable) "table")
    ((OrgParagraph) "paragraph")
    ((OrgLink) "link")
    (else #f)))

;;; Returns `(values records by-id-table)` in a single O(N) pass with
;;; deterministic pre-order integer IDs, parent pointers, UTF-8 byte spans,
;;; direct `property:ID`, and link `path` fields.
(def (org-scan-descendant-tree (org-text : :string))
  (let* ((bytes (string->utf8 org-text))
         (byte-len (u8vector-length bytes))
         (events (parse-org-native-events org-text))
         (nodes-pre-rev '())
         (next-id 0)
         (stack '()))
    ;; Frame: #(tag kind id parent-id start end extra)
    ;; For emitted node: extra = #(prop-id link-path)
    ;; For OrgNodeProperty: extra = #(key val)
    (for-each
     (lambda (ev)
       (when (pair? ev)
         (let ((op (car ev)))
           (cond
             ((eq? op 'start)
              (let* ((tag (cadr ev))
                     (kind (descendant-tag->kind tag))
                     (enclosing-id (if (pair? stack) (vector-ref (car stack) 2) #f)))
                (cond
                  (kind
                   (let* ((rid next-id)
                          (frame (vector tag kind rid enclosing-id #f #f (vector #f #f))))
                     (set! next-id (fx+ rid 1))
                     (set! nodes-pre-rev (cons frame nodes-pre-rev))
                     (set! stack (cons frame stack))))
                  ((eq? tag 'OrgNodeProperty)
                   (set! stack (cons (vector 'OrgNodeProperty #f enclosing-id enclosing-id #f #f (vector #f "")) stack)))
                  (else
                   (set! stack (cons (vector tag #f enclosing-id enclosing-id #f #f #f) stack))))))
             ((eq? op 'token)
              (when (pair? stack)
                (let* ((tok (cadr ev))
                       (s (caddr ev))
                       (e (cadddr ev))
                       (top (car stack))
                       (cs (vector-ref top 4))
                       (ce (vector-ref top 5)))
                  (when (or (not cs) (fx< s cs)) (vector-set! top 4 s))
                  (when (or (not ce) (fx> e ce)) (vector-set! top 5 e))
                  (case tok
                    ((PropertyKey)
                     (let ((np (find-stack-tag stack 'OrgNodeProperty)))
                       (when np (vector-set! (vector-ref np 6) 0 (string-trim (utf8-slice-bytes bytes s e))))))
                    ((PropertyValue)
                     (let ((np (find-stack-tag stack 'OrgNodeProperty)))
                       (when np (vector-set! (vector-ref np 6) 1 (string-trim (utf8-slice-bytes bytes s e))))))
                    ((LinkTarget)
                     (let ((lk (find-stack-tag stack 'OrgLink)))
                       (when lk (vector-set! (vector-ref lk 6) 1 (string-trim (utf8-slice-bytes bytes s e))))))))))
             ((eq? op 'finish)
              (when (pair? stack)
                (let* ((f (car stack))
                       (rest (cdr stack))
                       (tag (vector-ref f 0))
                       (fs (vector-ref f 4))
                       (fe (vector-ref f 5)))
                  (set! stack rest)
                  (when (and (pair? rest) fs fe)
                    (let* ((p (car rest))
                           (ps (vector-ref p 4))
                           (pe (vector-ref p 5)))
                      (when (or (not ps) (fx< fs ps)) (vector-set! p 4 fs))
                      (when (or (not pe) (fx> fe pe)) (vector-set! p 5 fe))))
                  (when (eq? tag 'OrgNodeProperty)
                    (let* ((ex (vector-ref f 6))
                           (k (vector-ref ex 0))
                           (v (vector-ref ex 1)))
                      (when (and (equal? k "ID")
                                 (pair? rest)
                                 (eq? (vector-ref (car rest) 0) 'OrgPropertyDrawer)
                                 (pair? (cdr rest)))
                        (let ((owner (cadr rest)))
                          (when (or (eq? (vector-ref owner 0) 'OrgSection)
                                    (eq? (vector-ref owner 0) 'OrgFile))
                            (let ((oex (vector-ref owner 6)))
                              (unless (vector-ref oex 0)
                                (vector-set! oex 0 v)))))))))))))))
     events)
    (let* ((by-id (make-hash-table-eqv))
          (records
           (map (lambda (f)
                  (let* ((tag (vector-ref f 0))
                         (rid (vector-ref f 2))
                         (ex (vector-ref f 6))
                         (rec (object<-alist
                               (list (cons 'id rid)
                                     (cons 'parent (vector-ref f 3))
                                     (cons 'kind (vector-ref f 1))
                                     (cons 'start (if (eq? tag 'OrgFile) 0 (or (vector-ref f 4) 0)))
                                     (cons 'end (if (eq? tag 'OrgFile) byte-len (or (vector-ref f 5) 0)))
                                     (cons 'property-id (vector-ref ex 0))
                                     (cons 'link-path (vector-ref ex 1))))))
                    (hash-put! by-id rid rec)
                    rec))
                (reverse nodes-pre-rev))))
      (values records by-id))))

;;; ---------------------------------------------------------------------------
;;; 6. Single-pass Full Projection Document Scanner
;;;    (funs-org-elements-projection.ss, funs-org-repair.ss, funs-org-elements-gql.ss)
;;; ---------------------------------------------------------------------------

;;; Fail-closed Orgize native parser syntax check without materializing an
;;; `OrgElementGraph`.
(def (org-validate-parse! (org-text : :string)) => :boolean
  (parse-org-native-events org-text)
  #t)

;;; ---------------------------------------------------------------------------
;;; 7. Single-pass Strict Property, Import & Inline-Contract Signal Scanners
;;;    (funs-org-properties.ss, org-contract/elements.ss, org-contract/imports.ss,
;;;     funs-org-repair.ss, funs-subtree-mediation.ss, org-context-compiler-core.ss)
;;; ---------------------------------------------------------------------------

;;; Fast compiled O(N) check whether `org-text` declares any `:org-contract`
;;; source header key or `org-contract` source language (conservative,
;;; case-insensitive, fail-closed over parser-owned native events).
(def (org-scan-has-inline-contract? (org-text : :string)) => :boolean
  (let* ((bytes (string->utf8 org-text))
         (events (parse-org-native-events org-text)))
    (let loop ((rest events))
      (if (null? rest)
        #f
        (let ((ev (car rest)))
          (if (and (pair? ev) (eq? (car ev) 'token))
            (let ((tok (cadr ev)))
              (if (or (eq? tok 'SourceHeaderKey) (eq? tok 'SourceLanguage))
                (let* ((s (caddr ev))
                       (e (cadddr ev))
                       (len (fx- e s)))
                  ;; "org-contract" is 12 ASCII bytes; skip allocation on non-matching lengths!
                  (if (and (fx= len 12)
                           (string-ci=? (utf8-slice-bytes bytes s e) "org-contract"))
                    #t
                    (loop (cdr rest))))
                (loop (cdr rest))))
            (loop (cdr rest))))))))

;;; Single-pass strictly-validated O(N) scanner returning:
;;;   (values bytes prop-entries import-items has-inline-contract? has-contract-ref?)
;;; where:
;;; - `bytes` is `(string->utf8 source)`
;;; - `prop-entries` is ordinal-sorted list of vectors:
;;;     #(ordinal container-kind container-start container-end drawer-end
;;;       key-start key-end val-start val-end)
;;;   (val-start/val-end are #f when absent or zero-length)
;;; - `import-items` is source-order list of vectors:
;;;     #(start sub-order kind payload-a payload-b)
;;;   matching `extract-org-import-refs` ordering (`import-org`=0, `contract-file`=1, `include`=2)
;;; - `has-inline-contract?` is #t iff any `SourceHeaderKey` or `SourceLanguage` is "org-contract"
;;; - `has-contract-ref?` is #t iff any drawer property on OrgFile/OrgSection has key "CONTRACT_REF"
;;;   with a non-empty trimmed value.
(def (org-scan-contract-and-import-signals (source : :string))
  (let* ((bytes (string->utf8 source))
         (size (u8vector-length bytes))
         (events (parse-org-native-events source))
         (stack '())
         (offset 0)
         (roots 0)
         (ordinal 0)
         (completed '())
         (import-items '())
         (has-inline-contract? #f)
         (has-contract-ref? #f))
    ;; Frame layout: #(kind start aux-a aux-b aux-c)
    ;; - OrgNodeProperty:   aux-a=key-span, aux-b=val-span, aux-c=#f
    ;; - OrgPropertyDrawer: aux-a=owned-rev (list of #(ord key-span val-span))
    ;; - OrgFile/OrgSection: aux-a=owned-rev (list of #(ord drawer-end key-span val-span)),
    ;;                       aux-b=first-import-org, aux-c=first-contract-file
    ;; - OrgKeyword:        aux-a=kw-key-span, aux-b=inc-path-span, aux-c=inc-unclosed-span
    (let loop ((rest events))
      (if (null? rest)
        (begin
          (unless (and (fx= roots 1) (null? stack) (fx= offset size))
            (error "Incomplete Org property tree"))
          (let ((sorted-props
                 (list-sort (lambda (a b) (fx< (vector-ref a 0) (vector-ref b 0)))
                            completed))
                (sorted-imports
                 (list-sort (lambda (a b)
                              (let ((sa (vector-ref a 0)) (sb (vector-ref b 0)))
                                (if (fx= sa sb)
                                  (fx< (vector-ref a 1) (vector-ref b 1))
                                  (fx< sa sb))))
                            import-items)))
            (values bytes sorted-props sorted-imports has-inline-contract? has-contract-ref?)))
        (let ((ev (car rest)))
          (unless (pair? ev) (error "Invalid Orgize structural event"))
          (let ((op (car ev)))
            (cond
              ((eq? op 'start)
               (let ((tail (cdr ev)))
                 (unless (and (pair? tail) (null? (cdr tail)) (symbol? (car tail)))
                   (error "Invalid Orgize node start"))
                 (let ((tag (car tail)))
                   (when (and (null? stack) (not (eq? tag 'OrgFile)))
                     (error "Org property projection requires an OrgFile root"))
                   (when (null? stack) (set! roots (fx+ roots 1)))
                   (set! stack
                     (cons (vector tag offset
                                   (if (or (eq? tag 'OrgPropertyDrawer)
                                           (eq? tag 'OrgFile)
                                           (eq? tag 'OrgSection))
                                     '()
                                     #f)
                                   #f #f)
                           stack))
                   (loop (cdr rest)))))
              ((eq? op 'token)
               (let ((t1 (cdr ev)))
                 (unless (and (pair? t1) (pair? (cdr t1)) (pair? (cddr t1)) (null? (cdddr t1)))
                   (error "Org tokens do not partition source"))
                 (let ((tok (car t1))
                       (s (cadr t1))
                       (e (caddr t1)))
                   (unless (and (symbol? tok) (pair? stack)
                                (fixnum? s) (fixnum? e)
                                (fx= s offset) (fx<= offset e) (fx<= e size))
                     (error "Org tokens do not partition source"))
                   (case tok
                     ((PropertyKey)
                      (let ((np (find-stack-tag stack 'OrgNodeProperty)))
                        (when np (vector-set! np 2 (cons s e)))))
                     ((PropertyValue)
                      (let ((np (find-stack-tag stack 'OrgNodeProperty)))
                        (when np (vector-set! np 3 (cons s e)))))
                     ((SourceHeaderKey SourceLanguage)
                      (when (and (not has-inline-contract?)
                                 (fx= (fx- e s) 12)
                                 (string-ci=? (utf8-slice-bytes bytes s e) "org-contract"))
                        (set! has-inline-contract? #t)))
                     ((KeywordKey)
                      (let ((kw (find-stack-tag stack 'OrgKeyword)))
                        (when kw (vector-set! kw 2 (cons s e)))))
                     ((IncludePathValue)
                      (let ((kw (find-stack-tag stack 'OrgKeyword)))
                        (when kw (vector-set! kw 3 (cons s e)))))
                     ((IncludePathUnclosed)
                      (let ((kw (find-stack-tag stack 'OrgKeyword)))
                        (when kw (vector-set! kw 4 (cons s e))))))
                   (set! offset e)
                   (loop (cdr rest)))))
              ((eq? op 'finish)
               (unless (and (null? (cdr ev)) (pair? stack))
                 (error "Unbalanced Orgize tree"))
               (let* ((f (car stack))
                      (enclosing (cdr stack))
                      (tag (vector-ref f 0)))
                 (set! stack enclosing)
                 (cond
                   ((and (eq? tag 'OrgNodeProperty)
                         (vector-ref f 2)
                         (pair? enclosing) (pair? (cdr enclosing))
                         (eq? (vector-ref (car enclosing) 0) 'OrgPropertyDrawer)
                         (let ((ck (vector-ref (cadr enclosing) 0)))
                           (or (eq? ck 'OrgFile) (eq? ck 'OrgSection))))
                    (let* ((drw (car enclosing))
                           (container (cadr enclosing))
                           (ks (vector-ref f 2))
                           (vs (vector-ref f 3))
                           (klen (fx- (cdr ks) (car ks))))
                      (vector-set! drw 2 (cons (vector ordinal ks vs) (vector-ref drw 2)))
                      (set! ordinal (fx+ ordinal 1))
                      ;; Check IMPORT_ORG (10), CONTRACT_FILE (13), CONTRACT_REF (12)
                      (when (and vs (fx< (car vs) (cdr vs)))
                        (cond
                          ((and (fx= klen 10)
                                (not (vector-ref container 3))
                                (string-ci=? (utf8-slice-bytes bytes (car ks) (cdr ks)) "IMPORT_ORG"))
                           (vector-set! container 3 (utf8-slice-bytes bytes (car vs) (cdr vs))))
                          ((and (fx= klen 13)
                                (not (vector-ref container 4))
                                (string-ci=? (utf8-slice-bytes bytes (car ks) (cdr ks)) "CONTRACT_FILE"))
                           (vector-set! container 4 (utf8-slice-bytes bytes (car vs) (cdr vs))))
                          ((and (not has-contract-ref?)
                                (fx= klen 12)
                                (string-ci=? (utf8-slice-bytes bytes (car ks) (cdr ks)) "CONTRACT_REF"))
                           (let ((val (string-trim (utf8-slice-bytes bytes (car vs) (cdr vs)))))
                             (unless (string-empty? val)
                               (set! has-contract-ref? #t))))))))
                   ((and (eq? tag 'OrgPropertyDrawer)
                         (pair? (vector-ref f 2))
                         (pair? enclosing)
                         (let ((ck (vector-ref (car enclosing) 0)))
                           (or (eq? ck 'OrgFile) (eq? ck 'OrgSection))))
                    (let ((container (car enclosing)))
                      (for-each
                       (lambda (it)
                         (vector-set! container 2
                           (cons (vector (vector-ref it 0) offset (vector-ref it 1) (vector-ref it 2))
                                 (vector-ref container 2))))
                       (vector-ref f 2))))
                   ((or (eq? tag 'OrgFile) (eq? tag 'OrgSection))
                    (let ((cstart (vector-ref f 1))
                          (owned (vector-ref f 2))
                          (imp-org (vector-ref f 3))
                          (cf-val (vector-ref f 4)))
                      (when (pair? owned)
                        (for-each
                         (lambda (it)
                           (let* ((ks (vector-ref it 2))
                                  (vs (vector-ref it 3))
                                  (valid-v? (and vs (fx< (car vs) (cdr vs)))))
                             (set! completed
                               (cons (vector (vector-ref it 0)
                                             tag cstart offset
                                             (vector-ref it 1)
                                             (car ks) (cdr ks)
                                             (if valid-v? (car vs) #f)
                                             (if valid-v? (cdr vs) #f))
                                     completed))))
                         owned))
                      (when imp-org
                        (set! import-items (cons (vector cstart 0 'import-org imp-org #f) import-items)))
                      (when cf-val
                        (set! import-items (cons (vector cstart 1 'contract-file cf-val #f) import-items)))))
                   ((eq? tag 'OrgKeyword)
                    (let ((kspan (vector-ref f 2)))
                      (when (and kspan (fx= (fx- (cdr kspan) (car kspan)) 7)
                                 (string-ci=? (utf8-slice-bytes bytes (car kspan) (cdr kspan)) "INCLUDE"))
                        (let ((pspan (vector-ref f 3))
                              (uspan (vector-ref f 4)))
                          (set! import-items
                            (cons (vector (vector-ref f 1) 2 'include
                                          (and pspan (utf8-slice-bytes bytes (car pspan) (cdr pspan)))
                                          (and uspan (utf8-slice-bytes bytes (car uspan) (cdr uspan))))
                                  import-items)))))))
                 (loop (cdr rest))))
              (else (error "Unknown Orgize structural event")))))))))

;;; Single-pass strictly-validated property entries scanner returning `(values bytes prop-entries)`.
(def (org-scan-property-entries (source : :string))
  (let-values (((bytes props _imports _has-ic _has-cr)
                (org-scan-contract-and-import-signals source)))
    (values bytes props)))

;;; Compiled POO projection of scanned property entries to `org-property.v1` objects.
(def (org-property-objects-from-entries (bytes : :u8vector) (entries : :list)) => :list
  (map (lambda (entry)
         (let* ((ks (vector-ref entry 5))
                (ke (vector-ref entry 6))
                (vs (vector-ref entry 7))
                (ve (vector-ref entry 8)))
           (object<-alist
            (list (cons 'kind 'agentic-ai-lab.ai-agentic-context.org-property.v1)
                  (cons 'container-kind (vector-ref entry 1))
                  (cons 'container-start (vector-ref entry 2))
                  (cons 'container-end (vector-ref entry 3))
                  (cons 'drawer-end (vector-ref entry 4))
                  (cons 'key (utf8-slice-bytes bytes ks ke))
                  (cons 'key-start ks)
                  (cons 'key-end ke)
                  (cons 'value (and vs ve (utf8-slice-bytes bytes vs ve)))
                  (cons 'value-start vs)
                  (cons 'value-end ve)))))
       entries))
