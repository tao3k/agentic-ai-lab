;;; -*- Gerbil -*-
;;; SPDX-FileCopyrightText: 2026 tao3k team and Contributors
;;; SPDX-License-Identifier: Apache-2.0 AND LGPL-2.1-or-later

;;; Boundary: 100% pure GraphEngine functional combinators & aliases.
;;; ZERO SQLite imports — Turso/SQLite WAL lives in `+sqlite-turso`.

(import "ascent-reconciler.ss"
        "synthesis-oracle.ss"
        "durable-event-bridge.ss"
        "task-actor.ss"
        "atomic-effect-orchestrator.ss"
        "unified-effect-driver.ss"
        "fleet-orchestrator.ss")

(export (import: "ascent-reconciler.ss")
        (import: "synthesis-oracle.ss")
        (import: "durable-event-bridge.ss")
        (import: "atomic-effect-orchestrator.ss")
        (import: "unified-effect-driver.ss")
        (import: "fleet-orchestrator.ss")
        graph-make-task-actor
        graph-enter-task-actor-detour
        graph-exit-task-actor-detour)

(def graph-make-task-actor make-task-actor)
(def graph-enter-task-actor-detour enter-task-actor-detour)
(def graph-exit-task-actor-detour exit-task-actor-detour)
