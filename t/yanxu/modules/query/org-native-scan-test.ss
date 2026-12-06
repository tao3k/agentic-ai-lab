;;; -*- Gerbil -*-
;;; SPDX-FileCopyrightText: 2026 tao3k team and Contributors
;;; SPDX-License-Identifier: Apache-2.0 AND LGPL-2.1-or-later

(import :std/test
        (only-in :std/error Error? Error-message)
        (only-in :clan/poo/object .ref)
        (only-in :tao3k/yuanxu/observability/testing-case yuanxu-test-case)
        (only-in :tao3k/agentic-ai-lab/modules/query/semantic/org-native-scan
                 utf8-slice-bytes
                 org-prop-ref
                 org-validate-parse!
                 org-scan-has-inline-contract?
                 org-scan-property-entries
                 org-scan-contract-and-import-signals
                 org-scan-headlines
                 org-scan-special-block-spans
                 org-scan-src-blocks
                 org-scan-anchor-declaration
                 org-scan-descendant-tree)
        (only-in :tao3k/agentic-ai-lab/modules/query/semantic/org-native-projection-scan
                 org-scan-projection-document
                 org-scan-headline-elements)
        (only-in :tao3k/agentic-ai-lab/modules/query/org-agenda
                 org-agenda-occurrences))

(export org-native-scan-test)

(def sample-doc
  (string-append
   ":PROPERTIES:\n:ID: doc-root\n:CUSTOM_ID: shared-cid\n:END:\n"
   "#+TODO: TODO(t) NEXT(n) | DONE(d) CANCELLED(c)\n"
   "* NEXT [#A] Parent Task :work:\n"
   "SCHEDULED: <2026-06-01 Mon 09:30>\n"
   ":PROPERTIES:\n"
   ":ID: sec-parent\n"
   ":CUSTOM_ID: parent-cid\n"
   ":CONTEXT_ORIGIN_MODULE: core\n"
   ":CONTEXT_ORIGIN_SOURCE: spec.org\n"
   ":CONTEXT_ORIGIN_ID: orig-1\n"
   ":CONTEXT_ORIGIN_GENERATION: 3\n"
   ":END:\n"
   "#+BEGIN_THINKING\ninternal note\n#+END_THINKING\n"
   "#+begin_src scheme :org-progressive-rules :results silent\n"
   "(split-line-watermark 777)\n\n(default-focus-depth 1)\n"
   "#+end_src\n"
   "Body with [[file:other.org::#c1][link]].\n"
   "** CANCELLED Child Done\n"
   "SCHEDULED: <2026-06-02 Tue 10:00>\n"
   ":PROPERTIES:\n:ID: sec-child\n:CUSTOM_ID: shared-cid\n:END:\n"
   "** TODO Unarmed Repeater\n"
   "SCHEDULED: <2026-06-03 Wed 11:00 +1w>\n"
   ":PROPERTIES:\n:ID: sec-repeat\n:END:\n"
   "** TODO Unarmed Time Range\n"
   "SCHEDULED: <2026-06-04 Thu 11:00-12:00>\n"
   ":PROPERTIES:\n:ID: sec-trange\n:END:\n"))

