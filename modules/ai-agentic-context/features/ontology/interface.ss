;;; -*- Gerbil -*-
;;; SPDX-FileCopyrightText: 2026 tao3k team and Contributors
;;; SPDX-License-Identifier: Apache-2.0 AND LGPL-2.1-or-later

;;; Yuanxu Feature declaration for `(ai-agentic-context +ontology)`.
;;; Owned by `ai-agentic-context`; composable across Memory, Reasoning,
;;; Durable Workflows, Knowledge Graphs, and Kontinuum Org-Babel GQL EVAL.

(import (only-in :clan/poo/object .def)
        (only-in "./objects.ss" EnableContextOntology ContextOntologyFeatureContract))

(export Feature)

(.def Feature
  requires: '()
  implied-modules: '()
  refine: EnableContextOntology
  contract: ContextOntologyFeatureContract)
