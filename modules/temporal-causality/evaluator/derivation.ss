;;; -*- Gerbil -*-
;;; SPDX-FileCopyrightText: 2026 tao3k team and Contributors
;;; SPDX-License-Identifier: Apache-2.0 AND LGPL-2.1-or-later
;;; Pure runtime lineage correspondence. Original evaluator replay owns truth.
(import (only-in :clan/poo/object .o .ref .slot? object?)
        (only-in :std/crypto/digest sha256) (only-in :std/encoding/hex hex-encode)
        (only-in :gerbil-ascent/candidate/checked-program reasoning-receipt-proof)
        (only-in :gerbil-ascent/candidate/provenance positive-proof-nodes proof-node-kind
                 proof-node-inputs proof-node-relation proof-node-row)
        (only-in :tao3k/agentic-ai-lab/modules/temporal-causality/truth-maintenance/support/interface agentic-ai-lab-temporal-support)
        "fact.ss" "binding.ss" "rule.ss" "positive-proof.ss"
        (only-in "private/rule-kernel.ss" rule-correspondence-replay/verified)
        (only-in "private/binding-kernel.ss" proof-support-replay/verified))
(export agentic-ai-lab-temporal-mrr-derivation agentic-ai-lab-temporal-mrr-derivation-replay
        agentic-ai-lab-temporal-proof-node-fact agentic-ai-lab-temporal-mrr-derivation-from-ascent
        agentic-ai-lab-temporal-mrr-derivation-admission-replay)
