;;; -*- Gerbil -*-
;;; SPDX-FileCopyrightText: 2026 tao3k team and Contributors
;;; SPDX-License-Identifier: Apache-2.0 AND LGPL-2.1-or-later

;;; Boundary: single-pass O(N) full Org projection document scanner built directly
;;; over Orgize's parser-owned native event stream (`parse-org-native-events`).
;;; Powers `funs-org-elements-projection.ss` (YuanxuGraph projection) and
;;; `funs-org-repair.ss` (statistics-cookie recomputation) with ZERO filesystem I/O
;;; and ZERO `:orgize/.../org-elements/*` transitive bloat.

(import (only-in :clan/poo/object object<-alist)
        (only-in :std/string/misc string-trim)
        (only-in :orgize/languages/org/modules/org-parser/event-runtime
                 parse-org-native-events)
        (only-in "org-native-scan.ss"
                 utf8-slice-bytes
                 parse-todo-keyword-value
                 headline-first-token
                 find-stack-tag
                 join-body-spans))

(export org-scan-projection-document)

(def (projection-container-tag? tag) => :boolean
  (if (memq tag '(OrgFile OrgSection OrgInlinetask OrgDrawer OrgSpecialBlock
                  OrgPlainList OrgListItem OrgQuoteBlock OrgCenterBlock OrgVerseBlock))
    #t
    #f))

(def (find-projection-container stack)
  (let loop ((st stack))
    (cond
      ((null? st) #f)
      ((projection-container-tag? (vector-ref (car st) 0)) (car st))
      (else (loop (cdr st))))))

(def (find-enclosing-headline stack)
  (let loop ((st stack))
    (cond
      ((null? st) #f)
      ((let ((tag (vector-ref (car st) 0)))
         (or (eq? tag 'OrgSection) (eq? tag 'OrgInlinetask)))
       (car st))
      (else (loop (cdr st))))))

(def (parse-headline-title-parts (raw-title : :string) (todo-tbl : :t) (done-tbl : :t))
  (let* ((trimmed (string-trim raw-title))
         (tok (headline-first-token trimmed)))
    (let-values (((todo-kw todo-type after-todo)
                  (cond
                    ((string-empty? tok) (values #f #f trimmed))
                    ((hash-get todo-tbl tok)
                     (values tok "todo"
                             (string-trim (substring trimmed (string-length tok) (string-length trimmed)))))
                    ((hash-get done-tbl tok)
                     (values tok "done"
                             (string-trim (substring trimmed (string-length tok) (string-length trimmed)))))
                    (else (values #f #f trimmed)))))
      (let ((len (string-length after-todo)))
        (if (and (fx>= len 4)
                 (char=? (string-ref after-todo 0) #\[)
                 (char=? (string-ref after-todo 1) #\#)
                 (char=? (string-ref after-todo 3) #\])
                 (let ((ch (string-ref after-todo 2)))
                   (or (char-alphabetic? ch) (char-numeric? ch)))
                 (or (fx= len 4) (char-whitespace? (string-ref after-todo 4))))
          (values todo-kw
                  todo-type
                  (string (string-ref after-todo 2))
                  (string-trim (substring after-todo 4 len)))
          (values todo-kw todo-type #f after-todo))))))

;;; Scans `org-text` in a single O(N) pass over `parse-org-native-events` and
;;; returns a POO projection document object with pre-order element collections
;;; for YuanxuGraph projection (`funs-org-elements-projection.ss`) and
;;; statistics-cookie recomputation (`funs-org-repair.ss`).
(def (org-scan-projection-document (org-text : :string))
  (let* ((bytes (string->utf8 org-text))
         (events (parse-org-native-events org-text))
         (root-props-rev '())
         (todo-kw-raws-rev '())
         (headlines-pre-rev '())
         (cookies-pre-rev '())
         (drawers-pre-rev '())
         (items-pre-rev '())
         (keywords-pre-rev '())
         (src-blocks-pre-rev '())
         (links-pre-rev '())
         (next-id 1)
         (stack '()))
    ;; Frame: #(tag id parent-id parent-kind headline-id start end extra)
    ;; Indices: 0   1  2         3           4           5     6   7
    ;; OrgSection / OrgInlinetask extra:
    ;;   #(kind level raw-title source-title tags props-rev planning cookie)
    ;; OrgHeadline extra:
    ;;   #(level stars-end raw-title tags-rev)
    ;; OrgNodeProperty extra: #(key val)
    ;; OrgKeyword extra: #(key val)
    ;; OrgPlanning extra: #(keys-rev vals-rev timestamps-rev)
    ;; OrgTimestamp* extra: #(years-rev months-rev days-rev hours-rev minutes-rev
    ;;                        has-range? has-time-range?)
    ;; OrgStatisticsCookie extra: #(value headline-frame)
    ;; OrgDrawer / OrgSpecialBlock extra: #(kind name)
    ;; OrgListItem extra: #(bullet tag checkbox)
    ;; OrgSourceBlock extra: #(language arg-keys-rev arg-raws-rev body-spans-rev)
    ;; SourceHeaderArgument extra: #(key)
    ;; OrgLink extra: #(path description)
    (def (bump-span! frame (s : :fixnum) (e : :fixnum))
      (let ((cs (vector-ref frame 5))
            (ce (vector-ref frame 6)))
        (when (or (not cs) (fx< s cs)) (vector-set! frame 5 s))
        (when (or (not ce) (fx> e ce)) (vector-set! frame 6 e))))
    (for-each
     (lambda (ev)
       (when (pair? ev)
         (let ((op (car ev)))
           (cond
             ((eq? op 'start)
              (let* ((tag (cadr ev))
                     (pframe (find-projection-container stack))
                     (pid (and pframe (vector-ref pframe 1)))
                     (pkind (and pframe (vector-ref pframe 0)))
                     (hframe (find-enclosing-headline stack))
                     (hid (and hframe (vector-ref hframe 1))))
                (case tag
                  ((OrgFile)
                   (set! stack (cons (vector 'OrgFile 0 #f #f #f #f #f #f) stack)))
                  ((OrgSection OrgInlinetask)
                   (let* ((rid next-id)
                          (kstr (if (eq? tag 'OrgSection) "headline" "inlinetask"))
                          (frame (vector tag rid pid pkind hid #f #f
                                         (vector kstr 1 "" "" '() '() #f #f))))
                     (set! next-id (fx+ rid 1))
                     (set! headlines-pre-rev (cons frame headlines-pre-rev))
                     (set! stack (cons frame stack))))
                  ((OrgHeadline)
                   (set! stack (cons (vector 'OrgHeadline #f pid pkind hid #f #f
                                             (vector 1 #f "" '()))
                                     stack)))
                  ((OrgNodeProperty)
                   (set! stack (cons (vector 'OrgNodeProperty #f pid pkind hid #f #f
                                             (vector #f ""))
                                     stack)))
                  ((OrgKeyword)
                   (let* ((rid next-id)
                          (frame (vector 'OrgKeyword rid pid pkind hid #f #f (vector "" ""))))
                     (set! next-id (fx+ rid 1))
                     (set! keywords-pre-rev (cons frame keywords-pre-rev))
                     (set! stack (cons frame stack))))
                  ((OrgPlanning)
                   (set! stack (cons (vector 'OrgPlanning #f pid pkind hid #f #f
                                             (vector '() '() '()))
                                     stack)))
                  ((OrgTimestampActive OrgTimestampInactive)
                   (set! stack (cons (vector tag #f pid pkind hid #f #f
                                             (vector '() '() '() '() '() #f #f))
                                     stack)))
                  ((OrgStatisticsCookie)
                   (let* ((in-hl? (and (find-stack-tag stack 'OrgHeadline) hframe))
                          (frame (vector 'OrgStatisticsCookie #f pid pkind hid #f #f
                                         (vector "" (and in-hl? hframe)))))
                     (when in-hl?
                       (set! cookies-pre-rev (cons frame cookies-pre-rev)))
                     (set! stack (cons frame stack))))
                  ((OrgDrawer OrgSpecialBlock)
                   (let* ((rid next-id)
                          (kstr (if (eq? tag 'OrgDrawer) "drawer" "special-block"))
                          (frame (vector tag rid pid pkind hid #f #f (vector kstr ""))))
                     (set! next-id (fx+ rid 1))
                     (set! drawers-pre-rev (cons frame drawers-pre-rev))
                     (set! stack (cons frame stack))))
                  ((OrgPlainList OrgQuoteBlock OrgCenterBlock OrgVerseBlock)
                   (let* ((rid next-id)
                          (frame (vector tag rid pid pkind hid #f #f #f)))
                     (set! next-id (fx+ rid 1))
                     (set! stack (cons frame stack))))
                  ((OrgListItem)
                   (let* ((rid next-id)
                          (frame (vector 'OrgListItem rid pid pkind hid #f #f
                                         (vector "-" #f #f))))
                     (set! next-id (fx+ rid 1))
                     (set! items-pre-rev (cons frame items-pre-rev))
                     (set! stack (cons frame stack))))
                  ((OrgSourceBlock)
                   (let* ((rid next-id)
                          (frame (vector 'OrgSourceBlock rid pid pkind hid #f #f
                                         (vector "" '() '() '()))))
                     (set! next-id (fx+ rid 1))
                     (set! src-blocks-pre-rev (cons frame src-blocks-pre-rev))
                     (set! stack (cons frame stack))))
                  ((SourceHeaderArgument)
                   (set! stack (cons (vector 'SourceHeaderArgument #f pid pkind hid #f #f
                                             (vector #f))
                                     stack)))
                  ((OrgLink)
                   (let* ((rid next-id)
                          (frame (vector 'OrgLink rid pid pkind hid #f #f (vector "" ""))))
                     (set! next-id (fx+ rid 1))
                     (set! links-pre-rev (cons frame links-pre-rev))
                     (set! stack (cons frame stack))))
                  (else
                   (set! stack (cons (vector tag #f pid pkind hid #f #f #f) stack))))))
             ((eq? op 'token)
              (when (pair? stack)
                (let* ((tok (cadr ev))
                       (s (caddr ev))
                       (e (cadddr ev))
                       (top (car stack)))
                  (bump-span! top s e)
                  (case tok
                    ((HeadlineLine)
                     (let ((hl (find-stack-tag stack 'OrgHeadline)))
                       (when hl
                         (let ((ex (vector-ref hl 7))
                               (stars (fx- e s)))
                           (vector-set! ex 0 (if (fx> stars 1) stars 1))
                           (vector-set! ex 1 e)))))
                    ((HeadlineTitle)
                     (let ((hl (find-stack-tag stack 'OrgHeadline)))
                       (when hl
                         (vector-set! (vector-ref hl 7) 2
                                      (string-trim (utf8-slice-bytes bytes s e))))))
                    ((HeadlineTagValue)
                     (let ((hl (find-stack-tag stack 'OrgHeadline)))
                       (when hl
                         (let ((ex (vector-ref hl 7)))
                           (vector-set! ex 3
                                        (cons (utf8-slice-bytes bytes s e)
                                              (vector-ref ex 3)))))))
                    ((StatisticsCookieValue)
                     (let ((ck (find-stack-tag stack 'OrgStatisticsCookie)))
                       (when ck
                         (vector-set! (vector-ref ck 7) 0
                                      (utf8-slice-bytes bytes s e)))))
                    ((PropertyKey)
                     (let ((np (find-stack-tag stack 'OrgNodeProperty)))
                       (when np
                         (vector-set! (vector-ref np 7) 0
                                      (string-trim (utf8-slice-bytes bytes s e))))))
                    ((PropertyValue)
                     (let ((np (find-stack-tag stack 'OrgNodeProperty)))
                       (when np
                         (vector-set! (vector-ref np 7) 1
                                      (string-trim (utf8-slice-bytes bytes s e))))))
                    ((KeywordKey)
                     (let ((kw (find-stack-tag stack 'OrgKeyword)))
                       (when kw
                         (vector-set! (vector-ref kw 7) 0
                                      (string-trim (utf8-slice-bytes bytes s e))))))
                    ((PlanningKey)
                     (let ((pl (find-stack-tag stack 'OrgPlanning)))
                       (when pl
                         (let ((ex (vector-ref pl 7)))
                           (vector-set! ex 0
                                        (cons (string-trim (utf8-slice-bytes bytes s e))
                                              (vector-ref ex 0)))))))
                    ((TimestampYear TimestampSecondYear)
                     (let ((ts (or (find-stack-tag stack 'OrgTimestampActive)
                                   (find-stack-tag stack 'OrgTimestampInactive))))
                       (when ts
                         (let ((ex (vector-ref ts 7)))
                           (vector-set! ex 0 (cons (utf8-slice-bytes bytes s e) (vector-ref ex 0)))))))
                    ((TimestampMonth TimestampSecondMonth)
                     (let ((ts (or (find-stack-tag stack 'OrgTimestampActive)
                                   (find-stack-tag stack 'OrgTimestampInactive))))
                       (when ts
                         (let ((ex (vector-ref ts 7)))
                           (vector-set! ex 1 (cons (utf8-slice-bytes bytes s e) (vector-ref ex 1)))))))
                    ((TimestampDay TimestampSecondDay)
                     (let ((ts (or (find-stack-tag stack 'OrgTimestampActive)
                                   (find-stack-tag stack 'OrgTimestampInactive))))
                       (when ts
                         (let ((ex (vector-ref ts 7)))
                           (vector-set! ex 2 (cons (utf8-slice-bytes bytes s e) (vector-ref ex 2)))))))
                    ((TimestampHour TimestampSecondHour)
                     (let ((ts (or (find-stack-tag stack 'OrgTimestampActive)
                                   (find-stack-tag stack 'OrgTimestampInactive))))
                       (when ts
                         (let ((ex (vector-ref ts 7)))
                           (vector-set! ex 3 (cons (utf8-slice-bytes bytes s e) (vector-ref ex 3)))))))
                    ((TimestampMinute TimestampSecondMinute)
                     (let ((ts (or (find-stack-tag stack 'OrgTimestampActive)
                                   (find-stack-tag stack 'OrgTimestampInactive))))
                       (when ts
                         (let ((ex (vector-ref ts 7)))
                           (vector-set! ex 4 (cons (utf8-slice-bytes bytes s e) (vector-ref ex 4)))))))
                    ((TimestampRangeSeparator)
                     (let ((ts (or (find-stack-tag stack 'OrgTimestampActive)
                                   (find-stack-tag stack 'OrgTimestampInactive))))
                       (when ts (vector-set! (vector-ref ts 7) 5 #t))))
                    ((TimestampTimeRangeSeparator)
                     (let ((ts (or (find-stack-tag stack 'OrgTimestampActive)
                                   (find-stack-tag stack 'OrgTimestampInactive))))
                       (when ts (vector-set! (vector-ref ts 7) 6 #t))))
                    ((DrawerName)
                     (let ((dr (find-stack-tag stack 'OrgDrawer)))
                       (when dr
                         (vector-set! (vector-ref dr 7) 1
                                      (string-trim (utf8-slice-bytes bytes s e))))))
                    ((SpecialBlockName)
                     (let ((sb (find-stack-tag stack 'OrgSpecialBlock)))
                       (when sb
                         (vector-set! (vector-ref sb 7) 1
                                      (string-trim (utf8-slice-bytes bytes s e))))))
                    ((ListBullet)
                     (let ((it (find-stack-tag stack 'OrgListItem)))
                       (when it
                         (vector-set! (vector-ref it 7) 0
                                      (utf8-slice-bytes bytes s e)))))
                    ((ListTagValue)
                     (let ((it (find-stack-tag stack 'OrgListItem)))
                       (when it
                         (vector-set! (vector-ref it 7) 1
                                      (utf8-slice-bytes bytes s e)))))
                    ((ListCheckboxValue)
                     (let ((it (find-stack-tag stack 'OrgListItem)))
                       (when it
                         (vector-set! (vector-ref it 7) 2
                                      (utf8-slice-bytes bytes s e)))))
                    ((SourceLanguage)
                     (let ((sb (find-stack-tag stack 'OrgSourceBlock)))
                       (when sb
                         (vector-set! (vector-ref sb 7) 0
                                      (string-trim (utf8-slice-bytes bytes s e))))))
                    ((SourceHeaderKey)
                     (let ((ha (find-stack-tag stack 'SourceHeaderArgument)))
                       (when ha
                         (vector-set! (vector-ref ha 7) 0
                                      (string-trim (utf8-slice-bytes bytes s e))))))
                    ((LinkTarget)
                     (let ((lk (find-stack-tag stack 'OrgLink)))
                       (when lk
                         (vector-set! (vector-ref lk 7) 0
                                      (utf8-slice-bytes bytes s e)))))))))
             ((eq? op 'finish)
              (when (pair? stack)
                (let* ((f (car stack))
                       (rest (cdr stack))
                       (tag (vector-ref f 0))
                       (fs (vector-ref f 5))
                       (fe (vector-ref f 6))
                       (ex (vector-ref f 7)))
                  (set! stack rest)
                  (when (and (pair? rest) fs fe)
                    (bump-span! (car rest) fs fe))
                  (case tag
                    ((OrgHeadlineTitle)
                     (let ((hl (find-stack-tag rest 'OrgHeadline)))
                       (when (and hl fs fe)
                         (vector-set! (vector-ref hl 7) 2
                                      (string-trim (utf8-slice-bytes bytes fs fe))))))
                    ((OrgHeadline)
                     (when (and (pair? rest)
                                (let ((ptag (vector-ref (car rest) 0)))
                                  (or (eq? ptag 'OrgSection) (eq? ptag 'OrgInlinetask))))
                       (let* ((sec-ex (vector-ref (car rest) 7))
                              (stars-end (vector-ref ex 1))
                              (src-title (if (and stars-end fe (fx<= stars-end fe))
                                           (string-trim (utf8-slice-bytes bytes stars-end fe))
                                           (vector-ref ex 2))))
                         (vector-set! sec-ex 1 (vector-ref ex 0))
                         (vector-set! sec-ex 2 (vector-ref ex 2))
                         (vector-set! sec-ex 3 src-title)
                         (vector-set! sec-ex 4 (reverse (vector-ref ex 3))))))
                    ((OrgStatisticsCookie)
                     (let ((owner-h (vector-ref ex 1)))
                       (when owner-h
                         (let ((ck-obj (object<-alist
                                        (list (cons 'headline-id (vector-ref owner-h 1))
                                              (cons 'value (vector-ref ex 0))
                                              (cons 'start (or fs 0))
                                              (cons 'end (or fe 0))))))
                           (vector-set! (vector-ref owner-h 7) 7 ck-obj)))))
                    ((OrgKeywordRawValue)
                     (when (and (pair? rest) (eq? (vector-ref (car rest) 0) 'OrgKeyword) fs fe)
                       (vector-set! (vector-ref (car rest) 7) 1
                                    (string-trim (utf8-slice-bytes bytes fs fe)))))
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
                       (when (and (string? k)
                                  (pair? rest)
                                  (eq? (vector-ref (car rest) 0) 'OrgPropertyDrawer)
                                  (pair? (cdr rest)))
                         (let ((owner (cadr rest))
                               (kv (cons k v)))
                           (cond
                             ((eq? (vector-ref owner 0) 'OrgSection)
                              (let ((sex (vector-ref owner 7)))
                                (vector-set! sex 5 (cons kv (vector-ref sex 5)))))
                             ((eq? (vector-ref owner 0) 'OrgFile)
                              (set! root-props-rev (cons kv root-props-rev))))))))
                    ((OrgPlanningValue)
                     (let ((pl (find-stack-tag rest 'OrgPlanning)))
                       (when (and pl fs fe)
                         (let ((plex (vector-ref pl 7)))
                           (vector-set! plex 1
                                        (cons (string-trim (utf8-slice-bytes bytes fs fe))
                                              (vector-ref plex 1)))))))
                    ((OrgTimestampActive OrgTimestampInactive)
                     (let ((pl (find-stack-tag rest 'OrgPlanning)))
                       (when pl
                         (let ((ts-obj (object<-alist
                                        (list (cons 'years (reverse (vector-ref ex 0)))
                                              (cons 'months (reverse (vector-ref ex 1)))
                                              (cons 'days (reverse (vector-ref ex 2)))
                                              (cons 'hours (reverse (vector-ref ex 3)))
                                              (cons 'minutes (reverse (vector-ref ex 4)))
                                              (cons 'has-range? (vector-ref ex 5))
                                              (cons 'has-time-range? (vector-ref ex 6)))))
                               (plex (vector-ref pl 7)))
                           (vector-set! plex 2 (cons ts-obj (vector-ref plex 2)))))))
                    ((OrgPlanning)
                     (when (and (pair? rest)
                                (let ((ptag (vector-ref (car rest) 0)))
                                  (or (eq? ptag 'OrgSection) (eq? ptag 'OrgInlinetask))))
                       (let ((plan-obj (object<-alist
                                        (list (cons 'keys (reverse (vector-ref ex 0)))
                                              (cons 'values (reverse (vector-ref ex 1)))
                                              (cons 'timestamps (reverse (vector-ref ex 2)))))))
                         (vector-set! (vector-ref (car rest) 7) 6 plan-obj))))
                    ((SourceHeaderArgument)
                     (let ((sb (find-stack-tag rest 'OrgSourceBlock))
                           (k (vector-ref ex 0)))
                       (when (and sb (string? k) fs fe)
                         (let ((sbex (vector-ref sb 7)))
                           (vector-set! sbex 1 (cons k (vector-ref sbex 1)))
                           (vector-set! sbex 2 (cons (string-trim (utf8-slice-bytes bytes fs fe))
                                                     (vector-ref sbex 2)))))))
                    ((OrgBlockBodyLine)
                     (when (and fs fe)
                       (let ((sb (find-stack-tag rest 'OrgSourceBlock)))
                         (when sb
                           (let ((sbex (vector-ref sb 7)))
                             (vector-set! sbex 3 (cons (cons fs fe) (vector-ref sbex 3))))))))
                    ((OrgLinkDescription)
                     (let ((lk (find-stack-tag rest 'OrgLink)))
                       (when (and lk fs fe)
                         (vector-set! (vector-ref lk 7) 1
                                      (utf8-slice-bytes bytes fs fe)))))))))))))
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
      (object<-alist
       (list
        (cons 'bytes bytes)
        (cons 'root-props (reverse root-props-rev))
        (cons 'headlines
              (map (lambda (f)
                     (let* ((ex (vector-ref f 7))
                            (raw-title (vector-ref ex 2)))
                       (let-values (((todo-kw todo-type prio clean-title)
                                     (parse-headline-title-parts raw-title todo-tbl done-tbl)))
                         (object<-alist
                          (list (cons 'id (vector-ref f 1))
                                (cons 'parent-headline-id (vector-ref f 4))
                                (cons 'kind (vector-ref ex 0))
                                (cons 'level (vector-ref ex 1))
                                (cons 'title clean-title)
                                (cons 'source-title (vector-ref ex 3))
                                (cons 'todo-keyword todo-kw)
                                (cons 'todo-type todo-type)
                                (cons 'priority prio)
                                (cons 'tags (vector-ref ex 4))
                                (cons 'properties (reverse (vector-ref ex 5)))
                                (cons 'planning (vector-ref ex 6))
                                (cons 'cookie (vector-ref ex 7))
                                (cons 'start (or (vector-ref f 5) 0))
                                (cons 'end (or (vector-ref f 6) 0)))))))
                   (reverse headlines-pre-rev)))
        (cons 'cookies
              (map (lambda (f)
                     (let ((ex (vector-ref f 7)))
                       (object<-alist
                        (list (cons 'headline-id (vector-ref (vector-ref ex 1) 1))
                              (cons 'value (vector-ref ex 0))
                              (cons 'start (or (vector-ref f 5) 0))
                              (cons 'end (or (vector-ref f 6) 0))))))
                   (reverse cookies-pre-rev)))
        (cons 'drawers-and-specials
              (map (lambda (f)
                     (let ((ex (vector-ref f 7)))
                       (object<-alist
                        (list (cons 'id (vector-ref f 1))
                              (cons 'parent-id (vector-ref f 2))
                              (cons 'parent-kind (vector-ref f 3))
                              (cons 'headline-id (vector-ref f 4))
                              (cons 'kind (vector-ref ex 0))
                              (cons 'name (vector-ref ex 1))
                              (cons 'start (or (vector-ref f 5) 0))
                              (cons 'end (or (vector-ref f 6) 0))))))
                   (reverse drawers-pre-rev)))
        (cons 'items
              (map (lambda (f)
                     (let ((ex (vector-ref f 7)))
                       (object<-alist
                        (list (cons 'id (vector-ref f 1))
                              (cons 'parent-id (vector-ref f 2))
                              (cons 'headline-id (vector-ref f 4))
                              (cons 'bullet (vector-ref ex 0))
                              (cons 'tag (vector-ref ex 1))
                              (cons 'checkbox (vector-ref ex 2))
                              (cons 'start (or (vector-ref f 5) 0))
                              (cons 'end (or (vector-ref f 6) 0))))))
                   (reverse items-pre-rev)))
        (cons 'keywords
              (map (lambda (f)
                     (let ((ex (vector-ref f 7)))
                       (object<-alist
                        (list (cons 'id (vector-ref f 1))
                              (cons 'parent-id (vector-ref f 2))
                              (cons 'headline-id (vector-ref f 4))
                              (cons 'key (vector-ref ex 0))
                              (cons 'value (vector-ref ex 1))
                              (cons 'start (or (vector-ref f 5) 0))
                              (cons 'end (or (vector-ref f 6) 0))))))
                   (reverse keywords-pre-rev)))
        (cons 'src-blocks
              (map (lambda (f)
                     (let ((ex (vector-ref f 7)))
                       (object<-alist
                        (list (cons 'id (vector-ref f 1))
                              (cons 'parent-id (vector-ref f 2))
                              (cons 'headline-id (vector-ref f 4))
                              (cons 'language (vector-ref ex 0))
                              (cons 'argument-keys (reverse (vector-ref ex 1)))
                              (cons 'argument-raws (reverse (vector-ref ex 2)))
                              (cons 'raw-body (join-body-spans bytes (reverse (vector-ref ex 3))))
                              (cons 'start (or (vector-ref f 5) 0))
                              (cons 'end (or (vector-ref f 6) 0))))))
                   (reverse src-blocks-pre-rev)))
        (cons 'links
              (map (lambda (f)
                     (let ((ex (vector-ref f 7)))
                       (object<-alist
                        (list (cons 'id (vector-ref f 1))
                              (cons 'parent-id (vector-ref f 2))
                              (cons 'headline-id (vector-ref f 4))
                              (cons 'path (vector-ref ex 0))
                              (cons 'description (vector-ref ex 1))
                              (cons 'start (or (vector-ref f 5) 0))
                              (cons 'end (or (vector-ref f 6) 0))))))
                   (reverse links-pre-rev))))))))
