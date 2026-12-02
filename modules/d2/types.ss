;;; -*- Gerbil -*-
;;; SPDX-FileCopyrightText: 2026 tao3k team and Contributors
;;; SPDX-License-Identifier: Apache-2.0 AND LGPL-2.1-or-later
(import (only-in :clan/poo/object .ref .slot? object?)
        (only-in :clan/poo/type Type. define-type))
(export D2ScopeContract d2-diagram?)
(def (has-slots? value (slots : :list)) => :boolean
  (if (and (object? value) (andmap (lambda (slot) (.slot? value slot)) slots)) #t #f))
(def (node? value) => :boolean
  (if (and (has-slots? value '(identity label kind))
           (symbol? (.ref value 'identity)) (string? (.ref value 'label))
           (<= (string-length (.ref value 'label)) 4096)
           (symbol? (.ref value 'kind)))
    #t #f))
(def (relation? value) => :boolean
  (if (and (has-slots? value '(from to role))
           (symbol? (.ref value 'from)) (symbol? (.ref value 'to))
           (symbol? (.ref value 'role)))
    #t #f))
(def (d2-diagram? value) => :boolean
  (if (and (has-slots? value '(identity revision nodes relations roots))
           (symbol? (.ref value 'identity)) (symbol? (.ref value 'revision))
           (list? (.ref value 'nodes)) (<= (length (.ref value 'nodes)) 128)
           (andmap node? (.ref value 'nodes))
           (list? (.ref value 'relations)) (<= (length (.ref value 'relations)) 256)
           (andmap relation? (.ref value 'relations))
           (list? (.ref value 'roots)) (<= (length (.ref value 'roots)) 128)
           (andmap symbol? (.ref value 'roots)))
    #t #f))
(def (scope? value) => :boolean
  (if (and (has-slots? value '(prototypes infer review plan author scene teaching source profiles))
           (object? (.ref value 'prototypes)) (object? (.ref value 'profiles))
           (procedure? (.ref value 'infer)) (procedure? (.ref value 'review)) (procedure? (.ref value 'plan))
           (procedure? (.ref value 'author))
           (procedure? (.ref value 'scene))
           (procedure? (.ref value 'teaching))
           (procedure? (.ref value 'source)))
    #t #f))
(define-type (D2ScopeContract @ Type.) identity: 'd2/scope .element?: scope?)
