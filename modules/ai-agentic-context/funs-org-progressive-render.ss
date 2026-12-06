;;; -*- Gerbil -*-
;;; SPDX-FileCopyrightText: 2026 tao3k team and Contributors
;;; SPDX-License-Identifier: Apache-2.0 AND LGPL-2.1-or-later
;;; Two-Zone KV-Prefix-Stable Progressive Org Renderer & Omission Receipt
;;; (Orgize Parser-Owned Thinking-Block Spans + Lean 4 Slice 70).
(import (only-in :clan/poo/object .o .ref .slot? object?)
        (only-in :std/list/list every find filter-map append-map delete-duplicates/hash)
        (only-in :std/string/misc string-trim string-prefix? string-contains)
        (only-in :tao3k/yuanxu/graph/types
                 yuanxu-graph-edges yuanxu-graph-edge-from yuanxu-graph-edge-to
                 yuanxu-graph-edge-kind yuanxu-graph-nodes yuanxu-graph-node-id
                 yuanxu-graph-node-payload)
        (only-in :orgize/languages/org/modules/org-elements/values
                 org-element-graph-records)
        (only-in :tao3k/agentic-ai-lab/modules/query/semantic/orgize-source-interface
                 org-source-element-graph org-source-element-field)
        (only-in "funs-scope.ss" agentic-ai-lab-ai-agentic-context-digest)
        "types.ss" "prototypes.ss")
(export progressive-render-item
        agentic-ai-lab-ai-agentic-context-render-progressive-bundle
        agentic-ai-lab-ai-agentic-context-render-progressive-org)

(def (utf8-slice bytes start end)
  (using ((bytes :- :u8vector) (start :- :fixnum) (end :- :fixnum))
    (utf8->string (subu8vector bytes start end))))

(def (opt-ref opts key default)
  (using (key : :symbol)
    (if (and (object? opts) (.slot? opts key))
    (.ref opts key)
    default)))

;;; ---------------------------------------------------------------------------
;;; 3. Two-Zone KV-Prefix-Stable Progressive Org Renderer & Omission Receipt
;;;    (Orgize Parser-Owned Thinking-Block Spans + Lean 4 Slice 70)
;;; ---------------------------------------------------------------------------

