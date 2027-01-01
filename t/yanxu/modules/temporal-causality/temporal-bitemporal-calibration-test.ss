;;; -*- Gerbil -*-
;;; SPDX-FileCopyrightText: 2026 tao3k team and Contributors
;;;
;;; SPDX-License-Identifier: Apache-2.0 AND LGPL-2.1-or-later

(import (only-in :tao3k/yuanxu/observability/testing-case yuanxu-test-case)
        (only-in :clan/poo/object .ref)
        :std/test
        :tao3k/agentic-ai-lab/modules/temporal-causality/time/interface
        :tao3k/agentic-ai-lab/modules/temporal-causality/evidence/interface)

(export temporal-bitemporal-calibration-test)

(def (mk-axes id vt kt (vdom "valid.clock") (kdom "knowledge.clock"))
  (agentic-ai-lab-temporal-axes
    id
    (agentic-ai-lab-temporal-instant (string-append id ":vt") vdom vt "test" 'observed)
    (agentic-ai-lab-temporal-instant (string-append id ":kt") kdom kt "test" 'observed)
    #f))

(def temporal-bitemporal-calibration-test
  (test-suite "bi-temporal causal cone and ASCENT Dusa evidence calibration"
    (yuanxu-test-case "bi-temporal cone catches late knowledge-time retraction and ignores unrelated subjects"
      (let* ((sealed (mk-axes "sealed" 10 5))
             (q-clean (mk-axes "q-clean" 10 6))
             (q-late  (mk-axes "q-late" 10 7))
             (m-unrelated (agentic-ai-lab-bitemporal-mutation "m1" "FACT-999" (mk-axes "e1" 10 6)))
             (m-retro     (agentic-ai-lab-bitemporal-mutation "m2" "FACT-102" (mk-axes "e2" 10 7)))
             (r-clean (agentic-ai-lab-bitemporal-cone-assess
                        "cone-clean" '("FACT-101" "FACT-102") sealed q-clean (list m-unrelated)))
             (r-dirty (agentic-ai-lab-bitemporal-cone-assess
                        "cone-dirty" '("FACT-101" "FACT-102") sealed q-late (list m-unrelated m-retro))))
        (check (agentic-ai-lab-bitemporal-cone-receipt? r-clean) => #t)
        (check (.ref r-clean 'cone-dirty?) => #f)
        (check (.ref r-clean 'invalidating-mutation-ids) => '())
        (check (.ref r-dirty 'cone-dirty?) => #t)
        (check (.ref r-dirty 'invalidating-mutation-ids) => '("m2"))
        (check (.ref r-dirty 'runtime-executed?) => #f)))

    (yuanxu-test-case "incomparable clock domains fail closed on causal cone"
      (let* ((sealed (mk-axes "sealed" 10 5 "valid.clock" "knowledge.clock"))
             (query  (mk-axes "query"  10 6 "valid.clock" "knowledge.clock"))
             (m-foreign (agentic-ai-lab-bitemporal-mutation
                          "m-bad" "FACT-101" (mk-axes "e-bad" 10 6 "foreign.clock" "knowledge.clock")))
             (r-fail (agentic-ai-lab-bitemporal-cone-assess
                       "cone-fail" '("FACT-101") sealed query (list m-foreign))))
        (check (.ref r-fail 'cone-dirty?) => #t)
        (check (.ref r-fail 'incomparable-or-unknown?) => #t)))

    (yuanxu-test-case "ASCENT Dusa calibration catches LLM hallucinations and preserves verified ranking"
      (let* ((sp-a (agentic-ai-lab-evidence-calibration-spec
                     "sp-a" "cand-A" "sha-a" "sha-a" "prod-1" "prod-1" #t #t #t #t #t))
             (sp-b (agentic-ai-lab-evidence-calibration-spec
                     "sp-b" "cand-B" "sha-b" "sha-b" "prod-1" "prod-1" #t #t #t #t #t))
             (sp-h (agentic-ai-lab-evidence-calibration-spec
                     "sp-h" "cand-Halluc" "sha-h" "sha-h" "prod-1" "prod-1" #t #f #t #t #t))
             (sp-t (agentic-ai-lab-evidence-calibration-spec
                     "sp-t" "cand-Taint" "sha-t" "sha-t" "prod-1" "prod-1" #t #t #t #t #f))
             (rep-h (agentic-ai-lab-evidence-calibrate "cal-h" sp-h #t 999999))
             (rep-t (agentic-ai-lab-evidence-calibrate "cal-t" sp-t #t 999999))
             (ranked (agentic-ai-lab-evidence-rank-candidates
                       (list (list sp-h #t 999999)
                             (list sp-a #t 1200)
                             (list sp-t #t 888888)
                             (list sp-b #t 2400)))))
        (check (agentic-ai-lab-evidence-calibration-receipt? rep-h) => #t)
        (check (.ref rep-h 'verdict) => 'calibrated-reject)
        (check (.ref rep-h 'hallucination-caught?) => #t)
        (check (.ref rep-h 'broken-edges) => '(hw-unverified))
        (check (.ref rep-h 'effective-score) => 0)
        (check (pair? (.ref rep-h 'dusa-provenance)) => #t)
        (check (.ref (.ref rep-h 'lineage-audit) 'refuted-use-identities) => '("use:cal-h"))
        (check (.ref rep-t 'verdict) => 'decline)
        (check (map (lambda (r) (.ref r 'candidate-identity)) ranked) => '("cand-B" "cand-A"))
        (check (map (lambda (r) (.ref r 'effective-score)) ranked) => '(2400 1200))))

    (yuanxu-test-case "ASCENT Dusa causal tier solver enforces bypass, delta, cold, and decline guards"
      (let ((t-bypass  (agentic-ai-lab-solve-causal-tiers "t1" #t #t #f #t #t #t #t))
            (t-delta   (agentic-ai-lab-solve-causal-tiers "t2" #t #t #t #t #t #t #t))
            (t-cold    (agentic-ai-lab-solve-causal-tiers "t3" #t #t #t #t #t #f #f))
            (t-decline (agentic-ai-lab-solve-causal-tiers "t4" #t #f #f #t #t #t #t)))
        (check (agentic-ai-lab-causal-tier-receipt? t-bypass) => #t)
        (check (.ref t-bypass 'selected-tier) => 'tier-bypass)
        (check (.ref t-delta 'selected-tier) => 'tier-linear-delta)
        (check (.ref t-cold 'selected-tier) => 'tier-full-cold)
        (check (.ref t-decline 'selected-tier) => 'tier-decline)
        (check (.ref t-decline 'admissible-tiers) => '(tier-decline))))))
