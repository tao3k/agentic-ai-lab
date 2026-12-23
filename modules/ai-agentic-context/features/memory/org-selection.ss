;;; -*- Gerbil -*-
;;; SPDX-FileCopyrightText: 2026 tao3k team and Contributors
;;;
;;; SPDX-License-Identifier: Apache-2.0 AND LGPL-2.1-or-later

;;; Agentic AI Lab selects through Orgize's Scheme POO query runtime. Orgize owns
;;; parsing, Element facts, query meaning and memory headline projection.
;;; The caller owns authentication of the graph against its source cut.

(import (only-in :clan/poo/object .o .ref object?)
        (only-in :tao3k/agentic-ai-lab/modules/session/objects-core
                 agentic-ai-lab-session-require
                 agentic-ai-lab-session-every?)
        (only-in :orgize/languages/org/modules/org-elements/value-types
                 org-element-graph-view?
                 org-named-element-query?)
        (only-in :orgize/languages/org/modules/org-elements/values
                 org-element-graph-id-of
                 org-named-element-query-id
                 org-named-element-query-query)
        (only-in :orgize/languages/org/modules/org-elements/query
                 make-org-element-query-context
                 org-element-select))

(export agentic-ai-lab-memory-org-select
        agentic-ai-lab-memory-org-selection?)

(def (agentic-ai-lab-memory-org-nonempty-string? value) => :boolean
  (if (and (string? value) (> (string-length value) 0)) #t #f))

(def (agentic-ai-lab-memory-org-record-id? value) => :boolean
  (if (and (integer? value) (>= value 0)) #t #f))

;;; The result is a source-scoped proposal, not a parser, memory snapshot,
;;; semantic admission, or published head. The host must attest that graph
;;; and named-query came from the declared current Orgize/source revision.
(def (agentic-ai-lab-memory-org-select project-id
                                 worktree-id
                                 source-path
                                 source-cut-digest
                                 bytes-sha256
                                 graph
                                 named-query
                                 scope-record-id)
  (agentic-ai-lab-session-require "Org selection requires project and WorkTree ids"
                            (and (agentic-ai-lab-memory-org-nonempty-string? project-id)
                                 (agentic-ai-lab-memory-org-nonempty-string? worktree-id))
                            (list project-id worktree-id))
  (agentic-ai-lab-session-require "Org selection requires source identity"
                            (and (agentic-ai-lab-memory-org-nonempty-string? source-path)
                                 (agentic-ai-lab-memory-org-nonempty-string?
                                  source-cut-digest)
                                 (agentic-ai-lab-memory-org-nonempty-string?
                                  bytes-sha256))
                            (list source-path source-cut-digest bytes-sha256))
  (agentic-ai-lab-session-require "Org selection requires an Orgize graph view"
                            (org-element-graph-view? graph)
                            graph)
  (agentic-ai-lab-session-require "Org selection requires an Orgize named query"
                            (org-named-element-query? named-query)
                            named-query)
  (agentic-ai-lab-session-require "Org selection requires an Element scope id"
                            (agentic-ai-lab-memory-org-record-id? scope-record-id)
                            scope-record-id)
  (let* ((context (make-org-element-query-context graph))
         (records (org-element-select
                   (org-named-element-query-query named-query)
                   context scope-record-id (list scope-record-id)))
         (id-of (org-element-graph-id-of graph))
         (ids (map id-of records)))
    (agentic-ai-lab-session-require "Org selection exceeds the candidate bound"
                              (<= (length ids) 4096)
                              (length ids))
    (agentic-ai-lab-session-require "Orgize selection returned invalid Element ids"
                              (agentic-ai-lab-session-every?
                               agentic-ai-lab-memory-org-record-id? ids)
                              ids)
    (let ((project-value project-id)
          (worktree-value worktree-id)
          (path-value source-path)
          (cut-value source-cut-digest)
          (bytes-value bytes-sha256)
          (query-value (org-named-element-query-id named-query))
          (scope-value scope-record-id)
          (candidate-values ids))
      (.o (kind 'agentic-ai-lab.memory-core.org-selection)
          (schema 'agentic-ai-lab.modules.memory-core.org-selection.v1)
          (project-id project-value)
          (worktree-id worktree-value)
          (source-path path-value)
          (source-cut-digest cut-value)
          (bytes-sha256 bytes-value)
          (query-id query-value)
          (scope-record-id scope-value)
          (candidate-record-ids candidate-values)
          (orgize-evaluated? #t)
          (semantic-admitted? #f)
          (memory-published? #f)))))

(def (agentic-ai-lab-memory-org-selection? value) => :boolean
  (if (and (object? value)
           (eq? (.ref value 'kind) 'agentic-ai-lab.memory-core.org-selection))
    #t
    #f))
