;;; -*- Gerbil -*-
;;; SPDX-FileCopyrightText: 2026 tao3k team and Contributors
;;;
;;; SPDX-License-Identifier: Apache-2.0 AND LGPL-2.1-or-later

;;; Boundary: runtime request/response protocol data shared by adapters.
;;; Invariant: this module owns durable schemas and normalization only.

(import :tao3k/agentic-ai-lab/modules/funflow/control-plane/projection-syntax
        :tao3k/agentic-ai-lab/modules/funflow/control-plane/signatures
        (only-in :clan/poo/object .cc .get))

(export adapter-result runtime-response AdapterResult RuntimeEnvelope RuntimeResponseLike RuntimeMetadata RequestId ArtifactHandle
        (import: :tao3k/agentic-ai-lab/modules/funflow/control-plane/signatures)
        make-adapter-result
        adapter-result?
        adapter-result-request-id
        adapter-result-status
        adapter-result-value
        adapter-result-artifact-handle
        adapter-result-error
        +runtime-request-schema+
        +runtime-response-schema+
        +runtime-command-descriptor-schema+
        +runtime-response-family+
        runtime-response-family
        runtime-response-family-build
        runtime-response-family-ref
        make-runtime-response
        runtime-response?
        runtime-response-request-id
        runtime-response-status
        runtime-response-value
        runtime-response-artifact-handle
        runtime-response-error
        runtime-response-metadata
        runtime-response->alist
        runtime-response->adapter-result
        normalize-runtime-response
        adapter-result->runtime-response
        adapter-result->alist
        runtime-alist-ref)

