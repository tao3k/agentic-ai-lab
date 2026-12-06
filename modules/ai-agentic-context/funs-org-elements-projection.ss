;;; -*- Gerbil -*-
;;; SPDX-FileCopyrightText: 2026 tao3k team and Contributors
;;; SPDX-License-Identifier: Apache-2.0 AND LGPL-2.1-or-later
;;; Native Org Elements -> YuanxuGraph projection and Org timestamp/property helpers.
(import (only-in :clan/poo/object .o .ref .slot? object?)
        (only-in :std/list/list every find filter-map append-map)
        (only-in :std/string/misc string-trim string-prefix? string-contains)
        (only-in :tao3k/yuanxu/graph/types
                 yuanxu-graph yuanxu-graph-node yuanxu-graph-edge
                 yuanxu-graph-node-payload)
        (only-in :orgize/languages/org/modules/org-elements/values
                 org-element-graph-records
                 org-element-graph-field-of)
        (only-in :orgize/languages/org/modules/org-elements/query
                 make-org-element-query-context org-element-property)
        (only-in :orgize/languages/org/modules/org-elements/link-properties
                 org-image-link? org-link-kind org-link-protocol
                 org-link-attachment-path org-link-target-key)
        (only-in :tao3k/agentic-ai-lab/modules/query/semantic/orgize-source-interface
                 org-source-element-graph org-source-element-field)
        (only-in :tao3k/agentic-ai-lab/modules/query/objects
                 AgenticAILabQueryElementSpace.)
        "types.ss" "prototypes.ss" "funs-scope.ss" "funs-org-properties.ss")
(export agentic-ai-lab-ai-agentic-context-org-element-graph
        org-source-cut?
        utf8-slice
        normalize-checkbox)

(def digest agentic-ai-lab-ai-agentic-context-digest)

