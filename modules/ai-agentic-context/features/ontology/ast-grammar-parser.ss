;;; -*- Gerbil -*-
;;; SPDX-FileCopyrightText: 2026 tao3k team and Contributors
;;; SPDX-License-Identifier: Apache-2.0 AND LGPL-2.1-or-later

;;; Upstream `(ai-agentic-context +ontology)` Dynamic `:gerbil-parser` Grammar
;;; Quarantine & AST-to-Ontology Projection Library (`Theorems 164a-164d`).
;;;
;;; Architectural Ownership Boundary:
;;;   - Owned strictly by `agentic-ai-lab` (`modules/ai-agentic-context/features/ontology/`).
;;;   - ZERO imports from `kontinuum` (no `Micro-GraphAr`, no `EMUU-KV`, no `SWA`):
;;;     emits pure, engine-agnostic `dynamic-grammar-quarantine-receipt` and
;;;     `ontology-ast-projection` records downward to downstream consumers
;;;     (Kontinuum Inference Engine, Agent Workflows, Clues, Document Governance).
;;;   - ZERO `eval`, ZERO regex, 100% contiguous lossless UTF-8 byte coverage.

(import (only-in :clan/poo/object .ref)
        (only-in :std/list/list filter)
        (only-in :std/string/misc string-trim)
        (only-in :gerbil-parser/graph-support/edit utf8-byte-slice)
        (only-in :gerbil-parser/language-support/interface
                 parse-antlr4-source
                 antlr4-source?
                 parse-iso-bnf-source
                 iso-bnf-source?)
        (only-in :tao3k/agentic-ai-lab/modules/query/semantic/org-native-projection-scan
                 org-scan-projection-document)
        "types.ss"
        "func.ss")

(export
  verify-ontology-contiguous-byte-spans
  complete-ontology-contiguous-byte-spans
  ontology-bpe-seam-newline-safe?
  ontology-line-is-code-signature-spec?
  quarantine-org-dynamic-grammar
  parse-stream-to-ontology-ast
  ontology-ast->closed-scope-facts
  ontology-ast-between-siblings
  ontology-ast-verify-closed-world-children)

(declare (block) (standard-bindings) (extended-bindings))

;;; Verifies exact contiguous lossless byte coverage `s_0 = 0, s_{i+1} = e_i, e_{n-1} = N`.
(def (verify-ontology-contiguous-byte-spans (spans : :list) (total-bytes : :fixnum)) => :boolean
  (and (fx>= total-bytes 0)
       (let lp ((xs spans) (cursor 0))
         (if (null? xs)
           (fx= cursor total-bytes)
           (let ((sp (car xs)))
             (and (ontology-byte-span? sp)
                  (using (s sp :- ontology-byte-span)
                    (and (fx= s.byte-start cursor)
                         (fx<= s.byte-start s.byte-end)
                         (fx<= s.byte-end total-bytes)
                         (lp (cdr xs) s.byte-end)))))))))

