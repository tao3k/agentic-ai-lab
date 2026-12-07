;;; -*- Gerbil -*-
;;; SPDX-FileCopyrightText: 2026 tao3k team and Contributors
;;; SPDX-License-Identifier: Apache-2.0 AND LGPL-2.1-or-later

;;; Pure POO Read-Discriminator Observation Ingestion & Monotone Bitemporal
;;; Evidence Re-Seal tests (Lean 4 Slice 80).

(import :std/test
        (only-in :clan/poo/object .ref)
        (only-in :tao3k/agentic-ai-lab/modules/temporal-causality/time/objects
                 agentic-ai-lab-temporal-instant
                 agentic-ai-lab-temporal-axes)
        (only-in :tao3k/agentic-ai-lab/modules/temporal-causality/time/bitemporal-cone
                 agentic-ai-lab-bitemporal-mutation)
        (only-in :tao3k/agentic-ai-lab/modules/evidence-assessment/hypothesis-branch-matrix
                 make-evidence-lineage-node
                 make-competing-hypothesis-spec
                 make-hypothesis-branch-proposal-spec)
        (only-in :tao3k/agentic-ai-lab/modules/evidence-assessment/hypothesis-journal-projection
                 +default-hypothesis-bitemporal-clock-domain+
                 make-evidence-bitemporal-seal)
        (only-in :tao3k/agentic-ai-lab/modules/evidence-assessment/hypothesis-observation-reseal
                 observation-proposer-rank
                 observation-strong-witness-eligible?
                 discriminator-observation-spec?
                 make-discriminator-observation
                 evidence-reseal-spec?
                 make-evidence-reseal
                 observed-resealed-hypothesis-closure?
                 validate-discriminator-observation
                 validate-and-apply-evidence-reseals
                 evaluate-observed-resealed-hypothesis-closure))

(export hypothesis-observation-reseal-test)

