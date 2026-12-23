;;; -*- Gerbil -*-
;;; SPDX-FileCopyrightText: 2026 tao3k team and Contributors
;;; SPDX-License-Identifier: Apache-2.0 AND LGPL-2.1-or-later

;;; Confined Workspace Filesystem Runtime for Org Context Layer DAGs & Atomic
;;; Governed Writeback (`modules/ai-agentic-context/org-contract/workspace-runtime.ss`).
;;;
;;; Replaces `import-runtime.ss` cleanly on top of `paths.ss`, `layers.ss`, and
;;; `features/document/confined-fs.ss`:
;;;   - Confined workspace file reading (symlink/escape/size rejection)
;;;   - TOCTOU-free double-read `resolve-org-context-layers-from-workspace`
;;;     (supports POO `OrgContextLayer.`, L1 JSON manifest `.json` files, or
;;;     standalone `.org` entry paths!)
;;;   - CAS precondition verification + POSIX atomic rename writeback.

(import (only-in :clan/poo/object .def .o .ref .slot? object?)
        (only-in :clan/poo/type Type. define-type)
        (only-in :std/list/list every)
        (only-in :std/misc/ports read-file-string)
        (only-in :std/string/misc string-prefix? string-suffix?)
        (only-in :tao3k/agentic-ai-lab/modules/ai-agentic-context/funs-scope
                 agentic-ai-lab-ai-agentic-context-digest)
        (only-in :tao3k/agentic-ai-lab/modules/ai-agentic-context/features/document/confined-fs
                 strip-trailing-slash-local
                 confined-dir?
                 confined-regular?)
        "paths.ss"
        "elements.ss"
        "layers.ss")

(export OrgWorkspaceWritebackCommit.
        OrgWorkspaceWritebackCommitType
        org-workspace-writeback-commit?
        make-confined-org-file-reader
        read-confined-workspace-org-digest
        resolve-org-context-layers-from-workspace
        verify-workspace-org-cas-preconditions
        atomic-write-confined-org-file!
        commit-governed-org-writeback-to-workspace!)

(def digest agentic-ai-lab-ai-agentic-context-digest)

