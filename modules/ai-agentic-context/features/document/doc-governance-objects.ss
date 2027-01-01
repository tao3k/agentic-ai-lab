;;; -*- Gerbil -*-
;;; SPDX-FileCopyrightText: 2026 tao3k team and Contributors
;;; SPDX-License-Identifier: Apache-2.0 AND LGPL-2.1-or-later

;;; Boundary: minimal POO prototypes `BaseOrgDocumentContract.` and
;;; `DocGovernanceScope.` decoupled from `arch-audit`, `readme-projector`,
;;; `org-modularize`, and `repo-contracts`.

(import (only-in :clan/poo/object .def .ref object<-alist)
        "func.ss"
        "doc-governance-workspace.ss")

(export BaseOrgDocumentContract.
        DocGovernanceScope.)

(.def BaseOrgDocumentContract.
  owner-repo: 'unknown
  repo-root: ""
  roots: '("docs")
  filename-filter: #f
  exclude-prefixes: '()
  mode: 'report
  allow-link-escape?: #f
  allowed-link-prefixes: '()
  allowed-doc-kinds: '("index" "design-spec" "reference" "guide" "historical-archive")
  allowed-statuses: '("draft" "active" "superseded" "archived")
  required-keywords: '("TITLE")
  required-root-properties: '("OWNER_REPO" "DOC_KIND")
  forbidden-terms: '()
  exempt-doc-kinds: '("historical-archive")
  forbidden-filenames: '())

(.def (DocGovernanceScope. @ [] config)
  compiled: (org-doc-compile-governance-config config)
  repo-order: (.ref compiled 'repo-order)
  contracts: (.ref compiled 'contracts)
  preview:
  (object<-alist
   (list (cons 'repo-count (.ref compiled 'repo-count))
         (cons 'repo-order repo-order)
         (cons 'repos
               (object<-alist
                (map (lambda (repo-key)
                       (let ((c (.ref contracts repo-key)))
                         (cons repo-key
                               (object<-alist
                                (list (cons 'owner-repo (.ref c 'owner-repo))
                                      (cons 'repo-root (.ref c 'repo-root))
                                      (cons 'roots (.ref c 'roots))
                                      (cons 'mode (.ref c 'mode))
                                      (cons 'rule-count (.ref c 'rule-count)))))))
                     repo-order)))))
  validate-document:
  (lambda (repo-key rel-path source-text . rest)
    (let ((extra-rules (if (pair? rest) (car rest) '())))
      (org-doc-evaluate-source (.ref contracts repo-key) rel-path source-text
                               extra-rules: extra-rules)))
  validate-snapshot:
  (lambda (repo-key documents . rest)
    (let ((extra-rules (if (pair? rest) (car rest) '())))
      (org-doc-evaluate-snapshot (.ref contracts repo-key) documents
                                 extra-rules: extra-rules)))
  validate-workspace:
  (lambda (workspace-root . rest)
    (let ((extra-rules-by-repo (if (pair? rest) (car rest) #f)))
      (org-doc-validate-governance-workspace compiled workspace-root
                                             extra-rules-by-repo: extra-rules-by-repo))))