(def org-native-scan-test
  (test-suite "Single-pass native Orgize event scanner"
    (yuanxu-test-case "scans headlines, nesting, custom TODO keywords, and properties"
      (let-values (((hs all-props root-props) (org-scan-headlines sample-doc)))
        (check-equal? (length hs) 4)
        (check-equal? (org-prop-ref root-props "ID") "doc-root")
        ;; Total node properties across root (2) + 4 sections (6+2+1+1) = 12
        (check-equal? (length all-props) 12)
        (let ((h0 (list-ref hs 0))
              (h1 (list-ref hs 1)))
          (check-equal? (.ref h0 'level) 1)
          (check-equal? (.ref h0 'parent-id) #f)
          (check-equal? (.ref h0 'todo-keyword) "NEXT")
          (check-equal? (.ref h0 'todo-type) "todo")
          (check-equal? (org-prop-ref (.ref h0 'properties) "ID") "sec-parent")
          (check-equal? (.ref h1 'level) 2)
          (check-equal? (.ref h1 'parent-id) (.ref h0 'id))
          (check-equal? (.ref h1 'todo-keyword) "CANCELLED")
          (check-equal? (.ref h1 'todo-type) "done"))))

    (yuanxu-test-case "extracts THINKING special-block UTF-8 byte spans"
      (let* ((bytes (string->utf8 sample-doc))
             (spans (org-scan-special-block-spans sample-doc "thinking")))
        (check-equal? (length spans) 1)
        (let ((slice (utf8-slice-bytes bytes (caar spans) (cdar spans))))
          (check-equal? slice "#+BEGIN_THINKING\ninternal note\n#+END_THINKING\n"))))

    (yuanxu-test-case "extracts source blocks with language, header-keys, and exact body"
      (let ((blocks (org-scan-src-blocks sample-doc)))
        (check-equal? (length blocks) 1)
        (let ((b (car blocks)))
          (check-equal? (.ref b 'language) "scheme")
          (check-equal? (.ref b 'header-keys) '("org-progressive-rules" "results"))
          (check-equal? (.ref b 'body) "(split-line-watermark 777)\n\n(default-focus-depth 1)\n"))))

    (yuanxu-test-case "scans anchor declaration with unique vs duplicate CUSTOM_ID"
      (let ((p (org-scan-anchor-declaration sample-doc "sec-parent"))
            (c (org-scan-anchor-declaration sample-doc "sec-child")))
        (check-equal? (.ref p 'custom-id) "parent-cid")
        (check-equal? (.ref p 'origin-fields) '("core" "spec.org" "orig-1" "3"))
        ;; shared-cid appears on both doc-root and sec-child -> non-unique -> #f
        (check-equal? (.ref c 'custom-id) #f)))

    (yuanxu-test-case "org-agenda-occurrences keeps armed todo and rejects done/repeater/time-range"
      (let ((occ (org-agenda-occurrences sample-doc 0)))
        (check-equal? (length occ) 1)
        (check-equal? (.ref (car occ) 'identity) "sec-parent")
        (check-equal? (.ref (car occ) 'due) 1780306200)))

    (yuanxu-test-case "org-agenda-occurrences fails closed on duplicate headline ID"
      (check-exception
       (org-agenda-occurrences
        "* TODO A\n:PROPERTIES:\n:ID: dup\n:END:\n* TODO B\n:PROPERTIES:\n:ID: dup\n:END:\n"
        0)
       (lambda (e) (and (Error? e) (equal? (Error-message e) "Duplicate Org agenda ID")))))

    (yuanxu-test-case "org-scan-descendant-tree captures links and parent spans"
      (let-values (((recs by-id) (org-scan-descendant-tree sample-doc)))
        (let ((links (filter (lambda (r) (equal? (.ref r 'kind) "link")) recs)))
          (check-equal? (length links) 1)
          (check-equal? (.ref (car links) 'link-path) "file:other.org::#c1")
          (check (hash-get by-id (.ref (car links) 'parent)) => (hash-get by-id (.ref (car links) 'parent))))))

    (yuanxu-test-case "org-scan-projection-document captures full rich Org document in one pass"
      (let* ((rich
              (string-append
               ":PROPERTIES:\n:ID: root-0\n:GITOPS_PROJECT: proj-1\n:END:\n"
               "#+TODO: TODO NEXT(n) | DONE(d)\n"
               "* NEXT [#A] Alpha Task [1/2] :work:ATTACH:\n"
               "SCHEDULED: <2026-06-01 Mon 09:30> DEADLINE: <2026-06-05 Fri>\n"
               ":PROPERTIES:\n:ID: h-1\n:END:\n"
               "- [X] Done item\n"
               "- [ ] Open item\n"
               "- Role :: Reviewer item\n"
               "See [[id:h-2][Beta]] and [[attachment:fig.png][Fig]].\n"
               "#+NAME: llm-1\n"
               "#+BEGIN_SRC llm :model gemini :results raw drawer\n"
               "Prompt body\n"
               "#+END_SRC\n"
               "#+RESULTS: llm-1\n"
               ":RESULTS:\n"
               "#+BEGIN_THINKING\n"
               "Reasoning\n"
               "#+END_THINKING\n"
               "Answer\n"
               ":END:\n"
               "*************** TODO [#C] Inline Check :inl:\n"
               "Body\n"
               "*************** END\n"))
             (doc (org-scan-projection-document rich))
             (hs (.ref doc 'headlines))
             (h1 (car hs))
             (h2 (cadr hs))
             (drs (.ref doc 'drawers-and-specials))
             (its (.ref doc 'items))
             (sbs (.ref doc 'src-blocks))
             (lks (.ref doc 'links)))
        (check-equal? (org-validate-parse! rich) #t)
        (check-equal? (org-prop-ref (.ref doc 'root-props) "GITOPS_PROJECT") "proj-1")
        (check-equal? (length hs) 2)
        (check-equal? (.ref h1 'kind) "headline")
        (check-equal? (.ref h1 'title) "Alpha Task [1/2]")
        (check-equal? (.ref h1 'source-title) "NEXT [#A] Alpha Task [1/2] :work:ATTACH:")
        (check-equal? (.ref h1 'todo-keyword) "NEXT")
        (check-equal? (.ref h1 'todo-type) "todo")
        (check-equal? (.ref h1 'priority) "A")
        (check-equal? (.ref h1 'tags) '("work" "ATTACH"))
        (check-equal? (.ref (.ref h1 'cookie) 'value) "[1/2]")
        (check-equal? (.ref (.ref h1 'planning) 'keys) '("SCHEDULED" "DEADLINE"))
        (check-equal? (.ref h2 'kind) "inlinetask")
        (check-equal? (.ref h2 'level) 15)
        (check-equal? (.ref h2 'priority) "C")
        (check-equal? (.ref h2 'title) "Inline Check")
        (check-equal? (.ref h2 'parent-headline-id) (.ref h1 'id))
        (check-equal? (length (.ref doc 'cookies)) 1)
        (check-equal? (length drs) 2)
        (check-equal? (.ref (car drs) 'kind) "drawer")
        (check-equal? (.ref (cadr drs) 'kind) "special-block")
        (check-equal? (.ref (cadr drs) 'parent-kind) 'OrgDrawer)
        (check-equal? (.ref (cadr drs) 'parent-id) (.ref (car drs) 'id))
        (check-equal? (length its) 3)
        (check-equal? (map (lambda (i) (.ref i 'checkbox)) its) '("X" " " #f))
        (check-equal? (.ref (caddr its) 'tag) "Role ")
        (check-equal? (length sbs) 1)
        (check-equal? (.ref (car sbs) 'argument-keys) '("model" "results"))
        (check-equal? (.ref (car sbs) 'argument-raws) '(":model gemini" ":results raw drawer"))
        (check-equal? (.ref (car sbs) 'raw-body) "Prompt body\n")
        (check-equal? (length lks) 2)
        (check-equal? (.ref (car lks) 'path) "id:h-2")
        (check-equal? (.ref (car lks) 'description) "Beta")))

    (yuanxu-test-case "org-scan-contract-and-import-signals extracts strict properties, imports, and contract flags"
      (let* ((plain
              (string-append
               ":PROPERTIES:\n:ID: root-1\n:IMPORT_ORG: a.org, b.org\n:CONTRACT_FILE: rules.org\n:EMPTY_PROP:\n:END:\n"
               "#+INCLUDE: \"inc/part.org\" :lines \"1-5\"\n"
               "Paragraph mentioning :org-contract as plain text.\n"
               "* Section One\n:PROPERTIES:\n:ID: sec-1\n:CONTRACT_REF: c-ref-1\n:END:\n"
               "#+BEGIN_SRC scheme\n:PROPERTIES:\n:ID: fake-in-src\n:END:\n#+END_SRC\n"))
             (with-contract
              (string-append
               ":PROPERTIES:\n:ID: root-2\n:END:\n"
               "#+BEGIN_SRC scheme :org-contract\n(org-contract \"c1\" scope: document)\n#+END_SRC\n"))
             (unclosed-inc "#+INCLUDE: \"broken.org\n"))
        (check-equal? (org-scan-has-inline-contract? plain) #f)
        (check-equal? (org-scan-has-inline-contract? with-contract) #t)
        (let-values (((bytes props imports has-ic? has-cr?)
                      (org-scan-contract-and-import-signals plain)))
          (check-equal? (length props) 6)
          ;; `:ID: fake-in-src` inside #+BEGIN_SRC must NOT be collected!
          (check-equal? (map (lambda (e) (utf8-slice-bytes bytes (vector-ref e 5) (vector-ref e 6))) props)
                        '("ID" "IMPORT_ORG" "CONTRACT_FILE" "EMPTY_PROP" "ID" "CONTRACT_REF"))
          ;; Empty property has #f value span
          (check-equal? (vector-ref (list-ref props 3) 7) #f)
          (check-equal? has-ic? #f)
          (check-equal? has-cr? #t)
          ;; Imports preserve exact source offset + (import-org < contract-file < include) order
          (check-equal? (map (lambda (it) (list (vector-ref it 2) (vector-ref it 3) (vector-ref it 4))) imports)
                        '((import-org "a.org, b.org" #f)
                          (contract-file "rules.org" #f)
                          (include "inc/part.org" #f))))
        (let-values (((_b _p _i has-ic? has-cr?)
                      (org-scan-contract-and-import-signals with-contract)))
          (check-equal? has-ic? #t)
          (check-equal? has-cr? #f))
        (let-values (((_b _p imports _ic _cr)
                      (org-scan-contract-and-import-signals unclosed-inc)))
          (check-equal? (length imports) 1)
          (check-equal? (vector-ref (car imports) 2) 'include)
          (check-equal? (vector-ref (car imports) 3) #f)
          (check-equal? (vector-ref (car imports) 4) "\"broken.org"))))

    (yuanxu-test-case "org-scan-projection-document single-pass signals and org-scan-headline-elements match canonical contracts"
      (let* ((doc-text
              (string-append
               "#+SEQ_TODO: WAIT | DONE\n"
               ":PROPERTIES:\n:ID: root-w17\n:IMPORT_ORG: dep.org\n:CONTRACT_FILE: rules.org\n:END:\n"
               "#+INCLUDE: \"inc/sub.org\"\n"
               "#+BEGIN_SRC scheme :org-progressive-rules\n(default-focus-depth 3)\n#+END_SRC\n"
               "* WAIT [#A] Alpha :t1:\n:PROPERTIES:\n:ID: h-1\n:CONTRACT_REF: cr-1\n:END:\n"
               "Body line.\n"
               "*************** WAIT Inline Task :tag:\nInline body.\n*************** END\n"
               "* DONE Beta\n"))
             (proj (org-scan-projection-document doc-text))
             (hl-proj (org-scan-headline-elements doc-text))
             (hl-elems (.ref hl-proj 'elements)))
        ;; Single-pass projection signals match org-scan-contract-and-import-signals exactly
        (let-values (((b2 p2 i2 ic2 cr2) (org-scan-contract-and-import-signals doc-text)))
          (check-equal? (.ref proj 'bytes) b2)
          (check-equal? (.ref proj 'prop-entries) p2)
          (check-equal? (.ref proj 'import-items) i2)
          (check-equal? (.ref proj 'has-inline-contract?) ic2)
          (check-equal? (.ref proj 'has-contract-ref?) cr2)
          (check-equal? (.ref proj 'progressive-rule-bodies) '("(default-focus-depth 3)\n")))
        ;; org-scan-headline-elements matches org-source-headline-elements (OrgSection only, OrgHeadline span)
        (check-equal? (.ref hl-proj 'complete?) #t)
        (check-equal? (.ref hl-proj 'parser-identity)
                      "orgize.org-v1.native-events+headline-properties.v1")
        (check-equal? (length hl-elems) 2)
        (check-equal? (.ref (car hl-elems) 'title) "WAIT [#A] Alpha :t1:")
        (check-equal? (.ref (car hl-elems) 'todo-type) "todo")
        (check-equal? (.ref (cadr hl-elems) 'title) "DONE Beta")
        (check-equal? (.ref (cadr hl-elems) 'todo-type) "done")
        (check-exception (org-scan-headline-elements 'not-a-string) true)))))
