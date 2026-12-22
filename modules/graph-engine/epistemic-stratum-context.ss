;;; -*- Gerbil -*-
;;; SPDX-FileCopyrightText: 2026 tao3k team and Contributors
;;; SPDX-License-Identifier: Apache-2.0 AND LGPL-2.1-or-later

;;; Pure Multi-Stratum Org-AST Document & Turn-Packet Builder
;;; (`modules/graph-engine/epistemic-stratum-context.ss`).
;;;
;;; Domain-agnostic library primitive for building parser-verified multi-stratum
;;; Org documents (Stratum-0 immutable shared anchors, Stratum-1 causal deltas /
;;; frontiers with `:DEPENDS_ON:`, `:SUPERSEDES:`, `:INVALIDATES:` DReD edges,
;;; and Stratum-2 ephemeral views) strictly via Orgize AST construction
;;; (`make-org-section-spec` + `org-document-from-specs` +
;;; `org-scan-projection-document`) — ZERO ad-hoc string concatenation.

(import (only-in :std/string/misc string-join)
        (only-in :orgize/languages/org/modules/org-edit/func
                 make-org-section-spec)
        (only-in :tao3k/agentic-ai-lab/modules/ai-agentic-context/org-contract/syntax
                 org-document-from-specs)
        (only-in :tao3k/agentic-ai-lab/modules/query/semantic/org-native-projection-scan
                 org-scan-projection-document)
        "epistemic-graph-loop.ss")

(export format-org-babel-block
        make-stratum-org-section-spec
        compile-stratum-org-document
        compile-stratum-org-turn-packet)

;;; Render a canonical Org Babel source block (`#+BEGIN_SRC <lang> ... #+END_SRC`).
(def (format-org-babel-block (lang : :string) (content : :string)) => :string
  (string-append "#+BEGIN_SRC " lang "\n" content "\n#+END_SRC"))

;;; Construct a canonical Stratum-tagged Org section spec (`make-org-section-spec`)
;;; with explicit `:ID:`, `:EMUU_STRATUM:`, `:C4_RANK:`, optional DReD causal edges
;;; (`:DEPENDS_ON:`, `:SUPERSEDES:`, `:INVALIDATES:`), and `:WITNESS_DIGEST:`.
(def (make-stratum-org-section-spec
      (level : :fixnum)
      (title : :string)
      (section-id : :string)
      stratum: (stratum : :fixnum := 1)
      c4-rank: (c4-rank : :fixnum := 0)
      priority: (priority #f)
      todo: (todo #f)
      tags: (tags : :list := '())
      depends-on: (depends-on : :list := '())
      supersedes: (supersedes : :list := '())
      invalidates: (invalidates : :list := '())
      witness-digest: (witness-digest #f)
      extra-properties: (extra-properties : :list := '())
      body: (body : :string := ""))
  (unless (and (fx>= stratum 0) (fx<= stratum 2))
    (error "make-stratum-org-section-spec: stratum must be 0, 1, or 2" stratum))
  (unless (fx>= c4-rank 0)
    (error "make-stratum-org-section-spec: c4-rank must be non-negative" c4-rank))
  (let ((props (append
                (list (cons "ID" section-id)
                      (cons "EMUU_STRATUM" (number->string stratum))
                      (cons "C4_RANK" (number->string c4-rank)))
                (if (pair? depends-on)
                  (list (cons "DEPENDS_ON" (string-join depends-on " ")))
                  '())
                (if (pair? supersedes)
                  (list (cons "SUPERSEDES" (string-join supersedes " ")))
                  '())
                (if (pair? invalidates)
                  (list (cons "INVALIDATES" (string-join invalidates " ")))
                  '())
                (if (and (string? witness-digest) (fx> (string-length witness-digest) 0))
                  (list (cons "WITNESS_DIGEST" witness-digest))
                  '())
                extra-properties)))
    (make-org-section-spec
     level title
     todo: todo
     priority: priority
     tags: tags
     properties: props
     body: body)))

;;; Compile Org section specs into a parser-verified `.org` document via Orgize
;;; (`org-document-from-specs` + single-pass `org-scan-projection-document`).
;;; Returns `(values org-doc scanned-projection)`.
(def (compile-stratum-org-document
      (title : :string)
      (section-specs : :list)
      root-properties: (root-properties : :list := '()))
  (let* ((doc (if (pair? root-properties)
                (org-document-from-specs title section-specs root-properties: root-properties)
                (org-document-from-specs title section-specs)))
         (scanned (org-scan-projection-document doc)))
    (values doc scanned)))

;;; Compile Stratum section specs directly into a parser-verified `.org` document
;;; AND a Zone-1 KV-prefix-stable `EpistemicContextTurnPacket.` via
;;; `make-epistemic-context-turn-packet`.
;;; Returns `(values org-doc session turn-packet)`.
(def (compile-stratum-org-turn-packet
      (entry-path : :string)
      (title : :string)
      (section-specs : :list)
      root-properties: (root-properties : :list := '())
      evidence: (evidence : :list := '())
      bitemporal-mutations: (bitemporal-mutations : :list := '())
      cut: (cut : :fixnum := 1)
      generation: (generation : :fixnum := 1))
  (let-values (((doc _scanned)
                (compile-stratum-org-document title section-specs
                                              root-properties: root-properties)))
    (let-values (((sess pkt)
                  (make-epistemic-context-turn-packet
                   entry-path doc
                   evidence: evidence
                   bitemporal-mutations: bitemporal-mutations
                   cut: cut
                   generation: generation)))
      (values doc sess pkt))))
