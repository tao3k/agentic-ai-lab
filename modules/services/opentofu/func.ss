;;; -*- Gerbil -*-
;;; SPDX-FileCopyrightText: 2026 tao3k team and Contributors
;;; SPDX-License-Identifier: Apache-2.0 AND LGPL-2.1-or-later

;;; Pure provider-format conversion. Schemas/candidates are JSON wire values;
;;; public results and diagnostics are POO objects. No process or Loader.
(import :clan/poo/object
        (only-in :std/list/list-builder with-list-builder)
        (only-in "./types.ss" OpenTofuConfigContract CollectionAuthorityType)
        (only-in "./source.ss" agentic-ai-lab-opentofu-read-provider-artifact)
        (only-in "./cty.ss" agentic-ai-lab-opentofu-cty->schema)
        (only-in :tao3k/yuanxu/types/contracts
                 yuanxu-classification-evidence
                 yuanxu-validation-evidence-accepted?)
        :std/text/pregexp
        (only-in :std/list/list delete-duplicates/hash)
        (only-in :clan/poo/type element?)
        (only-in :tao3k/yuanxu/module-system/source/objects make-yuanxu-module-source-ref)
        (only-in :tao3k/yuanxu/modules/json-schema/json-schema-contract yuanxu-json-schema->contract)
        (only-in :tao3k/yuanxu/modules/json-schema/functional
                 yuanxu-contract-object-ref yuanxu-contract-key->symbol yuanxu-contract-json-array->list)
        (only-in :tao3k/yuanxu/modules/json-schema/json-schema-validation-core
                 yuanxu-json-schema-candidate-rows yuanxu-json-schema-candidate-slot)
        (only-in :tao3k/yuanxu/modules/json-schema/json-schema-values yuanxu-json-schema-null?))
(export agentic-ai-lab-opentofu-cty->schema agentic-ai-lab-opentofu-block->schema
        agentic-ai-lab-opentofu-block-normalization agentic-ai-lab-opentofu-block-obligations
        opentofu-service-configuration
        agentic-ai-lab-opentofu-block-contract
        agentic-ai-lab-opentofu-configuration-contract
        agentic-ai-lab-opentofu-configuration-from-types
        agentic-ai-lab-opentofu-normalize-block
        agentic-ai-lab-opentofu-provider-from-directory
        opentofu-required-provider
        opentofu-configuration-build-inputs
        opentofu-configuration-classify
        opentofu-artifact-modules)

