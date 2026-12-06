;;; -*- Gerbil -*-
;;; SPDX-FileCopyrightText: 2026 tao3k team and Contributors
;;;
;;; SPDX-License-Identifier: Apache-2.0 AND LGPL-2.1-or-later

;;; Boundary: user-facing agent sandbox profile declarations.
;;; Invariant: profiles are inert data until a runtime bridge consumes them.

(import (only-in :clan/poo/object .o .ref object<-alist)
        (only-in :clan/poo/type element?)
        :tao3k/agentic-ai-lab/modules/sandbox/profile
        :tao3k/agentic-ai-lab/modules/sandbox/profile-contract
        :tao3k/agentic-ai-lab/modules/sandbox/projection-syntax
        :tao3k/agentic-ai-lab/modules/sandbox/policy-support/policy
        :tao3k/yuanxu/utilities/final-projection-syntax)

(export agentic-ai-lab-sandbox-profiles-presentation-kind
        agentic-ai-lab-sandbox-profile-form
        agentic-ai-lab-sandbox-profile-tail
        agentic-ai-lab-sandbox-profile-backend-values
        agentic-ai-lab-sandbox-profile-list-form
        agentic-ai-lab-sandbox-profile-config)

;;; The presentation kind names the shallow, non-executing view used by agents
;;; and CLI tooling before any backend descriptor is realized.
;; : AgenticAILabSandboxProfilesPresentationKindId
;; | AgenticAILabSandboxProfilesPresentationKindId = String
(def agentic-ai-lab-sandbox-profiles-presentation-kind
  "agentic-ai-lab.agent-sandbox.user-profiles.presentation.v1")

;;; Form lookup stays textual and inert: unknown rows are ignored here because
;;; runtime/profile validation happens after projection to the sandbox contract.
(def (agentic-ai-lab-sandbox-profile-form (key : :symbol) (forms : :list) default-value)
  (cond
   ((null? forms) default-value)
   ((and (pair? (car forms))
         (eq? (caar forms) key))
    (car forms))
   (else
    (agentic-ai-lab-sandbox-profile-form key (cdr forms) default-value))))

;;; Tail extraction keeps malformed optional rows harmless: non-pairs project
;;; to an empty payload and leave stricter checks to descriptor validation.
;; : (-> MaybeSandboxProfileForm [SandboxProfileForm])
(def (agentic-ai-lab-sandbox-profile-tail form)
  (if (and form (pair? form)) (cdr form) '()))

;;; A one-symbol backend row such as `(backend nono)` means both backend kind
;;; and backend ref are `nono`; explicit refs let cubeSandbox name a profile.
(def (agentic-ai-lab-sandbox-profile-backend-values (forms : :list))
  (let* ((backend-form
          (agentic-ai-lab-sandbox-profile-form 'backend
                                         forms
                                         '(backend nono nono-sandbox)))
         (backend-payload (agentic-ai-lab-sandbox-profile-tail backend-form))
         (backend-kind (if (null? backend-payload)
                         'nono
                         (car backend-payload)))
         (backend-ref (if (or (null? backend-payload)
                              (null? (cdr backend-payload)))
                        backend-kind
                        (cadr backend-payload))))
    (values backend-kind backend-ref)))

;;; List-form projection preserves user order and avoids inventing defaults
;;; for rows that should remain owned by upstream sandbox policy.
(def (agentic-ai-lab-sandbox-profile-list-form (key : :symbol) (forms : :list) default-value)
  (let (form (agentic-ai-lab-sandbox-profile-form key forms #f))
    (if form
      (agentic-ai-lab-sandbox-profile-tail form)
      default-value)))

;;; Profile config construction keeps parsing shallow: it only projects rows
;;; into POO slots and leaves descriptor validation to the bridge boundary.
(def (agentic-ai-lab-sandbox-profile-config name-value (forms : :list))
  (call-with-values
    (lambda () (agentic-ai-lab-sandbox-profile-backend-values forms))
    (lambda (backend-kind-value backend-ref-value)
      (.o kind: agentic-ai-lab-sandbox-profile-kind
          name: name-value
          backend-kind: backend-kind-value
          backend-ref: backend-ref-value
          network-policy: (agentic-ai-lab-sandbox-profile-list-form
                           'network
                           forms
                           '(deny-by-default))
          capabilities: (agentic-ai-lab-sandbox-profile-list-form
                         'capabilities
                         forms
                         '(process filesystem tmpdir))
          resource-policy: (agentic-ai-lab-sandbox-profile-list-form
                            'resources
                            forms
                            '())
          metadata: (agent-sandbox-field-rows/tail
                     (agentic-ai-lab-sandbox-profile-list-form
                      'metadata
                      forms
                      '())
                     (declared-by 'agentic-ai-lab-user-interface)
                     (runtime-executed #f))))))
