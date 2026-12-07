;;; -*- Gerbil -*-
;;; SPDX-FileCopyrightText: 2026 tao3k team and Contributors
;;; SPDX-License-Identifier: Apache-2.0 AND LGPL-2.1-or-later

;;; Fail-Closed JSON Wire Decoders, Persistent JSON-Lines `serve-stdio` Host
;;; & CLI Main (`org-workspace-rpc.ss`, Lean 4 Slices 67–74).

(import (only-in :clan/poo/object .o .ref .slot? object?)
        (only-in :clan/poo/type define-type Type. Record String Bool List)
        (only-in :std/encoding/json
                 string->json
                 make-JSONReadOptions
                 current-json-read-options)
        (only-in :std/error exception->string)
        (only-in :std/list/list every)
        (only-in :std/misc/ports read-file-string)
        (only-in :std/string/misc string-trim)
        (only-in :tao3k/yuanxu/ops/progress current-execution-progress-check)
        (only-in :tao3k/agentic-ai-lab/modules/evidence-assessment/hypothesis-governance-base
                 NonEmptyString NonNegInt JsonValue make-enum-type)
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

(define-type (WireFixnum @ Type.)
  .element?: (lambda (x) (and (exact-integer? x) (fixnum? x)))
  .<-json: (lambda (x)
             (unless (and (exact-integer? x) (fixnum? x))
               (error "Expected integer value" x))
             (fx+ x 0)))

(define-type (WirePosFixnum @ WireFixnum)
  .element?: (lambda (x) (and (exact-integer? x) (fixnum? x) (fx>= x 1))))

(def TrustRoleWireType
  (make-enum-type '(model-proposal observed-fact user-intent)))

(def NonEmptyStringListWireType
  (.o (:: self (List NonEmptyString))
      .element?: (lambda (xs) (and (list? xs) (pair? xs) (every (lambda (s) (and (string? s) (> (string-length (string-trim s)) 0))) xs)))))

(def EvidenceFactWireContract
  (Record
   evidence-id: [NonEmptyString]
   payload: [String optional: #t]
   origin-tier: [TrustRoleWireType]
   endorsed: [Bool optional: #t]
   retracted: [Bool optional: #t]))

(def BitemporalMutationWireContract
  (Record
   id: [NonEmptyString]
   subject: [NonEmptyString]
   valid-time: [WireFixnum]
   knowledge-time: [WireFixnum]
   clock-domain: [String optional: #t]))

(def SetTodoEditOpWireContract
  (Record op: [NonEmptyString] target-id: [NonEmptyString] keyword: [NonEmptyString]))

(def UpsertPropertiesEditOpWireContract
  (Record op: [NonEmptyString] target-id: [NonEmptyString] properties: [JsonValue]))

(def DeletePropertiesEditOpWireContract
  (Record op: [NonEmptyString] target-id: [NonEmptyString] keys: [NonEmptyStringListWireType]))

(def SetCheckboxEditOpWireContract
  (Record op: [NonEmptyString] target-id: [NonEmptyString] item-index: [NonNegInt] checked: [Bool]))

(def AppendSectionEditOpWireContract
  (Record
   op: [NonEmptyString]
   level: [WirePosFixnum]
   title: [NonEmptyString]
   todo: [JsonValue optional: #t]
   properties: [JsonValue optional: #t]
   body: [String optional: #t]))

;;; Strict Fail-Closed trust-role decoder (Lean 4 Slice 67 Section 1).
;;; Unknown roles NEVER silently default to any authority tier!
(def (decode-json-trust-role raw)
  (cond
   ((equal? raw "model-proposal") 'model-proposal)
   ((equal? raw "observed-fact") 'observed-fact)
   ((equal? raw "user-intent") 'user-intent)
   (else (error "Unknown trust role in Org-Context JSON request" raw))))

(def (decode-json-evidence-fact obj)
  (let ((rec (decode-json-proto-into
              EvidenceFactWireContract
              (.o payload: "verified-evidence" endorsed: #t retracted: #f)
              obj
              source: "evidence_fact"
              strip-transport?: #f)))
    (make-evidence-fact (.ref rec 'evidence-id)
                        (.ref rec 'payload)
                        origin-tier: (.ref rec 'origin-tier)
                        endorsed?: (.ref rec 'endorsed)
                        retracted?: (.ref rec 'retracted))))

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

;;; Strict Fail-Closed Orgize `org-edit-op?` decoder via Core `json-proto` (Slice 67).
(def (decode-json-org-edit-op obj)
  (unless (hash-table? obj)
    (error "Org edit op must be a JSON object" obj))
  (let ((op (json-req-string obj "op")))
    (cond
     ((equal? op "set-todo")
      (let ((rec (decode-json-proto-into SetTodoEditOpWireContract (.o) obj
                                         source: "org_edit_op.set_todo" strip-transport?: #f)))
        (org-edit-set-todo (.ref rec 'target-id) (.ref rec 'keyword))))
     ((equal? op "upsert-properties")
      (let ((rec (decode-json-proto-into UpsertPropertiesEditOpWireContract (.o) obj
                                         source: "org_edit_op.upsert_properties" strip-transport?: #f)))
        (org-edit-upsert-properties (.ref rec 'target-id)
                                    (decode-json-properties-alist (.ref rec 'properties))
                                    #f)))
     ((equal? op "delete-properties")
      (let ((rec (decode-json-proto-into DeletePropertiesEditOpWireContract (.o) obj
                                         source: "org_edit_op.delete_properties" strip-transport?: #f)))
        (org-edit-delete-properties (.ref rec 'target-id) (.ref rec 'keys))))
     ((equal? op "set-checkbox")
      (let ((rec (decode-json-proto-into SetCheckboxEditOpWireContract (.o) obj
                                         source: "org_edit_op.set_checkbox" strip-transport?: #f)))
        (org-edit-set-checkbox (.ref rec 'target-id) (.ref rec 'item-index) (.ref rec 'checked))))
     ((equal? op "append-section")
      (let* ((rec (decode-json-proto-into
                   AppendSectionEditOpWireContract
                   (.o todo: #f properties: #f body: "")
                   obj
                   source: "org_edit_op.append_section" strip-transport?: #f))
             (todo-v (.ref rec 'todo))
             (todo (cond ((not todo-v) #f)
                         ((string? todo-v) todo-v)
                         (else (error "append-section todo must be string or null" todo-v))))
             (props-v (.ref rec 'properties))
             (props (if props-v (decode-json-properties-alist props-v) '())))
        (org-edit-append-section
         (make-org-section-spec (.ref rec 'level) (.ref rec 'title)
                                todo: todo properties: props body: (.ref rec 'body)))))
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
             (let ((rec (decode-json-proto-into
                         BitemporalMutationWireContract
                         (.o clock-domain: +default-org-bitemporal-clock-domain+)
                         obj
                         source: "bitemporal_mutation"
                         strip-transport?: #f)))
               (make-org-bitemporal-mutation
                (.ref rec 'id) (.ref rec 'subject)
                (.ref rec 'valid-time) (.ref rec 'knowledge-time)
                clock-domain: (.ref rec 'clock-domain))))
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

(def (with-cli-journal-actor db-path task-id wt epoch entry thunk)
  (let ((actor (make-cli-host-actor task-id wt epoch))
        (j (durable-trunk-open db-path)))
    (let-values (((cedar nono) (make-cli-cedar-and-nono task-id entry)))
      (try
       (let ((res (thunk j actor cedar nono)))
         (values (if (.ref res 'ok?) 0 2) (.ref res 'json-output)))
       (finally (durable-trunk-close! j))))))

(def (dispatch-json-mutation-request
      cmd ws entry db-path req
      session-cache: (session-cache #f))
  (cond
   ((equal? cmd "project-and-commit")
    (with-cli-journal-actor
     db-path
     (json-opt-string req "task_id" "cli-project-actor")
     (json-opt-string req "worktree" "wt/cli")
     (json-opt-fixnum req "fencing_epoch" 1)
     entry
     (lambda (j actor cedar nono)
       (org-workspace-host-command
        'project-and-commit ws entry
        journal: j actor: actor cedar-handoff: cedar sandbox-admission: nono
        evidence: (decode-json-evidence-list req)
        case-signals: (map string->symbol (json-opt-string-list req "case_signals"))
        focus-property-ids: (json-opt-string-list req "focus_property_ids")
        proposer-role: (decode-json-trust-role (json-opt-string req "proposer_role" "observed-fact"))
        cut: (json-opt-fixnum req "cut" 1)
        ledger-mode: (decode-json-ledger-mode req)
        query-valid-time: (decode-json-opt-fixnum req "valid_time")
        query-knowledge-time: (decode-json-opt-fixnum req "knowledge_time")
        bitemporal-mutations: (decode-json-bitemporal-mutations req)
        session-cache: session-cache))))
   ((equal? cmd "apply-edits")
    (with-cli-journal-actor
     db-path
     (json-opt-string req "task_id" "cli-edit-actor")
     (json-opt-string req "worktree" "wt/cli")
     (json-opt-fixnum req "fencing_epoch" 1)
     entry
     (lambda (j actor cedar nono)
       (org-workspace-host-command
        'apply-edits ws entry
        journal: j actor: actor cedar-handoff: cedar sandbox-admission: nono
        evidence: (decode-json-evidence-list req)
        case-signals: (map string->symbol (json-opt-string-list req "case_signals"))
        focus-property-ids: (json-opt-string-list req "focus_property_ids")
        proposer-role: (decode-json-trust-role (json-opt-string req "proposer_role" "model-proposal"))
        cut: (json-opt-fixnum req "cut" 1)
        edit-ops: (decode-json-edit-ops-list req)
        session-cache: session-cache))))
   ((equal? cmd "claim")
    (let* ((actor-id (json-req-string req "actor_id"))
           (wt (json-opt-string req "worktree" "wt/cli")))
      (with-cli-journal-actor
       db-path (json-opt-string req "task_id" actor-id) wt 1 entry
       (lambda (j actor cedar nono)
         (org-workspace-host-command
          'claim ws entry
          journal: j actor: actor
          node-id: (json-req-string req "node_id") actor-id: actor-id worktree: wt
          lease-epoch: (json-opt-fixnum req "lease_epoch" 1)
          now: (json-opt-fixnum req "now" 0) ttl: (json-opt-fixnum req "ttl" 120)
          proposer-role: (decode-json-trust-role (json-opt-string req "proposer_role" "observed-fact"))
          cedar-handoff: cedar sandbox-admission: nono
          session-cache: session-cache)))))
   ((equal? cmd "handover")
    (let* ((from-id (json-req-string req "from_actor_id"))
           (wt (json-opt-string req "worktree" "wt/cli")))
      (with-cli-journal-actor
       db-path (json-opt-string req "task_id" from-id) wt 1 entry
       (lambda (j actor cedar nono)
         (org-workspace-host-command
          'handover ws entry
          journal: j actor: actor
          node-id: (json-req-string req "node_id")
          from-actor-id: from-id next-actor-id: (json-req-string req "next_actor_id")
          worktree: wt lease-epoch: (json-opt-fixnum req "lease_epoch" 2)
          custody-oid: (json-opt-string req "custody_oid" "custody:transfer")
          now: (json-opt-fixnum req "now" 0) ttl: (json-opt-fixnum req "ttl" 120)
          proposer-role: (decode-json-trust-role (json-opt-string req "proposer_role" "observed-fact"))
          cedar-handoff: cedar sandbox-admission: nono
          session-cache: session-cache)))))
   ((equal? cmd "fleet-rebase")
    (let* ((coord-id (json-opt-string req "coordinator_id" "cli-fleet-coord"))
           (raw-props (hash-get req "proposals"))
           (_ (unless (list? raw-props)
                (error "fleet-rebase requires JSON proposals array" raw-props)))
           (decoded-pairs
            (map (lambda (pobj)
                   (unless (hash-table? pobj)
                     (error "Fleet proposal must be a JSON object" pobj))
                   (let* ((tid (json-req-string pobj "task_id"))
                          (wt (json-opt-string pobj "worktree" "wt/worker"))
                          (ep (json-opt-fixnum pobj "fencing_epoch" 1))
                          (blayer (hash-get pobj "base_layer_digest")))
                     (cons (make-org-worktree-writeback-proposal
                            (json-req-string pobj "actor_id") tid wt ep entry
                            (json-req-string pobj "base_doc_digest")
                            (decode-json-edit-ops-list pobj)
                            proposer-role: (decode-json-trust-role (json-opt-string pobj "proposer_role" "observed-fact"))
                            base-layer-digest: (and (string? blayer) blayer))
                           (make-cli-host-actor tid wt ep))))
                 raw-props)))
      (with-cli-journal-actor
       db-path coord-id "wt/coord" 1 entry
       (lambda (j coord cedar nono)
         (org-workspace-host-command
          'fleet-rebase-and-commit ws entry
          journal: j actor: coord
          proposals: (map car decoded-pairs) live-actors: (map cdr decoded-pairs)
          evidence: (decode-json-evidence-list req)
          now: (json-opt-fixnum req "now" 0)
          proposer-role: (decode-json-trust-role (json-opt-string req "max_proposer_role" "observed-fact"))
          cedar-handoff: cedar sandbox-admission: nono
          session-cache: session-cache)))))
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
          ((member cmd +workspace-handover-rpc-commands+)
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