(def (mk-mut id subj vt kt (dom +default-hypothesis-bitemporal-clock-domain+))
  (let* ((ev (agentic-ai-lab-temporal-instant
              (string-append id ":vt") dom vt "test:journal" 'observed))
         (ig (agentic-ai-lab-temporal-instant
              (string-append id ":kt") dom kt "test:journal" 'observed))
         (ax (agentic-ai-lab-temporal-axes id ev ig #f)))
    (agentic-ai-lab-bitemporal-mutation id subj ax)))

(def (status-of res hid)
  (let loop ((rest (.ref (.ref (.ref res 'closure-result) 'matrix-result) 'hypotheses)))
    (cond
     ((null? rest) (error "hypothesis not found" hid))
     ((equal? (.ref (car rest) 'hypothesis-id) hid) (.ref (car rest) 'status))
     (else (loop (cdr rest))))))

(def (base-nodes)
  (list
   (make-evidence-lineage-node "ev:leaf-a" strong?: #t fresh?: #t)
   (make-evidence-lineage-node "ev:mid-a" premise-ids: '("ev:leaf-a") strong?: #t fresh?: #t)
   (make-evidence-lineage-node "ev:leaf-b" strong?: #t fresh?: #t)
   (make-evidence-lineage-node "ev:leaf-c" strong?: #t fresh?: #t)))

(def (base-seals)
  (list
   (make-evidence-bitemporal-seal "ev:leaf-a" subject-identity: "subj:auth-log"
                                  sealed-valid-time: 100 sealed-knowledge-time: 100)
   (make-evidence-bitemporal-seal "ev:mid-a" subject-identity: "subj:derived-a"
                                  sealed-valid-time: 100 sealed-knowledge-time: 100)
   (make-evidence-bitemporal-seal "ev:leaf-b" subject-identity: "subj:tls-log"
                                  sealed-valid-time: 100 sealed-knowledge-time: 100)
   (make-evidence-bitemporal-seal "ev:leaf-c" subject-identity: "subj:iam-log"
                                  sealed-valid-time: 100 sealed-knowledge-time: 100)))

(def (base-hypotheses)
  (list
   (make-competing-hypothesis-spec "H1"
     "Token replay via auth-log"
     supporting-evidence-ids: '("ev:mid-a")
     open-questions: '("Q1")
     missing-claim-count: 1
     model-fit-score: 80)
   (make-competing-hypothesis-spec "H2"
     "TLS proxy misconfiguration"
     supporting-evidence-ids: '("ev:leaf-b")
     open-questions: '("Q2")
     missing-claim-count: 3
     model-fit-score: 40)
   (make-competing-hypothesis-spec "H3"
     "Rotated IAM key reuse"
     supporting-evidence-ids: '("ev:leaf-c")
     open-questions: '("Q3")
     missing-claim-count: 2
     model-fit-score: 65)))

(def (base-branches)
  (list
   (make-hypothesis-branch-proposal-spec "B-read-sig"
     "Inspect read-only token signature digest"
     proposer: "investigator-agent"
     branch-kind: 'read-discriminator
     predicted-observations: '(("H1" . "sig-match") ("H2" . "sig-absent") ("H3" . "sig-match"))
     cell-impacts: '(("H1" . benign-observation)
                     ("H2" . benign-observation)
                     ("H3" . benign-observation)))
   (make-hypothesis-branch-proposal-spec "B-read-iam"
     "Inspect read-only IAM rotation metadata"
     proposer: "investigator-agent"
     branch-kind: 'read-discriminator
     predicted-observations: '(("H1" . "iam-unchanged") ("H2" . "iam-unchanged") ("H3" . "iam-rotated"))
     cell-impacts: '(("H1" . benign-observation)
                     ("H2" . benign-observation)
                     ("H3" . benign-observation)))
   (make-hypothesis-branch-proposal-spec "B-revoke"
     "Revoke active credentials"
     proposer: "remediation-agent"
     branch-kind: 'destructive-remediation
     predicted-observations: '(("H1" . "stopped") ("H2" . "outage") ("H3" . "stopped"))
     cell-impacts: '(("H1" . benign-observation)
                     ("H2" . destructive-under-alternative)
                     ("H3" . benign-observation)))))

(def hypothesis-observation-reseal-test
  (test-suite "hypothesis-observation-reseal"
    (test-case "Trust-floor gated observation admission fails closed on invalid roles, destructive branches, and clock mismatch"
      (check (observation-proposer-rank 'model-proposal) => 0)
      (check (observation-proposer-rank 'operator-draft) => 1)
      (check (observation-proposer-rank 'observed-fact) => 2)
      (check (observation-proposer-rank 'signed-attestation) => 3)
      (check (observation-strong-witness-eligible? 'model-proposal) => #f)
      (check (observation-strong-witness-eligible? 'operator-draft) => #f)
      (check (observation-strong-witness-eligible? 'observed-fact) => #t)
      (check (observation-strong-witness-eligible? 'signed-attestation) => #t)

      (let ((obs-ok (make-discriminator-observation
                     "obs-1" "B-read-sig" "ev:obs-1" "sig-match"
                     proposer-role: 'observed-fact
                     observed-valid-time: 120 observed-knowledge-time: 120
                     requested-strong-witness?: #t))
            (obs-model-strong (make-discriminator-observation
                               "obs-bad-trust" "B-read-sig" "ev:obs-bad" "sig-match"
                               proposer-role: 'model-proposal
                               observed-valid-time: 120 observed-knowledge-time: 120
                               requested-strong-witness?: #t))
            (obs-dest (make-discriminator-observation
                       "obs-dest" "B-revoke" "ev:obs-dest" "stopped"
                       branch-kind: 'destructive-remediation
                       proposer-role: 'signed-attestation
                       observed-valid-time: 120 observed-knowledge-time: 120
                       requested-strong-witness?: #t))
            (obs-clock (make-discriminator-observation
                        "obs-clock" "B-read-sig" "ev:obs-clock" "sig-match"
                        proposer-role: 'observed-fact
                        clock-domain: "foreign.clock.v9"
                        observed-valid-time: 120 observed-knowledge-time: 120
                        requested-strong-witness?: #t)))
        (check (discriminator-observation-spec? obs-ok) => #t)
        (check (validate-discriminator-observation
                obs-ok query-clock-domain: +default-hypothesis-bitemporal-clock-domain+) => #t)
        (check-exception
         (validate-discriminator-observation
          obs-model-strong query-clock-domain: +default-hypothesis-bitemporal-clock-domain+)
         error?)
        (check-exception
         (validate-discriminator-observation
          obs-dest query-clock-domain: +default-hypothesis-bitemporal-clock-domain+)
         error?)
        (check-exception
         (validate-discriminator-observation
          obs-clock query-clock-domain: +default-hypothesis-bitemporal-clock-domain+)
         error?)))

    (test-case "Monotone bitemporal re-seal heals invalidated lineage and still re-invalidates on newer WAL mutations"
      (let* ((mut1 (mk-mut "mut-auth-1" "subj:auth-log" 110 115))
             (before (evaluate-observed-resealed-hypothesis-closure
                      (base-nodes) (list mut1) (base-hypotheses) (base-branches)
                      query-valid-time: 200 query-knowledge-time: 200
                      evidence-seals: (base-seals)))
             (reseal-ok (make-evidence-reseal
                         "rs-1" "ev:leaf-a"
                         subject-identity: "subj:auth-log"
                         resealed-valid-time: 130 resealed-knowledge-time: 130
                         proposer-role: 'observed-fact
                         observation-ref: "obs-heal"))
             (healed (evaluate-observed-resealed-hypothesis-closure
                      (base-nodes) (list mut1) (base-hypotheses) (base-branches)
                      reseals: (list reseal-ok)
                      query-valid-time: 200 query-knowledge-time: 200
                      evidence-seals: (base-seals)))
             (mut2 (mk-mut "mut-auth-2" "subj:auth-log" 140 150))
             (reinvalidated (evaluate-observed-resealed-hypothesis-closure
                             (base-nodes) (list mut1 mut2) (base-hypotheses) (base-branches)
                             reseals: (list reseal-ok)
                             query-valid-time: 200 query-knowledge-time: 200
                             evidence-seals: (base-seals))))
        (check (evidence-reseal-spec? reseal-ok) => #t)
        (check (observed-resealed-hypothesis-closure? healed) => #t)
        ;; Before reseal: H1 is lineage-invalidated via ev:leaf-a -> ev:mid-a
        (check (status-of before "H1") => 'lineage-invalidated)
        (check (status-of before "H2") => 'surviving)
        ;; After monotone reseal (130 >= 115): H1 heals cleanly to surviving!
        (check (status-of healed "H1") => 'surviving)
        (check (.ref (.ref healed 'closure-result) 'reopened-evidence-ids) => '())
        (check (.ref healed 'applied-reseal-ids) => '("rs-1"))
        ;; After newer mutation (150 > 130): H1 is invalidated again fail-closed!
        (check (status-of reinvalidated "H1") => 'lineage-invalidated)
        ;; Fail-closed reseal rejections: backward vt, backward kt, foreign clock, untrusted proposer
        (check-exception
         (validate-and-apply-evidence-reseals
          (base-seals)
          (list (make-evidence-reseal "rs-back-vt" "ev:leaf-a" subject-identity: "subj:auth-log"
                                      resealed-valid-time: 90 resealed-knowledge-time: 130)))
         error?)
        (check-exception
         (validate-and-apply-evidence-reseals
          (base-seals)
          (list (make-evidence-reseal "rs-back-kt" "ev:leaf-a" subject-identity: "subj:auth-log"
                                      resealed-valid-time: 130 resealed-knowledge-time: 90)))
         error?)
        (check-exception
         (validate-and-apply-evidence-reseals
          (base-seals)
          (list (make-evidence-reseal "rs-bad-dom" "ev:leaf-a" subject-identity: "subj:auth-log"
                                      resealed-valid-time: 130 resealed-knowledge-time: 130
                                      clock-domain: "foreign.clock.v9")))
         error?)
        (check-exception
         (validate-and-apply-evidence-reseals
          (base-seals)
          (list (make-evidence-reseal "rs-untrusted" "ev:leaf-a" subject-identity: "subj:auth-log"
                                      resealed-valid-time: 130 resealed-knowledge-time: 130
                                      proposer-role: 'model-proposal)))
         error?)))

    (test-case "Selective observation pruning preserves all consistent competing hypotheses, heuristic invariance & non-authority"
      (let* ((mut1 (mk-mut "mut-auth-1" "subj:auth-log" 110 115))
             (reseal-ok (make-evidence-reseal
                         "rs-1" "ev:leaf-a" subject-identity: "subj:auth-log"
                         resealed-valid-time: 130 resealed-knowledge-time: 130
                         proposer-role: 'observed-fact))
             (obs1 (make-discriminator-observation
                    "obs-sig" "B-read-sig" "ev:obs-sig" "sig-match"
                    proposer-role: 'observed-fact
                    observed-valid-time: 135 observed-knowledge-time: 135
                    requested-strong-witness?: #t))
             (res (evaluate-observed-resealed-hypothesis-closure
                   (base-nodes) (list mut1) (base-hypotheses) (base-branches)
                   observations: (list obs1)
                   reseals: (list reseal-ok)
                   query-valid-time: 200 query-knowledge-time: 200
                   evidence-seals: (base-seals)))
             (perturbed-hyps
              (map (lambda (h)
                     (make-competing-hypothesis-spec
                      (.ref h 'hypothesis-id)
                      (.ref h 'claim)
                      supporting-evidence-ids: (.ref h 'supporting-evidence-ids)
                      contradicting-evidence-ids: (.ref h 'contradicting-evidence-ids)
                      open-questions: (.ref h 'open-questions)
                      missing-claim-count: 999
                      model-fit-score: 1))
                   (base-hypotheses)))
             (res-perturbed
              (evaluate-observed-resealed-hypothesis-closure
               (base-nodes) (list mut1) perturbed-hyps (base-branches)
               observations: (list obs1)
               reseals: (list reseal-ok)
               query-valid-time: 200 query-knowledge-time: 200
               evidence-seals: (base-seals)))
             (weak-model-obs
              (make-discriminator-observation
               "obs-model-weak" "B-read-sig" "ev:obs-model-weak" "sig-match"
               proposer-role: 'model-proposal
               observed-valid-time: 135 observed-knowledge-time: 135
               requested-strong-witness?: #f))
             (res-weak
              (evaluate-observed-resealed-hypothesis-closure
               (base-nodes) (list mut1) (base-hypotheses) (base-branches)
               observations: (list weak-model-obs)
               reseals: (list reseal-ok)
               query-valid-time: 200 query-knowledge-time: 200
               evidence-seals: (base-seals))))
        ;; H2 disagrees with "sig-match" -> contradicted-with-witness
        (check (status-of res "H2") => 'contradicted-with-witness)
        ;; BOTH H1 and H3 agree with "sig-match" -> BOTH survive (zero single-path collapse!)
        (check (status-of res "H1") => 'surviving)
        (check (status-of res "H3") => 'surviving)
        ;; All 3 hypotheses preserved 1-to-1
        (check (length (.ref (.ref (.ref res 'closure-result) 'matrix-result) 'hypotheses)) => 3)
        ;; Next read-only discriminator automatically narrows to B-read-iam (discriminates H1 vs H3!)
        (check (map (lambda (d) (.ref d 'branch-id))
                    (.ref (.ref res 'closure-result) 'read-discriminators))
               => '("B-read-iam"))
        ;; Model-proposal weak observation NEVER eliminates H2!
        (check (status-of res-weak "H2") => 'surviving)
        ;; Bit-for-bit heuristic invariance under missing-claim-count & model-fit-score perturbations
        (check (.ref res 'semantic-digest) => (.ref res-perturbed 'semantic-digest))
        ;; Unconditional zero execution authority
        (check (.ref res 'favored-path-collapsed?) => #f)
        (check (.ref res 'missing-claim-likelihood-inferred?) => #f)
        (check (.ref res 'destructive-ranked?) => #f)
        (check (.ref res 'authenticates-evidence?) => #f)
        (check (.ref res 'establishes-attribution?) => #f)
        (check (.ref res 'grants-tool-execution?) => #f)
        (check (.ref res 'authorizes-effect?) => #f)
        (check (.ref res 'runtime-executed?) => #f)))))
