;;; -*- Gerbil -*-
;;; SPDX-FileCopyrightText: 2026 tao3k team and Contributors
;;; SPDX-License-Identifier: Apache-2.0 AND LGPL-2.1-or-later
;;; Bounded runtime proposal shapes; these predicates confer no runtime authority.
(import (only-in :clan/poo/object .ref .slot? object?)
        (only-in :clan/poo/type Type. define-type)
        (only-in :std/list/list every delete-duplicates/hash))
(export SessionScope
        SessionInputRefType SessionTaskType SessionScheduleType
        agentic-ai-lab-session-input-ref-shape? agentic-ai-lab-session-task-shape?
        agentic-ai-lab-session-schedule-shape?)

(define-type (SessionScope @ Type.)
  identity: 'session/scope
  .element?: (lambda (value)
               (and (object? value)
                    (.slot? value 'library)
                    (eq? (.ref value 'library) 'tao3k/agentic-ai-lab/modules/session/interface))))
(def (name? value) => :boolean
  (if (and (string? value) (< 0 (string-length value) 257)) #t #f))
(def (coordinate? value) => :boolean
  (if (and (exact-integer? value) (<= 0 value 65535)) #t #f))
(def (has? value kind keys)
  (using ((kind : :symbol) (keys : :list))
    (if (and (object? value) (.slot? value 'kind) (eq? (.ref value 'kind) kind)
           (every (lambda (key) (.slot? value key)) keys))
    #t
    #f)))
(def (agentic-ai-lab-session-input-ref-shape? value) => :boolean
  (if (and (has? value 'agentic-ai-lab.session.input-ref.v1
              '(producer contract identity digest scope-digest source-vector-digest query-digest
                restriction-digest profile-digest receipt-ref complete? consumer-session consumer-turn))
           (every (lambda (key) (name? (.ref value key)))
              '(producer contract identity digest scope-digest source-vector-digest query-digest
                restriction-digest profile-digest receipt-ref))
           (eq? (.ref value 'complete?) #t)
           (name? (.ref value 'consumer-session)) (coordinate? (.ref value 'consumer-turn)))
    #t
    #f))
(def (agentic-ai-lab-session-task-shape? value) => :boolean
  (if (and (has? value 'agentic-ai-lab.session.task.v1 '(identity revision input anchor-refs))
           (name? (.ref value 'identity)) (coordinate? (.ref value 'revision))
           (agentic-ai-lab-session-input-ref-shape? (.ref value 'input))
           (list? (.ref value 'anchor-refs)) (<= (length (.ref value 'anchor-refs)) 32)
           (every name? (.ref value 'anchor-refs)))
    #t
    #f))
(def (attempt? value) => :boolean
  (if (and (has? value 'agentic-ai-lab.session.attempt.v1
              '(session task task-revision identity generation turn request input anchor-refs))
           (every (lambda (key) (name? (.ref value key))) '(session task identity request))
           (every (lambda (key) (coordinate? (.ref value key))) '(task-revision generation turn))
           (agentic-ai-lab-session-input-ref-shape? (.ref value 'input))
           (list? (.ref value 'anchor-refs)) (<= (length (.ref value 'anchor-refs)) 32)
           (every name? (.ref value 'anchor-refs))
           (equal? (.ref value 'session) (.ref (.ref value 'input) 'consumer-session))
           (= (.ref value 'turn) (.ref (.ref value 'input) 'consumer-turn)))
    #t
    #f))
(def (agentic-ai-lab-session-schedule-shape? value) => :boolean
  (if (and (has? value 'agentic-ai-lab.session.schedule.v1
              '(identity revision generation status active obligations completed))
           (name? (.ref value 'identity))
           (coordinate? (.ref value 'revision)) (coordinate? (.ref value 'generation))
           (memq (.ref value 'status) '(idle running recovering closed))
           (list? (.ref value 'obligations)) (<= (length (.ref value 'obligations)) 1)
           (every attempt? (.ref value 'obligations))
           (list? (.ref value 'completed)) (<= (length (.ref value 'completed)) 128)
           (every name? (.ref value 'completed))
           (= (length (.ref value 'completed)) (length (delete-duplicates/hash (.ref value 'completed))))
           (or (and (eq? (.ref value 'status) 'recovering) (= (length (.ref value 'obligations)) 1))
               (and (not (eq? (.ref value 'status) 'recovering)) (null? (.ref value 'obligations))))
           (or (and (not (.ref value 'active)) (null? (.ref value 'obligations)))
               (< (length (.ref value 'completed)) 128))
           (every (lambda (a) (and (attempt? a) (equal? (.ref a 'session) (.ref value 'identity))
                                  (not (member (.ref a 'identity) (.ref value 'completed)))))
              (if (.ref value 'active) (cons (.ref value 'active) (.ref value 'obligations))
                  (.ref value 'obligations)))
           (if (eq? (.ref value 'status) 'running)
               (and (attempt? (.ref value 'active))
                    (equal? (.ref (.ref value 'active) 'session) (.ref value 'identity))
                    (= (.ref (.ref value 'active) 'generation) (.ref value 'generation))
                    (null? (.ref value 'obligations)))
               (eq? (.ref value 'active) #f))
           (or (eq? (.ref value 'status) 'recovering) (null? (.ref value 'obligations))))
    #t
    #f))
(define-type (SessionInputRefType @ Type.) .element?: agentic-ai-lab-session-input-ref-shape?)
(define-type (SessionTaskType @ Type.) .element?: agentic-ai-lab-session-task-shape?)
(define-type (SessionScheduleType @ Type.) .element?: agentic-ai-lab-session-schedule-shape?)