;; Derive demand and input from the final declared configuration. Admission
;; precedes field projection, so malformed names/Types cannot fail as getters
;; or silently become a permissive resource envelope. No process starts here.
(def (opentofu-service-configuration configuration)
  (let (evidence (.call OpenTofuConfigContract .admit configuration #f))
    (unless (yuanxu-validation-evidence-accepted? evidence)
      (error "OpenTofu configuration admission refused" evidence))
    (let* ((checked (.get evidence candidate))
           (settings (.get checked services opentofu Null)))
      ;; Enabled intent still produces demand without a Source. The existing
      ;; Build.prepare boundary must report build-required instead of silently
      ;; treating an enabled service as inactive.
      (and settings
        (.o resource: (.o null_resource:
          (.o hello: (.o triggers: (.o message: (.get settings message))))))))))

(def (ref value key (default #f))
  (yuanxu-contract-object-ref value key default))
(def (nullable schema) (using (schema : :list)
    `((anyOf . (((type . "null")) ,schema)))))
(def (array-schema item declaration)
  (using (item : :list)
    (append `((type . "array") (items . ,item))
          (filter-map (lambda (keys)
                        (let (bound (ref declaration (car keys)))
                          (and bound (> bound 0) (cons (cdr keys) bound))))
                      '((min_items . minItems) (max_items . maxItems))))))

(def (collection-schema mode schema declaration)
  (cond ((equal? mode "single") schema)
        ((equal? mode "list") (array-schema schema declaration))
        ;; Set bounds apply to normalized cardinality, not raw list length.
        ((equal? mode "set") `((type . "array") (items . ,schema)))
        ((equal? mode "map")
         (when (or (> (ref declaration 'min_items 0) 0) (> (ref declaration 'max_items 0) 0))
           (error "map cardinality conversion unsupported" declaration))
         `((type . "object") (additionalProperties . ,schema)))
        (else (error "unsupported nesting mode" mode))))

(def (input-attribute? attr) => :boolean
  (if (or (ref attr 'required) (ref attr 'optional)) #t #f))
(def (attribute-schema attr)
  (when (ref attr 'write_only) (error "write-only semantics unsupported" attr))
  (let* ((nested (ref attr 'nested_type))
         (schema (if nested
                   (collection-schema (ref nested 'nesting_mode)
                     (agentic-ai-lab-opentofu-block->schema nested) nested)
                   (agentic-ai-lab-opentofu-cty->schema (ref attr 'type)))))
    (if (ref attr 'required) schema (nullable schema))))

(def (agentic-ai-lab-opentofu-block->schema block)
  (let ((attributes (filter (lambda (row) (input-attribute? (cdr row)))
                            (ref block 'attributes '())))
        (blocks (ref block 'block_types '())))
    `((type . "object") (additionalProperties . #f)
      (required . ,(append
                    (map (lambda (row) (symbol->string (car row)))
                         (filter (lambda (row) (ref (cdr row) 'required)) attributes))
                    (map (lambda (row) (symbol->string (car row)))
                         (filter (lambda (row) (> (ref (cdr row) 'min_items 0) 0)) blocks))))
      (properties . ,(append
        (map (lambda (row) (cons (car row) (attribute-schema (cdr row)))) attributes)
        (map (lambda (row)
               (cons (car row)
                 (collection-schema (ref (cdr row) 'nesting_mode)
                   (agentic-ai-lab-opentofu-block->schema (ref (cdr row) 'block)) (cdr row)))) blocks))))))

(def (issue code location)
  (using ((code : :symbol) (location : :list))
    (.o reason: code path: location)))
(def (literal-string? value) => :boolean
  (if (and (string? value) (not (pregexp-match "[$%][{]" value))) #t #f))

;; Returns (normalized-wire . diagnostics). It never fabricates provider hash
;; evidence. The generic JSON Schema Contract owns structural validation first.
(def (walk-collection mode child value path declaration (literal-policy? #f) (admission? #f) (verify #f) (normalize #f))
  (using ((child : :procedure) (path : :list))
    (cond
   ((equal? mode "single") (child value path))
   ((equal? mode "map")
    (walk-rows value (lambda (key item) (child item (append path (list (yuanxu-contract-key->symbol key)))))))
   ((member mode '("set" "list"))
    (let* ((value (if (vector? value) (vector->list value) value))
           (parts (map (lambda (item index) (child item (append path (list index))))
                       value (iota (length value))))
           (values (map car parts))
           (diagnostics (apply append (cons '() (map cdr parts)))))
      (if (equal? mode "list") (cons values diagnostics)
        (let* ((strings? (and literal-policy? (every literal-string? value)))
               (normalized
                 (if strings?
                   (let (literals (delete-duplicates/hash values from-end?: #t))
                     (if normalize (normalize path literals) literals))
                   values))
               (size (length normalized)))
          (cons normalized
                (append diagnostics
                  (if (equal? values normalized) '()
                    (list (issue 'set-normalization-required path)))
                  (cond
                   ((and strings? (not admission?)) '())
                   (verify
                    (let (reason (verify path values strings?))
                      (if reason (list (issue reason path)) '())))
                   (else (list (issue 'provider-set-identity-unresolved path))))
                  (if (or (not strings?) (and (>= size (ref declaration 'min_items 0))
                           (or (= (ref declaration 'max_items 0) 0)
                               (<= size (ref declaration 'max_items)))))
                    '() (list (issue 'normalized-set-cardinality path)))))))))
   (else (error "unsupported nesting mode" mode)))))

(def (walk-rows rows transform)
  (using (transform : :procedure)
    (let* ((rows (yuanxu-json-schema-candidate-rows rows))
         (parts (map (lambda (row) (cons (car row) (transform (car row) (cdr row)))) rows)))
    (cons (map (lambda (row) (cons (car row) (cadr row))) parts)
          (apply append (cons '() (map cddr parts)))))))

(def (walk-type type value path (admission? #f) (verify #f) (normalize #f))
  (using (path :- :list)
    (cond
   ((or (string? type) (yuanxu-json-schema-null? value)) (cons value '()))
   (else
    (let ((kind (car type)) (child (cadr type)))
      (cond
       ((member kind '("list" "set" "map"))
        (walk-collection kind (lambda (v p) (walk-type child v p admission? verify normalize))
                         value path '() (equal? child "string") admission? verify normalize))
       ((equal? kind "tuple")
        (let (parts (map (lambda (t v i) (walk-type t v (append path (list i)) admission? verify normalize))
                          child (if (vector? value) (vector->list value) value)
                          (iota (length child))))
          (cons (map car parts) (apply append (cons '() (map cdr parts))))))
       ((equal? kind "object")
        (walk-rows value (lambda (key item) (walk-type (ref child key) item (append path (list (yuanxu-contract-key->symbol key))) admission? verify normalize))))
       (else (error "unsupported cty constructor" type))))))))

(def (walk-block block candidate path (admission? #f) (verify #f) (normalize #f))
  (using (path :- :list)
    (walk-rows candidate
    (lambda (key value)
      (let ((attr (ref (ref block 'attributes '()) key))
            (nested-block (ref (ref block 'block_types '()) key))
            (child-path (append path (list (yuanxu-contract-key->symbol key)))))
        (cond
         ((yuanxu-json-schema-null? value) (cons value '()))
         (attr
          (let (nested (ref attr 'nested_type))
            (if nested
              (walk-collection (ref nested 'nesting_mode)
                (lambda (v p) (walk-block nested v p admission? verify normalize)) value child-path nested #f admission? verify normalize)
              (walk-type (ref attr 'type) value child-path admission? verify normalize))))
         (nested-block
          (walk-collection (ref nested-block 'nesting_mode)
            (lambda (v p) (walk-block (ref nested-block 'block) v p admission? verify normalize))
            value child-path nested-block #f admission? verify normalize))
         (else (error "shape must be admitted before normalization" child-path))))))))

(def (agentic-ai-lab-opentofu-block-normalization block candidate (normalize #f))
  (let (result (walk-block block candidate '() #f #f normalize))
    (.o value: (car result)
        diagnostics: (filter (lambda (diagnostic)
                               (not (eq? (.get diagnostic reason) 'set-normalization-required)))
                             (cdr result)))))

(def (agentic-ai-lab-opentofu-block-obligations block candidate context (verify #f))
  (cdr (walk-block block candidate '() #t verify)))

;; Configuration admission is structural. Provider collection identity belongs
;; to the explicit collection-contract, never a prerequisite for configuration.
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

(def (opentofu-required-provider directory)
  (unless (string? directory)
    (error "build-required: OpenTofu provider artifact has not been injected"))
  (let (scope (agentic-ai-lab-opentofu-provider-from-directory directory))
    (unless (eq? (.get scope status) 'ready)
      (error "build-required: OpenTofu provider artifact is incomplete" (.get scope missing)))
    scope))

(def (configuration-diagnostic reason-value message-value path-value candidate-value source-value)
  (using ((reason-value : :symbol) (message-value : :string) (path-value : :list))
    (.o kind: 'opentofu/configuration-rejected reason: reason-value
      message: message-value path: path-value value: candidate-value source: source-value)))

(def (configuration-child-diagnostic diagnostic prefix contract)
  (using ((diagnostic :~ object?) (prefix : :list) (contract :~ object?))
    (.cc diagnostic 'path (append prefix (.get diagnostic path))
      'source (.get contract source)
      'contract-identity (.get contract identity))))

(def (configuration-owner name)
  (using (name : :symbol)
    (let (parts (pregexp-match "^([^_]+)_" (symbol->string name)))
    (and parts (string->symbol (cadr parts))))))

(def (opentofu-configuration-build-inputs candidate)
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

(def (opentofu-configuration-classify bindings candidate context)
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

(def (opentofu-artifact-modules directory module-prototype provider-config)
  (unless (and (string? directory) (file-exists? directory))
    (error "build-required: OpenTofu artifact collection has not been injected"))
  (let (names (directory-files directory))
    (unless (every (cut pregexp-match "^[A-Za-z0-9_]+$" <>) names)
      (error "invalid-opentofu-artifact-collection-name" directory))
    (object<-fun
      (lambda (name)
        (.cc module-prototype 'config
          (.cc provider-config 'provider-artifact
            (string-append directory "/" (symbol->string name)))))
      keys: (map string->symbol names))))
