;;; -*- Gerbil -*-
;;; SPDX-FileCopyrightText: 2026 tao3k team and Contributors
;;; SPDX-License-Identifier: Apache-2.0 AND LGPL-2.1-or-later

;;; Canonical POO Governance Prototype Hierarchy & Shared Contract Combinators
;;; (`modules/evidence-assessment/hypothesis-governance-base.ss`).
;;;
;;; Provides TRUE incremental POO inheritance (`(:: self Parent.)`,
;;; `(slot (sup) ...)`, `(.+ base layer)`) and inherited prototype methods
;;; (`non-authoritative?`, `json-alist`, `->json-table`, `refine`) shared across
;;; all evidence-assessment hypothesis modules and SQLite WAL RPC bridges,
;;; eliminating copy-pasted non-authority slots, hand-rolled JSON serializers,
;;; and duplicated type-predicate boilerplate.

(import (only-in :clan/poo/object .def .o .+ .ref .slot? object?)
        (only-in :clan/poo/type define-type Type. Bool String Symbol)
        (only-in :clan/poo/number UInt)
        (only-in :std/crypto/digest sha256)
        (only-in :std/encoding/hex hex-encode)
        (only-in :std/list/list delete-duplicates/hash every))

(export non-empty-text?
        has-slots?
        sorted-unique-strings
        canonical-sha256-digest
        FalseOnly
        TrueOnly
        NonEmptyString
        NonNegInt
        JsonValue
        make-enum-type
        NonAuthoritativeObject.
        ReadOnlyGovernanceArtifact.
        HypotheticalReadOnlyResult.
        object->json-table
        make-governance-type)

(def (non-empty-text? x) => :boolean
  (if (and (string? x) (> (string-length x) 0)) #t #f))

(def (has-slots? value (names : :list)) => :boolean
  (if (and (object? value) (every (lambda (name) (.slot? value name)) names)) #t #f))

(def (sorted-unique-strings (xs : :list)) => :list
  (list-sort string<? (delete-duplicates/hash xs)))

(def (canonical-sha256-digest datum) => :string
  (string-append
   "sha256:"
   (hex-encode
    (sha256
     (string->utf8
      (call-with-output-string "" (lambda (port) (write datum port))))))))

;;; ---------------------------------------------------------------------------
;;; 1. Reusable POO Contract Types (Directly Compatible with Core `json-proto`)
;;; ---------------------------------------------------------------------------

(define-type (FalseOnly @ Bool)
  .element?: (lambda (x) (eq? x #f)))

(define-type (TrueOnly @ Bool)
  .element?: (lambda (x) (eq? x #t)))

(define-type (NonEmptyString @ String)
  .element?: non-empty-text?)

(def NonNegInt UInt)

(define-type (JsonValue @ Type.)
  .element?: (lambda (_) #t)
  .<-json: (lambda (x) x))

;;; Constructs a POO Type restricting `Symbol` to an explicit finite enumeration
;;; while retaining `Symbol`'s `<-json` decoder so `json-proto-datum` validates
;;; enum wire strings fail-closed with RFC 6901 JSON Pointer diagnostics.
(def (make-enum-type (allowed : :list))
  (.o (:: self Symbol)
      .element?: (lambda (x) (and (symbol? x) (if (memq x allowed) #t #f)))))

;;; ---------------------------------------------------------------------------
;;; 2. True Incremental POO Governance Prototype Chain
;;;    `NonAuthoritativeObject.` -> `ReadOnlyGovernanceArtifact.`
;;;                              -> `HypotheticalReadOnlyResult.`
;;; ---------------------------------------------------------------------------

(def NonAuthoritativeObject.
  (.o (:: self)
      authenticates-evidence?: #f
      establishes-attribution?: #f
      grants-tool-execution?: #f
      authorizes-effect?: #f
      non-authoritative?:
      (and (not (.ref self 'authenticates-evidence?))
           (not (.ref self 'establishes-attribution?))
           (not (.ref self 'grants-tool-execution?))
           (not (.ref self 'authorizes-effect?)))
      json-alist:
      (list (cons "evidence_authenticated" (.ref self 'authenticates-evidence?))
            (cons "attribution_established" (.ref self 'establishes-attribution?))
            (cons "tool_execution_granted" (.ref self 'grants-tool-execution?)))
      ->json-table:
      (lambda () (list->hash-table (.ref self 'json-alist)))
      refine:
      (lambda (override) (.+ self override))))

(def ReadOnlyGovernanceArtifact.
  (.o (:: self NonAuthoritativeObject.)
      favored-path-collapsed?: #f
      action-authorized?: #f
      runtime-executed?: #f
      (non-authoritative? (sup)
        (and (sup)
             (not (.ref self 'favored-path-collapsed?))
             (not (.ref self 'action-authorized?))
             (not (.ref self 'runtime-executed?))))
      (json-alist (sup)
        (append (sup)
                (list (cons "favored_path_collapsed" (.ref self 'favored-path-collapsed?))
                      (cons "action_authorized" (.ref self 'action-authorized?))
                      (cons "runtime_executed" (.ref self 'runtime-executed?)))))))

(def HypotheticalReadOnlyResult.
  (.o (:: self ReadOnlyGovernanceArtifact.)
      scope: 'hypothetical
      wal-mutated?: #f
      destructive-auto-authorized?: #f
      (non-authoritative? (sup)
        (and (sup)
             (eq? (.ref self 'scope) 'hypothetical)
             (not (.ref self 'wal-mutated?))
             (not (.ref self 'destructive-auto-authorized?))))
      (json-alist (sup)
        (append (list (cons "scope" (symbol->string (.ref self 'scope)))
                      (cons "wal_mutated" (.ref self 'wal-mutated?)))
                (sup)
                (list (cons "destructive_auto_authorized"
                            (.ref self 'destructive-auto-authorized?)))))))

(def (object->json-table obj)
  ((.ref obj '->json-table)))

;;; ---------------------------------------------------------------------------
;;; 3. Composable POO Governance Type Constructor
;;; ---------------------------------------------------------------------------

;;; Builds a POO `Type.` that validates `kind`, required slot presence,
;;; inherited `non-authoritative?` invariant (when `require-non-auth?` is `#t`),
;;; and a domain-specific predicate `(extra-pred v)`.
(def (make-governance-type
      (kind-sym : :symbol)
      (required-slots : :list)
      extra-pred
      require-non-auth?: (require-non-auth? #t))
  (.o (:: self Type.)
      .element?:
      (lambda (v)
        (and (has-slots? v (cons 'kind required-slots))
             (eq? (.ref v 'kind) kind-sym)
             (if require-non-auth?
               (and (.slot? v 'non-authoritative?)
                    (eq? (.ref v 'non-authoritative?) #t))
               #t)
             (if (extra-pred v) #t #f)))))