(def (text? x) => :boolean (if (and (string? x) (< 0 (string-length x) 257)) #t #f))
(def (tag? x k) (using (k : :symbol)
    (if (and (object? x) (.slot? x 'kind) (eq? (.ref x 'kind) k)) #t #f)))
(def (digest x) => :string (string-append "sha256:" (hex-encode (sha256 (string->utf8
  (call-with-output-string (lambda (p) (write x p))))))))
(def (unique! xs)
  (using (xs : :list)
    (let (seen (make-hash-table)) (for-each (lambda (x)
    (when (hash-get seen x) (error "duplicate lineage correspondence")) (hash-put! seen x #t)) xs))))
(def (agentic-ai-lab-temporal-mrr-derivation id-value rule-value generation-value output-value supports-value)
  (unless (and (text? id-value) (text? rule-value) (text? generation-value)
    (list? supports-value) (<= 1 (length supports-value) 128) (andmap text? supports-value))
    (error "invalid MRR derivation declaration"))
  (unique! supports-value)
  (let ((owned-output (agentic-ai-lab-temporal-mrr-fact-content-replay output-value))
        (owned-supports (map string-copy supports-value)))
    (unless (and (equal? generation-value (.ref owned-output 'generation))
                 (not (member (.ref owned-output 'identity) owned-supports)))
      (error "derivation generation mismatch or self support"))
    (.o kind: 'temporal.mrr-derivation.v1 identity: id-value rule-identity: rule-value generation: generation-value
        output: owned-output supports: owned-supports semantic-digest:
        (digest (list 'temporal.mrr-derivation.v1 id-value rule-value generation-value
          (.ref owned-output 'semantic-digest) owned-supports)))))
(def (agentic-ai-lab-temporal-mrr-derivation-replay held)
  (unless (tag? held 'temporal.mrr-derivation.v1) (error "invalid derivation kind"))
  (let (canonical (agentic-ai-lab-temporal-mrr-derivation (.ref held 'identity) (.ref held 'rule-identity)
                   (.ref held 'generation) (.ref held 'output) (.ref held 'supports)))
    (unless (equal? (.ref held 'semantic-digest) (.ref canonical 'semantic-digest))
      (error "derivation content replay mismatch")) canonical))
(def (agentic-ai-lab-temporal-proof-node-fact node-value fact-value derivation-value)
  (unless (and (exact-integer? node-value) (<= 0 node-value 127)) (error "invalid proof node binding"))
  (let* ((owned-fact (agentic-ai-lab-temporal-mrr-fact-content-replay fact-value))
         (owned-derivation (and derivation-value (agentic-ai-lab-temporal-mrr-derivation-replay derivation-value))))
    (when (and owned-derivation
      (not (equal? (.ref (.ref owned-derivation 'output) 'semantic-digest) (.ref owned-fact 'semantic-digest))))
      (error "derivation output differs from bound original fact"))
    (.o kind: 'temporal.proof-node-fact.v1 node: node-value fact: owned-fact derivation: owned-derivation)))
(def (node-binding-row b) => :list
  (unless (tag? b 'temporal.proof-node-fact.v1) (error "invalid node binding kind"))
  (let* ((canonical (agentic-ai-lab-temporal-proof-node-fact (.ref b 'node) (.ref b 'fact) (.ref b 'derivation)))
         (f (.ref canonical 'fact)) (d (.ref canonical 'derivation)))
    (list (.ref canonical 'node) (.ref f 'identity) (.ref f 'semantic-digest) (and d (.ref d 'semantic-digest)))))
(def (agentic-ai-lab-temporal-mrr-derivation-from-ascent id-value program correspondence bound admission snapshot candidate receipt
                                                steps max-nodes node-bindings output source-bindings journal)
  (unless (and (text? id-value) (list? node-bindings) (<= 1 (length node-bindings) 128))
    (error "invalid selected lineage declaration"))
  ;; One original ASCENT replay supplies both rule and support correspondence.
  ;; Nothing survives this call: current/source-change entrypoints replay anew.
  (let* ((verified-positive (agentic-ai-lab-temporal-positive-proof-replay
                              admission snapshot candidate receipt steps max-nodes))
         (verified-rules (rule-correspondence-replay/verified
                           correspondence program verified-positive snapshot candidate receipt))
         (verified-bound (proof-support-replay/verified
                           bound verified-positive receipt output source-bindings journal))
         (nodes-value (positive-proof-nodes (reasoning-receipt-proof receipt)))
         (root-value (.ref verified-bound 'root))
         (rows-value (list-sort (lambda (a b) (< (car a) (car b))) (map node-binding-row node-bindings)))
         (by-node (make-hash-table)) (seen (make-hash-table)) (derivation-ids '()))
    (unique! (map car rows-value)) (unique! (map cadr rows-value))
    (for-each (lambda (b) (hash-put! by-node (.ref b 'node) b)) node-bindings)
    (def (visit n)
      (using (n : :fixnum)
        (unless (hash-get seen n)
        (hash-put! seen n #t)
        (unless (< -1 n (length nodes-value)) (error "unbound original proof node"))
        (let* ((node-value (list-ref nodes-value n)) (binding-value (hash-get by-node n)))
          (unless binding-value (error "missing direct premise fact"))
          (let* ((fact-value (agentic-ai-lab-temporal-mrr-fact-content-replay (.ref binding-value 'fact)))
                 (derivation-value (.ref binding-value 'derivation))
                 (relation-value (find (lambda (r) (equal? (.ref r 'identity) (.ref fact-value 'relation-identity))) (.ref program 'relations))))
            (unless (and relation-value
              (equal? (.ref fact-value 'generation) (.ref program 'generation))
              (equal? (.ref relation-value 'predicate) (.ref fact-value 'evaluator-relation))
              (equal? (.ref fact-value 'evaluator-relation) (symbol->string (proof-node-relation node-value)))
              (equal? (.ref fact-value 'row) (proof-node-row node-value)))
              (error "proof node fact/catalog/generation mismatch"))
            (case (proof-node-kind node-value)
              ((source)
                (when derivation-value (error "source cannot declare rule authority"))
                (unless (find (lambda (r) (and (= (car r) n) (equal? (cadr r) (.ref fact-value 'identity))
                                              (equal? (caddr r) (.ref fact-value 'semantic-digest)))) (.ref verified-bound 'source-bindings))
                  (error "source leaf differs from exact revision binding")))
              ((rule)
                (unless derivation-value (error "rule node lacks original derivation authority"))
                (let* ((d (agentic-ai-lab-temporal-mrr-derivation-replay derivation-value))
                       (application (assv n (.ref verified-rules 'applications)))
                       (inputs-value (proof-node-inputs node-value)))
                  (unless (and application (equal? (.ref d 'rule-identity) (cadr application)))
                    (error "original Derivation RuleId differs from verified proof rule"))
                  (for-each visit inputs-value)
                  (let (actual (map (lambda (child) (.ref (.ref (hash-ref by-node child) 'fact) 'identity)) inputs-value))
                    (unless (equal? (list-sort string<? actual) (list-sort string<? (.ref d 'supports)))
                      (error "Derivation support differs from direct proof inputs")))
                  (set! derivation-ids (cons (.ref d 'identity) derivation-ids))))
              (else (error "unsupported lineage node"))))))))
    (visit root-value)
    (unique! derivation-ids)
    (unless (= (hash-length seen) (length node-bindings)) (error "unused original fact correspondence"))
    (let* ((root-binding (hash-ref by-node root-value))
           (root-derivation (and (.ref root-binding 'derivation) (agentic-ai-lab-temporal-mrr-derivation-replay (.ref root-binding 'derivation))))
           (bound-digest-value (.ref verified-bound 'semantic-digest))
           (rules-digest-value (.ref verified-rules 'semantic-digest)))
      (unless (and root-derivation
        (equal? (.ref (.ref root-binding 'fact) 'semantic-digest) (.ref (.ref verified-bound 'output) 'semantic-digest))
        (equal? (.ref root-derivation 'identity) (.ref verified-bound 'identity)))
        (error "selected root/output/Derivation identity mismatch"))
      (let* ((fingerprint-value (digest (list 'temporal.mrr-derivation-admission.v1 id-value bound-digest-value rules-digest-value rows-value)))
             (support-value (agentic-ai-lab-temporal-support (.ref root-derivation 'identity) (.ref (.ref root-binding 'fact) 'identity)
               fingerprint-value (.ref (.ref verified-bound 'support) 'premises) '())))
      (.o kind: 'temporal.mrr-derivation-admission.v1 identity: id-value root: root-value
          derivation-identity: (.ref root-derivation 'identity) rule-identity: (.ref root-derivation 'rule-identity)
          node-bindings: rows-value support-binding-digest: bound-digest-value rule-correspondence-digest: rules-digest-value
          semantic-digest: fingerprint-value
          support: support-value derivation-correspondence-verified?: #t mrr-rule-equivalence-verified?: #t
          source-authenticated?: #f selection-admitted?: #f action-authorized?: #f durable?: #f)))))
(def (agentic-ai-lab-temporal-mrr-derivation-admission-replay held program correspondence bound admission snapshot candidate receipt
                                                     steps max-nodes node-bindings output source-bindings journal)
  (unless (tag? held 'temporal.mrr-derivation-admission.v1) (error "invalid derivation admission kind"))
  (let (canonical (agentic-ai-lab-temporal-mrr-derivation-from-ascent (.ref held 'identity) program correspondence bound admission
                    snapshot candidate receipt steps max-nodes node-bindings output source-bindings journal))
    (unless (andmap (lambda (slot) (and (.slot? held slot) (equal? (.ref held slot) (.ref canonical slot))))
      '(root derivation-identity rule-identity node-bindings support-binding-digest rule-correspondence-digest semantic-digest
        derivation-correspondence-verified? mrr-rule-equivalence-verified? source-authenticated? selection-admitted? action-authorized? durable?))
      (error "derivation admission replay mismatch"))
    ;; The embedded ordinary support must retain its exact identity, proof label and premises.
    (let ((a (.ref held 'support)) (b (.ref canonical 'support)))
      (unless (and (eq? (.ref a 'kind) (.ref b 'kind))
        (andmap (lambda (slot) (equal? (.ref a slot) (.ref b slot)))
          '(identity conclusion-identity proof-identity conclusion-premises))
        (equal? (map (lambda (p) (list (.ref p 'kind) (.ref p 'subject-identity) (.ref p 'revision-identity))) (.ref a 'premises))
                (map (lambda (p) (list (.ref p 'kind) (.ref p 'subject-identity) (.ref p 'revision-identity))) (.ref b 'premises))))
        (error "admitted support replay mismatch"))) canonical))
