;;; -*- Gerbil -*-
;;; SPDX-FileCopyrightText: 2026 tao3k team and Contributors
;;; SPDX-License-Identifier: Apache-2.0 AND LGPL-2.1-or-later

;;; Step 5 Runtime Convergence Pipeline:
;;; Pure functional End-to-End Governed Context Assembly Pipeline composing:
;;; - Stage 1 (Slice 48): Zero-token Stage-1 ORG AST auto-repair + L0..L3
;;;   progressive disclosure (active defeaters force full L3 unmasked floor).
;;; - Stage 2 (Slice 51): Quarantine-Before-Recall memory filtering (blocking
;;;   MINJA / MemoryGraft quarantined or rejected candidates from recall).
;;; - Stage 3 (Slice 50): APPA confined-detour return gating + MindGuard tool
;;;   schema-digest pinning + zero-authority stall/divergence advisory.
;;; - Stage 4 (Slice 51): Two-Zone KV-Prefix-Stable prompt serialization
;;;   (Frozen Canonical Prefix ++ Dynamic Suffix).
;;; - Stage 5 (Capstone 47): Zero-LLM DeterministicAuditCapsule sealing &
;;;   cold forensic replay verification (`action-authorized?: #f`).

(import (only-in :clan/poo/object .o .ref .slot? object?)
        (only-in :std/list/list every filter)
        "funs-scope.ss"
        "funs-epistemic-consolidation.ss"
        "funs-trust-lattice.ss"
        "funs-org-progressive-rules.ss"
        "funs-kv-buffer.ss")

(export agentic-ai-lab-ai-agentic-context-assemble-governed-turn)

(def digest agentic-ai-lab-ai-agentic-context-digest)

(def (opt-ref obj key default)
  (using (key : :symbol)
    (if (and (object? obj) (.slot? obj key))
    (.ref obj key)
    default)))

