;;; -*- Gerbil -*-
;;; SPDX-FileCopyrightText: 2026 tao3k team and Contributors
;;; SPDX-License-Identifier: Apache-2.0 AND LGPL-2.1-or-later

;;; Native `:gerbil-ascent` Dusa Finite-Choice (`arXiv:2405.19040v3`) World Solver
;;; & Proof-Carrying `OrgTableSpec` Receipt Projector
;;; (`modules/ai-agentic-context/features/ontology/ascent-ontology-choice.ss`).
;;;   - Lowers native `(choice attr (k ... v))`, `(rule (closed (attr ?k) (?v ...)) ...)`,
;;;     empty-offer world refutation `(rule (closed (attr ?k) ()) ...)`, and
;;;     `(rule (open (attr ?k) ?v) ...)` directly to `lower-relational-choice-program`
;;;     + `relational-choice-solve` with `provenance?: #t` derivation witnesses!
;;;   - Projects Dusa Forced Deductions, Empty-Offer Vetoes, Why-Not Nonmembership
;;;     Proofs, and Open Competing Unfold Worlds into a native `OrgTableSpec`!

(import (only-in :std/list/list filter delete-duplicates/hash)
        (only-in :std/string/misc string-join)
        :gerbil-ascent/program/api
        (only-in :gerbil-ascent/program/scheme-checked
                 relational-source relational-with-role)
        (only-in :gerbil-ascent/program/scheme-choice
                 make-relational-choice-head
                 lower-relational-choice-program)
        (only-in "../../org-table-spec.ss"
                 make-org-table-spec format-org-table)
        "ascent-ontology-dsl.ss"
        "ascent-ontology-compiler.ss")

(export
  (struct-out ascent-ontology-choice-model)
  (struct-out ascent-ontology-choice-receipt)
  solve-ascent-ontology-finite-choice
  ontology-proofs->org-table-spec
  format-ontology-proofs-org-table)

(declare (block) (standard-bindings) (extended-bindings))

