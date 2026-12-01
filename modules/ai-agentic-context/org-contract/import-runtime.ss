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

(import (only-in :clan/poo/object .o .ref)
        (only-in :std/misc/ports read-all-as-string)
        "elements.ss"
        "imports.ss")

(export make-confined-org-file-reader
        resolve-org-import-graph-from-workspace)

(def (verify-regular-path-segments! (workspace-root : :string) (canonical-rel : :string)) => :string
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
            (loop (cdr rest) next)))))))

;;; Constructs a workspace-confined file reader procedure `(canonical-rel-path -> string)`
;;; that rejects symlinks, path escapes, non-regular files, and files > 1 MiB.
(def (make-confined-org-file-reader (workspace-root : :string))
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
