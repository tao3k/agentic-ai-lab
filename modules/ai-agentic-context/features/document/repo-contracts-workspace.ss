;;; -*- Gerbil -*-
;;; SPDX-FileCopyrightText: 2026 tao3k team and Contributors
;;; SPDX-License-Identifier: Apache-2.0 AND LGPL-2.1-or-later

;;; Boundary: confined workspace drivers for repository-level Scheme contracts
;;; (license/REUSE, version/ABI, namespace/proof-pin, Scheme & Org modularity).
;;; Invariant: ZERO repository-specific hardcoding; every target path, license
;;; expression, and threshold is declared in L1 JSON via `RepoContractsConfigContract`.

(import (only-in :clan/poo/object .ref .slot? object<-alist)
        (only-in :std/list/list any every filter filter-map)
        (only-in :std/misc/ports read-all-as-string read-all-as-u8vector)
        (only-in :std/misc/process run-process)
        (only-in :std/string/misc string-trim string-prefix? string-suffix? string-contains)
        (only-in :clan/poo/support/json json<-string)
        "repo-contracts.ss")

(export org-repo-audit-license-workspace
        org-repo-audit-version-workspace
        org-repo-audit-namespace-workspace
        org-repo-audit-scheme-modularity-workspace
        org-repo-audit-org-modularity-workspace
        org-repo-audit-all-contracts-workspace)

