;;; -*- Gerbil -*-
;;; SPDX-FileCopyrightText: 2026 tao3k team and Contributors
;;; SPDX-License-Identifier: Apache-2.0 AND LGPL-2.1-or-later
;;; Two-Stage Org Repair Pipeline (~90% AST Auto-Repair at 0 tokens +
;;; ~10% Diagnostic-Guided Flash Repair Request).
(import (only-in :clan/poo/object .o .ref .slot? object?)
        (only-in :std/error exception->string)
        (only-in :std/list/list every find filter-map append-map delete-duplicates/hash)
        (only-in :std/string/misc string-trim string-prefix? string-contains)
        (only-in :tao3k/agentic-ai-lab/modules/query/semantic/org-native-scan
                 org-validate-parse!
                 org-scan-has-inline-contract?
                 org-scan-contract-signals)
        (only-in :tao3k/agentic-ai-lab/modules/query/semantic/org-native-projection-scan
                 org-scan-projection-document)
        "types.ss" "prototypes.ss" "funs-scope.ss" "funs-org-properties.ss"
        "funs-org-elements-gql.ss" "funs-trust-lattice.ss"
        "org-contract/elements.ss" "org-contract/inline-rules.ss")
(export agentic-ai-lab-ai-agentic-context-ast-auto-repair
        agentic-ai-lab-ai-agentic-context-repair-org
        agentic-ai-lab-ai-agentic-context-endorse-org-trigger-proposal)

(def (utf8-slice bytes start end)
  (using ((bytes :- :u8vector) (start :- :fixnum) (end :- :fixnum))
    (utf8->string (subu8vector bytes start end))))

(def (opt-ref opts key default)
  (using (key : :symbol)
    (if (and (object? opts) (.slot? opts key))
    (.ref opts key)
    default)))

;;; ---------------------------------------------------------------------------
;;; 4. Two-Stage Org Repair Pipeline (~90% AST Auto-Repair + ~10% Flash Request)
;;; ---------------------------------------------------------------------------

