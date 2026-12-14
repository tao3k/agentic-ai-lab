;;; -*- Gerbil -*-
;;; SPDX-FileCopyrightText: 2026 tao3k team and Contributors
;;;
;;; SPDX-License-Identifier: Apache-2.0 AND LGPL-2.1-or-later

;;; Boundary: shared slot-row assembly for loop governor POO constructors.

(export loop-governor-slot-rows/tail
        loop-governor-node-slot-rows)

(def (loop-governor-slot-rows/tail (rows : :list) (tail : :list))
  (foldr cons tail rows))

(def (loop-governor-node-slot-rows name
                                   (governance-node-kind : :symbol)
                                   responsibility
                                   (human-intervention? : :boolean)
                                   (overrides : :list))
  (loop-governor-slot-rows/tail
   (list
    (cons 'name name)
    (cons 'governance-node-kind governance-node-kind)
    (cons 'governance-responsibility responsibility)
    (cons 'human-intervention human-intervention?))
   overrides))
