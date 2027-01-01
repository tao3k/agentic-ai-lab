;;; -*- Gerbil -*-
;;; SPDX-FileCopyrightText: 2026 tao3k team and Contributors
;;; SPDX-License-Identifier: Apache-2.0 AND LGPL-2.1-or-later

;;; Verification suite for scale-free pure Org context library extensions:
;;;   1. `context-org-document`: unbounded `:ID:` anchors without GitOps contract headers
;;;      (Org documents declared hygienically via `org-document` / `org-section` AST macros)
;;;   2. Native Org -> ISO GQL relations (`RESONATED_WITH`, `ANSWERS`, `FOLLOWS`, `SUPPORTS`)
;;;   3. Pure functional `org-graph-hop-reachable`, `org-graph-scc-zero?`, and
;;;      `org-graph-add-certified-edge` (fail-closed on hallucinated IDs & cycles)
;;;   4. Non-prefix 5-mode `kv-structural-admit` (tenant isolation + strict 0-ULP track)
;;;   5. `endorse-org-trigger-proposal` composing real `ast-auto-repair` +
;;;      `Proposer != Endorser` endorsement receipt + `SCC = 0` graph admission

(import :std/test
        (only-in :tao3k/yuanxu/observability/testing-case yuanxu-test-case)
        (only-in :clan/poo/object .ref)
        (only-in :std/string/misc string-contains)
        :tao3k/agentic-ai-lab/modules/ai-agentic-context/org-contract/syntax
        :tao3k/agentic-ai-lab/modules/ai-agentic-context/org-contract/elements
        :tao3k/agentic-ai-lab/modules/ai-agentic-context/funs-org-elements-gql
        :tao3k/agentic-ai-lab/modules/ai-agentic-context/funs-org-repair
        :tao3k/agentic-ai-lab/modules/ai-agentic-context/funs-trust-lattice
        :tao3k/agentic-ai-lab/modules/ai-agentic-context/objects)

(export org-scale-free-inference-library-test)