;;; Delegates directly to the canonical Orgize-verified Stage-1 AST auto-repair
;;; in `funs-org-progressive-rules.ss` (eliminating duplicate line scanners).
(def (canonical-stage-one-ast-repair raw-org-text)
  (using (raw-org-text : :string)
    (let ((res (agentic-ai-lab-ai-agentic-context-ast-auto-repair raw-org-text)))
    (.o (kind := 'agentic-ai-lab.ai-agentic-context.stage-one-repair.v1)
        (repaired-text := (.ref res 'repairedOrg))
        (fixes := (.ref res 'appliedFixes))
        (llm-tokens-used := 0)))))

(def (agentic-ai-lab-ai-agentic-context-assemble-governed-turn
      (org-text : :string)
      epoch: (epoch : :fixnum := 1)
      bound-cut: (bound-cut : :string := "cut-1")
      live-cut: (live-cut : :string := "cut-1")
      frozen-entries: (frozen-entries :~ list? := '())
      memory-candidates: (memory-candidates :~ list? := '())
      detour-return: (detour-return : :t := #f)
      tool-pin-checks: (tool-pin-checks :~ list? := '())
      journal-entries: (journal-entries :~ list? := '())
      repeated-failures: (repeated-failures : :fixnum := 0)
      consecutive-invalidations: (consecutive-invalidations : :fixnum := 0)
      stall-threshold: (stall-threshold : :fixnum := 3)
      has-active-defeater?: (has-active-defeater? : :boolean := #f)
      requested-depth: (requested-depth : :fixnum := 2)
      explicit-drill-down?: (explicit-drill-down? : :boolean := #f)
      extra-suffix-frames: (extra-suffix-frames :~ list? := '())
      stage-one-repair-fn: (stage-one-repair-fn : :t := #f)
      rendered-org-text: (rendered-org-text :? :string := #f)
      disclosure-graph: (disclosure-graph : :t := #f)
      org-element-graph: (org-element-graph : :t := #f)
      kv-buffer: (kv-buffer : :t := #f)
      kv-doc-key: (kv-doc-key : :string := "default"))
  ;; Stage 1 (Slice 48): Zero-token Orgize-verified Stage-1 AST auto-repair + real L0..L3 disclosure
  (let* ((repaired (if (procedure? stage-one-repair-fn)
                     (stage-one-repair-fn org-text)
                     (canonical-stage-one-ast-repair org-text)))
         (repaired-text (.ref repaired 'repaired-text))
         (disclosed-org-text
          (cond
           ((string? rendered-org-text) rendered-org-text)
           ((and (object? disclosure-graph)
                 (.slot? disclosure-graph 'headlineDisclosures)
                 (object? org-element-graph))
            (agentic-ai-lab-ai-agentic-context-render-progressive-org
             org-element-graph disclosure-graph))
           (else repaired-text)))
         (graph-max-depth
          (and (object? disclosure-graph)
               (.slot? disclosure-graph 'headlineDisclosures)
               (foldl (lambda (d acc) (max acc (.ref d 'depth)))
                      0
                      (.ref disclosure-graph 'headlineDisclosures))))
         (effective-depth (cond
                           ((or has-active-defeater? explicit-drill-down?) 3)
                           ((exact-integer? graph-max-depth)
                            (max 0 (min 3 graph-max-depth)))
                           (else (max 0 (min 3 requested-depth)))))
         ;; Stage 2 (Slice 51): Quarantine-Before-Recall memory filtering
         (recall-view (agentic-ai-lab-ai-agentic-context-recall-memories memory-candidates))
         (recalled-frames
          (map (lambda (m)
                 (string-append "[MEMORY:" (.ref m 'candidate-id) "] "
                                (opt-ref m 'payload (opt-ref m 'payload-digest ""))))
               (.ref recall-view 'recalled)))
         ;; Stage 3 (Slice 50): APPA confined-detour return gate + MindGuard tool pins + stall advisory
         (detour-decision
          (and detour-return
               (agentic-ai-lab-ai-agentic-context-admit-confined-detour-return
                detour-tainted?: (opt-ref detour-return 'detour-tainted? #t)
                egress-attempted?: (opt-ref detour-return 'egress-attempted? #f)
                schema-attested?: (opt-ref detour-return 'schema-attested? #f)
                declass-cert: (opt-ref detour-return 'declass-cert #f)
                declass-cert-active?: (opt-ref detour-return 'declass-cert-active? #f)
                live-source-cut: (opt-ref detour-return 'live-source-cut bound-cut)
                live-target-cut: (opt-ref detour-return 'live-target-cut live-cut))))
         (detour-ok? (or (not detour-decision) (.ref detour-decision 'admitted?)))
         (detour-frames
          (if (and detour-decision detour-ok? (string? (opt-ref detour-return 'payload #f)))
            (list (string-append "[DETOUR-RETURN] " (.ref detour-return 'payload)))
            '()))
         (tool-decisions
          (map (lambda (spec)
                 (agentic-ai-lab-ai-agentic-context-verify-tool-schema-pin
                  (.ref spec 'tool-id)
                  (.ref spec 'pinned-digest)
                  (.ref spec 'live-schema)))
               tool-pin-checks))
         (tools-ok? (every (lambda (d) (.ref d 'admitted?)) tool-decisions))
         (stall-advisory
          (agentic-ai-lab-ai-agentic-context-evaluate-stall-advisory
           repeated-failures consecutive-invalidations stall-threshold))
         ;; Stage 4 (Slice 51): Two-Zone KV-Prefix-Stable prompt serialization
         (facet-frames
          (if (and (object? disclosure-graph)
                   (.slot? disclosure-graph 'triggeredFacets)
                   (pair? (.ref disclosure-graph 'triggeredFacets))
                   (.slot? disclosure-graph 'flashGuidancePrompt))
            (list (string-append "[ORG-FACETS]\n" (.ref disclosure-graph 'flashGuidancePrompt)))
            '()))
         (org-suffix (list (string-append "[ORG-L" (number->string effective-depth) "] "
                                          disclosed-org-text)))
         (dynamic-suffix (append org-suffix facet-frames recalled-frames detour-frames extra-suffix-frames))
         (two-zone (agentic-ai-lab-ai-agentic-context-serialize-two-zone-prompt
                    epoch frozen-entries dynamic-suffix))
         ;; C4-Linear Block KV Buffer synchronization (Thm 26: preserves unchanged P1..P4 on P5->P5')
         (base-kv-buf (or kv-buffer (agentic-ai-lab-ai-agentic-context-kv-buffer-create)))
         (kv-pair (let-values (((nb rc) (agentic-ai-lab-ai-agentic-context-kv-buffer-sync
                                         base-kv-buf disclosed-org-text doc-key: kv-doc-key)))
                    (cons nb rc)))
         (next-kv-buffer (car kv-pair))
         (kv-buffer-receipt (cdr kv-pair))
         ;; Stage 5 (Capstone 47): Zero-LLM DeterministicAuditCapsule sealing & verification
         (capsule-journal (append journal-entries
                                  (list (list 'kv-prefix (.ref two-zone 'frozen-prefix-digest))
                                        (list 'disclosure-depth effective-depth)
                                        (list 'recalled-count (.ref recall-view 'recalled-count))
                                        (list 'quarantined-excluded (.ref recall-view 'quarantined-or-rejected-excluded)))))
         (commitment (digest (list 'deterministic-audit-capsule.v1
                                   bound-cut disclosed-org-text capsule-journal)))
         (replay (agentic-ai-lab-ai-agentic-context-replay-audit-capsule
                  disclosed-org-text capsule-journal bound-cut live-cut commitment))
         (admitted? (and detour-ok? tools-ok? (.ref replay 'hot-applicable?)))
         (reason (cond
                  ((not detour-ok?) (.ref detour-decision 'reason))
                  ((not tools-ok?) 'tool-schema-drift-blocked)
                  ((not (.ref replay 'hot-applicable?)) 'audit-capsule-stale-cut)
                  (else 'governed-turn-assembled))))
    (.o (kind := 'agentic-ai-lab.ai-agentic-context.governed-turn-assembly.v1)
        (admitted?)
        (reason)
        (repaired-org := repaired)
        (disclosure-graph)
        (disclosed-org-text)
        (effective-disclosure-depth := effective-depth)
        (recall-view)
        (detour-decision)
        (tool-decisions)
        (stall-advisory)
        (two-zone-prompt := two-zone)
        (kv-buffer-receipt)
        (next-kv-buffer)
        (audit-capsule := (.o (bound-cut)
                              (live-cut)
                              (repaired-bytes := disclosed-org-text)
                              (journal-entries := capsule-journal)
                              (commitment)
                              (replay)
                              (llm-calls-used := 0)))
        (action-authorized? := #f))))
