;;; -*- Gerbil -*-
;;; SPDX-FileCopyrightText: 2026 tao3k team and Contributors
;;;
;;; SPDX-License-Identifier: Apache-2.0 AND LGPL-2.1-or-later

(import :std/test
        (only-in :clan/poo/object .get .slot? object?)
        (only-in :tao3k/yuanxu/observability/testing-case yuanxu-test-case)
        (only-in :tao3k/agentic-ai-lab/t/yanxu/interface Lab))

(export sandbox-module-test)

(def sandbox-module-test
  (test-suite "Sandbox Yuanxu module and feature publication"
    (yuanxu-test-case "loads unified sandbox module with +nono +docker +cube +fanout features through Lab init"
      (let ((sandbox (.get Lab sandbox)))
        (check-equal? (.get sandbox library)
                      'tao3k/agentic-ai-lab/modules/sandbox/interface)
        (check-equal? (.slot? sandbox 'nono) #t)
        (check-equal? (.get (.get sandbox nono) backend) 'nono)
        (check-equal? (.slot? sandbox 'docker) #t)
        (check-equal? (.get (.get sandbox docker) backend) 'docker)
        (check-equal? (.slot? sandbox 'cube) #t)
        (check-equal? (.get (.get sandbox cube) backend) 'cube)
        (check-equal? (.slot? sandbox 'fanout) #t)
        (check-equal? (.get (.get sandbox fanout) feature) 'fanout)
        (check-equal? (procedure? (.get (.get sandbox fanout) freeze-closure)) #t)))))
