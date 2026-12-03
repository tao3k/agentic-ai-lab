;;; -*- Gerbil -*-
;;; SPDX-FileCopyrightText: 2026 tao3k team and Contributors
;;; SPDX-License-Identifier: Apache-2.0 AND LGPL-2.1-or-later

;;; Explicit Workspace-Confined Filesystem Boundary for Declarative Org Imports
;;; (`modules/ai-agentic-context/org-contract/import-runtime.ss`).
;;;
;;; Mirrors Orgize's `directory-runtime.ss` security boundary:
;;;   - Rejects symlinks at EVERY path component (including workspace root!)
;;;   - Rejects non-regular files and files exceeding 1 MiB (`1048576` bytes)
;;;   - Enforces TOCTOU double-read invariance across the resolved import DAG
;;;   - Keeps all filesystem I/O strictly out of pure `imports.ss` & `graph-engine`!

(import (only-in :clan/poo/object .def .o .ref .slot? object?)
        (only-in :std/misc/ports read-all-as-string)
        "../funs-scope.ss"
        "elements.ss"
        "imports.ss")

(export OrgWorkspaceWritebackCommit.
        org-workspace-writeback-commit?
        make-confined-org-file-reader
        read-confined-workspace-org-digest
        resolve-org-import-graph-from-workspace
        verify-workspace-org-cas-preconditions
        atomic-write-confined-org-file!
        commit-governed-org-writeback-to-workspace!)

(def digest agentic-ai-lab-ai-agentic-context-digest)

