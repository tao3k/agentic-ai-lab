;;; -*- Gerbil -*-
;;; SPDX-FileCopyrightText: 2026 tao3k team and Contributors
;;; SPDX-License-Identifier: Apache-2.0 AND LGPL-2.1-or-later

;;; Standalone stdlib-only Gerbil Scheme CLI for structural Org modularization
;;; (`scan` and ASCENT competing-branch `plan`). Runs directly under `gxi`
;;; without external packages AND compiles to AOT `.gerbil/bin/org-modularize`.

(import "../../modules/ai-agentic-context/features/document/org-modularize.ss"
        "../../modules/ai-agentic-context/features/document/org-modularize-workspace.ss")

(export main)

(def (parse-max-lines (args : :list) (default-val : :fixnum := 1000))
  (let loop ((rest args))
    (cond
      ((null? rest) default-val)
      ((and (string=? (car rest) "--max-lines") (pair? (cdr rest)))
       (or (string->number (cadr rest)) default-val))
      (else (loop (cdr rest))))))

(def (has-flag? (args : :list) (flag : :string))
  (if (member flag args) #t #f))

(def (parse-repo-root (args : :list))
  (let loop ((rest args))
    (cond
      ((null? rest) ".")
      ((and (string=? (car rest) "--repo-root") (pair? (cdr rest)))
       (cadr rest))
      (else (loop (cdr rest))))))

(def (drop-global-flags (args : :list))
  (let loop ((rest args) (acc '()))
    (cond
      ((null? rest) (reverse acc))
      ((and (string=? (car rest) "--repo-root") (pair? (cdr rest)))
       (loop (cddr rest) acc))
      (else (loop (cdr rest) (cons (car rest) acc))))))

(def (main . raw-args)
  (let* ((repo-root (parse-repo-root raw-args))
         (args (drop-global-flags raw-args)))
    (when (null? args)
      (error "usage: org-modularization.ss [scan|plan <org-file>] [--max-lines N] [--fail-on-unmodularized] [--json]"))
    (let ((cmd (car args))
          (rest (cdr args)))
      (cond
        ((string=? cmd "scan")
         (let* ((threshold (parse-max-lines rest 1000))
                (fail? (has-flag? rest "--fail-on-unmodularized"))
                (r (org-mod-scan-workspace repo-root max-lines: threshold)))
           (displayln "ORG-MODULARITY-SCAN files=" (cdr (assq 'total-files r))
                      " threshold=" (cdr (assq 'threshold r))
                      " oversized=" (cdr (assq 'oversized-count r))
                      " actionable=" (cdr (assq 'actionable-count r))
                      " frozen_exempt=" (cdr (assq 'frozen-exempt-count r)))
           (for-each
            (lambda (item)
              (displayln "  [" (if (caddr item) "FROZEN-EXEMPT" "ACTIONABLE") "] "
                         (cadr item) " lines  " (car item)))
            (cdr (assq 'oversized r)))
           (when (and fail? (not (cdr (assq 'passed? r))))
             (exit 1))))
        ((string=? cmd "plan")
         (when (null? rest)
           (error "plan requires <org-file>"))
         (let* ((target (car rest))
                (opts (cdr rest))
                (threshold (parse-max-lines opts 1000))
                (json? (has-flag? opts "--json"))
                (plan (org-mod-plan-file repo-root target max-lines: threshold)))
           (if json?
             (display (org-mod-plan->json plan))
             (let ((src (cdr (assq 'source plan))))
               (displayln "ASCENT-ORG-MODULARIZATION-PLAN file=" (cdr (assq 'rel-path src))
                          " lines=" (cdr (assq 'total-lines src))
                          " threshold=" (cdr (assq 'max-lines-threshold src))
                          " frozen=" (cdr (assq 'frozen-exempt src))
                          " units=" (cdr (assq 'modular-unit-count src))
                          " branches=" (length (cdr (assq 'competing-branches plan))))
               (for-each
                (lambda (b)
                  (let ((ev (cdr (assq 'hypothesis-evaluation b)))
                        (sha (cdr (assq 'plan-sha256 b))))
                    (displayln "  - " (cdr (assq 'branch-id b))
                               " (" (cdr (assq 'strategy b)) "):"
                               " modules=" (cdr (assq 'H7-extracted-module-count ev)) "+umbrella"
                               " max_lines=" (cdr (assq 'H2-max-module-lines ev))
                               " budget_ok=" (cdr (assq 'H1-line-budget-satisfied ev))
                               " cut_edges=" (cdr (assq 'H3-cross-module-cut-edges ev))
                               " inbound_impacted=" (cdr (assq 'H4-inbound-anchor-links-impacted ev))
                               " order_ok=" (cdr (assq 'H6-chronological-order-preserved ev))
                               " plan_sha256=" (substring sha 0 12))))
                (cdr (assq 'competing-branches plan)))))))
        (else
         (error "unknown org-modularization command" cmd))))))
