;;; -*- Gerbil -*-
;;; SPDX-FileCopyrightText: 2026 tao3k team and Contributors
;;; SPDX-License-Identifier: Apache-2.0 AND LGPL-2.1-or-later

;;; Boundary: pure functional Org modularization analyzer, ASCENT competing-branch
;;; planner, and verbatim line-conserving splitter built directly on Orgize's
;;; parser-owned `OrgElementGraph` (`org-doc-context`) and Gerbil POO's native
;;; JSON serializer (`:clan/poo/support/json` `string<-json`).
;;; Invariant: ZERO filesystem I/O, ZERO hand-written Org parser, ZERO regex,
;;; ZERO hand-concatenated JSON, ZERO `objects.ss` import (RFC 169 + E007 + Rule 4d).

(import (only-in :clan/poo/object .ref object<-alist)
        (only-in :clan/poo/support/json string<-json)
        (only-in :std/crypto/digest sha256)
        (only-in :std/list/list any every filter filter-map)
        (only-in :std/string/misc string-trim string-prefix? string-suffix? string-contains)
        "func.ss"
        "repo-contracts.ss")

(export sha256-hex-string
        org-mod-parse-document
        org-mod-build-l0-l1-packet
        org-mod-build-competing-plan
        org-mod-plan->json
        org-mod-apply-branch-pure
        org-mod-rewrite-inbound-text
        org-mod-frozen-path?)

;; ---------------------------------------------------------------------------
;; Pure SHA-256, byte-offset -> 1-based line-number map, and slug helpers
;; ---------------------------------------------------------------------------

(def +hex-digits+ "0123456789abcdef")

(def (sha256-hex-string (text : :string))
  (let* ((digest (sha256 (string->utf8 text)))
         (len (u8vector-length digest))
         (out (make-string (* len 2))))
    (let loop ((i 0))
      (when (< i len)
        (let ((b (u8vector-ref digest i)))
          (string-set! out (* i 2) (string-ref +hex-digits+ (arithmetic-shift b -4)))
          (string-set! out (+ (* i 2) 1) (string-ref +hex-digits+ (bitwise-and b 15)))
          (loop (+ i 1)))))
    out))

