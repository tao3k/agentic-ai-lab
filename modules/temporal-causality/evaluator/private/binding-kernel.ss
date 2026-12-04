;;; -*- Gerbil -*-
;;; SPDX-FileCopyrightText: 2026 tao3k team and Contributors
;;; SPDX-License-Identifier: Apache-2.0 AND LGPL-2.1-or-later

(import (only-in :clan/poo/object .o .ref)
        (only-in :std/crypto/digest sha256) (only-in :std/encoding/hex hex-encode)
        (only-in :gerbil-ascent/candidate/checked-program reasoning-receipt-proof)
        (only-in :gerbil-ascent/candidate/provenance
                 positive-proof-nodes positive-proof-roots proof-node-kind proof-node-row
                 proof-node-relation proof-node-inputs)
        (only-in :tao3k/agentic-ai-lab/modules/temporal-causality/revisions/interface agentic-ai-lab-temporal-evidence-journal)
        (only-in :tao3k/agentic-ai-lab/modules/temporal-causality/truth-maintenance/support/interface
                 agentic-ai-lab-temporal-support agentic-ai-lab-temporal-support-premise)
        "../positive-proof.ss" "../fact.ss")
(export agentic-ai-lab-temporal-proof-source-binding agentic-ai-lab-temporal-proof-support
        agentic-ai-lab-temporal-proof-support-replay
        proof-support-replay/verified)
