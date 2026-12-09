;;; -*- Gerbil -*-
;;; SPDX-FileCopyrightText: 2026 tao3k team and Contributors
;;; SPDX-License-Identifier: Apache-2.0 AND LGPL-2.1-or-later

;;; Boundary: confined workspace driver for structural Org modularization
;;; (`scan`, `packet`, `plan`, and verified `apply`).
;;; Zero `:clan/poo` dependency so standalone CI workflows can invoke it
;;; directly under stdlib `gxi`; `org-modularize-objects.ss` wraps it as POO.

(import (only-in :clan/poo/object .ref)
        (only-in :std/list/list any filter)
        (only-in :std/misc/ports read-all-as-string read-all-as-u8vector)
        (only-in :std/string/misc string-trim string-prefix? string-suffix? string-contains)
        "repo-contracts.ss"
        "org-modularize.ss")

(export org-mod-load-frozen-patterns
        org-mod-scan-workspace
        org-mod-packet-file
        org-mod-plan-file
        org-mod-apply-plan-workspace!)

(def +skip-dirs+ '(".git" ".gerbil" ".lake" ".jj" "node_modules" "__pycache__" "target"))

(def (confined-dir? (p : :string))
  (and (file-exists? p) (eq? (file-info-type (file-info p #f)) 'directory)))

(def (confined-regular? (p : :string))
  (and (file-exists? p) (eq? (file-info-type (file-info p #f)) 'regular)))

(def (walk-org-files (workspace-root : :string) (roots : :list))
  (let ((found '()))
    (def (walk abs-dir rel-dir)
      (when (confined-dir? abs-dir)
        (for-each
         (lambda (name)
           (let* ((full (path-expand name abs-dir))
                  (rel (if (string-empty? rel-dir) name (string-append rel-dir "/" name)))
                  (kind (file-info-type (file-info full #f))))
             (cond
               ((or (member name +skip-dirs+) (eq? kind 'symbolic-link)) (void))
               ((eq? kind 'directory) (walk full rel))
               ((and (eq? kind 'regular) (string-suffix? ".org" name))
                (set! found (cons (cons rel full) found))))))
         (list-sort string<? (directory-files abs-dir)))))
    (for-each
     (lambda (r)
       (let ((p (path-expand r workspace-root)))
         (cond
           ((confined-regular? p) (set! found (cons (cons r p) found)))
           ((confined-dir? p) (walk p r)))))
     roots)
    (list-sort (lambda (a b) (string<? (car a) (car b))) found)))

(def (org-mod-load-frozen-patterns (workspace-root : :string))
  (let ((reuse-path (path-expand "REUSE.toml" workspace-root)))
    (if (not (confined-regular? reuse-path))
      '()
      (let ((res (audit-reuse-toml-text "REUSE.toml"
                                        (call-with-input-file reuse-path read-all-as-string)
                                        "2026 tao3k team and Contributors"
                                        "Apache-2.0 AND LGPL-2.1-or-later"
                                        '("docs/research/agent-inference/" "t/qualification/"))))
        (.ref res 'frozen-patterns)))))

(def (basename-of (rel : :string))
  (let ((parts (string-split rel #\/)))
    (if (null? parts) rel (car (reverse parts)))))

(def (collect-inbound-refs (workspace-root : :string) (target-rel : :string) (roots : :list))
  (let* ((target-base (basename-of target-rel))
         (org-files (walk-org-files workspace-root roots))
         (refs '()))
    (for-each
     (lambda (entry)
       (let ((rel (car entry))
             (abs (cdr entry)))
         (unless (string=? rel target-rel)
           (let ((txt (call-with-input-file abs read-all-as-string)))
             (when (string-contains txt target-base)
               (let ((doc (org-mod-parse-document rel txt)))
                 (for-each
                  (lambda (sec)
                    (for-each
                     (lambda (fl)
                       (when (string-suffix? target-base (car fl))
                         (set! refs (cons (cons rel (cdr fl)) refs))))
                     (cdr (assq 'outbound-file-links sec))))
                  (cdr (assq 'sections doc)))))))))
     org-files)
    (reverse refs)))

(def (org-mod-scan-workspace (workspace-root : :string)
                             roots: (roots : :list := '("docs"))
                             max-lines: (max-lines : :fixnum := 1000))
  (let* ((norm-root (path-normalize workspace-root))
         (frozen-pats (org-mod-load-frozen-patterns norm-root))
         (org-files (walk-org-files norm-root roots))
         (oversized '())
         (actionable '())
         (frozen-cnt 0))
    (for-each
     (lambda (entry)
       (let* ((rel (car entry))
              (abs (cdr entry))
              (lc (count-u8vector-lines (call-with-input-file abs read-all-as-u8vector))))
         (when (> lc max-lines)
           (let ((frz? (org-mod-frozen-path? rel frozen-pats)))
             (set! oversized (cons (list rel lc frz?) oversized))
             (if frz?
               (set! frozen-cnt (+ frozen-cnt 1))
               (set! actionable (cons (cons rel lc) actionable)))))))
     org-files)
    (let ((sorted-over (list-sort (lambda (a b) (> (cadr a) (cadr b))) oversized))
          (sorted-act (list-sort (lambda (a b) (> (cdr a) (cdr b))) actionable)))
      (list (cons 'total-files (length org-files))
            (cons 'threshold max-lines)
            (cons 'oversized-count (length sorted-over))
            (cons 'actionable-count (length sorted-act))
            (cons 'frozen-exempt-count frozen-cnt)
            (cons 'oversized sorted-over)
            (cons 'actionable sorted-act)
            (cons 'passed? (null? sorted-act))))))

(def (resolve-rel-under-root (norm-root : :string) (target : :string))
  (let* ((abs (if (and (> (string-length target) 0) (char=? (string-ref target 0) #\/))
                (path-normalize target)
                (path-normalize (path-expand target norm-root))))
         (pfx (if (string-suffix? "/" norm-root) norm-root (string-append norm-root "/"))))
    (if (string-prefix? pfx abs)
      (cons (substring abs (string-length pfx) (string-length abs)) abs)
      (error "target Org file escapes workspace root" target norm-root))))

(def (org-mod-packet-file (workspace-root : :string)
                          (target : :string)
                          max-lines: (max-lines : :fixnum := 1000))
  (let* ((norm-root (path-normalize workspace-root))
         (pair (resolve-rel-under-root norm-root target))
         (rel (car pair))
         (abs (cdr pair))
         (txt (call-with-input-file abs read-all-as-string))
         (doc (org-mod-parse-document rel txt))
         (frozen-pats (org-mod-load-frozen-patterns norm-root))
         (frz? (org-mod-frozen-path? rel frozen-pats))
         (inbound (collect-inbound-refs norm-root rel '("docs"))))
    (org-mod-build-l0-l1-packet doc max-lines frozen?: frz? inbound-refs: inbound)))

(def (org-mod-plan-file (workspace-root : :string)
                        (target : :string)
                        max-lines: (max-lines : :fixnum := 1000))
  (let* ((norm-root (path-normalize workspace-root))
         (pair (resolve-rel-under-root norm-root target))
         (rel (car pair))
         (abs (cdr pair))
         (txt (call-with-input-file abs read-all-as-string))
         (doc (org-mod-parse-document rel txt))
         (frozen-pats (org-mod-load-frozen-patterns norm-root))
         (frz? (org-mod-frozen-path? rel frozen-pats))
         (inbound (collect-inbound-refs norm-root rel '("docs"))))
    (org-mod-build-competing-plan doc max-lines frozen?: frz? inbound-refs: inbound)))

(def (org-mod-apply-plan-workspace! (workspace-root : :string)
                                    plan
                                    (branch-id : :string)
                                    (approve-sha256 : :string)
                                    dry-run?: (dry-run? : :boolean := #f)
                                    rewrite-inbound?: (rewrite-inbound? : :boolean := #f))
  (let* ((norm-root (path-normalize workspace-root))
         (src-meta (cdr (assq 'source plan)))
         (rel (cdr (assq 'rel-path src-meta)))
         (abs (path-expand rel norm-root))
         (current-text (call-with-input-file abs read-all-as-string))
         (applied (org-mod-apply-branch-pure plan current-text branch-id approve-sha256))
         (files (cdr (assq 'files-emitted applied)))
         (anchor-map (cdr (assq 'anchor-redirect-map applied)))
         (rewritten-files '())
         (rewritten-count 0))
    (unless dry-run?
      (for-each
       (lambda (f)
         (let ((fpath (path-expand (cdr (assq 'rel-path f)) norm-root)))
           (create-directory* (path-directory fpath))
           (call-with-output-file fpath
             (lambda (port) (display (cdr (assq 'content f)) port)))))
       files)
      (when (and rewrite-inbound? (pair? anchor-map))
        (let ((umb-base (basename-of rel))
              (org-files (walk-org-files norm-root '("docs"))))
          (for-each
           (lambda (entry)
             (let ((orel (car entry))
                   (oabs (cdr entry)))
               (unless (string=? orel rel)
                 (let* ((orig (call-with-input-file oabs read-all-as-string))
                        (res (org-mod-rewrite-inbound-text orig umb-base anchor-map)))
                   (when (> (cdr res) 0)
                     (call-with-output-file oabs
                       (lambda (port) (display (car res) port)))
                     (set! rewritten-files (cons orel rewritten-files))
                     (set! rewritten-count (+ rewritten-count (cdr res))))))))
           org-files))))
    (list (cons 'files-emitted files)
          (cons 'non-blank-body-lines-conserved (cdr (assq 'non-blank-body-lines-conserved applied)))
          (cons 'rewritten-internal-links rewritten-count)
          (cons 'rewritten-inbound-files (list-sort string<? rewritten-files)))))
