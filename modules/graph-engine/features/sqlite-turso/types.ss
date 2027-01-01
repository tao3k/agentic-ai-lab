;;; -*- Gerbil -*-
;;; SPDX-FileCopyrightText: 2026 tao3k team and Contributors
;;; SPDX-License-Identifier: Apache-2.0 AND LGPL-2.1-or-later

;;; Boundary: Feature contract type for `(graph-engine +sqlite-turso)`.

(import (only-in :clan/poo/object .ref .slot? object?)
        (only-in :clan/poo/type Type. define-type))

(export GraphEngineSqliteTursoContract)

(define-type (GraphEngineSqliteTursoContract @ Type.)
  identity: 'graph-engine/sqlite-turso-feature
  .element?: (lambda (scope)
    (and (object? scope)
         (.slot? scope 'sqlite-turso)
         (object? (.ref scope 'sqlite-turso)))))
