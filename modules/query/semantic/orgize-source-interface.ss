;;; -*- Gerbil -*-
;;; SPDX-FileCopyrightText: 2026 tao3k team and Contributors
;;; SPDX-License-Identifier: Apache-2.0 AND LGPL-2.1-or-later

;;; Parser-verified Org structural edits and native parser event stream live
;;; strictly behind Orgize's parser/edit packages (ZERO `:orgize/.../org-elements/source-interface`).
(import (rename-in (only-in :orgize/languages/org/modules/org-parser/event-runtime parse-org-native-events)
                   (parse-org-native-events parse-org-events))
        (only-in "org-native-projection-scan.ss"
                 org-source-headline-parser-identity)
        (only-in :orgize/languages/org/modules/org-elements/view-helpers
                 org-headline-property)
        :orgize/languages/org/modules/org-edit/func)
(export parse-org-events
        org-source-headline-parser-identity
        org-headline-property
        (import: :orgize/languages/org/modules/org-edit/func))
