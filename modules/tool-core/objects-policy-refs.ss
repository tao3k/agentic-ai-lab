;;; -*- Gerbil -*-
;;; SPDX-FileCopyrightText: 2026 tao3k team and Contributors
;;;
;;; SPDX-License-Identifier: Apache-2.0 AND LGPL-2.1-or-later

;;; Boundary: pure policy-grant reference collection and merge operations.

(import (only-in :std/list/list delete-duplicates/hash)
        (only-in :std/list/list filter map)
        (only-in :clan/poo/object .ref .slot?)
        :tao3k/agentic-ai-lab/modules/session/objects
        (only-in :tao3k/agentic-ai-lab/modules/session/policy-core
                 agentic-ai-lab-session-policy-fast-policy?)
        (only-in :tao3k/agentic-ai-lab/modules/session/policy-tool-grant
                 agentic-ai-lab-session-tool-grant-tool-ref))

(export agentic-ai-lab-tool-policy-grant-tool-refs
        agentic-ai-lab-tool-policy-grants
        agentic-ai-lab-tool-unique-symbols
        agentic-ai-lab-tool-merge-policy-tool-refs
        agentic-ai-lab-tool-policy-tool-refs)

(def (agentic-ai-lab-tool-policy-grant-tool-refs (grants : :list)) => :list
  (map agentic-ai-lab-session-tool-grant-tool-ref grants))

;; : (-> PooSessionPolicy [PooSessionToolGrant])
(def (agentic-ai-lab-tool-policy-grants policy)
  (agentic-ai-lab-session-require
   "tool policy reference collection requires a policy"
   (agentic-ai-lab-session-policy-fast-policy? policy)
   policy)
  (if (.slot? policy 'tool-grants) (.ref policy 'tool-grants) '()))

(def (agentic-ai-lab-tool-unique-symbols (vals : :list) (seen : :list))
  (let (seen-table (make-hash-table-eq))
    (for-each (lambda (value) (hash-put! seen-table value #t)) seen)
    (delete-duplicates/hash
     (filter (lambda (value) (not (eq? value '*))) vals)
     table: seen-table
     from-end?: #t)))

(def (agentic-ai-lab-tool-merge-policy-tool-refs (agent-tool-refs : :list) (hook-tool-refs : :list))
  (agentic-ai-lab-tool-unique-symbols
   (append agent-tool-refs hook-tool-refs)
   '()))

;; : (-> PooSessionPolicy [Symbol])
(def (agentic-ai-lab-tool-policy-tool-refs policy)
  (agentic-ai-lab-tool-unique-symbols
   (agentic-ai-lab-tool-policy-grant-tool-refs
    (agentic-ai-lab-tool-policy-grants policy))
   '()))
