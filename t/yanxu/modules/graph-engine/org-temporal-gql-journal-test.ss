;;; -*- Gerbil -*-
;;; SPDX-FileCopyrightText: 2026 tao3k team and Contributors
;;; SPDX-License-Identifier: Apache-2.0 AND LGPL-2.1-or-later

;;; Stage 14 & Stage 15 Scheme Verification Suite:
;;; Clean Org-First Convergence inside `graph-engine`, Soft/Hard Org Contract,
;;; Externalized SQLite WAL Journal Ledger, Native ISO GQL, Structural Impact
;;; Closure, Durable Bitemporal Mutation Log + Auto-Recovery Re-Sealing, and
;;; Real `:gerbil-ascent/temporal/lens` Time-Travel Replay
;;; (`t/yanxu/modules/graph-engine/org-temporal-gql-journal-test.ss`).

(import :std/test
        (only-in :std/encoding/json
                 json->string
                 string->json
                 make-JSONReadOptions
                 current-json-read-options)
        (only-in :std/misc/ports read-file-string)
        (only-in :std/string/misc string-contains)
        (only-in :tao3k/yuanxu/observability/testing-case yuanxu-test-case)
        (only-in :tao3k/agentic-ai-lab/modules/graph-engine/features/sqlite-turso/org-workspace-host
                 make-org-workspace-session-cache
                 org-workspace-host-handle-json-request))

(export graph-engine-org-temporal-gql-journal-test)