(.def OrgWorkspaceWritebackCommit.
  (kind := 'agentic-ai-lab.ai-agentic-context.org-workspace-writeback-commit.v1)
  (action-authorized? := #f))

(def (org-workspace-writeback-commit? v) => :boolean
  (if (and (object? v)
           (every (lambda (k) (.slot? v k))
                  '(kind committed? source-path before-digest after-digest
                    bytes-written action-authorized?))
           (eq? (.ref v 'kind) 'agentic-ai-lab.ai-agentic-context.org-workspace-writeback-commit.v1)
           (boolean? (.ref v 'committed?))
           (string? (.ref v 'source-path))
           (string? (.ref v 'after-digest))
           (exact-integer? (.ref v 'bytes-written))
           (eq? (.ref v 'action-authorized?) #f))
    #t #f))

(define-type (OrgWorkspaceWritebackCommitType @ Type.)
  .element?: org-workspace-writeback-commit?)

(def (canonical-workspace-dir (workspace-root : :string))
  (unless (and (string? workspace-root) (not (string-empty? workspace-root)))
    (error "Workspace root must be a non-empty directory path" workspace-root))
  (let ((norm (strip-trailing-slash-local (path-normalize workspace-root))))
    (unless (confined-dir? norm)
      (error "Workspace root is not a real directory (or is a symlink)" workspace-root))
    norm))

(def (read-confined-utf8-bounded (root : :string) (norm : :string) (full : :string) (max-bytes : :fixnum))
  (unless (confined-regular? full)
    (error "Confined workspace file is not a regular file (or is a symlink)" norm))
  (let* ((real (path-normalize full))
         (prefix (string-append root "/")))
    (unless (string-prefix? prefix real)
      (error "Confined workspace file resolved outside workspace root" norm real))
    (let ((sz (file-info-size (file-info full #f))))
      (when (fx> sz max-bytes)
        (error "Confined workspace file exceeds max-bytes limit" norm sz max-bytes))
      (read-file-string full))))

(def (ensure-confined-target-path (workspace-root : :string) (rel-path : :string) (require-org? : :boolean))
  (let* ((root (canonical-workspace-dir workspace-root))
         (norm (if require-org?
                 (normalize-confined-org-path "" rel-path)
                 (normalize-confined-workspace-path "" rel-path)))
         (full (string-append root "/" norm)))
    ;; Reject symlinks on every existing path component under root
    (let loop ((parts (string-split norm #\/)) (cur root))
      (unless (null? parts)
        (let ((next (string-append cur "/" (car parts))))
          (when (file-exists? next #f)
            (let ((info (file-info next #f)))
              (when (eq? (file-info-type info) 'symbolic-link)
                (error "Symlink rejected in confined workspace path" next))))
          (loop (cdr parts) next))))
    (values root norm full)))

(def (make-confined-org-file-reader (workspace-root : :string)
                                    max-bytes: (max-bytes : :fixnum := 1048576)) => :procedure
  (let ((root (canonical-workspace-dir workspace-root)))
    (lambda (rel-path)
      (let-values (((_root norm full) (ensure-confined-target-path root rel-path #t)))
        (unless (file-exists? full)
          (error "Confined Org file does not exist" norm))
        (read-confined-utf8-bounded root norm full max-bytes)))))

;;; Reads a confined `.org` file from `workspace-root`, returning 4 values:
;;; `(values canonical-rel full-path text doc-digest)`.
(def (read-confined-workspace-org-digest (workspace-root : :string) (rel-path : :string))
  (let-values (((root norm full) (ensure-confined-target-path workspace-root rel-path #t)))
    (let* ((reader (make-confined-org-file-reader root))
           (txt (reader norm))
           (dig (digest (list 'org-writeback-doc.v1 norm txt))))
      (values norm full txt dig))))

(def (org-sidecar-layer-json-path (org-rel-path : :string)) => :string
  (let ((n (string-length org-rel-path)))
    (string-append (substring org-rel-path 0 (fx- n 4)) ".layer.json")))

(def (strip-layer-inline-source-text layer)
  (if (org-context-layer? layer)
    (make-org-context-layer
     (.ref layer 'layer-id)
     role: (.ref layer 'role)
     source-path: (.ref layer 'source-path)
     source-text: #f
     extends: (map strip-layer-inline-source-text (.ref layer 'extends))
     rules: (.ref layer 'rules))
    layer))

(def (load-confined-json-layer (root : :string) (rel-path : :string))
  (let-values (((_r norm full) (ensure-confined-target-path root rel-path #f)))
    (unless (file-exists? full)
      (error "Confined JSON layer manifest does not exist" norm))
    (let ((raw (read-confined-utf8-bounded root norm full 1048576)))
      (org-context-layer-from-json-string raw (org-path-dirname norm)))))

;;; Resolves an `OrgContextLayer.`, L1 JSON hash-table, confined `.json` layer
;;; manifest file, or `.org` file (auto-discovering a confined sibling
;;; `<name>.layer.json` L1 JSON extension layer manifest when present) from
;;; `workspace-root` with Fail-Closed TOCTOU double-read invariance.
(def (resolve-org-context-layers-from-workspace
      (workspace-root : :string)
      entry-spec
      catalog: (catalog DefaultOrgContractCatalog)
      generation: (generation : :fixnum := 1)
      max-layers: (max-layers : :fixnum := 64)
      max-depth: (max-depth : :fixnum := 16)
      unique-global-ids?: (unique-global-ids? : :boolean := #t)
      extra-rules: (extra-rules : :list := '()))
  (let* ((root (canonical-workspace-dir workspace-root))
         (reader (make-confined-org-file-reader root))
         (effective-spec
          (cond
            ((and (string? entry-spec) (string-suffix? ".json" entry-spec))
             (load-confined-json-layer root entry-spec))
            ((and (string? entry-spec) (string-suffix? ".org" entry-spec))
             (let* ((norm-org (normalize-confined-org-path "" entry-spec))
                    (sidecar (org-sidecar-layer-json-path norm-org))
                    (sidecar-full (string-append root "/" sidecar)))
               (if (file-exists? sidecar-full #f)
                 (load-confined-json-layer root sidecar)
                 norm-org)))
            ((org-context-layer? entry-spec)
             (strip-layer-inline-source-text entry-spec))
            (else entry-spec)))
         (snapshot-digests (make-hash-table))
         (recording-reader
          (lambda (rel-path)
            (let* ((norm (normalize-confined-org-path "" rel-path))
                   (txt (reader norm))
                   (dig (digest (list 'org-writeback-doc.v1 norm txt))))
              (hash-put! snapshot-digests norm dig)
              txt)))
         (lg (resolve-org-context-layers
              effective-spec
              recording-reader
              catalog: catalog
              generation: generation
              max-layers: max-layers
              max-depth: max-depth
              unique-global-ids?: unique-global-ids?
              extra-rules: extra-rules)))
    ;; Fail-Closed TOCTOU verification: re-read every disk-backed `.org` file
    (hash-for-each
     (lambda (norm expected-dig)
       (let-values (((_c _fp _txt live-dig) (read-confined-workspace-org-digest root norm)))
         (unless (equal? live-dig expected-dig)
           (error "TOCTOU concurrent disk mutation detected during OrgContextLayer resolution"
                  norm expected-dig live-dig))))
     snapshot-digests)
    lg))

(def (extract-writeback-payload writeback-or-handoff)
  (unless (object? writeback-or-handoff)
    (error "Expected OrgWritebackReceipt or Marlin Org writeback handoff POO object"
           writeback-or-handoff))
  (let* ((al (and (.slot? writeback-or-handoff 'alist)
                  (list? (.ref writeback-or-handoff 'alist))
                  (.ref writeback-or-handoff 'alist)))
         (get-field
          (lambda (k)
            (cond
              ((.slot? writeback-or-handoff k) (.ref writeback-or-handoff k))
              (al (let ((p (assq k al))) (and p (cdr p))))
              (else #f))))
         (accepted? (get-field 'accepted?))
         (runtime-exec? (get-field 'runtime-executed?))
         (source-path (get-field 'source-path))
         (before-digest (get-field 'before-digest))
         (after-digest (get-field 'after-digest))
         (next-org-text (get-field 'next-org-text)))
    (unless (eq? accepted? #t)
      (error "Cannot commit rejected OrgWritebackReceipt" (get-field 'reason)))
    (when (eq? runtime-exec? #t)
      (error "Cannot commit Org writeback handoff with runtime-executed?=#t"))
    (unless (and (string? source-path)
                 (string? before-digest)
                 (string? after-digest)
                 (string? next-org-text))
      (error "Writeback payload missing source-path/before-digest/after-digest/next-org-text"
             writeback-or-handoff))
    (values source-path before-digest after-digest next-org-text)))

(def (verify-workspace-org-cas-preconditions
      (workspace-root : :string)
      writeback-or-handoff
      expected-layer-digest: (expected-layer-digest #f)
      entry-spec: (entry-spec #f)
      catalog: (catalog DefaultOrgContractCatalog))
  (let-values (((source-path before-digest after-digest next-org-text)
                (extract-writeback-payload writeback-or-handoff)))
    (let* ((canonical-rel (normalize-confined-org-path "" source-path))
           (computed-after (digest (list 'org-writeback-doc.v1 canonical-rel next-org-text))))
      (unless (equal? computed-after after-digest)
        (error "Tampered Org writeback payload: next-org-text does not match after-digest"
               canonical-rel after-digest computed-after))
      (let-values (((_c full-path _live-txt live-dig)
                    (read-confined-workspace-org-digest workspace-root canonical-rel)))
        (unless (equal? live-dig before-digest)
          (error "Workspace Org CAS precondition failed: on-disk digest drifted from before-digest"
                 canonical-rel before-digest live-dig))
        (when (string? expected-layer-digest)
          (let* ((lg (resolve-org-context-layers-from-workspace
                      workspace-root (or entry-spec canonical-rel) catalog: catalog))
                 (live-ld (.ref lg 'layer-digest)))
            (unless (equal? live-ld expected-layer-digest)
              (error "Workspace Org CAS precondition failed: layer DAG digest mismatch"
                     canonical-rel expected-layer-digest live-ld))))
        (.o (canonical-rel)
            (full-path)
            (before-digest)
            (after-digest)
            (next-org-text))))))

(def (ensure-parent-dirs! (root : :string) (norm : :string))
  (let ((dir (org-path-dirname norm)))
    (unless (string-empty? dir)
      (let loop ((parts (string-split dir #\/)) (cur root))
        (unless (null? parts)
          (let ((next (string-append cur "/" (car parts))))
            (if (file-exists? next #f)
              (let ((info (file-info next #f)))
                (when (eq? (file-info-type info) 'symbolic-link)
                  (error "Symlink parent directory rejected in atomic Org write" next)))
              (create-directory next))
            (loop (cdr parts) next)))))))

(def (atomic-write-confined-org-file! (workspace-root : :string)
                                      (rel-path : :string)
                                      (new-org-text : :string)
                                      (expected-after-digest #f))
  (let-values (((root norm full) (ensure-confined-target-path workspace-root rel-path #t)))
    (let ((actual-after (digest (list 'org-writeback-doc.v1 norm new-org-text)))
          (before-dig (if (file-exists? full)
                        (let-values (((_c _fp _t d) (read-confined-workspace-org-digest root norm))) d)
                        #f)))
      (when (and (string? expected-after-digest)
                 (not (equal? actual-after expected-after-digest)))
        (error "atomic-write-confined-org-file!: after-digest mismatch"
               norm expected-after-digest actual-after))
      (ensure-parent-dirs! root norm)
      (let* ((nonce (digest (list 'atomic-org-tmp.v1 norm new-org-text (time->seconds (current-time)))))
             (tmp-path (string-append full ".tmp." (substring nonce 0 (min 12 (string-length nonce)))))
             (nbytes (u8vector-length (string->utf8 new-org-text))))
        (with-catch
         (lambda (exn)
           (when (file-exists? tmp-path #f)
             (with-catch (lambda (_) #f) (lambda () (delete-file tmp-path))))
           (raise exn))
         (lambda ()
           (call-with-output-file tmp-path
             (lambda (p) (display new-org-text p)))
           (rename-file tmp-path full)
           (.o (:: @ OrgWorkspaceWritebackCommit.)
               (committed? := #t)
               (source-path := norm)
               (before-digest := before-dig)
               (after-digest := actual-after)
               (bytes-written := nbytes))))))))

(def (commit-governed-org-writeback-to-workspace!
      (workspace-root : :string)
      writeback-or-handoff
      expected-layer-digest: (expected-layer-digest #f)
      entry-spec: (entry-spec #f)
      catalog: (catalog DefaultOrgContractCatalog))
  (let ((pre (verify-workspace-org-cas-preconditions
              workspace-root writeback-or-handoff
              expected-layer-digest: expected-layer-digest
              entry-spec: entry-spec
              catalog: catalog)))
    (atomic-write-confined-org-file!
     workspace-root
     (.ref pre 'canonical-rel)
     (.ref pre 'next-org-text)
     (.ref pre 'after-digest))))
