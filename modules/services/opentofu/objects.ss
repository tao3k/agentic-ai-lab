;;; -*- Gerbil -*-
;;; SPDX-FileCopyrightText: 2026 tao3k team and Contributors
;;; SPDX-License-Identifier: Apache-2.0 AND LGPL-2.1-or-later

(import :clan/poo/object
        (only-in :std/list/list-builder with-list-builder)
        (only-in "./execution.ss" OpenTofuExecution. NullExecution. opentofu-execution)
        (only-in :tao3k/yuanxu/types/contracts YuanxuContract. yuanxu-classification-evidence
                 yuanxu-classification-evidence-accepted? yuanxu-validation-evidence-accepted?)
        (only-in :std/text/pregexp pregexp-match)
        (only-in :tao3k/yuanxu/modules/json-schema/json-schema-contract yuanxu-json-schema->contract)
        "./func.ss" "./collections.ss" "./types.ss" "./config.ss" "./source.ss"
        (only-in :tao3k/yuanxu/modules/json-schema/config JsonSchemaScope)
        (only-in :tao3k/yuanxu/module-system/source/objects make-yuanxu-module-source-ref)
        (only-in :clan/poo/type element?)
        (only-in :tao3k/yuanxu/modules/json-schema/functional yuanxu-contract-object-ref
                 yuanxu-contract-key->symbol yuanxu-contract-json-array->list)
        (only-in :tao3k/yuanxu/modules/json-schema/json-schema-validation-core
                 yuanxu-json-schema-candidate-rows
                 yuanxu-json-schema-candidate-slot))
(export JsonSchemaScope agentic-ai-lab-opentofu-block-contract agentic-ai-lab-opentofu-configuration-contract
        agentic-ai-lab-opentofu-configuration-from-types
        agentic-ai-lab-opentofu-normalize-block
        OpenTofuModule. OpenTofuScope. OpenTofuConfiguration.
        agentic-ai-lab-opentofu-provider-from-directory)

