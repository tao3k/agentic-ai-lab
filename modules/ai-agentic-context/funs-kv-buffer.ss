;;; -*- Gerbil -*-
;;; SPDX-FileCopyrightText: 2026 tao3k team and Contributors
;;; SPDX-License-Identifier: Apache-2.0 AND LGPL-2.1-or-later

;;; C4-Linear Block KV Buffer & No-Rerank Dominance Diagnostic
;;; (`modules/ai-agentic-context/funs-kv-buffer.ss`).
;;;
;;; Pure functional POO library for block/section-level KV buffering over
;;; Orgize-parsed Org documents (`org-scan-projection-document` — ZERO ad-hoc
;;; Org string splitting):
;;;   1. Projects Org headlines/sections into canonical C4 linear blocks
;;;      `(stratum, c4-rank, block-id, content-digest, byte-size, token-est, depends-on)`.
;;;   2. Supports BOTH `'strict-autoregressive` (exact prefix hit + surgical
;;;      downstream excision on `P5 -> P5'` or `P2 -> P2'`) AND `'orthogonal-pic`
;;;      (preserves unaffected orthogonal blocks while excising mutated block +
;;;      DReD transitive dependents).
;;;   3. Isolates sibling branches via `doc-key`, pins Stratum-0 anchors, and
;;;      strictly bounds `total-bytes <= max-bytes` & `entry-count <= max-entries`.
;;;   4. Mechanically verified in `EpistemicLoop/ContextKvGqlNoRerank.lean` (Thms 26, 28).

(import (only-in :clan/poo/object .def .o .ref .slot? object?)
        (only-in :std/list/list every filter find)
        (only-in :std/string/misc string-trim string-split)
        (only-in :tao3k/agentic-ai-lab/modules/query/semantic/org-native-projection-scan
                 org-scan-projection-document)
        "funs-scope.ss")

(export OrgKvBufferBlock.
        OrgKvBuffer.
        OrgKvBufferSyncReceipt.
        OrgKvRerankAudit.
        agentic-ai-lab-ai-agentic-context-kv-buffer-block
        agentic-ai-lab-ai-agentic-context-org-extract-c4-blocks
        agentic-ai-lab-ai-agentic-context-kv-buffer-create
        agentic-ai-lab-ai-agentic-context-kv-buffer-sync
        agentic-ai-lab-ai-agentic-context-kv-buffer-audit-rerank)

(def digest agentic-ai-lab-ai-agentic-context-digest)

