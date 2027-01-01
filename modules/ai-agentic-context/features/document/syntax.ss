;;; -*- Gerbil -*-
;;; SPDX-FileCopyrightText: 2026 tao3k team and Contributors
;;; SPDX-License-Identifier: Apache-2.0 AND LGPL-2.1-or-later

;;; Boundary: small hygienic higher-order macro surface for Org Document
;;; Contracts. Expands strictly onto POO `.def` and `func.ss` combinators.
;;; Zero `eval`, zero raw alist DSL.

(import (only-in :clan/poo/object .def)
        "func.ss")

(export define-org-doc-contract
        forall-org-elements
        when-org-doc)

;; (forall-org-elements "rule-id" (elem selector-expr) body-rule-expr)
(defrules forall-org-elements ()
  ((_ rule-id selector-expr body-rule-expr)
   (org-rule-forall rule-id selector-expr body-rule-expr)))

;; (when-org-doc "rule-id" guard-expr consequent-rule-expr)
(defrules when-org-doc ()
  ((_ rule-id guard-expr consequent-rule-expr)
   (org-rule-when rule-id guard-expr consequent-rule-expr)))

;; (define-org-doc-contract (Name @ Parent) slot: value ...)
;; Expands directly to ordinary POO `.def` inheritance.
(defrules define-org-doc-contract (@)
  ((_ (name @ parent) slot ...)
   (.def (name @ parent) slot ...))
  ((_ name slot ...)
   (.def name slot ...)))
