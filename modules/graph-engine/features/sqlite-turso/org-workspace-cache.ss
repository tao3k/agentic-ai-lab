;;; -*- Gerbil -*-
;;; SPDX-FileCopyrightText: 2026 tao3k team and Contributors
;;; SPDX-License-Identifier: Apache-2.0 AND LGPL-2.1-or-later

;;; Content-Verified Multi-Workspace Live Session Cache (`org-workspace-cache.ss`,
;;; Lean 4 Slice 69 Section 2). Lives strictly inside optional `+sqlite-turso`.

(import (only-in :clan/poo/object .o .ref .slot? object?)
        (only-in :std/list/list every)
        (only-in :tao3k/yuanxu/ops/progress current-execution-progress-check)
        (only-in :tao3k/agentic-ai-lab/modules/ai-agentic-context/funs-scope
                 agentic-ai-lab-ai-agentic-context-digest)
        (only-in :tao3k/agentic-ai-lab/modules/ai-agentic-context/org-contract/imports
                 org-import-graph?
                 org-contract-memo-stats)
        (only-in :tao3k/agentic-ai-lab/modules/ai-agentic-context/org-contract/import-runtime
                 read-confined-workspace-org-digest)
        (only-in "../../org-fleet-coordinator.ss" compute-org-document-digest)
        (only-in "../../org-context-session.ss" org-context-session?))

(export org-workspace-cache-state
        org-workspace-cache-state?
        org-workspace-cache-state-tier1-entries
        org-workspace-cache-state-tier2-entries
        org-workspace-cache-state-session-hits
        org-workspace-cache-state-session-hits-set!
        org-workspace-cache-state-compiled-hits
        org-workspace-cache-state-compiled-hits-set!
        org-workspace-cache-state-misses
        org-workspace-cache-state-misses-set!
        org-workspace-cache-state-evictions
        org-workspace-cache-state-evictions-set!
        make-org-workspace-session-cache
        org-workspace-session-cache?
        org-workspace-session-cache-stats
        org-workspace-session-cache-evict!
        workspace-root-real-dir-or-false
        verify-ordered-files-match-disk?
        workspace-cache-tier1-key
        workspace-cache-tier2-key
        session-cache-evict-entry!
        session-cache-store!)

(def digest agentic-ai-lab-ai-agentic-context-digest)

(def (opt-ref obj key default)
  (using (key : :symbol)
    (if (and (object? obj) (.slot? obj key))
    (.ref obj key)
    default)))

;;; ---------------------------------------------------------------------------
;;; Content-Verified Multi-Workspace Live Session Cache (Lean 4 Slice 69 Sec 2)
;;; ---------------------------------------------------------------------------

(def +workspace-session-cache-limit+ 32)

