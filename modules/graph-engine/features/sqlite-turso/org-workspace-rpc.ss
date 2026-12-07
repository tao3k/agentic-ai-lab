;;; -*- Gerbil -*-
;;; SPDX-FileCopyrightText: 2026 tao3k team and Contributors
;;; SPDX-License-Identifier: Apache-2.0 AND LGPL-2.1-or-later

;;; Fail-Closed JSON Wire Decoders, Persistent JSON-Lines `serve-stdio` Host
;;; & CLI Main (`org-workspace-rpc.ss`, Lean 4 Slices 67–74).

(import (only-in :clan/poo/object .o .ref .slot? object?)
        (only-in :std/encoding/json
                 string->json
                 make-JSONReadOptions
                 current-json-read-options)
        (only-in :std/error exception->string)
        (only-in :std/list/list every)
        (only-in :std/misc/ports read-file-string)
        (only-in :std/string/misc string-trim)
        (only-in :tao3k/yuanxu/ops/progress current-execution-progress-check)
        (only-in :orgize/languages/org/modules/org-edit/func
                 make-org-section-spec
                 org-edit-set-todo
                 org-edit-upsert-properties
                 org-edit-delete-properties
                 org-edit-set-checkbox
                 org-edit-append-section)
        (only-in "../../obligation-graph.ss"
                 make-evidence-fact
                 make-obligation
                 make-obligation-graph)
        (only-in "../../delegation-fence.ss" make-capability-envelope)
        (only-in "../../convergent-tree.ss" make-context-trunk)
        (only-in "../../governed-context-bridge.ss"
                 make-graph-cedar-handoff
                 admit-graph-nono-sandbox)
        (only-in "../../task-actor.ss" make-task-actor)
        (only-in "../../org-fleet-coordinator.ss" make-org-worktree-writeback-proposal)
        (only-in "../../org-temporal-gql-context.ss"
                 +default-org-bitemporal-clock-domain+
                 make-org-bitemporal-mutation)
        "adapter.ss"
        "org-workspace-cache.ss"
        "org-workspace-session-ops.ss"
        "org-workspace-commands.ss"
        "org-workspace-evidence-rpc.ss"
        "org-workspace-observation-rpc.ss"
        "org-workspace-hypothesis-rpc.ss"
        "org-workspace-fork-rpc.ss"
        "org-workspace-cursor-rpc.ss"
        "org-workspace-handover-rpc.ss")

(export decode-json-trust-role
        decode-json-evidence-fact
        decode-json-org-edit-op
        org-workspace-host-handle-json-request
        org-workspace-host-serve-stdio!
        org-workspace-host-cli-main)

;;; ---------------------------------------------------------------------------
;;; Fail-Closed JSON Wire Decoders (Lean 4 Slice 67 Section 1)
;;; ---------------------------------------------------------------------------