(def +modularity-skip-dirs+
  '(".gerbil" ".lake" ".git" "__pycache__" "node_modules" ".jj" "target"))

(def (confined-regular-file? (p : :string)) => :boolean
  (and (file-exists? p)
       (eq? (file-info-type (file-info p #f)) 'regular)))

(def (confined-directory? (p : :string)) => :boolean
  (and (file-exists? p)
       (eq? (file-info-type (file-info p #f)) 'directory)))

(def (read-bytes-prefix-into (abs-path : :string) (buf : :u8vector))
  (call-with-input-file abs-path
    (lambda (port)
      (read-subu8vector buf 0 (u8vector-length buf) port))))

(def (read-utf8-full (abs-path : :string))
  (with-catch
    (lambda (_err) 'non-utf8)
    (lambda ()
      (call-with-input-file abs-path read-all-as-string))))

(def (run-git-lines (workspace-root : :string) (args : :list))
  (let ((out (run-process (cons "git" args)
                          directory: workspace-root
                          coprocess: read-all-as-string)))
    (filter (lambda (ln) (not (string-empty? ln)))
            (string-split out #\newline))))

(def (git-workspace-snapshot (workspace-root : :string))
  (let* ((stage-lines (run-git-lines workspace-root '("ls-files" "--stage")))
         (submodules '())
         (submodule-revs (make-hash-table)))
    (for-each
     (lambda (ln)
       (let ((tab-idx (string-find-pos ln "\t")))
         (when (fixnum? tab-idx)
           (let* ((meta (substring ln 0 tab-idx))
                  (path (substring ln (+ tab-idx 1) (string-length ln)))
                  (parts (filter (lambda (s) (not (string-empty? s)))
                                 (string-split meta #\space))))
             (when (and (>= (length parts) 2) (string=? (car parts) "160000"))
               (set! submodules (cons path submodules))
               (hash-put! submodule-revs path (cadr parts)))))))
     stage-lines)
    (let* ((sub-list (list-sort string<? submodules))
           (raw-files (run-git-lines workspace-root '("ls-files" "--cached" "--others" "--exclude-standard")))
           (seen (make-hash-table))
           (files '()))
      (for-each
       (lambda (rel)
         (unless (or (hash-key? seen rel)
                     (any (lambda (sub)
                            (or (string=? rel sub)
                                (string-prefix? (string-append sub "/") rel)))
                          sub-list))
           (let ((abs (path-expand rel workspace-root)))
             (when (confined-regular-file? abs)
               (hash-put! seen rel #t)
               (set! files (cons rel files))))))
       raw-files)
      (object<-alist
       (list (cons 'files (list-sort string<? files))
             (cons 'submodules sub-list)
             (cons 'submodule-revs submodule-revs))))))

(def (path-basename-local (rel : :string))
  (let ((parts (string-split rel #\/)))
    (if (null? parts) "" (car (reverse parts)))))

(def (has-log-suffix? (rel : :string)) => :boolean
  (let ((base (path-basename-local rel)))
    (or (string-suffix? ".log" base)
        (if (string-contains base ".log.") #t #f))))

(def (u8vector-equal? a b)
  (and (u8vector? a) (u8vector? b)
       (= (u8vector-length a) (u8vector-length b))
       (let loop ((i 0) (n (u8vector-length a)))
         (cond
           ((>= i n) #t)
           ((not (= (u8vector-ref a i) (u8vector-ref b i))) #f)
           (else (loop (+ i 1) n))))))

;; ---------------------------------------------------------------------------
;; 1. License & REUSE Contract Audit
;; ---------------------------------------------------------------------------

(def (org-repo-audit-license-workspace config (workspace-root : :string)
                                       snapshot: (snapshot #f))
  (let* ((norm-root (path-normalize workspace-root))
         (snap (or snapshot (git-workspace-snapshot norm-root)))
         (files (.ref snap 'files))
         (submodules (.ref snap 'submodules))
         (expr (.ref config 'license-expression))
         (copyright (.ref config 'copyright-text))
         (reuse-file (.ref config 'reuse-file))
         (license-tag (string-append "SPDX-License-Identifier: " expr))
         (copyright-tag (string-append "SPDX-FileCopyrightText: " copyright))
         (errors '()))
    (def (add-err! msg) (set! errors (cons msg errors)))
    ;; 1. Forbid committed .log execution artifacts
    (for-each
     (lambda (rel)
       (when (has-log-suffix? rel)
         (add-err! (string-append rel ": execution log must remain a local or CI artifact"))))
     files)
    ;; 2. Parse REUSE.toml & validate every file's SPDX/REUSE coverage
    (let* ((reuse-abs (path-expand reuse-file norm-root))
           (patterns
            (if (not (confined-regular-file? reuse-abs))
              (begin
                (add-err! (string-append reuse-file ": missing REUSE annotation file"))
                '())
              (let ((res (audit-reuse-toml-text reuse-file
                                                (call-with-input-file reuse-abs read-all-as-string)
                                                copyright expr '())))
                (for-each add-err! (.ref res 'errors))
                (.ref res 'patterns))))
           (annotated-match? (compile-glob-set-matcher patterns))
           (license-tag-bytes (string->utf8 license-tag))
           (copyright-tag-bytes (string->utf8 copyright-tag))
           (hdr-buf (make-u8vector 8192)))
      (for-each
       (lambda (rel)
         (unless (annotated-match? rel)
           (let* ((abs (path-expand rel norm-root))
                  (n (read-bytes-prefix-into abs hdr-buf))
                  (inline? (and (u8vector-contains-ascii? hdr-buf n license-tag-bytes)
                                (u8vector-contains-ascii? hdr-buf n copyright-tag-bytes))))
             (unless inline?
               (add-err! (string-append rel ": missing SPDX header or REUSE annotation"))))))
       files))
    ;; 3. Canonical license texts & root LICENSE
    (for-each
     (lambda (spec)
       (let* ((rel (.ref spec 'path))
              (markers (.ref spec 'markers))
              (abs (path-expand rel norm-root)))
         (if (not (confined-regular-file? abs))
           (add-err! (string-append rel ": missing canonical license text"))
           (let ((txt (call-with-input-file abs read-all-as-string)))
             (for-each
              (lambda (m)
                (unless (string-contains txt m)
                  (add-err! (string-append rel ": missing '" m "'"))))
              markers)))))
     (.ref config 'canonical-license-files))
    (let ((root-lic-abs (path-expand "LICENSE" norm-root)))
      (if (not (confined-regular-file? root-lic-abs))
        (add-err! "LICENSE: missing root LICENSE")
        (let* ((txt (call-with-input-file root-lic-abs read-all-as-string))
               (top3 (let ((ls (string-split txt #\newline)))
                       (string-join (let take3 ((r ls) (k 0) (acc '()))
                                      (if (or (null? r) (= k 3)) (reverse acc)
                                          (take3 (cdr r) (+ k 1) (cons (car r) acc))))
                                    "\n"))))
          (unless (string-contains top3 license-tag)
            (add-err! "LICENSE: invalid SPDX expression"))
          (unless (string-contains txt (.ref config 'root-license-and-marker))
            (add-err! "LICENSE: AND semantics are not explicit")))))
    ;; 4. Cargo.toml / pyproject.toml / package.json license metadata
    (for-each
     (lambda (rel)
       (let* ((parts (string-split rel #\/))
              (base (path-basename-local rel))
              (fixture? (member "fixtures" parts))
              (scenario-data? (and (member "scenarios" parts)
                                   (or (member "inputs" parts) (member "expected" parts))))
              (abs (path-expand rel norm-root)))
         (cond
           ((and (string=? base "Cargo.toml") (not fixture?) (not scenario-data?))
            (for-each add-err!
                      (audit-cargo-toml-license rel (call-with-input-file abs read-all-as-string) expr)))
           ((and (string=? base "pyproject.toml") (not fixture?))
            (for-each add-err!
                      (audit-pyproject-toml-license rel (call-with-input-file abs read-all-as-string) expr)))
           ((and (string=? base "package.json") (not fixture?))
            (for-each add-err!
                      (audit-package-json-license rel (call-with-input-file abs read-all-as-string) expr))))))
     files)
    ;; 5. Byte-identical published LICENSE copies
    (let ((canon-abs (path-expand "LICENSE" norm-root)))
      (when (confined-regular-file? canon-abs)
        (let ((expected-bytes (call-with-input-file canon-abs read-all-as-u8vector)))
          (for-each
           (lambda (rel)
             (let ((abs (path-expand rel norm-root)))
               (cond
                 ((not (confined-regular-file? abs))
                  (add-err! (string-append rel ": missing published LICENSE copy")))
                 ((not (u8vector-equal? (call-with-input-file abs read-all-as-u8vector) expected-bytes))
                  (add-err! (string-append rel ": must exactly match LICENSE"))))))
           (.ref config 'published-license-copies)))))
    (let ((ordered (reverse errors)))
      (object<-alist
       (list (cons 'kind 'context.repo-license-receipt.v1)
             (cons 'file-count (length files))
             (cons 'submodule-count (length submodules))
             (cons 'license-expression expr)
             (cons 'errors ordered)
             (cons 'passed? (null? ordered))
             (cons 'action-authority? #f))))))

;; ---------------------------------------------------------------------------
;; 2. Version & ABI Contract Audit
;; ---------------------------------------------------------------------------

(def (org-repo-audit-version-workspace config (workspace-root : :string))
  (let* ((norm-root (path-normalize workspace-root))
         (ver-abs (path-expand (.ref config 'version-file) norm-root))
         (errors '()))
    (def (add-err! msg) (set! errors (cons msg errors)))
    (def (expect! label actual expected)
      (unless (equal? actual expected)
        (add-err! (string-append label ": expected " (object->string expected)
                                 ", found " (object->string actual)))))
    (if (not (confined-regular-file? ver-abs))
      (object<-alist
       (list (cons 'kind 'context.repo-version-receipt.v1)
             (cons 'version "")
             (cons 'errors (list "VERSION file is missing"))
             (cons 'passed? #f)
             (cons 'action-authority? #f)))
      (let ((sv (parse-semver (call-with-input-file ver-abs read-all-as-string))))
        (if (not sv)
          (object<-alist
           (list (cons 'kind 'context.repo-version-receipt.v1)
                 (cons 'version "")
                 (cons 'errors (list "VERSION must contain one canonical semantic version"))
                 (cons 'passed? #f)
                 (cons 'action-authority? #f)))
          (let ((version (car sv))
                (major (cadr sv))
                (minor (caddr sv)))
            ;; TOML manifests
            (for-each
             (lambda (spec)
               (let* ((rel (.ref spec 'path))
                      (keys (.ref spec 'keys))
                      (abs (path-expand rel norm-root)))
                 (if (not (confined-regular-file? abs))
                   (add-err! (string-append rel ": missing manifest"))
                   (let ((res (with-catch
                                (lambda (e) (cons 'err (with-output-to-string (lambda () (display-exception e)))))
                                (lambda () (cons 'ok (parse-toml (call-with-input-file abs read-all-as-string)))))))
                     (if (eq? (car res) 'err)
                       (add-err! (string-append rel ": " (string-trim (cdr res))))
                       (expect! rel (toml-nested-ref (cdr res) keys) version))))))
             (.ref config 'toml-version-targets))
            ;; JSON manifests
            (for-each
             (lambda (spec)
               (let* ((rel (.ref spec 'path))
                      (label (.ref spec 'label))
                      (keys (.ref spec 'keys))
                      (abs (path-expand rel norm-root)))
                 (if (not (confined-regular-file? abs))
                   (add-err! (string-append rel ": missing JSON manifest"))
                   (let ((res (with-catch
                                (lambda (e) (cons 'err (with-output-to-string (lambda () (display-exception e)))))
                                (lambda () (cons 'ok (json<-string (call-with-input-file abs read-all-as-string)))))))
                     (if (eq? (car res) 'err)
                       (add-err! (string-append rel ": " (string-trim (cdr res))))
                       (expect! label (toml-nested-ref (cdr res) keys) version))))))
             (.ref config 'json-version-targets))
            ;; pkg-config version
            (let* ((pc-rel (.ref config 'pkgconfig-file))
                   (pc-abs (path-expand pc-rel norm-root)))
              (if (not (confined-regular-file? pc-abs))
                (add-err! (string-append pc-rel ": missing pkg-config file"))
                (let ((got (extract-line-prefix-value (call-with-input-file pc-abs read-all-as-string) "Version:")))
                  (if got
                    (expect! "runtime-v0 pkg-config" got version)
                    (add-err! "runtime-v0 pkg-config: version declaration is absent")))))
            ;; Scheme ABI schema via native Scheme `(read)` AST
            (let* ((ss-rel (.ref config 'scheme-abi-file))
                   (ss-abs (path-expand ss-rel norm-root)))
              (if (not (confined-regular-file? ss-abs))
                (add-err! (string-append ss-rel ": missing Scheme ABI schema"))
                (let ((pair (extract-scheme-abi-pair (call-with-input-file ss-abs read-all-as-string))))
                  (if pair
                    (begin
                      (expect! "Scheme ABI major" (car pair) major)
                      (expect! "Scheme ABI minor" (cdr pair) minor))
                    (add-err! "Scheme ABI: version declaration is absent")))))
            ;; Line-prefixed ABI targets (Python, C header, vector fixtures)
            (for-each
             (lambda (spec)
               (let* ((rel (.ref spec 'path))
                      (label (.ref spec 'label))
                      (maj-pfx (.ref spec 'major-prefix))
                      (min-pfx (.ref spec 'minor-prefix))
                      (sfx (if (.slot? spec 'suffix) (.ref spec 'suffix) ""))
                      (abs (path-expand rel norm-root)))
                 (if (not (confined-regular-file? abs))
                   (add-err! (string-append rel ": missing ABI target"))
                   (let* ((txt (call-with-input-file abs read-all-as-string))
                          (gmaj (extract-line-prefix-value txt maj-pfx suffix: sfx))
                          (gmin (extract-line-prefix-value txt min-pfx suffix: sfx)))
                     (if (and gmaj (string->number gmaj))
                       (expect! (string-append label " ABI major") (string->number gmaj) major)
                       (add-err! (string-append label " ABI major: version declaration is absent")))
                     (if (and gmin (string->number gmin))
                       (expect! (string-append label " ABI minor") (string->number gmin) minor)
                       (add-err! (string-append label " ABI minor: version declaration is absent")))))))
             (.ref config 'line-abi-targets))
            (let ((ordered (reverse errors)))
              (object<-alist
               (list (cons 'kind 'context.repo-version-receipt.v1)
                     (cons 'version version)
                     (cons 'errors ordered)
                     (cons 'passed? (null? ordered))
                     (cons 'action-authority? #f))))))))))

;; ---------------------------------------------------------------------------
;; 3. Namespace & Lean Proof-Pin Contract Audit
;; ---------------------------------------------------------------------------

(def (org-repo-audit-namespace-workspace config (workspace-root : :string)
                                         snapshot: (snapshot #f))
  (let* ((norm-root (path-normalize workspace-root))
         (snap (or snapshot (git-workspace-snapshot norm-root)))
         (files (.ref snap 'files))
         (sub-revs (.ref snap 'submodule-revs))
         (matcher (build-obsolete-identity-matcher config))
         (u8-fast-check (build-obsolete-identity-u8-fast-check config))
         (ev-sfxs (.ref config 'namespace-evidence-suffixes))
         (src-sfxs (.ref config 'namespace-source-suffixes))
         (src-names (.ref config 'namespace-source-filenames))
         (errors '()))
    (for-each
     (lambda (rel)
       (unless (namespace-evidence-path? rel ev-sfxs)
         (let* ((base (path-basename-local rel))
                (scan-body? (or (member base src-names)
                                (any (lambda (sfx) (string-suffix? sfx rel)) src-sfxs)))
                (body (if scan-body?
                        (let ((raw-bytes (call-with-input-file (path-expand rel norm-root) read-all-as-u8vector)))
                          ;; Zero UTF-8 decode when raw bytes contain neither obsolete stem nor prefix
                          (if (u8-fast-check raw-bytes)
                            (let ((r (read-utf8-full (path-expand rel norm-root))))
                              (if (string? r) r #f))
                            #f))
                        #f))
                (errs (audit-namespace-path-and-text rel body matcher ev-sfxs)))
           (for-each (lambda (e) (set! errors (cons e errors))) errs))))
     files)
    ;; Lean proof pin matches Core gitlink
    (let* ((core-sub (.ref config 'proof-pin-submodule))
           (core-rev (hash-get sub-revs core-sub))
           (lf-abs (path-expand (.ref config 'proof-pin-lakefile) norm-root))
           (mf-abs (path-expand (.ref config 'proof-pin-manifest) norm-root)))
      (cond
        ((not (string? core-rev))
         (set! errors (cons (string-append "missing gitlink revision for " core-sub) errors)))
        ((or (not (confined-regular-file? lf-abs))
             (not (confined-regular-file? mf-abs)))
         (set! errors (cons "missing Lean lakefile or lake-manifest.json" errors)))
        (else
         (let ((pin-errs (audit-proof-pin-texts
                           core-rev
                           (.ref config 'proof-pin-url)
                           (.ref config 'proof-pin-package)
                           (.ref config 'proof-pin-subdir)
                           (call-with-input-file lf-abs read-all-as-string)
                           (call-with-input-file mf-abs read-all-as-string))))
           (for-each (lambda (e) (set! errors (cons e errors))) pin-errs)))))
    (let ((ordered (reverse errors)))
      (object<-alist
       (list (cons 'kind 'context.repo-namespace-receipt.v1)
             (cons 'file-count (length files))
             (cons 'errors ordered)
             (cons 'passed? (null? ordered))
             (cons 'action-authority? #f))))))

;; ---------------------------------------------------------------------------
;; 4 & 5. Scheme (.ss) & Org (.org) Line-Modularity Audits
;; ---------------------------------------------------------------------------

(def (walk-confined-by-suffix (workspace-root : :string) (roots : :list) (suffix : :string))
  (let ((found '()))
    (def (walk-dir abs-dir rel-dir)
      (when (confined-directory? abs-dir)
        (for-each
         (lambda (name)
           (let* ((full (path-expand name abs-dir))
                  (rel (if (string-empty? rel-dir) name (string-append rel-dir "/" name)))
                  (kind (file-info-type (file-info full #f))))
             (cond
               ((or (member name +modularity-skip-dirs+) (eq? kind 'symbolic-link))
                (void))
               ((eq? kind 'directory)
                (walk-dir full rel))
               ((and (eq? kind 'regular) (string-suffix? suffix name))
                (set! found (cons (cons rel full) found))))))
         (list-sort string<? (directory-files abs-dir)))))
    (for-each
     (lambda (r)
       (walk-dir (path-expand r workspace-root) r))
     roots)
    (list-sort (lambda (a b) (string<? (car a) (car b))) found)))

(def (org-repo-audit-scheme-modularity-workspace config (workspace-root : :string)
                                                 max-lines: (max-lines #f))
  (let* ((norm-root (path-normalize workspace-root))
         (threshold (or max-lines (.ref config 'scheme-max-lines)))
         (roots (.ref config 'scheme-modularity-roots))
         (files (walk-confined-by-suffix norm-root roots ".ss"))
         (oversized '()))
    (unless (> threshold 0)
      (error "scheme max-lines threshold must be > 0" threshold))
    (for-each
     (lambda (entry)
       (let* ((rel (car entry))
              (abs (cdr entry))
              (lc (count-u8vector-lines (call-with-input-file abs read-all-as-u8vector))))
         (when (> lc threshold)
           (set! oversized (cons (cons rel lc) oversized)))))
     files)
    (let ((sorted (list-sort (lambda (a b)
                               (if (= (cdr a) (cdr b))
                                 (string<? (car a) (car b))
                                 (> (cdr a) (cdr b))))
                             oversized)))
      (object<-alist
       (list (cons 'kind 'context.repo-scheme-modularity-receipt.v1)
             (cons 'threshold threshold)
             (cons 'total-files (length files))
             (cons 'oversized-count (length sorted))
             (cons 'oversized sorted)
             (cons 'passed? (null? sorted))
             (cons 'action-authority? #f))))))

(def (org-repo-audit-org-modularity-workspace config (workspace-root : :string)
                                              max-lines: (max-lines #f))
  (let* ((norm-root (path-normalize workspace-root))
         (threshold (or max-lines (.ref config 'org-max-lines)))
         (roots (.ref config 'org-modularity-roots))
         (frozen-pfxs (.ref config 'org-frozen-prefixes))
         (reuse-abs (path-expand (.ref config 'reuse-file) norm-root))
         (frozen-pats
          (if (confined-regular-file? reuse-abs)
            (.ref (audit-reuse-toml-text (.ref config 'reuse-file)
                                         (call-with-input-file reuse-abs read-all-as-string)
                                         (.ref config 'copyright-text)
                                         (.ref config 'license-expression)
                                         frozen-pfxs)
                  'frozen-patterns)
            '()))
         (files (walk-confined-by-suffix norm-root roots ".org"))
         (oversized '())
         (actionable '())
         (frozen-cnt 0))
    (unless (> threshold 0)
      (error "org max-lines threshold must be > 0" threshold))
    (for-each
     (lambda (entry)
       (let* ((rel (car entry))
              (abs (cdr entry))
              (lc (count-u8vector-lines (call-with-input-file abs read-all-as-u8vector))))
         (when (> lc threshold)
           (let ((is-frozen? (or (string-prefix? "t/qualification/" rel)
                                 (any (lambda (pat) (glob-match? pat rel)) frozen-pats))))
             (set! oversized (cons (list rel lc is-frozen?) oversized))
             (if is-frozen?
               (set! frozen-cnt (+ frozen-cnt 1))
               (set! actionable (cons (cons rel lc) actionable)))))))
     files)
    (let ((sorted-over (list-sort (lambda (a b) (> (cadr a) (cadr b))) oversized))
          (sorted-act (list-sort (lambda (a b) (> (cdr a) (cdr b))) actionable)))
      (object<-alist
       (list (cons 'kind 'context.repo-org-modularity-receipt.v1)
             (cons 'threshold threshold)
             (cons 'total-files (length files))
             (cons 'oversized-count (length sorted-over))
             (cons 'actionable-count (length sorted-act))
             (cons 'frozen-exempt-count frozen-cnt)
             (cons 'oversized sorted-over)
             (cons 'actionable sorted-act)
             (cons 'passed? (null? sorted-act))
             (cons 'action-authority? #f))))))

;; ---------------------------------------------------------------------------
;; Unified all-contracts audit (single git snapshot, 5 immutable POO receipts)
;; ---------------------------------------------------------------------------

(def (org-repo-audit-all-contracts-workspace config (workspace-root : :string))
  (let* ((norm-root (path-normalize workspace-root))
         (snap (git-workspace-snapshot norm-root))
         (lic (org-repo-audit-license-workspace config norm-root snapshot: snap))
         (ver (org-repo-audit-version-workspace config norm-root))
         (ns (org-repo-audit-namespace-workspace config norm-root snapshot: snap))
         (ss (org-repo-audit-scheme-modularity-workspace config norm-root))
         (org (org-repo-audit-org-modularity-workspace config norm-root)))
    (object<-alist
     (list (cons 'kind 'context.repo-contracts-receipt.v1)
           (cons 'workspace-root norm-root)
           (cons 'license lic)
           (cons 'version ver)
           (cons 'namespace ns)
           (cons 'scheme-modularity ss)
           (cons 'org-modularity org)
           (cons 'passed? (and (.ref lic 'passed?)
                               (.ref ver 'passed?)
                               (.ref ns 'passed?)
                               (.ref ss 'passed?)
                               (.ref org 'passed?)))
           (cons 'action-authority? #f)))))
