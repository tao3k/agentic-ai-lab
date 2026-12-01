;;; -*- Gerbil -*-
;;; SPDX-FileCopyrightText: 2026 tao3k team and Contributors
;;; SPDX-License-Identifier: Apache-2.0 AND LGPL-2.1-or-later

;;; Post-ReAct Loop Engine Core — Module 2:
;;; Declarative ASCENT Obligation-Fixpoint Reconciler
;;; (`modules/loop-engine/ascent-reconciler.ss`).
;;;
;;; ASCENT *IS* the Loop Engine control plane:
;;; Given an immutable `ObligationGraph`, runs a real `gerbil-ascent`
;;; `relational-program` to simultaneously compute the full fixed-point frontier:
;;;   - `refuted_hypothesis(h)`          (counter-evidence or active defeater)
;;;   - `obligation_unsatisfied(o)`      (transitive closure over dependency DAG!)
;;;   - `discharged_obligation(o)`       (all obligations NOT unsatisfied)
;;;   - `ready_deterministic_task(t)`    (all ready FunFlow tasks -> 0 LLM calls!)
;;;   - `candidate_synthesis_hole(h)`    (unattempted `(hole-id, premise-digest)`)
;;;   - `blocked_on_human(o)`            (defeated, governance-blocked, or exhausted)
;;;   - `quiescent_fixed_point`          (zero ready det tasks & zero ready holes)
;;;
;;; Guarantees:
;;;   1. Strict Deterministic-First Precedence: LLM synthesis holes are NEVER
;;;      selected while `ready-deterministic-tasks` is non-empty (`0 LLM calls`).
;;;   2. Relational `(hole-id, premise-digest)` Idempotence: once attempted,
;;;      ASCENT will NEVER re-select the same hole on unchanged premises.
;;;   3. Competing-Hypothesis Preservation: unrefuted competing hypotheses are
;;;      surfaced as `'open-competition` and NEVER collapsed to a greedy path.

(import (only-in :clan/poo/object .o .ref .slot? object?)
        (only-in :std/list/list filter filter-map append-map every delete-duplicates/hash)
        (only-in :gerbil-ascent/program/api
                 relational-fragment relational-compose relational-export
                 relational-admit relational-solve relational-query)
        "obligation-graph.ss")

(export make-obligation-reconciler-bundle
        extract-reconcile-frontier-from-solution
        ascent-reconcile-frontier)

(def (opt-ref obj key default)
  (if (and (object? obj) (.slot? obj key))
    (.ref obj key)
    default))

(def (index-map (items :~ list?) (id-fn : :procedure))
  (let ((id->idx (make-hash-table))
        (idx->item (make-vector (length items))))
    (let loop ((rest items) (i 1))
      (unless (null? rest)
        (let ((it (car rest)))
          (hash-put! id->idx (id-fn it) i)
          (vector-set! idx->item (- i 1) it)
          (loop (cdr rest) (+ i 1)))))
    (values id->idx idx->item)))

(def (index-strings (ids :~ list?))
  (let* ((uniq (delete-duplicates/hash ids))
         (id->idx (make-hash-table))
         (idx->id (make-vector (length uniq))))
    (let loop ((rest uniq) (i 1))
      (unless (null? rest)
        (let ((s (car rest)))
          (hash-put! id->idx s i)
          (vector-set! idx->id (- i 1) s)
          (loop (cdr rest) (+ i 1)))))
    (values id->idx idx->id)))

