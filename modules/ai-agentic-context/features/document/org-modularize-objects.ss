;;; -*- Gerbil -*-
;;; SPDX-FileCopyrightText: 2026 tao3k team and Contributors
;;; SPDX-License-Identifier: Apache-2.0 AND LGPL-2.1-or-later

;;; Boundary: POO prototype `OrgModularizeScope.` wrapping the pure Scheme
;;; structural Org modularization analyzer & ASCENT competing-branch planner.

(import (only-in :clan/poo/object .def object<-alist)
        "org-modularize.ss"
        "org-modularize-workspace.ss")

(export OrgModularizeScope.)

(.def (OrgModularizeScope. @ [])
  max-lines: 1000
  roots: '("docs")
  preview:
  (object<-alist
   (list (cons 'kind 'context.org-modularize-scope.v1)
         (cons 'max-lines max-lines)
         (cons 'roots roots)
         (cons 'action-authority? #f)))
  parse-document:
  (lambda (rel-path source-text)
    (org-mod-parse-document rel-path source-text))
  scan-workspace:
  (lambda (workspace-root . rest)
    (let ((limit (if (pair? rest) (car rest) max-lines)))
      (org-mod-scan-workspace workspace-root roots: roots max-lines: limit)))
  packet-file:
  (lambda (workspace-root target . rest)
    (let ((limit (if (pair? rest) (car rest) max-lines)))
      (org-mod-packet-file workspace-root target max-lines: limit)))
  plan-file:
  (lambda (workspace-root target . rest)
    (let ((limit (if (pair? rest) (car rest) max-lines)))
      (org-mod-plan-file workspace-root target max-lines: limit)))
  apply-plan!:
  (lambda (workspace-root plan branch-id approve-sha256 . rest)
    (let ((rewrite-in? (and (pair? rest) (car rest))))
      (org-mod-apply-plan-workspace! workspace-root plan branch-id approve-sha256
                                     rewrite-inbound?: (if rewrite-in? #t #f)))))
