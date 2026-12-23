;;; -*- Gerbil -*-
;;; SPDX-FileCopyrightText: 2026 tao3k team and Contributors
;;; SPDX-License-Identifier: Apache-2.0 AND LGPL-2.1-or-later

;;; Transport an existing locked Nix fixture into an unchanged runtime launcher
;;; in pure Gerbil Scheme (stdlib-only, zero external package dependencies).
;;; Fails closed before launching any command if any required fixture input is absent.

(import (only-in :std/misc/ports read-all-as-string)
        (only-in :std/string/misc string-trim string-contains))

(export fixture-environment
        json-extract-string-field
        main)

(def (resolve-existing-path (p : :string)) => :string
  (unless (file-exists? p)
    (error "required locked fixture input does not exist" p))
  (let ((norm (path-normalize p)))
    (let ((n (string-length norm)))
      (if (and (> n 1) (char=? (string-ref norm (- n 1)) #\/))
        (substring norm 0 (- n 1))
        norm))))

(def (json-extract-string-field (json-text : :string) (key : :string)) => :string
  (let* ((needle (string-append "\"" key "\""))
         (idx (string-contains json-text needle)))
    (unless idx
      (error "missing required JSON string field in tools manifest" key))
    (let ((n (string-length json-text)))
      (let skip-colon ((i (+ idx (string-length needle))))
        (when (>= i n)
          (error "malformed JSON after field" key))
        (let ((c (string-ref json-text i)))
          (cond
            ((or (char=? c #\space) (char=? c #\tab) (char=? c #\newline) (char=? c #\return))
             (skip-colon (+ i 1)))
            ((char=? c #\:)
             (let skip-ws ((j (+ i 1)))
               (when (>= j n)
                 (error "malformed JSON value for field" key))
               (let ((ch (string-ref json-text j)))
                 (cond
                   ((or (char=? ch #\space) (char=? ch #\tab) (char=? ch #\newline) (char=? ch #\return))
                    (skip-ws (+ j 1)))
                   ((char=? ch #\")
                    (let ((out (open-output-string)))
                      (let read-str ((k (+ j 1)))
                        (when (>= k n)
                          (error "unterminated JSON string for field" key))
                        (let ((sc (string-ref json-text k)))
                          (cond
                            ((char=? sc #\") (get-output-string out))
                            ((char=? sc #\\)
                             (when (>= (+ k 1) n)
                               (error "unterminated JSON escape for field" key))
                             (let ((ec (string-ref json-text (+ k 1))))
                               (write-char
                                 (case ec
                                   ((#\n) #\newline)
                                   ((#\t) #\tab)
                                   ((#\r) #\return)
                                   ((#\\) #\\)
                                   ((#\") #\")
                                   ((#\/) #\/)
                                   (else ec))
                                 out)
                               (read-str (+ k 2))))
                            (else
                             (write-char sc out)
                             (read-str (+ k 1))))))))
                   (else
                    (error "expected JSON string value for field" key))))))
            (else
             (error "expected ':' after JSON field" key))))))))

(def (fixture-environment (inputs : :string)) => :list
  (let* ((root (resolve-existing-path inputs))
         (families (resolve-existing-path (path-expand "families" root)))
         (tools-path (resolve-existing-path (path-expand "tools" root)))
         (tools (string-trim (call-with-input-file tools-path read-all-as-string)))
         (package-set (json-extract-string-field tools "nixpkgs"))
         (aws-only (resolve-existing-path (path-expand "awsOnly" root)))
         (aws-null (resolve-existing-path (path-expand "awsNull" root)))
         (aws-schema (resolve-existing-path (path-expand "aws/schema.json" families)))
         (parent (resolve-existing-path (path-expand "parent" root)))
         (child (resolve-existing-path (path-expand "child" root)))
         (provider-bin (resolve-existing-path (path-expand "binary/provider" root))))
    (list
      (cons "NIX_PATH" (string-append "nixpkgs=" package-set))
      (cons "AGENTIC_AI_LAB_OPENTOFU_TEST_INPUTS" root)
      (cons "AGENTIC_AI_LAB_OPENTOFU_ARTIFACT" families)
      (cons "AGENTIC_AI_LAB_OPENTOFU_FLAKE_ARTIFACT" families)
      (cons "AGENTIC_AI_LAB_OPENTOFU_TEST_AWS_ONLY_ARTIFACT" aws-only)
      (cons "AGENTIC_AI_LAB_OPENTOFU_TEST_REBUILT" aws-null)
      (cons "YUANXU_JSON_SCHEMA_AWS_EXPORT" aws-schema)
      (cons "AGENTIC_AI_LAB_OPENTOFU_TEST_PARENT_ARTIFACT" parent)
      (cons "AGENTIC_AI_LAB_OPENTOFU_TEST_CHILD_ARTIFACT" child)
      (cons "YUANXU_AWS_BINARY" provider-bin)
      (cons "AGENTIC_AI_LAB_NIX_TEST_TOOLS" tools))))

(def (exit-code<-status (st : :fixnum)) => :fixnum
  (if (= (bitwise-and st 127) 0)
    (arithmetic-shift st -8)
    (+ 128 (bitwise-and st 127))))

(def (main . args)
  (let loop ((rest args) (inputs #f))
    (cond
      ((null? rest)
       (error "usage: gerbil-test-inputs.ss --inputs <dir> -- <command ...>"))
      ((and (string=? (car rest) "--inputs") (pair? (cdr rest)))
       (loop (cddr rest) (cadr rest)))
      ((string=? (car rest) "--")
       (let ((cmd (cdr rest)))
         (when (or (not inputs) (null? cmd))
           (error "a --inputs path and a heap-fenced runtime command are required"))
         (for-each (lambda (kv) (setenv (car kv) (cdr kv)))
                   (fixture-environment inputs))
         (let* ((proc (open-process
                        (list path: (car cmd)
                              arguments: (cdr cmd)
                              stdin-redirection: #f
                              stdout-redirection: #f
                              stderr-redirection: #f)))
                (st (process-status proc)))
           (close-port proc)
           (exit (exit-code<-status st)))))
      (else
       (when (not inputs)
         (error "usage: gerbil-test-inputs.ss --inputs <dir> -- <command ...>"))
       (for-each (lambda (kv) (setenv (car kv) (cdr kv)))
                 (fixture-environment inputs))
       (let* ((proc (open-process
                      (list path: (car rest)
                            arguments: (cdr rest)
                            stdin-redirection: #f
                            stdout-redirection: #f
                            stderr-redirection: #f)))
              (st (process-status proc)))
         (close-port proc)
         (exit (exit-code<-status st)))))))
