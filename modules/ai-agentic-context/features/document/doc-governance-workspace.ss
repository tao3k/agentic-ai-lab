;;; -*- Gerbil -*-
;;; SPDX-FileCopyrightText: 2026 tao3k team and Contributors
;;; SPDX-License-Identifier: Apache-2.0 AND LGPL-2.1-or-later

;;; Boundary: confined workspace Org document governance scanner decoupled
;;; from `arch-audit`, `readme-projector`, `org-modularize`, and `repo-contracts`.
;;; Security invariants:
;;;   - Rejects symlinks at EVERY path segment (never follows symlinks).
;;;   - Enforces a 1 MiB file size cap (`1048576` bytes).
;;;   - Enforces TOCTOU double-read invariance on every read `.org` document.
;;;   - Contains ZERO repository-specific names or paths (pure reusable library).
;;;   - Produces immutable POO receipts with `action-authority?: #f`.

(import (only-in :clan/poo/object .ref .slot? object<-alist)
        (only-in :std/list/list any every filter)
        (only-in :std/misc/ports read-all-as-string)
        (only-in :std/string/misc string-prefix? string-suffix?)
        "confined-fs.ss"
        "func.ss")

(export org-doc-collect-repo-entries
        org-doc-evaluate-confined-entry
        org-doc-build-repo-receipt
        org-doc-validate-repo-workspace
        org-doc-validate-governance-workspace
        org-doc-receipt-rule-breakdown)

(def +max-org-doc-bytes+ 1048576)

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

(def (rel-path-excluded? (rel : :string) (exclude-prefixes : :list)) => :boolean
  (if (any (lambda (prefix)
             (or (string=? rel prefix)
                 (string-prefix? (string-append prefix "/") rel)))
           exclude-prefixes)
    #t #f))

(def (org-file-selected? (name : :string) filename-filter) => :boolean
  (if (string? filename-filter)
    (string=? name filename-filter)
    (if (string-suffix? ".org" name) #t #f)))

;; Collect confined entries: list of `(list kind rel abs-path size)` where
;; `kind` is `'symlink` or `'regular`, preserving deterministic sorted order.
(def (scan-confined-org-entries contract-profile abs-dir rel-dir)
  (let ((entries (list-sort string<? (directory-files abs-dir)))
        (filename-filter (if (.slot? contract-profile 'filename-filter)
                           (.ref contract-profile 'filename-filter)
                           #f))
        (exclude-prefixes (if (.slot? contract-profile 'exclude-prefixes)
                            (.ref contract-profile 'exclude-prefixes)
                            '())))
    (let loop ((rest entries) (acc '()))
      (if (null? rest)
        (reverse acc)
        (let* ((name (car rest))
               (full (path-expand name abs-dir))
               (rel (if (string-empty? rel-dir) name (string-append rel-dir "/" name)))
               (info (file-info full #f))
               (kind (file-info-type info)))
          (cond
            ((or (member name +ignored-dir-names+)
                 (rel-path-excluded? rel exclude-prefixes))
             (loop (cdr rest) acc))
            ((eq? kind 'symbolic-link)
             (if (org-file-selected? name filename-filter)
               (loop (cdr rest) (cons (list 'symlink rel full 0) acc))
               (loop (cdr rest) acc)))
            ((eq? kind 'directory)
             (let ((sub (scan-confined-org-entries contract-profile full rel)))
               (loop (cdr rest) (append (reverse sub) acc))))
            ((and (eq? kind 'regular) (org-file-selected? name filename-filter))
             (loop (cdr rest) (cons (list 'regular rel full (file-info-size info)) acc)))
            (else
             (loop (cdr rest) acc))))))))

(def (org-doc-collect-repo-entries contract-profile (workspace-root : :string))
  (let ((norm-root (path-normalize workspace-root)))
    (unless (and (file-exists? norm-root)
                 (eq? (file-info-type (file-info norm-root #f)) 'directory))
      (error "document governance workspace root must be a real directory" workspace-root))
    (apply append
           (map (lambda (rel-root)
                  (let ((abs-root (verify-confined-root-dir! norm-root rel-root)))
                    (scan-confined-org-entries contract-profile abs-root rel-root)))
                (.ref contract-profile 'roots)))))

(def (org-doc-evaluate-confined-entry contract-profile entry
                                      extra-rules: (extra-rules : :list := '()))
  (let ((kind (car entry))
        (rel (cadr entry))
        (full (caddr entry))
        (size (cadddr entry)))
    (cond
      ((eq? kind 'symlink)
       (make-boundary-error-receipt
         contract-profile rel
         "org.workspace-symlink"
         "symlink encountered inside governed Org documentation tree"
         "Replace symlink with a regular file or move outside governed roots"))
      ((> size +max-org-doc-bytes+)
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

(def (org-doc-build-repo-receipt contract-profile (receipts : :list))
  (let* ((total (length receipts))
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
           (cons 'roots (.ref contract-profile 'roots))
           (cons 'total-documents total)
           (cons 'clean-documents clean-count)
           (cons 'violating-documents violating)
           (cons 'total-errors total-errors)
           (cons 'total-warnings total-warnings)
           (cons 'passed? passed?)
           (cons 'rule-breakdown (org-doc-receipt-rule-breakdown receipts))
           (cons 'receipts receipts)
           (cons 'action-authority? #f)))))

(def (org-doc-validate-repo-workspace contract-profile
                                      (workspace-root : :string)
                                      extra-rules: (extra-rules : :list := '()))
  (let* ((entries (org-doc-collect-repo-entries contract-profile workspace-root))
         (receipts (map (lambda (e)
                          (org-doc-evaluate-confined-entry contract-profile e
                                                           extra-rules: extra-rules))
                        entries)))
    (org-doc-build-repo-receipt contract-profile receipts)))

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
