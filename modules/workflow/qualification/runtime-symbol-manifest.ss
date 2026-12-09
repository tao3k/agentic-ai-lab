;;; Symbol verification is a bootstrap ABI check over native POO values.
;;; It must run before a Core package is available in the sandbox.
prelude: :gerbil/polydactyl
;;; -*- Gerbil -*-
;;; SPDX-FileCopyrightText: 2026 tao3k team and Contributors
;;;
;;; SPDX-License-Identifier: Apache-2.0 AND LGPL-2.1-or-later

;;; Boundary: Scheme owns JSON runtime-symbol manifest validation.
;;; Invariant: shell collection supplies nm facts but cannot decide manifest validity.

(export +agentic-ai-lab-runtime-symbol-manifest-schema+
        +agentic-ai-lab-runtime-symbol-manifest-version+
        agentic-ai-lab-runtime-symbol-manifest-prototype
        agentic-ai-lab-runtime-symbol-manifest-receipt-prototype
        agentic-ai-lab-runtime-symbol-manifest-read
        agentic-ai-lab-runtime-symbol-manifest-read-file
        agentic-ai-lab-runtime-symbol-manifest-verify)

(import (only-in :clan/poo/object .cc .def .ref object?)
        (only-in :std/list/walist PureAList? walist->list)
        (only-in :std/encoding/json
                 JSONReadOptions
                 current-json-read-options
                 read-json))

(def +agentic-ai-lab-runtime-symbol-manifest-schema+
  "agentic-ai-lab.runtime-symbol-manifest.v1")
(def +agentic-ai-lab-runtime-symbol-manifest-version+ 1)

;;; Optimization boundary: parsed manifests share one fixed POO shape.
(.def agentic-ai-lab-runtime-symbol-manifest-prototype
  kind: 'agentic-ai-lab.runtime-symbol-manifest.v1
  schema: #f
  schema-version: #f
  abi: #f
  required-symbols: #f
  forbidden-fragments: #f
  owners: #f)

;;; Optimization boundary: verification receipts specialize one fixed slot layout.
(.def agentic-ai-lab-runtime-symbol-manifest-receipt-prototype
  kind: 'agentic-ai-lab.runtime-symbol-manifest-receipt.v1
  schema: "agentic-ai-lab.runtime-symbol-manifest-receipt.v1"
  schema-version: 1
  accepted?: #f
  abi: #f
  expected-symbols: '()
  actual-symbols: '()
  forbidden-symbols: '()
  diagnostics: '())

(def (symbol-manifest-ref (rows : :list) (key : :symbol) default)
  (let (entry (assq key rows))
    (if entry (cdr entry) default)))

(def (symbol-string-list? vals) => :boolean
  (if (and (list? vals) (andmap string? vals)) #t #f))

(def (canonical-symbols (vals : :list))
  (list-sort string<? (append vals '())))

(def (invalid-symbol-manifest)
  agentic-ai-lab-runtime-symbol-manifest-prototype)

(def (agentic-ai-lab-runtime-symbol-manifest-read port)
  (with-catch
   (lambda (_failure) (invalid-symbol-manifest))
   (lambda ()
     (let (decoded
           (parameterize ((current-json-read-options
                           (JSONReadOptions key-as-symbol: #t)))
             (read-json port)))
       (if (not (PureAList? decoded))
           (invalid-symbol-manifest)
           (let (rows (walist->list decoded))
             (.cc agentic-ai-lab-runtime-symbol-manifest-prototype
                  'schema (symbol-manifest-ref rows 'schema #f)
                  'schema-version (symbol-manifest-ref rows 'schemaVersion #f)
                  'abi (symbol-manifest-ref rows 'abi #f)
                  'required-symbols (symbol-manifest-ref rows 'requiredSymbols #f)
                  'forbidden-fragments (symbol-manifest-ref rows 'forbiddenFragments #f)
                  'owners (symbol-manifest-ref rows 'owners #f))))))))

(def (agentic-ai-lab-runtime-symbol-manifest-read-file (path : :string))
  (call-with-input-file path agentic-ai-lab-runtime-symbol-manifest-read))

(def (runtime-symbol-manifest-diagnostics (shape-valid? : :boolean)
                                          (expected : :list)
                                          (actual : :list)
                                          (forbidden-symbols : :list))
  (cond
   ((not shape-valid?) '(invalid-or-unknown-manifest))
   ((not (equal? expected actual)) '(exported-symbol-drift))
   ((pair? forbidden-symbols) '(forbidden-symbol))
   (else '())))

(def (runtime-symbol-manifest-analysis (manifest :~ object?) required forbidden
                                       actual-symbols (shape-valid? : :boolean)) => :list
  (if shape-valid?
    (let* ((expected (canonical-symbols required))
           (actual (canonical-symbols actual-symbols))
           (forbidden-symbols
            (filter (lambda (symbol)
                      (ormap (lambda (fragment)
                               (string-contains symbol fragment))
                             forbidden))
                    actual)))
      (list expected actual forbidden-symbols (.ref manifest 'abi)))
    (list '() '() '() #f)))

(def (agentic-ai-lab-runtime-symbol-manifest-verify (manifest :~ object?) actual-symbols)
  (let* ((required (.ref manifest 'required-symbols))
         (forbidden (.ref manifest 'forbidden-fragments))
         (shape-valid?
          (and (equal? (.ref manifest 'schema)
                       +agentic-ai-lab-runtime-symbol-manifest-schema+)
               (equal? (.ref manifest 'schema-version)
                       +agentic-ai-lab-runtime-symbol-manifest-version+)
               (string? (.ref manifest 'abi))
               (symbol-string-list? required)
               (symbol-string-list? forbidden)
               (symbol-string-list? (.ref manifest 'owners))
               (symbol-string-list? actual-symbols)))
         (analysis
          (runtime-symbol-manifest-analysis
           manifest required forbidden actual-symbols shape-valid?))
         (expected (list-ref analysis 0))
         (actual (list-ref analysis 1))
         (forbidden-symbols (list-ref analysis 2))
         (abi (list-ref analysis 3))
         (accepted?
          (and shape-valid? (equal? expected actual)
               (null? forbidden-symbols))))
    (.cc agentic-ai-lab-runtime-symbol-manifest-receipt-prototype
         'accepted? accepted?
         'abi abi
         'expected-symbols expected
         'actual-symbols actual
         'forbidden-symbols forbidden-symbols
         'diagnostics
         (runtime-symbol-manifest-diagnostics
          shape-valid? expected actual forbidden-symbols))))