(def (parse-json-hash (json-str : :string))
  (parameterize ((current-json-read-options (make-JSONReadOptions object-as-hash: #t)))
    (string->json json-str)))

(def (write-text-file! path content)
  (call-with-output-file path (lambda (p) (display content p))))

(def (ensure-dir! path)
  (unless (file-exists? path)
    (create-directory* path)))

(def (delete-tree! path)
  (when (file-exists? path #f)
    (let ((kind (file-info-type (file-info path #f))))
      (if (eq? kind 'directory)
        (begin
          (for-each (lambda (name) (delete-tree! (path-expand name path)))
                    (directory-files path))
          (delete-directory path))
        (delete-file path)))))

(def real-clean-delivery-root
  (path-expand "modules/ai-agentic-context/org-contract/templates/clean-delivery"
               (current-directory)))

(def real-governance-rules-root
  (path-expand "modules/ai-agentic-context/org-contract/templates/governance-rules"
               (current-directory)))

(def (copy-clean-workspace! tag)
  (let ((dir (string-append "/tmp/agentic-ai-lab-clean-" tag "-"
                            (number->string (inexact->exact (floor (time->seconds (current-time))))))))
    (delete-tree! dir)
    (ensure-dir! dir)
    (for-each
     (lambda (fname)
       (write-text-file! (path-expand fname dir)
                         (read-file-string (path-expand fname real-clean-delivery-root))))
     '("template-contract.org" "delivery.org" "delivery.layer.json"))
    dir))

(def (copy-multi-workspace! tag)
  (let ((dir (string-append "/tmp/agentic-ai-lab-multi-" tag "-"
                            (number->string (inexact->exact (floor (time->seconds (current-time))))))))
    (delete-tree! dir)
    (ensure-dir! (path-expand "contracts" dir))
    (ensure-dir! (path-expand "work" dir))
    (for-each
     (lambda (rel)
       (write-text-file!
        (path-expand rel dir)
        (read-file-string (path-expand rel real-governance-rules-root))))
     '("contracts/engineering-delivery-contract.org"
       "phased-engineering-governance.org"
       "work/phased-stage-delivery.org"
       "work/phased-stage-delivery.layer.json"))
    dir))

(def graph-engine-org-temporal-gql-journal-test
  (test-suite "Stages 14 & 15: Clean Org-First Convergence, Durable Bitemporal Log & Temporal Lens Replay"

    (yuanxu-test-case "1. Stage 14 Clean Org-First Convergence: Soft/Hard Org Contract, External SQLite Journal Ledger, Native GQL & Bitemporal Cone"
      (let* ((ws (copy-clean-workspace! "s14"))
             (ws-multi (copy-multi-workspace! "s14-multi-journal"))
             (db (path-expand "s14-clean.sqlite" ws))
             (db-multi (path-expand "s14-multi.sqlite" ws-multi))
             (cache (make-org-workspace-session-cache))
             (rpc (lambda (req-tbl)
                    (let-values (((stop? raw)
                                  (org-workspace-host-handle-json-request
                                   (json->string req-tbl)
                                   session-cache: cache)))
                      (values stop? (parse-json-hash raw))))))
        (dynamic-wind
          void
          (lambda ()
            ;; 1a. Clean Natural-Language Org (`delivery.org`): zero boilerplate + soft warning advisory!
            (let-values (((_s0 f0)
                          (rpc (list->hash-table
                                (list (cons "id" "s14-i0") (cons "command" "inspect")
                                      (cons "workspace_root" ws) (cons "entry_path" "delivery.org")
                                      (cons "ledger_mode" "journal")
                                      (cons "valid_time" 1796200000)
                                      (cons "knowledge_time" 1796200000))))))
              (check (hash-ref f0 "ok") => #t)
              (let* ((r0 (hash-ref f0 "result"))
                     (advs (hash-ref r0 "contract-advisories"))
                     (act0 (hash-ref r0 "actionable-obligations")))
                ;; Soft warning Org Contract surfaces guidance WITHOUT blocking admission!
                (check (length advs) => 1)
                (check (hash-ref (car advs) "assertion_id") => "clean-delivery.advise-notes-section")
                (check (hash-ref (car advs) "severity") => "warning")
                ;; Clean `* TODO` + `:AFTER: Root Audit` + `:tool:`/`:human:` tags compiled automatically!
                (check (hash-ref r0 "active-frontier-obligation-ids") => '("root-audit"))
                (check (length act0) => 1)
                (check (hash-ref (car act0) "obligation_id") => "root-audit")
                (check (hash-ref (car act0) "required_evidence_ids") => '("ev:complete:root-audit"))
                (check (hash-ref (car act0) "min_trust_role") => "observed-fact")
                ;; Future `SCHEDULED:` headline classified as temporally deferred!
                (check (hash-ref r0 "temporally-deferred-ids") => '("future-release"))
                (check (hash-ref r0 "temporally-overdue-ids") => '())))

            ;; 1b. Native ISO GQL `gql-query` over clean Org headlines, `:AFTER:` DEPENDS_ON edges & checklists!
            (let-values (((_sg1 fg1)
                          (rpc (list->hash-table
                                (list (cons "id" "s14-gql1") (cons "command" "gql-query")
                                      (cons "workspace_root" ws) (cons "entry_path" "delivery.org")
                                      (cons "element_kind" "headline")
                                      (cons "where_field" "tags")
                                      (cons "where_op" "contains")
                                      (cons "where_value" ":human:")))))
                         ((_sg2 fg2)
                          (rpc (list->hash-table
                                (list (cons "id" "s14-gql2") (cons "command" "gql-query")
                                      (cons "workspace_root" ws) (cons "entry_path" "delivery.org")
                                      (cons "element_kind" "headline")
                                      (cons "relation" "depends-on")))))
                         ((_sg3 fg3)
                          (rpc (list->hash-table
                                (list (cons "id" "s14-gql3") (cons "command" "gql-query")
                                      (cons "workspace_root" ws) (cons "entry_path" "delivery.org")
                                      (cons "element_kind" "item")
                                      (cons "relation" "child-of-headline"))))))
              (check (hash-ref fg1 "ok") => #t)
              (let ((rg1 (hash-ref fg1 "result")))
                (check (and (string-contains (hash-ref rg1 "gql") "MATCH") #t) => #t)
                (check (hash-ref rg1 "row_count") => 1)
                (check (hash-ref (car (hash-ref rg1 "matched_nodes")) "property_id") => "human-push"))
              (check (hash-ref fg2 "ok") => #t)
              (let ((rg2 (hash-ref fg2 "result")))
                (check (and (string-contains (hash-ref rg2 "gql") "DEPENDS_ON") #t) => #t)
                (check (>= (hash-ref rg2 "row_count") 3) => #t))
              (check (hash-ref fg3 "ok") => #t)
              (check (hash-ref (hash-ref fg3 "result") "row_count") => 2))

            ;; 1c. Externalized SQLite WAL Journal Ledger (`ledger_mode="journal"`): ZERO machine hashes in `.org`!
            (let-values (((_sp fp)
                          (rpc (list->hash-table
                                (list (cons "id" "s14-p1") (cons "command" "project-and-commit")
                                      (cons "workspace_root" ws) (cons "entry_path" "delivery.org")
                                      (cons "journal_db" db)
                                      (cons "ledger_mode" "journal")
                                      (cons "valid_time" 1796200000)
                                      (cons "knowledge_time" 1796200000)
                                      (cons "evidence"
                                            (list (list->hash-table
                                                   '(("evidence_id" . "ev:complete:root-audit")
                                                     ("origin_tier" . "observed-fact"))))))))))
              (check (hash-ref fp "ok") => #t)
              (let ((rp (hash-ref fp "result"))
                    (disk-txt (read-file-string (path-expand "delivery.org" ws))))
                (check (hash-ref rp "ledger_mode") => "journal")
                (check (hash-ref rp "journal_attestations_persisted") => 1)
                (check (and (string-contains disk-txt "* DONE Root Audit") #t) => #t)
                ;; PURE HUMAN ORG INVARIANT: ZERO hashes or machine ledger sections in `.org`!
                (check (string-contains disk-txt ":DISCHARGE_RECEIPT:") => #f)
                (check (string-contains disk-txt ":FRONTIER_STATUS:") => #f)
                (check (string-contains disk-txt "sha256:") => #f)
                (check (string-contains disk-txt "ATTESTED_IMPORTED_DISCHARGES") => #f)))

            ;; Turn 2 inspect from SQLite WAL Journal with ZERO carried-over evidence!
            (let-values (((_s1 f1)
                          (rpc (list->hash-table
                                (list (cons "id" "s14-i1") (cons "command" "inspect")
                                      (cons "workspace_root" ws) (cons "entry_path" "delivery.org")
                                      (cons "journal_db" db)
                                      (cons "ledger_mode" "journal")
                                      (cons "valid_time" 1796200000)
                                      (cons "knowledge_time" 1796200000))))))
              (check (hash-ref f1 "ok") => #t)
              (let ((r1 (hash-ref f1 "result")))
                (check (hash-ref r1 "persisted-discharged-ids") => '("root-audit"))
                (check (hash-ref r1 "discharged-obligation-ids") => '("root-audit"))
                (check (hash-ref r1 "active-frontier-obligation-ids") => '("impl-verify"))))

            ;; Negative control: manual `* DONE` spoof on `human-push` without Journal attestation FAILS CLOSED!
            (let* ((dpath (path-expand "delivery.org" ws))
                   (clean-disk (read-file-string dpath))
                   (pos (string-contains clean-disk "* TODO Human Push Approval"))
                   (spoofed (string-append (substring clean-disk 0 pos)
                                           "* DONE Human Push Approval"
                                           (substring clean-disk (+ pos (string-length "* TODO Human Push Approval"))
                                                      (string-length clean-disk)))))
              (write-text-file! dpath spoofed)
              (let-values (((_ss fs)
                            (rpc (list->hash-table
                                  (list (cons "id" "s14-spoof") (cons "command" "inspect")
                                        (cons "workspace_root" ws) (cons "entry_path" "delivery.org")
                                        (cons "journal_db" db)
                                        (cons "ledger_mode" "journal"))))))
                (check (hash-ref fs "ok") => #t)
                (check (member "human-push" (hash-ref (hash-ref fs "result") "discharged-obligation-ids")) => #f))
              (write-text-file! dpath clean-disk))

            ;; 1d. Temporal Schedule Gate: overdue `DEADLINE` escalates to L3 while future `SCHEDULED` stays deferred L1!
            (let-values (((_sd fd)
                          (rpc (list->hash-table
                                (list (cons "id" "s14-overdue") (cons "command" "inspect")
                                      (cons "workspace_root" ws) (cons "entry_path" "delivery.org")
                                      (cons "journal_db" db)
                                      (cons "ledger_mode" "journal")
                                      (cons "valid_time" 1796300000)
                                      (cons "knowledge_time" 1796300000))))))
              (check (hash-ref fd "ok") => #t)
              (let ((rd (hash-ref fd "result")))
                (check (hash-ref rd "temporally-overdue-ids") => '("impl-verify"))
                (check (hash-ref rd "temporally-deferred-ids") => '("future-release"))
                (check (hash-ref rd "max-disclosure-depth") => 3)
                (check (and (string-contains (hash-ref rd "rendered-progressive-org") "SCHEDULED_DEFERRED:") #t) => #t)))

            ;; 1e. Bitemporal Causal-Cone Precision Re-Opening (clean vs dirty vs incomparable clock domain!)
            (let-values (((_sc fc)
                          (rpc (list->hash-table
                                (list (cons "id" "s14-cone-clean") (cons "command" "inspect")
                                      (cons "workspace_root" ws) (cons "entry_path" "delivery.org")
                                      (cons "journal_db" db)
                                      (cons "ledger_mode" "journal")
                                      (cons "valid_time" 1796200500)
                                      (cons "knowledge_time" 1796200500)
                                      (cons "bitemporal_mutations"
                                            (list (list->hash-table
                                                   '(("id" . "m-unrelated")
                                                     ("subject" . "unrelated-subsystem")
                                                     ("valid_time" . 1796200100)
                                                     ("knowledge_time" . 1796200100)))))))))
                         ((_sr fr)
                          (rpc (list->hash-table
                                (list (cons "id" "s14-cone-dirty") (cons "command" "inspect")
                                      (cons "workspace_root" ws) (cons "entry_path" "delivery.org")
                                      (cons "journal_db" db)
                                      (cons "ledger_mode" "journal")
                                      (cons "valid_time" 1796200500)
                                      (cons "knowledge_time" 1796200500)
                                      (cons "bitemporal_mutations"
                                            (list (list->hash-table
                                                   '(("id" . "m-late-audit-change")
                                                     ("subject" . "root-audit")
                                                     ("valid_time" . 1796199000)
                                                     ("knowledge_time" . 1796200500)))))))))
                         ((_si fi)
                          (rpc (list->hash-table
                                (list (cons "id" "s14-cone-incomp") (cons "command" "inspect")
                                      (cons "workspace_root" ws) (cons "entry_path" "delivery.org")
                                      (cons "journal_db" db)
                                      (cons "ledger_mode" "journal")
                                      (cons "valid_time" 1796200500)
                                      (cons "knowledge_time" 1796200500)
                                      (cons "bitemporal_mutations"
                                            (list (list->hash-table
                                                   '(("id" . "m-alien-clock")
                                                     ("subject" . "root-audit")
                                                     ("valid_time" . 10)
                                                     ("knowledge_time" . 10)
                                                     ("clock_domain" . "alien.clock.v1"))))))))))
              ;; Clean cone: unrelated mutation keeps `root-audit` collapsed & discharged!
              (check (hash-ref fc "ok") => #t)
              (let ((rc (hash-ref fc "result")))
                (check (hash-ref rc "bitemporal-invalidated-ids") => '())
                (check (hash-ref rc "persisted-discharged-ids") => '("root-audit")))
              ;; Dirty cone: late-arriving knowledge invalidates & reopens `root-audit` to L3!
              (check (hash-ref fr "ok") => #t)
              (let ((rr (hash-ref fr "result")))
                (check (hash-ref rr "bitemporal-invalidated-ids") => '("root-audit"))
                (check (hash-ref rr "persisted-discharged-ids") => '())
                (check (hash-ref rr "active-frontier-obligation-ids") => '("root-audit"))
                (check (hash-ref rr "max-disclosure-depth") => 3))
              ;; Incomparable clock domain: Fail-Closed marks cone dirty & reopens `root-audit`!
              (check (hash-ref fi "ok") => #t)
              (let ((ri (hash-ref fi "result")))
                (check (hash-ref ri "bitemporal-invalidated-ids") => '("root-audit"))
                (check (hash-ref (car (hash-ref ri "bitemporal-cone-receipts")) "incomparable_or_unknown") => #t)))

            ;; 1f. Multi-file imported gate in `ledger_mode="journal"`: ZERO edits to BOTH consumer & upstream `.org`!
            (let* ((entry-m "work/phased-stage-delivery.org")
                   (orig-entry-m (read-file-string (path-expand entry-m ws-multi)))
                   (orig-up-m (read-file-string (path-expand "phased-engineering-governance.org" ws-multi))))
              (let-values (((_sm fm)
                            (rpc (list->hash-table
                                  (list (cons "id" "s14-multi-p1") (cons "command" "project-and-commit")
                                        (cons "workspace_root" ws-multi) (cons "entry_path" entry-m)
                                        (cons "journal_db" db-multi)
                                        (cons "ledger_mode" "journal")
                                        (cons "valid_time" 1796200000)
                                        (cons "knowledge_time" 1796200000)
                                        (cons "evidence"
                                              (list (list->hash-table '(("evidence_id" . "ev:root-audit-receipt") ("origin_tier" . "observed-fact")))
                                                    (list->hash-table '(("evidence_id" . "ev:arch-leverage-review") ("origin_tier" . "observed-fact"))))))))))
                (check (hash-ref fm "ok") => #t)
                (check (hash-ref (hash-ref fm "result") "journal_attestations_persisted") => 1)
                ;; BOTH `.org` files stay 100% byte-for-byte untouched!
                (check (read-file-string (path-expand entry-m ws-multi)) => orig-entry-m)
                (check (read-file-string (path-expand "phased-engineering-governance.org" ws-multi)) => orig-up-m))
              ;; Next turn inspect loads imported attestation purely from SQLite WAL Journal!
              (let-values (((_sm2 fm2)
                            (rpc (list->hash-table
                                  (list (cons "id" "s14-multi-i2") (cons "command" "inspect")
                                        (cons "workspace_root" ws-multi) (cons "entry_path" entry-m)
                                        (cons "journal_db" db-multi)
                                        (cons "ledger_mode" "journal"))))))
                (check (hash-ref fm2 "ok") => #t)
                (check (hash-ref (hash-ref fm2 "result") "persisted-discharged-ids") => '("gate-root-audit")))))
          (lambda ()
            (delete-tree! ws)
            (delete-tree! ws-multi)))))

    (yuanxu-test-case "2. Stage 15 Structural Impact Closure, Durable WAL Bitemporal Log, Cold Reopen, Re-Seal Recovery & Real Temporal Lens Replay"
      (let* ((ws (copy-clean-workspace! "s15"))
             (db (path-expand "s15-clean.sqlite" ws))
             (cache (make-org-workspace-session-cache))
             (rpc (lambda (req-tbl)
                    (let-values (((stop? raw)
                                  (org-workspace-host-handle-json-request
                                   (json->string req-tbl)
                                   session-cache: cache)))
                      (values stop? (parse-json-hash raw))))))
        (dynamic-wind
          void
          (lambda ()
            ;; 2a. Structural impact closure (`structural-impact`) over `:AFTER:` DEPENDS_ON DAG + witness trajectories!
            (let-values (((_si fi)
                          (rpc (list->hash-table
                                (list (cons "id" "s15-imp") (cons "command" "structural-impact")
                                      (cons "workspace_root" ws) (cons "entry_path" "delivery.org")
                                      (cons "changed_ids" '("root-audit"))
                                      (cons "relations" '("DEPENDS_ON"))
                                      (cons "direction" "dependents"))))))
              (check (hash-ref fi "ok") => #t)
              (let* ((ri (hash-ref fi "result"))
                     (affected (hash-ref ri "affected_property_ids"))
                     (trajs (hash-ref ri "trajectories")))
                (check (hash-ref ri "status") => "snapshot-scoped-impact")
                (check (and (member "root-audit" affected) #t) => #t)
                (check (and (member "impl-verify" affected) #t) => #t)
                (check (and (member "human-push" affected) #t) => #t)
                (check (and (member "future-release" affected) #t) => #t)
                (check (>= (length trajs) 3) => #t)))

            ;; 2b. Turn 1 discharge `root-audit` at (vt=1796200000, kt=1796200000) in pure Journal mode.
            (let-values (((_sp1 fp1)
                          (rpc (list->hash-table
                                (list (cons "id" "s15-p1") (cons "command" "project-and-commit")
                                      (cons "workspace_root" ws) (cons "entry_path" "delivery.org")
                                      (cons "journal_db" db)
                                      (cons "ledger_mode" "journal")
                                      (cons "valid_time" 1796200000)
                                      (cons "knowledge_time" 1796200000)
                                      (cons "evidence"
                                            (list (list->hash-table
                                                   '(("evidence_id" . "ev:complete:root-audit")
                                                     ("origin_tier" . "observed-fact"))))))))))
              (check (hash-ref fp1 "ok") => #t)
              (check (hash-ref (hash-ref fp1 "result") "journal_attestations_persisted") => 1))

            ;; 2c. Durably record a late-arriving bitemporal mutation into SQLite WAL Journal (`record-mutation`)!
            (let-values (((_sm fm)
                          (rpc (list->hash-table
                                (list (cons "id" "s15-rm1") (cons "command" "record-mutation")
                                      (cons "workspace_root" ws) (cons "entry_path" "delivery.org")
                                      (cons "journal_db" db)
                                      (cons "mutation_id" "m-durable-late-audit")
                                      (cons "subject" "root-audit")
                                      (cons "valid_time" 1796199000)
                                      (cons "knowledge_time" 1796200500))))))
              (check (hash-ref fm "ok") => #t)
              (let ((rm (hash-ref fm "result")))
                (check (hash-ref rm "recorded") => #t)
                (check (hash-ref rm "changed") => #t)
                (check (hash-ref rm "total_mutations") => 1)
                (check (and (string-contains (hash-ref rm "causal_event_id") "ev:mutation:m-durable-late-audit") #t) => #t)))

            ;; 2d. Cold restart (fresh session cache, ZERO in-memory mutations, ZERO explicit query clocks):
            ;; durable WAL mutation automatically reopens `root-audit` to L3!
            (let ((cold-cache (make-org-workspace-session-cache)))
              (let-values (((_sc raw-cold)
                            (org-workspace-host-handle-json-request
                             (json->string
                              (list->hash-table
                               (list (cons "id" "s15-cold") (cons "command" "inspect")
                                     (cons "workspace_root" ws) (cons "entry_path" "delivery.org")
                                     (cons "journal_db" db)
                                     (cons "ledger_mode" "journal"))))
                             session-cache: cold-cache)))
                (let* ((fc (parse-json-hash raw-cold))
                       (rc (hash-ref fc "result")))
                  (check (hash-ref fc "ok") => #t)
                  (check (hash-ref rc "bitemporal-invalidated-ids") => '("root-audit"))
                  (check (hash-ref rc "persisted-discharged-ids") => '())
                  (check (hash-ref rc "active-frontier-obligation-ids") => '("root-audit"))
                  (check (hash-ref rc "max-disclosure-depth") => 3))))

            ;; 2e. Auto-Recovery Re-Sealing (Lean 4 Slice 74): re-commit `root-audit` at superseding
            ;; (vt'=1796201000, kt'=1796201000). `.org` already has `* DONE Root Audit`, so `.org` stays
            ;; 100% pure & untouched while Journal attestation re-seals cleanly!
            (let ((org-before-reseal (read-file-string (path-expand "delivery.org" ws))))
              (let-values (((_sr fr)
                            (rpc (list->hash-table
                                  (list (cons "id" "s15-reseal") (cons "command" "project-and-commit")
                                        (cons "workspace_root" ws) (cons "entry_path" "delivery.org")
                                        (cons "journal_db" db)
                                        (cons "ledger_mode" "journal")
                                        (cons "valid_time" 1796201000)
                                        (cons "knowledge_time" 1796201000)
                                        (cons "evidence"
                                              (list (list->hash-table
                                                     '(("evidence_id" . "ev:complete:root-audit")
                                                       ("origin_tier" . "observed-fact"))))))))))
                (check (hash-ref fr "ok") => #t)
                (let ((rr (hash-ref fr "result")))
                  (check (hash-ref rr "journal_attestations_persisted") => 1)
                  (check (hash-ref rr "reason") => "org-workspace-journal-attestations-committed"))
                ;; Pure human Org invariant holds across the ENTIRE discharge -> reopen -> re-seal cycle!
                (check (read-file-string (path-expand "delivery.org" ws)) => org-before-reseal)
                (check (string-contains org-before-reseal "sha256:") => #f)
                (check (string-contains org-before-reseal ":DISCHARGE_RECEIPT:") => #f)))

            ;; Cold inspect AFTER re-seal proves bitemporal cone is CLEAN again & frontier advances to `impl-verify`!
            (let ((cold-cache2 (make-org-workspace-session-cache)))
              (let-values (((_sc2 raw-cold2)
                            (org-workspace-host-handle-json-request
                             (json->string
                              (list->hash-table
                               (list (cons "id" "s15-cold-post-reseal") (cons "command" "inspect")
                                     (cons "workspace_root" ws) (cons "entry_path" "delivery.org")
                                     (cons "journal_db" db)
                                     (cons "ledger_mode" "journal"))))
                             session-cache: cold-cache2)))
                (let* ((fc2 (parse-json-hash raw-cold2))
                       (rc2 (hash-ref fc2 "result")))
                  (check (hash-ref fc2 "ok") => #t)
                  (check (hash-ref rc2 "bitemporal-invalidated-ids") => '())
                  (check (hash-ref rc2 "persisted-discharged-ids") => '("root-audit"))
                  (check (hash-ref rc2 "active-frontier-obligation-ids") => '("impl-verify")))))

            ;; Turn 3: Discharge downstream `impl-verify` at (vt=1796201500, kt=1796201500) to form a
            ;; true 2-hop transitive causal DAG: `ev0 -> ev2 -> ev3` AND `ev1 (retroactive mutation) -> ev2 -> ev3`!
            (let-values (((_sp3 fp3)
                          (rpc (list->hash-table
                                (list (cons "id" "s15-p3") (cons "command" "project-and-commit")
                                      (cons "workspace_root" ws) (cons "entry_path" "delivery.org")
                                      (cons "journal_db" db)
                                      (cons "ledger_mode" "journal")
                                      (cons "valid_time" 1796201500)
                                      (cons "knowledge_time" 1796201500)
                                      (cons "evidence"
                                            (list (list->hash-table
                                                   '(("evidence_id" . "ev:complete:impl-verify")
                                                     ("origin_tier" . "observed-fact"))))))))))
              (check (hash-ref fp3 "ok") => #t))

            ;; 2f. Real `:gerbil-ascent/temporal/lens` Time-Travel Replay (`temporal-replay`):
            ;; (i) Historical cut at `as_of_knowledge_time = 1796200200` (before mutation @ 1796200500,
            ;;     reseal @ 1796201000 & impl-verify @ 1796201500) returns `status = "partial"`
            ;;     with ZERO future knowledge leakage;
            ;; (ii) Full cut at `as_of_knowledge_time = 1796202000` returns `status = "complete"`,
            ;;      `verification = "valid"`, and 2-hop transitive causal reachability (`ev0 -> ev2`, `ev0 -> ev3`)!
            (let-values (((_st1 ft1)
                          (rpc (list->hash-table
                                (list (cons "id" "s15-replay-hist") (cons "command" "temporal-replay")
                                      (cons "workspace_root" ws) (cons "entry_path" "delivery.org")
                                      (cons "journal_db" db)
                                      (cons "start_valid_time" 1796190000)
                                      (cons "end_valid_time" 1796210000)
                                      (cons "as_of_knowledge_time" 1796200200)
                                      (cons "horizon" 16)
                                      (cons "closed" #t)))))
                         ((_st2 ft2)
                          (rpc (list->hash-table
                                (list (cons "id" "s15-replay-full") (cons "command" "temporal-replay")
                                      (cons "workspace_root" ws) (cons "entry_path" "delivery.org")
                                      (cons "journal_db" db)
                                      (cons "start_valid_time" 1796190000)
                                      (cons "end_valid_time" 1796210000)
                                      (cons "as_of_knowledge_time" 1796202000)
                                      (cons "horizon" 16)
                                      (cons "closed" #t))))))
              (check (hash-ref ft1 "ok") => #t)
              (let ((rt1 (hash-ref ft1 "result")))
                (check (hash-ref rt1 "status") => "partial")
                (check (hash-ref rt1 "event_count") => 4)
                ;; Historical view MUST NOT leak future mutation/reseal/downstream events (kt > 1796200200)!
                (check (length (hash-ref rt1 "reachable_rows")) => 0))
              (check (hash-ref ft2 "ok") => #t)
              (let* ((rt2 (hash-ref ft2 "result"))
                     (rows (hash-ref rt2 "reachable_rows")))
                (check (hash-ref rt2 "status") => "complete")
                (check (hash-ref rt2 "verification") => "valid")
                (check (hash-ref rt2 "cut_complete") => #t)
                (check (hash-ref rt2 "event_count") => 4)
                ;; Transitive 2-hop causal reachability from ev0 -> ev2 (reseal) and ev0 -> ev3 (impl-verify)!
                (check (length rows) => 2))))
          (lambda ()
            (delete-tree! ws)))))

    (yuanxu-test-case "3. Stage 16 Transitive 2-Hop Bitemporal Cascade, Root-Focused L3/L1 Disclosure, Counterfactual temporal-fork & Generation temporal-compare"
      (let* ((ws (copy-clean-workspace! "s16"))
             (db (path-expand "s16-clean.sqlite" ws))
             (cache (make-org-workspace-session-cache))
             (rpc (lambda (req-tbl)
                    (let-values (((stop? raw)
                                  (org-workspace-host-handle-json-request
                                   (json->string req-tbl)
                                   session-cache: cache)))
                      (values stop? (parse-json-hash raw))))))
        (dynamic-wind
          void
          (lambda ()
            ;; 3a. Discharge full 3-hop chain: root-audit -> impl-verify -> human-push (user-intent)
            (let-values (((_s1 f1)
                          (rpc (list->hash-table
                                (list (cons "id" "s16-p1") (cons "command" "project-and-commit")
                                      (cons "workspace_root" ws) (cons "entry_path" "delivery.org")
                                      (cons "journal_db" db) (cons "ledger_mode" "journal")
                                      (cons "valid_time" 1796200000) (cons "knowledge_time" 1796200000)
                                      (cons "evidence"
                                            (list (list->hash-table
                                                   '(("evidence_id" . "ev:complete:root-audit")
                                                     ("origin_tier" . "observed-fact")))))))))
                         ((_s2 f2)
                          (rpc (list->hash-table
                                (list (cons "id" "s16-p2") (cons "command" "project-and-commit")
                                      (cons "workspace_root" ws) (cons "entry_path" "delivery.org")
                                      (cons "journal_db" db) (cons "ledger_mode" "journal")
                                      (cons "valid_time" 1796200100) (cons "knowledge_time" 1796200100)
                                      (cons "evidence"
                                            (list (list->hash-table
                                                   '(("evidence_id" . "ev:complete:impl-verify")
                                                     ("origin_tier" . "observed-fact")))))))))
                         ((_s3 f3)
                          (rpc (list->hash-table
                                (list (cons "id" "s16-p3") (cons "command" "project-and-commit")
                                      (cons "workspace_root" ws) (cons "entry_path" "delivery.org")
                                      (cons "journal_db" db) (cons "ledger_mode" "journal")
                                      (cons "proposer_role" "user-intent")
                                      (cons "valid_time" 1796200200) (cons "knowledge_time" 1796200200)
                                      (cons "evidence"
                                            (list (list->hash-table
                                                   '(("evidence_id" . "ev:complete:human-push")
                                                     ("origin_tier" . "user-intent"))))))))))
              (check (hash-ref f1 "ok") => #t)
              (check (hash-ref f2 "ok") => #t)
              (check (hash-ref f3 "ok") => #t))

            ;; Verify all 3 hops are cleanly persisted before mutation!
            (let-values (((_s0 f0)
                          (rpc (list->hash-table
                                (list (cons "id" "s16-pre") (cons "command" "inspect")
                                      (cons "workspace_root" ws) (cons "entry_path" "delivery.org")
                                      (cons "journal_db" db) (cons "ledger_mode" "journal"))))))
              (check (hash-ref f0 "ok") => #t)
              (let ((pers (hash-ref (hash-ref f0 "result") "persisted-discharged-ids")))
                (check (and (member "root-audit" pers) #t) => #t)
                (check (and (member "impl-verify" pers) #t) => #t)
                (check (and (member "human-push" pers) #t) => #t)))

            ;; 3b. Record retroactive mutation on `root-audit` at (vt=1796199000, kt=1796200500)
            (let-values (((_sm fm)
                          (rpc (list->hash-table
                                (list (cons "id" "s16-rm") (cons "command" "record-mutation")
                                      (cons "workspace_root" ws) (cons "entry_path" "delivery.org")
                                      (cons "journal_db" db)
                                      (cons "mutation_id" "m-s16-root-cascade")
                                      (cons "subject" "root-audit")
                                      (cons "valid_time" 1796199000)
                                      (cons "knowledge_time" 1796200500))))))
              (check (hash-ref fm "ok") => #t))

            ;; 3c. Cold restart inspect: 2-HOP TRANSITIVE CASCADE invalidates ALL 3 (`root-audit`,
            ;; `impl-verify`, `human-push`), while ONLY `root-audit` is root-invalidated (L3) and
            ;; `impl-verify` + `human-push` stay compact at L1 (`CASCADE_STALE_FROM:`)!
            (let ((cold-cache (make-org-workspace-session-cache)))
              (let-values (((_sc raw-c)
                            (org-workspace-host-handle-json-request
                             (json->string
                              (list->hash-table
                               (list (cons "id" "s16-cold") (cons "command" "inspect")
                                     (cons "workspace_root" ws) (cons "entry_path" "delivery.org")
                                     (cons "journal_db" db) (cons "ledger_mode" "journal"))))
                             session-cache: cold-cache)))
                (let* ((fc (parse-json-hash raw-c))
                       (rc (hash-ref fc "result"))
                       (root-inv (hash-ref rc "bitemporal-root-invalidated-ids"))
                       (casc-inv (hash-ref rc "bitemporal-cascade-invalidated-ids"))
                       (zone2 (hash-ref rc "zone2-frontier-text")))
                  (check (hash-ref fc "ok") => #t)
                  ;; ZERO silent stale discharges across 2-hop chain!
                  (check (hash-ref rc "persisted-discharged-ids") => '())
                  (check (hash-ref rc "active-frontier-obligation-ids") => '("root-audit"))
                  (check root-inv => '("root-audit"))
                  (check (and (member "impl-verify" casc-inv) #t) => #t)
                  (check (and (member "human-push" casc-inv) #t) => #t)
                  ;; Cascade-stale downstream nodes render compact L1 stubs (NOT L3 explosion)!
                  (check (and (string-contains zone2 "CASCADE_STALE_FROM:") #t) => #t)
                  (check (and (string-contains zone2 "[ID: impl-verify | L1]") #t) => #t)
                  (check (and (string-contains zone2 "[ID: human-push | L1]") #t) => #t))))

            ;; 3d. Re-seal root-audit at (1796201000, 1796201000) -> root-audit clean, impl-verify
            ;; becomes active frontier while 2-hop human-push remains cascade-stale L1!
            (let-values (((_sr1 fr1)
                          (rpc (list->hash-table
                                (list (cons "id" "s16-reseal1") (cons "command" "project-and-commit")
                                      (cons "workspace_root" ws) (cons "entry_path" "delivery.org")
                                      (cons "journal_db" db) (cons "ledger_mode" "journal")
                                      (cons "valid_time" 1796201000) (cons "knowledge_time" 1796201000)
                                      (cons "evidence"
                                            (list (list->hash-table
                                                   '(("evidence_id" . "ev:complete:root-audit")
                                                     ("origin_tier" . "observed-fact"))))))))))
              (check (hash-ref fr1 "ok") => #t))
            (let-values (((_si1 fi1)
                          (rpc (list->hash-table
                                (list (cons "id" "s16-i1") (cons "command" "inspect")
                                      (cons "workspace_root" ws) (cons "entry_path" "delivery.org")
                                      (cons "journal_db" db) (cons "ledger_mode" "journal"))))))
              (let ((ri1 (hash-ref fi1 "result")))
                (check (hash-ref ri1 "persisted-discharged-ids") => '("root-audit"))
                (check (hash-ref ri1 "active-frontier-obligation-ids") => '("impl-verify"))
                (check (and (member "human-push" (hash-ref ri1 "bitemporal-cascade-invalidated-ids")) #t) => #t)))

            ;; 3e. Real `:gerbil-ascent/temporal/lens` counterfactual `temporal-fork`:
            ;; Inject a hypothetical downstream event after the latest reseal WITHOUT mutating WAL or `.org`!
            (let ((org-before (read-file-string (path-expand "delivery.org" ws))))
              (let-values (((_sf ff)
                            (rpc (list->hash-table
                                  (list (cons "id" "s16-fork") (cons "command" "temporal-fork")
                                        (cons "workspace_root" ws) (cons "entry_path" "delivery.org")
                                        (cons "journal_db" db)
                                        (cons "fork_name" "what-if-release")
                                        (cons "start_valid_time" 1796190000)
                                        (cons "end_valid_time" 1796220000)
                                        (cons "as_of_knowledge_time" 1796215000)
                                        (cons "hypothetical_events"
                                              (list (list->hash-table
                                                     (list (cons "event_id" "hyp:release:signoff")
                                                           (cons "valid_time" 1796205000)
                                                           (cons "knowledge_time" 1796205000)
                                                           (cons "parent_ids" '("ev:discharge:root-audit:seq4")))))))))))
                (check (hash-ref ff "ok") => #t)
                (let ((rf (hash-ref ff "result")))
                  (check (hash-ref rf "scope_kind") => "hypothetical")
                  (check (hash-ref rf "base_status") => "complete")
                  (check (hash-ref rf "forked_status") => "complete")
                  (check (hash-ref rf "forked_verification") => "valid")
                  (check (hash-ref rf "base_event_count") => 5)
                  (check (hash-ref rf "forked_event_count") => 6)
                  (check (length (hash-ref rf "added_rows")) => 1)
                  (check (hash-ref rf "removed_rows") => '()))
                ;; Base `.org` and real WAL remain 100% untouched after counterfactual fork!
                (check (read-file-string (path-expand "delivery.org" ws)) => org-before)))

            ;; 3f. Real `:gerbil-ascent/temporal/lens` generation diff `temporal-compare`:
            ;; Compare generation 1 (first 2 events: root-audit -> impl-verify) vs generation 2 (all 5 events)!
            (let-values (((_scmp fcmp)
                          (rpc (list->hash-table
                                (list (cons "id" "s16-cmp") (cons "command" "temporal-compare")
                                      (cons "workspace_root" ws) (cons "entry_path" "delivery.org")
                                      (cons "journal_db" db)
                                      (cons "before_event_count" 2)
                                      (cons "after_event_count" 5)
                                      (cons "start_valid_time" 1796190000)
                                      (cons "end_valid_time" 1796220000)
                                      (cons "as_of_knowledge_time" 1796215000))))))
              (check (hash-ref fcmp "ok") => #t)
              (let ((rcmp (hash-ref fcmp "result")))
                (check (hash-ref rcmp "before_status") => "complete")
                (check (hash-ref rcmp "after_status") => "complete")
                (check (hash-ref rcmp "before_event_count") => 2)
                (check (hash-ref rcmp "after_event_count") => 5)
                ;; Append-only growth has ZERO removed rows and >= 2 newly reached rows (`human-push` + `reseal`)!
                (check (hash-ref rcmp "removed_rows") => '())
                (check (>= (length (hash-ref rcmp "added_rows")) 2) => #t))))
          (lambda ()
            (delete-tree! ws)))))))
