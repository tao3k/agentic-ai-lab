;;; -*- Gerbil -*-
;;; SPDX-FileCopyrightText: 2026 tao3k team and Contributors
;;; SPDX-License-Identifier: Apache-2.0 AND LGPL-2.1-or-later

;;; Boundary: minimal POO prototype `ModuleArchitectureScope.` decoupled from
;;; `org-edit/emit`, `org-modularize`, and `repo-contracts`.

(import (only-in :clan/poo/object .def .ref object<-alist)
        (only-in :clan/poo/type validate)
        "types.ss"
        "arch-audit.ss"
        "arch-audit-workspace.ss")

(export ModuleArchitectureScope.)

(.def (ModuleArchitectureScope. @ [] config)
  admitted: (validate ModuleArchitectureConfigContract config)
  preview:
  (object<-alist
   (list (cons 'owner-repo (.ref admitted 'owner-repo))
         (cons 'modules-root (.ref admitted 'modules-root))
         (cons 'ui-root (.ref admitted 'ui-root))
         (cons 'required-section-count (length (.ref admitted 'required-readme-sections)))
         (cons 'io-primitive-count (length (.ref admitted 'io-primitives)))))
  audit-workspace:
  (lambda (workspace-root)
    (org-module-architecture-audit-workspace admitted workspace-root))
  audit-scheme-source:
  (lambda (rel-path role source-text . rest)
    (let ((mod-rel (if (pair? rest) (car rest) #f)))
      (org-arch-audit-scheme-source rel-path role source-text admitted mod-rel: mod-rel)))
  audit-module-readme:
  (lambda (mod-rel iface-source readme-source)
    (org-arch-audit-module-readme mod-rel iface-source readme-source admitted)))
