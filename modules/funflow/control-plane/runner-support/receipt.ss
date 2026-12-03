;;; -*- Gerbil -*-
;;; SPDX-FileCopyrightText: 2026 tao3k team and Contributors
;;;
;;; SPDX-License-Identifier: Apache-2.0 AND LGPL-2.1-or-later

;;; Boundary: receipt traversal helpers used by runner recovery projections.

(import :tao3k/agentic-ai-lab/modules/funflow/control-plane/receipt)

(export first-failed-receipt)

;;; Receipt trees preserve nested subflow and adapter evidence. The first
;;; failed receipt is the recovery target closest to execution.
(def (first-failed-receipt (rcpt :~ receipt?))
  (if (receipt-failed? rcpt)
    rcpt
    (first-failed-receipt-in (receipt-children rcpt))))

;;; Boundary: first failed receipt in is the policy-visible edge for core
;;; behavior, keeping validation, lookup, or projection responsibilities
;;; centralized for callers.
(def (first-failed-receipt-in receipts)
  (using (receipts :- :list)
    (if (null? receipts)
    #f
    (let (failed (first-failed-receipt (car receipts)))
      (if failed
        failed
        (first-failed-receipt-in (cdr receipts)))))))