;; Configuration admission is structural. Provider collection identity belongs
;; to the explicit collection-contract, never a prerequisite for configuration.
;; Only provider semantics live here. Classification and path diagnostics are
;; supplied by the shared JSON Schema -> runtime admission adapter.
(def (collection-step binding candidate context issue? lifetime emit path vals literal?)
  (using ((issue? : :boolean) (lifetime : :real) (emit : :procedure) (path : :list) (literal? : :boolean))
    (cond
   ((not binding) 'provider-set-identity-unresolved)
   ((not issue?)
    (.call (car binding) .verify candidate path vals literal? context (cdr binding)))
   (else
    (let (receipt (.call (car binding) .issue candidate path vals literal? lifetime (cdr binding)))
      (cond (receipt (emit receipt) #f)
            (else 'provider-set-identity-unresolved)))))))

(def (contract-with-collections identity block authority-for)
  (using ((identity : :symbol) (authority-for : :procedure))
    (let (shape-contract (yuanxu-json-schema->contract identity
                         (agentic-ai-lab-opentofu-block->schema block)))
    (def (walk candidate context issue? lifetime)
      (using ((issue? : :boolean) (lifetime : :real))
        (let (diagnostics '())
        (let (receipts
               (with-list-builder (emit)
                 (set! diagnostics
                   (agentic-ai-lab-opentofu-block-obligations block candidate context
                     (lambda (path values literal?)
                       (collection-step (authority-for path) candidate context
                         issue? lifetime emit path values literal?))))))
          (.cc (.o) 'receipts receipts 'diagnostics diagnostics)))))
    (.cc shape-contract
         'collection-contract
         (.cc shape-contract '.obligations
           (lambda (candidate context) (.get (walk candidate context #f 0) diagnostics)))
         '.prove
         (lambda (candidate (lifetime 300))
           (let (shape (.call shape-contract .admit candidate #f))
             (if (yuanxu-validation-evidence-accepted? shape)
               (walk (.get shape candidate) #f #t lifetime)
               (.o receipts: '() diagnostics: (.get shape diagnostics)))))
         '.normalize
         (lambda (candidate)
           (let (evidence (.call shape-contract .admit candidate #f))
             (if (yuanxu-validation-evidence-accepted? evidence)
               (agentic-ai-lab-opentofu-block-normalization block (.get evidence candidate)
                 (lambda (path values)
                   (let (binding (authority-for path))
                     (if (and binding (.has? (car binding) .normalize-values))
                       (.call (car binding) .normalize-values values)
                       values))))
               (.o value: candidate diagnostics: (.get evidence diagnostics)))))))))

(def (checked-authority authority block field)
  (using (field : :list)
    (and authority (element? CollectionAuthorityType authority)
       (.call authority .matches? block)
       (cons authority field))))

(def (agentic-ai-lab-opentofu-block-contract (identity : :symbol) block (authority #f))
  (when (and authority (not (checked-authority authority block '())))
    (error "collection authority Schema does not match block" identity))
  (contract-with-collections identity block
    (lambda (path) (checked-authority authority block path))))

(def (agentic-ai-lab-opentofu-normalize-block block candidate)
  (.call (agentic-ai-lab-opentofu-block-contract 'opentofu/normalization block)
         .normalize candidate))

;; A selected configuration is just another block shape. Selection is explicit
;; and inert; provider acquisition, lock verification and publication are not here.
(def (agentic-ai-lab-opentofu-configuration-contract (providers : :list) (resources : :list) (data : :list) (authorities #f))
  (let (instance-block
         (lambda (members mode)
           `((attributes . ())
             (block_types . ,(map (lambda (row)
                                   (cons (car row)
                                     `((nesting_mode . ,mode)
                                       (block . ,(cdr row))))) members)))))
    (contract-with-collections 'opentofu/configuration
      `((block_types .
          ((provider . ((nesting_mode . "single") (block . ,(instance-block providers "list"))))
           (resource . ((nesting_mode . "single") (block . ,(instance-block resources "map"))))
           (data . ((nesting_mode . "single") (block . ,(instance-block data "map")))))))
      (lambda (path)
        (and (>= (length path) 4)
             (let* ((kind (car path)) (name (cadr path))
                    (members (cond ((eq? kind 'provider) providers)
                                   ((eq? kind 'resource) resources)
                                   ((eq? kind 'data) data) (else '())))
                    (block-row (assoc name members))
                    (authority (yuanxu-contract-object-ref
                                 (yuanxu-json-schema-candidate-rows
                                   (yuanxu-contract-object-ref
                                     (yuanxu-json-schema-candidate-rows authorities) kind #f)) name #f)))
               (and block-row
                    (checked-authority authority (cdr block-row) (cdddr path)))))))))

;; Compose selected generated input schemas, not raw provider exports. The
;; selected Contracts remain attached for provenance/inspection. This
;; structural boundary does not discharge collection identity or Provider RPC.
(def (agentic-ai-lab-opentofu-configuration-from-types selected)
  (def (rows value) (yuanxu-json-schema-candidate-rows value))
  (def (object-schema properties)
    (using (properties : :list)
      `((type . "object") (additionalProperties . #f) (properties . ,properties))))
  (unless (and (object? selected) (= (length (.all-slots selected)) 3)
               (every (lambda (kind)
                        (and (.slot? selected kind) (object? (.ref selected kind))))
                      '(provider resource data)))
    (error "configuration types require provider/resource/data slots"))
  (def providers (rows (.get selected provider)))
  (def (same-package? contract)
    (using (contract :~ object?)
      (if (any (lambda (row)
               (every (lambda (slot) (equal? (.ref contract slot) (.ref (cdr row) slot)))
                      '(provider version schema-digest)))
             providers)
      #t #f)))
  (def (section kind)
    (using (kind : :symbol)
      (map (lambda (row)
           (let ((name (car row)) (contract (cdr row)))
             (unless (and (eq? (.get contract kind) kind)
                          (or (eq? kind 'provider) (eq? (.get contract name) name))
                          (same-package? contract))
               (error "configuration-contract-selection-mismatch" kind name))
             (cons name
               (if (eq? kind 'provider)
                 `((type . "array") (items . ,(.get contract schema)))
                 `((type . "object") (additionalProperties . ,(.get contract schema)))))))
         (rows (.ref selected kind)))))
  (.cc (yuanxu-json-schema->contract 'opentofu/configuration
         (object-schema
           (map (lambda (kind) (cons kind (object-schema (section kind))))
                '(provider resource data))))
       'selected-types selected))

;; Package parsing is a lower role; runtime publication belongs to objects.
(def (required rows key)
  (using (key : :symbol)
    (or (yuanxu-contract-object-ref rows key #f)
      (error "provider-schema-field-missing" key))))

(def (provider-scope directory manifest artifact)
  (using ((directory : :string) (artifact :~ object?))
    (let* ((address (required manifest 'provider))
         (version (required manifest 'version))
         (origin (make-yuanxu-module-source-ref 'generated directory
                   (.cc (.o) 'provider address 'version version
                        'schema-digest (required manifest 'schema-sha256)
                        'index-digests (required manifest 'indexes))))
         (contracts (make-hash-table test: equal?)))
    ;; A package fixes the schema snapshot. Compile only requested contracts;
    ;; an unsupported/unselected resource cannot force all other resources.
    (def (contract name (kind 'resource))
      (let (key (cons kind name))
        (or (hash-ref contracts key #f)
            (let* ((input (.call artifact .read-entry name kind))
                   (entry (.get input schema))
                   (generated (agentic-ai-lab-opentofu-block-contract
                                (string->symbol
                                  (string-append address "@" version "/"
                                    (symbol->string kind) "/" (symbol->string name)
                                    "/" (required manifest 'schema-sha256)
                                    "/input/" (.get input digest)))
                                (required entry 'block)))
                   (published (.cc generated 'kind kind 'name name 'source origin
                                'provider address 'version version
                                'schema-digest (required manifest 'schema-sha256)
                                'input-digest (.get input digest)
                                'source-inputs (.get input source-inputs)
                                'value-type
                                (.cc (.get generated value-type)
                                  'schema (.get generated schema)
                                  'schema-artifact (.get generated schema-artifact)
                                  'source-inputs (.get input source-inputs)))))
              (hash-put! contracts key published)
              published))))
    (.cc (.o) 'status 'ready
         'provider address 'version version
         'schema-digest (required manifest 'schema-sha256)
         'artifact artifact
         'source origin
         'types
         (.o provider: (contract 'provider 'provider)
             resources:
             (object<-fun (cut contract <> 'resource)
               keys: (.call artifact .names 'resource))
             data:
             (object<-fun (cut contract <> 'data)
               keys: (.call artifact .names 'data)))
         '.contract contract
         '.find-contract
         (lambda (name kind)
           (or (hash-ref contracts (cons kind name) #f)
               (and (.call artifact .contains? name kind) (contract name kind))))
         '.contract-compile-count (lambda () (hash-length contracts))
         '.contract-cached? (lambda (name kind) (hash-key? contracts (cons kind name)))))))


(def (agentic-ai-lab-opentofu-provider-from-directory (directory : :string))
  (let (artifact (agentic-ai-lab-opentofu-read-provider-artifact directory))
    (if (eq? (.get artifact status) 'ready)
      (provider-scope directory (.get artifact manifest) artifact)
      artifact)))

(def (required-provider directory)
  (unless (string? directory)
    (error "build-required: OpenTofu provider artifact has not been injected"))
  (let (scope (agentic-ai-lab-opentofu-provider-from-directory directory))
    (unless (eq? (.get scope status) 'ready)
      (error "build-required: OpenTofu provider artifact is incomplete" (.get scope missing)))
    scope))

;; The build/environment supplies config; bounded use-module merely binds this
;; lazy receiver. Neither module import nor alias binding reads the artifact.
(.def OpenTofuModule.
  config: OpenTofuProviderConfig
  provider: (required-provider (.get config provider-artifact))
  source: (.get provider source)
  types: (.get provider types))

;; Diagnostic composition stays POO-native. It adds the original package
;; SourceRef and full path without recasting or revalidating the child.
(def (configuration-diagnostic reason-value message-value path-value candidate-value source-value)
  (using ((reason-value : :symbol) (message-value : :string) (path-value : :list))
    (.o kind: 'opentofu/configuration-rejected reason: reason-value
      message: message-value path: path-value value: candidate-value source: source-value)))

(def (configuration-child-diagnostic diagnostic prefix contract)
  ;; Native Schema issues already carry their original backend diagnostic as
  ;; an opaque reference. Refinement retains that issue and its full lineage.
  (using ((diagnostic :~ object?) (prefix : :list) (contract :~ object?))
    (.cc diagnostic 'path (append prefix (.get diagnostic path))
      'source (.get contract source)
      'contract-identity (.get contract identity))))

;; The local scope name owns its type prefix (aws_*, awscc_*, null_*).
;; Never probe every bound module to discover an owner. Provider alias and
;; explicit per-instance provider selection are not implemented by this rule.
(def (configuration-owner name)
  (using (name : :symbol)
    (let (parts (pregexp-match "^([^_]+)_" (symbol->string name)))
    (and parts (string->symbol (cadr parts))))))

;; Package demand is a projection of FINAL configuration keys, before any
;; Provider package is available. Never enumerate the package catalog or force
;; an instance value here. This is not configuration admission or a scheduler.
(def (configuration-build-inputs candidate)
  (def (keys value path)
    (using (path : :list)
      (cond ((object? value) (.all-slots value))
          ((hash-table? value) (map yuanxu-contract-key->symbol (hash-keys value)))
          ((list? value) (map (lambda (row) (yuanxu-contract-key->symbol (car row))) value))
          (else (error "invalid-opentofu-build-container" path)))))
  (let* ((kinds (keys candidate '()))
         (owners (make-hash-table-eq))
         (requested-inputs
          (with-list-builder (emit)
            (for-each
             (lambda (kind)
               (unless (memq kind '(provider resource data))
                 (error "invalid-opentofu-build-section" (list kind)))
               (let (container (yuanxu-json-schema-candidate-slot candidate kind))
                 (for-each
                  (lambda (name)
                    (let (owner (if (eq? kind 'provider) name (configuration-owner name)))
                      (unless (and owner (pregexp-match "^[A-Za-z0-9_]+$" (symbol->string owner)))
                        (error "provider-binding-not-found" (list kind name)))
                      (hash-put! owners owner #t)
                      (emit (.o provider: owner path: (list kind name)))))
                  (keys container (list kind))))) kinds))))
    (.o providers: (list-sort string<? (map symbol->string (hash-keys owners)))
        demands: requested-inputs)))

(def (configuration-classify bindings candidate context)
  ;; The enclosing Contract has already validated the envelope exactly once.
  ;; Contextual discovery only demands Providers named by this final value.
  (using (bindings :~ object?)
    (let ((failures '()) (children '()))
        (def (reject reason message path value source)
          (using ((reason : :symbol) (message : :string) (path : :list))
            (set! failures (cons (configuration-diagnostic reason message path value source) failures))))
        (def (resolve kind name)
          (using ((kind : :symbol) (name : :symbol))
            (let* ((owner (if (eq? kind 'provider) name (configuration-owner name)))
                 (path (list kind name)))
            (cond
              ((or (not owner) (not (.slot? bindings owner)))
               (reject 'provider-binding-not-found "No bound Provider scope for this configuration key"
                       path name #f)
               #f)
              (else
               (let* ((scope (.get (.ref bindings owner) provider))
                      (found (.call scope .find-contract (if (eq? kind 'provider) 'provider name) kind)))
                 (unless found
                   (reject 'provider-type-not-found "Type is absent from the bound Provider export"
                           path name (.get scope source)))
                 found))))))
        (def (admit contract value path)
          (using ((contract :~ object?) (path : :list))
            (let (result (.call contract .admit value context))
            (set! children (cons (.cc (.o) 'path path 'contract contract 'admission result) children))
            (unless (yuanxu-validation-evidence-accepted? result)
              (set! failures
                (append (reverse (map (cut configuration-child-diagnostic <> path contract)
                                      (.get result diagnostics))) failures))))))
        (def (visit kind)
          (using (kind : :symbol)
            (for-each
            (lambda (row)
              (let* ((name (yuanxu-contract-key->symbol (car row)))
                     (contract (resolve kind name)))
                (when contract
                  (if (eq? kind 'provider)
                    (let loop ((values (yuanxu-contract-json-array->list (cdr row))) (index 0))
                      (unless (null? values)
                        (admit contract (car values) (list kind name index))
                        (loop (cdr values) (1+ index))))
                    (for-each
                      (lambda (instance)
                        (admit contract (cdr instance)
                               (list kind name (yuanxu-contract-key->symbol (car instance)))))
                      (yuanxu-json-schema-candidate-rows (cdr row)))))))
            (yuanxu-json-schema-candidate-rows
              (yuanxu-contract-object-ref
                (yuanxu-json-schema-candidate-rows candidate) kind '())))))
        (for-each visit '(provider resource data))
        (.cc (yuanxu-classification-evidence 'opentofu/configuration candidate
               (null? failures) (reverse failures) context)
             'children (reverse children)))))

;; A module-level Contract; each admission discovers only the current
;; candidate's names. No SelectedTypes list or whole-catalog compilation.
(.def OpenTofuConfiguration.
  .build-inputs: configuration-build-inputs
  modules: (.o)
  types:
  (.o configuration:
      (.cc YuanxuContract. 'identity 'opentofu/configuration
           'value-contract (.get ConfigurationEnvelopeContract value-contract)
           '.classify (cut configuration-classify modules <> <>))))

;; Enumerate only collection names. Creating/finding a leaf object never reads
;; its manifest, indexes or type inputs. object<-fun owns per-name laziness.
(def (artifact-modules directory)
  (unless (and (string? directory) (file-exists? directory))
    (error "build-required: OpenTofu artifact collection has not been injected"))
  (let (names (directory-files directory))
    (unless (every (cut pregexp-match "^[A-Za-z0-9_]+$" <>) names)
      (error "invalid-opentofu-artifact-collection-name" directory))
    (object<-fun
      (lambda (name)
        (.cc OpenTofuModule. 'config
          (.cc OpenTofuProviderConfig 'provider-artifact
            (string-append directory "/" (symbol->string name)))))
      keys: (map string->symbol names))))

(.def (OpenTofuScope. scope OpenTofuConfiguration.)
  config: Config
  modules: (artifact-modules (.get config artifact))
  ;; Both exports stay lazy while the source publication is still being linked.
  Null: (.o (:: @ NullExecution.)
          message: (let (settings (.get scope config services opentofu Null))
                     (if settings (.get settings message) (.get NullExecution. message)))
          provider: (.get scope modules null provider)
          derivation-command:
          (let (source (.get scope config source))
            (and source (.slot? source 'expression) (string? (.get source expression))
                 (.slot? source 'config) (.get source config instantiate))))
  types: =>.+ (.o config: OpenTofuConfigContract
                  Services: ServicesContract OpenTofu: OpenTofuContract
                  Null: (execution-admission (.get scope Null provider types resources null_resource)))
  prototypes: (.o provider: OpenTofuModule. configuration: OpenTofuConfiguration.
                   execution: OpenTofuExecution.)
  execution: opentofu-execution
  schema: (.o type: agentic-ai-lab-opentofu-cty->schema block: agentic-ai-lab-opentofu-block->schema)
  normalize: agentic-ai-lab-opentofu-normalize-block
  configuration-from-types: agentic-ai-lab-opentofu-configuration-from-types
  provider-from-directory: agentic-ai-lab-opentofu-provider-from-directory)
