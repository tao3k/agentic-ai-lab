;;; -*- Gerbil -*-
;;; SPDX-FileCopyrightText: 2026 tao3k team and Contributors
;;;
;;; SPDX-License-Identifier: Apache-2.0 AND LGPL-2.1-or-later

;;; Boundary: checked-out official contribution source collections.
;;; Invariant: Git submodule gitlinks own revisions and .gitmodules owns URLs;
;;; this module only exposes the packages root for identity-driven discovery.

(import (only-in :clan/poo/object .o)
        (only-in :tao3k/agentic-ai-lab/modules/module-authoring/source-policy AgenticAILabModuleStylePolicy)
        :tao3k/yuanxu/module-system/source/collection
        :tao3k/agentic-ai-lab/modules/module-authoring/module-source-collection)

(export agentic-ai-lab-official-contribution-sources
        agentic-ai-lab-official-contribution-load-path)

;; Uninitialized Git submodule checkouts materialize as empty directories on CI.
;; Treat an empty checkout directory as an absent optional contribution while
;; still failing closed for populated but malformed contribution directories.
(def (uninitialized-submodule-root? collection module-key) => :boolean
  (if (and (pair? module-key)
           (symbol? (cdr module-key))
           (let (source-root (path-expand (symbol->string (cdr module-key))
                                          (yuanxu-module-source-collection-source-root collection)))
             (and (file-exists? source-root)
                  (eq? (file-info-type (file-info source-root)) 'directory)
                  (null? (directory-files source-root)))))
    #t #f))

(def agentic-ai-lab-official-contribution-sources
  (let (base (make-yuanxu-contribution-root-module-source
              'agentic-ai-lab-official-contributions "packages"
              style-policy: AgenticAILabModuleStylePolicy))
    (list
     (.o (:: @ base)
         locate: => (lambda (inherited)
                      (lambda (collection module-key entrypoint-roles)
                        (if (uninitialized-submodule-root? collection module-key)
                          '()
                          (inherited collection module-key entrypoint-roles))))))))

(def agentic-ai-lab-official-contribution-load-path
  (extend-yuanxu-module-load-path
   agentic-ai-lab-default-module-load-path
   'agentic-ai-lab-with-official-contributions
   agentic-ai-lab-official-contribution-sources))
