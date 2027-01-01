;;; -*- Gerbil -*-
;;; SPDX-FileCopyrightText: 2026 tao3k team and Contributors
;;; SPDX-License-Identifier: Apache-2.0 AND LGPL-2.1-or-later
;;; One projection of Org property drawers from parser-owned structural events.
;;; Context anchors and Org Contract source cuts consume these values; neither
;;; keeps a private event fold. Text inside a source block is never a property.
(import (only-in :clan/poo/object .ref)
        (only-in :tao3k/agentic-ai-lab/modules/query/semantic/org-native-scan
                 org-scan-property-entries
                 org-property-objects-from-entries))
(export agentic-ai-lab-ai-agentic-context-org-properties
        agentic-ai-lab-ai-agentic-context-org-properties-from-entries
        agentic-ai-lab-ai-agentic-context-org-property-key?
        agentic-ai-lab-ai-agentic-context-org-property-disjoint?
        agentic-ai-lab-ai-agentic-context-org-property-contains?)

(def (agentic-ai-lab-ai-agentic-context-org-properties-from-entries (bytes : :u8vector) (entries : :list)) => :list
  (org-property-objects-from-entries bytes entries))

(def (agentic-ai-lab-ai-agentic-context-org-properties source) => :list
  (unless (string? source) (error "Org property projection requires source text"))
  (let-values (((bytes entries) (org-scan-property-entries source)))
    (agentic-ai-lab-ai-agentic-context-org-properties-from-entries bytes entries)))

(def (agentic-ai-lab-ai-agentic-context-org-property-key? property (key : :string)) => :boolean
  (string-ci=? (.ref property 'key) key))

(def (agentic-ai-lab-ai-agentic-context-org-property-disjoint? left right) => :boolean
  (if (or (<= (.ref left 'container-end) (.ref right 'container-start))
          (<= (.ref right 'container-end) (.ref left 'container-start)))
    #t
    #f))

(def (agentic-ai-lab-ai-agentic-context-org-property-contains? outer inner) => :boolean
  (if (and (<= (.ref outer 'container-start) (.ref inner 'container-start))
           (<= (.ref inner 'container-end) (.ref outer 'container-end)))
    #t
    #f))
