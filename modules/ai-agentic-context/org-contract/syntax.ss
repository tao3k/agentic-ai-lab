;;; -*- Gerbil -*-
;;; SPDX-FileCopyrightText: 2026 tao3k team and Contributors
;;; SPDX-License-Identifier: Apache-2.0 AND LGPL-2.1-or-later

;;; Hygienic declarative Org AST builder macros expanding strictly onto
;;; Orgize's parser-verified structural edit engine (`:orgize/.../org-edit/func`).
;;; Zero hand-concatenated Org headings or property drawers.

(import (only-in :orgize/languages/org/modules/org-edit/func
                 format-org-property-drawer
                 make-org-section-spec
                 org-edit-append-section
                 org-apply-edits))

(export org-section
        org-document
        org-document-from-specs)

(def (org-document-from-specs
       (title : :string)
       (section-specs : :list)
       root-properties: (root-properties : :list := '())) => :string
  (let* ((drawer (if (pair? root-properties)
                   (string-append (format-org-property-drawer root-properties) "\n")
                   ""))
         (header (string-append drawer "#+title: " title "\n")))
    (org-apply-edits
     header
     (map org-edit-append-section section-specs))))

;; (org-section level title [(todo kw)] [(priority p)] [(tags t ...)]
;;              [(properties (k v) ...)] [(body text)])
(defsyntax (org-section stx)
  (syntax-case stx ()
    ((_ level title clause ...)
     (let loop ((rest (syntax->list #'(clause ...)))
                (todo-stx #'#f)
                (prio-stx #'#f)
                (tags-stx #''())
                (props-stx #''())
                (body-stx #'#f))
       (if (null? rest)
         (with-syntax ((td todo-stx)
                       (pr prio-stx)
                       (tg tags-stx)
                       (pp props-stx)
                       (bd body-stx))
           #'(make-org-section-spec
              level title
              todo: td
              priority: pr
              tags: tg
              properties: pp
              body: bd))
         (syntax-case (car rest) (todo priority tags properties body)
           ((todo kw)
            (loop (cdr rest) #'kw prio-stx tags-stx props-stx body-stx))
           ((priority p)
            (loop (cdr rest) todo-stx #'p tags-stx props-stx body-stx))
           ((tags t ...)
            (loop (cdr rest) todo-stx prio-stx #'(list t ...) props-stx body-stx))
           ((properties (k v) ...)
            (loop (cdr rest) todo-stx prio-stx tags-stx
                  #'(list (cons k v) ...) body-stx))
           ((body txt)
            (loop (cdr rest) todo-stx prio-stx tags-stx props-stx #'txt))
           (_ (raise-syntax-error 'org-section "invalid org-section clause" stx (car rest)))))))))

;; (org-document title section-spec ...)
(defrules org-document ()
  ((_ title section-spec ...)
   (org-document-from-specs title (list section-spec ...))))
