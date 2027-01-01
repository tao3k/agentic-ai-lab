;;; -*- Gerbil -*-
;;; SPDX-FileCopyrightText: 2026 tao3k team and Contributors
;;; SPDX-License-Identifier: Apache-2.0 AND LGPL-2.1-or-later

;;; Fail-Closed JSON-Lines RPC Suite for ASCENT Evidence-Chain Frontier
;;; (`org-evidence-frontier-rpc-test.ss`, Lean 4 Slice 76 / Stage 17).

(import :std/test
        (only-in :std/encoding/json
                 json->string string->json
                 make-JSONReadOptions current-json-read-options)
        (only-in :tao3k/agentic-ai-lab/modules/graph-engine/features/sqlite-turso/org-workspace-host
                 org-workspace-host-handle-json-request))

(export org-evidence-frontier-rpc-test)

(def (parse-json-obj (s : :string))
  (parameterize ((current-json-read-options (make-JSONReadOptions object-as-hash: #t)))
    (string->json s)))

(def (send-rpc tbl)
  (let-values (((stop? raw) (org-workspace-host-handle-json-request (json->string tbl))))
    (values stop? (parse-json-obj raw))))

(def +d1+ (string-append "sha256:" (make-string 64 #\1)))
(def +d2+ (string-append "sha256:" (make-string 64 #\2)))
(def +d3+ (string-append "sha256:" (make-string 64 #\3)))
(def +d4+ (string-append "sha256:" (make-string 64 #\4)))

(def org-evidence-frontier-rpc-test
  (test-suite "Org-Context JSON RPC Evidence-Chain Frontier (Slice 76 / Stage 17)"

    (test-case "reconcile-evidence-frontier enforces weak rejection, stale reopen, wrong-direction seal, and backtrack refusal"
      (let-values (((stop? frame)
                    (send-rpc
                     (list->hash-table
                      (list
                       (cons "id" "req-ev-1")
                       (cons "command" "reconcile-evidence-frontier")
                       (cons "policy" "strict-coding-review")
                       (cons "cut" 3)
                       (cons "candidate_subjects" '("mod/a.ss" "mod/b.ss" "mod/c.ss" "mod/d.ss" "mod/e.ss"))
                       (cons "requested_subjects" '("mod/a.ss" "mod/b.ss"))
                       (cons "prior_entries"
                             (list
                              (list->hash-table
                               (list (cons "entry_id" "e1") (cons "subject" "mod/a.ss")
                                     (cons "recorded_digest" +d1+)
                                     (cons "evidence_strength" "strong-executable")
                                     (cons "evidence_kind" "native-unit-test-probe")
                                     (cons "witness_digest" +d1+)))
                              (list->hash-table
                               (list (cons "entry_id" "e2") (cons "subject" "mod/b.ss")
                                     (cons "recorded_digest" +d2+)
                                     (cons "evidence_strength" "strong-formal")
                                     (cons "evidence_kind" "lean-soundness-theorem")
                                     (cons "witness_digest" +d2+)))
                              (list->hash-table
                               (list (cons "entry_id" "e3") (cons "subject" "mod/c.ss")
                                     (cons "recorded_digest" +d3+)
                                     (cons "direction" "wrong-direction-refuted")
                                     (cons "evidence_strength" "strong-dual")
                                     (cons "evidence_kind" "differential-o0-o1")
                                     (cons "witness_digest" +d3+)))
                              (list->hash-table
                               (list (cons "entry_id" "e4") (cons "subject" "mod/d.ss")
                                     (cons "recorded_digest" +d4+)
                                     (cons "evidence_strength" "weak-prose")
                                     (cons "evidence_kind" "none")
                                     (cons "witness_digest" "")))))
                       (cons "subject_states"
                             (list
                              (list->hash-table
                               (list (cons "subject" "mod/a.ss") (cons "current_digest" +d1+) (cons "dirty" #f) (cons "loc_weight" 120)))
                              (list->hash-table
                               (list (cons "subject" "mod/b.ss") (cons "current_digest" +d3+) (cons "dirty" #f) (cons "loc_weight" 200)))
                              (list->hash-table
                               (list (cons "subject" "mod/c.ss") (cons "current_digest" +d3+) (cons "dirty" #f) (cons "loc_weight" 150)))
                              (list->hash-table
                               (list (cons "subject" "mod/d.ss") (cons "current_digest" +d4+) (cons "dirty" #f) (cons "loc_weight" 80)))
                              (list->hash-table
                               (list (cons "subject" "mod/e.ss") (cons "current_digest" +d1+) (cons "dirty" #f) (cons "loc_weight" 100))))))))))
        (check stop? => #f)
        (check (hash-get frame "ok") => #t)
        (check (hash-get frame "exit_code") => 0)
        (let* ((res (hash-get frame "result"))
               (prog (hash-get res "progress_review"))
               (counts (hash-get res "counts")))
          (check (hash-get res "action_authorized") => #f)
          (check (hash-get res "runtime_executed") => #f)
          (check (hash-get res "bitemporal_cone_dirty") => #t)
          (check (hash-get res "bitemporal_mutation_subjects") => '("mod/b.ss"))
          (check (hash-get res "unexplored_frontier") => '("mod/d.ss" "mod/e.ss"))
          (check (hash-get counts "covered_unchanged") => 2)
          (check (hash-get counts "wrong_direction_sealed") => 1)
          (check (hash-get counts "weak_evidence_rejected") => 1)
          (check (hash-get counts "stale_reverify") => 1)
          (check (hash-get counts "backtrack_violations") => 1)
          (check (hash-get prog "exit_gate_reached") => #f)
          (check (hash-get prog "review_phase_decision") => "refused-backtrack")
          ;; Backtrack violation ONLY hits sealed clean mod/a.ss, NOT reopened stale mod/b.ss
          (check (map (lambda (b) (hash-get b "subject")) (hash-get res "backtrack_violations"))
                 => '("mod/a.ss")))))

    (test-case "reconcile-evidence-frontier reaches exit gate when scope is completely sealed and clean"
      (let-values (((_stop frame)
                    (send-rpc
                     (list->hash-table
                      (list
                       (cons "id" "req-ev-2")
                       (cons "command" "reconcile-evidence-frontier")
                       (cons "policy" (list->hash-table
                                       (list (cons "preset" "strict-coding-review")
                                             (cons "exit_gate_target_pct" 100))))
                       (cons "candidate_subjects" '("mod/a.ss" "mod/c.ss"))
                       (cons "prior_entries"
                             (list
                              (list->hash-table
                               (list (cons "entry_id" "e1") (cons "subject" "mod/a.ss")
                                     (cons "recorded_digest" +d1+)
                                     (cons "evidence_strength" "strong-executable")
                                     (cons "evidence_kind" "native-unit-test-probe")
                                     (cons "witness_digest" +d1+)))
                              (list->hash-table
                               (list (cons "entry_id" "e3") (cons "subject" "mod/c.ss")
                                     (cons "recorded_digest" +d3+)
                                     (cons "direction" "wrong-direction-refuted")
                                     (cons "evidence_strength" "strong-dual")
                                     (cons "evidence_kind" "differential-o0-o1")
                                     (cons "witness_digest" +d3+)))))
                       (cons "subject_states"
                             (list
                              (list->hash-table
                               (list (cons "subject" "mod/a.ss") (cons "current_digest" +d1+) (cons "dirty" #f) (cons "loc_weight" 120)))
                              (list->hash-table
                               (list (cons "subject" "mod/c.ss") (cons "current_digest" +d3+) (cons "dirty" #f) (cons "loc_weight" 150))))))))))
        (check (hash-get frame "ok") => #t)
        (let* ((res (hash-get frame "result"))
               (prog (hash-get res "progress_review")))
          (check (hash-get res "bitemporal_cone_dirty") => #f)
          (check (hash-get prog "loc_coverage_pct") => 100)
          (check (hash-get prog "exit_gate_reached") => #t)
          (check (hash-get prog "review_phase_decision") => "exit-gate-reached"))))

    (test-case "reconcile-evidence-frontier fails closed on unknown strength, preset, or out-of-range target"
      (let-values (((_s1 f1)
                    (send-rpc
                     (list->hash-table
                      (list
                       (cons "id" "req-bad-1")
                       (cons "command" "reconcile-evidence-frontier")
                       (cons "prior_entries"
                             (list (list->hash-table
                                    (list (cons "entry_id" "e1") (cons "subject" "mod/a.ss")
                                          (cons "evidence_strength" "forged-tier"))))))))))
        (check (hash-get f1 "ok") => #f)
        (check (hash-get f1 "exit_code") => 2)
        (check (hash-get (hash-get f1 "result") "action_authorized") => #f))
      (let-values (((_s2 f2)
                    (send-rpc
                     (list->hash-table
                      (list
                       (cons "id" "req-bad-2")
                       (cons "command" "reconcile-evidence-frontier")
                       (cons "policy" "lenient-bypass"))))))
        (check (hash-get f2 "ok") => #f)
        (check (hash-get f2 "exit_code") => 2))
      (let-values (((_s3 f3)
                    (send-rpc
                     (list->hash-table
                      (list
                       (cons "id" "req-bad-3")
                       (cons "command" "reconcile-evidence-frontier")
                       (cons "policy" (list->hash-table (list (cons "exit_gate_target_pct" 101)))))))))
        (check (hash-get f3 "ok") => #f)
        (check (hash-get f3 "exit_code") => 2)))))