;;; Builds a first-class composable `gerbil-ascent` `relational-fragment` bundle
;;; for `ObligationGraph` fixed-point reconciliation, enforcing inside Datalog:
;;;   1. Arbitrary-depth transitive premise retraction (`retracted_ev`)
;;;   2. Endorsement + Evidence Authority Floor (`insufficient_rank`, `ev_satisfies_ob`)
;;;   3. Transitive obligation unsatisfaction over dependency DAG (`obligation_unsatisfied`)
;;;   4. Stratified discharge (`discharged_obligation`) & human-block derivation (`blocked_on_human`)
;;;   5. Deterministic-first FunFlow frontier & idempotent SynthesisHole readiness
(def (make-obligation-reconciler-bundle (graph :~ obligation-graph?))
  (let* ((obs (.ref graph 'obligations))
         (hyps (.ref graph 'hypotheses))
         (all-ev (.ref graph 'evidence))
         (live-ev (obligation-graph-live-evidence graph))
         (tasks (.ref graph 'det-tasks))
         (holes (.ref graph 'synthesis-holes))
         (completed (.ref graph 'completed-tasks))
         (gov-healthy? (and (.ref graph 'cedar-grant-live?)
                            (.ref graph 'mcp-manifest-healthy?)))
         (live-ev-ids (map (lambda (e) (.ref e 'evidence-id)) live-ev))
         (all-ev-ids
          (append
           (map (lambda (e) (.ref e 'evidence-id)) all-ev)
           (append-map (lambda (e) (.ref e 'premise-ids)) all-ev)
           (append-map (lambda (o) (.ref o 'required-evidence-ids)) obs)
           (append-map (lambda (h) (.ref h 'contradicting-evidence-ids)) hyps))))
    (let-values (((ob->i i->ob) (index-map obs (lambda (o) (.ref o 'obligation-id))))
                 ((hyp->i i->hyp) (index-map hyps (lambda (h) (.ref h 'hypothesis-id))))
                 ((ev->i i->ev) (index-strings all-ev-ids))
                 ((task->i i->task) (index-map tasks (lambda (t) (.ref t 'task-id))))
                 ((hole->i i->hole) (index-map holes (lambda (h) (.ref h 'hole-id)))))
      (let* ((ob-node-rows (map (lambda (o) (list (hash-get ob->i (.ref o 'obligation-id)))) obs))
             (ob-req-ev-rows
              (append-map
               (lambda (o)
                 (let ((oi (hash-get ob->i (.ref o 'obligation-id)))
                       (min-r (evidence-authority-rank (opt-ref o 'min-trust-role 'observed-fact))))
                   (filter-map (lambda (eid)
                                 (let ((ei (hash-get ev->i eid)))
                                   (and ei (list oi ei min-r))))
                               (.ref o 'required-evidence-ids))))
               obs))
             (ev-fact-rows
              (filter-map
               (lambda (e)
                 (let ((ei (hash-get ev->i (.ref e 'evidence-id)))
                       (r (evidence-authority-rank (.ref e 'origin-tier)))
                       (end-bit (if (eq? (.ref e 'endorsed?) #t) 1 0)))
                   (and ei (list ei r end-bit))))
               all-ev))
             (direct-retracted-rows
              (filter-map
               (lambda (e)
                 (and (.ref e 'retracted?)
                      (let ((ei (hash-get ev->i (.ref e 'evidence-id))))
                        (and ei (list ei)))))
               all-ev))
             (ev-premise-rows
              (append-map
               (lambda (e)
                 (let ((ei (hash-get ev->i (.ref e 'evidence-id))))
                   (filter-map (lambda (pid)
                                 (let ((pi (hash-get ev->i pid)))
                                   (and ei pi (list ei pi))))
                               (.ref e 'premise-ids))))
               all-ev))
             (ob-defeater-rows
              (filter-map (lambda (o)
                            (and (pair? (.ref o 'active-defeaters))
                                 (list (hash-get ob->i (.ref o 'obligation-id)))))
                          obs))
             (ob-dep-rows
              (append-map
               (lambda (o)
                 (let ((oi (hash-get ob->i (.ref o 'obligation-id))))
                   (filter-map (lambda (dep-id)
                                 (let ((di (hash-get ob->i dep-id)))
                                   (and di (list oi di))))
                               (.ref o 'depends-on))))
               obs))
             (hyp-counter-rows
              (append-map
               (lambda (h)
                 (let ((hi (hash-get hyp->i (.ref h 'hypothesis-id))))
                   (filter-map (lambda (eid)
                                 (let ((ei (hash-get ev->i eid)))
                                   (and ei (list hi ei))))
                               (.ref h 'contradicting-evidence-ids))))
               hyps))
             (hyp-defeater-rows
              (filter-map (lambda (h)
                            (and (pair? (.ref h 'active-defeaters))
                                 (list (hash-get hyp->i (.ref h 'hypothesis-id)))))
                          hyps))
             (det-task-rows
              (filter-map (lambda (t)
                            (let ((ti (hash-get task->i (.ref t 'task-id)))
                                  (oi (hash-get ob->i (.ref t 'obligation-id))))
                              (and ti oi (list ti oi))))
                          tasks))
             (task-ready-rows
              (filter-map
               (lambda (t)
                 (let* ((tid (.ref t 'task-id))
                        (ti (hash-get task->i tid))
                        (pdig (obligation-graph-premise-digest graph (.ref t 'obligation-id) (.ref t 'premise-ids)))
                        (inputs-ok? (every (lambda (eid) (member eid live-ev-ids))
                                           (.ref t 'required-evidence-ids)))
                        (output-missing? (not (member (.ref t 'produces-evidence-id) live-ev-ids)))
                        (not-done? (and output-missing?
                                        (not (member (cons tid pdig) completed)))))
                   (and ti inputs-ok? not-done? (list ti))))
               tasks))
             (synth-hole-rows
              (filter-map (lambda (h)
                            (let ((hi (hash-get hole->i (.ref h 'hole-id)))
                                  (oi (hash-get ob->i (.ref h 'obligation-id))))
                              (and hi oi (list hi oi))))
                          holes))
             (hole-unattempted-rows
              (filter-map (lambda (h)
                            (and (not (obligation-graph-hole-attempted? graph h))
                                 (list (hash-get hole->i (.ref h 'hole-id)))))
                          holes))
             (hole-attempted-rows
              (filter-map (lambda (h)
                            (and (obligation-graph-hole-attempted? graph h)
                                 (list (hash-get hole->i (.ref h 'hole-id)))))
                          holes))
             (gov-rows (if gov-healthy? '((1)) '()))
             (frag
              (relational-fragment
               (import)
               (source
                (ob_node (o) ob-node-rows)
                (ob_required_ev (o e min_r) ob-req-ev-rows)
                (evidence_fact (e rank endorsed) ev-fact-rows)
                (direct_retracted (e) direct-retracted-rows)
                (ev_premise (e p) ev-premise-rows)
                (ob_has_defeater (o) ob-defeater-rows)
                (ob_dep (o dep) ob-dep-rows)
                (hyp_counter_ev (h e) hyp-counter-rows)
                (hyp_has_defeater (h) hyp-defeater-rows)
                (det_task (t o) det-task-rows)
                (task_eligible (t) task-ready-rows)
                (synth_hole (h o) synth-hole-rows)
                (hole_unattempted (h) hole-unattempted-rows)
                (hole_attempted (h) hole-attempted-rows)
                (gov_healthy (g) gov-rows))
               (private
                (retracted_ev (e))
                (insufficient_rank (o e))
                (live_evidence (e))
                (ev_satisfies_ob (o e))
                (ob_missing_ev (o))
                (refuted_hypothesis (h))
                (obligation_unsatisfied (o))
                (discharged_obligation (o))
                (ready_deterministic_task (t))
                (candidate_synthesis_hole (h))
                (exhausted_hole_obligation (o))
                (blocked_on_human (o)))
               (export
                (ob_node ob_node)
                (retracted_ev retracted_ev)
                (insufficient_rank insufficient_rank)
                (live_evidence live_evidence)
                (ev_satisfies_ob ev_satisfies_ob)
                (ob_missing_ev ob_missing_ev)
                (refuted_hypothesis refuted_hypothesis)
                (obligation_unsatisfied obligation_unsatisfied)
                (discharged_obligation discharged_obligation)
                (ready_deterministic_task ready_deterministic_task)
                (candidate_synthesis_hole candidate_synthesis_hole)
                (exhausted_hole_obligation exhausted_hole_obligation)
                (blocked_on_human blocked_on_human))
               ;; Stratum 0: Transitive premise retraction & authority floor check
               (rule (retracted_ev ?e) (direct_retracted ?e))
               (rule (retracted_ev ?e) (ev_premise ?e ?p) (retracted_ev ?p))
               (rule (insufficient_rank ?o ?e)
                     (ob_required_ev ?o ?e ?min_r)
                     (evidence_fact ?e ?ev_r 1)
                     (where (< ?ev_r ?min_r)))
               ;; Stratum 1: Live endorsed evidence & authority-qualified satisfaction
               (rule (live_evidence ?e)
                     (evidence_fact ?e ?_ 1)
                     (not (retracted_ev ?e)))
               (rule (ev_satisfies_ob ?o ?e)
                     (ob_required_ev ?o ?e ?_)
                     (evidence_fact ?e ?_ 1)
                     (not (retracted_ev ?e))
                     (not (insufficient_rank ?o ?e)))
               (rule (refuted_hypothesis ?h) (hyp_counter_ev ?h ?e) (live_evidence ?e))
               (rule (refuted_hypothesis ?h) (hyp_has_defeater ?h))
               ;; Stratum 2: Missing/unqualified evidence & transitive obligation DAG
               (rule (ob_missing_ev ?o)
                     (ob_required_ev ?o ?e ?_)
                     (not (ev_satisfies_ob ?o ?e)))
               (rule (obligation_unsatisfied ?o) (ob_missing_ev ?o))
               (rule (obligation_unsatisfied ?o) (ob_has_defeater ?o))
               (rule (obligation_unsatisfied ?o) (ob_dep ?o ?dep) (obligation_unsatisfied ?dep))
               ;; Stratum 3: Stratified discharge, deterministic frontier, holes & human blocks
               (rule (discharged_obligation ?o)
                     (ob_node ?o)
                     (not (obligation_unsatisfied ?o)))
               (rule (ready_deterministic_task ?t)
                     (det_task ?t ?o)
                     (obligation_unsatisfied ?o)
                     (task_eligible ?t)
                     (gov_healthy 1))
               (rule (candidate_synthesis_hole ?h)
                     (synth_hole ?h ?o)
                     (obligation_unsatisfied ?o)
                     (hole_unattempted ?h)
                     (gov_healthy 1))
               (rule (exhausted_hole_obligation ?o)
                     (synth_hole ?h ?o)
                     (obligation_unsatisfied ?o)
                     (hole_attempted ?h))
               (rule (blocked_on_human ?o)
                     (obligation_unsatisfied ?o)
                     (not (gov_healthy 1)))
               (rule (blocked_on_human ?o)
                     (obligation_unsatisfied ?o)
                     (ob_has_defeater ?o))
               (rule (blocked_on_human ?o)
                     (exhausted_hole_obligation ?o)))))
        (.o (kind := 'agentic-ai-lab.graph-engine.obligation-reconciler-bundle.v1)
            (graph)
            (fragment := frag)
            (gov-healthy?)
            (ob->i) (i->ob)
            (hyp->i) (i->hyp)
            (ev->i) (i->ev)
            (task->i) (i->task)
            (hole->i) (i->hole))))))

(def (extract-reconcile-frontier-from-solution bundle solution)
  (let* ((graph (.ref bundle 'graph))
         (frag (.ref bundle 'fragment))
         (gov-healthy? (.ref bundle 'gov-healthy?))
         (hyps (.ref graph 'hypotheses))
         (hyp->i (.ref bundle 'hyp->i))
         (i->ob (.ref bundle 'i->ob))
         (i->hyp (.ref bundle 'i->hyp))
         (i->ev (.ref bundle 'i->ev))
         (i->task (.ref bundle 'i->task))
         (i->hole (.ref bundle 'i->hole))
         (refuted-idx (map car (relational-query solution frag 'refuted_hypothesis)))
         (unsat-idx (list-sort < (map car (relational-query solution frag 'obligation_unsatisfied))))
         (disch-idx (list-sort < (map car (relational-query solution frag 'discharged_obligation))))
         (ready-det-idx (list-sort < (map car (relational-query solution frag 'ready_deterministic_task))))
         (cand-hole-idx (list-sort < (map car (relational-query solution frag 'candidate_synthesis_hole))))
         (blocked-idx (list-sort < (map car (relational-query solution frag 'blocked_on_human))))
         (insuff-rows (relational-query solution frag 'insufficient_rank))
         (retracted-idx (list-sort < (map car (relational-query solution frag 'retracted_ev))))
         (refuted-hyps (map (lambda (i) (vector-ref i->hyp (- i 1))) refuted-idx))
         (unrefuted-hyps
          (filter (lambda (h) (not (member (hash-get hyp->i (.ref h 'hypothesis-id)) refuted-idx)))
                  hyps))
         (unsat-obs (map (lambda (i) (vector-ref i->ob (- i 1))) unsat-idx))
         (discharged-obs (map (lambda (i) (vector-ref i->ob (- i 1))) disch-idx))
         (ready-det-tasks (map (lambda (i) (vector-ref i->task (- i 1))) ready-det-idx))
         (cand-holes (map (lambda (i) (vector-ref i->hole (- i 1))) cand-hole-idx))
         (blocked-on-human-obs (map (lambda (i) (vector-ref i->ob (- i 1))) blocked-idx))
         (rejected-authority
          (map (lambda (r)
                 (cons (.ref (vector-ref i->ob (- (car r) 1)) 'obligation-id)
                       (vector-ref i->ev (- (cadr r) 1))))
               insuff-rows))
         (retracted-ev-ids (map (lambda (i) (vector-ref i->ev (- i 1))) retracted-idx))
         ;; Strict Deterministic-First Precedence (Slice 57 Lean theorem):
         ;; LLM synthesis holes are NEVER exposed when deterministic FunFlow work is ready!
         (selected-holes (if (null? ready-det-tasks) cand-holes '()))
         (epistemic-status
          (cond
           ((null? unrefuted-hyps) 'none-active)
           ((null? (cdr unrefuted-hyps)) 'single-unrefuted)
           (else 'open-competition)))
         (frontier-mode
          (cond
           ((not gov-healthy?) 'blocked-on-governance)
           ((pair? ready-det-tasks) 'dispatch-deterministic-funflow)
           ((pair? selected-holes) 'invoke-typed-synthesis-oracle)
           (else 'quiescent-fixed-point)))
         (quiescent? (eq? frontier-mode 'quiescent-fixed-point)))
    (.o (kind := 'agentic-ai-lab.loop-engine.ascent-reconcile-frontier.v1)
        (cut := (.ref graph 'cut))
        (frontier-mode)
        (quiescent?)
        (governance-healthy? := gov-healthy?)
        (discharged-obligations := discharged-obs)
        (unsatisfied-obligations := unsat-obs)
        (blocked-on-human-obligations := blocked-on-human-obs)
        (rejected-authority-evidence := rejected-authority)
        (retracted-evidence-ids := retracted-ev-ids)
        (refuted-hypotheses := refuted-hyps)
        (unrefuted-hypotheses := unrefuted-hyps)
        (epistemic-competition-status := epistemic-status)
        (ready-deterministic-tasks := ready-det-tasks)
        (ready-synthesis-holes := selected-holes)
        (action-authorized? := #f))))

(def (ascent-reconcile-frontier (graph :~ obligation-graph?))
  (let* ((bundle (make-obligation-reconciler-bundle graph))
         (composed (relational-compose (list (.ref bundle 'fragment)) 1024 4096 4096))
         (solution (relational-solve (relational-admit composed))))
    (extract-reconcile-frontier-from-solution bundle solution)))
