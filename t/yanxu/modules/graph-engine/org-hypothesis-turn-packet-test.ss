;;; -*- Gerbil -*-
;;; SPDX-FileCopyrightText: 2026 tao3k team and Contributors
;;; SPDX-License-Identifier: Apache-2.0 AND LGPL-2.1-or-later

;;; Pure POO tests for Stage 20 / Lean 4 Slice 79:
;;; Two-Zone KV-Prefix-Stable Hypothesis & Read-Discriminator Turn Packet
;;; (`modules/graph-engine/org-hypothesis-turn-packet.ss`).

(import :std/test
        (only-in :clan/poo/object .ref)
        (only-in :tao3k/agentic-ai-lab/modules/evidence-assessment/hypothesis-branch-matrix
                 make-evidence-lineage-node
                 make-competing-hypothesis-spec
                 make-hypothesis-branch-proposal-spec)
        (only-in :tao3k/agentic-ai-lab/modules/evidence-assessment/hypothesis-journal-projection
                 make-evidence-bitemporal-seal
                 evaluate-journal-projected-hypothesis-closure)
        (only-in :tao3k/agentic-ai-lab/modules/graph-engine/org-temporal-gql-context
                 make-org-bitemporal-mutation)
        (only-in :tao3k/agentic-ai-lab/modules/graph-engine/org-context-session
                 open-org-context-session
                 org-context-session->turn-packet)
        (only-in :tao3k/agentic-ai-lab/modules/graph-engine/org-hypothesis-turn-packet
                 two-zone-hypothesis-turn-packet?
                 zone2-hypothesis-card?
                 zone2-hypothesis-omission-entry?
                 build-two-zone-hypothesis-turn-packet))

(export org-hypothesis-turn-packet-test)

(def +sample-org-doc+
  (string-append
   ":PROPERTIES:\n"
   ":ID: doc-incident\n"
   ":CONTRACT_ID: context.governance.rules.v1\n"
   ":CONTRACT_REVISION: 1\n"
   ":PROJECT_ID: agentic-ai-lab\n"
   ":END:\n"
   "#+title: Security Incident Investigation\n\n"
   "* TODO Verify ingress audit trail\n"
   ":PROPERTIES:\n"
   ":ID: ob-ingress-audit\n"
   ":OBLIGATION_KIND: gate\n"
   ":REQUIRED_EVIDENCE: ev-ingress-log\n"
   ":MIN_TRUST_ROLE: observed-fact\n"
   ":DISCLOSURE_FLOOR: 2\n"
   ":END:\n"
   "Collect raw ingress audit logs before taking any remediation action.\n\n"
   "* TODO Correlate lateral movement telemetry\n"
   ":PROPERTIES:\n"
   ":ID: ob-lateral-telemetry\n"
   ":OBLIGATION_KIND: gate\n"
   ":DEPENDS_ON: ob-ingress-audit\n"
   ":REQUIRED_EVIDENCE: ev-lateral-trace\n"
   ":MIN_TRUST_ROLE: observed-fact\n"
   ":DISCLOSURE_FLOOR: 2\n"
   ":END:\n"
   "Compare east-west flow records against expected baseline.\n"))

