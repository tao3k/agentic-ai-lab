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

(import (only-in :clan/poo/object .o .ref .slot? object<-alist)
        (only-in :std/list/list any every filter filter-map)
        (only-in :std/misc/ports read-all-as-string)
        (only-in :std/string/misc string-prefix? string-suffix? string-contains string-trim)
        "func.ss"
        "readme-projector-workspace.ss"
        "arch-audit.ss")

(export org-doc-validate-repo-workspace
        org-doc-validate-governance-workspace
        org-doc-receipt-rule-breakdown
        org-module-readme-check-workspace
        org-module-readme-project-workspace!
        org-module-architecture-audit-workspace)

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

(def (scan-confined-org-receipts contract-profile abs-dir rel-dir extra-rules)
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
            ((and (eq? kind 'regular) (org-file-selected? name filename-filter))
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

;; ---------------------------------------------------------------------------
;; Confined workspace Gate 2 module architecture audit (pure Scheme + Orgize)
;; ---------------------------------------------------------------------------

(def (rel-dirname (rel : :string))
  (let ((parts (string-split rel #\/)))
    (if (or (null? parts) (null? (cdr parts)))
      ""
      (string-join (reverse (cdr (reverse parts))) "/"))))

(def (rel-basename (rel : :string))
  (let ((parts (string-split rel #\/)))
    (if (null? parts) "" (car (reverse parts)))))

(def (org-module-architecture-audit-workspace config (workspace-root : :string))
  (let* ((norm-root (path-normalize workspace-root))
         (mods-root (if (.slot? config 'modules-root) (.ref config 'modules-root) "modules"))
         (ui-root (if (.slot? config 'ui-root) (.ref config 'ui-root) ""))
         (user-path-subs (config->user-path-needles config))
         (mods-dir (verify-confined-root-dir! norm-root mods-root))
         (mod-ss-files (walk-confined-matching mods-dir "" (lambda (fn) (string-suffix? ".ss" fn))))
         (ui-files (if (and (string? ui-root) (not (string-empty? ui-root))
                            (confined-dir? (path-expand ui-root norm-root)))
                     (walk-confined-matching (verify-confined-root-dir! norm-root ui-root)
                                             ui-root
                                             (lambda (fn)
                                               (or (string-suffix? ".ss" fn)
                                                   (string-suffix? ".json" fn))))
                     '()))
         (primary-mods (discover-primary-module-rels norm-root mods-root))
         (module-dir-set (make-hash-table))
         (scanned-files 0)
         (total-procs 0)
         (viols '()))
    ;; 1. Audit all .ss files under modules-root
    (for-each
     (lambda (entry)
       (let* ((sub-rel (car entry))
              (abs-path (cdr entry))
              (full-rel (string-append mods-root "/" sub-rel))
              (role (rel-basename sub-rel))
              (mod-rel (rel-dirname sub-rel))
              (src (call-with-input-file abs-path read-all-as-string))
              (res (org-arch-audit-scheme-source full-rel role src config mod-rel: mod-rel)))
         (when (string=? role "interface.ss")
           (hash-put! module-dir-set mod-rel #t))
         (set! scanned-files (+ scanned-files 1))
         (set! total-procs (+ total-procs (.ref res 'procedure-count)))
         (for-each (lambda (v) (set! viols (cons v viols))) (.ref res 'violations))))
     mod-ss-files)
    ;; 2. Audit ui-root .ss and .json files for hardcoded user paths (Rule 4a)
    (for-each
     (lambda (entry)
       (let* ((rel (car entry))
              (abs-path (cdr entry))
              (src (call-with-input-file abs-path read-all-as-string))
              (leaks (org-arch-audit-text-leaks rel src user-path-subs "Rule-4a:hardcoded-user-path")))
         (set! scanned-files (+ scanned-files 1))
         (for-each (lambda (v) (set! viols (cons v viols))) leaks)))
     ui-files)
    ;; 3. Audit every primary module README.org via Orgize AST (Rule 5)
    (for-each
     (lambda (mod-rel)
       (let* ((iface-path (path-expand (string-append mods-root "/" mod-rel "/interface.ss") norm-root))
              (readme-path (path-expand (string-append mods-root "/" mod-rel "/README.org") norm-root))
              (iface-src (call-with-input-file iface-path read-all-as-string))
              (readme-src (if (confined-regular? readme-path)
                            (call-with-input-file readme-path read-all-as-string)
                            #f))
              (r-viols (org-arch-audit-module-readme mod-rel iface-src readme-src config)))
         (for-each (lambda (v) (set! viols (cons v viols))) r-viols)))
     primary-mods)
    (let ((ordered-viols (reverse viols)))
      (object<-alist
       (list (cons 'kind 'context.module-architecture-receipt.v1)
             (cons 'workspace-root norm-root)
             (cons 'scanned-files scanned-files)
             (cons 'procedures total-procs)
             (cons 'modules (hash-length module-dir-set))
             (cons 'primary-readmes (length primary-mods))
             (cons 'exemptions 0)
             (cons 'enforced-violations (length ordered-viols))
             (cons 'violations ordered-viols)
             (cons 'passed? (null? ordered-viols))
             (cons 'action-authority? #f))))))
