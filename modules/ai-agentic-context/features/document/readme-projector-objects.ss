;;; -*- Gerbil -*-
;;; SPDX-FileCopyrightText: 2026 tao3k team and Contributors
;;; SPDX-License-Identifier: Apache-2.0 AND LGPL-2.1-or-later

;;; Boundary: standalone POO scope prototype for NixOS-style module `README.org`
;;; projection and drift auditing (`ModuleReadmeScope.`).
;;; Invariant: decoupled from `orgize-fold` / `org-elements` so standalone AOT
;;; binaries can link directly against this prototype.

(import (only-in :clan/poo/object .def .ref .all-slots object<-alist)
        (only-in :clan/poo/type validate)
        "types.ss"
        "readme-projector-workspace.ss")

(export ModuleReadmeScope.)

(.def (ModuleReadmeScope. @ [] config)
  admitted: (validate ModuleReadmeProjectorConfigContract config)
  preview:
  (object<-alist
   (list (cons 'owner-repo (.ref admitted 'owner-repo))
         (cons 'modules-root (.ref admitted 'modules-root))
         (cons 'init-module-path (.ref admitted 'init-module-path))
         (cons 'boundary-count (length (.all-slots (.ref admitted 'boundaries))))))
  check-workspace:
  (lambda (workspace-root)
    (org-module-readme-check-workspace admitted workspace-root))
  project-workspace!:
  (lambda (workspace-root)
    (org-module-readme-project-workspace! admitted workspace-root)))
