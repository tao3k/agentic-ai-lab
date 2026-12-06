;;; -*- Gerbil -*-
;;; SPDX-FileCopyrightText: 2026 tao3k team and Contributors
;;; SPDX-License-Identifier: Apache-2.0 AND LGPL-2.1-or-later

;;; Boundary: POO GitOps working-copy policy prototype.
;;; Invariant: selection functions live in `func.ss`.
(import (only-in :clan/poo/object .def)
        (only-in "./func.ss"
                 gitops-provider-available?
                 gitops-default-working-copy-provider))

(export GitOpsWorkingCopyPolicy
        gitops-provider-available?)

(.def GitOpsWorkingCopyPolicy
  select-provider: gitops-default-working-copy-provider
  allowed: '(git-worktree)
  preferred: 'git-worktree
  source: #f
  anchor: #f
  revision: #f)