(def (headline-line? trimmed)
  (using (trimmed : :string)
    (if (and (> (string-length trimmed) 0)
           (char=? (string-ref trimmed 0) #\*))
    #t #f)))

(def (normalize-headline-line line fixes-box)
  ;; 1) Ensure space after leading `*+` (`*TODO Title` -> `* TODO Title`)
  ;; 2) Ensure trailing `:` on malformed end tag (`* Title :ATTACH` -> `* Title :ATTACH:`)
  (using (line : :string)
    (let* ((len (string-length line))
         (stars-end (let loop ((i 0))
                      (if (and (< i len) (char=? (string-ref line i) #\*))
                        (loop (+ i 1)) i)))
         (step1
          (if (and (> stars-end 0) (< stars-end len)
                   (not (char-whitespace? (string-ref line stars-end))))
            (begin
              (set-box! fixes-box (cons 'normalized-headline-star-space (unbox fixes-box)))
              (string-append (substring line 0 stars-end) " "
                             (substring line stars-end len)))
            line))
         (trimmed-end (string-trim step1))
         (last-space (let loop ((i (- (string-length trimmed-end) 1)))
                       (cond ((< i 0) #f)
                             ((char-whitespace? (string-ref trimmed-end i)) i)
                             (else (loop (- i 1))))))
         (tail-tok (and last-space
                        (substring trimmed-end (+ last-space 1) (string-length trimmed-end)))))
    (if (and tail-tok
             (> (string-length tail-tok) 1)
             (char=? (string-ref tail-tok 0) #\:)
             (not (char=? (string-ref tail-tok (- (string-length tail-tok) 1)) #\:))
             (let loop ((i 1))
               (or (= i (string-length tail-tok))
                   (let (ch (string-ref tail-tok i))
                     (and (or (char-alphabetic? ch) (char-numeric? ch)
                              (memv ch '(#\_ #\@ #\# #\% #\:)))
                          (loop (+ i 1)))))))
      (begin
        (set-box! fixes-box (cons 'normalized-headline-tag-colon (unbox fixes-box)))
        (string-append trimmed-end ":"))
      step1))))

(def (normalize-checkbox-line line fixes-box)
  ;; Normalizes `-[x] foo`, `- [x] foo`, `- [] foo` -> `- [X] foo`, `- [ ] foo`
  (using (line : :string)
    (let* ((len (string-length line))
         (indent-end (let loop ((i 0))
                       (if (and (< i len) (char=? (string-ref line i) #\space))
                         (loop (+ i 1)) i)))
         (indent (substring line 0 indent-end))
         (rest (substring line indent-end len)))
    (cond
     ((or (string-prefix? "- [x] " rest) (string-prefix? "-[x] " rest)
          (string-prefix? "- [X]" rest) (string-prefix? "-[X] " rest))
      (let* ((rb (string-index rest #\]))
             (tail (string-trim (substring rest (+ rb 1) (string-length rest))))
             (fixed (string-append indent "- [X] " tail)))
        (unless (equal? fixed line)
          (set-box! fixes-box (cons 'normalized-checkbox-token (unbox fixes-box))))
        fixed))
     ((or (string-prefix? "- [] " rest) (string-prefix? "-[] " rest)
          (string-prefix? "-[ ] " rest))
      (let* ((rb (string-index rest #\]))
             (tail (string-trim (substring rest (+ rb 1) (string-length rest)))))
        (set-box! fixes-box (cons 'normalized-checkbox-token (unbox fixes-box)))
        (string-append indent "- [ ] " tail)))
     (else line)))))

(def (recompute-all-cookies org-text fixes-box)
  (using (org-text : :string)
    (let* ((scanned (org-scan-projection-document org-text))
           (cookies (.ref scanned 'cookies)))
      (if (null? cookies)
        org-text
        (let ((items-by-headline (make-hash-table-eqv)))
          (for-each
           (lambda (it)
             (let ((cb (.ref it 'checkbox))
                   (hid (.ref it 'headline-id)))
               (when (and cb hid)
                 (hash-put! items-by-headline hid
                            (cons cb (or (hash-get items-by-headline hid) '()))))))
           (.ref scanned 'items))
          ;; Patch from right to left so earlier byte offsets remain exact!
          (foldl
           (lambda (cookie current-text)
             (let* ((hid (.ref cookie 'headline-id))
                    (owned-cbs (or (hash-get items-by-headline hid) '())))
               (if (null? owned-cbs)
                 current-text
                 (let* ((total-cnt (length owned-cbs))
                        (done-cnt
                         (let loop ((rest owned-cbs) (acc 0))
                           (if (null? rest)
                             acc
                             (let ((cb (car rest)))
                               (loop (cdr rest)
                                     (if (or (equal? cb "X") (equal? cb "x"))
                                       (fx+ acc 1) acc))))))
                        (old-val (or (.ref cookie 'value) ""))
                        (new-val
                         (if (string-contains old-val "%")
                           (string-append "[" (number->string (quotient (* done-cnt 100) total-cnt)) "%]")
                           (string-append "[" (number->string done-cnt) "/" (number->string total-cnt) "]"))))
                   (if (equal? old-val new-val)
                     current-text
                     (let ((cbytes (string->utf8 current-text)))
                       (set-box! fixes-box (cons 'recomputed-statistics-cookie (unbox fixes-box)))
                       (string-append (utf8-slice cbytes 0 (.ref cookie 'start))
                                      new-val
                                      (utf8-slice cbytes (.ref cookie 'end)
                                                  (u8vector-length cbytes)))))))))
           org-text
           (reverse cookies)))))))

(def (agentic-ai-lab-ai-agentic-context-ast-auto-repair
      raw-org-text (defaults #f))
  (unless (string? raw-org-text)
    (error "AST auto-repair requires raw Org text"))
  (let ((fixes-box (box '()))
        (lines (string-split raw-org-text #\newline)))
    ;; Structural line-state pass:
    ;; - Converts nested `:THINKING: ... :END:` inside `:RESULTS:` into `#+BEGIN_THINKING ... #+END_THINKING`
    ;; - Closes unclosed `:PROPERTIES:`, `:RESULTS:`, `#+BEGIN_THINKING`, `#+BEGIN_SRC` before next headline / EOF
    ;; - Normalizes headline stars/tags and checkbox markers inside prose (never inside `src-block`!)
    (let loop ((rest lines)
               (in-src? #f)
               (open-drawer #f)       ;; 'properties | 'results | 'other | #f
               (in-nested-thinking? #f)
               (in-special-thinking? #f)
               (out '()))
      (if (null? rest)
        (let* ((closed-out
                (let* ((o1 (if in-src?
                             (begin
                               (set-box! fixes-box (cons 'closed-unterminated-src-block (unbox fixes-box)))
                               (cons "#+END_SRC" out))
                             out))
                       (o2 (if (or in-nested-thinking? in-special-thinking?)
                             (begin
                               (set-box! fixes-box (cons 'closed-unterminated-thinking-block (unbox fixes-box)))
                               (cons "#+END_THINKING" o1))
                             o1))
                       (o3 (if open-drawer
                             (begin
                               (set-box! fixes-box (cons 'closed-unterminated-drawer (unbox fixes-box)))
                               (cons ":END:" o2))
                             o2)))
                  (reverse o3)))
               (joined (let (s (string-join closed-out "\n"))
                         (if (or (string-empty? s)
                                 (char=? (string-ref s (- (string-length s) 1)) #\newline))
                           s (string-append s "\n"))))
               ;; Inject missing root `:PROPERTIES:` when caller supplies `defaults`
               (with-root
                (if (not (object? defaults))
                  joined
                  (let* ((props (agentic-ai-lab-ai-agentic-context-org-properties joined))
                         (root-props (filter (lambda (p) (eq? (.ref p 'container-kind) 'OrgFile)) props))
                         (has-root-key?
                          (lambda (k)
                            (find (cut agentic-ai-lab-ai-agentic-context-org-property-key? <> k) root-props))))
                    (if (pair? root-props)
                      joined
                      (let ((rid (opt-ref defaults 'root-id #f))
                            (cid (opt-ref defaults 'contract-id #f))
                            (crev (opt-ref defaults 'contract-revision "1"))
                            (proj (opt-ref defaults 'project-id #f)))
                        (if (and rid cid proj (not (has-root-key? "ID")))
                          (begin
                            (set-box! fixes-box (cons 'synthesized-root-property-drawer (unbox fixes-box)))
                            (string-append ":PROPERTIES:\n"
                                           ":ID: " rid "\n"
                                           ":CONTRACT_ID: " cid "\n"
                                           ":CONTRACT_REVISION: " crev "\n"
                                           ":GITOPS_PROJECT: " proj "\n"
                                           ":END:\n"
                                           joined))
                          joined))))))
               (cookie-fixed (recompute-all-cookies with-root fixes-box))
               (repairedOrg cookie-fixed)
               (appliedFixes (delete-duplicates/hash (reverse (unbox fixes-box))))
               (repaired? (pair? appliedFixes))
               (repairChoiceCount (if repaired? 1 0))
               (uniqueRepair? #t)
               (kind 'agentic-ai-lab.ai-agentic-context.ast-auto-repair.v1))
          (org-validate-parse! repairedOrg)
          (.o kind repaired? repairChoiceCount uniqueRepair? appliedFixes repairedOrg))
        (let* ((line (car rest))
               (trimmed (string-trim line)))
          (cond
           ;; Inside `#+BEGIN_SRC ... #+END_SRC`: preserve verbatim until `#+END_SRC`.
           ;; Only treat a `* ` line as an escaped headline if NO closing `#+END_SRC`
           ;; exists later before EOF (avoids corrupting Markdown/Org bullets inside src blocks).
           (in-src?
            (cond
             ((string-prefix? "#+end_src" (string-downcase trimmed))
              (loop (cdr rest) #f open-drawer in-nested-thinking? in-special-thinking?
                    (cons line out)))
             ((and (headline-line? trimmed)
                   (not (ormap (lambda (ahead)
                                 (string-prefix? "#+end_src" (string-downcase (string-trim ahead))))
                               (cdr rest))))
              (set-box! fixes-box (cons 'closed-unterminated-src-block (unbox fixes-box)))
              (loop rest #f open-drawer in-nested-thinking? in-special-thinking?
                    (cons "#+END_SRC" out)))
             (else
              (loop (cdr rest) #t open-drawer in-nested-thinking? in-special-thinking?
                    (cons line out)))))
           ;; Start of source block
           ((string-prefix? "#+begin_src" (string-downcase trimmed))
            (loop (cdr rest) #t open-drawer in-nested-thinking? in-special-thinking?
                  (cons line out)))
           ;; Headline encountered while a drawer or thinking block was left open -> close before headline!
           ((and (headline-line? trimmed)
                 (or open-drawer in-nested-thinking? in-special-thinking?))
            (let* ((o1 (if (or in-nested-thinking? in-special-thinking?)
                         (begin
                           (set-box! fixes-box (cons 'closed-unterminated-thinking-block (unbox fixes-box)))
                           (cons "#+END_THINKING" out))
                         out))
                   (o2 (if open-drawer
                         (begin
                           (set-box! fixes-box (cons 'closed-unterminated-drawer (unbox fixes-box)))
                           (cons ":END:" o1))
                         o1)))
              (loop rest #f #f #f #f o2)))
           ;; Nested `:THINKING:` drawer accidentally written inside `:RESULTS:` -> convert to `#+BEGIN_THINKING`!
           ((and (eq? open-drawer 'results) (string-ci=? trimmed ":THINKING:"))
            (set-box! fixes-box (cons 'rewrote-nested-thinking-drawer-to-special-block (unbox fixes-box)))
            (loop (cdr rest) #f 'results #t #f (cons "#+BEGIN_THINKING" out)))
           ;; Matching `:END:` for converted nested `:THINKING:` -> emit `#+END_THINKING` keeping `:RESULTS:` open!
           ((and in-nested-thinking? (string-ci=? trimmed ":END:"))
            (loop (cdr rest) #f open-drawer #f #f (cons "#+END_THINKING" out)))
           ((string-ci=? trimmed "#+BEGIN_THINKING")
            (loop (cdr rest) #f open-drawer in-nested-thinking? #t (cons line out)))
           ((string-ci=? trimmed "#+END_THINKING")
            (loop (cdr rest) #f open-drawer #f #f (cons line out)))
           ((string-ci=? trimmed ":PROPERTIES:")
            (loop (cdr rest) #f 'properties #f in-special-thinking? (cons line out)))
           ((string-ci=? trimmed ":RESULTS:")
            (loop (cdr rest) #f 'results #f in-special-thinking? (cons line out)))
           ((string-ci=? trimmed ":END:")
            (loop (cdr rest) #f #f #f in-special-thinking? (cons line out)))
           ((headline-line? trimmed)
            (loop (cdr rest) #f #f #f #f
                  (cons (normalize-headline-line line fixes-box) out)))
           (else
            (loop (cdr rest) #f open-drawer in-nested-thinking? in-special-thinking?
                  (cons (if open-drawer line (normalize-checkbox-line line fixes-box))
                        out)))))))))

(def (evaluate-inline-org-contracts org-text (source-id : :string := "inline.org"))
  (using (org-text : :string)
    (if (not (org-scan-has-inline-contract? org-text))
      '()
      (let ((res (evaluate-org-document-rules source-id org-text '() #f #t)))
        (map (lambda (f)
               (let* ((assertionId (.ref f 'assertion-id))
                      (message (.ref f 'message))
                      (raw-fix (.ref f 'fix))
                      (fixHint (if (and (string? raw-fix) (not (string-empty? raw-fix)))
                                 raw-fix
                                 "Update the Org section to satisfy the declared org-elements expectation.")))
                 (.o assertionId message fixHint)))
             (.ref res 'failures))))))

(def (agentic-ai-lab-ai-agentic-context-repair-org
      source-id generation raw-org-text
      (defaults #f) (catalog DefaultOrgContractCatalog))
  (unless (and (string? source-id) (< 0 (string-length source-id) 257)
               (exact-integer? generation) (<= 1 generation 65534)
               (string? raw-org-text))
    (error "Invalid two-stage Org repair inputs"))
  (let* ((stage1 (agentic-ai-lab-ai-agentic-context-ast-auto-repair raw-org-text defaults))
         (repairedOrg (.ref stage1 'repairedOrg))
         (appliedFixes (.ref stage1 'appliedFixes)))
    (with-catch
     (lambda (exn)
       (let* ((diagnostic (exception->string exn))
              (offendingSlice (if (> (string-length repairedOrg) 2048)
                                (substring repairedOrg 0 2048)
                                repairedOrg))
              (sourceId (string-copy source-id))
              (fixHint "Resolve the Org Contract schema/property gap in this bounded slice using Flash.")
              (flashRepairRequest
               (.o kind: 'agentic-ai-lab.ai-agentic-context.flash-repair-request.v1
                   sourceId offendingSlice diagnostic fixHint))
              (kind 'agentic-ai-lab.ai-agentic-context.org-repair-receipt.v1)
              (accepted? #f)
              (stage 'needs-flash-semantic-repair)
              (sourceCut #f)
              (action-authorized? #f))
         (.o kind accepted? stage repairedOrg appliedFixes
             sourceCut flashRepairRequest action-authorized?)))
     (lambda ()
       (let-values (((bytes prop-entries has-inline-contract? _has-cr)
                     (org-scan-contract-signals repairedOrg)))
         (let ((cut (context-org-source/scanned source-id generation repairedOrg bytes prop-entries #t catalog))
               (inline-failures (if has-inline-contract?
                                  (evaluate-inline-org-contracts repairedOrg source-id)
                                  '())))
           (if (pair? inline-failures)
             (let* ((first-f (car inline-failures))
                    (diagnostic (.ref first-f 'message))
                    (fixHint (.ref first-f 'fixHint))
                    (offendingSlice (if (> (string-length repairedOrg) 2048)
                                      (substring repairedOrg 0 2048)
                                      repairedOrg))
                    (sourceId (string-copy source-id))
                    (flashRepairRequest
                     (.o kind: 'agentic-ai-lab.ai-agentic-context.flash-repair-request.v1
                         sourceId offendingSlice diagnostic fixHint inlineFailures: inline-failures))
                    (kind 'agentic-ai-lab.ai-agentic-context.org-repair-receipt.v1)
                    (accepted? #f)
                    (stage 'needs-flash-semantic-repair)
                    (sourceCut #f)
                    (action-authorized? #f))
               (.o kind accepted? stage repairedOrg appliedFixes
                   sourceCut flashRepairRequest action-authorized?))
             (let ((kind 'agentic-ai-lab.ai-agentic-context.org-repair-receipt.v1)
                   (accepted? #t)
                   (stage (if (.ref stage1 'repaired?) 'ast-auto-repaired 'clean-as-is))
                   (sourceCut cut)
                   (flashRepairRequest #f)
                   (action-authorized? #f))
               (.o kind accepted? stage repairedOrg appliedFixes
                   sourceCut flashRepairRequest action-authorized?)))))))))

;;; Composes zero-token deterministic Org AST auto-repair (`repairChoiceCount <= 1`),
;;; strict `Proposer != Endorser` trust-lattice endorsement, and `SCC = 0` certified
;;; `OrgElementGraph` edge admission into one pure fail-closed trigger gate.
(def (agentic-ai-lab-ai-agentic-context-endorse-org-trigger-proposal
      elem-graph proposer endorser bound-cut raw-trigger-org
      from-ref to-ref edge-kind
      (ascent-consistent? #t)
      (side-channel-isolated? #t)
      (repair-choice-override #f))
  (let ((kind 'agentic-ai-lab.ai-agentic-context.org-trigger-endorsement.v1))
    (cond
      ((or (not (string? proposer)) (not (string? endorser)) (equal? proposer endorser))
       (.o kind endorsed?: #f reason: 'self-endorsement-rejected
           graph: elem-graph receipt: #f repairedOrg: raw-trigger-org
           repairChoiceCount: 0 action-authorized?: #f))
      ((and (exact-integer? repair-choice-override) (> repair-choice-override 1))
       (.o kind endorsed?: #f reason: 'ambiguous-ast-repair-rejected
           graph: elem-graph receipt: #f repairedOrg: raw-trigger-org
           repairChoiceCount: repair-choice-override action-authorized?: #f))
      ((not ascent-consistent?)
       (.o kind endorsed?: #f reason: 'ascent-consistency-rejected
           graph: elem-graph receipt: #f repairedOrg: raw-trigger-org
           repairChoiceCount: 0 action-authorized?: #f))
      ((not side-channel-isolated?)
       (.o kind endorsed?: #f reason: 'primary-stream-contamination-rejected
           graph: elem-graph receipt: #f repairedOrg: raw-trigger-org
           repairChoiceCount: 0 action-authorized?: #f))
      (else
       (with-catch
        (lambda (_exn)
          (.o kind endorsed?: #f reason: 'ast-repair-parse-failed
              graph: elem-graph receipt: #f repairedOrg: raw-trigger-org
              repairChoiceCount: 2 action-authorized?: #f))
        (lambda ()
          (let* ((repaired (agentic-ai-lab-ai-agentic-context-ast-auto-repair raw-trigger-org))
                 (repaired-org (.ref repaired 'repairedOrg))
                 (r-count (or repair-choice-override (.ref repaired 'repairChoiceCount)))
                 (edge-dec (agentic-ai-lab-ai-agentic-context-org-graph-add-certified-edge
                             elem-graph from-ref to-ref edge-kind)))
            (if (not (.ref edge-dec 'admitted?))
              (.o kind endorsed?: #f reason: (.ref edge-dec 'reason)
                  graph: elem-graph receipt: #f repairedOrg: repaired-org
                  repairChoiceCount: r-count action-authorized?: #f)
              (let* ((content-digest
                      (agentic-ai-lab-ai-agentic-context-digest
                        (list 'org-trigger-proposal.v1 from-ref to-ref edge-kind repaired-org)))
                     (receipt
                      (agentic-ai-lab-ai-agentic-context-endorsement-receipt
                        content-digest bound-cut proposer endorser 'observed-fact)))
                (.o kind endorsed?: #t reason: 'endorsed-org-trigger
                    graph: (.ref edge-dec 'graph)
                    receipt
                    repairedOrg: repaired-org
                    repairChoiceCount: r-count
                    action-authorized?: #f))))))))))
