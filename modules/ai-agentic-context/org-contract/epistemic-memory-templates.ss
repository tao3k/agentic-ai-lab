;;; -*- Gerbil -*-
;;; SPDX-FileCopyrightText: 2026 tao3k team and Contributors
;;; SPDX-License-Identifier: Apache-2.0 AND LGPL-2.1-or-later

;;; Declarative Multi-File POO Base Context + Epistemic Memory Org Templates &
;;; Runtime Model-Evolution Composer (`modules/ai-agentic-context/org-contract/epistemic-memory-templates.ss`).
;;;
;;; Single-Source-of-Truth (SSOT) `.org` Architecture (`Theorem 152b`):
;;;   - ZERO duplicated `(string-append ...)` `.org` templates in Scheme!
;;;   - Every base-context and epistemic-memory template is maintained SOLELY in
;;;     its canonical `.org` file under `org-contract/templates/` and loaded
;;;     through the confined symlink-rejecting file reader (`workspace-runtime.ss`).
;;;   - Multi-File POO Diamond DAG (`v1` schema, ZERO `eval`):
;;;       `base-context/contract` (policy: universal physical boundaries)
;;;         ├──> `base-context/root` (document: shared Stratum-0 Anchor, Agenda, tags, columns)
;;;         └──> `epistemic-memory/contract` (policy: POO extension + Open-Ontology)
;;;                ├──> `epistemic-memory/temporal`  (Stratum-1: AGM Tombstones + Agenda)
;;;                ├──> `epistemic-memory/relations` (Stratum-1: #+BEGIN_SRC gql slot)
;;;                └──> `epistemic-memory/evolution` (Stratum-1: custom syntax / :org-contract)
;;;                         └──> `epistemic-memory/entry` -> <Model-Authored Runtime Child Layers!>

(import (only-in :clan/poo/object .def .ref)
        (only-in :std/error exception->string)
        (only-in :std/string/misc string-trim)
        "paths.ss"
        "layers.ss"
        "workspace-runtime.ss"
        "../funs-org-repair.ss")

(export
  EpistemicMemoryTemplateCatalog.
  epistemic-memory-templates-root
  reload-epistemic-memory-templates!
  base-context-contract-org
  base-context-root-org
  epistemic-memory-base-contract-org
  epistemic-memory-temporal-org
  epistemic-memory-ontology-org
  epistemic-memory-relations-org
  epistemic-memory-evolution-org
  epistemic-memory-entry-org
  epistemic-memory-aria-trajectory-ast-contract-org
  epistemic-memory-seed-template-org
  epistemic-memory-ingest-template-org
  epistemic-memory-gate-template-org
  epistemic-memory-unfold-template-org
  epistemic-memory-reader-template-org
  make-epistemic-memory-base-layers
  make-epistemic-memory-diamond-dag-layers
  extend-epistemic-memory-template-layer)

(declare (block) (standard-bindings) (extended-bindings))

;; ============================================================================
;; 1. Confined `.org` Single-Source-of-Truth Loader (ZERO Inline Org Strings!)
;; ============================================================================

(def *org-template-cache* (make-hash-table))

(def +template-marker-rel+ "base-context/base-context.org")

(def (%has-template-dir? (dir : :t)) => :boolean
  (and (string? dir)
       (fx> (string-length dir) 0)
       (file-exists? (string-append dir "/" +template-marker-rel+))))

(def (%candidate-template-roots) => :list
  (let* ((env1 (getenv "AGENTIC_AI_LAB_ORG_TEMPLATES_ROOT" #f))
         (env2 (getenv "KONTINUUM_ORG_TEMPLATES_ROOT" #f))
         (env3 (getenv "AGENTIC_AI_LAB_ROOT" #f))
         (lp   (getenv "GERBIL_LOADPATH" ""))
         (lp-dirs
          (let build ((ps (if (and (string? lp) (fx> (string-length lp) 0))
                            (string-split lp #\:)
                            '()))
                      (acc '()))
            (if (null? ps)
              (reverse acc)
              (let ((d (string-trim (car ps))))
                (build (cdr ps)
                       (if (fx> (string-length d) 0)
                         (cons (string-append d "/tao3k/agentic-ai-lab/modules/ai-agentic-context/org-contract/templates")
                               acc)
                         acc))))))
         (cwd  (with-catch (lambda (_e) ".") (lambda () (current-directory))))
         (home (getenv "HOME" "")))
    (append
      (if (string? env1) (list env1) '())
      (if (string? env2) (list env2) '())
      (if (string? env3)
        (list (string-append env3 "/modules/ai-agentic-context/org-contract/templates"))
        '())
      lp-dirs
      (list
        (string-append cwd "/modules/ai-agentic-context/org-contract/templates")
        (string-append cwd "/../agentic-ai-lab/modules/ai-agentic-context/org-contract/templates")
        (string-append home "/ghq/github.com/tao3k/agentic-ai-lab/modules/ai-agentic-context/org-contract/templates")))))

;;; Resolves the canonical `.org` templates directory root on disk (`Theorem 152b`).
(def (epistemic-memory-templates-root) => :string
  (:- (let lp ((cs (%candidate-template-roots)))
        (cond
          ((null? cs)
           (error "Unable to locate canonical .org templates directory (set AGENTIC_AI_LAB_ORG_TEMPLATES_ROOT)"
                  +template-marker-rel+))
          ((%has-template-dir? (car cs))
           (path-normalize (car cs)))
          (else (lp (cdr cs)))))
      :string))

;;; Clears the in-memory `.org` template cache so edits or model-evolved `.org`
;;; files on disk are re-read cleanly on next access.
(def (reload-epistemic-memory-templates!)
  (set! *org-template-cache* (make-hash-table))
  (void))

;;; Reads a single confined `.org` template from `epistemic-memory-templates-root`
;;; via `make-confined-org-file-reader` (path-confined, symlink-rejecting, bounded).
(def (%load-ssot-org-template (rel-path : :string)) => :string
  (let* ((root (epistemic-memory-templates-root))
         (ckey (string-append root "|" rel-path))
         (hit  (hash-ref *org-template-cache* ckey #f)))
    (if (string? hit)
      hit
      (let* ((reader (make-confined-org-file-reader root))
             (txt    (:- (reader rel-path) :string)))
        (hash-put! *org-template-cache* ckey txt)
        txt))))

(def (base-context-contract-org) => :string
  (%load-ssot-org-template "base-context/base-context-contract.org"))

(def (base-context-root-org) => :string
  (%load-ssot-org-template "base-context/base-context.org"))

(def (epistemic-memory-base-contract-org) => :string
  (%load-ssot-org-template "epistemic-memory/memory-contract.org"))

(def (epistemic-memory-temporal-org) => :string
  (%load-ssot-org-template "epistemic-memory/memory-temporal.org"))

(def (epistemic-memory-ontology-org) => :string
  (%load-ssot-org-template "epistemic-memory/memory-ontology.org"))

(def (epistemic-memory-relations-org) => :string
  (%load-ssot-org-template "epistemic-memory/memory-relations.org"))

(def (epistemic-memory-evolution-org) => :string
  (%load-ssot-org-template "epistemic-memory/memory-evolution.org"))

(def (epistemic-memory-entry-org) => :string
  (%load-ssot-org-template "epistemic-memory/memory-template.org"))

(def (epistemic-memory-aria-trajectory-ast-contract-org) => :string
  (%load-ssot-org-template "epistemic-memory/aria-trajectory-ast-contract.org"))

(def (epistemic-memory-seed-template-org) => :string
  (base-context-root-org))

(def (epistemic-memory-ingest-template-org) => :string
  (%load-ssot-org-template "epistemic-memory/memory-ingest-template.org"))

(def (epistemic-memory-gate-template-org) => :string
  (%load-ssot-org-template "epistemic-memory/memory-gate-template.org"))

(def (epistemic-memory-unfold-template-org) => :string
  (%load-ssot-org-template "epistemic-memory/memory-unfold-template.org"))

(def (epistemic-memory-reader-template-org) => :string
  (%load-ssot-org-template "epistemic-memory/memory-reader-contract.org"))

;; ============================================================================
;; 2. POO Catalog & Multi-File Diamond DAG Composer
;; ============================================================================

(.def EpistemicMemoryTemplateCatalog.
  catalog-id:                  'epistemic-memory-multi-file-poo-catalog
  base-contract-id:            "contract.base-context.v1"
  base-context-contract-id:    "context.base.v1"
  memory-contract-id:          "contract.epistemic-memory.v1"
  memory-seed-contract-id:     "context.epistemic.memory.v1"
  memory-ingest-contract-id:   "context.epistemic.memory.ingest.v1"
  org-file-ssot?:              #t
  zero-inline-org-templates?:  #t
  multi-file-diamond-dag?:     #t
  org-agenda-temporal-native?: #t
  ascent-dusa-ontology-native?: #t
  iso-gql-placeholder-native?: #t
  model-extensible?:           #t
  hard-vs-soft-contracts?:     #t
  zero-domain-hardcoding?:     #t
  templates-root:              epistemic-memory-templates-root
  reload-templates!:           reload-epistemic-memory-templates!
  base-contract-org:           base-context-contract-org
  base-root-org:               base-context-root-org
  memory-contract-org:         epistemic-memory-base-contract-org
  memory-temporal-org:         epistemic-memory-temporal-org
  memory-ontology-org:         epistemic-memory-ontology-org
  memory-relations-org:        epistemic-memory-relations-org
  memory-evolution-org:        epistemic-memory-evolution-org
  memory-entry-org:            epistemic-memory-entry-org
  aria-trajectory-ast-contract-org: epistemic-memory-aria-trajectory-ast-contract-org
  seed-template-org:           epistemic-memory-seed-template-org
  ingest-template-org:         epistemic-memory-ingest-template-org
  gate-template-org:           epistemic-memory-gate-template-org
  unfold-template-org:         epistemic-memory-unfold-template-org
  reader-template-org:         epistemic-memory-reader-template-org)

;;; Builds the multi-file POO diamond DAG composing Base Context (Stratum-0 Anchor)
;;; and Epistemic Memory Extension strictly from on-disk `.org` SSOT files.
;;; Returns `(values entry-layer source-alist)`.
(def (make-epistemic-memory-diamond-dag-layers
       temporal-org:  (temp-org : :t := #f)
       ontology-org:  (ont-org  : :t := #f)
       relations-org: (rel-org  : :t := #f)
       evolution-org: (evo-org  : :t := #f))
  (let* ((bc-pol-txt (base-context-contract-org))
         (bc-doc-txt (base-context-root-org))
         (em-pol-txt (epistemic-memory-base-contract-org))
         (em-ent-txt (epistemic-memory-entry-org))
         (t-txt (if (string? temp-org) temp-org (epistemic-memory-temporal-org)))
         (o-txt (if (string? ont-org)  ont-org  (epistemic-memory-ontology-org)))
         (r-txt (if (string? rel-org)  rel-org  (epistemic-memory-relations-org)))
         (e-txt (if (string? evo-org)  evo-org  (epistemic-memory-evolution-org)))
         (base-pol (make-org-context-layer
                     "base-context/contract"
                     role: 'policy
                     source-path: "base-context/base-context-contract.org"
                     source-text: bc-pol-txt))
         (base-doc (make-org-context-layer
                     "base-context/root"
                     role: 'document
                     source-path: "base-context/base-context.org"
                     source-text: bc-doc-txt
                     extends: (list base-pol)))
         (mem-pol  (extend-org-context-layer
                     base-pol "epistemic-memory/contract"
                     role: 'policy
                     source-path: "epistemic-memory/memory-contract.org"
                     source-text: em-pol-txt))
         (mem-temp (extend-org-context-layer
                     base-doc "epistemic-memory/temporal"
                     role: 'document
                     source-path: "epistemic-memory/memory-temporal.org"
                     source-text: t-txt
                     extra-extends: (list mem-pol)))
         (mem-ont  (extend-org-context-layer
                     base-doc "epistemic-memory/ontology"
                     role: 'document
                     source-path: "epistemic-memory/memory-ontology.org"
                     source-text: o-txt
                     extra-extends: (list mem-pol)))
         (mem-rels (extend-org-context-layer
                     base-doc "epistemic-memory/relations"
                     role: 'document
                     source-path: "epistemic-memory/memory-relations.org"
                     source-text: r-txt
                     extra-extends: (list mem-pol)))
         (mem-evo  (extend-org-context-layer
                     base-doc "epistemic-memory/evolution"
                     role: 'document
                     source-path: "epistemic-memory/memory-evolution.org"
                     source-text: e-txt
                     extra-extends: (list mem-pol)))
         (entry    (extend-org-context-layer
                     mem-temp "epistemic-memory/entry"
                     role: 'document
                     source-path: "epistemic-memory/memory-template.org"
                     source-text: em-ent-txt
                     extra-extends: (list mem-ont mem-rels mem-evo)))
         (src-alist (list (cons "base-context/base-context-contract.org" bc-pol-txt)
                          (cons "base-context/base-context.org"          bc-doc-txt)
                          (cons "epistemic-memory/memory-contract.org"   em-pol-txt)
                          (cons "epistemic-memory/memory-temporal.org"   t-txt)
                          (cons "epistemic-memory/memory-ontology.org"   o-txt)
                          (cons "epistemic-memory/memory-relations.org"  r-txt)
                          (cons "epistemic-memory/memory-evolution.org"  e-txt)
                          (cons "epistemic-memory/memory-template.org"   em-ent-txt))))
    (values entry src-alist)))

(def (make-epistemic-memory-base-layers
       template-kind: (kind : :symbol := 'memory)
       custom-seed-org: (custom-seed : :t := #f)
       custom-contract-org: (custom-contract : :t := #f))
  (let* ((base-pol (make-org-context-layer
                     "base-context/contract"
                     role: 'policy
                     source-path: "base-context/base-context-contract.org"
                     source-text: (base-context-contract-org)))
         (pol-layer (extend-org-context-layer
                      base-pol
                      "epistemic-memory/contract"
                      role: 'policy
                      source-path: "epistemic-memory/memory-contract.org"
                      source-text: (if (string? custom-contract)
                                     custom-contract
                                     (epistemic-memory-base-contract-org))))
         (doc-org (cond
                    ((string? custom-seed) custom-seed)
                    ((eq? kind 'ingest) (epistemic-memory-ingest-template-org))
                    ((eq? kind 'gate)   (epistemic-memory-gate-template-org))
                    ((eq? kind 'unfold) (epistemic-memory-unfold-template-org))
                    (else (base-context-root-org))))
         (doc-layer (make-org-context-layer
                      (cond ((eq? kind 'ingest) "epistemic-memory/memory-ingest-template")
                            ((eq? kind 'gate)   "epistemic-memory/memory-gate-template")
                            ((eq? kind 'unfold) "epistemic-memory/memory-unfold-template")
                            (else "base-context/root"))
                      role: 'document
                      source-path: (cond ((eq? kind 'ingest) "epistemic-memory/memory-ingest-template.org")
                                         ((eq? kind 'gate)   "epistemic-memory/memory-gate-template.org")
                                         ((eq? kind 'unfold) "epistemic-memory/memory-unfold-template.org")
                                         (else "base-context/base-context.org"))
                      source-text: doc-org
                      extends: (list pol-layer))))
    (values pol-layer doc-layer)))

;;; Runtime Model-Evolution Entrypoint over the Multi-File Diamond DAG:
;;; Allows the model to author a child `.org` template (with custom `#+TODO:`,
;;; `#+TAGS:`, `SCHEDULED:`/`DEADLINE:`/`CLOSED:`, `:LOGBOOK:`, `#+BEGIN_SRC gql`,
;;; `#+BEGIN_SRC scheme :dialect gerbil :dsl ascent`) and optional child `:org-contract` policy extending the
;;; full `base-context -> epistemic-memory` diamond DAG.
(def (extend-epistemic-memory-template-layer
       (child-layer-id : :string)
       (child-org-text : :string)
       template-kind:      (kind : :symbol := 'memory)
       child-contract-org: (child-pol-org : :t := #f)
       child-contract-id:  (child-pol-id : :string := "model-ext/child-contract")
       auto-repair?:       (repair? : :boolean := #t))
  (let-values (((parent-entry base-sources)
                (if (or (eq? kind 'ingest) (eq? kind 'gate) (eq? kind 'unfold))
                  (let-values (((pol doc) (make-epistemic-memory-base-layers template-kind: kind)))
                    (values doc
                            (list (cons "base-context/base-context-contract.org" (base-context-contract-org))
                                  (cons (.ref pol 'source-path) (.ref pol 'source-text))
                                  (cons (.ref doc 'source-path) (.ref doc 'source-text)))))
                  (make-epistemic-memory-diamond-dag-layers))))
    (let* ((repaired-doc
             (if repair?
               (let ((r (agentic-ai-lab-ai-agentic-context-ast-auto-repair child-org-text)))
                 (if (and r (string? (.ref r 'repairedOrg))) (.ref r 'repairedOrg) child-org-text))
               child-org-text))
           (repaired-pol
             (and (string? child-pol-org)
                  (fx> (string-length (string-trim child-pol-org)) 0)
                  (if repair?
                    (let ((r (agentic-ai-lab-ai-agentic-context-ast-auto-repair child-pol-org)))
                      (if (and r (string? (.ref r 'repairedOrg))) (.ref r 'repairedOrg) child-pol-org))
                    child-pol-org)))
           (extra-pol
             (if (string? repaired-pol)
               (list (make-org-context-layer
                       child-pol-id
                       role: 'policy
                       source-path: (string-append child-pol-id ".org")
                       source-text: repaired-pol))
               '()))
           (child-layer (extend-org-context-layer
                          parent-entry
                          child-layer-id
                          role: 'document
                          source-path: (string-append child-layer-id ".org")
                          source-text: repaired-doc
                          extra-extends: extra-pol))
           (src-alist
             (append base-sources
                     (list (cons (.ref child-layer 'source-path) repaired-doc))
                     (if (string? repaired-pol)
                       (list (cons (string-append child-pol-id ".org") repaired-pol))
                       '())))
           (resolver (make-memory-org-source-resolver src-alist)))
      (with-catch
        (lambda (e)
          (values #f #f repaired-doc '() (exception->string e)))
        (lambda ()
          (let* ((g (resolve-org-context-layers child-layer resolver))
                 (ok? (.ref g 'contracts-passed?))
                 (advs (.ref g 'contract-advisories)))
            (values ok? g repaired-doc advs (if ok? #f "child-contract-rejected"))))))))