;; : (-> RequestId Symbol Value ArtifactHandle Error AdapterResult)
(defstruct adapter-result
  (request-id
   status
   value
   artifact-handle
   error)
  id: tao3k/agentic-ai-lab/modules/funflow/control-plane/runtime-protocol#adapter-result::t
  transparent: #t
  final: #t)

;; : (-> Unit Symbol)
(def +runtime-request-schema+ 'yuanxu.runtime-request.v1)

;; : (-> Unit Symbol)
(def +runtime-response-schema+ 'yuanxu.runtime-response.v1)

;; : (-> Unit Symbol)
(def +runtime-command-descriptor-schema+ 'yuanxu.runtime-command-descriptor.v1)

(def (runtime-response-family (family-name : :symbol) (schema : :symbol)) => :list
  (list (cons 'kind 'yuanxu-runtime-response-family)
        (cons 'name family-name)
        (cons 'schema schema)))

;; : Alist
(def +runtime-response-family+
  (runtime-response-family 'yuanxu-runtime-response-family
                           +runtime-response-schema+))

;;; Runtime responses are the durable schema projection for adapter results.
;;; The runner may still consume =adapter-result= directly, while Rust bridges
;;; and receipt stores can persist this stable alist-shaped response.
;; : (-> RequestId Symbol Value ArtifactHandle Error Alist RuntimeResponse)
(defstruct runtime-response
  (request-id
   status
   value
   artifact-handle
   error
   metadata)
  id: tao3k/agentic-ai-lab/modules/funflow/control-plane/runtime-protocol#runtime-response::t
  transparent: #t
  final: #t)

(def (runtime-response-family-metadata family metadata)
  (using ((family : :list) (metadata : :list))
    (let* ((family-name (runtime-alist-ref family 'name #f))
         (schema (runtime-alist-ref family 'schema #f))
         (with-family
          (if (assq 'response-family metadata)
            metadata
            (cons (cons 'response-family family-name) metadata))))
    (if (assq 'schema with-family)
      with-family
      (cons (cons 'schema schema) with-family)))))

(def (runtime-response-family-build (family : :list)
                                    request-id
                                    (status : :symbol)
                                    value
                                    artifact-handle
                                    error
                                    (metadata : :list)) => runtime-response
  (make-runtime-response
   request-id
   status
   value
   artifact-handle
   error
   (runtime-response-family-metadata family metadata)))

(def (runtime-response-family-ref (family : :list)
                                  (response : runtime-response)
                                  (key : :symbol)
                                  default)
  (using (response :- runtime-response)
    (let (metadata (runtime-response-metadata response))
      (if (eq? (runtime-alist-ref metadata 'response-family #f)
               (runtime-alist-ref family 'name #f))
        (runtime-alist-ref (runtime-response->alist response) key default)
        default))))

;; : (-> RuntimeResponse Alist)
(defpoo-core-receipt-projection
  runtime-response->alist (response)
  (bindings ())
  (fields ((schema +runtime-response-schema+)
           (request-id (runtime-response-request-id response))
           (status (runtime-response-status response))
           (value (runtime-response-value response))
           (artifact-handle (runtime-response-artifact-handle response))
           (error (runtime-response-error response))
           (metadata (runtime-response-metadata response)))))

(def (adapter-result->runtime-response result . maybe-metadata)
  (using (result : adapter-result)
    (runtime-response-family-build
     +runtime-response-family+
     (adapter-result-request-id result)
     (adapter-result-status result)
     (adapter-result-value result)
     (adapter-result-artifact-handle result)
     (adapter-result-error result)
     (if (null? maybe-metadata) '() (car maybe-metadata)))))

;; : (-> AdapterResult Alist)
(defpoo-core-receipt-projection
  adapter-result->alist (result)
  (bindings ((response (adapter-result->runtime-response result))))
  (fields ((schema +runtime-response-schema+)
           (request-id (runtime-response-request-id response))
           (status (runtime-response-status response))
           (value (runtime-response-value response))
           (artifact-handle (runtime-response-artifact-handle response))
           (error (runtime-response-error response))
           (metadata (runtime-response-metadata response)))))

;;; Boundary: runtime alist ref is the policy-visible edge for core behavior,
;;; keeping validation, lookup, or projection responsibilities centralized for
;;; callers.
(def (runtime-alist-ref (alist : :list) (key : :symbol) default)
  (let (entry (assoc key alist))
    (if entry
      (cdr entry)
      default)))

(def (runtime-response->adapter-result (response : runtime-response)) => adapter-result
  (using (response :- runtime-response)
    (make-adapter-result
     (runtime-response-request-id response)
     (runtime-response-status response)
     (runtime-response-value response)
     (runtime-response-artifact-handle response)
     (runtime-response-error response))))

(def (runtime-response-alist? value) => :boolean
  (if (and (list? value)
           (let (schema (assoc 'schema value))
             (and schema (eq? (cdr schema) +runtime-response-schema+))))
    #t #f))

;; : (-> Value Alist)
(defpoo-core-receipt-projection
  invalid-runtime-response-error (response)
  (bindings ())
  (fields ((code 'invalid-runtime-response)
           (response response))))

(def (invalid-runtime-response envelope response)
  (using (envelope : :list)
    (make-adapter-result
   (runtime-alist-ref envelope 'request-id #f)
   'failed
   #f
   (runtime-alist-ref envelope 'artifact-handle #f)
   (invalid-runtime-response-error response))))

;;; Runtime command responses are normalized before the runner sees them, so
;;; callers can return either the durable schema or the internal adapter shape.
(def (normalize-runtime-response (envelope : :list) response) => adapter-result
  (cond
   ((adapter-result? response)
    (using (response :- adapter-result)
      response))
   ((runtime-response? response)
    (using (response :- runtime-response)
      (runtime-response->adapter-result response)))
   ((runtime-response-alist? response)
    (make-adapter-result
     (runtime-alist-ref response
                        'request-id
                        (runtime-alist-ref envelope 'request-id #f))
     (runtime-alist-ref response 'status 'submitted)
     (runtime-alist-ref response 'value #f)
     (runtime-alist-ref response
                        'artifact-handle
                        (runtime-alist-ref envelope 'artifact-handle #f))
     (runtime-alist-ref response 'error #f)))
   (else
    (invalid-runtime-response envelope response))))

;; References are opaque runtime identifiers, not untyped executable operations.
(def (runtime-reference? value) => :boolean
  (if (or (not value) (symbol? value) (string? value) (pair? value)) #t #f))
(def RequestId (.cc Type. sexp: 'RuntimeRequestId '.element? runtime-reference?))
(def ArtifactHandle (.cc Type. sexp: 'RuntimeArtifactHandle '.element? runtime-reference?))
(def AdapterResult
  (.cc Type. sexp: 'AdapterResult
    '.element? (lambda (value)
                 (and (adapter-result? value) (symbol? (adapter-result-status value))
                      (element? RequestId (adapter-result-request-id value))
                      (element? ArtifactHandle (adapter-result-artifact-handle value))))))
(def RuntimeEnvelope
  (.cc Type. sexp: 'RuntimeEnvelope
    '.element? (lambda (value)
                 (and (list? value) (every (lambda (row) (and (pair? row) (symbol? (car row)))) value)
                      (eq? (runtime-alist-ref value 'schema #f) +runtime-request-schema+)
                      (element? RequestId (runtime-alist-ref value 'request-id #f))))))
(def RuntimeMetadata
  (.cc Type. sexp: 'RuntimeMetadata
    '.element? (lambda (value)
                 (and (list? value)
                      (every (lambda (row) (and (pair? row) (symbol? (car row)))) value)))))
(def RuntimeResponseLike
  (.cc Type. sexp: 'RuntimeResponseLike
    '.element? (lambda (value)
                 (or (element? AdapterResult value) (runtime-response? value)
                     (and (list? value)
                          (every (lambda (row) (and (pair? row) (symbol? (car row)))) value)
                          (runtime-response-alist? value))))))
