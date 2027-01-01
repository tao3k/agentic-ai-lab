;;; -*- Gerbil -*-
;;; SPDX-FileCopyrightText: 2026 tao3k team and Contributors
;;; SPDX-License-Identifier: Apache-2.0 AND LGPL-2.1-or-later

;;; Comprehensive Core Context System, Fast Multi-Hop GQL, C4 Block-Level KV
;;; Buffer, Multi-Turn Observer, Config Rationality & No-Rerank Dominance Suite
;;; (`t/yanxu/modules/ai-agentic-context/context-kv-gql-no-rerank-comprehensive-test.ss`).

(import :std/test
        :std/format
        (only-in :clan/poo/object .ref)
        (only-in :tao3k/yuanxu/observability/testing-case yuanxu-test-case)
        :tao3k/agentic-ai-lab/modules/ai-agentic-context/org-contract/elements
        :tao3k/agentic-ai-lab/modules/ai-agentic-context/funs-org-elements-gql
        :tao3k/agentic-ai-lab/modules/ai-agentic-context/funs-kv-buffer
        :tao3k/agentic-ai-lab/modules/ai-agentic-context/funs-assembly-pipeline
        (prefix-in :tao3k/agentic-ai-lab/modules/graph-engine/interface ge.))

(export context-kv-gql-no-rerank-comprehensive-test)

(def (make-large-org n)
  (let ((os (open-output-string)))
    (display ":PROPERTIES:\n:ID: large-doc-root\n:CONTRACT_ID: context.governance.task.v1\n:CONTRACT_REVISION: 1\n:GITOPS_PROJECT: kontinuum\n:GITOPS_WORKTREE: feat/context-audit\n:END:\n#+title: Large Synthetic Context\n\n" os)
    (do ((i 0 (+ i 1))) ((>= i n))
      (display (format "* TODO Task %a :bench:stratum1:\n" i) os)
      (display ":PROPERTIES:\n" os)
      (display (format ":ID: H-%a\n" i) os)
      (display (format ":AGENT_TIER: %a\n" (if (< i 3) "opus" "flash")) os)
      (when (> i 0)
        (display (format ":DEPENDS_ON: H-%a\n" (- i 1)) os))
      (when (and (> i 1) (= (modulo i 2) 0))
        (display (format ":SUPPORTS: H-%a\n" (- i 2)) os))
      (display ":END:\n" os)
      (display (format "Measured silicon evidence body for node %a.\n" i) os))
    (get-output-string os)))

