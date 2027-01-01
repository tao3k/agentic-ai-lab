;;; -*- Gerbil -*-
;;; SPDX-FileCopyrightText: 2026 tao3k team and Contributors
;;; SPDX-License-Identifier: Apache-2.0 AND LGPL-2.1-or-later

;;; FunFlow CAS DAG primitives: strategy generics, canonical SHA-256 encoder,
;;; node & effect-class prototypes, EffectAdmissionProtocol, envelope meet,
;;; CAS fingerprinting, and frontier admission.

(import (only-in :clan/poo/object .def .o .ref .slot? .call object?)
        (only-in :clan/poo/mop .defgeneric .defmethod .defmethod-bundle
                 clos-call clos-compose-method-bundles
                 clos-generic-function clos-generic-protocol)
        (only-in :std/crypto/digest sha256)
        (only-in :std/encoding/hex hex-encode)
        (only-in :std/list/list every filter find delete-duplicates/hash))

(export strategy-admit-node
        strategy-admit-frontier
        strategy-cas-fingerprint
        strategy-archive-guard
        FunflowNode.
        EffectClass.
        PureCAS.
        VerifiedEpistemic.
        FencedEffect.
        ExternalSandboxProfile.
        funflow-admit-external-task-sandbox
        EffectAdmissionProtocol
        FunflowEffectMethods
        admit-node-effect
        funflow-admit-node-effect
        funflow-envelope-meet
        funflow-dag-node
        funflow-pure-cas-content-key
        funflow-cas-fingerprint
        funflow-admit-frontier-with
        funflow-canonical-sha256
        canonical-sha256
        opt-ref
        node-id-symbol
        spans-disjoint?)

(.defgeneric (strategy-admit-node strategy node context)
  slot: .admit-node)

(.defgeneric (strategy-admit-frontier strategy frontier context)
  slot: .admit-frontier)

(.defgeneric (strategy-cas-fingerprint strategy node dep-fingerprints)
  slot: .cas-fingerprint)

(.defgeneric (strategy-archive-guard strategy dag resume-plan journal-state)
  slot: .archive-guard)

(def (canonical-join (sep :- :string) (strs :- :list)) => :string
  (if (null? strs)
    ""
    (let loop ((rest (cdr strs)) (acc (car strs)))
      (if (null? rest)
        acc
        (loop (cdr rest) (string-append acc sep (car rest)))))))

;; Deterministic canonical encoder (Slice 52 / BUG-F3a):
;; Replaces raw `(write payload port)` so hash-tables, pairs, vectors, strings,
;; symbols, numbers, booleans, and nested structures hash identically regardless
;; of insertion or hash-bucket order.
(def (canonical-encode value) => :string
  (cond
   ((null? value) "()")
   ((boolean? value) (if value "#t" "#f"))
   ((number? value) (string-append "num:" (number->string value)))
   ((symbol? value) (string-append "sym:" (symbol->string value)))
   ((string? value)
    (string-append "str:" (number->string (string-length value)) ":" value))
   ((hash-table? value)
    (let* ((pairs (map (lambda (kv)
                         (cons (canonical-encode (car kv))
                               (canonical-encode (cdr kv))))
                       (hash->list value)))
           (sorted (list-sort (lambda (a b) (string<? (car a) (car b))) pairs)))
      (string-append
       "hash{"
       (canonical-join "," (map (lambda (p) (string-append (car p) "=>" (cdr p))) sorted))
       "}")))
   ((vector? value)
    (string-append
     "vec["
     (canonical-join "," (map canonical-encode (vector->list value)))
     "]"))
   ((list? value)
    (string-append
     "list("
     (canonical-join "," (map canonical-encode value))
     ")"))
   ((pair? value)
    (string-append
     "pair("
     (canonical-encode (car value))
     "."
     (canonical-encode (cdr value))
     ")"))
   (else
    (string-append
     "opaque:"
     (call-with-output-string (lambda (port) (write value port)))))))