;;; Theorem 164a Gap Completion: wraps any uncovered gaps in `[0, total-bytes)`
;;; as lossless `discourse-subtree` spans (`0` dropped bytes, `0` overlaps).
(def (complete-ontology-contiguous-byte-spans (raw-spans : :list) (total-bytes : :fixnum)) => :list
  (if (fx<= total-bytes 0)
    '()
    (let lp ((xs raw-spans) (cursor 0) (gidx 0) (acc '()))
      (if (null? xs)
        (reverse
          (if (fx< cursor total-bytes)
            (cons (make-ontology-byte-span
                    (string-append "discourse-gap-" (number->string gidx))
                    'discourse-subtree cursor total-bytes)
                  acc)
            acc))
        (let ((sp (car xs)))
          (using (s sp :- ontology-byte-span)
            (let ((st (fxmax cursor (fxmin total-bytes s.byte-start)))
                  (en (fxmax cursor (fxmin total-bytes s.byte-end))))
              (let ((acc1 (if (fx> st cursor)
                            (cons (make-ontology-byte-span
                                    (string-append "discourse-gap-" (number->string gidx))
                                    'discourse-subtree cursor st)
                                  acc)
                            acc)))
                (if (fx> en st)
                  (lp (cdr xs) en (fx+ gidx 1)
                      (cons (make-ontology-byte-span s.span-id s.kind st en) acc1))
                  (lp (cdr xs) cursor gidx acc1))))))))))

(def (ontology-bpe-seam-newline-safe? (left-s : :string) (right-s : :string)) => :boolean
  (let ((nl (string-length left-s)) (nr (string-length right-s)))
    (or (fx= nl 0) (fx= nr 0)
        (char=? (string-ref left-s (fx- nl 1)) #\newline)
        (char=? (string-ref right-s 0) #\newline))))

(def (%leading-indent (ln : :string)) => :fixnum
  (let ((n (string-length ln)))
    (let lp ((i 0) (d 0))
      (if (fx>= i n)
        d
        (case (string-ref ln i)
          ((#\tab)   (lp (fx+ i 1) (fx+ d 4)))
          ((#\space) (lp (fx+ i 1) (fx+ d 1)))
          (else d))))))

;; Standard Unicode Private Use Area (`Co`, U+E000..U+F8FF) & escaped `\ue...`/`\uf...` sanitizer.
(def (%strip-pua-glyphs (s : :string)) => :string
  (let ((n (string-length s)) (os (open-output-string)))
    (let lp ((i 0))
      (cond
        ((fx>= i n) (string-trim (get-output-string os)))
        ((and (fx<= (fx+ i 6) n)
              (char=? (string-ref s i) #\\)
              (char-ci=? (string-ref s (fx+ i 1)) #\u)
              (memv (char-downcase (string-ref s (fx+ i 2))) '(#\e #\f)))
         (lp (fx+ i 6)))
        ((let ((cp (char->integer (string-ref s i)))) (and (fx>= cp #xe000) (fx<= cp #xf8ff)))
         (lp (fx+ i 1)))
        (else (write-char (string-ref s i) os) (lp (fx+ i 1)))))))

(def (%first-quoted (s : :string)) => :string
  (let ((n (string-length s)))
    (let lp ((i 0))
      (if (fx>= i n)
        ""
        (let ((q (string-ref s i)))
          (if (or (char=? q #\') (char=? q #\"))
            (let scan ((j (fx+ i 1)))
              (cond ((fx>= j n) "")
                    ((char=? (string-ref s j) q) (%strip-pua-glyphs (substring s (fx+ i 1) j)))
                    (else (scan (fx+ j 1)))))
            (lp (fx+ i 1))))))))

(def (ontology-line-is-code-signature-spec? (ln : :string)) => :boolean
  (let* ((s (string-trim ln)) (n (string-length s)))
    (if (fx< n 12) #f
      (if (let lp ((i 0) (calls 0) (cov 0))
            (cond
              ((fx>= i n) (and (fx>= calls 2) (fx>= (fx* cov 100) (fx* n 55))))
              ((or (char-alphabetic? (string-ref s i)) (char=? (string-ref s i) #\_))
               (let wid ((j (fx+ i 1)))
                 (if (and (fx< j n) (let ((c (string-ref s j))) (or (char-alphabetic? c) (char-numeric? c) (char=? c #\_))))
                   (wid (fx+ j 1))
                   (if (and (fx>= (fx- j i) 2) (fx< j n) (char=? (string-ref s j) #\())
                     (let par ((k (fx+ j 1)) (dep 1))
                       (cond ((fx>= k n) (lp j calls cov))
                             ((char=? (string-ref s k) #\() (par (fx+ k 1) (fx+ dep 1)))
                             ((char=? (string-ref s k) #\))
                              (if (fx= dep 1) (lp (fx+ k 1) (fx+ calls 1) (fx+ cov (fx- (fx+ k 1) i))) (par (fx+ k 1) (fx- dep 1))))
                             (else (par (fx+ k 1) dep))))
                     (lp j calls cov)))))
              (else (lp (fx+ i 1) calls cov))))
        #t #f))))

(def (%classify-ast-line (trimmed : :string) (rule-ht : :t))
  (let ((n (string-length trimmed)))
    (cond
      ((fx= n 0) (values "" "" "" #f))
      ((or (and (fx>= n 3) (string=? (substring trimmed 0 3) "```"))
           (and (fx>= n 8) (string-ci=? (substring trimmed 0 8) "#+begin_")))
       (values "VerbatimBlock" trimmed trimmed #t))
      ((ontology-line-is-code-signature-spec? trimmed)
       (values "CodeSignatureSpec" trimmed trimmed #f))
      ((char=? (string-ref trimmed 0) #\[)
       (let close ((i 1))
         (if (fx>= i n)
           (values "AstLine" trimmed trimmed #f)
           (if (char=? (string-ref trimmed i) #\])
             (let* ((after (string-trim (substring trimmed (fx+ i 1) n)))
                    (an    (string-length after))
                    (sp    (let fsp ((k 0))
                             (cond ((fx>= k an) an)
                                   ((char=? (string-ref after k) #\space) k)
                                   (else (fsp (fx+ k 1))))))
                    (raw-k (if (fx> sp 0) (substring after 0 sp) "Control"))
                    (qlbl  (%first-quoted after))
                    (rest  (string-trim (substring after sp an))))
               (values raw-k (if (fx> (string-length qlbl) 0) qlbl raw-k) rest #f))
             (close (fx+ i 1))))))
      (else
       (let* ((sp (let fsp ((k 0))
                    (cond ((fx>= k n) n)
                          ((memv (string-ref trimmed k) '(#\space #\: #\, #\' #\" #\tab)) k)
                          (else (fsp (fx+ k 1))))))
              (tok (substring trimmed 0 sp)))
         (if (hash-key? rule-ht (string-downcase tok))
           (let ((q (%first-quoted trimmed)))
             (values tok (if (fx> (string-length q) 0) q "") trimmed #f))
           (values "DiscourseLine" trimmed trimmed #f)))))))

(def (%extract-org-grammar-src (org-text : :string))
  (let ((doc (with-catch (lambda (_e) #f)
               (lambda () (org-scan-projection-document org-text '("ACTIVE" "HYPOTHESIS") '("RETRACTED"))))))
    (if (not doc)
      (values #f 'none "")
      (let lp ((sbs (or (.ref doc 'src-blocks) '())))
        (if (null? sbs)
          (values #f 'none "")
          (let* ((sb   (car sbs))
                 (lang (string-downcase (string-trim (or (.ref sb 'language) ""))))
                 (args (or (.ref sb 'argument-raws) '()))
                 (body (or (.ref sb 'raw-body) ""))
                 (gnm  (let scan ((xs args))
                         (if (null? xs)
                           #f
                           (let* ((raw (string-trim (car xs)))
                                  (pfx ":gerbil-parser-grammar")
                                  (pl  (string-length pfx))
                                  (rl  (string-length raw)))
                             (cond
                               ((string-ci=? raw pfx)
                                (if (and (pair? (cdr xs)) (string? (cadr xs)))
                                  (string->symbol (string-trim (cadr xs)))
                                  'dynamic-org-grammar))
                               ((and (fx> rl pl)
                                     (string-ci=? (substring raw 0 pl) pfx)
                                     (char=? (string-ref raw pl) #\space))
                                (let ((nm (string-trim (substring raw pl rl))))
                                  (if (fx> (string-length nm) 0)
                                    (string->symbol nm)
                                    'dynamic-org-grammar)))
                               (else (scan (cdr xs)))))))))
            (cond
              ((and gnm (or (string=? lang "bnf") (string=? lang "iso-bnf") (string=? lang "ebnf")))
               (values gnm 'iso-bnf body))
              ((and gnm (or (string=? lang "antlr") (string=? lang "antlr4") (string=? lang "g4")))
               (values gnm 'antlr4 body))
              (else (lp (cdr sbs))))))))))

(def (%make-atomic-byte-splitter (gsym : :symbol))
  (lambda ((text : :string)) => :list
    (let* ((bv (string->utf8 text)) (len (u8vector-length bv)))
      (if (fx= len 0)
        '()
        (:-
          (let lp ((i 0) (seg-s 0) (idx 0) (in-f? #f) (in-q? #f) (acc '()))
            (cond
              ((fx>= i len)
               (complete-ontology-contiguous-byte-spans
                 (reverse (if (fx> len seg-s)
                            (cons (make-ontology-byte-span
                                    (string-append (symbol->string gsym) "-" (number->string idx))
                                    'ast-span seg-s len)
                                  acc)
                            acc))
                 len))
              ((fx= (u8vector-ref bv i) 10)
               (let* ((ln-end (fx+ i 1))
                      (ln-raw (utf8-byte-slice bv seg-s ln-end))
                      (ln-str (string-trim (if (u8vector? ln-raw) (utf8->string ln-raw) ln-raw)))
                      (ln-n   (string-length ln-str))
                      (f-tog? (or (and (fx>= ln-n 3) (string=? (substring ln-str 0 3) "```"))
                                  (and (fx>= ln-n 8) (string-ci=? (substring ln-str 0 8) "#+begin_"))
                                  (and (fx>= ln-n 6) (string-ci=? (substring ln-str 0 6) "#+end_"))))
                      (q-odd? (let cq ((k 0) (c 0))
                                (if (fx>= k ln-n) (fx= (fxand c 1) 1)
                                    (cq (fx+ k 1) (if (char=? (string-ref ln-str k) #\") (fx+ c 1) c)))))
                      (nf?    (if f-tog? (not in-f?) in-f?))
                      (nq?    (if q-odd? (not in-q?) in-q?)))
                 (if (or nf? nq?)
                   (lp ln-end seg-s idx nf? nq? acc)
                   (lp ln-end ln-end (fx+ idx 1) #f #f
                       (cons (make-ontology-byte-span
                               (string-append (symbol->string gsym) "-" (number->string idx))
                               'ast-span seg-s ln-end)
                             acc)))))
              (else (lp (fx+ i 1) seg-s idx in-f? in-q? acc))))
          :list)))))

;;; 4-Gate Static Quarantine of a Model-Synthesized `:gerbil-parser` Org Grammar (`Theorem 164a`).
(def (quarantine-org-dynamic-grammar
       (org-contract-text : :string)
       sample-text: (sample : :string := "sample\n")
       base-ontology: (base-ont : context-ontology-contract := (make-default-context-ontology-contract)))
  => dynamic-grammar-quarantine-receipt
  (let-values (((gname dialect gsrc) (%extract-org-grammar-src org-contract-text)))
    (let* ((eff-nm (or gname 'unregistered-grammar))
           (ont    (parse-org-context-ontology-contract org-contract-text base: base-ont))
           (prules (parse-org-ast-ontology-projection-rules org-contract-text))
           (g1-ok? (with-catch
                     (lambda (_e) #f)
                     (lambda ()
                       (and gname (fx> (string-length (string-trim gsrc)) 0)
                            (case dialect
                              ((iso-bnf) (iso-bnf-source? (parse-iso-bnf-source (symbol->string eff-nm) "v1" "live" gsrc)))
                              ((antlr4)  (antlr4-source? (parse-antlr4-source (symbol->string eff-nm) "v1" "live" gsrc)))
                              (else      #f))))))
           (sp-fn  (%make-atomic-byte-splitter eff-nm))
           (sbv    (string->utf8 sample))
           (sps    (sp-fn sample))
           (g2-ok? (verify-ontology-contiguous-byte-spans sps (u8vector-length sbv)))
           (g3-ok? (let lp ((xs sps))
                     (if (or (null? xs) (null? (cdr xs)))
                       #t
                       (let* ((a (car xs)) (b (cadr xs))
                              (ra (utf8-byte-slice sbv (ontology-byte-span-byte-start a) (ontology-byte-span-byte-end a)))
                              (rb (utf8-byte-slice sbv (ontology-byte-span-byte-start b) (ontology-byte-span-byte-end b)))
                              (sa (if (u8vector? ra) (utf8->string ra) ra))
                              (sb (if (u8vector? rb) (utf8->string rb) rb)))
                         (and (ontology-bpe-seam-newline-safe? sa sb) (lp (cdr xs)))))))
           (g4-ok? (let lp ((rs prules))
                     (or (null? rs)
                         (and (ast-ontology-projection-rule? (car rs))
                              (context-ontology-valid-algebraic-role?
                                (ast-ontology-projection-rule-algebraic-role (car rs)))
                              (lp (cdr rs))))))
           (admit? (and g1-ok? g2-ok? g3-ok? g4-ok?))
           (diags  (append (if g1-ok? '() '("gate1-meta-grammar-invalid"))
                           (if g2-ok? '() '("gate2-lossless-bytes-failed"))
                           (if g3-ok? '() '("gate3-bpe-seam-failed"))
                           (if g4-ok? '() '("gate4-ontology-role-invalid")))))
      (make-dynamic-grammar-quarantine-receipt
        admit? eff-nm dialect (if (string? gsrc) gsrc "")
        g1-ok? g2-ok? g3-ok? g4-ok? sp-fn prules ont diags))))

;;; Engine-agnostic AST-to-Ontology Parser emitting `ontology-ast-projection` downward.
(def (parse-stream-to-ontology-ast
       (receipt : dynamic-grammar-quarantine-receipt)
       (stream-id : :string)
       (raw-text : :string)) => ontology-ast-projection
  (unless (dynamic-grammar-quarantine-receipt-admitted? receipt)
    (error "parse-stream-to-ontology-ast: grammar rejected by 4-gate quarantine" receipt))
  (let* ((bv      (string->utf8 raw-text))
         (tlen    (u8vector-length bv))
         (spans   ((dynamic-grammar-quarantine-receipt-split-bytes-fn receipt) raw-text))
         (ok-b?   (verify-ontology-contiguous-byte-spans spans tlen))
         (r-ht    (let ((h (make-hash-table)))
                    (for-each (lambda (r)
                                (hash-put! h (string-downcase (ast-ontology-projection-rule-syntax-kind r)) r))
                              (dynamic-grammar-quarantine-receipt-projection-rules receipt))
                    h))
         (root-id (string-append stream-id "::root"))
         (node-ht (make-hash-table))
         (ch-ht   (make-hash-table))
         (stack   (list (cons -1 root-id)))
         (raw-nds '())
         (edges   '()))
    (for-each
      (lambda (sp)
        (using (s sp :- ontology-byte-span)
          (let* ((sl-raw (utf8-byte-slice bv s.byte-start s.byte-end))
                 (sl-txt (if (u8vector? sl-raw) (utf8->string sl-raw) sl-raw))
                 (ind    (%leading-indent sl-txt))
                 (trim   (string-trim sl-txt)))
            (when (fx> (string-length trim) 0)
              (let-values (((skind lbl val fence?) (%classify-ast-line trim r-ht)))
                (let* ((rule (hash-ref r-ht (string-downcase skind) #f))
                       (role (if rule (ast-ontology-projection-rule-algebraic-role rule)
                                 (if fence? 'quote 'assert)))
                       (pln  (context-ontology-role-plane role))
                       (atm? (or fence? (eq? role 'quote)
                                 (and rule (ast-ontology-projection-rule-atomic-verbatim? rule)))))
                  (let pop ((st stack))
                    (if (and (pair? (cdr st)) (fx<= ind (caar st)))
                      (pop (cdr st))
                      (set! stack st)))
                  (let* ((pid   (cdar stack))
                         (prevs (hash-ref ch-ht pid '()))
                         (ord   (length prevs))
                         (nid   (string-append stream-id "::n" (number->string (length raw-nds)))))
                    (hash-put! ch-ht pid (append prevs (list nid)))
                    (when (pair? prevs)
                      (set! edges (cons (make-ontology-ast-edge
                                          (car (reverse prevs)) nid 'next-sibling 'transitions)
                                        edges)))
                    (set! edges (cons (make-ontology-ast-edge pid nid 'ast-child 'subsumes) edges))
                    (set! stack (cons (cons ind nid) stack))
                    (set! raw-nds
                      (cons (list nid skind role pln pid ord lbl val atm? s.byte-start s.byte-end sl-txt)
                            raw-nds)))))))))
      spans)
    (let* ((root-r  (list root-id "StreamRoot" 'subsumes 'semantic #f 0 stream-id "" #f 0 tlen ""))
           (all-raw (cons root-r (reverse raw-nds)))
           (nodes   (map (lambda (r)
                           (let* ((nid (car r))
                                  (nd  (make-ontology-ast-node
                                         nid (cadr r) (caddr r) (cadddr r)
                                         (list-ref r 4) (list-ref r 5) (list-ref r 6) (list-ref r 7)
                                         (list-ref r 8) (list-ref r 9) (list-ref r 10) (list-ref r 11)
                                         (hash-ref ch-ht nid '()))))
                             (hash-put! node-ht nid nd)
                             nd))
                         all-raw)))
      (make-ontology-ast-projection stream-id nodes node-ht (reverse edges) spans tlen ok-b?))))

(def (%ci-sub? (hay : :string) (nd : :string)) => :boolean
  (let ((hl (string-length hay)) (nl (string-length nd)))
    (and (fx> nl 0) (fx<= nl hl)
         (let ((h (string-downcase hay)) (n (string-downcase nd)))
           (let lp ((i 0))
             (cond ((fx> (fx+ i nl) hl) #f)
                   ((string=? (substring h i (fx+ i nl)) n) #t)
                   (else (lp (fx+ i 1)))))))))

(def (%node-is-active-state? (nd : ontology-ast-node)) => :boolean
  (let ((v (ontology-ast-node-value nd)))
    (or (%ci-sub? v "selected=true")
        (%ci-sub? v "checked=true")
        (%ci-sub? v "current=")
        (%ci-sub? v "active=true")
        (%ci-sub? v "[active]"))))

;;; Projects ANY grammar-parsed `ontology-ast-projection` into universal,
;;; domain-agnostic `:gerbil-ascent` closed-scope relations:
;;;   `(values closed-scopes scope-members active-members next-siblings)`
;;; where:
;;;   - `closed-scopes`  = `(scope-id ...)`
;;;   - `scope-members`  = `((scope-id kind ordinal label) ...)` (1-based)
;;;   - `active-members` = `((scope-id kind ordinal label) ...)`
;;;   - `next-siblings`  = `((scope-id left-label right-label) ...)`
;;; Strictly returns empty lists on plain unstructured prose (`DiscourseLine`-only)!
(def (ontology-ast->closed-scope-facts
       (proj : ontology-ast-projection)
       scope-prefix: (pfx : :string := ""))
  (if (not (ontology-ast-projection-lossless-verified? proj))
    (values '() '() '() '())
    (let* ((base-sc (if (fx> (string-length pfx) 0) pfx (ontology-ast-projection-stream-id proj)))
           (nht     (ontology-ast-projection-node-by-id proj))
           (cscopes '()) (seen-sc (make-hash-table))
           (smems   '()) (amems   '()) (nsibs '())
           (reg-sc! (lambda (sc) (unless (hash-key? seen-sc sc) (hash-put! seen-sc sc #t) (set! cscopes (cons sc cscopes))))))
      ;; Transparently collect direct labeled structural children through unlabeled layout wrappers
      ;; (up to depth 3) so semantic sibling order survives intermediate unlabeled wrapper nodes.
      (letrec ((collect-labeled-children
                (lambda (cids depth)
                  (if (or (null? cids) (fx<= depth 0))
                    '()
                    (let lp ((xs cids) (acc '()))
                      (if (null? xs)
                        (reverse acc)
                        (let ((c (hash-ref nht (car xs) #f)))
                          (if (not (ontology-ast-node? c))
                            (lp (cdr xs) acc)
                            (let ((ck (string-downcase (ontology-ast-node-syntax-kind c)))
                                  (cl (string-trim (ontology-ast-node-label c))))
                              (cond
                                ((or (string=? ck "discourseline")
                                     (string=? ck "codesignaturespec")
                                     (string=? ck "verbatimblock"))
                                 (lp (cdr xs) acc))
                                ((fx> (string-length cl) 0)
                                 (lp (cdr xs) (cons c acc)))
                                ((pair? (ontology-ast-node-child-ids c))
                                 (lp (cdr xs)
                                     (append (reverse (collect-labeled-children (ontology-ast-node-child-ids c) (fx- depth 1)))
                                             acc)))
                                (else (lp (cdr xs) acc))))))))))))
      ;; 1. Collect grammar-declared container scopes (`algebraic-role == 'subsumes`)
      ;;    plus the flat kind-grouped stream root scope.
      (let ((by-kind (make-hash-table))
            (by-kind-act (make-hash-table))
            (parent-kinds (make-hash-table)))
        (for-each
          (lambda (nd)
            (using (n nd :- ontology-ast-node)
              (let ((sk (string-downcase n.syntax-kind))
                    (lb (string-trim n.label)))
                (unless (or (string=? sk "streamroot")
                            (string=? sk "discourseline")
                            (string=? sk "codesignaturespec")
                            (string=? sk "verbatimblock"))
                  ;; Flat kind-grouped ordered members within the stream
                  (when (fx> (string-length lb) 0)
                    (let* ((cur (hash-ref by-kind sk '()))
                           (dup? (let lp ((xs cur)) (and (pair? xs) (or (string-ci=? (car xs) lb) (lp (cdr xs)))))))
                      (unless dup?
                        (let ((ord (fx+ 1 (length cur))))
                          (hash-put! by-kind sk (append cur (list lb)))
                          (when (%node-is-active-state? nd)
                            (hash-put! by-kind-act sk (cons (cons ord lb) (hash-ref by-kind-act sk '()))))))))
                  ;; Explicit container-scoped children (`subsumes` containers with `>= 1` grammar children)
                  (when (and (eq? n.algebraic-role 'subsumes) (pair? n.child-ids))
                    (let* ((chs   (collect-labeled-children n.child-ids 3))
                           (sc-id (if (fx> (string-length lb) 0)
                                    (string-append base-sc "/" sk ":" lb)
                                    (string-append base-sc "/" sk "#" (number->string n.sibling-ordinal)))))
                      (when (pair? chs)
                        (hash-put! parent-kinds sk #t)
                        (reg-sc! sc-id)
                        (let lp ((xs chs) (ord 1) (prev-l #f))
                          (unless (null? xs)
                            (let* ((c (car xs))
                                   (ck (string-downcase (ontology-ast-node-syntax-kind c)))
                                   (cl (string-trim (ontology-ast-node-label c))))
                              (set! smems (cons (list sc-id ck ord cl) smems))
                              (when (%node-is-active-state? c)
                                (set! amems (cons (list sc-id ck ord cl) amems)))
                              (when (and (string? prev-l) (not (string-ci=? prev-l cl)))
                                (set! nsibs (cons (list sc-id prev-l cl) nsibs)))
                              (lp (cdr xs) (fx+ ord 1) cl))))
                        ;; Role-filtered sibling chain (`transitions` / `subsumes` grammar roles):
                        ;; preserves direct adjacency across interactive/structural peers when passive
                        ;; `assert` annotation nodes sit between them (strictly grammar-role driven).
                        (let ((act-chs (filter (lambda (c)
                                                 (memq (ontology-ast-node-algebraic-role c) '(transitions subsumes)))
                                               chs)))
                          (when (and (pair? act-chs) (pair? (cdr act-chs))
                                     (fx< (length act-chs) (length chs)))
                            (let ((asc-id (string-append sc-id "/active_peers")))
                              (reg-sc! asc-id)
                              (let lp-a ((xs act-chs) (ord 1) (prev-l #f))
                                (unless (null? xs)
                                  (let* ((c (car xs))
                                         (ck (string-downcase (ontology-ast-node-syntax-kind c)))
                                         (cl (string-trim (ontology-ast-node-label c))))
                                    (set! smems (cons (list asc-id ck ord cl) smems))
                                    (when (and (string? prev-l) (not (string-ci=? prev-l cl)))
                                      (set! nsibs (cons (list asc-id prev-l cl) nsibs)))
                                    (lp-a (cdr xs) (fx+ ord 1) cl))))))))))))))
          (ontology-ast-projection-nodes proj))
        ;; Emit kind-grouped stream scopes (`base-sc/<kind>`) + ordered sibling chains.
        ;; A solitary container node that already spawned its own child scope is a scope
        ;; boundary (not a singleton leaf member), so omit degenerate 1-member container groups.
        (hash-for-each
          (lambda (sk lbls)
            (when (and (pair? lbls)
                       (not (and (fx= (length lbls) 1) (hash-key? parent-kinds sk))))
              (let ((sc-id (string-append base-sc "/" sk)))
                (reg-sc! sc-id)
                (let lp ((xs lbls) (ord 1) (prev-l #f))
                  (unless (null? xs)
                    (let ((cl (car xs)))
                      (set! smems (cons (list sc-id sk ord cl) smems))
                      (when (and (string? prev-l) (not (string-ci=? prev-l cl)))
                        (set! nsibs (cons (list sc-id prev-l cl) nsibs)))
                      (lp (cdr xs) (fx+ ord 1) cl))))
                (for-each
                  (lambda (oa)
                    (set! amems (cons (list sc-id sk (car oa) (cdr oa)) amems)))
                  (reverse (hash-ref by-kind-act sk '()))))))
          by-kind)))
      (values (reverse cscopes) (reverse smems) (reverse amems) (reverse nsibs)))))

(def (ontology-ast-between-siblings
       (proj : ontology-ast-projection) (container-id : :string) (left-label : :string) (right-label : :string))
  (let* ((nht (ontology-ast-projection-node-by-id proj)) (cont (hash-ref nht container-id #f)))
    (if (not (ontology-ast-node? cont)) #f
      (let* ((chs (filter ontology-ast-node? (map (lambda (cid) (hash-ref nht cid #f)) (ontology-ast-node-child-ids cont))))
             (vec (list->vector chs)) (n (vector-length vec)))
        (let lp ((i 1))
          (if (fx>= (fx+ i 1) n) #f
            (let ((prev (ontology-ast-node-label (vector-ref vec (fx- i 1))))
                  (cur  (ontology-ast-node-label (vector-ref vec i)))
                  (nxt  (ontology-ast-node-label (vector-ref vec (fx+ i 1)))))
              (if (or (and (string-ci=? prev left-label) (string-ci=? nxt right-label))
                      (and (string-ci=? prev right-label) (string-ci=? nxt left-label)))
                cur (lp (fx+ i 1))))))))))

(def (ontology-ast-verify-closed-world-children
       (proj : ontology-ast-projection) (container-id : :string) (target-label : :string)) => :symbol
  (let* ((nht (ontology-ast-projection-node-by-id proj)) (cont (hash-ref nht container-id #f)))
    (if (or (not (ontology-ast-node? cont)) (not (ontology-ast-projection-lossless-verified? proj)))
      'insufficient-scope
      (let lp ((cids (ontology-ast-node-child-ids cont)))
        (cond ((null? cids) 'premise-refuted)
              ((let ((ch (hash-ref nht (car cids) #f)))
                 (and (ontology-ast-node? ch) (string-ci=? (ontology-ast-node-label ch) target-label)))
               'supported)
              (else (lp (cdr cids))))))))
