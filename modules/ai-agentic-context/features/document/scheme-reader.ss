;;; -*- Gerbil -*-
;;; SPDX-FileCopyrightText: 2026 tao3k team and Contributors
;;; SPDX-License-Identifier: Apache-2.0 AND LGPL-2.1-or-later

;;; Boundary: minimal zero-dependency homoiconic Scheme S-expression reader
;;; shared by `readme-projector.ss`, `arch-audit.ss`, and `repo-contracts.ss`
;;; without pulling in Orgize.

(export scheme-source->forms)

(def (scheme-source->forms (source-text : :string))
  (let ((port (open-input-string source-text)))
    (let loop ((acc '()))
      (let ((form (read port)))
        (if (eof-object? form)
          (reverse acc)
          (loop (cons form acc)))))))
