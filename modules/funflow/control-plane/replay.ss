;;; -*- Gerbil -*-
;;; SPDX-FileCopyrightText: 2026 tao3k team and Contributors
;;;
;;; SPDX-License-Identifier: Apache-2.0 AND LGPL-2.1-or-later

;;; Boundary: replay policy validates receipts against planned graph evidence.
;;; Invariant: replay validation never re-executes tasks or adapter requests.

(import :tao3k/agentic-ai-lab/modules/funflow/control-plane/graph
        :tao3k/agentic-ai-lab/modules/funflow/control-plane/receipt)

(export replay-report make-replay-report
        replay-report?
        replay-report-status
        replay-report-reasons
        replay-report-summary
        replay-report-expected-node-ids
        replay-report-observed-node-ids
        validate-replay-report
        replay-report-valid?
        replay-report-reason-count)

;;; Reports keep validation status beside the summary they validated so Rust or
;;; external replay tooling can persist one bounded control-plane object.
;; : (-> Symbol [Reason] RunSummary [Id] [Id] ReplayReport)
(defstruct replay-report
  (status
   reasons
   summary
   expected-node-ids
   observed-node-ids)
  transparent: #t
  final: #t)

;;; Intent: validate that a receipt can be replayed against the plan topology
;;; that produced it.
;;; The policy checks root frontier, child count, node order, child frontiers,
;;; root status, policy snapshots, and exported summary counts without running
;;; any task again.
(def (validate-replay-report (plan :~ execution-plan?) (rcpt :~ receipt?)) => replay-report
  (let* ((summary (receipt->run-summary rcpt))
         (expected-node-ids (execution-plan-node-ids plan))
         (observed-node-ids (top-level-receipt-node-ids rcpt))
         (reasons
          (append (root-status-reasons rcpt)
                  (root-frontier-reasons plan rcpt)
                  (receipt-policy-reasons rcpt 'root)
                  (child-count-reasons expected-node-ids
                                       (receipt-children rcpt))
                  (child-replay-reasons plan
                                        (receipt-children rcpt)
                                        expected-node-ids
                                        '())
                  (summary-count-reasons summary rcpt))))
    (make-replay-report (if (null? reasons) 'valid 'invalid)
                        reasons
                        summary
                        expected-node-ids
                        observed-node-ids)))

(def (replay-report-valid? (report : replay-report)) => :boolean
  (using (report :- replay-report)
    (eq? (replay-report-status report) 'valid)))

(def (replay-report-reason-count (report : replay-report)) => :fixnum
  (using (report :- replay-report)
    (length (replay-report-reasons report))))

;;; Root status is part of replay policy because failed runs can still be
;;; summarized, but they are not valid successful replay baselines.
(def (root-status-reasons rcpt)
  (using (rcpt :~ receipt?)
    (if (receipt-ok? rcpt)
    '()
    (list (list 'root-status-mismatch (receipt-status rcpt))))))

;;; The first frontier must match the graph frontier before any node completes.
;;; This catches summaries built from a different plan or strategy policy.
(def (root-frontier-reasons plan rcpt)
  (using ((plan :~ execution-plan?) (rcpt :~ receipt?))
    (let ((expected (execution-plan-ready-node-ids plan '()))
        (observed (receipt-frontier rcpt)))
    (if (equal? expected observed)
      '()
      (list (list 'root-frontier-mismatch expected observed))))))

;;; Child count is the coarse guard before node-by-node replay checks run.
;;; Detailed checks still operate on the common prefix so diagnostics remain
;;; useful when the trace is too short or too long.
(def (child-count-reasons expected-node-ids children)
  (using ((expected-node-ids : :list) (children : :list))
    (let ((expected (length expected-node-ids))
        (observed (length children)))
    (if (= expected observed)
      '()
      (list (list 'child-count-mismatch expected observed))))))

;;; Node replay checks are ordered by plan node ids and recorded child receipts.
;;; Completed ids advance according to the expected plan so one bad receipt does
;;; not cascade into unrelated frontier calculations.
(def (child-replay-reasons plan children expected-node-ids completed-node-ids)
  (using ((plan :~ execution-plan?) (children :- :list) (expected-node-ids :- :list) (completed-node-ids :- :list))
    (if (or (null? children) (null? expected-node-ids))
    '()
    (let ((expected-node-id (car expected-node-ids)))
      (append (child-replay-reason plan
                                   (car children)
                                   expected-node-id
                                   completed-node-ids)
              (child-replay-reasons plan
                                    (cdr children)
                                    (cdr expected-node-ids)
                                    (cons expected-node-id
                                          completed-node-ids)))))))

;;; A child receipt is replay-valid when it names the expected node and records
;;; the exact ready frontier visible before that node ran.
(def (child-replay-reason plan child expected-node-id completed-node-ids)
  (using ((plan :~ execution-plan?) (child :~ receipt?) (completed-node-ids : :list))
    (append (child-node-id-reasons child expected-node-id)
          (child-frontier-reasons plan
                                  child
                                  expected-node-id
                                  completed-node-ids)
          (receipt-policy-reasons child expected-node-id))))

;;; Boundary: child node id reasons is the policy-visible edge for core
;;; behavior, keeping validation, lookup, or projection responsibilities
;;; centralized for callers.
(def (child-node-id-reasons child expected-node-id)
  (using (child :~ receipt?)
    (let ((observed (receipt-node-id child)))
    (if (equal? expected-node-id observed)
      '()
      (list (list 'node-id-mismatch expected-node-id observed))))))

;;; Frontier comparison is deliberately stricter than "expected node is ready":
;;; replay traces must preserve the whole ready-set policy, not only the chosen
;;; sequential node.
(def (child-frontier-reasons plan child expected-node-id completed-node-ids)
  (using ((plan :~ execution-plan?) (child :~ receipt?) (completed-node-ids : :list))
    (let ((expected (execution-plan-ready-node-ids plan completed-node-ids))
        (observed (receipt-frontier child)))
    (if (equal? expected observed)
      '()
      (list (list 'frontier-mismatch
                  expected-node-id
                  expected
                  observed))))))

;;; Policy snapshots are replay evidence. They must agree with the receipt
;;; fields that remain first-class for fast audit queries.
(def (receipt-policy-reasons rcpt label)
  (using (rcpt :~ receipt?)
    (let ((policy (receipt-policy rcpt)))
    (append (policy-field-reasons label
                                  'strategy
                                  (receipt-strategy rcpt)
                                  (policy-ref 'strategy policy))
            (policy-field-reasons label
                                  'frontier
                                  (receipt-frontier rcpt)
                                  (policy-ref 'frontier policy))))))

;;; Boundary: policy field reasons is the policy-visible edge for core
;;; behavior, keeping validation, lookup, or projection responsibilities
;;; centralized for callers.
(def (policy-field-reasons label field expected observed)
  (using (field : :symbol)
    (if (equal? expected observed)
    '()
    (list (list 'policy-mismatch label field expected observed)))))

;;; Summary count validation keeps the export surface honest even though the
;;; summary is derived locally today.
(def (summary-count-reasons summary rcpt)
  (using ((summary : :list) (rcpt :~ receipt?))
    (append (summary-event-count-reasons summary rcpt)
          (summary-adapter-count-reasons summary rcpt))))

;;; Boundary: summary event count reasons is the policy-visible edge for core
;;; behavior, keeping validation, lookup, or projection responsibilities
;;; centralized for callers.
(def (summary-event-count-reasons summary rcpt)
  (using ((summary : :list) (rcpt :~ receipt?))
    (let ((expected (receipt-event-count rcpt))
        (observed (alist-ref 'event-count summary)))
    (if (equal? expected observed)
      '()
      (list (list 'event-count-mismatch expected observed))))))

;;; Boundary: summary adapter count reasons is the policy-visible edge for core
;;; behavior, keeping validation, lookup, or projection responsibilities
;;; centralized for callers.
(def (summary-adapter-count-reasons summary rcpt)
  (using ((summary : :list) (rcpt :~ receipt?))
    (let ((expected (receipt-adapter-request-count rcpt))
        (observed (alist-ref 'adapter-request-count summary)))
    (if (equal? expected observed)
      '()
      (list (list 'adapter-request-count-mismatch expected observed))))))

;;; Intent: project the top-level child receipt stream into the observed plan
;;; node sequence.
;;; Nested flow evidence stays in audit events so this sequence remains aligned
;;; with the parent execution plan.
(def (top-level-receipt-node-ids/rev receipts ids-rev)
  (using ((receipts :- :list) (ids-rev :- :list))
    (if (null? receipts)
    ids-rev
    (top-level-receipt-node-ids/rev
     (cdr receipts)
     (cons (receipt-node-id (car receipts)) ids-rev)))))

(def (top-level-receipt-node-ids rcpt)
  (using (rcpt :~ receipt?)
    (reverse
   (top-level-receipt-node-ids/rev
    (receipt-children rcpt)
    '()))))

(def (alist-ref key alist)
  (using ((key : :symbol) (alist : :list))
    (let ((entry (assoc key alist)))
    (and entry (cdr entry)))))

(def (policy-ref key policy)
  (using (key : :symbol)
    (and policy (alist-ref key policy))))
