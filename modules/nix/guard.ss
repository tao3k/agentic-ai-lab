;;; -*- Gerbil -*-
;;; SPDX-FileCopyrightText: 2026 tao3k team and Contributors
;;; SPDX-License-Identifier: Apache-2.0 AND LGPL-2.1-or-later

;;; Boundary: serialized generated build-guard entrypoints for Nix sources.
;;; Invariant: keeps `objects.ss` strictly limited to POO source prototypes.
(import (only-in :clan/poo/object .cc object<-alist)
        "./config.ss"
        "./func.ss"
        "./objects.ss")

(export agentic-ai-lab-nix-admit-generation
        agentic-ai-lab-nix-flake-admit-generation)

;; Serialized generated build guard: rows are a private wire boundary, not a DSL.
(def (agentic-ai-lab-nix-admit-generation (expression-path : :string) (argument-rows : :list) (expected : :string) (tools #f))
  (let (source (.cc NixSource. 'expression expression-path 'arguments (object<-alist argument-rows)
                    'config (if tools (object<-alist tools) NixConfig)))
    (admit-derivation! source expected)))

(def (agentic-ai-lab-nix-flake-admit-generation (reference : :string) (attribute : :string) (expected : :string) (executable : :string)
        (argument-rows : :list := '()) (observations : :list := '()) (input-rows : :list := '()))
  (admit-derivation!
    (.cc NixFlakeSource. 'reference reference 'attribute attribute
      'config (.cc NixConfig 'nix executable)
      'arguments (object<-alist argument-rows) 'source-inputs observations
      'inputs (object<-alist input-rows))
    expected))