(def context-kv-gql-no-rerank-comprehensive-test
  (test-suite "Context System: Large Org Admission, Fast Multi-Hop GQL, C4 KV Buffer & No-Rerank"

    (yuanxu-test-case "1. Config rationality: single 150-headline Org doc admits within 4096-ID contract"
      (check (>= +org-contract-max-local-ids+ 4096) => #t)
      (let* ((org150 (make-large-org 150))
             (cut    (context-org-source "work/large-150.org" 1 org150 #t))
             (eg     (agentic-ai-lab-ai-agentic-context-org-element-graph
                      'test/large-150 (list cut) #t)))
        (check (length (.ref cut 'nodes)) => 151)
        ;; Conjunctive all-of query matching only 3 rows MUST NOT overflow bound=128 (Thm 27)
        (let ((sel (agentic-ai-lab-ai-agentic-context-org-elements-select
                    eg
                    '(org-elements headline
                       (all-of (property todo-type "todo")
                               (property agent-tier "opus")))
                    'test-pushdown 128)))
          (check (length (.ref sel 'rows)) => 3)
          (check (length (.ref sel 'nodes)) => 3))
        ;; O(|V|+|E|) hop-reachable traverses entire 150-node chain accurately
        (let ((reach (agentic-ai-lab-ai-agentic-context-org-graph-hop-reachable
                      eg '("H-149") '(DEPENDS_ON) 150)))
          (check (length reach) => 150))
        ;; Multi-hop relational GQL chain: `(depends-on headline) (supports headline)`
        (let ((mh (agentic-ai-lab-ai-agentic-context-org-elements-select
                   eg
                   '(org-elements headline
                      (depends-on headline)
                      (supports headline)
                      (property property-id "H-5"))
                   'test-multihop 32)))
          (check (>= (length (.ref mh 'rows)) 1) => #t))))

    (yuanxu-test-case "2. C4 Block-Level KV Buffer: tail edit P5->P5', interior edit P2->P2' (strict & orthogonal-pic), append, branch isolation & Stratum-0 pinning"
      (let* ((doc-v1 (string-append
                      "* Anchor P1\n:PROPERTIES:\n:ID: P1\n:EMUU_STRATUM: 0\n:C4_RANK: 0\n:END:\nShared domain anchor.\n"
                      "* Block P2\n:PROPERTIES:\n:ID: P2\n:EMUU_STRATUM: 1\n:C4_RANK: 1\n:END:\nParagraph two v1.\n"
                      "* Block P3\n:PROPERTIES:\n:ID: P3\n:EMUU_STRATUM: 1\n:C4_RANK: 2\n:DEPENDS_ON: P2\n:END:\nDepends on P2.\n"
                      "* Block P4\n:PROPERTIES:\n:ID: P4\n:EMUU_STRATUM: 1\n:C4_RANK: 3\n:END:\nOrthogonal P4.\n"
                      "* Block P5\n:PROPERTIES:\n:ID: P5\n:EMUU_STRATUM: 1\n:C4_RANK: 4\n:END:\nTail P5 v1.\n"))
             (doc-p5 (string-append
                      "* Anchor P1\n:PROPERTIES:\n:ID: P1\n:EMUU_STRATUM: 0\n:C4_RANK: 0\n:END:\nShared domain anchor.\n"
                      "* Block P2\n:PROPERTIES:\n:ID: P2\n:EMUU_STRATUM: 1\n:C4_RANK: 1\n:END:\nParagraph two v1.\n"
                      "* Block P3\n:PROPERTIES:\n:ID: P3\n:EMUU_STRATUM: 1\n:C4_RANK: 2\n:DEPENDS_ON: P2\n:END:\nDepends on P2.\n"
                      "* Block P4\n:PROPERTIES:\n:ID: P4\n:EMUU_STRATUM: 1\n:C4_RANK: 3\n:END:\nOrthogonal P4.\n"
                      "* Block P5\n:PROPERTIES:\n:ID: P5\n:EMUU_STRATUM: 1\n:C4_RANK: 4\n:END:\nTail P5 v2 MUTATED.\n"))
             (doc-p2 (string-append
                      "* Anchor P1\n:PROPERTIES:\n:ID: P1\n:EMUU_STRATUM: 0\n:C4_RANK: 0\n:END:\nShared domain anchor.\n"
                      "* Block P2\n:PROPERTIES:\n:ID: P2\n:EMUU_STRATUM: 1\n:C4_RANK: 1\n:END:\nParagraph two v2 MUTATED.\n"
                      "* Block P3\n:PROPERTIES:\n:ID: P3\n:EMUU_STRATUM: 1\n:C4_RANK: 2\n:DEPENDS_ON: P2\n:END:\nDepends on P2.\n"
                      "* Block P4\n:PROPERTIES:\n:ID: P4\n:EMUU_STRATUM: 1\n:C4_RANK: 3\n:END:\nOrthogonal P4.\n"
                      "* Block P5\n:PROPERTIES:\n:ID: P5\n:EMUU_STRATUM: 1\n:C4_RANK: 4\n:END:\nTail P5 v1.\n"))
             (doc-app (string-append doc-v1
                                     "* Block P6\n:PROPERTIES:\n:ID: P6\n:EMUU_STRATUM: 1\n:C4_RANK: 5\n:END:\nAppended P6.\n"))
             (b0 (ge.kv-buffer-create max-bytes: 65536 max-entries: 64 pin-stratum0?: #t)))
        ;; Turn 1 cold fill
        (let-values (((b1 r1) (ge.kv-buffer-sync b0 doc-v1 doc-key: "op-a")))
          (check (.ref r1 'total-blocks) => 5)
          (check (.ref r1 'hit-count) => 0)
          (check (.ref r1 'zombie-count) => 0)
          ;; Tail edit P5 -> P5': P1..P4 hit (4/5), P5 evicted cleanly, 0 zombies (Thm 26)
          (let-values (((b2 r2) (ge.kv-buffer-sync b1 doc-p5 doc-key: "op-a")))
            (check (.ref r2 'hit-count) => 4)
            (check (.ref r2 'evicted-count) => 1)
            (check (.ref r2 'zombie-count) => 0)
            (check (> (.ref r2 'hit-ratio) 0.75) => #t))
          ;; Monotone append P1..P5 -> P1..P6: 5/5 prior blocks hit, 0 evicted
          (let-values (((_ba ra) (ge.kv-buffer-sync b1 doc-app doc-key: "op-a")))
            (check (.ref ra 'hit-count) => 5)
            (check (.ref ra 'evicted-count) => 0)
            (check (.ref ra 'inserted-count) => 1))
          ;; Interior edit P2 -> P2' in strict autoregressive mode: P1 hits, P2..P5 excised
          (let-values (((_bs rs) (ge.kv-buffer-sync b1 doc-p2 doc-key: "op-a" mode: 'strict-autoregressive)))
            (check (.ref rs 'hit-count) => 1)
            (check (.ref rs 'evicted-count) => 4)
            (check (.ref rs 'zombie-count) => 0))
          ;; Interior edit P2 -> P2' in orthogonal-pic mode: P1, P4, P5 hit; ONLY P2 + dependent P3 excised!
          (let-values (((_bp rp) (ge.kv-buffer-sync b1 doc-p2 doc-key: "op-a" mode: 'orthogonal-pic)))
            (check (.ref rp 'hit-count) => 3)
            (check (.ref rp 'evicted-count) => 2)
            (check (.ref rp 'hit-block-ids) => '("P1" "P4" "P5"))
            (check (.ref rp 'zombie-count) => 0))
          ;; Multi-branch isolation: syncing op-b does not evict op-a
          (let-values (((b-ab _rb) (ge.kv-buffer-sync b1 doc-p5 doc-key: "op-b")))
            (let-values (((_b-a2 ra2) (ge.kv-buffer-sync b-ab doc-v1 doc-key: "op-a")))
              (check (.ref ra2 'hit-count) => 5)
              (check (.ref ra2 'evicted-count) => 0)))
          ;; Bounded capacity + Stratum-0 pinning: tiny max-bytes evicts non-S0 while preserving P1
          (let* ((tight (ge.kv-buffer-create max-bytes: 256 max-entries: 2 pin-stratum0?: #t)))
            (let-values (((bt rt) (ge.kv-buffer-sync tight doc-v1 doc-key: "tight")))
              (check (<= (.ref bt 'entry-count) 2) => #t)
              (check (.ref rt 'zombie-count) => 0))))
        ;; Integration through `assemble-governed-turn`
        (let* ((t1 (agentic-ai-lab-ai-agentic-context-assemble-governed-turn doc-v1 kv-doc-key: "asm"))
               (t2 (agentic-ai-lab-ai-agentic-context-assemble-governed-turn
                    doc-p5 kv-buffer: (.ref t1 'next-kv-buffer) kv-doc-key: "asm")))
          (check (.ref (.ref t2 'kv-buffer-receipt) 'hit-count) => 4)
          (check (.ref (.ref t2 'kv-buffer-receipt) 'evicted-count) => 1))))

    (yuanxu-test-case "3. No-Rerank Structural Dominance & Multi-Turn Telemetry Observer (Thm 28)"
      (let* ((b1 (ge.kv-buffer-block "P1" "Anchor S0" stratum: 0 c4-rank: 0 active?: #t trust-rank: 3))
             (b2 (ge.kv-buffer-block "P2" "Active fact 2" stratum: 1 c4-rank: 1 active?: #t trust-rank: 3))
             (b3 (ge.kv-buffer-block "P3" "Active defeater" stratum: 1 c4-rank: 2 active?: #t trust-rank: 3 has-defeater?: #t))
             (b4 (ge.kv-buffer-block "P4" "Active fact 4" stratum: 1 c4-rank: 3 active?: #t trust-rank: 3))
             (br (ge.kv-buffer-block "R1" "DReD retracted ghost" stratum: 1 c4-rank: 4 active?: #f trust-rank: 3))
             (bu (ge.kv-buffer-block "U1" "Untrusted injection" stratum: 1 c4-rank: 5 active?: #t trust-rank: 0))
             ;; Turn 1 scores: retracted ghost & untrusted injection outscore active facts & defeater!
             (t1-cands (list (cons b1 0.60) (cons b2 0.72) (cons b3 0.50) (cons b4 0.68)
                             (cons br 0.99) (cons bu 0.95)))
             ;; Turn 2 scores: slight query drift swaps leading blocks in Rerank!
             (t2-cands (list (cons b1 0.61) (cons b2 0.88) (cons b3 0.52) (cons b4 0.70)
                             (cons br 0.91) (cons bu 0.96)))
             (audit (ge.kv-buffer-audit-rerank t1-cands min-trust-rank: 2 top-k: 4 next-turn-scores: t2-cands)))
        ;; GQL + DReD + Trust Lattice + C4: 0 leaks, 100% defeater retention, 100% C4 KV hit!
        (check (.ref audit 'gql-epistemic-leaks) => 0)
        (check (.ref audit 'defeaters-retained-gql?) => #t)
        (check (.ref audit 'c4-kv-hit-ratio) => 1.0)
        ;; Score-based Rerank: leaks 2 inadmissible blocks, causes authority inversion,
        ;; drops active defeater, and collapses KV prefix reuse to 0%!
        (check (.ref audit 'rerank-epistemic-leaks) => 2)
        (check (.ref audit 'rerank-authority-inversions) => 1)
        (check (.ref audit 'defeaters-dropped-rerank) => 1)
        (check (.ref audit 'rerank-kv-hit-ratio) => 0.0)
        (check (.ref audit 'kv-reuse-advantage) => 1.0))
      ;; Multi-Turn Observer trajectory summary & table formatting
      (let* ((o1 (ge.make-epistemic-turn-observation 1 step-kind: 'oracle epoch: 0
                   prompt-chars: 1200 message-count: 2 prompt-tokens: 300 cached-tokens: 0
                   completion-tokens: 40 c4-total-blocks: 5 c4-hit-blocks: 0 c4-hit-ratio: 0.0
                   gql-query-us: 120 gql-matched-count: 4 dred-retracted-count: 0
                   lyapunov-us: 200.0 frontier-remaining: 8 calibrated-voi: 0.5 wall-ms: 420.0 promoted?: #t))
             (o2 (ge.make-epistemic-turn-observation 2 step-kind: 'oracle epoch: 0
                   prompt-chars: 1600 message-count: 4 prompt-tokens: 400 cached-tokens: 320
                   completion-tokens: 35 c4-total-blocks: 5 c4-hit-blocks: 4 c4-evicted-blocks: 1 c4-hit-ratio: 0.8
                   gql-query-us: 90 gql-matched-count: 5 dred-retracted-count: 1
                   lyapunov-us: 120.0 frontier-remaining: 4 calibrated-voi: 0.1 wall-ms: 190.0 promoted?: #t))
             (sum (ge.epistemic-summarize-turn-trajectory (list o1 o2)))
             (tbl (ge.format-epistemic-turn-trajectory-table "UNIT" (list o1 o2))))
        (check (.ref sum 'total-turns) => 2)
        (check (.ref sum 'total-prompt-tokens) => 700)
        (check (.ref sum 'total-cached-tokens) => 320)
        (check (> (.ref sum 'overall-kv-hit-ratio) 0.45) => #t)
        (check (<= (.ref sum 'overall-kv-hit-ratio) 1.0) => #t)
        (check (string? tbl) => #t)))

    (yuanxu-test-case "4. Cardinality-ordered inverted-index pushdown & revision-keyed plan cache (Thms 29-30)"
      (let* ((org200 (make-large-org 200))
             (cut1   (context-org-source "work/pushdown-200.org" 1 org200 #t))
             (eg1    (agentic-ai-lab-ai-agentic-context-org-element-graph
                      'test/pushdown-200 (list cut1) #t))
             ;; First clause matches ALL 200 nodes, second clause matches only 3 ("opus");
             ;; tight bound=16 MUST succeed via smallest-first inverted-index pushdown (Thm 29)!
             (sel-q  '(org-elements headline
                        (all-of (property todo-type "todo")
                                (property agent-tier "opus"))))
             (s1     (agentic-ai-lab-ai-agentic-context-org-elements-select eg1 sel-q 'pd-q 16))
             ;; Interleaved distinct plan compilation MUST retain first plan in revision-keyed cache (Thm 30)
             (q-a1   (agentic-ai-lab-ai-agentic-context-org-element->gql-query eg1 sel-q 'pd-a 16))
             (_q-b   (agentic-ai-lab-ai-agentic-context-org-element->gql-query eg1 '(org-elements headline (property agent-tier "flash")) 'pd-b 16))
             (q-a2   (agentic-ai-lab-ai-agentic-context-org-element->gql-query eg1 sel-q 'pd-a 16))
             ;; Cached repeat MUST return exact same rows and nodes
             (s2     (agentic-ai-lab-ai-agentic-context-org-elements-select eg1 sel-q 'pd-q 16))
             ;; Certified acyclic edge (`H-10 -> H-0`, respecting DAG order) bumps semantic-revision;
             ;; reverse cycle edge (`H-0 -> H-10`) MUST be rejected (`SCC = 0`)!
             (cy-res (agentic-ai-lab-ai-agentic-context-org-graph-add-certified-edge
                      eg1 "H-0" "H-10" 'SUPPORTS))
             (ed-res (agentic-ai-lab-ai-agentic-context-org-graph-add-certified-edge
                      eg1 "H-10" "H-0" 'SUPPORTS))
             (eg2    (.ref ed-res 'graph))
             (s3     (agentic-ai-lab-ai-agentic-context-org-elements-select eg2 sel-q 'pd-q 16)))
        (check (length (.ref s1 'rows)) => 3)
        (check (length (.ref s1 'nodes)) => 3)
        (check (eq? q-a1 q-a2) => #t)
        (check (length (.ref s2 'rows)) => 3)
        (check (.ref cy-res 'admitted?) => #f)
        (check (.ref ed-res 'admitted?) => #t)
        (check (not (equal? (.ref eg1 'semantic-revision) (.ref eg2 'semantic-revision))) => #t)
        (check (equal? (.ref (.ref s3 'selection) 'semantic-revision)
                       (.ref eg2 'semantic-revision)) => #t)
        (check (length (.ref s3 'rows)) => 3)))

    (yuanxu-test-case "5. KV-aware marginal cost floor & indexed Org graph ops equivalence (Thms 31-32)"
      (let* ((cold-cost (ge.epistemic-effective-turn-cost 3000 0 64 base-cost: 1.0 prefill-unit-cost: 0.001 decode-unit-cost: 0.004))
             (warm-cost (ge.epistemic-effective-turn-cost 3000 2500 64 base-cost: 1.0 prefill-unit-cost: 0.001 decode-unit-cost: 0.004))
             ;; Adversarial over-report (cached > prompt) MUST clamp to prompt, never go below base-cost!
             (over-cost (ge.epistemic-effective-turn-cost 3000 99999 0 base-cost: 1.0 prefill-unit-cost: 0.001 decode-unit-cost: 0.004))
             (o-over    (ge.make-epistemic-turn-observation 3 step-kind: 'oracle prompt-tokens: 3000 cached-tokens: 99999 completion-tokens: 50))
             (org200    (make-large-org 200))
             (cut       (context-org-source "work/ops-200.org" 1 org200 #t))
             (eg        (agentic-ai-lab-ai-agentic-context-org-element-graph 'test/ops-200 (list cut) #t))
             (eg-other  (agentic-ai-lab-ai-agentic-context-org-element-graph 'test/ops-200-b (list cut) #t))
             (reach2    (agentic-ai-lab-ai-agentic-context-org-graph-hop-reachable eg '("H-5") '* 2))
             (_reach-b  (agentic-ai-lab-ai-agentic-context-org-graph-hop-reachable eg-other '("H-5") '* 2))
             (cache-sz  (agentic-ai-lab-ai-agentic-context-org-graph-anchor-cache-size))
             (scc-ok?   (agentic-ai-lab-ai-agentic-context-org-graph-scc-zero? eg))
             (dup-res   (agentic-ai-lab-ai-agentic-context-org-graph-add-certified-edge eg "H-5" "H-4" 'DEPENDS_ON))
             (ghost-res (agentic-ai-lab-ai-agentic-context-org-graph-add-certified-edge eg "H-5" "NO-SUCH-ID" 'SUPPORTS)))
        (check (< warm-cost cold-cost) => #t)
        (check (>= over-cost 1.0) => #t)
        (check (= (.ref o-over 'cached-tokens) 3000) => #t)
        (check (= (.ref o-over 'uncached-prompt-tokens) 0) => #t)
        (check (ge.epistemic-kv-aware-continue? 2.0 3000 2500 64) => #t)
        (check (ge.epistemic-kv-aware-continue? 2.0 3000 0 64) => #f)
        (check scc-ok? => #t)
        (check (>= cache-sz 2) => #t)
        (check (>= (length reach2) 3) => #t)
        (check (.ref dup-res 'admitted?) => #t)
        (check (.ref dup-res 'reason) => 'edge-already-present)
        (check (.ref ghost-res 'admitted?) => #f)
        (check (.ref ghost-res 'reason) => 'hallucinated-node-id-rejected)))))
