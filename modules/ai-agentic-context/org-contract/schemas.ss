;;; -*- Gerbil -*-
;;; SPDX-FileCopyrightText: 2026 tao3k team and Contributors
;;; SPDX-License-Identifier: Apache-2.0 AND LGPL-2.1-or-later
;;; Extensible POO Org Contract schema prototypes and catalog dispatch.
(import (only-in :clan/poo/object .o .ref .slot? .alist/sort object?)
        (only-in :clan/poo/mop .defgeneric)
        (only-in :std/list/list find)
        (only-in :std/string/misc string-trim)
        (only-in :tao3k/agentic-ai-lab/modules/ai-agentic-context/types
                 agentic-ai-lab-ai-agentic-context-trust-role?)
        (only-in :tao3k/agentic-ai-lab/modules/ai-agentic-context/funs-org-properties
                 agentic-ai-lab-ai-agentic-context-org-property-key?))
(export org-contract-schema-admit!
        OrgContractSchema.
        ConsumerOrgContractSchema.
        SessionSeedOrgContractSchema.
        TopologyOrgContractSchema.
        GovernedWorkOrgContractSchema.
        GovernedTaskOrgContractSchema.
        CrossRepoTopologyOrgContractSchema.
        EvidenceSourceOrgContractSchema.
        GitopsWorktreeOrgContractSchema.
        WorktrunkWorktreeOrgContractSchema.
        DesignOrgContractSchema.
        ReferenceOrgContractSchema.
        GovernedRulesOrgContractSchema.
        BaseContextOrgContractSchema.
        EpistemicMemoryOrgContractSchema.
        EpistemicMemoryIngestOrgContractSchema.
        DefaultOrgContractCatalog
        resolve-org-contract-schema
        admit-org-contract-properties!)

(.defgeneric (org-contract-schema-admit! schema at-root section-drawers)
  slot: .admit-properties)

