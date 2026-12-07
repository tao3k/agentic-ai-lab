;;; -*- Gerbil -*-
;;; SPDX-License-Identifier: Apache-2.0 AND LGPL-2.1-or-later
;;; Parser-owned events only; no text/regex parser and no source-block execution.
(import (only-in :clan/poo/object .o .ref object<-alist)
        (only-in :std/crypto/digest sha256)
        (only-in :std/encoding/hex hex-encode)
        (only-in :std/list/list find delete-duplicates/hash)
        (only-in :tao3k/agentic-ai-lab/modules/query/semantic/org-native-projection-scan
                 org-source-headline-parser-identity)
        (only-in :tao3k/agentic-ai-lab/modules/query/semantic/org-native-scan
                 org-scan-property-entries)
        (only-in :tao3k/agentic-ai-lab/modules/ai-agentic-context/funs-scope
                 agentic-ai-lab-ai-agentic-context-digest)
        (only-in :tao3k/agentic-ai-lab/modules/ai-agentic-context/funs-org-properties
                 agentic-ai-lab-ai-agentic-context-org-properties-from-entries
                 agentic-ai-lab-ai-agentic-context-org-property-key?)
        "schemas.ss")
(export context-org-source
        context-org-source/scanned
        (import: "schemas.ss"))

(def (text? v) => :boolean (if (and (string? v) (< 0 (string-length v) 257)) #t #f))

(def (property-slot p) => :list
  (list (.ref p 'container-kind) (.ref p 'container-start) (string-upcase (.ref p 'key))))

;;; Build an admitted `context.org-source.v1` cut from already-scanned native
;;; property entries and UTF-8 source bytes (zero redundant re-parsing).
(def (context-org-source/scanned identity generation source bytes prop-entries (active? #t) (catalog DefaultOrgContractCatalog))
  (unless (and (text? identity)
               (exact-integer? generation) (<= 1 generation 65534)
               (string? source) (u8vector? bytes) (<= (u8vector-length bytes) 1048576)
               (list? prop-entries)
               (boolean? active?))
    (error "Invalid Org source cut"))
  (let* ((source (string-copy source))
         (identity (string-copy identity))
         (source-digest (string-append "sha256:" (hex-encode (sha256 bytes))))
         (props (agentic-ai-lab-ai-agentic-context-org-properties-from-entries bytes prop-entries)))
    (unless (andmap (cut .ref <> 'value) props)
      (error "Empty Org Contract property"))
    (let* ((at-root (lambda (key)
                      (let (p (find (lambda (p)
                                      (and (eq? (.ref p 'container-kind) 'OrgFile)
                                           (agentic-ai-lab-ai-agentic-context-org-property-key? p key)))
                                    props))
                        (and p (.ref p 'value)))))
           (contract-identity (at-root "CONTRACT_ID"))
           (contract-revision (at-root "CONTRACT_REVISION"))
           (session-identity (at-root "SESSION_ID"))
           (id-props (filter (cut agentic-ai-lab-ai-agentic-context-org-property-key? <> "ID") props))
           (ids (map (cut .ref <> 'value) id-props)))
      (unless (and (text? (at-root "ID")) (text? contract-identity) (text? contract-revision)
                   (<= 1 (length ids) 32) (andmap text? ids)
                   (= (length ids) (length (delete-duplicates/hash ids)))
                   (= (length props) (length (delete-duplicates/hash (map property-slot props)))))
        (error "Org Contract requires unique local IDs and root contract revision"))
      (admit-org-contract-properties! contract-identity at-root props catalog)
      (let ((semantic-digest
             (agentic-ai-lab-ai-agentic-context-digest
              (list 'org-contract-cut.v1 identity generation source-digest
                    contract-identity contract-revision active?)))
            (nodes
             (map (lambda (p)
                    (let ((val (.ref p 'value)))
                      (object<-alist
                       (list (cons 'label 'OrgElement)
                             (cons 'identity (agentic-ai-lab-ai-agentic-context-digest
                                              (list 'org-element.v1 identity val)))
                             (cons 'propertyId (string-copy val))
                             (cons 'sourceId identity)
                             (cons 'sourceRevision generation)
                             (cons 'sourceDigest source-digest)
                             (cons 'contractIdentity contract-identity)
                             (cons 'contractRevision contract-revision)
                             (cons 'elementKind (symbol->string (.ref p 'container-kind)))
                             (cons 'byteStart (.ref p 'container-start))
                             (cons 'parserIdentity org-source-headline-parser-identity)))))
                  id-props))
            (kind 'context.org-source.v1)
            (parser-identity org-source-headline-parser-identity))
        (.o kind identity generation source source-digest
            contract-identity contract-revision session-identity
            parser-identity active? nodes semantic-digest)))))

;;; Consume the shared single-pass property projection, including structural
;;; ownership of drawers and complete native-event partition validation.
;;; ID-looking text inside a source block is not a document/headline property.
;;; IDs are local anchors; the registered source identity qualifies them.
(def (context-org-source identity generation source (active? #t) (catalog DefaultOrgContractCatalog))
  (unless (and (text? identity)
               (exact-integer? generation) (<= 1 generation 65534)
               (string? source) (<= (u8vector-length (string->utf8 source)) 1048576)
               (boolean? active?))
    (error "Invalid Org source cut"))
  (let-values (((bytes prop-entries) (org-scan-property-entries source)))
    (context-org-source/scanned identity generation source bytes prop-entries active? catalog)))
