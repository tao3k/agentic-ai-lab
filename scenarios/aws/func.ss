;;; SPDX-FileCopyrightText: 2026 tao3k team and Contributors
;;; SPDX-License-Identifier: Apache-2.0 AND LGPL-2.1-or-later
(import :clan/poo/object)
(export aws-opentofu-configuration)

(def (aws-opentofu-configuration (config :~ object?))
  (.o resource: (.get config resource)))
