;;; -*- Gerbil -*-
;;; SPDX-FileCopyrightText: 2026 tao3k team and Contributors
;;; SPDX-License-Identifier: Apache-2.0 AND LGPL-2.1-or-later

;;; Boundary: lightweight POO prototype `RepoContractsScope.` decoupled from
;;; Orgize so `Profiles/repo-contracts` starts in milliseconds without loading
;;; the full Org parser graph.

(import (only-in :clan/poo/object .def .ref object<-alist)
        (only-in :clan/poo/type validate)
        "types.ss"
        "repo-contracts-workspace.ss")

(export RepoContractsScope.)

(.def (RepoContractsScope. @ [] config)
  admitted: (validate RepoContractsConfigContract config)
  preview:
  (object<-alist
   (list (cons 'license-expression (.ref admitted 'license-expression))
         (cons 'version-file (.ref admitted 'version-file))
         (cons 'scheme-max-lines (.ref admitted 'scheme-max-lines))
         (cons 'org-max-lines (.ref admitted 'org-max-lines))
         (cons 'toml-target-count (length (.ref admitted 'toml-version-targets)))
         (cons 'json-target-count (length (.ref admitted 'json-version-targets)))))
  audit-license:
  (lambda (workspace-root)
    (org-repo-audit-license-workspace admitted workspace-root))
  audit-version:
  (lambda (workspace-root)
    (org-repo-audit-version-workspace admitted workspace-root))
  audit-namespace:
  (lambda (workspace-root)
    (org-repo-audit-namespace-workspace admitted workspace-root))
  audit-scheme-modularity:
  (lambda (workspace-root . rest)
    (let ((max-l (if (pair? rest) (car rest) #f)))
      (org-repo-audit-scheme-modularity-workspace admitted workspace-root max-lines: max-l)))
  audit-org-modularity:
  (lambda (workspace-root . rest)
    (let ((max-l (if (pair? rest) (car rest) #f)))
      (org-repo-audit-org-modularity-workspace admitted workspace-root max-lines: max-l)))
  audit-all:
  (lambda (workspace-root)
    (org-repo-audit-all-contracts-workspace admitted workspace-root)))