(def (make-fixture-nodes)
  (list
   (make-evidence-lineage-node "ev-root-a")
   (make-evidence-lineage-node "ev-derived-a" premise-ids: '("ev-root-a"))
   (make-evidence-lineage-node "ev-clean-b")
   (make-evidence-lineage-node "ev-clean-c")
   (make-evidence-lineage-node "ev-contra-c" strong?: #t fresh?: #t)))

(def (make-fixture-seals)
  (list
   (make-evidence-bitemporal-seal "ev-root-a"
                                  subject-identity: "subj:ingress-log"
                                  sealed-valid-time: 100
                                  sealed-knowledge-time: 100)
   (make-evidence-bitemporal-seal "ev-derived-a"
                                  subject-identity: "subj:derived-a"
                                  sealed-valid-time: 100
                                  sealed-knowledge-time: 100)
   (make-evidence-bitemporal-seal "ev-clean-b"
                                  subject-identity: "subj:clean-b"
                                  sealed-valid-time: 100
                                  sealed-knowledge-time: 100)
   (make-evidence-bitemporal-seal "ev-clean-c"
                                  subject-identity: "subj:clean-c"
                                  sealed-valid-time: 100
                                  sealed-knowledge-time: 100)
   (make-evidence-bitemporal-seal "ev-contra-c"
                                  subject-identity: "subj:contra-c"
                                  sealed-valid-time: 100
                                  sealed-knowledge-time: 100)))

(def (make-fixture-hypotheses (missing-a 0) (fit-a 10) (missing-b 0) (fit-b 10))
  (list
   (make-competing-hypothesis-spec
    "H-alpha"
    "Compromised API gateway token initiated unauthorized ingress replay"
    supporting-evidence-ids: '("ev-derived-a")
    open-questions: '("Does gateway key rotation timestamp predate replay?")
    missing-claim-count: missing-a
    model-fit-score: fit-a)
   (make-competing-hypothesis-spec
    "H-beta"
    "Benign retry storm from canary deployment triggered burst alerts"
    supporting-evidence-ids: '("ev-clean-b")
    open-questions: '("Did canary deploy SHA match burst window?")
    missing-claim-count: missing-b
    model-fit-score: fit-b)
   (make-competing-hypothesis-spec
    "H-gamma"
    "Stale firewall rule misrouted health probes to staging tier"
    supporting-evidence-ids: '("ev-clean-c")
    contradicting-evidence-ids: '("ev-contra-c")
    open-questions: '("Were staging firewall counters incremented?"))))

(def (make-fixture-branches)
  (list
   (make-hypothesis-branch-proposal-spec
    "B-read-cheap"
    "Inspect read-only gateway token issuance ledger for replay nonce"
    proposer: "agent-investigator"
    branch-kind: 'read-discriminator
    evidence-refs: '("ev-clean-b")
    predicted-observations: '(("H-alpha" . "foreign-nonce-present")
                              ("H-beta" . "canary-nonce-only")
                              ("H-gamma" . "no-gateway-hit"))
    cell-impacts: '(("H-alpha" . benign-observation)
                    ("H-beta" . benign-observation)
                    ("H-gamma" . benign-observation)))
   (make-hypothesis-branch-proposal-spec
    "B-destructive"
    "Revoke all production gateway signing keys immediately"
    proposer: "agent-remediator"
    branch-kind: 'destructive-remediation
    evidence-refs: '("ev-derived-a")
    predicted-observations: '(("H-alpha" . "session-terminated")
                              ("H-beta" . "production-outage")
                              ("H-gamma" . "production-outage"))
    cell-impacts: '(("H-alpha" . benign-observation)
                    ("H-beta" . destructive-under-alternative)
                    ("H-gamma" . destructive-under-alternative)))))

(def org-hypothesis-turn-packet-test
  (test-suite "Two-Zone KV-Prefix-Stable Hypothesis Turn Packet (Stage 20 / Slice 79)"
    (test-case "Zone-1 zero-drift, selective Zone-2 L3 escalation, omission exactness, and heuristic invariance"
      (let* ((sess (open-org-context-session "incident.org"
                                             entry-org-text: +sample-org-doc+
                                             ledger-mode: 'journal))
             (base-pkt (org-context-session->turn-packet sess))
             (nodes (make-fixture-nodes))
             (seals (make-fixture-seals))
             (hyps (make-fixture-hypotheses))
             (branches (make-fixture-branches))
             ;; Turn 1: Clean WAL (zero mutations)
             (jres-clean (evaluate-journal-projected-hypothesis-closure
                          nodes '() hyps branches
                          query-valid-time: 200
                          query-knowledge-time: 200
                          evidence-seals: seals
                          branch-costs: '(("B-read-cheap" . 2) ("B-destructive" . 0))))
             (pkt-clean (build-two-zone-hypothesis-turn-packet sess jres-clean)))
        (check (two-zone-hypothesis-turn-packet? pkt-clean) => #t)
        ;; Zone-1 matches base session turn packet bit-for-bit
        (check (.ref pkt-clean 'zone1-prefix-text) => (.ref base-pkt 'zone1-prefix-text))
        (check (.ref pkt-clean 'zone1-prefix-digest) => (.ref base-pkt 'zone1-prefix-digest))
        ;; Selective disclosure: H-alpha & H-beta folded at L1; H-gamma contested at L2; zero L3
        (check (.ref pkt-clean 'escalated-l3-hypothesis-ids) => '())
        (check (.ref pkt-clean 'contested-l2-hypothesis-ids) => '("H-gamma"))
        (check (.ref pkt-clean 'folded-l1-hypothesis-ids) => '("H-alpha" "H-beta"))
        (check (map (lambda (o) (.ref o 'hypothesis-id))
                    (.ref pkt-clean 'hypothesis-omission-receipt))
               => '("H-alpha" "H-beta"))
        ;; Only clean read-discriminator ranked; destructive NEVER ranked
        (check (map (lambda (d) (.ref d 'branch-id)) (.ref pkt-clean 'read-discriminators))
               => '("B-read-cheap"))
        ;; Progressive compression strictly positive vs full unfiltered dump
        (check (> (.ref pkt-clean 'full-unfiltered-hypothesis-bytes)
                  (.ref pkt-clean 'zone2-hypothesis-bytes))
               => #t)
        (check (> (.ref pkt-clean 'hypothesis-compression-ratio-pct) 0) => #t)
        ;; Unconditional zero-authority & anti-collapse flags
        (check (.ref pkt-clean 'favored-path-collapsed?) => #f)
        (check (.ref pkt-clean 'missing-claim-likelihood-inferred?) => #f)
        (check (.ref pkt-clean 'destructive-ranked?) => #f)
        (check (.ref pkt-clean 'evidence-authenticated?) => #f)
        (check (.ref pkt-clean 'attribution-established?) => #f)
        (check (.ref pkt-clean 'tool-execution-granted?) => #f)
        (check (.ref pkt-clean 'action-authorized?) => #f)
        (check (.ref pkt-clean 'runtime-executed?) => #f)

        ;; Turn 2: In-cone WAL mutation invalidates subj:ingress-log -> ev-root-a -> ev-derived-a -> H-alpha
        (let* ((wal-muts (list (make-org-bitemporal-mutation
                                "mut:ingress-replay-retracted"
                                "subj:ingress-log"
                                150 160)))
               (jres-dirty (evaluate-journal-projected-hypothesis-closure
                            nodes wal-muts hyps branches
                            query-valid-time: 200
                            query-knowledge-time: 200
                            evidence-seals: seals
                            branch-costs: '(("B-read-cheap" . 2) ("B-destructive" . 0))))
               (pkt-dirty (build-two-zone-hypothesis-turn-packet sess jres-dirty)))
          (check (two-zone-hypothesis-turn-packet? pkt-dirty) => #t)
          ;; Zone-1 KV-Prefix ZERO DRIFT across WAL mutation + L3 escalation!
          (check (.ref pkt-dirty 'zone1-prefix-digest) => (.ref pkt-clean 'zone1-prefix-digest))
          (check (.ref pkt-dirty 'zone1-prefix-text) => (.ref pkt-clean 'zone1-prefix-text))
          ;; Selective L3 escalation: ONLY H-alpha escalates to L3; disjoint H-beta stays L1!
          (check (.ref pkt-dirty 'escalated-l3-hypothesis-ids) => '("H-alpha"))
          (check (.ref pkt-dirty 'contested-l2-hypothesis-ids) => '("H-gamma"))
          (check (.ref pkt-dirty 'folded-l1-hypothesis-ids) => '("H-beta"))
          (check (map (lambda (o) (.ref o 'hypothesis-id))
                      (.ref pkt-dirty 'hypothesis-omission-receipt))
                 => '("H-beta"))
          (check (.ref pkt-dirty 'reopened-evidence-ids) => '("ev-root-a"))
          (check (.ref pkt-dirty 'invalidating-mutation-ids) => '("mut:ingress-replay-retracted"))
          (let ((card-a (car (.ref pkt-dirty 'hypothesis-cards))))
            (check (zone2-hypothesis-card? card-a) => #t)
            (check (.ref card-a 'hypothesis-id) => "H-alpha")
            (check (.ref card-a 'disclosure-level) => 'L3)
            (check (.ref card-a 'escalation-reason) => 'wal-lineage-invalidation)
            (check (.ref card-a 'stale-lineage-refs) => '("ev-derived-a"))
            (check (.ref card-a 'omitted-at-l1?) => #f))

          ;; Turn 3: Explicit drill-down on H-beta escalates H-beta to L3 without drifting Zone 1!
          (let ((pkt-drilled (build-two-zone-hypothesis-turn-packet
                              sess jres-dirty
                              drill-down-hypothesis-ids: '("H-beta"))))
            (check (.ref pkt-drilled 'zone1-prefix-digest) => (.ref pkt-clean 'zone1-prefix-digest))
            (check (.ref pkt-drilled 'escalated-l3-hypothesis-ids) => '("H-alpha" "H-beta"))
            (check (.ref pkt-drilled 'folded-l1-hypothesis-ids) => '())
            (check (.ref pkt-drilled 'hypothesis-omission-receipt) => '()))

          ;; Turn 4: Heuristic Invariance — wildly perturbing missing-claim-count & model-fit-score
          (let* ((hyps-perturbed (make-fixture-hypotheses 999 99999 42 1))
                 (jres-pert (evaluate-journal-projected-hypothesis-closure
                             nodes wal-muts hyps-perturbed branches
                             query-valid-time: 200
                             query-knowledge-time: 200
                             evidence-seals: seals
                             branch-costs: '(("B-read-cheap" . 2) ("B-destructive" . 0))))
                 (pkt-pert (build-two-zone-hypothesis-turn-packet sess jres-pert)))
            (check (.ref pkt-pert 'zone1-prefix-digest) => (.ref pkt-dirty 'zone1-prefix-digest))
            (check (.ref pkt-pert 'zone2-hypothesis-digest) => (.ref pkt-dirty 'zone2-hypothesis-digest))
            (check (.ref pkt-pert 'zone2-hypothesis-text) => (.ref pkt-dirty 'zone2-hypothesis-text))
            (check (.ref pkt-pert 'escalated-l3-hypothesis-ids) => '("H-alpha"))
            (check (.ref pkt-pert 'folded-l1-hypothesis-ids) => '("H-beta"))))))

    (test-case "Fail-closed validation rejects malformed drill-down-hypothesis-ids"
      (let* ((sess (open-org-context-session "incident.org"
                                             entry-org-text: +sample-org-doc+))
             (jres (evaluate-journal-projected-hypothesis-closure
                    (make-fixture-nodes) '() (make-fixture-hypotheses) (make-fixture-branches)
                    query-valid-time: 200 query-knowledge-time: 200
                    evidence-seals: (make-fixture-seals))))
        (check-exception
         (build-two-zone-hypothesis-turn-packet sess jres drill-down-hypothesis-ids: '(""))
         true)
        (check-exception
         (build-two-zone-hypothesis-turn-packet sess jres drill-down-hypothesis-ids: '(123))
         true)))))
