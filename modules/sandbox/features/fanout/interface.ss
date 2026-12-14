;;; -*- Gerbil -*-
;;; SPDX-FileCopyrightText: 2026 tao3k team and Contributors
;;;
;;; SPDX-License-Identifier: Apache-2.0 AND LGPL-2.1-or-later

;;; Yuanxu Feature declaration for `(sandbox +fanout)` (RFC 40.186).
;;; Requires `+nono` so declarative closures bind to NONO capability attenuation.

(import (only-in :clan/poo/object .def)
        (only-in "./types.ss" SandboxFanoutFeatureContract)
        (only-in "./objects.ss" EnableSandboxFanout))

(export Feature)

(.def Feature
  requires: '(sandbox/nono)
  implied-modules: '()
  refine: EnableSandboxFanout
  contract: SandboxFanoutFeatureContract)