(defstruct org-workspace-cache-state
  (tier1-entries tier2-entries session-hits compiled-hits misses evictions)
  final: #t)

(def (org-workspace-session-cache? x) => :boolean
  (if (org-workspace-cache-state? x) #t #f))

(def (make-org-workspace-session-cache) => org-workspace-cache-state
  (make-org-workspace-cache-state (make-hash-table) (make-hash-table) 0 0 0 0))

(def (canonical-evidence-wire-key evidence)
  (using (evidence : :list)
    (map (lambda (e)
         (list (.ref e 'evidence-id)
               (if (.slot? e 'payload) (.ref e 'payload) #f)
               (.ref e 'origin-tier)
               (.ref e 'endorsed?)
               (.ref e 'retracted?)
               (if (.slot? e 'premise-ids) (.ref e 'premise-ids) '())))
       evidence)))

(def (session-ordered-file-digests sess)
  (using (sess :~ org-context-session?)
    (let (ig (.ref sess 'import-graph))
    (if (org-import-graph? ig)
      (map (lambda (c)
             (let (p (.ref c 'identity))
               (cons p (compute-org-document-digest p (.ref c 'source)))))
           (.ref ig 'ordered-cuts))
      (list (cons (.ref sess 'entry-path) (.ref sess 'entry-doc-digest)))))))

(def (workspace-root-real-dir-or-false (ws : :string))
  (with-catch
   (lambda (exn)
     (let (check! (current-execution-progress-check))
       (when (procedure? check!) (check!)))
     (when (or (heap-overflow-exception? exn)
               (terminated-thread-exception? exn))
       (raise exn))
     #f)
   (lambda ()
     (let (norm (path-normalize ws))
       (and (eq? (file-info-type (file-info norm #f)) 'directory)
            norm)))))

(def (verify-ordered-files-match-disk? (norm-ws : :string) (ordered-digests : :list)) => :boolean
  (if (and (pair? ordered-digests)
           (with-catch
            (lambda (exn)
              (let (check! (current-execution-progress-check))
                (when (procedure? check!) (check!)))
              (when (or (heap-overflow-exception? exn)
                        (terminated-thread-exception? exn))
                (raise exn))
              #f)
            (lambda ()
              (every
               (lambda (pr)
                 (let-values (((_c _fp _txt live-dig)
                               (read-confined-workspace-org-digest norm-ws (car pr))))
                   (equal? live-dig (cdr pr))))
               ordered-digests))))
    #t #f))

(def (workspace-cache-tier1-key
      (norm-ws : :string)
      (canonical-entry : :string)
      (evidence : :list)
      (case-signals : :list)
      (focus-property-ids : :list)
      (drill-downs : :list)
      (viewer-actor-id :? :string)
      (max-disclosed-bytes :? :fixnum)
      (cut : :fixnum)
      (generation : :fixnum)) => :string
  (let (s (digest (list 'org-ws-tier1.v3
                        norm-ws canonical-entry
                        (canonical-evidence-wire-key evidence)
                        case-signals focus-property-ids drill-downs
                        viewer-actor-id max-disclosed-bytes cut generation)))
    (using (s : :string) s)))

(def (workspace-cache-tier2-key (norm-ws : :string) (canonical-entry : :string)) => :string
  (let (s (digest (list 'org-ws-tier2.v1 norm-ws canonical-entry)))
    (using (s : :string) s)))

(def (session-cache-evict-entry! (cache : org-workspace-cache-state)
                                 (norm-ws : :string)
                                 (canonical-entry : :string)) => :fixnum
  (let ((t1 (org-workspace-cache-state-tier1-entries cache))
        (t2 (org-workspace-cache-state-tier2-entries cache))
        (removed 0)
        (to-del '()))
    (hash-for-each
     (lambda (k entry)
       (when (and (equal? (.ref entry 'workspace-root) norm-ws)
                  (equal? (.ref entry 'entry-path) canonical-entry))
         (set! to-del (cons k to-del))))
     t1)
    (for-each (lambda (k) (hash-remove! t1 k) (set! removed (fx+ removed 1))) to-del)
    (let (k2 (workspace-cache-tier2-key norm-ws canonical-entry))
      (when (hash-get t2 k2)
        (hash-remove! t2 k2)
        (set! removed (fx+ removed 1))))
    (when (fx> removed 0)
      (set! (org-workspace-cache-state-evictions cache)
        (fx+ (org-workspace-cache-state-evictions cache) removed)))
    removed))

(def (org-workspace-session-cache-evict! cache (workspace-root :? :string := #f)) => :fixnum
  (if (not (org-workspace-cache-state? cache))
    0
    (using (cache : org-workspace-cache-state)
      (let ((t1 (org-workspace-cache-state-tier1-entries cache))
            (t2 (org-workspace-cache-state-tier2-entries cache)))
        (if (string? workspace-root)
          (let ((norm (or (workspace-root-real-dir-or-false workspace-root)
                          (path-normalize workspace-root)))
                (del1 '())
                (del2 '()))
            (hash-for-each
             (lambda (k entry)
               (when (equal? (.ref entry 'workspace-root) norm)
                 (set! del1 (cons k del1))))
             t1)
            (hash-for-each
             (lambda (k entry)
               (when (equal? (.ref entry 'workspace-root) norm)
                 (set! del2 (cons k del2))))
             t2)
            (for-each (lambda (k) (hash-remove! t1 k)) del1)
            (for-each (lambda (k) (hash-remove! t2 k)) del2)
            (let (n (fx+ (length del1) (length del2)))
              (set! (org-workspace-cache-state-evictions cache)
                (fx+ (org-workspace-cache-state-evictions cache) n))
              n))
          (let (n (fx+ (hash-length t1) (hash-length t2)))
            (hash-clear! t1)
            (hash-clear! t2)
            (set! (org-workspace-cache-state-evictions cache)
              (fx+ (org-workspace-cache-state-evictions cache) n))
            n))))))

(def (org-workspace-session-cache-stats cache)
  (let ((memo-al (org-contract-memo-stats))
        (valid? (org-workspace-cache-state? cache)))
    (list->hash-table
     (list (cons "ok" #t)
           (cons "session_entries" (if valid? (hash-length (org-workspace-cache-state-tier1-entries cache)) 0))
           (cons "compiled_entries" (if valid? (hash-length (org-workspace-cache-state-tier2-entries cache)) 0))
           (cons "session_hits" (if valid? (org-workspace-cache-state-session-hits cache) 0))
           (cons "compiled_hits" (if valid? (org-workspace-cache-state-compiled-hits cache) 0))
           (cons "misses" (if valid? (org-workspace-cache-state-misses cache) 0))
           (cons "evictions" (if valid? (org-workspace-cache-state-evictions cache) 0))
           (cons "file_memo_entries" (cdr (assq 'file-memo-entries memo-al)))
           (cons "unit_memo_entries" (cdr (assq 'unit-memo-entries memo-al)))
           (cons "unit_memo_hits" (cdr (assq 'unit-memo-hits memo-al)))
           (cons "unit_memo_misses" (cdr (assq 'unit-memo-misses memo-al)))
           (cons "action_authorized" #f)))))

(def (session-cache-store! cache (workspace-root : :string) (sess :~ org-context-session?)
                           (store-tier1? : :boolean := #t))
  (when (and (org-workspace-cache-state? cache)
             (eq? (.ref sess 'action-authorized?) #f)
             (null? (.ref sess 'extra-contract-definitions))
             (null? (.ref sess 'defeater-property-ids)))
    (using (cache : org-workspace-cache-state)
      (let (norm-ws (workspace-root-real-dir-or-false workspace-root))
        (when (string? norm-ws)
          (let* ((canonical-entry (.ref sess 'entry-path))
                 (ordered-digs (session-ordered-file-digests sess))
                 (t1 (org-workspace-cache-state-tier1-entries cache))
                 (t2 (org-workspace-cache-state-tier2-entries cache))
                 (k2 (workspace-cache-tier2-key norm-ws canonical-entry)))
            ;; When disk content for this entry changed, evict stale Tier-1 entries
            ;; for `(norm-ws, canonical-entry)` cleanly before recording the new state.
            (let (prev2 (hash-get t2 k2))
              (when (and prev2 (not (equal? (.ref prev2 'ordered-file-digests) ordered-digs)))
                (session-cache-evict-entry! cache norm-ws canonical-entry)))
            (when (fx>= (hash-length t2) +workspace-session-cache-limit+)
              (hash-clear! t2))
            (hash-put! t2 k2
                       (.o (workspace-root := norm-ws)
                           (entry-path := canonical-entry)
                           (ordered-file-digests := ordered-digs)
                           (entry-org-text := (.ref sess 'entry-org-text))
                           (entry-doc-digest := (.ref sess 'entry-doc-digest))
                           (import-graph := (.ref sess 'import-graph))
                           (compiled-context-graph := (.ref sess 'compiled-context-graph))))
            (when store-tier1?
              (when (fx>= (hash-length t1) +workspace-session-cache-limit+)
                (hash-clear! t1))
              (let (k1 (workspace-cache-tier1-key
                        norm-ws canonical-entry
                        (.ref sess 'evidence)
                        (.ref sess 'case-signals)
                        (.ref sess 'focus-property-ids)
                        (.ref sess 'drill-downs)
                        (opt-ref sess 'viewer-actor-id #f)
                        (opt-ref sess 'max-disclosed-bytes #f)
                        (.ref sess 'cut)
                        (.ref sess 'generation)))
                (hash-put! t1 k1
                           (.o (workspace-root := norm-ws)
                               (entry-path := canonical-entry)
                               (ordered-file-digests := ordered-digs)
                               (session := sess)))))))))))

