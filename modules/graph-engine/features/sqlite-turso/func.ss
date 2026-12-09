;;; -*- Gerbil -*-
;;; SPDX-FileCopyrightText: 2026 tao3k team and Contributors
;;; SPDX-License-Identifier: Apache-2.0 AND LGPL-2.1-or-later

;;; Boundary: pure Feature refinement helper for `(graph-engine +sqlite-turso)`.

(import (only-in :clan/poo/object .o object?))

(export make-graph-engine-sqlite-turso-refinement)

(def (make-graph-engine-sqlite-turso-refinement exports)
  (lambda (inherited)
    (using (inherited :~ object?)
      (.o (:: self inherited)
          sqlite-turso: exports))))