(def (org-source-cut? v) => :boolean
  (if (and (object? v) (.slot? v 'kind)
           (eq? (.ref v 'kind) 'context.org-source.v1)
           (eq? (.ref v 'active?) #t))
    #t #f))

(def (utf8-slice (bytes : :u8vector) (start : :fixnum) (end : :fixnum)) => :string
  (utf8->string (subu8vector bytes start end)))

(def (count-lines text)
  (using (text : :string)
    (let ((len (string-length text)))
    (if (fxzero? len) 0
      (let loop ((i 0) (n 1))
        (cond
         ((fx= i len) (if (char=? (string-ref text (fx- len 1)) #\newline) (fx- n 1) n))
         ((char=? (string-ref text i) #\newline) (loop (fx+ i 1) (fx+ n 1)))
         (else (loop (fx+ i 1) n))))))))

(def (split-csv text)
  (if (not (string? text)) '()
    (let loop ((chars (string->list text)) (cur '()) (acc '()))
      (cond
       ((null? chars)
        (let (s (string-trim (list->string (reverse cur))))
          (reverse (if (string-empty? s) acc (cons s acc)))))
       ((char=? (car chars) #\,)
        (let (s (string-trim (list->string (reverse cur))))
          (loop (cdr chars) '() (if (string-empty? s) acc (cons s acc)))))
       (else (loop (cdr chars) (cons (car chars) cur) acc))))))

(def (timestamp-part record key)
  (using (key : :string)
    (let (vals (org-source-element-field record key))
    (and (pair? vals) (null? (cdr vals)) (string->number (car vals))))))

(def (timestamp-epoch timestamp offset-minutes)
  (using (offset-minutes : :fixnum)
    (let ((year (timestamp-part timestamp "year"))
        (month (timestamp-part timestamp "month"))
        (day (timestamp-part timestamp "day"))
        (hour (or (timestamp-part timestamp "hour") 0))
        (minute (or (timestamp-part timestamp "minute") 0)))
    (def (leaps y) (using (y :- :fixnum)
        (fx- (fx+ (fxquotient y 4) (fxquotient y 400)) (fxquotient y 100))))
    (and (not (org-source-element-field timestamp "range-separator"))
         (not (org-source-element-field timestamp "time-range-separator"))
         (andmap exact-integer? (list year month day hour minute))
         (<= 1970 year 9999) (<= 1 month 12) (<= 0 hour 23) (<= 0 minute 59)
         (let* ((lengths (list 31 (+ 28 (- (leaps year) (leaps (- year 1))))
                               31 30 31 30 31 31 30 31 30 31))
                (before-month (let loop ((left (- month 1)) (days lengths) (sum 0))
                                (if (zero? left) sum
                                  (loop (- left 1) (cdr days) (+ sum (car days)))))))
           (and (<= 1 day (list-ref lengths (- month 1)))
                (- (+ (* 86400 (+ (* (- year 1970) 365)
                                  (- (leaps (- year 1)) (leaps 1969))
                                  before-month (- day 1)))
                      (* 3600 hour) (* 60 minute))
                   (* 60 offset-minutes))))))))

(def (normalize-checkbox raw)
  (cond
   ((or (not raw) (equal? raw "")) (values "" "" "none"))
   ((or (equal? raw " ") (equal? raw "[ ]") (equal? raw "unchecked"))
    (values "[ ]" " " "unchecked"))
   ((or (equal? raw "-") (equal? raw "[-]") (equal? raw "partial"))
    (values "[-]" "-" "partial"))
   ((or (equal? raw "X") (equal? raw "x") (equal? raw "[X]") (equal? raw "checked"))
    (values "[X]" "X" "checked"))
   (else (values (string-copy raw) (string-copy raw) "other"))))

(def (parse-header-arguments record)
  (let ((keys (or (org-source-element-field record "argument-key") '()))
        (raws (or (org-source-element-field record "argument-raw") '()))
        (table (make-hash-table)))
    (let loop ((ks keys) (rs raws))
      (when (and (pair? ks) (pair? rs))
        (let* ((k (string-downcase (string-trim (car ks))))
               (r (string-trim (car rs)))
               (prefix (string-append ":" k))
               (val (if (and (>= (string-length r) (string-length prefix))
                             (string-ci=? (substring r 0 (string-length prefix)) prefix))
                      (string-trim (substring r (string-length prefix) (string-length r)))
                      r)))
          (hash-put! table k val)
          (loop (cdr ks) (cdr rs)))))
    table))

(def (count-stars markers)
  (if (not (string? markers)) 1
    (let ((len (string-length markers)))
      (let loop ((i 0))
        (if (and (fx< i len) (char=? (string-ref markers i) #\*))
          (loop (fx+ i 1))
          (if (fx> i 1) i 1))))))

(def (enclosing-headline-record record by-id)
  (using ((record :~ object?) (by-id :~ hash-table?))
    (let loop ((pid (.ref record 'parent)))
    (and pid
         (let (p (hash-get by-id pid))
           (and p
                (if (member (.ref p 'kind) '("headline" "inlinetask"))
                  p
                  (loop (.ref p 'parent)))))))))


;;; ---------------------------------------------------------------------------
;;; Pillar 1: Rich Native Org Elements -> YuanxuGraph Projection
;;; ---------------------------------------------------------------------------

(def (agentic-ai-lab-ai-agentic-context-org-element-graph
      identity sources (complete? #t) (tz-offset 0))
  (unless (and (symbol? identity)
               (pair? sources) (list? sources) (<= (length sources) 64)
               (every org-source-cut? sources)
               (boolean? complete?) (exact-integer? tz-offset))
    (error "Org element graph requires bounded active Org source cuts"))
  (let ((node-table (make-hash-table))
        (edge-table (make-hash-table))
        (headline-by-anchor (make-hash-table))
        (node-order '())
        (edge-order '())
        (deferred-links '())
        (collected-texts '()))
    (def (add-node! id payload)
      (using (id :- :string)
        (unless (hash-get node-table id)
        (hash-put! node-table id (yuanxu-graph-node id payload))
        (set! node-order (cons id node-order)))))
    (def (add-edge! from to kind)
      (using ((from :- :string) (to :- :string) (kind :- :symbol))
        (let (k (list from to kind))
        (unless (hash-get edge-table k)
          (hash-put! edge-table k (yuanxu-graph-edge from to kind))
          (set! edge-order (cons k edge-order))))))
    (for-each
     (lambda (src)
       (let* ((sid (string-copy (.ref src 'identity)))
              (srev (.ref src 'generation))
              (sdigest (string-copy (.ref src 'source-digest)))
              (cid (string-copy (.ref src 'contract-identity)))
              (text (.ref src 'source))
              (bytes (string->utf8 text))
              (byteSize (u8vector-length bytes))
              (lineCount (count-lines text))
              (view (org-source-element-graph text))
              (_ctx (make-org-element-query-context view))
              (field-of (org-element-graph-field-of view))
              (records (list-sort (lambda (a b) (< (.ref a 'start) (.ref b 'start)))
                                  (org-element-graph-records view)))
              (by-id (make-hash-table))
              (headline-qid (make-hash-table))
              (headline-prop-id (make-hash-table))
              (headline-attach-dir (make-hash-table))
              (planning-by-parent (make-hash-table))
              (timestamps-by-parent (make-hash-table))
              (cookies-by-parent (make-hash-table))
              (keywords-ordered '())
              (drawers-ordered '())
              (special-blocks-by-parent (make-hash-table))
              (src-node-id (string-append "source:" sid)))
         (set! collected-texts (cons (cons sid (string-copy text)) collected-texts))
         (for-each
          (lambda (r)
            (hash-put! by-id (.ref r 'id) r)
            (let (k (.ref r 'kind))
              (cond
               ((equal? k "planning")
                (hash-put! planning-by-parent (.ref r 'parent) r))
               ((equal? k "timestamp")
                (hash-put! timestamps-by-parent (.ref r 'parent)
                           (append (or (hash-get timestamps-by-parent (.ref r 'parent)) '())
                                   (list r))))
               ((equal? k "statistics-cookie")
                (hash-put! cookies-by-parent (.ref r 'parent) r))
               ((equal? k "keyword")
                (set! keywords-ordered (cons r keywords-ordered)))
               ((equal? k "drawer")
                (set! drawers-ordered (cons r drawers-ordered)))
               ((equal? k "special-block")
                (hash-put! special-blocks-by-parent (.ref r 'parent)
                           (append (or (hash-get special-blocks-by-parent (.ref r 'parent)) '())
                                   (list r)))))))
          records)
         (set! keywords-ordered (reverse keywords-ordered))
         (set! drawers-ordered (reverse drawers-ordered))
         (let* ((root-rec (find (lambda (r) (equal? (.ref r 'kind) "org-data")) records))
                (rootAnchorId (string-copy (or (and root-rec (field-of root-rec "property:ID")) "")))
                (projectId (string-copy (or (and root-rec (or (field-of root-rec "property:GITOPS_PROJECT")
                                                              (field-of root-rec "property:PROJECT_ID")))
                                            "")))
                (worktreeId (string-copy (or (and root-rec (or (field-of root-rec "property:GITOPS_WORKTREE")
                                                               (field-of root-rec "property:WORKTREE_ID")))
                                             "")))
                (importOrgCsv (string-copy (or (and root-rec (field-of root-rec "property:IMPORT_ORG")) "")))
                (contractFileCsv (string-copy (or (and root-rec (field-of root-rec "property:CONTRACT_FILE")) ""))))
           (let ((identity src-node-id)
                 (label 'OrgSource)
                 (sourceId sid)
                 (sourceRevision srev)
                 (sourceDigest sdigest)
                 (contractIdentity cid))
             (add-node! src-node-id
               (.o identity label sourceId sourceRevision sourceDigest
                   contractIdentity projectId worktreeId rootAnchorId
                   importOrgCsv contractFileCsv
                   lineCount byteSize)))
           ;; 1. Project Headline / Inlinetask elements
           (for-each
            (lambda (r)
              (when (member (.ref r 'kind) '("headline" "inlinetask"))
                (let* ((rid (.ref r 'id))
                       (prop-id (or (field-of r "property:ID") ""))
                       (qid (if (string-empty? prop-id)
                              (digest (list 'org-headline.v1 sid (.ref r 'start) (.ref r 'end)))
                              (digest (list 'org-element.v1 sid prop-id))))
                       (title (string-copy (or (field-of r "title") "")))
                       (sourceTitle (string-trim (or (field-of r "source-title") "")))
                       (level (count-stars (field-of r "markers")))
                       (todoKeyword (string-copy (or (field-of r "todo-keyword") "")))
                       (todoType (string-copy (or (field-of r "todo-type") "")))
                       (priority (string-copy (or (field-of r "priority") "")))
                       (tags-list (or (field-of r "tags") '()))
                       (tagsCsv (if (null? tags-list) ""
                                  (string-append ":" (string-join tags-list ":") ":")))
                       (hasAttachTag (and (member "ATTACH" tags-list) #t))
                       (dir-prop (field-of r "property:DIR"))
                       (attachDir (cond
                                   ((and dir-prop (not (string-empty? dir-prop)))
                                    (string-copy dir-prop))
                                   ((and hasAttachTag (not (string-empty? prop-id)))
                                    (string-append "data/" prop-id))
                                   (else "")))
                       (plan (hash-get planning-by-parent rid))
                       (plan-keys (or (and plan (org-source-element-field plan "key")) '()))
                       (plan-vals (or (and plan (org-source-element-field plan "value")) '()))
                       (plan-ts (or (and plan (hash-get timestamps-by-parent (.ref plan 'id))) '()))
                       (find-plan
                        (lambda (target-key)
                          (let loop ((ks plan-keys) (vs plan-vals) (ts plan-ts))
                            (if (null? ks)
                              (values "" -1)
                              (if (string-ci=? (car ks) target-key)
                                (values (string-trim (if (pair? vs) (car vs) ""))
                                        (or (and (pair? ts) (timestamp-epoch (car ts) tz-offset)) -1))
                                (loop (cdr ks) (if (pair? vs) (cdr vs) '())
                                      (if (pair? ts) (cdr ts) '())))))))
                       (cookie (hash-get cookies-by-parent rid))
                       (cookieValue (string-copy (or (and cookie (org-source-element-field cookie "value")) "")))
                       (ownerAgentId (string-copy (or (field-of r "property:AGENT_ID") "")))
                       (reviewerAgentId (string-copy (or (field-of r "property:REVIEWER_AGENT_ID") "")))
                       (agentTier (string-copy (or (field-of r "property:AGENT_TIER")
                                                   (field-of r "property:MODEL_TIER") "")))
                       (taskId (string-copy (or (field-of r "property:TASK_ID") "")))
                       (componentId (string-copy (or (field-of r "property:ARCH_COMPONENT") "")))
                       (activeDefeaters (string-copy (or (field-of r "property:ACTIVE_DEFEATERS") "")))
                       (obligationKind (string-copy (or (field-of r "property:OBLIGATION_KIND") "")))
                       (requiredEvidenceCsv (string-copy (or (field-of r "property:REQUIRED_EVIDENCE") "")))
                       (minTrustRole (string-copy (or (field-of r "property:MIN_TRUST_ROLE") "")))
                       (disclosureFloorRaw (string-copy (or (field-of r "property:DISCLOSURE_FLOOR") "")))
                       (dependsOnCsv (string-copy (or (field-of r "property:DEPENDS_ON") "")))
                       (afterCsv (string-copy (or (field-of r "property:AFTER") "")))
                       (premiseIdsCsv (string-copy (or (field-of r "property:PREMISE_IDS") "")))
                       (contradictingEvidenceCsv (string-copy (or (field-of r "property:CONTRADICTING_EVIDENCE") "")))
                       (ruleFacet (string-copy (or (field-of r "property:RULE_FACET") "")))
                       (ruleSignalsCsv (string-copy (or (field-of r "property:RULE_SIGNALS") "")))
                       (ruleImpliesCsv (string-copy (or (field-of r "property:RULE_IMPLIES") "")))
                       (importOrgCsv (string-copy (or (field-of r "property:IMPORT_ORG") "")))
                       (contractFileCsv (string-copy (or (field-of r "property:CONTRACT_FILE") "")))
                       (contractRef (string-copy (or (field-of r "property:CONTRACT_REF") "")))
                       (originModule (string-copy (or (field-of r "property:CONTEXT_ORIGIN_MODULE") "")))
                       (originSource (string-copy (or (field-of r "property:CONTEXT_ORIGIN_SOURCE") "")))
                       (originId (string-copy (or (field-of r "property:CONTEXT_ORIGIN_ID") "")))
                       (claimOwnerActor (string-copy (or (field-of r "property:OWNER_ACTOR") "")))
                       (claimState (string-copy (or (field-of r "property:CLAIM_STATE") "")))
                       (frontierStatus (string-copy (or (field-of r "property:FRONTIER_STATUS") "")))
                       (dischargedAtCut (string-copy (or (field-of r "property:DISCHARGED_AT_CUT") "")))
                       (dischargeEvidenceCsv (string-copy (or (field-of r "property:DISCHARGE_EVIDENCE_IDS") "")))
                       (dischargeTrustTier (string-copy (or (field-of r "property:DISCHARGE_TRUST_TIER") "")))
                       (dischargeReceipt (string-copy (or (field-of r "property:DISCHARGE_RECEIPT") "")))
                       (attestationLedger (string-copy (or (field-of r "property:ATTESTATION_LEDGER") "")))
                       (attestedImportedDischarges (string-copy (or (field-of r "property:ATTESTED_IMPORTED_DISCHARGES") "")))
                       (byteStart (.ref r 'start))
                       (byteEnd (.ref r 'end)))
                  (let-values (((scheduledRaw scheduledEpoch) (find-plan "SCHEDULED"))
                               ((deadlineRaw deadlineEpoch) (find-plan "DEADLINE"))
                               ((closedRaw _closedEpoch) (find-plan "CLOSED")))
                    (hash-put! headline-qid rid qid)
                    (hash-put! headline-prop-id rid (string-copy prop-id))
                    (hash-put! headline-attach-dir rid attachDir)
                    (unless (string-empty? prop-id)
                      (unless (hash-get headline-by-anchor prop-id)
                        (hash-put! headline-by-anchor prop-id qid))
                      (hash-put! headline-by-anchor (string-append sid "#" prop-id) qid))
                    (let ((trimmed-title (string-trim title)))
                      (unless (string-empty? trimmed-title)
                        (unless (hash-get headline-by-anchor trimmed-title)
                          (hash-put! headline-by-anchor trimmed-title qid))
                        (hash-put! headline-by-anchor (string-append sid "#" trimmed-title) qid)))
                    (let ((identity qid)
                          (label 'OrgHeadline)
                          (sourceId sid)
                          (propertyId (string-copy prop-id)))
                      (add-node! qid
                        (.o identity label sourceId propertyId title sourceTitle
                            level todoKeyword todoType priority tagsCsv
                            hasAttachTag attachDir scheduledRaw scheduledEpoch
                            deadlineRaw deadlineEpoch closedRaw cookieValue
                            ownerAgentId reviewerAgentId agentTier taskId componentId
                            activeDefeaters obligationKind requiredEvidenceCsv
                            minTrustRole disclosureFloorRaw dependsOnCsv afterCsv
                            premiseIdsCsv contradictingEvidenceCsv
                            ruleFacet ruleSignalsCsv ruleImpliesCsv
                            importOrgCsv contractFileCsv contractRef
                            originModule originSource originId
                            claimOwnerActor claimState
                            frontierStatus dischargedAtCut
                            dischargeEvidenceCsv dischargeTrustTier dischargeReceipt
                            attestationLedger attestedImportedDischarges
                            byteStart byteEnd)))
                    (add-edge! src-node-id qid 'HAS_HEADLINE)
                    (let (parent-h (enclosing-headline-record r by-id))
                      (when parent-h
                        (let (pqid (hash-get headline-qid (.ref parent-h 'id)))
                          (when pqid (add-edge! pqid qid 'PARENT_OF)))))
                    (for-each
                     (lambda (dep)
                       (set! deferred-links (cons (list 'depends-on sid qid dep) deferred-links)))
                     (append (split-csv dependsOnCsv) (split-csv afterCsv)))
                    (when (not (string-empty? originId))
                      (set! deferred-links
                        (cons (list 'evolved-from originSource qid originId) deferred-links)))))))
            records)
           ;; 2. Project Drawers & Special Blocks (e.g. RESULTS, THINKING)
           (let ((drawer-qid-by-rid (make-hash-table)))
             (for-each
              (lambda (r)
                (when (member (.ref r 'kind) '("drawer" "special-block"))
                  (let* ((rid (.ref r 'id))
                         (dqid (digest (list 'org-drawer.v1 sid (.ref r 'start) (.ref r 'end))))
                         (owner-h (enclosing-headline-record r by-id))
                         (headlineId (or (and owner-h (hash-get headline-qid (.ref owner-h 'id))) ""))
                         (headlinePropertyId (or (and owner-h (hash-get headline-prop-id (.ref owner-h 'id))) ""))
                         (drawerName (string-upcase (string-trim (or (org-source-element-field r "name") ""))))
                         (drawerKind (string-copy (.ref r 'kind)))
                         (raw-slice (utf8-slice bytes (.ref r 'start) (.ref r 'end)))
                         (bodyText (let* ((nl (string-index raw-slice #\newline))
                                          (after-first (if nl (substring raw-slice (+ nl 1) (string-length raw-slice)) ""))
                                          (trimmed (string-trim after-first))
                                          (lines (reverse (string-split after-first #\newline)))
                                          (drop-end
                                           (let loop ((ls lines))
                                             (cond
                                              ((null? ls) '())
                                              ((string-empty? (string-trim (car ls))) (loop (cdr ls)))
                                              (else (reverse (cdr ls)))))))
                                     (if (null? drop-end) trimmed
                                       (string-trim (string-join drop-end "\n")))))
                         (byteStart (.ref r 'start))
                         (byteEnd (.ref r 'end)))
                    (hash-put! drawer-qid-by-rid rid dqid)
                    (let ((identity dqid)
                          (label 'OrgDrawer)
                          (sourceId sid))
                      (add-node! dqid
                        (.o identity label sourceId headlineId headlinePropertyId
                            drawerName drawerKind bodyText byteStart byteEnd)))
                    (if (not (string-empty? headlineId))
                      (add-edge! headlineId dqid 'HAS_DRAWER)
                      (add-edge! src-node-id dqid 'HAS_DRAWER))
                    (let (parent-rec (and (.ref r 'parent) (hash-get by-id (.ref r 'parent))))
                      (when (and parent-rec (equal? (.ref parent-rec 'kind) "drawer"))
                        (let (pdqid (hash-get drawer-qid-by-rid (.ref parent-rec 'id)))
                          (when pdqid (add-edge! pdqid dqid 'CONTAINS_DRAWER))))))))
              records)
             ;; 3. Project Plain-List / Checklist Items (`item`)
             (for-each
              (lambda (r)
                (when (equal? (.ref r 'kind) "item")
                  (let* ((iqid (digest (list 'org-item.v1 sid (.ref r 'start) (.ref r 'end))))
                         (owner-h (enclosing-headline-record r by-id))
                         (headlineId (or (and owner-h (hash-get headline-qid (.ref owner-h 'id))) ""))
                         (headlinePropertyId (or (and owner-h (hash-get headline-prop-id (.ref owner-h 'id))) ""))
                         (bullet (string-trim (or (org-source-element-field r "bullet") "-")))
                         (tag (string-trim (or (org-source-element-field r "tag") "")))
                         (raw-slice (string-trim (utf8-slice bytes (.ref r 'start) (.ref r 'end))))
                         (first-line (car (string-split raw-slice #\newline)))
                         (byteStart (.ref r 'start))
                         (byteEnd (.ref r 'end)))
                    (let-values (((checkbox checkboxRaw checkboxState)
                                  (normalize-checkbox (org-source-element-field r "checkbox"))))
                      (let* ((after-bullet
                              (if (string-prefix? bullet first-line)
                                (string-trim (substring first-line (string-length bullet) (string-length first-line)))
                                first-line))
                             (itemText
                              (if (and (not (string-empty? checkbox))
                                       (>= (string-length after-bullet) 3)
                                       (char=? (string-ref after-bullet 0) #\[)
                                       (char=? (string-ref after-bullet 2) #\]))
                                (string-trim (substring after-bullet 3 (string-length after-bullet)))
                                after-bullet))
                             (identity iqid)
                             (label 'OrgListItem)
                             (sourceId sid))
                        (add-node! iqid
                          (.o identity label sourceId headlineId headlinePropertyId
                              bullet checkbox checkboxRaw checkboxState tag
                              itemText byteStart byteEnd))
                        (if (not (string-empty? headlineId))
                          (add-edge! headlineId iqid 'HAS_ITEM)
                          (add-edge! src-node-id iqid 'HAS_ITEM)))))))
              records)
             ;; 4. Project Source Blocks / Org-Babel Units (`src-block`)
             (for-each
              (lambda (r)
                (when (equal? (.ref r 'kind) "src-block")
                  (let* ((bqid (digest (list 'org-src-block.v1 sid (.ref r 'start) (.ref r 'end))))
                         (owner-h (enclosing-headline-record r by-id))
                         (headlineId (or (and owner-h (hash-get headline-qid (.ref owner-h 'id))) ""))
                         (headlinePropertyId (or (and owner-h (hash-get headline-prop-id (.ref owner-h 'id))) ""))
                         (name-kw
                          (find (lambda (kw)
                                  (and (equal? (.ref kw 'parent) (.ref r 'parent))
                                       (string-ci=? (or (org-source-element-field kw "key") "") "NAME")
                                       (<= (.ref kw 'end) (.ref r 'start))
                                       (string-empty? (string-trim (utf8-slice bytes (.ref kw 'end) (.ref r 'start))))))
                                (reverse keywords-ordered)))
                         (blockName (string-trim (or (and name-kw (org-source-element-field name-kw "value")) "")))
                         (language (string-trim (or (org-source-element-field r "language") "")))
                         (hdr (parse-header-arguments r))
                         (model (string-copy (or (hash-get hdr "model") "")))
                         (thinking (string-copy (or (hash-get hdr "thinking") "")))
                         (resultsMode (string-copy (or (hash-get hdr "results") "")))
                         (tier (string-copy (or (hash-get hdr "tier") "")))
                         (rawBody (string-copy (or (org-source-element-field r "raw-body") "")))
                         (res-kw
                          (and (not (string-empty? blockName))
                               (find (lambda (kw)
                                       (and (equal? (.ref kw 'parent) (.ref r 'parent))
                                            (string-ci=? (or (org-source-element-field kw "key") "") "RESULTS")
                                            (equal? (string-trim (or (org-source-element-field kw "value") "")) blockName)
                                            (>= (.ref kw 'start) (.ref r 'end))))
                                     keywords-ordered)))
                         (res-drawer
                          (and res-kw
                               (find (lambda (dr)
                                       (and (equal? (.ref dr 'parent) (.ref r 'parent))
                                            (string-ci=? (or (org-source-element-field dr "name") "") "RESULTS")
                                            (>= (.ref dr 'start) (.ref res-kw 'end))
                                            (string-empty? (string-trim (utf8-slice bytes (.ref res-kw 'end) (.ref dr 'start))))))
                                     drawers-ordered)))
                         (hasResults (and res-drawer #t))
                         (res-dqid (and res-drawer (hash-get drawer-qid-by-rid (.ref res-drawer 'id))))
                         (res-node (and res-dqid (yuanxu-graph-node-payload (hash-get node-table res-dqid))))
                         (thinking-block
                          (and res-drawer
                               (find (lambda (sb)
                                       (string-ci=? (or (org-source-element-field sb "name") "") "THINKING"))
                                     (or (hash-get special-blocks-by-parent (.ref res-drawer 'id)) '()))))
                         (tb-dqid (and thinking-block (hash-get drawer-qid-by-rid (.ref thinking-block 'id))))
                         (tb-node (and tb-dqid (yuanxu-graph-node-payload (hash-get node-table tb-dqid))))
                         (thinkingText (string-copy (or (and tb-node (.ref tb-node 'bodyText)) "")))
                         (resultsText (string-copy (or (and res-node
                                                            (if thinking-block
                                                              (string-trim
                                                               (string-append
                                                                (utf8-slice bytes
                                                                            (+ (.ref res-drawer 'start) 10)
                                                                            (.ref thinking-block 'start))
                                                                "\n"
                                                                (utf8-slice bytes
                                                                            (.ref thinking-block 'end)
                                                                            (max (.ref thinking-block 'end)
                                                                                 (- (.ref res-drawer 'end) 6)))))
                                                              (.ref res-node 'bodyText)))
                                                       "")))
                         (byteStart (if name-kw (.ref name-kw 'start) (.ref r 'start)))
                         (byteEnd (.ref r 'end))
                         (resultsSpanStart (if res-kw (.ref res-kw 'start) -1))
                         (resultsSpanEnd (if res-drawer (.ref res-drawer 'end) -1))
                         (identity bqid)
                         (label 'OrgSrcBlock)
                         (sourceId sid))
                    (add-node! bqid
                      (.o identity label sourceId headlineId headlinePropertyId
                          blockName language model thinking resultsMode tier
                          rawBody hasResults resultsText thinkingText
                          byteStart byteEnd resultsSpanStart resultsSpanEnd))
                    (add-edge! src-node-id bqid 'HAS_SRC_BLOCK)
                    (when (not (string-empty? headlineId))
                      (add-edge! headlineId bqid 'HAS_SRC_BLOCK))
                    (when res-dqid
                      (add-edge! bqid res-dqid 'PRODUCES_RESULTS)))))
              records)
             ;; 5. Project Links (`link`, including `attachment:` and `id:`)
             (for-each
              (lambda (r)
                (when (equal? (.ref r 'kind) "link")
                  (let* ((lqid (digest (list 'org-link.v1 sid (.ref r 'start) (.ref r 'end))))
                         (owner-h (enclosing-headline-record r by-id))
                         (headlineId (or (and owner-h (hash-get headline-qid (.ref owner-h 'id))) ""))
                         (headlinePropertyId (or (and owner-h (hash-get headline-prop-id (.ref owner-h 'id))) ""))
                         (attachDir (or (and owner-h (hash-get headline-attach-dir (.ref owner-h 'id))) ""))
                         (rawPath (string-trim (or (org-source-element-field r "path") "")))
                         (description (string-trim (or (org-source-element-field r "description") "")))
                         (linkKind (org-link-kind rawPath))
                         (protocol (if (equal? linkKind "uri") (org-link-protocol rawPath)
                                     (if (equal? linkKind "id") "id" linkKind)))
                         (targetPath (cond
                                      ((equal? protocol "attachment") (org-link-attachment-path rawPath))
                                      ((equal? protocol "id")
                                       (let (tk (org-link-target-key rawPath))
                                         (if (string-prefix? "id:" tk)
                                           (substring tk 3 (string-length tk))
                                           tk)))
                                      (else rawPath)))
                         (imageLink (and (org-image-link? targetPath) #t))
                         (byteStart (.ref r 'start))
                         (byteEnd (.ref r 'end))
                         (identity lqid)
                         (label 'OrgLink)
                         (sourceId sid))
                    (add-node! lqid
                      (.o identity label sourceId headlineId headlinePropertyId
                          rawPath linkKind protocol targetPath description
                          imageLink attachDir byteStart byteEnd))
                    (if (not (string-empty? headlineId))
                      (add-edge! headlineId lqid 'HAS_LINK)
                      (add-edge! src-node-id lqid 'HAS_LINK))
                    (when (equal? protocol "id")
                      (set! deferred-links (cons (list 'link-id sid lqid targetPath) deferred-links))))))
              records)))))
     sources)
    (for-each
     (lambda (entry)
       (match entry
         (['depends-on sid from-qid ref]
          (let (to-qid (or (hash-get headline-by-anchor (string-append sid "#" ref))
                           (hash-get headline-by-anchor ref)))
            (when (and to-qid (hash-get node-table to-qid))
              (add-edge! from-qid to-qid 'DEPENDS_ON))))
         (['evolved-from origin-src from-qid origin-id]
          (let (to-qid (or (and (not (string-empty? origin-src))
                                (hash-get headline-by-anchor (string-append origin-src "#" origin-id)))
                           (hash-get headline-by-anchor origin-id)))
            (when (and to-qid (hash-get node-table to-qid))
              (add-edge! from-qid to-qid 'EVOLVED_FROM))))
         (['link-id sid from-lqid target-id]
          (let (to-qid (or (hash-get headline-by-anchor (string-append sid "#" target-id))
                           (hash-get headline-by-anchor target-id)))
            (when (and to-qid (hash-get node-table to-qid))
              (add-edge! from-lqid to-qid 'LINKS_TO_HEADLINE))))))
     (reverse deferred-links))
    (let* ((element-identities (reverse node-order))
           (ordered-edges (reverse edge-order))
           (source-digests (map (lambda (s) (string-copy (.ref s 'semantic-digest))) sources))
           (source-texts (reverse collected-texts))
           (semantic-revision
            (digest (list 'context-org-element-graph.v1 identity source-digests
                          element-identities ordered-edges)))
           (element-space
            (.o (:: @ AgenticAILabQueryElementSpace.)
                identity semantic-revision element-identities complete?))
           (graph (yuanxu-graph identity
                                (map (cut hash-get node-table <>) element-identities)
                                (map (cut hash-get edge-table <>) ordered-edges))))
      (.o (:: @ AiAgenticContextOrgElementGraph.)
          identity semantic-revision element-space graph
          source-digests source-texts element-identities complete?))))