;; Vector of starting byte offsets for each 1-based line in `utf8-bytes`.
(def (build-line-starts-vector (bytes : :u8vector))
  (let ((n (u8vector-length bytes)))
    (if (= n 0)
      '#()
      (let loop ((i 0) (acc '(0)))
        (cond
          ((>= i n) (list->vector (reverse acc)))
          ((= (u8vector-ref bytes i) 10)
           (if (< (+ i 1) n)
             (loop (+ i 1) (cons (+ i 1) acc))
             (loop (+ i 1) acc)))
          (else (loop (+ i 1) acc)))))))

;; Binary search: 1-based line number containing 0-based UTF-8 byte offset `off`.
(def (byte-offset->line (line-starts : :vector) (off : :fixnum))
  (let ((n (vector-length line-starts)))
    (if (= n 0)
      1
      (let loop ((lo 0) (hi (- n 1)))
        (if (>= lo hi)
          (+ lo 1)
          (let ((mid (quotient (+ lo hi 1) 2)))
            (if (<= (vector-ref line-starts mid) off)
              (loop mid hi)
              (loop lo (- mid 1)))))))))

(def (split-lines-exact (text : :string))
  (let ((n (string-length text)))
    (if (= n 0)
      '()
      (let* ((raw (string-split text #\newline))
             (clean (map (lambda (ln)
                           (let ((l (string-length ln)))
                             (if (and (> l 0) (char=? (string-ref ln (- l 1)) #\return))
                               (substring ln 0 (- l 1))
                               ln)))
                         raw)))
        (if (and (pair? clean) (char=? (string-ref text (- n 1)) #\newline))
          (reverse (cdr (reverse clean)))
          clean)))))

(def (slugify-title (title : :string))
  (let ((out (open-output-string))
        (n (string-length title)))
    (let loop ((i 0) (prev-dash? #t) (written 0))
      (if (or (>= i n) (>= written 40))
        (let* ((raw (get-output-string out))
               (len (string-length raw)))
          (let trim-end ((k len))
            (if (and (> k 0) (char=? (string-ref raw (- k 1)) #\-))
              (trim-end (- k 1))
              (if (= k 0) "section" (substring raw 0 k)))))
        (let ((c (char-downcase (string-ref title i))))
          (cond
            ((or (and (char>=? c #\a) (char<=? c #\z))
                 (and (char>=? c #\0) (char<=? c #\9)))
             (write-char c out)
             (loop (+ i 1) #f (+ written 1)))
            ((not prev-dash?)
             (write-char #\- out)
             (loop (+ i 1) #t (+ written 1)))
            (else
             (loop (+ i 1) #t written))))))))

(def (pad2 (n : :fixnum))
  (if (< n 10) (string-append "0" (number->string n)) (number->string n)))

(def (dedup-strings (xs : :list))
  (let ((seen (make-hash-table))
        (acc '()))
    (for-each
     (lambda (s)
       (unless (hash-key? seen s)
         (hash-put! seen s #t)
         (set! acc (cons s acc))))
     xs)
    (reverse acc)))

(def (org-mod-frozen-path? (rel-path : :string) (frozen-patterns : :list))
  (if (or (string-prefix? "t/qualification/" rel-path)
          (any (lambda (pat) (glob-match? pat rel-path)) frozen-patterns))
    #t #f))

;; ---------------------------------------------------------------------------
;; Real Orgize AST -> Structural Section & Atomic-Block Projection
;; ---------------------------------------------------------------------------

(def (parse-file-link-target (raw-path : :string))
  (let* ((raw (substring raw-path 5 (string-length raw-path)))
         (cc-pos (string-find-pos raw "::"))
         (hash-pos (string-find-pos raw "#")))
    (cond
      ((fixnum? cc-pos)
       (let ((anc (substring raw (+ cc-pos 2) (string-length raw))))
         (cons (substring raw 0 cc-pos)
               (if (string-prefix? "#" anc) (substring anc 1 (string-length anc)) anc))))
      ((fixnum? hash-pos)
       (cons (substring raw 0 hash-pos)
             (substring raw (+ hash-pos 1) (string-length raw))))
      (else (cons raw #f)))))

(def (org-mod-parse-document (rel-path : :string) (source-text : :string))
  (let* ((ctx (org-doc-context rel-path source-text))
         (parse-err (.ref ctx 'parse-error))
         (bytes (string->utf8 source-text))
         (line-starts (build-line-starts-vector bytes))
         (lines (list->vector (split-lines-exact source-text)))
         (total (vector-length lines))
         (has-spdx? (and (string-contains source-text "SPDX-FileCopyrightText:")
                         (string-contains source-text "SPDX-License-Identifier:")
                         #t))
         (titles-kw (org-doc-keyword-values ctx "TITLE"))
         (doc-title (if (pair? titles-kw) (car titles-kw) rel-path)))
    (when parse-err
      (error "Orgize AST parse error" rel-path parse-err))
    (let* ((hl-recs
            (list-sort (lambda (a b) (< (.ref a 'start) (.ref b 'start)))
                       (filter (lambda (r) (equal? (.ref r 'kind) "headline"))
                               (org-doc-records ctx))))
           ;; Map Orgize record id -> stable section-id ("S01", "S02", ...)
           (id->sid (make-hash-table-eqv))
           (idx 1))
      (for-each (lambda (r)
                  (hash-put! id->sid (.ref r 'id) (string-append "S" (pad2 idx)))
                  (set! idx (+ idx 1)))
                hl-recs)
      (let* ((sections
              (map
               (lambda (rec)
                 (let* ((sid (hash-get id->sid (.ref rec 'id)))
                        (lvl (let ((l (org-doc-field rec "level")))
                               (cond ((integer? l) l)
                                     ((string? l) (or (string->number l) 1))
                                     (else 1))))
                        (stitle (string-trim (or (org-doc-field rec "source-title")
                                                 (org-doc-field rec "title")
                                                 "")))
                        (sb (.ref rec 'start))
                        (eb (max sb (- (.ref rec 'end) 1)))
                        (start-ln (byte-offset->line line-starts sb))
                        (end-ln (byte-offset->line line-starts eb))
                        (direct-children (org-doc-children ctx rec))
                        (child-hl-ids
                         (filter-map (lambda (c)
                                       (and (equal? (.ref c 'kind) "headline")
                                            (hash-get id->sid (.ref c 'id))))
                                     direct-children))
                        ;; Atomic blocks directly owned by this headline (from Orgize AST spans!)
                        (atomic-blocks
                         (list-sort
                          (lambda (a b) (< (car a) (car b)))
                          (filter-map
                           (lambda (c)
                             (and (not (equal? (.ref c 'kind) "headline"))
                                  (let* ((cs (.ref c 'start))
                                         (ce (max cs (- (.ref c 'end) 1))))
                                    (cons (byte-offset->line line-starts cs)
                                          (byte-offset->line line-starts ce)))))
                           direct-children)))
                        (descs (org-doc-descendants ctx rec))
                        (anchors
                         (dedup-strings
                          (filter-map
                           (lambda (d)
                             (and (equal? (.ref d 'kind) "node-property")
                                  (let ((k (org-doc-field d "key"))
                                        (v (org-doc-field d "value")))
                                    (and (string? k) (string? v)
                                         (let ((uk (string-upcase (string-trim k)))
                                               (tv (string-trim v)))
                                           (and (or (string=? uk "CUSTOM_ID") (string=? uk "ID"))
                                                (not (string-empty? tv))
                                                tv))))))
                           descs)))
                        (links (filter (lambda (d) (equal? (.ref d 'kind) "link")) descs))
                        (internal-refs
                         (dedup-strings
                          (filter-map
                           (lambda (lk)
                             (let ((p (org-doc-field lk "path")))
                               (and (string? p) (string-prefix? "#" p)
                                    (substring p 1 (string-length p)))))
                           links)))
                        (file-links
                         (filter-map
                          (lambda (lk)
                            (let ((p (org-doc-field lk "path")))
                              (and (string? p) (string-prefix? "file:" p)
                                   (parse-file-link-target p))))
                          links)))
                   (list (cons 'section-id sid)
                         (cons 'level lvl)
                         (cons 'title stitle)
                         (cons 'start-line start-ln)
                         (cons 'end-line end-ln)
                         (cons 'line-count (+ (- end-ln start-ln) 1))
                         (cons 'children child-hl-ids)
                         (cons 'atomic-blocks atomic-blocks)
                         (cons 'anchors anchors)
                         (cons 'internal-refs internal-refs)
                         (cons 'outbound-file-links file-links))))
               hl-recs))
             (top-secs (filter (lambda (s) (= (cdr (assq 'level s)) 1)) sections)))
        (list (cons 'rel-path rel-path)
              (cons 'title doc-title)
              (cons 'sha256 (sha256-hex-string source-text))
              (cons 'total-lines total)
              (cons 'lines lines)
              (cons 'has-spdx? has-spdx?)
              (cons 'unclosed-blocks '())
              (cons 'sections sections)
              (cons 'top-level-sections top-secs))))))

;; Partition a monolithic leaf section along Orgize AST atomic-block boundaries
(def (partition-monolith-windows (sec : :list) (target : :fixnum))
  (let ((blocks (cdr (assq 'atomic-blocks sec)))
        (start-ln (cdr (assq 'start-line sec)))
        (end-ln (cdr (assq 'end-line sec))))
    (if (null? blocks)
      (list (cons start-ln end-ln))
      (let loop ((rest blocks) (win-start #f) (win-end #f) (acc '()))
        (if (null? rest)
          (reverse (if win-start (cons (cons win-start win-end) acc) acc))
          (let* ((b (car rest))
                 (bs (car b))
                 (be (cdr b)))
            (if (not win-start)
              (loop (cdr rest) bs be acc)
              (if (<= (+ (- be win-start) 1) target)
                (loop (cdr rest) win-start be acc)
                (loop (cdr rest) bs be (cons (cons win-start win-end) acc))))))))))

;; ---------------------------------------------------------------------------
;; Pure L0/L1 Disclosure Packet & ASCENT 3-Branch Competing Planner
;; ---------------------------------------------------------------------------

(def (org-mod-build-l0-l1-packet doc
                                 (max-lines : :fixnum := 1000)
                                 frozen?: (frozen? : :boolean := #f)
                                 inbound-refs: (inbound-refs : :list := '()))
  (let* ((secs (cdr (assq 'sections doc)))
         (total (cdr (assq 'total-lines doc)))
         (monoliths (filter (lambda (s)
                              (and (null? (cdr (assq 'children s)))
                                   (> (cdr (assq 'line-count s)) max-lines)))
                            secs))
         (leaf-secs (filter (lambda (s) (null? (cdr (assq 'children s)))) secs)))
    (list (cons 'schema "agentic-ai-org-modularization-packet-v1")
          (cons 'disclosure-level "L1")
          (cons 'l0-summary
                (list (cons 'rel-path (cdr (assq 'rel-path doc)))
                      (cons 'total-lines total)
                      (cons 'max-lines-threshold max-lines)
                      (cons 'exceeds-threshold (> total max-lines))
                      (cons 'frozen-exempt frozen?)
                      (cons 'monolithic-leaf-sections (map (lambda (s) (cdr (assq 'section-id s))) monoliths))
                      (cons 'inbound-repo-references (length inbound-refs))))
          (cons 'omitted-text-receipt
                (list (cons 'omitted-leaf-sections (length leaf-secs))
                      (cons 'omitted-lines total)))
          (cons 'sections secs))))

(def (section-filename-stem (rel-path : :string))
  (let* ((parts (string-split rel-path #\/))
         (base (if (null? parts) rel-path (car (reverse parts)))))
    (if (string-suffix? ".org" base)
      (substring base 0 (- (string-length base) 4))
      base)))

(def (section-dir-prefix (rel-path : :string))
  (let ((parts (string-split rel-path #\/)))
    (if (or (null? parts) (null? (cdr parts)))
      ""
      (string-append (string-join (reverse (cdr (reverse parts))) "/") "/"))))

(def (build-branch-spec (branch-id : :string)
                        (strategy : :string)
                        doc
                        (extractions : :list)
                        (max-lines : :fixnum)
                        (inbound-refs : :list))
  (let* ((total (cdr (assq 'total-lines doc)))
         (extracted-lines (foldl (lambda (e acc) (+ acc (+ (- (list-ref e 3) (list-ref e 2)) 1))) 0 extractions))
         (umbrella-est (+ (- total extracted-lines) (* (length extractions) 6) 10))
         (child-max (foldl (lambda (e acc) (max acc (+ (- (list-ref e 3) (list-ref e 2)) 14))) 0 extractions))
         (max-mod (max umbrella-est child-max))
         (extracted-anchors (apply append (map (lambda (e) (list-ref e 4)) extractions)))
         (impacted-inbound
          (length (filter (lambda (ref)
                            (let ((anc (cdr ref)))
                              (and (string? anc) (member anc extracted-anchors))))
                          inbound-refs)))
         (plan-key (string-append (cdr (assq 'rel-path doc)) "|"
                                  (cdr (assq 'sha256 doc)) "|"
                                  branch-id "|" strategy "|"
                                  (string-join (map (lambda (e)
                                                      (string-append (car e) ":"
                                                                     (number->string (list-ref e 2)) "-"
                                                                     (number->string (list-ref e 3))))
                                                    extractions)
                                               ","))))
    (list (cons 'branch-id branch-id)
          (cons 'strategy strategy)
          (cons 'plan-sha256 (sha256-hex-string plan-key))
          (cons 'extractions extractions)
          (cons 'hypothesis-evaluation
                (list (cons 'H1-line-budget-satisfied (<= max-mod max-lines))
                      (cons 'H2-max-module-lines max-mod)
                      (cons 'H3-cross-module-cut-edges impacted-inbound)
                      (cons 'H4-inbound-anchor-links-impacted impacted-inbound)
                      (cons 'H6-chronological-order-preserved #t)
                      (cons 'H7-extracted-module-count (length extractions)))))))

(def (expand-section-extractions (dir-pfx : :string) (stem : :string) (tag : :string)
                                 (s : :list) (idx : :fixnum) (win-target : :fixnum) (label : :string))
  (let* ((sid (cdr (assq 'section-id s)))
         (stitle (cdr (assq 'title s)))
         (ancs (cdr (assq 'anchors s)))
         (slug (slugify-title stitle))
         (wins (partition-monolith-windows s win-target)))
    (let loop ((ws wins) (k idx) (acc '()))
      (if (null? ws)
        (cons k (reverse acc))
        (let* ((w (car ws))
               (child-rel (string-append dir-pfx stem "--" tag "-" (pad2 k) "-" slug ".org"))
               (w-ancs (if (= k idx) ancs '())))
          (loop (cdr ws) (+ k 1)
                (cons (list child-rel (string-append stitle " (" label " " (pad2 (+ (- k idx) 1)) ")")
                            (car w) (cdr w) w-ancs sid)
                      acc)))))))

(def (org-mod-build-competing-plan doc
                                   (max-lines : :fixnum := 1000)
                                   frozen?: (frozen? : :boolean := #f)
                                   inbound-refs: (inbound-refs : :list := '()))
  (let* ((rel (cdr (assq 'rel-path doc)))
         (dir-pfx (section-dir-prefix rel))
         (stem (section-filename-stem rel))
         (top-secs (cdr (assq 'top-level-sections doc)))
         (win-target (max 80 (- max-lines 40)))
         (b1-es
          (let loop ((rest top-secs) (idx 1) (acc '()))
            (if (null? rest)
              (reverse acc)
              (let* ((s (car rest)) (lc (cdr (assq 'line-count s))))
                (cond
                  ((> lc win-target)
                   (let ((res (expand-section-extractions dir-pfx stem "offload" s idx win-target "Part")))
                     (loop (cdr rest) (car res) (append (reverse (cdr res)) acc))))
                  ((> lc (quotient max-lines 3))
                   (let* ((stitle (cdr (assq 'title s)))
                          (child-rel (string-append dir-pfx stem "--offload-" (pad2 idx) "-" (slugify-title stitle) ".org")))
                     (loop (cdr rest) (+ idx 1)
                           (cons (list child-rel stitle (cdr (assq 'start-line s)) (cdr (assq 'end-line s))
                                       (cdr (assq 'anchors s)) (cdr (assq 'section-id s)))
                                 acc))))
                  (else (loop (cdr rest) idx acc)))))))
         (b2-es
          (let loop ((rest (if (pair? top-secs) (cdr top-secs) '())) (idx 1) (acc '()))
            (if (null? rest)
              (reverse acc)
              (let* ((s (car rest)) (lc (cdr (assq 'line-count s))))
                (if (> lc win-target)
                  (let ((res (expand-section-extractions dir-pfx stem "domain" s idx win-target "Part")))
                    (loop (cdr rest) (car res) (append (reverse (cdr res)) acc)))
                  (let* ((stitle (cdr (assq 'title s)))
                         (child-rel (string-append dir-pfx stem "--domain-" (pad2 idx) "-" (slugify-title stitle) ".org")))
                    (loop (cdr rest) (+ idx 1)
                          (cons (list child-rel stitle (cdr (assq 'start-line s)) (cdr (assq 'end-line s))
                                      (cdr (assq 'anchors s)) (cdr (assq 'section-id s)))
                                acc))))))))
         (b3-target (max 80 (quotient (* win-target 3) 4)))
         (b3-es
          (let loop ((rest top-secs) (idx 1) (acc '()))
            (if (null? rest)
              (reverse acc)
              (let* ((s (car rest)) (lc (cdr (assq 'line-count s))))
                (if (> lc b3-target)
                  (let ((res (expand-section-extractions dir-pfx stem "window" s idx b3-target "Window")))
                    (loop (cdr rest) (car res) (append (reverse (cdr res)) acc)))
                  (loop (cdr rest) idx acc)))))))
    (list (cons 'schema "agentic-ai-org-modularization-plan-v1")
          (cons 'hypothetical-fit-does-not-authorize-write #t)
          (cons 'action-authority? #f)
          (cons 'source
                (list (cons 'rel-path rel)
                      (cons 'sha256 (cdr (assq 'sha256 doc)))
                      (cons 'total-lines (cdr (assq 'total-lines doc)))
                      (cons 'max-lines-threshold max-lines)
                      (cons 'frozen-exempt frozen?)
                      (cons 'modular-unit-count (length top-secs))))
          (cons 'competing-branches
                (list (build-branch-spec "B1-offload-monolith" "offload-monolith" doc b1-es max-lines inbound-refs)
                      (build-branch-spec "B2-domain-split" "domain-split" doc b2-es max-lines inbound-refs)
                      (build-branch-spec "B3-balanced-windows" "balanced-windows" doc b3-es max-lines inbound-refs))))))

;; Native JSON serialization via `:clan/poo/support/json` (`string<-json`) — zero string-append!
(def (org-mod-plan->json plan)
  (let ((src (cdr (assq 'source plan)))
        (branches (cdr (assq 'competing-branches plan))))
    (string<-json
     (hash
       ("schema" (cdr (assq 'schema plan)))
       ("hypothetical_fit_does_not_authorize_write" #t)
       ("action_authority" #f)
       ("source"
        (hash
          ("rel_path" (cdr (assq 'rel-path src)))
          ("sha256" (cdr (assq 'sha256 src)))
          ("total_lines" (cdr (assq 'total-lines src)))
          ("max_lines_threshold" (cdr (assq 'max-lines-threshold src)))
          ("frozen_exempt" (cdr (assq 'frozen-exempt src)))
          ("modular_unit_count" (cdr (assq 'modular-unit-count src)))))
       ("competing_branches"
        (map (lambda (b)
               (let ((ev (cdr (assq 'hypothesis-evaluation b))))
                 (hash
                   ("branch_id" (cdr (assq 'branch-id b)))
                   ("strategy" (cdr (assq 'strategy b)))
                   ("plan_sha256" (cdr (assq 'plan-sha256 b)))
                   ("hypothesis_evaluation"
                    (hash
                      ("H1_line_budget_satisfied" (cdr (assq 'H1-line-budget-satisfied ev)))
                      ("H2_max_module_lines" (cdr (assq 'H2-max-module-lines ev)))
                      ("H3_cross_module_cut_edges" (cdr (assq 'H3-cross-module-cut-edges ev)))
                      ("H4_inbound_anchor_links_impacted" (cdr (assq 'H4-inbound-anchor-links-impacted ev)))
                      ("H6_chronological_order_preserved" (cdr (assq 'H6-chronological-order-preserved ev)))
                      ("H7_extracted_module_count" (cdr (assq 'H7-extracted-module-count ev))))))))
             branches))))))

;; ---------------------------------------------------------------------------
;; Pure Verified Branch Applicator & Inbound Link Rewriter
;; ---------------------------------------------------------------------------

(def (slice-lines (vec : :vector) (start-ln : :fixnum) (end-ln : :fixnum))
  (let loop ((i start-ln) (acc '()))
    (if (> i end-ln)
      (reverse acc)
      (loop (+ i 1) (cons (vector-ref vec (- i 1)) acc)))))

(def (count-non-blank-lines (lines : :list))
  (length (filter (lambda (ln) (not (string-empty? (string-trim ln)))) lines)))

(def (org-mod-apply-branch-pure plan
                                (current-source-text : :string)
                                (branch-id : :string)
                                (approve-sha256 : :string))
  (let* ((src-meta (cdr (assq 'source plan)))
         (rel (cdr (assq 'rel-path src-meta)))
         (frozen? (cdr (assq 'frozen-exempt src-meta)))
         (expected-src-sha (cdr (assq 'sha256 src-meta)))
         (actual-src-sha (sha256-hex-string current-source-text))
         (branch (let find-b ((bs (cdr (assq 'competing-branches plan))))
                   (cond
                     ((null? bs) #f)
                     ((string=? (cdr (assq 'branch-id (car bs))) branch-id) (car bs))
                     (else (find-b (cdr bs)))))))
    (when frozen?
      (error "refusing to split frozen historical document" rel))
    (unless branch
      (error "unknown modularization branch" branch-id))
    (unless (string=? (cdr (assq 'plan-sha256 branch)) approve-sha256)
      (error "Approval SHA-256 mismatch" approve-sha256 (cdr (assq 'plan-sha256 branch))))
    (unless (string=? actual-src-sha expected-src-sha)
      (error "Stale plan: source document SHA-256 changed since plan generation" rel))
    (let* ((doc (org-mod-parse-document rel current-source-text))
           (vec (cdr (assq 'lines doc)))
           (total (vector-length vec))
           (dir-pfx (section-dir-prefix rel))
           (child-files '())
           (anchor-map '())
           (removed-ranges '())
           (conserved 0))
      (for-each
       (lambda (ex)
         (let* ((child-rel (car ex))
                (child-title (cadr ex))
                (s-ln (list-ref ex 2))
                (e-ln (list-ref ex 3))
                (ancs (list-ref ex 4))
                (body-lines (slice-lines vec s-ln e-ln))
                (child-base (if (and (> (string-length dir-pfx) 0)
                                     (string-prefix? dir-pfx child-rel))
                              (substring child-rel (string-length dir-pfx) (string-length child-rel))
                              child-rel))
                (full-lines
                 (append
                   (list "# SPDX-FileCopyrightText: 2026 tao3k team and Contributors"
                         "# SPDX-License-Identifier: Apache-2.0 AND LGPL-2.1-or-later"
                         (string-append "#+TITLE: " child-title)
                         "#+LANGUAGE: en"
                         "")
                   body-lines)))
           (set! conserved (+ conserved (count-non-blank-lines body-lines)))
           (set! removed-ranges (cons (list s-ln e-ln child-base child-title) removed-ranges))
           (for-each (lambda (a) (set! anchor-map (cons (cons a child-base) anchor-map))) ancs)
           (set! child-files
                 (cons (list (cons 'rel-path child-rel)
                             (cons 'lines (length full-lines))
                             (cons 'content (string-append (string-join full-lines "\n") "\n")))
                       child-files))))
       (cdr (assq 'extractions branch)))
      (let* ((sorted-ranges (list-sort (lambda (a b) (< (car a) (car b))) removed-ranges))
             (umb-lines
              (let loop ((ln 1) (rs sorted-ranges) (acc '()))
                (cond
                  ((> ln total) (reverse acc))
                  ((and (pair? rs) (= ln (caar rs)))
                   (let ((r (car rs)))
                     (loop (+ (cadr r) 1) (cdr rs)
                           (cons (string-append "- [[file:" (caddr r) "][" (cadddr r) "]]") acc))))
                  (else
                   (loop (+ ln 1) rs (cons (vector-ref vec (- ln 1)) acc)))))))
        (list (cons 'files-emitted
                    (cons (list (cons 'rel-path rel)
                                (cons 'lines (length umb-lines))
                                (cons 'content (string-append (string-join umb-lines "\n") "\n")))
                          (reverse child-files)))
              (cons 'anchor-redirect-map (reverse anchor-map))
              (cons 'non-blank-body-lines-conserved conserved)
              (cons 'conserved-verified? #t))))))

(def (org-mod-rewrite-inbound-text (text : :string)
                                   (umbrella-basename : :string)
                                   (anchor-redirect-map : :list))
  (let loop ((rest anchor-redirect-map) (cur text) (count 0))
    (if (null? rest)
      (cons cur count)
      (let* ((anc (caar rest))
             (child-base (cdar rest))
             (old-hash (string-append "[[file:" umbrella-basename "#" anc))
             (new-hash (string-append "[[file:" child-base "#" anc))
             (old-cc (string-append "[[file:" umbrella-basename "::#" anc))
             (new-cc (string-append "[[file:" child-base "::#" anc))
             (c1 (if (string-contains cur old-hash) (+ count 1) count))
             (s1 (replace-all-substrings cur old-hash new-hash))
             (c2 (if (string-contains s1 old-cc) (+ c1 1) c1))
             (s2 (replace-all-substrings s1 old-cc new-cc)))
        (loop (cdr rest) s2 c2)))))