(defstruct ascent-ontology-choice-model
  ((assignments : :list)   ;; `((attr-sym key-strs ... val-str) ...)`
   (provenance  : :list))  ;; detached Dusa derivation steps (`(deduction|branch row)`)
  transparent: #t final: #t)

(defstruct ascent-ontology-choice-receipt
  ((admitted?         : :boolean)
   (budget-exhausted? : :boolean)
   (model-count       : :fixnum)
   (forced-deductions : :list)
   (open-competitions : :list)   ;; `((attr-sym key-strs ... (cand1 cand2 ...)) ...)`
   (empty-offer-count : :fixnum)
   (models            : :list)
   (diagnostic        : :string))
  transparent: #t final: #t)

(def (solve-ascent-ontology-finite-choice
       (spec : ascent-ontology-spec)
       source-facts:       (sfacts : :list := '())
       extra-choice-rules: (xcrules : :list := '())
       state-budget:       (budget : :fixnum := 64)) => ascent-ontology-choice-receipt
  (let* ((s2n (make-hash-table))
         (n2s (make-hash-table-eqv))
         (nid 281474976710656)
         (intern! (lambda (x)
                    (if (or (exact-integer? x) (boolean? x) (char? x)) x
                      (let ((str (if (string? x) x (symbol->string x))))
                        (or (hash-get s2n str)
                            (let ((n nid))
                              (set! nid (+ nid 1))
                              (hash-put! s2n str n)
                              (hash-put! n2s n str)
                              n))))))
         (decode (lambda (v) (hash-ref n2s v v)))
         (ch-decls (ascent-ontology-spec-choices spec))
         (all-crules (append (ascent-ontology-spec-choice-rules spec) xcrules))
         (empty-vetos (length (filter (lambda (cr)
                                        (and (eq? (dusa-choice-rule-spec-kind cr) 'closed)
                                             (null? (dusa-choice-rule-spec-offer-terms cr))))
                                      all-crules))))
    (if (null? all-crules)
      (make-ascent-ontology-choice-receipt #t #f 0 '() '() 0 '() "")
      (with-catch
        (lambda (e)
          (if (RelationalChoiceLimit? e)
            (make-ascent-ontology-choice-receipt #t #t 0 '() '() empty-vetos '() "finite-choice-budget-exhausted")
            (make-ascent-ontology-choice-receipt #f #f 0 '() '() empty-vetos '()
              (call-with-output-string "" (lambda (p) (display e p))))))
        (lambda ()
          (let* ((rel-ht (make-hash-table-eq))
                 (src-rels
                  (map (lambda (entry)
                         (let* ((rname (car entry)) (arity (cadr entry))
                                (rows (map (lambda (row) (map intern! row)) (caddr entry))))
                           (hash-put! rel-ht rname arity)
                           (relational-source rname arity rows)))
                       sfacts))
                 (choice-names (delete-duplicates/hash (map dusa-choice-rule-spec-choice-attr all-crules)))
                 (choice-rels
                  (filter (lambda (x) x)
                    (map (lambda (cname)
                           (if (hash-key? rel-ht cname) #f
                             (let* ((decl (assq cname ch-decls))
                                    (cr0  (let lp ((cs all-crules))
                                            (cond ((null? cs) #f)
                                                  ((eq? (dusa-choice-rule-spec-choice-attr (car cs)) cname) (car cs))
                                                  (else (lp (cdr cs))))))
                                    (ar   (cond (decl (length (cadr decl)))
                                                (cr0  (fx+ 1 (length (dusa-choice-rule-spec-key-terms cr0))))
                                                (else 2))))
                               (hash-put! rel-ht cname ar)
                               (relational-source cname ar '()))))
                         choice-names)))
                 (pos-irules
                  (filter
                    (lambda (ir)
                      (let ((hd (cadr ir)) (bds (cddr ir)))
                        (and (not (memq (car hd) choice-names))
                             (let lp ((bs bds))
                               (or (null? bs)
                                   (and (pair? (car bs))
                                        (not (memq (caar bs) '(not reduce where compute)))
                                        (lp (cdr bs))))))))
                    (ascent-ontology-spec-rules spec)))
                 (derived-rels '())
                 (pos-rules
                  (map (lambda (ir)
                         (let* ((hd (cadr ir)) (bds (cddr ir))
                                (hname (car hd)) (har (length (cdr hd))))
                           (unless (hash-key? rel-ht hname)
                             (hash-put! rel-ht hname har)
                             (set! derived-rels
                               (cons (relational-with-role (relational-source hname har '()) 'derived)
                                     derived-rels)))
                           (gerbil-ascent-rule
                             (list (ascent-ontology-lower-atom hd intern!))
                             (map (lambda (b) (ascent-ontology-lower-atom b intern!)) bds))))
                       pos-irules))
                 (stub-rels '())
                 (stub-names '())
                 (ensure-body-rel!
                  (lambda (atom)
                    (when (and (pair? atom) (symbol? (car atom)) (not (hash-key? rel-ht (car atom))))
                      (let ((rn (car atom)) (ar (length (cdr atom))))
                        (hash-put! rel-ht rn ar)
                        (set! stub-names (cons rn stub-names))
                        (set! stub-rels (cons (relational-source rn ar '()) stub-rels))))))
                 (_ (begin
                      (for-each (lambda (ir) (for-each ensure-body-rel! (cddr ir))) pos-irules)
                      (for-each (lambda (cr) (for-each ensure-body-rel! (dusa-choice-rule-spec-body-forms cr))) all-crules)))
                 (base-prog
                  (gerbil-ascent-program
                    (append src-rels (reverse stub-rels) choice-rels (reverse derived-rels))
                    pos-rules 8192 32768 32768
                    (append (map car sfacts) (reverse stub-names) choice-names)))
                 (cheads
                  (map (lambda (cr)
                         (let ((bds (dusa-choice-rule-spec-body-forms cr)))
                           (make-relational-choice-head
                             (dusa-choice-rule-spec-kind cr)
                             (dusa-choice-rule-spec-choice-attr cr)
                             (map (lambda (k) (ascent-ontology-lower-term k intern!))
                                  (dusa-choice-rule-spec-key-terms cr))
                             (map (lambda (v) (ascent-ontology-lower-term v intern!))
                                  (dusa-choice-rule-spec-offer-terms cr))
                             (map (lambda (b) (ascent-ontology-lower-atom b intern!)) bds)
                             (vector (vector (list 'ontology) (dusa-choice-rule-spec-clause-idx cr))
                                     (map (lambda (_) #f) bds)))))
                       all-crules))
                 (cprog (lower-relational-choice-program base-prog choice-names cheads))
                 (sols  (relational-choice-solve cprog state-budget: budget))
                 (models
                  (map (lambda (sol)
                         (let ((assigns '()) (provs '()))
                           (for-each
                             (lambda (cn)
                               (for-each (lambda (row)
                                           (set! assigns (cons (cons cn (map decode row)) assigns)))
                                         (relational-program-query sol cn))
                               (for-each (lambda (step)
                                           (set! provs (cons (list (car step)
                                                                   (cons (caadr step) (map decode (cdadr step))))
                                                             provs)))
                                         (relational-program-query sol cn provenance?: #t)))
                             choice-names)
                           (make-ascent-ontology-choice-model (reverse assigns) (reverse provs))))
                       sols))
                 (forced
                  (if (null? models) '()
                    (let ((first-as (ascent-ontology-choice-model-assignments (car models))))
                      (filter (lambda (a)
                                (let lp ((ms (cdr models)))
                                  (or (null? ms)
                                      (and (member a (ascent-ontology-choice-model-assignments (car ms)))
                                           (lp (cdr ms))))))
                              first-as))))
                 (open-comp
                  (if (fx<= (length models) 1) '()
                    (let ((by-key (make-hash-table)))
                      (for-each
                        (lambda (m)
                          (for-each
                            (lambda (a)
                              (let* ((n (length a))
                                     (k (let lp ((xs a) (i 0) (acc '()))
                                          (if (fx>= i (fx- n 1)) (reverse acc)
                                              (lp (cdr xs) (fx+ i 1) (cons (car xs) acc)))))
                                     (v (list-ref a (fx- n 1)))
                                     (cur (hash-ref by-key k '())))
                                (unless (member v cur)
                                  (hash-put! by-key k (append cur (list v))))))
                            (ascent-ontology-choice-model-assignments m)))
                        models)
                      (filter (lambda (x) x)
                        (map (lambda (kv)
                               (and (fx>= (length (cdr kv)) 2)
                                    (append (car kv) (list (cdr kv)))))
                             (hash->list by-key)))))))
            (make-ascent-ontology-choice-receipt
              #t #f (length models) forced open-comp empty-vetos models "")))))))

;;; Projects Dusa Finite-Choice deductions/competitions AND Closed-AST `Why-Not`
;;; Nonmembership Proofs directly into a typed `OrgTableSpec` (`:results table`)!
(def (ontology-proofs->org-table-spec
       (closure-rec : :t) (choice-rec : :t)
       results-for: (rfor : :t := #f)
       name:        (nm : :t := #f))
  (let ((rows '()))
    (when (ascent-ontology-choice-receipt? choice-rec)
      (for-each
        (lambda (fd)
          (let* ((n (length fd))
                 (subj (call-with-output-string "" (lambda (p) (write (let lp ((xs fd) (i 0) (a '()))
                                                                        (if (fx>= i (fx- n 1)) (reverse a)
                                                                            (lp (cdr xs) (fx+ i 1) (cons (car xs) a)))) p))))
                 (val  (list-ref fd (fx- n 1))))
            (set! rows (cons (list "DUSA_FORCED_DEDUCTION" subj val
                                   (string-append "models=" (number->string (ascent-ontology-choice-receipt-model-count choice-rec))
                                                  "; empty_vetos=" (number->string (ascent-ontology-choice-receipt-empty-offer-count choice-rec))))
                             rows))))
        (ascent-ontology-choice-receipt-forced-deductions choice-rec))
      (for-each
        (lambda (oc)
          (let* ((n (length oc))
                 (cands (list-ref oc (fx- n 1)))
                 (subj (call-with-output-string "" (lambda (p) (write (let lp ((xs oc) (i 0) (a '()))
                                                                        (if (fx>= i (fx- n 1)) (reverse a)
                                                                            (lp (cdr xs) (fx+ i 1) (cons (car xs) a)))) p)))))
            (set! rows (cons (list "OPEN_COMPETITION_UNFOLD" subj
                                   (string-append "(" (string-join (map (lambda (x) (if (string? x) x (call-with-output-string "" (lambda (p) (write x p))))) cands) " | ") ")")
                                   "competing open worlds -> ISO GQL MATCH unfold")
                             rows))))
        (ascent-ontology-choice-receipt-open-competitions choice-rec)))
    (when (ascent-ontology-closure-receipt? closure-rec)
      (for-each
        (lambda (wp)
          (set! rows (cons (list (symbol->string (whynot-nonmembership-proof-kind wp))
                                 (string-append "(" (whynot-nonmembership-proof-scope wp) " "
                                                (whynot-nonmembership-proof-subject wp) ")")
                                 (whynot-nonmembership-proof-verdict wp)
                                 (whynot-nonmembership-proof-witness wp))
                           rows)))
        (ascent-ontology-closure-receipt-whynot-proofs closure-rec)))
    (make-org-table-spec
      headers: '("proof_kind" "subject" "verdict_or_assignment" "certified_witness")
      rows: (reverse rows)
      results-for: rfor
      name: nm)))

(def (format-ontology-proofs-org-table
       (closure-rec : :t) (choice-rec : :t)
       results-for: (rfor : :t := #f)
       name:        (nm : :t := #f)) => :string
  (format-org-table
    (ontology-proofs->org-table-spec closure-rec choice-rec results-for: rfor name: nm)))