(def (parse-json-object-file path)
  (using (path : :string)
    (let* ((raw (read-file-string path))
         (parsed (parameterize ((current-json-read-options (make-JSONReadOptions object-as-hash: #t)))
                   (string->json raw))))
    (unless (hash-table? parsed)
      (error "Org-Context JSON request root must be a JSON object" path))
    parsed)))

(def (json-req-string tbl key)
  (using ((tbl :~ hash-table?) (key : :string))
    (let ((v (hash-get tbl key)))
    (unless (and (string? v) (not (string-empty? (string-trim v))))
      (error "Missing or invalid required non-empty JSON string field" key v))
    (using (v : :string) v))))

(def (json-opt-string tbl key default)
  (using ((tbl :~ hash-table?) (key : :string) (default : :string))
    (let ((v (hash-get tbl key)))
    (cond
     ((not v) default)
     ((string? v) (using (v : :string) v))
     (else (error "Invalid optional JSON string field" key v))))))

(def (json-opt-fixnum tbl key default)
  (using ((tbl :~ hash-table?) (key : :string) (default : :fixnum))
    (let ((v (hash-get tbl key)))
    (cond
     ((not v) default)
     ((fixnum? v) (fx+ v 0))
     (else (error "Invalid optional JSON integer field" key v))))))

(def (json-opt-string-list tbl key)
  (using ((tbl :~ hash-table?) (key : :string))
    (let ((v (hash-get tbl key)))
    (cond
     ((not v) '())
     ((and (list? v) (every string? v)) v)
     (else (error "Invalid JSON string list field" key v))))))

;;; Strict Fail-Closed trust-role decoder (Lean 4 Slice 67 Section 1).
;;; Unknown roles NEVER silently default to any authority tier!
(def (decode-json-trust-role raw)
  (cond
   ((equal? raw "model-proposal") 'model-proposal)
   ((equal? raw "observed-fact") 'observed-fact)
   ((equal? raw "user-intent") 'user-intent)
   (else (error "Unknown trust role in Org-Context JSON request" raw))))

(def (decode-json-evidence-fact obj)
  (unless (hash-table? obj)
    (error "Evidence entry must be a JSON object" obj))
  (let* ((eid (json-req-string obj "evidence_id"))
         (payload (json-opt-string obj "payload" "verified-evidence"))
         (tier (decode-json-trust-role (hash-get obj "origin_tier")))
         (end-raw (hash-get obj "endorsed"))
         (endorsed? (cond ((not (hash-key? obj "endorsed")) #t)
                          ((boolean? end-raw) end-raw)
                          (else (error "Evidence endorsed field must be boolean" end-raw))))
         (ret-raw (hash-get obj "retracted"))
         (retracted? (cond ((not (hash-key? obj "retracted")) #f)
                           ((boolean? ret-raw) ret-raw)
                           (else (error "Evidence retracted field must be boolean" ret-raw)))))
    (make-evidence-fact eid payload
                        origin-tier: tier
                        endorsed?: endorsed?
                        retracted?: retracted?)))

(def (decode-json-properties-alist obj) => :list
  (unless (hash-table? obj)
    (error "Properties field must be a JSON object" obj))
  (let ((pairs '()))
    (hash-for-each
     (lambda (k v)
       (unless (and (string? k) (string? v))
         (error "Org property key and value must be strings" k v))
       (set! pairs (cons (cons k v) pairs)))
     obj)
    (list-sort (lambda (a b) (string<? (car a) (car b))) pairs)))

;;; Strict Fail-Closed Orgize `org-edit-op?` decoder (Lean 4 Slice 67 Section 1).
(def (decode-json-org-edit-op obj)
  (unless (hash-table? obj)
    (error "Org edit op must be a JSON object" obj))
  (let ((op (json-req-string obj "op")))
    (cond
     ((equal? op "set-todo")
      (org-edit-set-todo (json-req-string obj "target_id")
                         (json-req-string obj "keyword")))
     ((equal? op "upsert-properties")
      (org-edit-upsert-properties (json-req-string obj "target_id")
                                  (decode-json-properties-alist (hash-get obj "properties"))
                                  #f))
     ((equal? op "delete-properties")
      (let ((ks (json-opt-string-list obj "keys")))
        (unless (pair? ks)
          (error "delete-properties requires non-empty keys string list"))
        (org-edit-delete-properties (json-req-string obj "target_id") ks)))
     ((equal? op "set-checkbox")
      (let ((idx (hash-get obj "item_index"))
            (chk (hash-get obj "checked")))
        (unless (and (fixnum? idx) (>= idx 0) (boolean? chk))
          (error "set-checkbox requires non-negative integer item_index and boolean checked" idx chk))
        (org-edit-set-checkbox (json-req-string obj "target_id") idx chk)))
     ((equal? op "append-section")
      (let* ((lvl (hash-get obj "level"))
             (title (json-req-string obj "title"))
             (todo-v (hash-get obj "todo"))
             (todo (cond ((not todo-v) #f)
                         ((string? todo-v) todo-v)
                         (else (error "append-section todo must be string or null" todo-v))))
             (props-v (hash-get obj "properties"))
             (props (if props-v (decode-json-properties-alist props-v) '()))
             (body (json-opt-string obj "body" "")))
        (unless (and (fixnum? lvl) (>= lvl 1))
          (error "append-section level must be positive integer" lvl))
        (org-edit-append-section
         (make-org-section-spec lvl title todo: todo properties: props body: body))))
     (else
      (error "Unknown org-edit JSON op rejected fail-closed" op)))))

(def (decode-json-evidence-list tbl)
  (using (tbl :~ hash-table?)
    (let ((raw (hash-get tbl "evidence")))
    (cond
     ((not raw) '())
     ((list? raw) (map decode-json-evidence-fact raw))
     (else (error "JSON evidence field must be a list" raw))))))

(def (decode-json-drill-downs tbl)
  (using (tbl :~ hash-table?)
    (let (raw (hash-get tbl "drill_downs"))
    (cond
     ((not raw) '())
     ((hash-table? raw)
      (let (pairs '())
        (hash-for-each
         (lambda (k v)
           (unless (and (string? k)
                        (not (string-empty? (string-trim k)))
                        (fixnum? v)
                        (fx<= 0 v 3))
             (error "Invalid JSON drill_downs entry (expected non-empty string -> 0..3)" k v))
           (set! pairs (cons (cons (string-trim k) (fx+ v 0)) pairs)))
         raw)
        (list-sort (lambda (a b) (string<? (car a) (car b))) pairs)))
     (else (error "JSON drill_downs field must be a JSON object mapping node_id -> 0..3" raw))))))

(def (decode-json-opt-viewer-actor tbl)
  (using (tbl :~ hash-table?)
    (let (v (hash-get tbl "viewer_actor_id"))
    (cond
     ((not v) #f)
     ((string? v)
      (let (s (string-trim v))
        (if (string-empty? s)
          (error "JSON viewer_actor_id must be non-empty string or null" v)
          (using (s : :string) s))))
     (else (error "Invalid JSON viewer_actor_id field" v))))))

(def (decode-json-opt-max-disclosed-bytes tbl)
  (using (tbl :~ hash-table?)
    (let (v (hash-get tbl "max_disclosed_bytes"))
    (cond
     ((not v) #f)
     ((and (fixnum? v) (fx> v 0)) (fx+ v 0))
     (else (error "Invalid JSON max_disclosed_bytes field (expected positive integer or null)" v))))))

(def (decode-json-opt-fixnum tbl key)
  (using ((tbl :~ hash-table?) (key : :string))
    (let (v (hash-get tbl key))
    (cond
     ((not v) #f)
     ((fixnum? v) (fx+ v 0))
     (else (error "Invalid optional JSON fixnum field" key v))))))

(def (decode-json-opt-nonempty-string tbl key)
  (using ((tbl :~ hash-table?) (key : :string))
    (let (v (hash-get tbl key))
    (cond
     ((not v) #f)
     ((string? v)
      (let (s (string-trim v))
        (if (string-empty? s)
          (error "Invalid optional non-empty JSON string field" key v)
          (using (s : :string) s))))
     (else (error "Invalid optional JSON string field" key v))))))

(def (decode-json-ledger-mode tbl)
  (using (tbl :~ hash-table?)
    (let (v (hash-get tbl "ledger_mode"))
    (cond
     ((not v) 'inline)
     ((equal? v "inline") 'inline)
     ((equal? v "journal") 'journal)
     (else (error "Unknown ledger_mode in JSON request (expected \"inline\" or \"journal\")" v))))))

(def (decode-json-bitemporal-mutations tbl)
  (using (tbl :~ hash-table?)
    (let (raw (hash-get tbl "bitemporal_mutations"))
    (cond
     ((not raw) '())
     ((list? raw)
      (map (lambda (obj)
             (unless (hash-table? obj)
               (error "bitemporal_mutations entry must be a JSON object" obj))
             (let* ((mid (json-req-string obj "id"))
                    (subj (json-req-string obj "subject"))
                    (vt (hash-get obj "valid_time"))
                    (kt (hash-get obj "knowledge_time"))
                    (dom (json-opt-string obj "clock_domain" +default-org-bitemporal-clock-domain+)))
               (unless (and (fixnum? vt) (fixnum? kt))
                 (error "bitemporal_mutations entry requires integer valid_time and knowledge_time" mid vt kt))
               (make-org-bitemporal-mutation mid subj (fx+ vt 0) (fx+ kt 0) clock-domain: dom)))
           raw))
     (else (error "JSON bitemporal_mutations field must be a list" raw))))))

(def (decode-json-edit-ops-list tbl)
  (using (tbl :~ hash-table?)
    (let ((raw (hash-get tbl "edit_ops")))
    (unless (list? raw)
      (error "JSON edit_ops field must be a list" raw))
    (map decode-json-org-edit-op raw))))

(def (make-cli-host-actor task-id worktree fencing-epoch)
  (using ((task-id : :string) (worktree : :string) (fencing-epoch : :fixnum))
    (let* ((env (make-capability-envelope
               task-id
               allowed-caps: '(context-read repo-scan verify-build)
               denied-caps: '(host-egress)
               egress-allowed?: #f))
         (g (make-obligation-graph
             (string-append "cli-graph:" task-id)
             cut: 1
             obligations: (list (make-obligation (string-append "ob:" task-id)
                                                 title: task-id
                                                 required-evidence-ids: '()))))
         (trunk (make-context-trunk (string-append "trunk:" task-id)
                                    (string-append "ob:" task-id)
                                    g env
                                    shared-context-cut: 1
                                    kv-prefix-digest: (string-append "sha256:cli:" task-id))))
    (make-task-actor task-id trunk '(scope/cli-host)
                     title: task-id worktree: worktree
                     scope-mode: 'project fencing-epoch: fencing-epoch))))

(def (make-cli-cedar-and-nono actor-id entry-path)
  (using ((actor-id : :string) (entry-path : :string))
    (values (make-graph-cedar-handoff
           (string-append "pol/cli:" actor-id)
           "permit(principal, action, resource);"
           (string-append "trunk:" actor-id ":" entry-path))
          (admit-graph-nono-sandbox has-untrusted-input?: #f has-private-data?: #f))))

(def (parse-json-object-string raw)
  (using (raw : :string)
    (let ((parsed (parameterize ((current-json-read-options (make-JSONReadOptions object-as-hash: #t)))
                  (string->json raw))))
    (unless (hash-table? parsed)
      (error "Org-Context JSON payload must be a JSON object"))
    parsed)))

(def (dispatch-json-mutation-request
      cmd
      ws
      entry
      db-path
      req
      session-cache: (session-cache #f))
  (cond
   ((equal? cmd "project-and-commit")
    (let* ((task-id (json-opt-string req "task_id" "cli-project-actor"))
           (wt (json-opt-string req "worktree" "wt/cli"))
           (epoch (json-opt-fixnum req "fencing_epoch" 1))
           (cut-v (json-opt-fixnum req "cut" 1))
           (role (decode-json-trust-role (json-opt-string req "proposer_role" "observed-fact")))
           (ev (decode-json-evidence-list req))
           (sigs (map string->symbol (json-opt-string-list req "case_signals")))
           (focus (json-opt-string-list req "focus_property_ids"))
           (lmode (decode-json-ledger-mode req))
           (qvt (decode-json-opt-fixnum req "valid_time"))
           (qkt (decode-json-opt-fixnum req "knowledge_time"))
           (bt-muts (decode-json-bitemporal-mutations req))
           (actor (make-cli-host-actor task-id wt epoch))
           (j (durable-trunk-open db-path)))
      (let-values (((cedar nono) (make-cli-cedar-and-nono task-id entry)))
        (try
         (let ((res (org-workspace-host-command
                     'project-and-commit ws entry
                     journal: j actor: actor
                     cedar-handoff: cedar sandbox-admission: nono
                     evidence: ev case-signals: sigs focus-property-ids: focus
                     proposer-role: role cut: cut-v
                     ledger-mode: lmode
                     query-valid-time: qvt
                     query-knowledge-time: qkt
                     bitemporal-mutations: bt-muts
                     session-cache: session-cache)))
           (values (if (.ref res 'ok?) 0 2) (.ref res 'json-output)))
         (finally
          (durable-trunk-close! j))))))
   ((equal? cmd "apply-edits")
    (let* ((task-id (json-opt-string req "task_id" "cli-edit-actor"))
           (wt (json-opt-string req "worktree" "wt/cli"))
           (epoch (json-opt-fixnum req "fencing_epoch" 1))
           (cut-v (json-opt-fixnum req "cut" 1))
           (role (decode-json-trust-role (json-opt-string req "proposer_role" "model-proposal")))
           (ev (decode-json-evidence-list req))
           (ops (decode-json-edit-ops-list req))
           (sigs (map string->symbol (json-opt-string-list req "case_signals")))
           (focus (json-opt-string-list req "focus_property_ids"))
           (actor (make-cli-host-actor task-id wt epoch))
           (j (durable-trunk-open db-path)))
      (let-values (((cedar nono) (make-cli-cedar-and-nono task-id entry)))
        (try
         (let ((res (org-workspace-host-command
                     'apply-edits ws entry
                     journal: j actor: actor
                     cedar-handoff: cedar sandbox-admission: nono
                     evidence: ev case-signals: sigs focus-property-ids: focus
                     proposer-role: role cut: cut-v edit-ops: ops
                     session-cache: session-cache)))
           (values (if (.ref res 'ok?) 0 2) (.ref res 'json-output)))
         (finally
          (durable-trunk-close! j))))))
   ((equal? cmd "claim")
    (let* ((node-id (json-req-string req "node_id"))
           (actor-id (json-req-string req "actor_id"))
           (task-id (json-opt-string req "task_id" actor-id))
           (wt (json-opt-string req "worktree" "wt/cli"))
           (lease-epoch (json-opt-fixnum req "lease_epoch" 1))
           (now-v (json-opt-fixnum req "now" 0))
           (ttl-v (json-opt-fixnum req "ttl" 120))
           (role (decode-json-trust-role (json-opt-string req "proposer_role" "observed-fact")))
           (actor (make-cli-host-actor task-id wt 1))
           (j (durable-trunk-open db-path)))
      (let-values (((cedar nono) (make-cli-cedar-and-nono task-id entry)))
        (try
         (let ((res (org-workspace-host-command
                     'claim ws entry
                     journal: j actor: actor
                     node-id: node-id actor-id: actor-id worktree: wt
                     lease-epoch: lease-epoch now: now-v ttl: ttl-v
                     proposer-role: role
                     cedar-handoff: cedar sandbox-admission: nono
                     session-cache: session-cache)))
           (values (if (.ref res 'ok?) 0 2) (.ref res 'json-output)))
         (finally
          (durable-trunk-close! j))))))
   ((equal? cmd "handover")
    (let* ((node-id (json-req-string req "node_id"))
           (from-id (json-req-string req "from_actor_id"))
           (next-id (json-req-string req "next_actor_id"))
           (task-id (json-opt-string req "task_id" from-id))
           (wt (json-opt-string req "worktree" "wt/cli"))
           (lease-epoch (json-opt-fixnum req "lease_epoch" 2))
           (custody (json-opt-string req "custody_oid" "custody:transfer"))
           (now-v (json-opt-fixnum req "now" 0))
           (ttl-v (json-opt-fixnum req "ttl" 120))
           (role (decode-json-trust-role (json-opt-string req "proposer_role" "observed-fact")))
           (actor (make-cli-host-actor task-id wt 1))
           (j (durable-trunk-open db-path)))
      (let-values (((cedar nono) (make-cli-cedar-and-nono task-id entry)))
        (try
         (let ((res (org-workspace-host-command
                     'handover ws entry
                     journal: j actor: actor
                     node-id: node-id from-actor-id: from-id next-actor-id: next-id
                     worktree: wt lease-epoch: lease-epoch custody-oid: custody
                     now: now-v ttl: ttl-v proposer-role: role
                     cedar-handoff: cedar sandbox-admission: nono
                     session-cache: session-cache)))
           (values (if (.ref res 'ok?) 0 2) (.ref res 'json-output)))
         (finally
          (durable-trunk-close! j))))))
   ((equal? cmd "fleet-rebase")
    (let* ((coord-id (json-opt-string req "coordinator_id" "cli-fleet-coord"))
           (now-v (json-opt-fixnum req "now" 0))
           (max-role (decode-json-trust-role (json-opt-string req "max_proposer_role" "observed-fact")))
           (ev (decode-json-evidence-list req))
           (raw-props (hash-get req "proposals"))
           (_ (unless (list? raw-props)
                (error "fleet-rebase requires JSON proposals array" raw-props)))
           (decoded-pairs
            (map (lambda (pobj)
                   (unless (hash-table? pobj)
                     (error "Fleet proposal must be a JSON object" pobj))
                   (let* ((aid (json-req-string pobj "actor_id"))
                          (tid (json-req-string pobj "task_id"))
                          (wt (json-opt-string pobj "worktree" "wt/worker"))
                          (ep (json-opt-fixnum pobj "fencing_epoch" 1))
                          (bdig (json-req-string pobj "base_doc_digest"))
                          (blayer (hash-get pobj "base_layer_digest"))
                          (prole (decode-json-trust-role (json-opt-string pobj "proposer_role" "observed-fact")))
                          (ops (decode-json-edit-ops-list pobj))
                          (prop (make-org-worktree-writeback-proposal
                                 aid tid wt ep entry bdig ops
                                 proposer-role: prole
                                 base-layer-digest: (and (string? blayer) blayer)))
                          (live-a (make-cli-host-actor tid wt ep)))
                     (cons prop live-a)))
                 raw-props))
           (props (map car decoded-pairs))
           (live-actors (map cdr decoded-pairs))
           (coord (make-cli-host-actor coord-id "wt/coord" 1))
           (j (durable-trunk-open db-path)))
      (let-values (((cedar nono) (make-cli-cedar-and-nono coord-id entry)))
        (try
         (let ((res (org-workspace-host-command
                     'fleet-rebase-and-commit ws entry
                     journal: j actor: coord
                     proposals: props live-actors: live-actors
                     evidence: ev now: now-v proposer-role: max-role
                     cedar-handoff: cedar sandbox-admission: nono
                     session-cache: session-cache)))
           (values (if (.ref res 'ok?) 0 2) (.ref res 'json-output)))
         (finally
          (durable-trunk-close! j))))))
   (else
    (error "Unsupported JSON mutation command" cmd))))

(def (encode-rpc-frame req-id cmd exit-code ok? result-obj)
  (using ((cmd : :string) (exit-code : :fixnum) (ok? : :boolean))
    (encode-host-json
   (list->hash-table
    (list (cons "schema" "agentic-ai-lab.graph-engine.org-host-rpc-response.v1")
          (cons "id" req-id)
          (cons "command" cmd)
          (cons "exit_code" exit-code)
          (cons "ok" ok?)
          (cons "result" result-obj)
          (cons "action_authorized" #f))))))

;;; Handles ONE JSON-Lines RPC request string in a persistent warm host session
;;; (Lean 4 Slice 68 + Slice 69: strict request-ID correlation, per-request fault
;;; isolation, content-verified multi-workspace live session cache, warm-vs-cold
;;; extensional equivalence via live on-disk SHA-256 verification).
;;; Returns `(values should-shutdown? response-json-line)`.
(def (org-workspace-host-handle-json-request
      line-str
      session-cache: (session-cache #f))
  (let ((req-id "")
        (cmd ""))
    (with-catch
     (lambda (exn)
       (let ((check! (current-execution-progress-check)))
         (when (procedure? check!) (check!)))
       (when (or (heap-overflow-exception? exn)
                 (terminated-thread-exception? exn))
         (raise exn))
       (let ((err-obj (list->hash-table
                       (list (cons "ok" #f)
                             (cons "command" cmd)
                             (cons "error" (exception->string exn))
                             (cons "action_authorized" #f)))))
         (values #f (encode-rpc-frame req-id cmd 2 #f err-obj))))
     (lambda ()
       (let* ((req (parse-json-object-string line-str))
              (raw-id (hash-get req "id"))
              (id-val (cond ((string? raw-id) raw-id)
                            ((fixnum? raw-id) raw-id)
                            (else "")))
              (raw-cmd (json-req-string req "command")))
         (set! req-id id-val)
         (set! cmd raw-cmd)
         (cond
          ((equal? cmd "ping")
           (values #f
                   (encode-rpc-frame
                    req-id "ping" 0 #t
                    (list->hash-table
                     (list (cons "ok" #t)
                           (cons "ready" #t)
                           (cons "action_authorized" #f))))))
          ((equal? cmd "shutdown")
           (values #t
                   (encode-rpc-frame
                    req-id "shutdown" 0 #t
                    (list->hash-table
                     (list (cons "ok" #t)
                           (cons "shutdown" #t)
                           (cons "action_authorized" #f))))))
          ((equal? cmd "cache-stats")
           (values #f
                   (encode-rpc-frame
                    req-id "cache-stats" 0 #t
                    (org-workspace-session-cache-stats session-cache))))
          ((equal? cmd "evict-cache")
           (let* ((ws-raw (hash-get req "workspace_root"))
                  (ws-opt (cond ((not ws-raw) #f)
                                ((string? ws-raw) ws-raw)
                                (else (error "evict-cache workspace_root must be string or null" ws-raw))))
                  (evicted (org-workspace-session-cache-evict! session-cache ws-opt)))
             (values #f
                     (encode-rpc-frame
                      req-id "evict-cache" 0 #t
                      (list->hash-table
                       (list (cons "ok" #t)
                             (cons "evicted" evicted)
                             (cons "action_authorized" #f)))))))
          ((equal? cmd "inspect")
           (let* ((ws (json-req-string req "workspace_root"))
                  (entry (json-req-string req "entry_path"))
                  (sigs (map string->symbol (json-opt-string-list req "case_signals")))
                  (focus (json-opt-string-list req "focus_property_ids"))
                  (drills (decode-json-drill-downs req))
                  (ev (decode-json-evidence-list req))
                  (viewer (decode-json-opt-viewer-actor req))
                  (max-bytes (decode-json-opt-max-disclosed-bytes req))
                  (lmode (decode-json-ledger-mode req))
                  (qvt (decode-json-opt-fixnum req "valid_time"))
                  (qkt (decode-json-opt-fixnum req "knowledge_time"))
                  (bt-muts (decode-json-bitemporal-mutations req))
                  (db-opt (decode-json-opt-nonempty-string req "journal_db"))
                  (cut-v (json-opt-fixnum req "cut" 1))
                  (j (and db-opt (file-exists? db-opt) (durable-trunk-open db-opt))))
             (try
              (let* ((res (org-workspace-host-command
                           'inspect ws entry
                           journal: j
                           evidence: ev
                           case-signals: sigs
                           focus-property-ids: focus
                           drill-downs: drills
                           viewer-actor-id: viewer
                           max-disclosed-bytes: max-bytes
                           ledger-mode: lmode
                           query-valid-time: qvt
                           query-knowledge-time: qkt
                           bitemporal-mutations: bt-muts
                           cut: cut-v
                           session-cache: session-cache))
                     (ok? (.ref res 'ok?))
                     (parsed-res (parse-json-object-string (.ref res 'json-output))))
                (values #f (encode-rpc-frame req-id cmd (if ok? 0 2) ok? parsed-res)))
              (finally
               (when j (durable-trunk-close! j))))))
          ((equal? cmd "gql-query")
           (let* ((ws (json-req-string req "workspace_root"))
                  (entry (json-req-string req "entry_path"))
                  (ekind (json-opt-string req "element_kind" "headline"))
                  (rel (decode-json-opt-nonempty-string req "relation"))
                  (wf (decode-json-opt-nonempty-string req "where_field"))
                  (wop (json-opt-string req "where_op" "exact"))
                  (wval (hash-get req "where_value"))
                  (bnd (json-opt-fixnum req "bound" 128))
                  (cut-v (json-opt-fixnum req "cut" 1))
                  (res (org-workspace-host-command
                        'gql-query ws entry
                        gql-element-kind: ekind
                        gql-relation: rel
                        gql-where-field: wf
                        gql-where-op: wop
                        gql-where-value: wval
                        gql-bound: bnd
                        cut: cut-v
                        session-cache: session-cache))
                  (ok? (.ref res 'ok?))
                  (parsed-res (parse-json-object-string (.ref res 'json-output))))
             (values #f (encode-rpc-frame req-id cmd (if ok? 0 2) ok? parsed-res))))
          ((equal? cmd "structural-impact")
           (let* ((ws (json-req-string req "workspace_root"))
                  (entry (json-req-string req "entry_path"))
                  (changed (json-opt-string-list req "changed_ids"))
                  (raw-rels (json-opt-string-list req "relations"))
                  (rels (if (pair? raw-rels) (map string->symbol raw-rels) '(DEPENDS_ON PARENT_OF EVOLVED_FROM)))
                  (dir-str (json-opt-string req "direction" "dependents"))
                  (dir (cond ((equal? dir-str "dependents") 'dependents)
                             ((equal? dir-str "dependencies") 'dependencies)
                             (else (error "Invalid structural-impact direction" dir-str))))
                  (res (org-workspace-host-command
                        'structural-impact ws entry
                        impact-changed-ids: changed
                        impact-relations: rels
                        impact-direction: dir
                        session-cache: session-cache))
                  (ok? (.ref res 'ok?))
                  (parsed-res (parse-json-object-string (.ref res 'json-output))))
             (values #f (encode-rpc-frame req-id cmd (if ok? 0 2) ok? parsed-res))))
          ((equal? cmd "record-mutation")
           (let* ((ws (json-req-string req "workspace_root"))
                  (entry (json-req-string req "entry_path"))
                  (db-path (json-req-string req "journal_db"))
                  (mid (json-req-string req "mutation_id"))
                  (subj (json-req-string req "subject"))
                  (vt (hash-get req "valid_time"))
                  (kt (hash-get req "knowledge_time"))
                  (dom (json-opt-string req "clock_domain" +default-org-bitemporal-clock-domain+)))
             (unless (and (fixnum? vt) (fixnum? kt))
               (error "record-mutation requires integer valid_time and knowledge_time" vt kt))
             (let ((j (durable-trunk-open db-path)))
               (try
                (let* ((res (org-workspace-host-command
                             'record-mutation ws entry
                             journal: j
                             mutation-id: mid
                             mutation-subject: subj
                             query-valid-time: (fx+ vt 0)
                             query-knowledge-time: (fx+ kt 0)
                             mutation-clock-domain: dom))
                       (ok? (.ref res 'ok?))
                       (parsed-res (parse-json-object-string (.ref res 'json-output))))
                  (values #f (encode-rpc-frame req-id cmd (if ok? 0 2) ok? parsed-res)))
                (finally
                 (durable-trunk-close! j))))))
          ((equal? cmd "temporal-replay")
           (let* ((ws (json-req-string req "workspace_root"))
                  (entry (json-req-string req "entry_path"))
                  (db-path (json-req-string req "journal_db"))
                  (root-eid (decode-json-opt-nonempty-string req "root_event_id"))
                  (svt (json-opt-fixnum req "start_valid_time" 0))
                  (evt (json-opt-fixnum req "end_valid_time" 0))
                  (as-of (json-opt-fixnum req "as_of_knowledge_time" 0))
                  (hor (json-opt-fixnum req "horizon" 16))
                  (cl-raw (hash-get req "closed"))
                  (cl? (cond ((not (hash-key? req "closed")) #t)
                             ((boolean? cl-raw) cl-raw)
                             (else (error "temporal-replay closed must be boolean" cl-raw))))
                  (j (durable-trunk-open db-path)))
             (try
              (let* ((res (org-workspace-host-command
                           'temporal-replay ws entry
                           journal: j
                           replay-root-event-id: root-eid
                           replay-start-valid-time: svt
                           replay-end-valid-time: evt
                           replay-as-of-knowledge-time: as-of
                           replay-horizon: hor
                           replay-closed?: cl?))
                     (ok? (.ref res 'ok?))
                     (parsed-res (parse-json-object-string (.ref res 'json-output))))
                (values #f (encode-rpc-frame req-id cmd (if ok? 0 2) ok? parsed-res)))
              (finally
               (durable-trunk-close! j)))))
          ((equal? cmd "temporal-fork")
           (let* ((ws (json-req-string req "workspace_root"))
                  (entry (json-req-string req "entry_path"))
                  (db-path (json-req-string req "journal_db"))
                  (fname (json-req-string req "fork_name"))
                  (root-eid (decode-json-opt-nonempty-string req "root_event_id"))
                  (svt (json-opt-fixnum req "start_valid_time" 0))
                  (evt (json-opt-fixnum req "end_valid_time" 0))
                  (as-of (json-opt-fixnum req "as_of_knowledge_time" 0))
                  (hor (json-opt-fixnum req "horizon" 16))
                  (raw-hevs (hash-get req "hypothetical_events"))
                  (hevs (if (not (hash-key? req "hypothetical_events"))
                          '()
                          (begin
                            (unless (list? raw-hevs)
                              (error "hypothetical_events must be a JSON array" raw-hevs))
                            (map (lambda (obj)
                                   (unless (hash-table? obj)
                                     (error "hypothetical event must be a JSON object" obj))
                                   (list (cons 'event-id (json-req-string obj "event_id"))
                                         (cons 'valid-time (json-opt-fixnum obj "valid_time" 0))
                                         (cons 'knowledge-time (json-opt-fixnum obj "knowledge_time" 0))
                                         (cons 'parent-ids (json-opt-string-list obj "parent_ids"))))
                                 raw-hevs))))
                  (j (durable-trunk-open db-path)))
             (try
              (let* ((res (org-workspace-host-command
                           'temporal-fork ws entry
                           journal: j
                           fork-name: fname
                           hypothetical-events: hevs
                           replay-root-event-id: root-eid
                           replay-start-valid-time: svt
                           replay-end-valid-time: evt
                           replay-as-of-knowledge-time: as-of
                           replay-horizon: hor))
                     (ok? (.ref res 'ok?))
                     (parsed-res (parse-json-object-string (.ref res 'json-output))))
                (values #f (encode-rpc-frame req-id cmd (if ok? 0 2) ok? parsed-res)))
              (finally
               (durable-trunk-close! j)))))
          ((equal? cmd "temporal-compare")
           (let* ((ws (json-req-string req "workspace_root"))
                  (entry (json-req-string req "entry_path"))
                  (db-path (json-req-string req "journal_db"))
                  (root-eid (decode-json-opt-nonempty-string req "root_event_id"))
                  (before-cnt (json-opt-fixnum req "before_event_count" 1))
                  (after-raw (hash-get req "after_event_count"))
                  (after-cnt (cond ((or (not (hash-key? req "after_event_count")) (not after-raw)) #f)
                                   ((exact-integer? after-raw) (fx+ after-raw 0))
                                   (else (error "after_event_count must be integer" after-raw))))
                  (svt (json-opt-fixnum req "start_valid_time" 0))
                  (evt (json-opt-fixnum req "end_valid_time" 0))
                  (as-of (json-opt-fixnum req "as_of_knowledge_time" 0))
                  (hor (json-opt-fixnum req "horizon" 16))
                  (j (durable-trunk-open db-path)))
             (try
              (let* ((res (org-workspace-host-command
                           'temporal-compare ws entry
                           journal: j
                           compare-before-count: before-cnt
                           compare-after-count: after-cnt
                           replay-root-event-id: root-eid
                           replay-start-valid-time: svt
                           replay-end-valid-time: evt
                           replay-as-of-knowledge-time: as-of
                           replay-horizon: hor))
                     (ok? (.ref res 'ok?))
                     (parsed-res (parse-json-object-string (.ref res 'json-output))))
                (values #f (encode-rpc-frame req-id cmd (if ok? 0 2) ok? parsed-res)))
              (finally
               (durable-trunk-close! j)))))
          ((equal? cmd "sweep")
           (let* ((ws (json-req-string req "workspace_root"))
                  (entries (json-opt-string-list req "entry_paths"))
                  (updated (json-opt-string-list req "updated_paths")))
             (unless (and (pair? entries) (pair? updated))
               (error "sweep requires non-empty entry_paths and updated_paths"))
             (let* ((res (org-workspace-host-command
                          'sweep-upstream-invalidation ws (car entries)
                          entry-paths: entries
                          updated-paths: updated
                          session-cache: session-cache))
                    (ok? (.ref res 'ok?))
                    (parsed-res (parse-json-object-string (.ref res 'json-output))))
               (values #f (encode-rpc-frame req-id cmd (if ok? 0 2) ok? parsed-res)))))
          ((equal? cmd "recover")
           (let* ((ws (json-req-string req "workspace_root"))
                  (entry (json-req-string req "entry_path"))
                  (db-path (json-req-string req "journal_db"))
                  (j (durable-trunk-open db-path)))
             (try
              (let* ((res (org-workspace-host-command
                           'recover ws entry journal: j
                           session-cache: session-cache))
                     (ok? (.ref res 'ok?))
                     (parsed-res (parse-json-object-string (.ref res 'json-output))))
                (values #f (encode-rpc-frame req-id cmd (if ok? 0 2) ok? parsed-res)))
              (finally
               (durable-trunk-close! j)))))
          ((equal? cmd "reconcile-evidence-frontier")
           (let-values (((_res jtbl _jstr) (reconcile-evidence-frontier-from-json req)))
             (values #f (encode-rpc-frame req-id cmd 0 #t jtbl))))
          ((equal? cmd "evaluate-hypothesis-branches")
           (let-values (((_res jtbl _jstr) (evaluate-hypothesis-branches-from-json req)))
             (values #f (encode-rpc-frame req-id cmd 0 #t jtbl))))
          ((member cmd '("workspace-evaluate-hypotheses"
                         "workspace-record-observation"
                         "workspace-reseal-evidence"
                         "workspace-hypothesis-turn-packet"
                         "workspace-counterfactual-discriminator-fork"
                         "workspace-plan-discriminator-tree"
                         "workspace-adjudicate-observation-conflict"))
           (let ((jtbl (dispatch-workspace-hypothesis-rpc-command
                        cmd req session-cache: session-cache)))
             (values #f (encode-rpc-frame req-id cmd 0 #t jtbl))))
          ((equal? cmd "workspace-advance-discriminator-tree")
           (let ((jtbl (dispatch-workspace-decision-tree-cursor-rpc
                        req session-cache: session-cache)))
             (values #f (encode-rpc-frame req-id cmd 0 #t jtbl))))
          ((member cmd '("workspace-build-handover-envelope"
                         "workspace-evaluate-handover-approval"
                         "workspace-redeem-handoff-receipt"
                         "workspace-verify-post-execution"
                         "workspace-revoke-handoff-ticket"
                         "workspace-export-audit-archive"
                         "workspace-verify-audit-archive"
                         "workspace-diff-audit-archives"
                         "workspace-seal-audit-archive"
                         "workspace-record-auditor-attestation"
                         "workspace-evaluate-auditor-quorum"))
           (let ((jtbl (dispatch-workspace-handover-rpc
                        cmd req session-cache: session-cache)))
             (values #f (encode-rpc-frame req-id cmd 0 #t jtbl))))
          ((member cmd '("project-and-commit" "apply-edits" "claim" "handover" "fleet-rebase"))
           (let* ((ws (json-req-string req "workspace_root"))
                  (entry (json-req-string req "entry_path"))
                  (db-path (json-req-string req "journal_db")))
             (let-values (((ec jout) (dispatch-json-mutation-request
                                      cmd ws entry db-path req
                                      session-cache: session-cache)))
               (values #f (encode-rpc-frame req-id cmd ec (= ec 0) (parse-json-object-string jout))))))
          (else
           (error "Unknown Org-Context RPC command" cmd))))))))

;;; Persistent newline-delimited JSON-Lines stdio server (`serve-stdio`).
;;; Keeps Gerbil + Orgize + subtree/root-header unit contract memo + two-tier
;;; content-verified multi-workspace session cache warm across requests while
;;; strictly isolating SQLite WAL handles and faults per request (Slices 68 & 69).
(def (org-workspace-host-serve-stdio!) => :fixnum
  (let ((session-cache (make-org-workspace-session-cache)))
    (let loop ()
      (let ((line (read-line (current-input-port))))
        (when (string? line)
          (using (line : :string)
            (if (string-empty? (string-trim line))
              (loop)
              (let-values (((stop? resp-json)
                            (org-workspace-host-handle-json-request
                             line session-cache: session-cache)))
                (displayln resp-json)
                (force-output (current-output-port))
                (unless stop? (loop)))))))))
  0)

;;; Executable CLI runner returning integer exit code (`0` = admitted/ok, `2` = Fail-Closed).
;;; Emits canonical `:std/encoding/json` on `current-output-port`.
;;; Subcommands:
;;;   serve-stdio
;;;   inspect            <workspace-root> <entry.org> [signals-csv] [focus-csv]
;;;   sweep              <workspace-root> <entries-csv> <updated-csv>
;;;   recover            <workspace-root> <entry.org> <journal-db-path>
;;;   project-and-commit <workspace-root> <entry.org> <journal-db-path> <request.json>
;;;   apply-edits        <workspace-root> <entry.org> <journal-db-path> <request.json>
;;;   claim              <workspace-root> <entry.org> <journal-db-path> <request.json>
;;;   handover           <workspace-root> <entry.org> <journal-db-path> <request.json>
;;;   fleet-rebase       <workspace-root> <entry.org> <journal-db-path> <request.json>
(def (org-workspace-host-cli-main . args) => :fixnum
  (let* ((cmd (if (pair? args) (car args) ""))
         (rc
          (with-catch
           (lambda (exn)
             (let ((check! (current-execution-progress-check)))
               (when (procedure? check!) (check!)))
             (when (or (heap-overflow-exception? exn)
                       (terminated-thread-exception? exn))
               (raise exn))
             (displayln
              (encode-host-json
               (list->hash-table
                (list (cons "ok" #f)
                      (cons "command" (if (string? cmd) cmd ""))
                      (cons "error" (exception->string exn))
                      (cons "action_authorized" #f)))))
             2)
           (lambda ()
             (cond
              ((equal? cmd "serve-stdio")
               (org-workspace-host-serve-stdio!))
              ((and (equal? cmd "inspect") (>= (length args) 3))
               (let* ((ws (cadr args))
                      (entry (caddr args))
                      (sig-strs (if (>= (length args) 4) (split-csv-nonempty (list-ref args 3)) '()))
                      (sigs (map string->symbol sig-strs))
                      (focus (if (>= (length args) 5) (split-csv-nonempty (list-ref args 4)) '()))
                      (res (org-workspace-host-command
                            'inspect ws entry
                            case-signals: sigs
                            focus-property-ids: focus)))
                 (displayln (.ref res 'json-output))
                 (if (.ref res 'ok?) 0 2)))
              ((and (equal? cmd "inspect-json") (>= (length args) 4))
               (let* ((ws (cadr args))
                      (entry (caddr args))
                      (req (parse-json-object-file (list-ref args 3)))
                      (sigs (map string->symbol (json-opt-string-list req "case_signals")))
                      (focus (json-opt-string-list req "focus_property_ids"))
                      (drills (decode-json-drill-downs req))
                      (ev (decode-json-evidence-list req))
                      (viewer (decode-json-opt-viewer-actor req))
                      (max-bytes (decode-json-opt-max-disclosed-bytes req))
                      (cut-v (json-opt-fixnum req "cut" 1))
                      (res (org-workspace-host-command
                            'inspect ws entry
                            evidence: ev
                            case-signals: sigs
                            focus-property-ids: focus
                            drill-downs: drills
                            viewer-actor-id: viewer
                            max-disclosed-bytes: max-bytes
                            cut: cut-v)))
                 (displayln (.ref res 'json-output))
                 (if (.ref res 'ok?) 0 2)))
              ((and (equal? cmd "sweep") (>= (length args) 4))
               (let* ((ws (cadr args))
                      (entries (split-csv-nonempty (caddr args)))
                      (updated (split-csv-nonempty (list-ref args 3))))
                 (unless (and (pair? entries) (pair? updated))
                   (error "sweep requires non-empty entries-csv and updated-csv"))
                 (let ((res (org-workspace-host-command
                             'sweep-upstream-invalidation ws (car entries)
                             entry-paths: entries
                             updated-paths: updated)))
                   (displayln (.ref res 'json-output))
                   (if (.ref res 'ok?) 0 2))))
              ((and (equal? cmd "recover") (>= (length args) 4))
               (let* ((ws (cadr args))
                      (entry (caddr args))
                      (db-path (list-ref args 3))
                      (j (durable-trunk-open db-path)))
                 (try
                  (let ((res (org-workspace-host-command 'recover ws entry journal: j)))
                    (displayln (.ref res 'json-output))
                    (if (.ref res 'ok?) 0 2))
                  (finally
                   (durable-trunk-close! j)))))
              ((and (member cmd '("project-and-commit" "apply-edits" "claim" "handover" "fleet-rebase"))
                    (>= (length args) 5))
               (let* ((ws (cadr args))
                      (entry (caddr args))
                      (db-path (list-ref args 3))
                      (req (parse-json-object-file (list-ref args 4))))
                 (let-values (((ec jout) (dispatch-json-mutation-request cmd ws entry db-path req)))
                   (displayln jout)
                   ec)))
              (else
               (displayln
                (encode-host-json
                 (list->hash-table
                  (list (cons "ok" #f)
                        (cons "command" (if (string? cmd) cmd ""))
                        (cons "error" "Usage: org-context-host (serve-stdio|inspect|sweep|recover|project-and-commit|apply-edits|claim|handover|fleet-rebase) ...")
                        (cons "action_authorized" #f)))))
               2))))))
    (if (fixnum? rc) (fx+ rc 0) 2)))
