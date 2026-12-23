;;; -*- Gerbil -*-
;;; SPDX-FileCopyrightText: 2026 tao3k team and Contributors
;;; SPDX-License-Identifier: Apache-2.0 AND LGPL-2.1-or-later

;;; Thin heap-fenced Scheme CLI entrypoint for `just project-module-readmes`
;;; and `just check-module-readmes`.
;;; Decodes `user-interface/profiles/module-readme/module-readme.json` via
;;; `json-proto-at` + compiled `ModuleReadmeScope.`.

(import (only-in :clan/poo/object .cc .get .ref)
        (only-in :tao3k/yuanxu/modules/json-schema/json-proto json-proto-at)
        (only-in :tao3k/agentic-ai-lab/modules/ai-agentic-context/features/document/types
                 ModuleReadmeProjectorConfigContract)
        (only-in :tao3k/agentic-ai-lab/modules/ai-agentic-context/features/document/readme-projector-objects
                 ModuleReadmeScope.))

(export main)

(def (main . args)
  (let* ((mode (if (pair? args) (car args) "--check"))
         (workspace (path-normalize "."))
         (cfg (json-proto-at ModuleReadmeProjectorConfigContract
                             "user-interface/profiles/module-readme/module-readme.json"
                             workspace))
         (scope (.cc ModuleReadmeScope. 'config cfg)))
    (cond
      ((string=? mode "--write")
       (let ((receipt ((.get scope project-workspace!) workspace)))
         (displayln "SCHEME-MODULE-README-PROJECTOR-OK modules=" (.ref receipt 'module-count)
                    " written=" (.ref receipt 'written-count)
                    " mode=--write")))
      ((string=? mode "--check")
       (let ((receipt ((.get scope check-workspace) workspace)))
         (if (.ref receipt 'passed?)
           (displayln "SCHEME-MODULE-README-PROJECTOR-OK modules=" (.ref receipt 'module-count)
                      " drifted=0 mode=--check")
           (begin
             (displayln "SCHEME-MODULE-README-DRIFT count=" (.ref receipt 'drifted-count))
             (for-each (lambda (d) (displayln "  - " d)) (.ref receipt 'drifted))
             (exit 1)))))
      (else
       (error "usage: module-readme-projector.ss [--write|--check]" args)))))
