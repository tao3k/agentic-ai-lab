;;; -*- Gerbil -*-
;;; SPDX-FileCopyrightText: 2026 tao3k team and Contributors
;;; SPDX-License-Identifier: Apache-2.0 AND LGPL-2.1-or-later

(import :std/test
        (only-in :clan/poo/object .o .ref)
        (only-in :tao3k/agentic-ai-lab/modules/evidence-assessment/evidence-chain-frontier
                 DefaultEvidenceChainFrontierPolicy
                 EvidenceChainFrontierPolicy.
                 make-evidence-chain-entry
                 make-evidence-chain-subject-state
                 reconcile-evidence-chain-frontier
                 evidence-chain-frontier->wire-alist))

(export evidence-chain-frontier-test)

(def evidence-chain-frontier-test
  (test-suite "AgenticAILab Evidence-Chain & Bi-Temporal Frontier Reconciliation"

    (test-case "Unchanged subjects stay covered, changed/dirty/missing subjects reopen with bitemporal mutations, untouched stay unexplored"
      (let* ((prior
              (list
               (make-evidence-chain-entry "REC-001" "src/alpha.ss" "oid-aaa" status: 'verified source-kind: 'dossier)
               (make-evidence-chain-entry "REC-002" "src/beta.ss" "oid-bbb" status: 'verified source-kind: 'dossier)
               (make-evidence-chain-entry "REC-003" "src/gamma.ss" "oid-ccc" status: 'verified source-kind: 'witness)
               (make-evidence-chain-entry "REC-004" "src/delta.ss" "" status: 'verified source-kind: 'dossier)))
             (states
              (list
               (make-evidence-chain-subject-state "src/alpha.ss" "oid-aaa" dirty?: #f)
               (make-evidence-chain-subject-state "src/beta.ss" "oid-bbb-changed" dirty?: #f)
               (make-evidence-chain-subject-state "src/gamma.ss" "oid-ccc" dirty?: #t)
               (make-evidence-chain-subject-state "src/delta.ss" "oid-ddd" dirty?: #f)
               (make-evidence-chain-subject-state "src/epsilon.ss" "oid-eee" dirty?: #f)))
             (candidates '("src/alpha.ss" "src/beta.ss" "src/gamma.ss" "src/delta.ss" "src/epsilon.ss"))
             (res (reconcile-evidence-chain-frontier
                   prior states candidates
                   policy: DefaultEvidenceChainFrontierPolicy
                   cut: 3))
             (wire (evidence-chain-frontier->wire-alist res)))
        (check-equal? (.ref res 'action-authorized?) #f)
        (check-equal? (.ref res 'runtime-executed?) #f)
        ;; alpha is unchanged & clean -> covered-unchanged
        (check-equal? (map car (.ref res 'covered-unchanged)) '("REC-001"))
        (check-equal? (map cadr (.ref res 'covered-unchanged)) '("src/alpha.ss"))
        ;; beta (digest changed), gamma (dirty), delta (missing prior digest -> fail-closed!) -> stale-reverify
        (check-equal? (.ref res 'bitemporal-mutation-subjects)
                      '("src/beta.ss" "src/delta.ss" "src/gamma.ss"))
        (check-equal? (length (.ref res 'bitemporal-mutations)) 3)
        (check-equal? (.ref res 'bitemporal-cone-dirty?) #t)
        ;; epsilon has zero prior evidence -> unexplored-frontier
        (check-equal? (.ref res 'unexplored-frontier) '("src/epsilon.ss"))
        (check-equal? (cdr (assq 'action-authorized? wire)) #f)
        (check-equal? (cdr (assq 'bitemporal-cone-dirty? wire)) #t)))

    (test-case "All-unchanged prior entries keep bitemporal cone clean and steer frontier purely to unexplored subjects"
      (let* ((prior
              (list
               (make-evidence-chain-entry "REC-010" "src/done.ss" "oid-111")))
             (states
              (list
               (make-evidence-chain-subject-state "src/done.ss" "oid-111" dirty?: #f)
               (make-evidence-chain-subject-state "src/new.ss" "oid-222" dirty?: #f)))
             (res (reconcile-evidence-chain-frontier
                   prior states '("src/done.ss" "src/new.ss")
                   cut: 2)))
        (check-equal? (map cadr (.ref res 'covered-unchanged)) '("src/done.ss"))
        (check-equal? (.ref res 'stale-reverify) '())
        (check-equal? (.ref res 'bitemporal-mutations) '())
        (check-equal? (.ref res 'bitemporal-cone-dirty?) #f)
        (check-equal? (.ref res 'unexplored-frontier) '("src/new.ss"))))

    (test-case "Monotonic no-backtracking refuses re-visiting sealed subjects, weak wrong-direction claims are rejected, and strong refutations advance exit-gate burndown"
      (let* ((good-witness "sha256:1111111111111111111111111111111111111111111111111111111111111111")
             (refute-witness "sha256:2222222222222222222222222222222222222222222222222222222222222222")
             (prior
              (list
               ;; 1. Strong confirmed defect -> sealed
               (make-evidence-chain-entry
                "DET-001" "src/bug.ss" "oid-bug"
                status: 'confirmed-defect direction: 'confirmed-defect
                evidence-strength: 'strong-dual evidence-kind: 'aitia-9layer-witness
                witness-digest: good-witness loc-weight: 600)
               ;; 2. Strong wrong-direction refutation -> sealed & pruned permanently
               (make-evidence-chain-entry
                "REF-001" "src/sound.ss" "oid-sound"
                status: 'refuted-sound direction: 'wrong-direction-refuted
                evidence-strength: 'strong-executable evidence-kind: 'differential-o0-o1
                witness-digest: refute-witness loc-weight: 300)
               ;; 3. Weak prose-only wrong-direction refutation (no sha256 witness!) -> REJECTED!
               (make-evidence-chain-entry
                "WEAK-001" "src/unproven.ss" "oid-unproven"
                status: 'refuted-sound direction: 'wrong-direction-refuted
                evidence-strength: 'weak-prose evidence-kind: 'none
                witness-digest: "" loc-weight: 100)))
             (states
              (list
               (make-evidence-chain-subject-state "src/bug.ss" "oid-bug" dirty?: #f loc-weight: 600)
               (make-evidence-chain-subject-state "src/sound.ss" "oid-sound" dirty?: #f loc-weight: 300)
               (make-evidence-chain-subject-state "src/unproven.ss" "oid-unproven" dirty?: #f loc-weight: 100)))
             (cands '("src/bug.ss" "src/sound.ss" "src/unproven.ss"))
             ;; Case A: Attempt to backtrack on already-sealed `src/sound.ss` + weak entry present
             (res-backtrack
              (reconcile-evidence-chain-frontier
               prior states cands
               requested-subjects: '("src/sound.ss")
               cut: 4))
             (prog-bt (.ref res-backtrack 'progress-review))
             ;; Case B: Replace weak entry with strong evidence and request nothing sealed -> EXIT GATE REACHED!
             (prior-strong
              (list (car prior) (cadr prior)
                    (make-evidence-chain-entry
                     "REF-002" "src/unproven.ss" "oid-unproven"
                     status: 'refuted-sound direction: 'wrong-direction-refuted
                     evidence-strength: 'strong-formal evidence-kind: 'lean-soundness-theorem
                     witness-digest: refute-witness loc-weight: 100)))
             (res-exit
              (reconcile-evidence-chain-frontier
               prior-strong states cands
               requested-subjects: '()
               cut: 5))
             (prog-exit (.ref res-exit 'progress-review)))
        ;; Backtracking on sealed wrong-direction subject is mechanically detected & refused
        (check-equal? (map car (.ref res-backtrack 'backtrack-violations)) '("src/sound.ss"))
        (check-equal? (.ref prog-bt 'review-phase-decision) 'refused-backtrack)
        ;; Weak prose-only refutation NEVER seals `src/unproven.ss` (remains unexplored + flagged weak)
        (check-equal? (map car (.ref res-backtrack 'weak-evidence-rejected)) '("WEAK-001"))
        (check-equal? (.ref res-backtrack 'unexplored-frontier) '("src/unproven.ss"))
        ;; Strong wrong-direction refutation IS sealed & pruned
        (check-equal? (map cadr (.ref res-backtrack 'wrong-direction-sealed)) '("src/sound.ss"))
        ;; Case B: 100% LOC covered with zero weak entries, zero stale, zero backtrack -> EXIT GATE REACHED!
        (check-equal? (.ref prog-exit 'loc-coverage-pct) 100)
        (check-equal? (.ref prog-exit 'sealed-confirmed-count) 1)
        (check-equal? (.ref prog-exit 'sealed-wrong-direction-count) 2)
        (check-equal? (.ref prog-exit 'exit-gate-reached?) #t)
        (check-equal? (.ref prog-exit 'review-phase-decision) 'exit-gate-reached)))))