(def (text? v) => :boolean (if (and (string? v) (< 0 (string-length v) 257)) #t #f))

(def (sha256-session-id? text) => :boolean
  (if (and (text? text)
           (= (string-length text) 71)
           (string=? (substring text 0 7) "sha256:")
           (andmap (lambda (ch) (or (char<=? #\0 ch #\9) (char<=? #\a ch #\f)))
                   (string->list (substring text 7 71))))
    #t
    #f))

(def (drawer-value props key)
  (using ((props : :list) (key : :string))
    (let (p (find (cut agentic-ai-lab-ai-agentic-context-org-property-key? <> key) props))
    (and p (.ref p 'value)))))

(def (section-drawers props)
  (using (props : :list)
    (let ((buckets (make-hash-table))
          (order '()))
      (for-each
       (lambda (p)
         (when (eq? (.ref p 'container-kind) 'OrgSection)
           (let* ((k (cons (.ref p 'container-start) (.ref p 'container-end)))
                  (cur (hash-get buckets k)))
             (if cur
               (hash-put! buckets k (cons p cur))
               (begin
                 (hash-put! buckets k (list p))
                 (set! order (cons k order)))))))
       props)
      (map (lambda (k) (reverse (hash-get buckets k)))
           (reverse order)))))

(def (admit-root-groups! schema-identity required-groups at-root)
  (using ((schema-identity : :string) (required-groups : :list) (at-root : :procedure))
    (for-each
   (lambda (keys)
     (unless (find (lambda (k) (text? (at-root k))) keys)
       (error "Org Contract missing required root property" schema-identity keys)))
   required-groups)))

(def OrgContractSchema.
  (let ((kind 'context.org-contract-schema.v1)
        (family "context.org")
        (revision "1")
        (required-root-any '()))
    (.o kind family revision
        identity: (string-append family ".v" revision)
        required-root-any
        .admit-properties:
        (lambda (at-root _sections)
          (admit-root-groups! identity required-root-any at-root)
          #t))))

(def ConsumerOrgContractSchema.
  (let ((family "context.consumer"))
    (.o (:: @ OrgContractSchema. identity required-root-any)
        family
        .admit-properties:
        (lambda (at-root _sections)
          (admit-root-groups! identity required-root-any at-root)
          (unless (sha256-session-id? (at-root "SESSION_ID"))
            (error "Consumer Org Contract requires its owner-derived Session ID"))
          #t))))

(def SessionSeedOrgContractSchema.
  (let ((family "context.session.seed")
        (required-root-any '(("PROJECT_ID" "GITOPS_PROJECT"))))
    (.o (:: @ OrgContractSchema. identity)
        family required-root-any)))

(def TopologyOrgContractSchema.
  (let ((family "context.gitops.topology")
        (required-root-any '(("PROJECT_ID" "GITOPS_PROJECT"))))
    (.o (:: @ OrgContractSchema. identity)
        family required-root-any
        .admit-properties:
        (lambda (at-root sections)
          (admit-root-groups! identity required-root-any at-root)
          (for-each
           (lambda (sec)
             (when (drawer-value sec "ARCH_COMPONENT")
               (unless (and (text? (drawer-value sec "ID"))
                            (text? (drawer-value sec "ENTRY_SOURCE")))
                 (error "Topology component headline requires local ID and ENTRY_SOURCE"))))
           sections)
          #t))))

(def GovernedWorkOrgContractSchema.
  (let ((family "context.governance.work")
        (required-root-any '(("PROJECT_ID" "GITOPS_PROJECT"))))
    (.o (:: @ OrgContractSchema. identity)
        family required-root-any
        .admit-properties:
        (lambda (at-root sections)
          (admit-root-groups! identity required-root-any at-root)
          (for-each
           (lambda (sec)
             (when (or (drawer-value sec "AGENT_ID")
                       (drawer-value sec "REVIEWER_AGENT_ID"))
               (unless (and (text? (drawer-value sec "ID"))
                            (text? (drawer-value sec "AGENT_ID"))
                            (text? (drawer-value sec "TASK_ID")))
                 (error "Governed Org section requires local ID, AGENT_ID, and TASK_ID"))))
           sections)
          #t))))

(def GovernedTaskOrgContractSchema.
  (let ((family "context.governance.task"))
    (.o (:: @ GovernedWorkOrgContractSchema.)
        family)))

(def CrossRepoTopologyOrgContractSchema.
  (let ((family "context.gitops.cross-repo")
        (required-root-any '(("PROJECT_ID" "GITOPS_PROJECT")
                             ("RELATES_PROJECT" "RELATED_PROJECT"))))
    (.o (:: @ TopologyOrgContractSchema.)
        family required-root-any)))

(def EvidenceSourceOrgContractSchema.
  (let ((family "context.evidence-source"))
    (.o (:: @ OrgContractSchema. identity required-root-any)
        family)))

(def GitopsWorktreeOrgContractSchema.
  (let ((family "context.gitops.worktree")
        (required-root-any '(("GITOPS_PROJECT")
                             ("GITOPS_WORKTREE")
                             ("GITOPS_SOURCE_CUT"))))
    (.o (:: @ OrgContractSchema. identity)
        family required-root-any)))

(def WorktrunkWorktreeOrgContractSchema.
  (let ((family "context.gitops.worktree.worktrunk")
        (required-root-any '(("GITOPS_PROJECT")
                             ("GITOPS_WORKTREE")
                             ("GITOPS_SOURCE_CUT")
                             ("GITOPS_WORKTRUNK"))))
    (.o (:: @ GitopsWorktreeOrgContractSchema. identity)
        family required-root-any)))

(def DesignOrgContractSchema.
  (let ((family "context.design"))
    (.o (:: @ OrgContractSchema. identity required-root-any)
        family)))

(def ReferenceOrgContractSchema.
  (let ((family "context.reference"))
    (.o (:: @ OrgContractSchema. identity required-root-any)
        family)))

(def (valid-trust-role-text? val) => :boolean
  (if (and (text? val)
           (agentic-ai-lab-ai-agentic-context-trust-role?
            (string->symbol (string-downcase (string-trim val)))))
    #t
    #f))

(def (valid-disclosure-floor-text? val) => :boolean
  (if (and (text? val)
           (member (string-upcase (string-trim val))
                   '("0" "1" "2" "3" "L0" "L1" "L2" "L3")))
    #t
    #f))

(def (valid-obligation-kind-text? val) => :boolean
  (if (and (text? val)
           (member (string-downcase (string-trim val))
                   '("gate" "obligation" "guidance" "hypothesis" "facet")))
    #t
    #f))

(def GovernedRulesOrgContractSchema.
  (let ((family "context.governance.rules")
        (required-root-any '(("PROJECT_ID" "GITOPS_PROJECT"))))
    (.o (:: @ OrgContractSchema. identity)
        (family) (required-root-any)
        .admit-properties:
        (lambda (at-root sections)
          (admit-root-groups! identity required-root-any at-root)
          (let ((root-trust (at-root "MIN_TRUST_ROLE")))
            (when root-trust
              (unless (valid-trust-role-text? root-trust)
                (error "Invalid root MIN_TRUST_ROLE in context.governance.rules.v1" root-trust))))
          (for-each
           (lambda (sec)
             (let ((ob-kind (drawer-value sec "OBLIGATION_KIND"))
                   (req-ev (drawer-value sec "REQUIRED_EVIDENCE"))
                   (min-role (drawer-value sec "MIN_TRUST_ROLE"))
                   (dfloor (drawer-value sec "DISCLOSURE_FLOOR"))
                   (signals (drawer-value sec "RULE_SIGNALS"))
                   (implies (drawer-value sec "RULE_IMPLIES"))
                   (facet (drawer-value sec "RULE_FACET")))
               (when (or ob-kind req-ev min-role dfloor signals implies facet)
                 (unless (text? (drawer-value sec "ID"))
                   (error "Governed rule/obligation Org section requires local ID")))
               (when ob-kind
                 (unless (valid-obligation-kind-text? ob-kind)
                   (error "Invalid OBLIGATION_KIND in context.governance.rules.v1" ob-kind)))
               (when min-role
                 (unless (valid-trust-role-text? min-role)
                   (error "Invalid MIN_TRUST_ROLE in context.governance.rules.v1" min-role)))
               (when dfloor
                 (unless (valid-disclosure-floor-text? dfloor)
                   (error "Invalid DISCLOSURE_FLOOR in context.governance.rules.v1" dfloor)))))
           sections)
          #t))))

(def BaseContextOrgContractSchema.
  (let ((family "context.base"))
    (.o (:: @ OrgContractSchema. identity required-root-any .admit-properties)
        family)))

(def EpistemicMemoryOrgContractSchema.
  (let ((family "context.epistemic.memory"))
    (.o (:: @ OrgContractSchema. identity required-root-any .admit-properties)
        family)))

(def EpistemicMemoryIngestOrgContractSchema.
  (let ((family "context.epistemic.memory.ingest"))
    (.o (:: @ OrgContractSchema. identity required-root-any .admit-properties)
        family)))

(def DefaultOrgContractCatalog
  (let ((org OrgContractSchema.)
        (consumer ConsumerOrgContractSchema.)
        (session-seed SessionSeedOrgContractSchema.)
        (topology TopologyOrgContractSchema.)
        (governed-work GovernedWorkOrgContractSchema.)
        (governed-task GovernedTaskOrgContractSchema.)
        (cross-repo CrossRepoTopologyOrgContractSchema.)
        (evidence-source EvidenceSourceOrgContractSchema.)
        (gitops-worktree GitopsWorktreeOrgContractSchema.)
        (worktrunk-worktree WorktrunkWorktreeOrgContractSchema.)
        (design DesignOrgContractSchema.)
        (reference ReferenceOrgContractSchema.)
        (governed-rules GovernedRulesOrgContractSchema.)
        (base-context BaseContextOrgContractSchema.)
        (epistemic-memory EpistemicMemoryOrgContractSchema.)
        (epistemic-memory-ingest EpistemicMemoryIngestOrgContractSchema.))
    (.o (org) (consumer) (session-seed) (topology) (governed-work) (governed-task)
        (cross-repo) (evidence-source) (gitops-worktree) (worktrunk-worktree)
        (design) (reference) (governed-rules)
        (base-context) (epistemic-memory) (epistemic-memory-ingest))))

(def (org-contract-schema? v) => :boolean
  (if (and (object? v) (.slot? v 'kind)
           (eq? (.ref v 'kind) 'context.org-contract-schema.v1)
           (text? (.ref v 'identity)))
    #t
    #f))

;;; Fail-closed catalog lookup: unregistered or misspelled CONTRACT_ID values
;;; are NEVER silently downgraded to the permissive base `OrgContractSchema.`.
(def (resolve-org-contract-schema
      (contract-identity :~ text?)
      (catalog :~ object? := DefaultOrgContractCatalog))
  (let (entry (find (lambda (kv)
                      (let (schema (cdr kv))
                        (and (org-contract-schema? schema)
                             (equal? (.ref schema 'identity) contract-identity))))
                    (.alist/sort catalog)))
    (if entry
      (cdr entry)
      (error "Unregistered Org Contract schema identity" contract-identity))))

(def (admit-org-contract-properties!
      (contract-identity :~ text?)
      (at-root : :procedure)
      (props :~ list?)
      (catalog :~ object? := DefaultOrgContractCatalog))
  (org-contract-schema-admit!
   (resolve-org-contract-schema contract-identity catalog)
   at-root
   (section-drawers props)))