(def (build-scale-free-org-doc n-sections)
  (org-document-from-specs
   "Scale-Free Inference Corpus"
   (let loop ((i 1) (acc '()))
     (if (> i n-sections)
       (reverse acc)
       (let ((id (string-append "sec-" (number->string i)))
             (title (string-append "Section " (number->string i)))
             (text (string-append "Lossless Org discourse block " (number->string i) ".")))
         (loop (+ i 1)
               (cons (if (> i 1)
                       (org-section 1 title
                         (properties ("ID" id)
                                     ("FOLLOWS" (string-append "sec-" (number->string (- i 1)))))
                         (body text))
                       (org-section 1 title
                         (properties ("ID" id))
                         (body text)))
                     acc)))))))

(def org-scale-free-inference-library-test
  (test-suite "Scale-Free Org Context, Structural KV Admission & Trigger Endorsement Library"

    (yuanxu-test-case "Scale-free context-org-document admits > 32 :ID: anchors without GitOps headers"
      (let* ((raw (build-scale-free-org-doc 40))
             (cut (context-org-document "corpus/scale-free.org" 1 raw))
             (eg (agentic-ai-lab-ai-agentic-context-org-element-graph
                  'test/scale-free-doc (list cut) #t))
             (sel (agentic-ai-lab-ai-agentic-context-org-elements-select
                   eg '(org-elements headline (follows target)) 'q-follows 64)))
        (check (.ref cut 'contract-identity) => "context.org.document.v1")
        (check (length (.ref cut 'nodes)) => 40)
        (check (agentic-ai-lab-ai-agentic-context-org-graph-scc-zero? eg) => #t)
        (check (and (string-contains (.ref sel 'gql) "FOLLOWS") #t) => #t)
        (check (length (.ref sel 'nodes)) => 39)
        (let ((hops (agentic-ai-lab-ai-agentic-context-org-graph-hop-reachable
                     eg '("sec-5") '(FOLLOWS) 2)))
          (check (length hops) => 3))))

    (yuanxu-test-case "Certified SCC=0 edge writeback (RESONATED_WITH) & fail-closed cycle/ghost rejection"
      (let* ((doc
              (org-document "Dual Jump Turn"
                (org-section 1 "Root Question"
                  (properties ("ID" "q-1"))
                  (body "What is the invariant?"))
                (org-section 1 "Settled Answer"
                  (properties ("ID" "a-1") ("ANSWERS" "q-1"))
                  (body "Zero-ULP equivalence."))
                (org-section 1 "Implicit Prose Needle"
                  (properties ("ID" "needle-1"))
                  (body "Hidden semantic bridge."))))
             (cut (context-org-document "chat/turn.org" 1 doc))
             (eg (agentic-ai-lab-ai-agentic-context-org-element-graph
                  'test/dual-jump (list cut) #t))
             (ok-wb (agentic-ai-lab-ai-agentic-context-org-graph-add-certified-edge
                     eg "a-1" "needle-1" 'RESONATED_WITH))
             (eg2 (.ref ok-wb 'graph))
             (bad-cyc (agentic-ai-lab-ai-agentic-context-org-graph-add-certified-edge
                       eg2 "q-1" "a-1" 'RESONATED_WITH))
             (bad-ghost (agentic-ai-lab-ai-agentic-context-org-graph-add-certified-edge
                         eg2 "a-1" "ghost-node" 'RESONATED_WITH))
             (res-sel (agentic-ai-lab-ai-agentic-context-org-elements-select
                       eg2 '(org-elements headline (resonated-with target)) 'q-res 32)))
        (check (.ref ok-wb 'admitted?) => #t)
        (check (.ref ok-wb 'reason) => 'edge-admitted)
        (check (agentic-ai-lab-ai-agentic-context-org-graph-scc-zero? eg2) => #t)
        (check (.ref bad-cyc 'admitted?) => #f)
        (check (.ref bad-cyc 'reason) => 'scc-cycle-rejected)
        (check (.ref bad-ghost 'admitted?) => #f)
        (check (.ref bad-ghost 'reason) => 'hallucinated-node-id-rejected)
        (check (and (string-contains (.ref res-sel 'gql) "RESONATED_WITH") #t) => #t)
        (check (length (.ref res-sel 'nodes)) => 1)))

    (yuanxu-test-case "Non-prefix 5-mode kv-structural-admit enforces tenant isolation & strict 0-ULP track"
      (let ((ok-sib (agentic-ai-lab-ai-agentic-context-kv-structural-admit
                     "org-a" "user-1" "rest-1" "anchor-0"
                     "org-a" "user-1" "rest-1" "anchor-0"
                     'mode-2-sibling 'strict-bit-zero-ulp #t #t))
            (bad-dom (agentic-ai-lab-ai-agentic-context-kv-structural-admit
                      "org-a" "user-1" "rest-1" "anchor-0"
                      "org-b" "user-1" "rest-1" "anchor-0"
                      'mode-2-sibling 'strict-bit-zero-ulp #t #t))
            (bad-anc (agentic-ai-lab-ai-agentic-context-kv-structural-admit
                      "org-a" "user-1" "rest-1" "anchor-0"
                      "org-a" "user-1" "rest-1" "anchor-diff"
                      'mode-1-star 'strict-bit-zero-ulp #t #t))
            (bad-m3 (agentic-ai-lab-ai-agentic-context-kv-structural-admit
                     "org-a" "user-1" "rest-1" "anchor-0"
                     "org-a" "user-1" "rest-1" "anchor-0"
                     'mode-3-diff 'strict-bit-zero-ulp #t #t))
            (ok-m3 (agentic-ai-lab-ai-agentic-context-kv-structural-admit
                    "org-a" "user-1" "rest-1" "anchor-0"
                    "org-a" "user-1" "rest-1" "anchor-0"
                    'mode-3-diff 'measure-conserving-splice #t #t))
            (bad-gdn (agentic-ai-lab-ai-agentic-context-kv-structural-admit
                      "org-a" "user-1" "rest-1" "anchor-0"
                      "org-a" "user-1" "rest-1" "anchor-0"
                      'mode-2-sibling 'strict-bit-zero-ulp #f #t)))
        (check (.ref ok-sib 'reuse-admitted?) => #t)
        (check (.ref bad-dom 'reuse-admitted?) => #f)
        (check (.ref bad-dom 'reason) => 'cross-domain-kv-blocked)
        (check (.ref bad-anc 'reuse-admitted?) => #f)
        (check (.ref bad-anc 'reason) => 'stratum-zero-anchor-mismatch-blocked)
        (check (.ref bad-m3 'reuse-admitted?) => #f)
        (check (.ref bad-m3 'reason) => 'strict-track-forbids-mode-3-splice)
        (check (.ref ok-m3 'reuse-admitted?) => #t)
        (check (.ref bad-gdn 'reuse-admitted?) => #f)
        (check (.ref bad-gdn 'reason) => 'uncertified-gdn-monoid-sibling-blocked)))

    (yuanxu-test-case "Endorse Org trigger proposal composes real ast-auto-repair, Proposer!=Endorser & SCC=0"
      (let* ((doc
              (org-document "Trigger Claims"
                (org-section 1 "Claim A"
                  (properties ("ID" "c-a"))
                  (body "Premise."))
                (org-section 1 "Claim B"
                  (properties ("ID" "c-b"))
                  (body "Conclusion."))))
             (cut (context-org-document "chat/claims.org" 1 doc))
             (eg (agentic-ai-lab-ai-agentic-context-org-element-graph
                  'test/triggers (list cut) #t))
             ;; Deliberately malformed raw LLM fragment missing space & `:END:` -> unique AST repair (count = 1)!
             (malformed-trigger "*Claim B\n:PROPERTIES:\n:SUPPORTS: c-a\n")
             (ok-end (agentic-ai-lab-ai-agentic-context-endorse-org-trigger-proposal
                      eg "hot-r1-proposer" "ascent-endorser" "cut-1"
                      malformed-trigger "c-b" "c-a" 'SUPPORTS #t #t))
             (bad-self (agentic-ai-lab-ai-agentic-context-endorse-org-trigger-proposal
                        eg "hot-r1-proposer" "hot-r1-proposer" "cut-1"
                        malformed-trigger "c-b" "c-a" 'SUPPORTS #t #t))
             (bad-amb (agentic-ai-lab-ai-agentic-context-endorse-org-trigger-proposal
                       eg "hot-r1-proposer" "ascent-endorser" "cut-1"
                       malformed-trigger "c-b" "c-a" 'SUPPORTS #t #t 2)))
        (check (.ref ok-end 'endorsed?) => #t)
        (check (.ref ok-end 'repairChoiceCount) => 1)
        (check (and (string-contains (.ref ok-end 'repairedOrg) ":END:") #t) => #t)
        (check (and (.ref ok-end 'receipt) #t) => #t)
        (check (.ref bad-self 'endorsed?) => #f)
        (check (.ref bad-self 'reason) => 'self-endorsement-rejected)
        (check (.ref bad-amb 'endorsed?) => #f)
        (check (.ref bad-amb 'reason) => 'ambiguous-ast-repair-rejected)
        (check (procedure? (.ref ContextOperations 'org-document)) => #t)
        (check (procedure? (.ref ContextOperations 'kv-structural-admit)) => #t)
        (check (procedure? (.ref ContextOperations 'org-graph-hop-reachable)) => #t)
        (check (procedure? (.ref ContextOperations 'org-graph-add-certified-edge)) => #t)
        (check (procedure? (.ref ContextOperations 'endorse-org-trigger-proposal)) => #t)))))