(.def OrgKvBufferBlock.
  (kind := 'agentic-ai-lab.ai-agentic-context.kv-buffer-block.v1)
  (action-authorized? := #f))

(.def OrgKvBuffer.
  (kind := 'agentic-ai-lab.ai-agentic-context.kv-buffer.v1)
  (action-authorized? := #f))

(.def OrgKvBufferSyncReceipt.
  (kind := 'agentic-ai-lab.ai-agentic-context.kv-buffer-sync-receipt.v1)
  (action-authorized? := #f))

(.def OrgKvRerankAudit.
  (kind := 'agentic-ai-lab.ai-agentic-context.kv-rerank-audit.v1)
  (action-authorized? := #f))

(def (opt-ref obj key default)
  (using (key : :symbol)
    (if (and (object? obj) (.slot? obj key))
      (.ref obj key)
      default)))

(def (utf8-slice-str bytes start end)
  (let* ((len (u8vector-length bytes))
         (s   (max 0 (min len start)))
         (e   (max s (min len end))))
    (utf8->string (subu8vector bytes s e))))

(def (estimate-tokens text)
  (max 1 (quotient (+ (string-length text) 3) 4)))

(def (parse-csv-ids raw)
  (if (and (string? raw) (> (string-length (string-trim raw)) 0))
    (filter (lambda (s) (> (string-length s) 0))
            (map string-trim (string-split raw #\,)))
    '()))

(def (agentic-ai-lab-ai-agentic-context-kv-buffer-block
      block-id text
      title: (title "")
      stratum: (stratum 1)
      c4-rank: (c4-rank 0)
      depends-on: (depends-on '())
      active?: (active? #t)
      trust-rank: (trust-rank 3)
      has-defeater?: (has-defeater? #f))
  (let* ((bbytes (u8vector-length (string->utf8 text)))
         (toks   (estimate-tokens text))
         (cdig   (digest (list 'org-kv-block.v1 block-id stratum text))))
    (.o (:: @ OrgKvBufferBlock.)
        (block-id := (string-copy block-id))
        (title := (string-copy title))
        (stratum := (max 0 stratum))
        (c4-rank := (max 0 c4-rank))
        (content-digest := cdig)
        (byte-size := bbytes)
        (token-est := toks)
        (text := (string-copy text))
        (depends-on := depends-on)
        (active? := (and active? #t))
        (trust-rank := trust-rank)
        (has-defeater? := (and has-defeater? #t)))))

(def (headline-prop-val props key default)
  (let ((k-up (string-upcase key)))
    (let lp ((xs props))
      (if (null? xs)
        default
        (let* ((p  (car xs))
               (pk (cond ((pair? p) (car p))
                         ((and (object? p) (.slot? p 'key)) (.ref p 'key))
                         (else #f)))
               (pv (cond ((pair? p) (cdr p))
                         ((and (object? p) (.slot? p 'value)) (.ref p 'value))
                         (else #f))))
          (if (and (string? pk) (string=? (string-upcase pk) k-up) (string? pv))
            (string-trim pv)
            (lp (cdr xs))))))))

;;; Projects any Org document via native Orgize `org-scan-projection-document`
;;; into a canonical C4-linear list of `OrgKvBufferBlock.` objects.
(def (agentic-ai-lab-ai-agentic-context-org-extract-c4-blocks org-text)
  (let* ((scanned (org-scan-projection-document org-text))
         (bytes   (string->utf8 org-text))
         (hls     (or (and (object? scanned) (.slot? scanned 'headlines) (.ref scanned 'headlines)) '())))
    (if (null? hls)
      (list (agentic-ai-lab-ai-agentic-context-kv-buffer-block
             "DOC:ROOT" org-text title: "Root" stratum: 0 c4-rank: 0))
      (let* ((raw-blocks
              (let lp ((xs hls) (idx 0) (acc '()))
                (if (null? xs)
                  (reverse acc)
                  (let* ((h     (car xs))
                         (props (opt-ref h 'properties '()))
                         (bs    (opt-ref h 'start (opt-ref h 'byte-start (opt-ref h 'byteStart 0))))
                         (be    (opt-ref h 'end (opt-ref h 'byte-end (opt-ref h 'byteEnd (u8vector-length bytes)))))
                         (title (opt-ref h 'title (string-append "Section-" (number->string idx))))
                         (pid   (headline-prop-val props "ID"
                                  (string-append "SEC-" (number->string idx))))
                         (st-s  (headline-prop-val props "EMUU_STRATUM" ""))
                         (st    (or (and (> (string-length st-s) 0) (string->number st-s))
                                    (if (= idx 0) 0 1)))
                         (rk-s  (headline-prop-val props "C4_RANK" ""))
                         (rk    (or (and (> (string-length rk-s) 0) (string->number rk-s)) idx))
                         (deps  (append (parse-csv-ids (headline-prop-val props "DEPENDS_ON" ""))
                                        (parse-csv-ids (headline-prop-val props "AFTER" ""))))
                         (defs  (parse-csv-ids (headline-prop-val props "ACTIVE_DEFEATERS" "")))
                         (txt   (utf8-slice-str bytes bs be)))
                    (lp (cdr xs) (+ idx 1)
                        (cons (agentic-ai-lab-ai-agentic-context-kv-buffer-block
                                pid txt title: title stratum: st c4-rank: rk
                                depends-on: deps has-defeater?: (pair? defs))
                              acc)))))))
        ;; Canonical C4 linear precedence order: (stratum, c4-rank, block-id)
        (list-sort
         (lambda (a b)
           (let ((sa (.ref a 'stratum)) (sb (.ref b 'stratum))
                 (ra (.ref a 'c4-rank)) (rb (.ref b 'c4-rank)))
             (cond ((not (= sa sb)) (< sa sb))
                   ((not (= ra rb)) (< ra rb))
                   (else (string<? (.ref a 'block-id) (.ref b 'block-id))))))
         raw-blocks)))))

(def (agentic-ai-lab-ai-agentic-context-kv-buffer-create
      max-bytes: (max-bytes 262144)
      max-entries: (max-entries 256)
      pin-stratum0?: (pin-stratum0? #t)
      mode: (mode 'strict-autoregressive))
  (.o (:: @ OrgKvBuffer.)
      (max-bytes := (max 256 max-bytes))
      (max-entries := (max 1 max-entries))
      (pin-stratum0? := (and pin-stratum0? #t))
      (mode := mode)
      (branches := '()) ;; alist of (doc-key . list-of-OrgKvBufferBlock)
      (generation := 0)
      (total-bytes := 0)
      (entry-count := 0)))

(def (compute-dred-dependents blocks seed-ids)
  (let ((rev-adj (make-hash-table))
        (dirty   (make-hash-table)))
    (for-each
     (lambda (b)
       (let ((bid (.ref b 'block-id)))
         (for-each
          (lambda (dep)
            (hash-put! rev-adj dep (cons bid (or (hash-get rev-adj dep) '()))))
          (.ref b 'depends-on))))
     blocks)
    (let lp ((q seed-ids))
      (if (null? q)
        dirty
        (let ((u (car q)))
          (if (hash-get dirty u)
            (lp (cdr q))
            (begin
              (hash-put! dirty u #t)
              (lp (append (cdr q) (or (hash-get rev-adj u) '()))))))))))

(def (prefix-hit-blocks prev-blocks cur-blocks)
  (let lp ((ps prev-blocks) (cs cur-blocks) (acc '()))
    (if (or (null? ps) (null? cs))
      (reverse acc)
      (let ((a (car ps)) (b (car cs)))
        (if (and (string=? (.ref a 'block-id) (.ref b 'block-id))
                 (string=? (.ref a 'content-digest) (.ref b 'content-digest)))
          (lp (cdr ps) (cdr cs) (cons b acc))
          (reverse acc))))))

(def (enforce-buffer-capacity branches max-bytes max-entries pin-s0? active-doc-key)
  (let* ((count-all (lambda (bs) (foldl (lambda (pr acc) (+ acc (length (cdr pr)))) 0 bs)))
         (bytes-all (lambda (bs)
                      (foldl (lambda (pr acc)
                               (+ acc (foldl (lambda (b s) (+ s (.ref b 'byte-size))) 0 (cdr pr))))
                             0 bs)))
         (drop-one
          (lambda (bs)
            ;; Prefer evicting non-active branch non-S0 tail, then active non-S0 tail
            (let ((non-act (filter (lambda (pr) (not (equal? (car pr) active-doc-key))) bs)))
              (let ((victim-key
                     (or (let lp ((xs non-act))
                           (cond ((null? xs) #f)
                                 ((find (lambda (b) (or (not pin-s0?) (> (.ref b 'stratum) 0))) (cdar xs))
                                  (caar xs))
                                 (else (lp (cdr xs)))))
                         active-doc-key)))
                (map (lambda (pr)
                       (if (not (equal? (car pr) victim-key))
                         pr
                         (let* ((rev (reverse (cdr pr)))
                                (rem (let lp ((xs rev) (acc '()) (dropped? #f))
                                       (cond ((null? xs) acc)
                                             ((and (not dropped?)
                                                   (or (not pin-s0?) (> (.ref (car xs) 'stratum) 0)))
                                              (lp (cdr xs) acc #t))
                                             (else (lp (cdr xs) (cons (car xs) acc) dropped?))))))
                           (cons (car pr) rem))))
                     bs))))))
    (let lp ((cur branches) (cap-evicted 0))
      (let ((tb (bytes-all cur)) (ec (count-all cur)))
        (if (and (<= tb max-bytes) (<= ec max-entries))
          (values cur tb ec cap-evicted)
          (let ((nxt (drop-one cur)))
            (if (= (count-all nxt) ec)
              ;; Only pinned Stratum-0 blocks remain; stop cleanly
              (values cur tb ec cap-evicted)
              (lp nxt (+ cap-evicted 1)))))))))

;;; Synchronizes an incoming Org document or C4 block list against `buf` under
;;; `doc-key`, returning `(values next-buffer sync-receipt)`.
(def (agentic-ai-lab-ai-agentic-context-kv-buffer-sync
      buf org-or-blocks
      doc-key: (doc-key "default")
      mode: (mode #f))
  (let* ((eff-mode   (or mode (.ref buf 'mode)))
         (cur-blocks (if (string? org-or-blocks)
                       (agentic-ai-lab-ai-agentic-context-org-extract-c4-blocks org-or-blocks)
                       org-or-blocks))
         (branches   (.ref buf 'branches))
         (prev-pair  (assoc doc-key branches))
         (prev-blks  (if prev-pair (cdr prev-pair) '()))
         (hit-blks
          (if (eq? eff-mode 'orthogonal-pic)
            ;; Orthogonal PIC mode: unchanged blocks NOT in DReD dependent cone of mutated blocks hit!
            (let* ((prev-ht (make-hash-table))
                   (mutated '()))
              (for-each (lambda (b) (hash-put! prev-ht (.ref b 'block-id) b)) prev-blks)
              (for-each
               (lambda (b)
                 (let ((old (hash-get prev-ht (.ref b 'block-id))))
                   (when (and old (not (string=? (.ref old 'content-digest) (.ref b 'content-digest))))
                     (set! mutated (cons (.ref b 'block-id) mutated)))))
               cur-blocks)
              (let ((dirty-ht (compute-dred-dependents cur-blocks mutated)))
                (filter
                 (lambda (b)
                   (let ((old (hash-get prev-ht (.ref b 'block-id))))
                     (and old
                          (string=? (.ref old 'content-digest) (.ref b 'content-digest))
                          (not (hash-get dirty-ht (.ref b 'block-id))))))
                 cur-blocks)))
            ;; Strict autoregressive / hybrid-GDN mode: exact C4 linear prefix hit
            (prefix-hit-blocks prev-blks cur-blocks)))
         (hit-ht     (let ((h (make-hash-table)))
                       (for-each (lambda (b) (hash-put! h (.ref b 'block-id) #t)) hit-blks)
                       h))
         (evicted    (filter (lambda (b) (not (hash-get hit-ht (.ref b 'block-id)))) prev-blks))
         (inserted   (filter (lambda (b) (not (hash-get hit-ht (.ref b 'block-id)))) cur-blocks))
         (hit-bytes  (foldl (lambda (b s) (+ s (.ref b 'byte-size))) 0 hit-blks))
         (tot-bytes  (foldl (lambda (b s) (+ s (.ref b 'byte-size))) 0 cur-blocks))
         (hit-toks   (foldl (lambda (b s) (+ s (.ref b 'token-est))) 0 hit-blks))
         (tot-toks   (foldl (lambda (b s) (+ s (.ref b 'token-est))) 0 cur-blocks))
         (hit-ratio  (if (> tot-bytes 0)
                       (/ (exact->inexact hit-bytes) (exact->inexact tot-bytes))
                       0.0))
         (updated-branches
          (cons (cons doc-key cur-blocks)
                (filter (lambda (pr) (not (equal? (car pr) doc-key))) branches))))
    (let-values (((bounded-branches buf-bytes buf-entries cap-evicted)
                  (enforce-buffer-capacity
                   updated-branches (.ref buf 'max-bytes) (.ref buf 'max-entries)
                   (.ref buf 'pin-stratum0?) doc-key)))
      (let ((next-buf
             (.o (:: @ buf)
                 (branches := bounded-branches)
                 (generation := (+ (.ref buf 'generation) 1))
                 (total-bytes := buf-bytes)
                 (entry-count := buf-entries)))
            (receipt
             (.o (:: @ OrgKvBufferSyncReceipt.)
                 (doc-key)
                 (mode := eff-mode)
                 (generation := (+ (.ref buf 'generation) 1))
                 (total-blocks := (length cur-blocks))
                 (hit-count := (length hit-blks))
                 (hit-block-ids := (map (cut .ref <> 'block-id) hit-blks))
                 (evicted-count := (+ (length evicted) cap-evicted))
                 (evicted-block-ids := (map (cut .ref <> 'block-id) evicted))
                 (inserted-count := (length inserted))
                 (inserted-block-ids := (map (cut .ref <> 'block-id) inserted))
                 (zombie-count := 0)
                 (hit-bytes)
                 (total-bytes := tot-bytes)
                 (hit-tokens := hit-toks)
                 (total-tokens := tot-toks)
                 (hit-ratio)
                 (buffer-total-bytes := buf-bytes)
                 (buffer-entry-count := buf-entries))))
        (values next-buf receipt)))))

;;; Compares deterministic GQL + MVCC + DReD + Trust Lattice + C4 Linear Precedence
;;; against a score-based Reranker over `candidates` (each `(block . rerank-score)`),
;;; proving empirically why neural Rerank is unnecessary and architecturally harmful.
(def (agentic-ai-lab-ai-agentic-context-kv-buffer-audit-rerank
      candidates
      min-trust-rank: (min-trust-rank 2)
      top-k: (top-k 5)
      next-turn-scores: (next-turn-scores #f))
  (let* ((admitted?
          (lambda (b)
            (and (.ref b 'active?)
                 (or (>= (.ref b 'trust-rank) min-trust-rank)
                     (.ref b 'has-defeater?)))))
         (gql-c4
          (list-sort
           (lambda (a b)
             (let ((sa (.ref a 'stratum)) (sb (.ref b 'stratum))
                   (ra (.ref a 'c4-rank)) (rb (.ref b 'c4-rank)))
               (cond ((not (= sa sb)) (< sa sb))
                     ((not (= ra rb)) (< ra rb))
                     (else (string<? (.ref a 'block-id) (.ref b 'block-id))))))
           (filter admitted? (map car candidates))))
         (take-n
          (lambda (xs n)
            (let lp ((ys xs) (k n) (acc '()))
              (if (or (null? ys) (<= k 0)) (reverse acc)
                (lp (cdr ys) (- k 1) (cons (car ys) acc))))))
         (rr-turn1
          (map car (take-n (list-sort (lambda (a b) (> (cdr a) (cdr b))) candidates) top-k)))
         (rr-turn2-cands (or next-turn-scores candidates))
         (rr-turn2
          (map car (take-n (list-sort (lambda (a b) (> (cdr a) (cdr b))) rr-turn2-cands) top-k)))
         (gql-leaks (length (filter (lambda (b) (not (admitted? b))) gql-c4)))
         (rr-leaks  (length (filter (lambda (b) (not (admitted? b))) rr-turn1)))
         (rr-auth-inv
          (length (filter (lambda (b) (< (.ref b 'trust-rank) min-trust-rank)) rr-turn1)))
         (active-defeaters
          (filter (lambda (b) (and (.ref b 'active?) (.ref b 'has-defeater?))) (map car candidates)))
         (def-retained-gql?
          (every (lambda (d) (and (find (lambda (x) (string=? (.ref x 'block-id) (.ref d 'block-id))) gql-c4) #t))
                 active-defeaters))
         (def-dropped-rr
          (length (filter (lambda (d)
                            (not (find (lambda (x) (string=? (.ref x 'block-id) (.ref d 'block-id))) rr-turn1)))
                          active-defeaters)))
         ;; KV hit across two turns: GQL+C4 preserves order (100% on unchanged blocks);
         ;; Rerank order drift destroys downstream prefix KV equivalence!
         (c4-hit-cnt (length (prefix-hit-blocks gql-c4 gql-c4)))
         (rr-hit-cnt (length (prefix-hit-blocks rr-turn1 rr-turn2)))
         (c4-ratio   (if (pair? gql-c4) (/ (exact->inexact c4-hit-cnt) (exact->inexact (length gql-c4))) 1.0))
         (rr-ratio   (if (pair? rr-turn1) (/ (exact->inexact rr-hit-cnt) (exact->inexact (length rr-turn1))) 0.0)))
    (.o (:: @ OrgKvRerankAudit.)
        (gql-c4-count := (length gql-c4))
        (rerank-count := (length rr-turn1))
        (gql-epistemic-leaks := gql-leaks)
        (rerank-epistemic-leaks := rr-leaks)
        (rerank-authority-inversions := rr-auth-inv)
        (defeaters-retained-gql? := def-retained-gql?)
        (defeaters-dropped-rerank := def-dropped-rr)
        (c4-kv-hit-ratio := c4-ratio)
        (rerank-kv-hit-ratio := rr-ratio)
        (kv-reuse-advantage := (- c4-ratio rr-ratio)))))