(def (format-l0-headline h depth-sym)
  (using ((h :~ object?) (depth-sym : :symbol))
    (let ((stars (make-string (.ref h 'level) #\*))
        (kw (if (string-empty? (.ref h 'todoKeyword)) ""
              (string-append " " (.ref h 'todoKeyword))))
        (prio (if (string-empty? (.ref h 'priority)) ""
                (string-append " [#" (.ref h 'priority) "]")))
        (tags (if (string-empty? (.ref h 'tagsCsv)) ""
                (string-append " " (.ref h 'tagsCsv))))
        (pid (if (string-empty? (.ref h 'propertyId)) "unanchored" (.ref h 'propertyId))))
    (string-append stars kw prio " " (.ref h 'title) tags
                   "  ;; [ID: " pid " | " (symbol->string depth-sym) "]\n"))))

;;; Extracts official Orgize parser-owned `#+BEGIN_THINKING ... #+END_THINKING`
;;; `special-block` UTF-8 byte spans `(start . end)` sorted by `start`.
(def (extract-orgize-thinking-spans org-text)
  (using (org-text : :string)
    (let* ((view (org-source-element-graph org-text))
         (spans
          (filter-map
           (lambda (r)
             (and (equal? (.ref r 'kind) "special-block")
                  (let (nm (org-source-element-field r "name"))
                    (and (string? nm) (string-ci=? (string-trim nm) "THINKING")))
                  (cons (.ref r 'start) (.ref r 'end))))
           (org-element-graph-records view))))
    (list-sort (lambda (a b) (fx< (car a) (car b))) spans))))

;;; Folds `#+BEGIN_THINKING` blocks strictly via Orgize AST byte spans (ZERO
;;; line-splitting / regex!). Returns `(values folded-text saved-bytes folded?)`.
(def (fold-thinking-blocks-via-orgize-ast bytes hstart own-end thinking-spans)
  (using ((bytes : :u8vector) (hstart : :fixnum) (own-end : :fixnum) (thinking-spans : :list))
    (let* ((local-spans
          (filter (lambda (sp) (and (fx>= (car sp) hstart) (fx<= (cdr sp) own-end)))
                  thinking-spans))
         (stub "#+BEGIN_THINKING [folded at L2; request drill-down L3 to inspect]\n#+END_THINKING\n")
         (stub-len (u8vector-length (string->utf8 stub))))
    (if (null? local-spans)
      (values (utf8-slice bytes hstart own-end) 0 #f)
      (let loop ((rest local-spans) (cursor hstart) (parts '()) (saved 0))
        (if (null? rest)
          (let* ((tail (if (fx< cursor own-end) (utf8-slice bytes cursor own-end) ""))
                 (final-parts (reverse (cons tail parts))))
            (values (string-join final-parts "") saved #t))
          (let* ((sp (car rest))
                 (ts (car sp))
                 (te (cdr sp))
                 (pre (if (fx< cursor ts) (utf8-slice bytes cursor ts) ""))
                 (orig-len (fx- te ts))
                 (delta (if (fx> orig-len stub-len) (fx- orig-len stub-len) 0)))
            (loop (cdr rest) te (cons stub (cons pre parts)) (fx+ saved delta)))))))))

(defstruct progressive-render-item
  (source-id property-id qid depth frontier-role owner-actor priority-rank
   doc-order own-raw-bytes chunk chunk-bytes folded-thinking? saved-thinking
   l1-chunk l1-bytes shed?)
  final: #t)

(def (org-priority-rank prio)
  (using (prio : :string)
    (let (p (string-upcase (string-trim prio)))
    (cond
     ((equal? p "A") 0)
     ((equal? p "B") 1)
     ((equal? p "C") 2)
     (else 3)))))

(def (format-l1-stub h frole owner-actor deps-csv items budget-note)
  (using ((h :~ object?) (frole : :symbol) (owner-actor : :string) (deps-csv : :string) (items : :list) (budget-note : :string))
    (let* ((wait-line
          (cond
           ((and (eq? frole 'peer-owned) (not (string-empty? owner-actor)))
            (string-append ";; OWNED_BY: " owner-actor "\n"))
           ((eq? frole 'temporally-deferred)
            (string-append ";; SCHEDULED_DEFERRED: "
                           (if (string-empty? (.ref h 'scheduledRaw)) "future" (.ref h 'scheduledRaw))
                           "\n"))
           ((eq? frole 'bitemporal-cascade-stale)
            (string-append ";; CASCADE_STALE_FROM: "
                           (if (string-empty? deps-csv) "upstream" deps-csv)
                           "\n"))
           ((and (eq? frole 'horizon-blocked) (not (string-empty? deps-csv)))
            (string-append ";; WAITING_ON: " deps-csv "\n"))
           (else "")))
         (sched (if (string-empty? (.ref h 'scheduledRaw)) ""
                  (string-append "SCHEDULED: " (.ref h 'scheduledRaw) "\n")))
         (deadl (if (string-empty? (.ref h 'deadlineRaw)) ""
                  (string-append "DEADLINE: " (.ref h 'deadlineRaw) "\n")))
         (checklist (if (null? items) ""
                      (string-append
                       (string-join
                        (map (lambda (it) (string-append "- [ ] " (.ref it 'itemText)))
                             items)
                        "\n")
                       "\n"))))
    (string-append (format-l0-headline h 'L1) wait-line budget-note sched deadl checklist))))

(def (agentic-ai-lab-ai-agentic-context-render-progressive-bundle
      (elem-graph :~ agentic-ai-lab-ai-agentic-context-org-element-graph-shape?)
      disclosure-graph
      (source-filter :? :string := #f)
      (max-disclosed-bytes :? :fixnum := #f))
  (unless (and (object? disclosure-graph)
               (.slot? disclosure-graph 'headlineDisclosures))
    (error "Invalid progressive Org render inputs"))
  (let* ((graph (.ref elem-graph 'graph))
         (source-map (.ref elem-graph 'source-texts))
         (all-nodes (map yuanxu-graph-node-payload (yuanxu-graph-nodes graph)))
         (items-by-h (make-hash-table))
         (depth-by-qid (make-hash-table))
         (role-by-qid (make-hash-table))
         (owner-by-qid (make-hash-table))
         (guidance (opt-ref disclosure-graph 'flashGuidancePrompt ""))
         (raw-total-bytes 0)
         (disclosed-slice-bytes 0)
         (budget-shed-count 0)
         (doc-seq 0)
         (all-items-rev '())
         (omission-entries-rev '()))
    (for-each
     (lambda (d)
       (hash-put! depth-by-qid (.ref d 'identity) (.ref d 'depth))
       (hash-put! role-by-qid (.ref d 'identity) (opt-ref d 'frontierRole 'settled))
       (hash-put! owner-by-qid (.ref d 'identity) (opt-ref d 'ownerActor "")))
     (.ref disclosure-graph 'headlineDisclosures))
    (for-each
     (lambda (n)
       (when (eq? (.ref n 'label) 'OrgListItem)
         (let (hid (.ref n 'headlineId))
           (unless (string-empty? hid)
             (hash-put! items-by-h hid
                        (append (or (hash-get items-by-h hid) '()) (list n)))))))
     all-nodes)
    (let* ((selected-sources
            (filter (lambda (pr) (or (not source-filter) (equal? (car pr) source-filter)))
                    source-map))
           ;; Zone 1: Frozen Immutable Document Topology Index (KV-Prefix Stable across
           ;; turns, viewers, attestation ledger commits, AND budget shedding — Slices 70–72!)
           (internal-ledger-headline?
            (lambda (h)
              (equal? (string-trim (opt-ref h 'attestationLedger "")) "imported-gates")))
           (zone1-sections
            (map
             (lambda (pr)
               (let* ((sid (car pr))
                      (src-headlines
                       (list-sort (lambda (a b) (< (.ref a 'byteStart) (.ref b 'byteStart)))
                                  (filter (lambda (n)
                                            (and (eq? (.ref n 'label) 'OrgHeadline)
                                                 (equal? (.ref n 'sourceId) sid)
                                                 (not (internal-ledger-headline? n))))
                                          all-nodes)))
                      (outline-lines
                       (map (lambda (h)
                              (let* ((pid (if (string-empty? (.ref h 'propertyId)) "unanchored" (.ref h 'propertyId)))
                                     (d1 (string-trim (opt-ref h 'dependsOnCsv "")))
                                     (d2 (string-trim (opt-ref h 'afterCsv "")))
                                     (deps (cond
                                            ((string-empty? d1) d2)
                                            ((string-empty? d2) d1)
                                            (else (string-append d1 "," d2)))))
                                (string-append ";;   - " pid ": " (.ref h 'title)
                                               (if (string-empty? deps) "" (string-append " [deps: " deps "]")))))
                            src-headlines)))
                 (string-append ";; Map: " sid "\n" (string-join outline-lines "\n"))))
             selected-sources))
           (zone1-prefix-text
            (string-append ";; === ZONE 1: FROZEN TOPOLOGY PREFIX (KV-CACHE STABLE) ===\n"
                           (string-join zone1-sections "\n")
                           "\n"))
           (zone1-prefix-digest
            (agentic-ai-lab-ai-agentic-context-digest (list 'progressive-zone1.v1 zone1-prefix-text)))
           (budget-note-str
            (if (and (fixnum? max-disclosed-bytes) (fx> max-disclosed-bytes 0))
              (string-append ";; BUDGET_SHED: max-disclosed-bytes="
                             (number->string max-disclosed-bytes)
                             "; request drill-down L3\n")
              ""))
           ;; Pass 1: Build per-headline rendered items (with precomputed L1 fallback for L2 nodes)
           (source-item-groups
            (map
             (lambda (pr)
               (let* ((sid (car pr))
                      (txt (cdr pr))
                      (bytes (string->utf8 txt))
                      (thinking-spans (extract-orgize-thinking-spans txt))
                      (src-headlines
                       (list-sort (lambda (a b) (< (.ref a 'byteStart) (.ref b 'byteStart)))
                                  (filter (lambda (n)
                                            (and (eq? (.ref n 'label) 'OrgHeadline)
                                                 (equal? (.ref n 'sourceId) sid)
                                                 (not (internal-ledger-headline? n))))
                                          all-nodes))))
                 (set! raw-total-bytes (fx+ raw-total-bytes (u8vector-length bytes)))
                 (let ((items
                        (let loop ((hs src-headlines) (acc '()))
                          (if (null? hs) (reverse acc)
                            (let* ((h (car hs))
                                   (hstart (.ref h 'byteStart))
                                   (hend (.ref h 'byteEnd))
                                   (first-child
                                    (find (lambda (c) (< hstart (.ref c 'byteStart) hend))
                                          (cdr hs)))
                                   (own-end (if first-child (.ref first-child 'byteStart) hend))
                                   (own-raw-bytes (max 0 (fx- own-end hstart)))
                                   (qid (.ref h 'identity))
                                   (pid (if (string-empty? (.ref h 'propertyId)) "unanchored" (.ref h 'propertyId)))
                                   (depth (or (hash-get depth-by-qid qid) 0))
                                   (frole (or (hash-get role-by-qid qid) 'settled))
                                   (owner-actor (or (hash-get owner-by-qid qid) ""))
                                   (d1 (string-trim (opt-ref h 'dependsOnCsv "")))
                                   (d2 (string-trim (opt-ref h 'afterCsv "")))
                                   (deps-csv (cond
                                              ((string-empty? d1) d2)
                                              ((string-empty? d2) d1)
                                              (else (string-append d1 "," d2))))
                                   (unchecked-its
                                    (filter (lambda (it)
                                              (and (< (.ref it 'byteStart) own-end)
                                                   (equal? (.ref it 'checkboxState) "unchecked")))
                                            (or (hash-get items-by-h qid) '())))
                                   (l1-fallback
                                    (format-l1-stub h frole owner-actor deps-csv unchecked-its budget-note-str))
                                   (l1-fallback-bytes (u8vector-length (string->utf8 l1-fallback))))
                              (let-values (((chunk folded-thinking? saved-thinking)
                                            (case depth
                                              ((0) (values (format-l0-headline h 'L0) #f 0))
                                              ((1) (values (format-l1-stub h frole owner-actor deps-csv unchecked-its "")
                                                           #f 0))
                                              ((2)
                                               (let-values (((ftxt saved-b f?)
                                                             (fold-thinking-blocks-via-orgize-ast bytes hstart own-end thinking-spans)))
                                                 (values ftxt f? saved-b)))
                                              (else (values (utf8-slice bytes hstart own-end) #f 0)))))
                                (let* ((chunk-bytes (u8vector-length (string->utf8 chunk)))
                                       (item (make-progressive-render-item
                                              sid pid qid depth frole owner-actor
                                              (org-priority-rank (.ref h 'priority))
                                              doc-seq own-raw-bytes
                                              chunk chunk-bytes folded-thinking? saved-thinking
                                              l1-fallback l1-fallback-bytes #f)))
                                  (set! doc-seq (fx+ doc-seq 1))
                                  (set! disclosed-slice-bytes (fx+ disclosed-slice-bytes chunk-bytes))
                                  (set! all-items-rev (cons item all-items-rev))
                                  (loop (cdr hs) (cons item acc)))))))))
                   (cons sid items))))
             selected-sources)))
      ;; Pass 2: Safety-Monotone Deterministic Context Budget Shedding (Slice 71 Sec 3)
      ;; NEVER sheds `depth >= 3` safety/defeater/blocker/drill-down nodes!
      (when (and (fixnum? max-disclosed-bytes)
                 (fx> max-disclosed-bytes 0)
                 (fx> disclosed-slice-bytes max-disclosed-bytes))
        (let* ((l2-candidates
                (filter (lambda (it)
                          (using (it : progressive-render-item)
                            (and (fx= (progressive-render-item-depth it) 2)
                                 (fx> (progressive-render-item-chunk-bytes it)
                                      (progressive-render-item-l1-bytes it)))))
                        all-items-rev))
               ;; Shed lowest priority first (`priority-rank` descending), breaking ties by latest doc-order
               (ordered-shed
                (list-sort
                 (lambda (a b)
                   (using ((a : progressive-render-item) (b : progressive-render-item))
                     (let ((pa (progressive-render-item-priority-rank a))
                           (pb (progressive-render-item-priority-rank b)))
                       (if (not (fx= pa pb))
                         (fx> pa pb)
                         (fx> (progressive-render-item-doc-order a)
                              (progressive-render-item-doc-order b))))))
                 l2-candidates)))
          (let loop ((rest ordered-shed))
            (when (and (pair? rest) (fx> disclosed-slice-bytes max-disclosed-bytes))
              (let ((it (car rest)))
                (using (it : progressive-render-item)
                  (let* ((old-b (progressive-render-item-chunk-bytes it))
                         (new-b (progressive-render-item-l1-bytes it))
                         (delta (fx- old-b new-b)))
                    (set! (progressive-render-item-depth it) 1)
                    (set! (progressive-render-item-chunk it) (progressive-render-item-l1-chunk it))
                    (set! (progressive-render-item-chunk-bytes it) new-b)
                    (set! (progressive-render-item-folded-thinking? it) #f)
                    (set! (progressive-render-item-shed? it) #t)
                    (set! disclosed-slice-bytes (fx- disclosed-slice-bytes delta))
                    (set! budget-shed-count (fx+ budget-shed-count 1)))))
              (loop (cdr rest))))))
      ;; Pass 3: Emit Zone-2 sources + Complete Omission Receipt + Compression Metrics
      (let* ((rendered-sources
              (map
               (lambda (grp)
                 (let ((sid (car grp))
                       (items (cdr grp)))
                   (for-each
                    (lambda (it)
                      (using (it : progressive-render-item)
                        (let* ((depth (progressive-render-item-depth it))
                               (frole (progressive-render-item-frontier-role it))
                               (shed? (progressive-render-item-shed? it))
                               (folded? (progressive-render-item-folded-thinking? it))
                               (saved-bytes
                                (cond
                                 ((fx< depth 2)
                                  (max 0 (fx- (progressive-render-item-own-raw-bytes it)
                                              (progressive-render-item-chunk-bytes it))))
                                 ((and (fx= depth 2) folded?)
                                  (progressive-render-item-saved-thinking it))
                                 (else 0))))
                          (when (or (fx< depth 2) (and (fx= depth 2) folded?))
                            (let ((reason
                                   (cond
                                    (shed? 'budget-shed-l1)
                                    ((and (fx= depth 0) (eq? frole 'discharged)) 'discharged-l0)
                                    ((fx= depth 0) 'unfocused-l0)
                                    ((and (fx= depth 1) (eq? frole 'peer-owned)) 'peer-owned-l1)
                                    ((and (fx= depth 1) (eq? frole 'horizon-blocked)) 'horizon-blocked-l1)
                                    ((fx= depth 1) 'summary-l1)
                                    (else 'thinking-folded-l2))))
                              (set! omission-entries-rev
                                (cons (.o (property-id := (progressive-render-item-property-id it))
                                          (source-id := (progressive-render-item-source-id it))
                                          (depth)
                                          (level := (vector-ref '#(L0 L1 L2 L3) depth))
                                          (reason)
                                          (omitted-bytes := saved-bytes)
                                          (drill-down-level := 3))
                                      omission-entries-rev)))))))
                    items)
                   (string-append ";; Source: " sid "\n"
                                  (string-join (map progressive-render-item-chunk items) ""))))
               source-item-groups))
             (omission-entries (reverse omission-entries-rev))
             (omitted-total-bytes (max 0 (fx- raw-total-bytes disclosed-slice-bytes)))
             (compression-pct
              (if (fx> raw-total-bytes 0)
                (quotient (* omitted-total-bytes 100) raw-total-bytes)
                0))
             (guidance-section
              (if (and (string? guidance) (not (string-empty? (string-trim guidance))))
                (string-append ";; Active Facet Guidance:\n" guidance "\n")
                ""))
             (omission-lines
              (map (lambda (e)
                     (string-append ";; OMIT " (.ref e 'property-id)
                                    " level=" (symbol->string (.ref e 'level))
                                    " reason=" (symbol->string (.ref e 'reason))
                                    " saved=" (number->string (.ref e 'omitted-bytes)) "B"
                                    " drill=(" (.ref e 'property-id) " . 3)"))
                   omission-entries))
             (omission-section
              (if (null? omission-lines)
                ";; === OMISSION RECEIPT: 0 folded nodes (full L3 resolution) ===\n"
                (string-append ";; === OMISSION RECEIPT (" (number->string (length omission-entries))
                               " folded nodes | slice=" (number->string disclosed-slice-bytes)
                               "B / raw=" (number->string raw-total-bytes)
                               "B | saved=" (number->string compression-pct) "%"
                               (if (fx> budget-shed-count 0)
                                 (string-append " | budget-shed=" (number->string budget-shed-count))
                                 "")
                               ") ===\n"
                               (string-join omission-lines "\n") "\n")))
             (zone2-frontier-text
              (string-append ";; === ZONE 2: ACTIVE FRONTIER & PROGRESSIVE DISCLOSURE ===\n"
                             guidance-section
                             (string-join rendered-sources "\n")
                             "\n"
                             omission-section))
             (full-rendered (string-append zone1-prefix-text zone2-frontier-text))
             (total-rendered-bytes (u8vector-length (string->utf8 full-rendered))))
        (.o (kind := 'agentic-ai-lab.ai-agentic-context.progressive-render-bundle.v1)
            (rendered-progressive-org := full-rendered)
            (zone1-prefix-text)
            (zone1-prefix-digest)
            (zone2-frontier-text)
            (omission-receipt := omission-entries)
            (raw-org-bytes := raw-total-bytes)
            (disclosed-slice-bytes)
            (total-rendered-bytes)
            (omitted-bytes := omitted-total-bytes)
            (compression-ratio-pct := compression-pct)
            (budget-max-bytes := max-disclosed-bytes)
            (budget-shed-count)
            (action-authorized? := #f))))))

(def (agentic-ai-lab-ai-agentic-context-render-progressive-org
      (elem-graph :~ agentic-ai-lab-ai-agentic-context-org-element-graph-shape?)
      disclosure-graph
      (source-filter :? :string := #f)
      (max-disclosed-bytes :? :fixnum := #f))
  (.ref (agentic-ai-lab-ai-agentic-context-render-progressive-bundle
         elem-graph disclosure-graph source-filter max-disclosed-bytes)
        'rendered-progressive-org))
