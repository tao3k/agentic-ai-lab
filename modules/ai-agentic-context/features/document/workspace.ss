;;; -*- Gerbil -*-
;;; SPDX-FileCopyrightText: 2026 tao3k team and Contributors
;;; SPDX-License-Identifier: Apache-2.0 AND LGPL-2.1-or-later

;;; Boundary: explicit workspace-confined filesystem scanner for
;;; `(ai-agentic-context +document)`.
;;; Security invariants:
;;;   - Rejects symlinks at EVERY path segment (never follows symlinks).
;;;   - Enforces a 1 MiB file size cap (`1048576` bytes).
;;;   - Enforces TOCTOU double-read invariance on every read `.org` document.
;;;   - Contains ZERO repository-specific names or paths (pure reusable library).
;;;   - Produces immutable POO receipts with `action-authority?: #f`.

(import (only-in :clan/poo/object .o .ref object<-alist)
        (only-in :std/list/list every filter)
        (only-in :std/misc/ports read-all-as-string)
        (only-in :std/string/misc string-suffix? string-trim)
        "func.ss")

(export org-doc-validate-repo-workspace
        org-doc-validate-governance-workspace
        org-doc-receipt-rule-breakdown)

(def +max-org-doc-bytes+ 1048576)

(def +ignored-dir-names+
  '(".git" ".gerbil" ".jj" "node_modules" "target" "_build"))

(def (strip-trailing-slash-local (path : :string))
  (let ((n (string-length path)))
    (if (and (> n 0) (char=? (string-ref path (- n 1)) #\/))
      (strip-trailing-slash-local (substring path 0 (- n 1)))
      path)))

(def (verify-confined-root-dir! (workspace-root : :string) (rel-root : :string))
  (let* ((clean (strip-trailing-slash-local (string-trim rel-root)))
         (segs (filter (lambda (s) (not (string-empty? s)))
                       (string-split clean #\/))))
    (when (or (null? segs)
              (char=? (string-ref clean 0) #\/)
              (any-segment-escape? segs))
      (error "document governance root escapes workspace confinement" rel-root))
    (let loop ((rest segs) (cur workspace-root))
      (if (null? rest)
        cur
        (let* ((seg (car rest))
               (next (path-expand seg cur)))
          (unless (file-exists? next)
            (error "document governance root does not exist" rel-root next))
          (let ((kind (file-info-type (file-info next #f))))
            (unless (eq? kind 'directory)
              (error "document governance root segment must be a real non-symlink directory"
                     rel-root seg kind))
            (loop (cdr rest) next)))))))

(def (any-segment-escape? segs) => :boolean
  (cond
    ((null? segs) #f)
    ((or (string=? (car segs) "..") (string=? (car segs) ".")) #t)
    (else (any-segment-escape? (cdr segs)))))

(def (make-boundary-error-receipt contract-profile rel-path rule-id msg fix)
  (let ((mode (.ref contract-profile 'mode)))
    (object<-alist
     (list (cons 'kind 'context.org-doc-receipt.v1)
           (cons 'rel-path rel-path)
           (cons 'owner-repo (.ref contract-profile 'owner-repo))
           (cons 'mode mode)
           (cons 'doc-kind #f)
           (cons 'status #f)
           (cons 'passed? (not (eq? mode 'enforce)))
           (cons 'clean? #f)
           (cons 'error-count 1)
           (cons 'warning-count 0)
           (cons 'diagnostics
                 (list (org-doc-diagnostic rule-id 'error msg
                                           fix: fix
                                           path: rel-path)))
           (cons 'action-authority? #f)))))

(def (scan-confined-org-receipts contract-profile abs-dir rel-dir extra-rules)
  (let ((entries (list-sort string<? (directory-files abs-dir))))
    (let loop ((rest entries) (acc '()))
      (if (null? rest)
        (reverse acc)
        (let* ((name (car rest))
               (full (path-expand name abs-dir))
               (rel (if (string-empty? rel-dir) name (string-append rel-dir "/" name)))
               (info (file-info full #f))
               (kind (file-info-type info)))
          (cond
            ((member name +ignored-dir-names+)
             (loop (cdr rest) acc))
            ((eq? kind 'symbolic-link)
             (if (string-suffix? ".org" name)
               (loop (cdr rest)
                     (cons (make-boundary-error-receipt
                             contract-profile rel
                             "org.workspace-symlink"
                             "symlink encountered inside governed Org documentation tree"
                             "Replace symlink with a regular file or move outside governed roots")
                           acc))
               (loop (cdr rest) acc)))
            ((eq? kind 'directory)
             (let ((sub (scan-confined-org-receipts contract-profile full rel extra-rules)))
               (loop (cdr rest) (append (reverse sub) acc))))
            ((and (eq? kind 'regular) (string-suffix? ".org" name))
             (let ((receipt
                    (cond
                      ((> (file-info-size info) +max-org-doc-bytes+)
                       (make-boundary-error-receipt
                         contract-profile rel
                         "org.file-too-large"
                         "Org document exceeds 1 MiB confined reader limit"
                         "Split oversized Org file below 1 MiB"))
                      (else
                       (let* ((first-read (call-with-input-file full read-all-as-string))
                              (second-read (call-with-input-file full read-all-as-string)))
                         (if (not (string=? first-read second-read))
                           (make-boundary-error-receipt
                             contract-profile rel
                             "org.toctou-changed"
                             "Org document changed during TOCTOU double-read"
                             "Re-run audit on a quiesced workspace")
                           (org-doc-evaluate-source contract-profile rel first-read
                                                    extra-rules: extra-rules)))))))
               (loop (cdr rest) (cons receipt acc))))
            (else
             (loop (cdr rest) acc))))))))

(def (org-doc-receipt-rule-breakdown receipts)
  (let ((counts (make-hash-table)))
    (for-each
     (lambda (r)
       (for-each
        (lambda (d)
          (let ((rid (.ref d 'rule-id)))
            (hash-put! counts rid (+ 1 (or (hash-get counts rid) 0)))))
        (.ref r 'diagnostics)))
     receipts)
    (list-sort (lambda (a b)
                 (if (= (cdr a) (cdr b))
                   (string<? (car a) (car b))
                   (> (cdr a) (cdr b))))
               (hash->list counts))))

(def (org-doc-validate-repo-workspace contract-profile
                                      (workspace-root : :string)
                                      extra-rules: (extra-rules : :list := '()))
  (let ((norm-root (path-normalize workspace-root)))
    (unless (and (file-exists? norm-root)
                 (eq? (file-info-type (file-info norm-root #f)) 'directory))
      (error "document governance workspace root must be a real directory" workspace-root))
    (let* ((roots (.ref contract-profile 'roots))
           (receipts
            (apply append
                   (map (lambda (rel-root)
                          (let ((abs-root (verify-confined-root-dir! norm-root rel-root)))
                            (scan-confined-org-receipts contract-profile abs-root rel-root extra-rules)))
                        roots)))
           (total (length receipts))
           (clean-count (length (filter (lambda (r) (.ref r 'clean?)) receipts)))
           (violating (- total clean-count))
           (total-errors (foldl (lambda (r acc) (+ acc (.ref r 'error-count))) 0 receipts))
           (total-warnings (foldl (lambda (r acc) (+ acc (.ref r 'warning-count))) 0 receipts))
           (passed? (every (lambda (r) (.ref r 'passed?)) receipts)))
      (object<-alist
       (list (cons 'kind 'context.org-doc-repo-receipt.v1)
             (cons 'repo-key (.ref contract-profile 'repo-key))
             (cons 'owner-repo (.ref contract-profile 'owner-repo))
             (cons 'mode (.ref contract-profile 'mode))
             (cons 'roots roots)
             (cons 'total-documents total)
             (cons 'clean-documents clean-count)
             (cons 'violating-documents violating)
             (cons 'total-errors total-errors)
             (cons 'total-warnings total-warnings)
             (cons 'passed? passed?)
             (cons 'rule-breakdown (org-doc-receipt-rule-breakdown receipts))
             (cons 'receipts receipts)
             (cons 'action-authority? #f))))))

(def (org-doc-validate-governance-workspace compiled-governance
                                            (workspace-root : :string)
                                            extra-rules-by-repo: (extra-rules-by-repo #f))
  (let* ((order (.ref compiled-governance 'repo-order))
         (contracts (.ref compiled-governance 'contracts))
         (pairs
          (map (lambda (repo-key)
                 (let ((profile (.ref contracts repo-key))
                       (extras (if (and extra-rules-by-repo
                                        (assoc repo-key extra-rules-by-repo))
                                 (cdr (assoc repo-key extra-rules-by-repo))
                                 '())))
                   (cons repo-key
                         (org-doc-validate-repo-workspace profile workspace-root
                                                          extra-rules: extras))))
               order))
         (repo-list (map cdr pairs))
         (all-doc-receipts (apply append (map (lambda (rr) (.ref rr 'receipts)) repo-list)))
         (total (foldl (lambda (r acc) (+ acc (.ref r 'total-documents))) 0 repo-list))
         (clean (foldl (lambda (r acc) (+ acc (.ref r 'clean-documents))) 0 repo-list))
         (violating (foldl (lambda (r acc) (+ acc (.ref r 'violating-documents))) 0 repo-list))
         (errs (foldl (lambda (r acc) (+ acc (.ref r 'total-errors))) 0 repo-list))
         (warns (foldl (lambda (r acc) (+ acc (.ref r 'total-warnings))) 0 repo-list))
         (passed? (every (lambda (r) (.ref r 'passed?)) repo-list)))
    (object<-alist
     (list (cons 'kind 'context.org-doc-workspace-receipt.v1)
           (cons 'workspace-root (path-normalize workspace-root))
           (cons 'repo-order order)
           (cons 'repo-receipts (object<-alist pairs))
           (cons 'total-documents total)
           (cons 'clean-documents clean)
           (cons 'violating-documents violating)
           (cons 'total-errors errs)
           (cons 'total-warnings warns)
           (cons 'passed? passed?)
           (cons 'rule-breakdown (org-doc-receipt-rule-breakdown all-doc-receipts))
           (cons 'action-authority? #f)))))