(def (canonical-sha256 payload) => :string
  (string-append
   "sha256:"
   (hex-encode
    (sha256
     (string->utf8 (canonical-encode payload))))))

(def funflow-canonical-sha256 canonical-sha256)

(def (opt-ref obj (key : :symbol) default)
  (if (and (object? obj) (.slot? obj key))
    (.ref obj key)
    default))

(def (node-id-symbol value)
  (cond
   ((symbol? value) value)
   ((string? value) (string->symbol value))
   (else (error "FunFlow DAG node id must be a symbol or string" value))))

;;; Three-State FunFlow Effect Prototypes & Fail-Closed CLOS Multi-Dispatch (Slice 49)

(.def FunflowNode.
  kind: 'agentic-ai-lab.funflow.dag-node.v1)

(.def EffectClass.
  effect-kind: 'abstract-effect)

(.def (PureCAS. @ EffectClass.)
  effect-kind: 'pure-cas
  requires-endorsement?: #f
  requires-exhaustiveness?: #f
  requires-token?: #f)

(.def (VerifiedEpistemic. @ EffectClass.)
  effect-kind: 'verified-epistemic
  requires-endorsement?: #t
  requires-exhaustiveness?: #f
  requires-token?: #f)

(.def (FencedEffect. @ EffectClass.)
  effect-kind: 'fenced-effect
  requires-endorsement?: #t
  requires-exhaustiveness?: #t
  requires-token?: #t)

;;; ExternalTask Sandbox Profile & Lethal-Trifecta / Lease Gate (Slice 46 & Slice 52 / BUG-F4)

(.def ExternalSandboxProfile.
  kind: 'agentic-ai-lab.funflow.external-sandbox-profile.v1
  env-digest: ""
  has-untrusted-input?: #f
  has-private-data?: #f
  egress-enabled?: #f
  egress-endorsed?: #f
  lease-valid?: #t)

(def (funflow-admit-external-task-sandbox profile (now-tick #f))
  (let* ((env-dig (opt-ref profile 'env-digest ""))
         (env-pinned? (and (string? env-dig) (> (string-length env-dig) 0)))
         (lease-flag (opt-ref profile 'lease-valid? #t))
         (l-start (opt-ref profile 'lease-start #f))
         (l-end (opt-ref profile 'lease-end #f))
         (lease-bounds-ok?
          (and lease-flag
               (if (and (exact-integer? l-start) (exact-integer? l-end))
                 (and (<= l-start l-end)
                      (or (not (exact-integer? now-tick))
                          (and (<= l-start now-tick) (<= now-tick l-end))))
                 #t)))
         (untrusted? (and (opt-ref profile 'has-untrusted-input? #f) #t))
         (private? (and (opt-ref profile 'has-private-data? #f) #t))
         (egress? (and (opt-ref profile 'egress-enabled? #f) #t))
         (endorsed? (and (opt-ref profile 'egress-endorsed? #f) #t))
         (trifecta-exposed? (and untrusted? private? egress? (not endorsed?)))
         (reason
          (cond
           ((not env-pinned?) 'unpinned-external-env-digest)
           ((not lease-bounds-ok?) 'restriction-lease-invalid-or-expired)
           (trifecta-exposed? 'lethal-trifecta-sandbox-blocked)
           (else 'external-sandbox-admitted))))
    (.o bind-these: #f
        kind: 'agentic-ai-lab.funflow.external-sandbox-admission.v1
        admitted?: (eq? reason 'external-sandbox-admitted)
        reason
        env-pinned?
        lease-valid?: lease-bounds-ok?
        lethal-trifecta-exposed?: trifecta-exposed?)))

(def (envelope-lease-ok? envelope) => :boolean
  (let ((flag (opt-ref envelope 'lease-valid? #t))
        (l-start (opt-ref envelope 'lease-start #f))
        (l-end (opt-ref envelope 'lease-end #f))
        (now-tick (opt-ref envelope 'now-tick #f)))
    (if (and flag
             (if (and (exact-integer? l-start) (exact-integer? l-end))
               (and (<= l-start l-end)
                    (or (not (exact-integer? now-tick))
                        (and (<= l-start now-tick) (<= now-tick l-end))))
               #t))
      #t #f)))

(def EffectAdmissionProtocol
  (clos-generic-protocol 'funflow/node-effect-admission))

(.defgeneric admit-node-effect (node effect-class envelope)
  (protocol EffectAdmissionProtocol))

(.defmethod-bundle FunflowEffectMethods EffectAdmissionProtocol
  ;; Fail-closed default base method for unsupported crossings.
  (.defmethod (admit-node-effect node effect-class envelope)
    (.o bind-these: #f
        kind: 'agentic-ai-lab.funflow.effect-admission.v1
        admitted?: #f
        effect-kind: (opt-ref effect-class 'effect-kind 'unknown)
        reason: 'unsupported-effect-crossing))
  ;; PureCAS: deterministic computation admitted unconditionally.
  (.defmethod (admit-node-effect (node (prototype FunflowNode.))
                                 (effect-class (prototype PureCAS.))
                                 envelope)
    (.o bind-these: #f
        kind: 'agentic-ai-lab.funflow.effect-admission.v1
        admitted?: #t
        effect-kind: 'pure-cas
        reason: 'pure-cas-deterministic))
  ;; VerifiedEpistemic: Semantic CAS requires Verifier/Endorsement on live cut + valid lease.
  (.defmethod (admit-node-effect (node (prototype FunflowNode.))
                                 (effect-class (prototype VerifiedEpistemic.))
                                 envelope)
    (let* ((endorsed? (opt-ref envelope 'has-endorsement? #f))
           (live-cut (opt-ref envelope 'live-cut #f))
           (node-cut (opt-ref node 'source-cut ""))
           (cut-ok? (or (not live-cut) (equal? live-cut node-cut)))
           (lease-ok? (envelope-lease-ok? envelope))
           (sandbox (opt-ref node 'sandbox-profile #f))
           (sandbox-res (and sandbox (funflow-admit-external-task-sandbox sandbox (opt-ref envelope 'now-tick #f))))
           (sandbox-ok? (or (not sandbox-res) (.ref sandbox-res 'admitted?)))
           (reason (cond
                    ((not cut-ok?) 'stale-source-cut)
                    ((not lease-ok?) 'restriction-lease-invalid-or-expired)
                    ((not sandbox-ok?) (.ref sandbox-res 'reason))
                    ((not endorsed?) 'missing-endorsement-or-verifier-receipt)
                    (else 'verified-epistemic-admitted))))
      (.o bind-these: #f
          kind: 'agentic-ai-lab.funflow.effect-admission.v1
          admitted?: (eq? reason 'verified-epistemic-admitted)
          effect-kind: 'verified-epistemic
          reason)))
  ;; FencedEffect: Asymmetric safety gate (Slice 43, Slice 49 & Slice 52).
  (.defmethod (admit-node-effect (node (prototype FunflowNode.))
                                 (effect-class (prototype FencedEffect.))
                                 envelope)
    (let* ((exhaustive? (opt-ref envelope 'claims-exhaustive? #f))
           (has-token? (opt-ref envelope 'has-authorized-token? #f))
           (endorsed? (opt-ref envelope 'has-endorsement? #f))
           (live-cut (opt-ref envelope 'live-cut #f))
           (node-cut (opt-ref node 'source-cut ""))
           (cut-ok? (or (not live-cut) (equal? live-cut node-cut)))
           (lease-ok? (envelope-lease-ok? envelope))
           (sandbox (opt-ref node 'sandbox-profile #f))
           (sandbox-res (and sandbox (funflow-admit-external-task-sandbox sandbox (opt-ref envelope 'now-tick #f))))
           (sandbox-ok? (or (not sandbox-res) (.ref sandbox-res 'admitted?)))
           (idem (opt-ref node 'idempotency-key #f))
           (idem-ok? (and (string? idem) (> (string-length idem) 0)))
           (reason (cond
                    ((not cut-ok?) 'stale-source-cut)
                    ((not lease-ok?) 'restriction-lease-invalid-or-expired)
                    ((not sandbox-ok?) (.ref sandbox-res 'reason))
                    ((not exhaustive?) 'fenced-effect-blocked-by-omitted-alternatives)
                    ((not has-token?) 'missing-authorized-effect-token)
                    ((not endorsed?) 'missing-endorsement-receipt)
                    ((not idem-ok?) 'missing-idempotency-key)
                    (else 'fenced-effect-admitted))))
      (.o bind-these: #f
          kind: 'agentic-ai-lab.funflow.effect-admission.v1
          admitted?: (eq? reason 'fenced-effect-admitted)
          effect-kind: 'fenced-effect
          reason))))

(def funflow-effect-dispatcher
  (clos-compose-method-bundles
   (clos-generic-function 'admit-node-effect 3 protocol: EffectAdmissionProtocol)
   (list FunflowEffectMethods)))

(def (funflow-admit-node-effect node
                                effect-class: (effect-class #f)
                                envelope: (envelope (.o)))
  (let ((eff (or effect-class (opt-ref node 'effect-class PureCAS.))))
    (clos-call funflow-effect-dispatcher node eff envelope)))

;;; Monotonic RestrictionEnvelope Lower-Semilattice Meet (Slice 40 & Slice 49)

(def (list-intersect (a : :list) (b : :list)) => :list
  (filter (lambda (x) (member x b)) a))

(def (funflow-envelope-meet parent overlay)
  (cond
   ((not overlay) parent)
   ((not parent) overlay)
   (else
    (let* ((p-trust (opt-ref parent 'trust-ceiling 4))
           (o-trust (opt-ref overlay 'trust-ceiling p-trust))
           (p-start (opt-ref parent 'lease-start 0))
           (o-start (opt-ref overlay 'lease-start p-start))
           (p-end (opt-ref parent 'lease-end 1000000000))
           (o-end (opt-ref overlay 'lease-end p-end))
           (p-write (opt-ref parent 'can-write? #t))
           (o-write (opt-ref overlay 'can-write? p-write))
           (p-push (opt-ref parent 'can-push? #f))
           (o-push (opt-ref overlay 'can-push? p-push))
           (p-scopes (opt-ref parent 'allowed-scopes #f))
           (o-scopes (opt-ref overlay 'allowed-scopes #f))
           (next-scopes
            (cond
             ((and (list? p-scopes) (list? o-scopes)) (list-intersect p-scopes o-scopes))
             ((list? p-scopes) p-scopes)
             ((list? o-scopes) o-scopes)
             (else #f)))
           (p-readers (opt-ref parent 'readers #f))
           (o-readers (opt-ref overlay 'readers #f))
           (next-readers
            (cond
             ((and (list? p-readers) (list? o-readers)) (list-intersect p-readers o-readers))
             ((list? p-readers) p-readers)
             ((list? o-readers) o-readers)
             (else #f)))
           (next-trust (min p-trust o-trust))
           (next-start (max p-start o-start))
           (next-end (min p-end o-end))
           (p-valid (opt-ref parent 'lease-valid? (<= p-start p-end)))
           (o-valid (opt-ref overlay 'lease-valid? (<= o-start o-end)))
           (next-lease-valid (and p-valid o-valid (<= next-start next-end) #t))
           (next-write (and p-write o-write next-lease-valid #t))
           (next-push (and p-push o-push next-lease-valid #t)))
      (.o bind-these: #f
          kind: 'agentic-ai-lab.funflow.restriction-envelope.v1
          domain: (opt-ref parent 'domain (opt-ref overlay 'domain "default"))
          trust-ceiling: next-trust
          lease-start: next-start
          lease-end: next-end
          lease-valid?: next-lease-valid
          can-write?: next-write
          can-push?: next-push
          allowed-scopes: next-scopes
          readers: next-readers
          digest: (canonical-sha256
                   (list 'restriction-envelope-meet.v2
                         next-trust next-start next-end next-lease-valid
                         next-write next-push next-scopes next-readers)))))))

(def (funflow-dag-node id
                       needs: (needs '())
                       after-start: (after-start #f)
                       source-cut: (source-cut "cut-0")
                       schema-version: (schema-version "agentic-ai-lab.funflow.cas-node.v2")
                       step-code-digest: (step-code-digest "")
                       env-digest: (env-digest "")
                       input-digest: (input-digest "")
                       input-hashes: (input-hashes '())
                       contract-digest: (contract-digest "")
                       policy-digest: (policy-digest "")
                       effect-class: (effect-class PureCAS.)
                       premise-digests: (premise-digests '())
                       idempotency-key: (idempotency-key #f)
                       sandbox-profile: (sandbox-profile #f)
                       status: (status 'todo)
                       checklists-done?: (checklists-done? #t)
                       span: (span #f)
                       scope: (scope #f)
                       model-tier: (model-tier 'builder)
                       disclosure-depth: (disclosure-depth 2)
                       facets: (facets '())
                       metadata: (metadata '()))
  (let ((id-sym (node-id-symbol id))
        (needs-syms (map node-id-symbol needs))
        (after-sym (and after-start (node-id-symbol after-start)))
        (cut-val (if (string? source-cut) (string-copy source-cut) (object->string source-cut)))
        (ver-val (if (string? schema-version) (string-copy schema-version) "agentic-ai-lab.funflow.cas-node.v2"))
        (code-dig (if (string? step-code-digest) (string-copy step-code-digest) ""))
        (env-dig (if (string? env-digest) (string-copy env-digest) ""))
        (in-dig (if (string? input-digest) (string-copy input-digest) ""))
        (in-hashes (if (list? input-hashes) input-hashes '()))
        (con-dig (if (string? contract-digest) (string-copy contract-digest) ""))
        (pol-dig (if (string? policy-digest) (string-copy policy-digest) ""))
        (eff-val effect-class)
        (prem-val premise-digests)
        (idem-val idempotency-key)
        (sbx-val sandbox-profile)
        (st-val status)
        (chk-val (and checklists-done? #t))
        (span-val span)
        (scope-val scope)
        (tier-val model-tier)
        (depth-val disclosure-depth)
        (facets-val facets)
        (meta-val metadata))
    (.o (:: @ FunflowNode.)
        bind-these: #f
        kind: 'agentic-ai-lab.funflow.dag-node.v1
        id: id-sym
        needs: needs-syms
        after-start: after-sym
        source-cut: cut-val
        schema-version: ver-val
        step-code-digest: code-dig
        env-digest: env-dig
        input-digest: in-dig
        input-hashes: in-hashes
        contract-digest: con-dig
        policy-digest: pol-dig
        effect-class: eff-val
        premise-digests: prem-val
        idempotency-key: idem-val
        sandbox-profile: sbx-val
        status: st-val
        checklists-done?: chk-val
        span: span-val
        scope: scope-val
        model-tier: tier-val
        disclosure-depth: depth-val
        facets: facets-val
        metadata: meta-val)))

(def (canonical-sort-strings (xs : :list)) => :list
  (list-sort string<?
             (map (lambda (x)
                    (cond ((string? x) x)
                          ((symbol? x) (symbol->string x))
                          (else (canonical-encode x))))
                  xs)))

(def (canonical-sort-kv-pairs (pairs : :list)) => :list
  (list-sort (lambda (a b)
               (or (string<? (car a) (car b))
                   (and (equal? (car a) (car b))
                        (string<? (canonical-encode (cdr a))
                                  (canonical-encode (cdr b))))))
             (map (lambda (pair)
                    (cons (if (symbol? (car pair)) (symbol->string (car pair)) (car pair))
                          (cdr pair)))
                  pairs)))

;; Label-free canonical 5-tuple PureCAS content key (Slice 52 / BUG-F3a):
;; `(schemaVersion, stepCodeDigest, envDigest, sortedInputHashes, sortedPremiseDigests)`
;; Enables cross-DAG pure deduplication independent of node label `id`.
(def (funflow-pure-cas-content-key (node :~ object?) (dep-fingerprints : :list)) => :string
  (let ((sorted-inputs (canonical-sort-strings
                        (append (if (> (string-length (opt-ref node 'input-digest "")) 0)
                                  (list (opt-ref node 'input-digest ""))
                                  '())
                                (opt-ref node 'input-hashes '())
                                (map cdr dep-fingerprints))))
        (sorted-premises (canonical-sort-kv-pairs (opt-ref node 'premise-digests '()))))
    (canonical-sha256
     (list (opt-ref node 'schema-version "agentic-ai-lab.funflow.cas-node.v2")
           (opt-ref node 'step-code-digest "")
           (opt-ref node 'env-digest "")
           sorted-inputs
           sorted-premises))))

(def (funflow-cas-fingerprint (node :~ object?) (dep-fingerprints : :list)) => :string
  (let ((sorted-deps (canonical-sort-kv-pairs dep-fingerprints))
        (sorted-inputs (canonical-sort-strings (opt-ref node 'input-hashes '())))
        (sorted-premises (canonical-sort-kv-pairs (opt-ref node 'premise-digests '()))))
    (canonical-sha256
     (list (opt-ref node 'schema-version "agentic-ai-lab.funflow.cas-node.v2")
           (symbol->string (.ref node 'id))
           (opt-ref node 'step-code-digest "")
           (opt-ref node 'env-digest "")
           (.ref node 'source-cut)
           (.ref node 'input-digest)
           sorted-inputs
           (.ref node 'contract-digest)
           (.ref node 'policy-digest)
           (opt-ref (opt-ref node 'effect-class PureCAS.) 'effect-kind 'pure-cas)
           sorted-premises
           (if (.ref node 'after-start)
             (symbol->string (.ref node 'after-start))
             #f)
           sorted-deps))))

(def (spans-disjoint? a b) => :boolean
  (let ((sa (opt-ref a 'span #f))
        (sb (opt-ref b 'span #f)))
    (cond
     ((or (not sa) (not sb)) #t)
     ((and (pair? sa) (pair? sb)
           (exact-integer? (car sa)) (exact-integer? (cdr sa))
           (exact-integer? (car sb)) (exact-integer? (cdr sb)))
      (if (or (<= (cdr sa) (car sb)) (<= (cdr sb) (car sa))) #t #f))
     (else #t))))

(def (funflow-admit-frontier-with (frontier : :list) (node-admit? : :procedure) (pair-compatible? : :procedure) max-concurrency)
  (let ((admitted-candidates
         (filter (lambda (node) (and (node-admit? node) #t)) frontier)))
    (let loop ((rest admitted-candidates) (selected '()) (deferred '()))
      (cond
       ((null? rest)
        (let ((sel (reverse selected))
              (def-list (reverse deferred)))
          (.o kind: 'agentic-ai-lab.funflow.frontier-admission.v1
              selected: sel
              deferred: def-list)))
       ((and max-concurrency (>= (length selected) max-concurrency))
        (loop (cdr rest) selected (cons (car rest) deferred)))
       (else
        (let ((candidate (car rest)))
          (if (every (lambda (chosen) (pair-compatible? chosen candidate)) selected)
            (loop (cdr rest) (cons candidate selected) deferred)
            (loop (cdr rest) selected (cons candidate deferred)))))))))