(def (text? x) => :boolean (if (and (string? x) (< 0 (string-length x) 257)) #t #f))
(def (digest x) => :string (string-append "sha256:" (hex-encode (sha256 (string->utf8
  (call-with-output-string (lambda (p) (write x p))))))))
(def (agentic-ai-lab-temporal-proof-source-binding node-value fact-value subject-value revision-value)
  (unless (and (exact-integer? node-value) (<= 0 node-value 127) (text? subject-value) (text? revision-value))
    (error "invalid proof source binding"))
  (.o kind: 'agentic-ai-lab.temporal-causality.proof-source-binding.v1 source-node: node-value
      fact: (agentic-ai-lab-temporal-mrr-fact-content-replay fact-value)
      subject-identity: subject-value revision-identity: revision-value))
(def (binding-row b) => :list
  (unless (eq? (.ref b 'kind) 'agentic-ai-lab.temporal-causality.proof-source-binding.v1)
    (error "invalid source binding kind"))
  (let* ((canonical (agentic-ai-lab-temporal-proof-source-binding (.ref b 'source-node) (.ref b 'fact)
                       (.ref b 'subject-identity) (.ref b 'revision-identity)))
         (f (.ref canonical 'fact)))
    (list (.ref canonical 'source-node) (.ref f 'identity) (.ref f 'semantic-digest)
          (.ref canonical 'subject-identity) (.ref canonical 'revision-identity))))
(def (unique? xs)
  (using (xs : :list)
    (let (seen (make-hash-table))
    (for-each (lambda (x) (hash-put! seen x #t)) xs)
    (= (length xs) (hash-length seen)))))
(def (agentic-ai-lab-temporal-proof-support identity-value admission snapshot candidate receipt steps max-nodes
                                      root-value output-value bindings journal)
  (support-from-verified
   (agentic-ai-lab-temporal-positive-proof-replay admission snapshot candidate receipt steps max-nodes)
   identity-value receipt root-value output-value bindings journal))

;; This helper has no storage or cached admission. The private caller supplies
;; the canonical result produced by runtime replay in the same invocation.
(def (support-from-verified verified identity-value receipt root-value output-value bindings journal)
  (unless (and (text? identity-value) (list? bindings) (<= 1 (length bindings) 128)
               (exact-integer? root-value))
    (error "invalid proof support declaration"))
  (let* ((proof (reasoning-receipt-proof receipt)) (nodes (positive-proof-nodes proof))
         (owned-output (agentic-ai-lab-temporal-mrr-fact-content-replay output-value))
         (owned-journal (agentic-ai-lab-temporal-evidence-journal (.ref journal 'identity)
                          (.ref journal 'admission-domain-identity) (.ref journal 'revisions)))
         (rows (list-sort (lambda (a b) (< (car a) (car b))) (map binding-row bindings)))
         (leaves '()) (seen (make-hash-table)))
    (unless (equal? (.ref owned-journal 'semantic-digest) (.ref journal 'semantic-digest))
      (error "journal digest mismatch"))
    (unless (member root-value (positive-proof-roots proof)) (error "output is not an admitted query root"))
    (let (root (list-ref nodes root-value))
      (unless (and (equal? (symbol->string (proof-node-relation root)) (.ref owned-output 'evaluator-relation))
                   (equal? (proof-node-row root) (.ref owned-output 'row)))
        (error "output fact differs from original proof root")))
    (def (visit n)
      (using (n : :fixnum)
        (unless (hash-get seen n)
        (hash-put! seen n #t)
        (let (node (list-ref nodes n))
          (case (proof-node-kind node)
            ((source) (set! leaves (cons n leaves)))
            ((rule) (for-each visit (proof-node-inputs node)))
            (else (error "unadmitted proof premise")))))))
    (visit root-value)
    (unless (and (unique? (map car rows)) (unique? (map cadr rows))
                 (unique? (map (lambda (r) (list-ref r 3)) rows))
                 (unique? (map (lambda (r) (list-ref r 4)) rows))
                 (equal? (list-sort < leaves) (map car rows))
                 (not (member (.ref owned-output 'identity) (map cadr rows))))
      (error "source correspondence must cover exact root leaves without ambiguity"))
    (for-each (lambda (b)
      (let* ((f (agentic-ai-lab-temporal-mrr-fact-content-replay (.ref b 'fact)))
             (node (list-ref nodes (.ref b 'source-node)))
             (matches (filter (lambda (r) (equal? (.ref r 'identity) (.ref b 'revision-identity)))
                              (.ref owned-journal 'revisions))))
        (unless (and (equal? (.ref f 'generation) (.ref owned-output 'generation))
                     (equal? (symbol->string (proof-node-relation node)) (.ref f 'evaluator-relation))
                     (equal? (proof-node-row node) (.ref f 'row))
                     (= (length matches) 1)
                     (equal? (.ref (car matches) 'subject-identity) (.ref b 'subject-identity))
                     (memq (.ref (car matches) 'operation) '(assert correct))
                     (equal? (.ref (car matches) 'content-identity) (.ref f 'semantic-digest)))
          (error "proof leaf/fact/revision content correspondence rejected")))) bindings)
    (let* ((fingerprint (digest (list 'agentic-ai-lab.temporal-proof-support.v1 identity-value
                          (.ref verified 'semantic-digest) root-value (.ref owned-output 'semantic-digest)
                          rows (.ref owned-journal 'semantic-digest))))
           (support-value (agentic-ai-lab-temporal-support identity-value (.ref owned-output 'identity) fingerprint
                            (map (lambda (r) (agentic-ai-lab-temporal-support-premise (list-ref r 3) (list-ref r 4))) rows) '())))
      (.o kind: 'agentic-ai-lab.temporal-causality.proof-support.v1 identity: identity-value
          semantic-digest: fingerprint proof-admission-digest: (.ref verified 'semantic-digest)
          root: root-value output: owned-output source-bindings: rows journal-digest: (.ref owned-journal 'semantic-digest)
          support: support-value proof-admitted?: #t binding-verified?: #t mrr-rule-equivalence-verified?: #f
          source-authenticated?: #f selection-admitted?: #f action-authorized?: #f durable?: #f))))
(def (support-row s) => :list
  (unless (and (eq? (.ref s 'kind) 'agentic-ai-lab.temporal-causality.support)
               (andmap (lambda (p) (eq? (.ref p 'kind) 'agentic-ai-lab.temporal-causality.support-premise)) (.ref s 'premises)))
    (error "invalid embedded support kind"))
  (list (.ref s 'identity) (.ref s 'conclusion-identity) (.ref s 'proof-identity)
        (map (lambda (p) (list (.ref p 'subject-identity) (.ref p 'revision-identity))) (.ref s 'premises))
        (.ref s 'conclusion-premises)))
(def (agentic-ai-lab-temporal-proof-support-replay held admission snapshot candidate receipt steps max-nodes
                                             output bindings journal)
  (proof-support-replay/verified held
   (agentic-ai-lab-temporal-positive-proof-replay admission snapshot candidate receipt steps max-nodes)
   receipt output bindings journal))

(def (proof-support-replay/verified held verified receipt output bindings journal)
  (unless (and (eq? (.ref held 'kind) 'agentic-ai-lab.temporal-causality.proof-support.v1)
               (.ref held 'proof-admitted?) (.ref held 'binding-verified?)
               (not (.ref held 'mrr-rule-equivalence-verified?)) (not (.ref held 'source-authenticated?))
               (not (.ref held 'selection-admitted?)) (not (.ref held 'action-authorized?)) (not (.ref held 'durable?)))
    (error "invalid proof support receipt"))
  (let (value (support-from-verified verified (.ref held 'identity) receipt
                (.ref held 'root) output bindings journal))
    (unless (and (andmap (lambda (s) (equal? (.ref value s) (.ref held s)))
                          '(semantic-digest proof-admission-digest root source-bindings journal-digest))
                 (equal? (.ref (.ref value 'output) 'semantic-digest) (.ref (agentic-ai-lab-temporal-mrr-fact-content-replay (.ref held 'output)) 'semantic-digest))
                 (equal? (support-row (.ref value 'support)) (support-row (.ref held 'support))))
      (error "proof support replay mismatch")) value))