(.def OrgWorkspaceWritebackCommit.
  (kind := 'agentic-ai-lab.ai-agentic-context.org-workspace-writeback-commit.v1)
  (atomic-rename? := #t))

(def (org-workspace-writeback-commit? v) => :boolean
  (if (and (object? v)
           (.slot? v 'kind)
           (eq? (.ref v 'kind) 'agentic-ai-lab.ai-agentic-context.org-workspace-writeback-commit.v1)
           (.slot? v 'committed?)
           (boolean? (.ref v 'committed?))
           (.slot? v 'source-path)
           (string? (.ref v 'source-path))
           (.slot? v 'before-digest)
           (string? (.ref v 'before-digest))
           (.slot? v 'after-digest)
           (string? (.ref v 'after-digest)))
    #t
    #f))

(def (verify-regular-path-segments! workspace-root canonical-rel)
  (using ((workspace-root : :string) (canonical-rel : :string))
    (unless (eq? (file-info-type (file-info workspace-root #f)) 'directory)
    (error "Org workspace root must be a real non-symlink directory" workspace-root))
  (let ((segs (string-split canonical-rel #\/)))
    (let loop ((rest segs) (cur workspace-root))
      (let* ((seg (car rest))
             (next (path-expand seg cur))
             (is-leaf? (null? (cdr rest)))
             (info (file-info next #f))
             (kind (file-info-type info)))
        (if is-leaf?
          (begin
            (unless (eq? kind 'regular)
              (error "Confined Org import target must be a regular non-symlink file" canonical-rel kind))
            (when (> (file-info-size info) 1048576)
              (error "Org import file exceeds 1 MiB" canonical-rel))
            next)
          (begin
            (unless (eq? kind 'directory)
              (error "Confined Org import path segment must be a real non-symlink directory" canonical-rel seg kind))
            (loop (cdr rest) next))))))))

;;; Constructs a workspace-confined file reader procedure `(canonical-rel-path -> string)`
;;; that rejects symlinks, path escapes, non-regular files, and files > 1 MiB.
(def (make-confined-org-file-reader (workspace-root : :string)) => :procedure
  (let ((norm-root (path-normalize workspace-root)))
    (unless (eq? (file-info-type (file-info norm-root #f)) 'directory)
      (error "Org workspace root must be a real non-symlink directory" workspace-root))
    (lambda (raw-rel-path)
      (let* ((canonical-rel (normalize-confined-org-path "" raw-rel-path))
             (full-path (verify-regular-path-segments! norm-root canonical-rel))
             (text (call-with-input-file full-path read-all-as-string)))
        (when (> (u8vector-length (string->utf8 text)) 1048576)
          (error "Org import file exceeds 1 MiB" canonical-rel))
        text))))

;;; Resolves & contract-confirms a full transitive Org import DAG starting from
;;; `entry-rel-path` inside `workspace-root`, enforcing TOCTOU double-read
;;; invariance across every file in the closure.
(def (resolve-org-import-graph-from-workspace
      (workspace-root : :string)
      (entry-rel-path : :string)
      catalog: (catalog : :t := DefaultOrgContractCatalog)
      generation: (generation : :fixnum := 1)
      max-files: (max-files : :fixnum := 64)
      max-depth: (max-depth : :fixnum := 16)
      unique-global-ids?: (unique-global-ids? : :boolean := #t)
      extra-contract-definitions: (extra-contract-definitions :~ list? := '()))
  (let* ((reader (make-confined-org-file-reader workspace-root))
         (import-graph
          (resolve-org-import-graph
           entry-rel-path
           reader
           catalog: catalog
           generation: generation
           max-files: max-files
           max-depth: max-depth
           unique-global-ids?: unique-global-ids?
           extra-contract-definitions: extra-contract-definitions)))
    ;; TOCTOU invariance check: re-read every file in the closure and assert exact bytes!
    (for-each
     (lambda (cut)
       (let ((re-read (reader (.ref cut 'identity))))
         (unless (equal? re-read (.ref cut 'source))
           (error "Org import workspace changed during contract confirmation; obligations reopened"
                  (.ref cut 'identity)))))
     (.ref import-graph 'ordered-cuts))
    import-graph))

(def (compute-workspace-doc-digest canonical-rel text)
  (using ((canonical-rel : :string) (text : :string))
    (digest (list 'org-writeback-doc.v1 canonical-rel text))))

;;; Confined workspace read returning `(values canonical-rel full-path text doc-digest)`.
;;; Rejects symlinks at every path segment, non-regular files, escapes, and > 1 MiB.
(def (read-confined-workspace-org-digest
      (workspace-root : :string)
      (raw-rel-path : :string))
  (let* ((norm-root (path-normalize workspace-root))
         (canonical-rel (normalize-confined-org-path "" raw-rel-path))
         (full-path (verify-regular-path-segments! norm-root canonical-rel))
         (text (call-with-input-file full-path read-all-as-string)))
    (when (> (u8vector-length (string->utf8 text)) 1048576)
      (error "Org workspace file exceeds 1 MiB" canonical-rel))
    (values canonical-rel full-path text (compute-workspace-doc-digest canonical-rel text))))

(def (extract-handoff-fields handoff)
  (unless (object? handoff)
    (error "Expected OrgWritebackReceipt or Marlin org-writeback handoff object" handoff))
  (let ((k (and (.slot? handoff 'kind) (.ref handoff 'kind))))
    (cond
     ((eq? k 'agentic-ai-lab.graph-engine.org-writeback-marlin-handoff.v1)
      (let ((al (.ref handoff 'alist)))
        (def (al-ref key)
          (using (key : :symbol)
            (let ((p (and (list? al) (assq key al))))
            (and p (cdr p)))))
        (values (al-ref 'source-path)
                (al-ref 'accepted?)
                (or (and (.slot? handoff 'runtime-executed?) (.ref handoff 'runtime-executed?))
                    (al-ref 'runtime-executed?))
                (al-ref 'before-digest)
                (al-ref 'after-digest)
                (al-ref 'next-org-text))))
     ((eq? k 'agentic-ai-lab.graph-engine.org-writeback-receipt.v1)
      (values (.ref handoff 'source-path)
              (.ref handoff 'accepted?)
              (.ref handoff 'runtime-executed?)
              (.ref handoff 'before-digest)
              (.ref handoff 'after-digest)
              (.ref handoff 'next-org-text)))
     (else
      (error "Unsupported Org writeback handoff kind" k)))))

;;; Fail-Closed pre-commit validation (Lean 4 Slice 65 Section 1):
;;; Enforces accepted/inert handoff, anti-tamper `after-digest`, non-symlink path
;;; confinement, on-disk CAS `before-digest` match, and optional live `import-digest`.
(def (verify-workspace-org-cas-preconditions
      (workspace-root : :string)
      handoff
      expected-import-digest: (expected-import-digest :? :string := #f)
      catalog: (catalog : :t := DefaultOrgContractCatalog)
      extra-contract-definitions: (extra-contract-definitions :~ list? := '()))
  (let-values (((raw-path accepted? runtime-exec? before-dig after-dig next-text)
                (extract-handoff-fields handoff)))
    (unless (eq? accepted? #t)
      (error "workspace-handoff-not-accepted" raw-path))
    (when runtime-exec?
      (error "workspace-handoff-not-inert" raw-path))
    (unless (and (string? raw-path) (string? before-dig) (string? after-dig) (string? next-text))
      (error "workspace-handoff-incomplete-fields" raw-path))
    (when (> (u8vector-length (string->utf8 next-text)) 1048576)
      (error "workspace-writeback-payload-exceeds-1mib" raw-path))
    (let-values (((canonical-rel full-path _live-text live-dig)
                  (read-confined-workspace-org-digest workspace-root raw-path)))
      (let ((computed-after (compute-workspace-doc-digest canonical-rel next-text)))
        (unless (equal? computed-after after-dig)
          (error "workspace-handoff-after-digest-tampered" canonical-rel after-dig computed-after))
        (unless (equal? live-dig before-dig)
          (error "workspace-cas-before-digest-mismatch" canonical-rel before-dig live-dig))
        (when (string? expected-import-digest)
          (let ((live-ig (resolve-org-import-graph-from-workspace
                          workspace-root canonical-rel
                          catalog: catalog
                          extra-contract-definitions: extra-contract-definitions)))
            (unless (equal? (.ref live-ig 'import-digest) expected-import-digest)
              (error "workspace-import-digest-drifted"
                     canonical-rel expected-import-digest (.ref live-ig 'import-digest)))))
        (.o (canonical-rel)
            (full-path)
            (before-digest := before-dig)
            (after-digest := after-dig)
            (next-org-text := next-text))))))

;;; Crash-safe atomic temp-file + POSIX rename write strictly inside confined
;;; non-symlink `workspace-root`, verifying exact post-rename `expected-after-digest`.
(def (atomic-write-confined-org-file!
      (workspace-root : :string)
      (raw-rel-path : :string)
      (next-org-text : :string)
      (expected-after-digest : :string))
  (let* ((norm-root (path-normalize workspace-root))
         (canonical-rel (normalize-confined-org-path "" raw-rel-path))
         (full-path (verify-regular-path-segments! norm-root canonical-rel))
         (payload-bytes (u8vector-length (string->utf8 next-org-text))))
    (when (> payload-bytes 1048576)
      (error "workspace-writeback-payload-exceeds-1mib" canonical-rel))
    (let ((computed-after (compute-workspace-doc-digest canonical-rel next-org-text)))
      (unless (equal? computed-after expected-after-digest)
        (error "workspace-atomic-write-digest-mismatch" canonical-rel expected-after-digest computed-after)))
    (let* ((tag (substring expected-after-digest
                           (min 7 (string-length expected-after-digest))
                           (min 19 (string-length expected-after-digest))))
           (tmp-path (string-append full-path ".tmp-org-wb-" tag)))
      ;; Refuse to follow an attacker-planted temp symlink!
      (when (file-exists? tmp-path #f)
        (delete-file tmp-path))
      (call-with-output-file tmp-path
        (lambda (port) (display next-org-text port)))
      (let ((tmp-read (call-with-input-file tmp-path read-all-as-string)))
        (unless (equal? tmp-read next-org-text)
          (delete-file tmp-path)
          (error "workspace-temp-write-verification-failed" canonical-rel)))
      (rename-file tmp-path full-path)
      (let-values (((_c _fp _post-txt post-dig)
                    (read-confined-workspace-org-digest norm-root canonical-rel)))
        (unless (equal? post-dig expected-after-digest)
          (error "workspace-post-rename-digest-mismatch" canonical-rel expected-after-digest post-dig))
        (.o (:: @ OrgWorkspaceWritebackCommit.)
            (committed? := #t)
            (source-path := canonical-rel)
            (before-digest := "")
            (after-digest := post-dig)
            (bytes-written := payload-bytes))))))

;;; Full Fail-Closed workspace commit for an admitted `OrgWritebackReceipt.` or
;;; `org-writeback-receipt->marlin-handoff` (Slice 65 Section 1).
(def (commit-governed-org-writeback-to-workspace!
      (workspace-root : :string)
      handoff
      expected-import-digest: (expected-import-digest :? :string := #f)
      catalog: (catalog : :t := DefaultOrgContractCatalog)
      extra-contract-definitions: (extra-contract-definitions :~ list? := '()))
  (let* ((pre (verify-workspace-org-cas-preconditions
               workspace-root handoff
               expected-import-digest: expected-import-digest
               catalog: catalog
               extra-contract-definitions: extra-contract-definitions))
         (res (atomic-write-confined-org-file!
               workspace-root
               (.ref pre 'canonical-rel)
               (.ref pre 'next-org-text)
               (.ref pre 'after-digest))))
    (.o (:: @ OrgWorkspaceWritebackCommit.)
        (committed? := #t)
        (source-path := (.ref pre 'canonical-rel))
        (before-digest := (.ref pre 'before-digest))
        (after-digest := (.ref res 'after-digest))
        (bytes-written := (.ref res 'bytes-written)))))
