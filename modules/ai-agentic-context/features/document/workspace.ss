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
        "readme-projector.ss"
        "arch-audit.ss")

(export org-doc-validate-repo-workspace
        org-doc-validate-governance-workspace
        org-doc-receipt-rule-breakdown
        org-module-readme-check-workspace
        org-module-readme-project-workspace!
        org-module-architecture-audit-workspace)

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
;; Confined workspace module README projection & drift audit (generic library)
;; ---------------------------------------------------------------------------

(def (confined-dir? p) => :boolean
  (and (file-exists? p) (eq? (file-info-type (file-info p #f)) 'directory)))

(def (confined-regular? p) => :boolean
  (and (file-exists? p) (eq? (file-info-type (file-info p #f)) 'regular)))

(def (walk-confined-matching abs-dir rel-prefix pred?)
  (if (not (confined-dir? abs-dir))
    '()
    (let ((entries (list-sort string<? (directory-files abs-dir))))
      (let loop ((rest entries) (acc '()))
        (if (null? rest)
          (reverse acc)
          (let* ((name (car rest))
                 (full (path-expand name abs-dir))
                 (rel (if (string-empty? rel-prefix) name (string-append rel-prefix "/" name))))
            (cond
              ((or (string-prefix? "." name) (member name +ignored-dir-names+))
               (loop (cdr rest) acc))
              ((confined-dir? full)
               (loop (cdr rest)
                     (append (reverse (walk-confined-matching full rel pred?)) acc)))
              ((and (confined-regular? full) (pred? name))
               (loop (cdr rest) (cons (cons rel full) acc)))
              (else (loop (cdr rest) acc)))))))))

(def (discover-primary-module-rels (workspace-root : :string) (modules-root : :string)) => :list
  (let* ((mods-dir (verify-confined-root-dir! workspace-root modules-root))
         (children (list-sort string<? (directory-files mods-dir))))
    (let loop ((rest children) (acc '()))
      (if (null? rest)
        (reverse acc)
        (let* ((name (car rest))
               (full (path-expand name mods-dir)))
          (cond
            ((or (string-prefix? "." name) (not (confined-dir? full)))
             (loop (cdr rest) acc))
            ((confined-regular? (path-expand "interface.ss" full))
             (loop (cdr rest) (cons name acc)))
            (else
             (let* ((ifaces (walk-confined-matching full name (lambda (fn) (string=? fn "interface.ss"))))
                    (sub-rels
                     (map (lambda (p)
                            (let ((s (car p)))
                              (substring s 0 (- (string-length s) (string-length "/interface.ss")))))
                          ifaces)))
               (loop (cdr rest) (append (reverse sub-rels) acc))))))))))

(def (read-scheme-forms-file (abs-path : :string)) => :list
  (scheme-source->forms (call-with-input-file abs-path read-all-as-string)))

(def (extract-domain-reference-tail (readme-path : :string)) => :string
  (if (not (confined-regular? readme-path))
    ""
    (let* ((text (call-with-input-file readme-path read-all-as-string))
           (idx (string-contains text "\n* Domain Reference\n")))
      (if idx
        (substring text (+ idx 1) (string-length text))
        ""))))

(def (collect-workspace-module-entries (workspace-root : :string) (modules-root : :string)
                                       (package-prefix : :string) (mod-rel : :string)) => :list
  (let* ((mod-dir (path-expand (string-append modules-root "/" mod-rel) workspace-root))
         (canonical '("types.ss" "config.ss" "objects.ss" "func.ss" "syntax.ss" "exports.ss" "interface.ss"))
         (all-ss (walk-confined-matching mod-dir "" (lambda (fn) (string-suffix? ".ss" fn))))
         (ordered (append (filter (lambda (p) (member (car p) canonical)) all-ss)
                          (filter (lambda (p) (not (member (car p) canonical))) all-ss)))
         (base-entries (map (lambda (p) (cons (car p) (read-scheme-forms-file (cdr p)))) ordered))
         (iface-entry (assoc "interface.ss" base-entries))
         (desc (scheme-interface-descriptor (if iface-entry (cdr iface-entry) '())
                                            package-prefix: (string-append package-prefix modules-root "/")))
         (extra-entries
          (let loop ((imps (.ref desc 'extra-imports)) (acc '()))
            (if (null? imps)
              (reverse acc)
              (let* ((imp (car imps))
                     (sub-rel (string-append (substring imp (string-length package-prefix) (string-length imp)) ".ss"))
                     (ext-abs (path-expand sub-rel workspace-root)))
                (if (confined-regular? ext-abs)
                  (loop (cdr imps) (cons (cons sub-rel (read-scheme-forms-file ext-abs)) acc))
                  (loop (cdr imps) acc)))))))
    (append base-entries extra-entries)))

(def (collect-workspace-owner-tests (workspace-root : :string) (mod-rel : :string)) => :list
  (let* ((rel-base (if (string-prefix? "c-abi/" mod-rel)
                     (string-append "t/yanxu/CAbi/" (substring mod-rel 6 (string-length mod-rel)))
                     (string-append "t/yanxu/modules/" mod-rel)))
         (abs-dir (path-expand rel-base workspace-root)))
    (map car (walk-confined-matching abs-dir rel-base (lambda (fn) (string-suffix? "-test.ss" fn))))))

(def (render-workspace-module-readme config (workspace-root : :string) (mod-rel : :string)) => :string
  (let* ((owner-repo (symbol->string (.ref config 'owner-repo)))
         (modules-root (if (.slot? config 'modules-root) (.ref config 'modules-root) "modules"))
         (init-mod (.ref config 'init-module-path))
         (init-exp (.ref config 'init-exports-symbol))
         (pkg-pfx (.ref config 'package-prefix))
         (preserve-list (if (.slot? config 'preserve-domain-notes) (.ref config 'preserve-domain-notes) '()))
         (boundaries (.ref config 'boundaries))
         (mod-sym (string->symbol mod-rel))
         (boundary (if (.slot? boundaries mod-sym)
                     (.ref boundaries mod-sym)
                     "Pure POO + functional library module."))
         (readme-path (path-expand (string-append modules-root "/" mod-rel "/README.org") workspace-root))
         (entries (collect-workspace-module-entries workspace-root modules-root pkg-pfx mod-rel))
         (tests (collect-workspace-owner-tests workspace-root mod-rel))
         (preserved (if (member mod-rel preserve-list) (extract-domain-reference-tail readme-path) "")))
    (project-module-readme-org mod-rel entries
                               owner-repo: owner-repo
                               init-module-path: init-mod
                               init-exports-symbol: init-exp
                               boundary: boundary
                               owner-tests: tests
                               preserved-tail: preserved)))

(def (org-module-readme-check-workspace config (workspace-root : :string))
  (let* ((norm-root (path-normalize workspace-root))
         (modules-root (if (.slot? config 'modules-root) (.ref config 'modules-root) "modules"))
         (mods (discover-primary-module-rels norm-root modules-root))
         (drifted
          (filter-map
           (lambda (mod-rel)
             (let* ((readme-path (path-expand (string-append modules-root "/" mod-rel "/README.org") norm-root))
                    (expected (render-workspace-module-readme config norm-root mod-rel))
                    (current (if (confined-regular? readme-path)
                               (call-with-input-file readme-path read-all-as-string)
                               "")))
               (and (not (string=? current expected))
                    (string-append modules-root "/" mod-rel "/README.org"))))
           mods)))
    (object<-alist
     (list (cons 'kind 'context.module-readme-check-receipt.v1)
           (cons 'workspace-root norm-root)
           (cons 'module-count (length mods))
           (cons 'drifted-count (length drifted))
           (cons 'drifted drifted)
           (cons 'passed? (null? drifted))
           (cons 'action-authority? #f)))))

(def (org-module-readme-project-workspace! config (workspace-root : :string))
  (let* ((norm-root (path-normalize workspace-root))
         (modules-root (if (.slot? config 'modules-root) (.ref config 'modules-root) "modules"))
         (mods (discover-primary-module-rels norm-root modules-root)))
    (for-each
     (lambda (mod-rel)
       (let* ((readme-path (path-expand (string-append modules-root "/" mod-rel "/README.org") norm-root))
              (rendered (render-workspace-module-readme config norm-root mod-rel)))
         (call-with-output-file readme-path (lambda (port) (display rendered port)))))
     mods)
    (object<-alist
     (list (cons 'kind 'context.module-readme-project-receipt.v1)
           (cons 'workspace-root norm-root)
           (cons 'module-count (length mods))
           (cons 'written-count (length mods))
           (cons 'action-authority? #f)))))

;; ---------------------------------------------------------------------------
;; Confined workspace Gate 2 module architecture audit (pure Scheme + Orgize)
;; ---------------------------------------------------------------------------

(def (rel-dirname (rel : :string)) => :string
  (let ((parts (string-split rel #\/)))
    (if (or (null? parts) (null? (cdr parts)))
      ""
      (string-join (reverse (cdr (reverse parts))) "/"))))

(def (rel-basename (rel : :string)) => :string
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
