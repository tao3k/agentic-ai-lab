;;; -*- Gerbil -*-
;;; SPDX-FileCopyrightText: 2026 tao3k team and Contributors
;;; SPDX-License-Identifier: Apache-2.0 AND LGPL-2.1-or-later

;;; Declarative Yuanxu Build role for `modules/evidence-assessment`.
(import (only-in :clan/poo/object .def .o))

(.def Build
  defbuild-script:
  (.o spec: '("types"
        "config"
        "func"
        "ascent-dag"
        "candidate/evidence-store"
        "domain-checks"
        "evidence-chain-frontier"
        "hypothesis-branch-matrix"
        "hypothesis-governance-base"
        "hypothesis-journal-projection"
        "hypothesis-observation-reseal"
        "hypothesis-counterfactual-fork"
        "hypothesis-decision-tree"
        "hypothesis-tree-cursor"
        "hypothesis-handover-envelope"
        "hypothesis-handoff-redemption"
        "hypothesis-audit-archive"
        "hypothesis-audit-verifier"
        "hypothesis-audit-seal-quorum"
        "hypothesis-audit-certificate"
        "hypothesis-audit-crl"
        "hypothesis-audit-crl-chain"
        "hypothesis-audit-crl-checkpoint"
        "hypothesis-audit-crl-relay"
        "objects"
        "interface")))
