# SPDX-FileCopyrightText: 2026 tao3k team and Contributors
# SPDX-License-Identifier: Apache-2.0 AND LGPL-2.1-or-later

"""Typed Fail-Closed Python client for the authoritative Scheme Org-Context Workspace Host.

ARCHITECTURAL BOUNDARY (Lean 4 Slice 67):
- Python NEVER parses Org files, NEVER evaluates Org contracts or Datalog,
  NEVER writes SQLite WAL directly, and NEVER uses `ctypes`.
- Every workspace read, progressive disclosure solve, governed Orgize edit,
  multi-worktree fleet rebase, durable lease claim/handover, upstream
  invalidation sweep, and cold WAL recovery executes inside the authoritative
  Gerbil Scheme `+sqlite-turso` host (`dev/durable/org-context-host.ss`).
- Every wire response is validated Fail-Closed: any payload claiming
  `action_authorized=True` / `action-authorized?=True` or exhibiting an
  inconsistent `(exit_code, ok)` pair raises `GraphEngineError` immediately.
"""

from __future__ import annotations

import json
import os
import subprocess
import tempfile
from collections.abc import Mapping, Sequence
from dataclasses import dataclass, field
from pathlib import Path
from typing import Any, Literal

from ._graph_engine_topology_types import GraphEngineError

TrustRole = Literal["model-proposal", "observed-fact", "user-intent"]
LedgerMode = Literal["inline", "journal"]
EvidenceStrength = Literal[
    "weak-prose", "strong-executable", "strong-formal", "strong-dual"
]
EvidenceDirection = Literal[
    "verified", "confirmed-defect", "wrong-direction-refuted"
]

VALID_TRUST_ROLES: frozenset[str] = frozenset(
    {"model-proposal", "observed-fact", "user-intent"}
)
VALID_LEDGER_MODES: frozenset[str] = frozenset({"inline", "journal"})
VALID_EVIDENCE_STRENGTHS: frozenset[str] = frozenset(
    {"weak-prose", "strong-executable", "strong-formal", "strong-dual"}
)
VALID_EVIDENCE_DIRECTIONS: frozenset[str] = frozenset(
    {"verified", "confirmed-defect", "wrong-direction-refuted"}
)
VALID_FRONTIER_POLICY_PRESETS: frozenset[str] = frozenset(
    {"default", "strict-coding-review"}
)
_DEFAULT_BITEMPORAL_CLOCK_DOMAIN = "org.bitemporal.epoch-sec.v1"


def _validate_ledger_mode(mode: str) -> LedgerMode:
    if mode not in VALID_LEDGER_MODES:
        raise GraphEngineError(f"unknown-ledger-mode:{mode!r}")
    return mode  # type: ignore[return-value]

VALID_EDIT_OPS: frozenset[str] = frozenset(
    {
        "set-todo",
        "upsert-properties",
        "delete-properties",
        "set-checkbox",
        "append-section",
    }
)


def _validate_trust_role(role: str) -> TrustRole:
    if role not in VALID_TRUST_ROLES:
        raise GraphEngineError(f"unknown-trust-role:{role}")
    return role  # type: ignore[return-value]


@dataclass(frozen=True, slots=True)
class OrgEvidenceSpec:
    """Typed evidence fact passed over RFC 8259 JSON to the Scheme Org-Context host."""

    evidence_id: str
    payload: str
    origin_tier: TrustRole = "observed-fact"
    endorsed: bool = True
    retracted: bool = False

    def __post_init__(self) -> None:
        if not self.evidence_id.strip():
            raise GraphEngineError("evidence_id must be non-empty")
        _validate_trust_role(self.origin_tier)

    def to_wire_dict(self) -> dict[str, Any]:
        return {
            "evidence_id": self.evidence_id,
            "payload": self.payload,
            "origin_tier": self.origin_tier,
            "endorsed": self.endorsed,
            "retracted": self.retracted,
        }


@dataclass(frozen=True, slots=True)
class OrgEditOpSpec:
    """Typed official Orgize edit operation spec decoded Fail-Closed by Scheme."""

    op: str
    payload: Mapping[str, Any] = field(default_factory=dict)

    def __post_init__(self) -> None:
        if self.op not in VALID_EDIT_OPS:
            raise GraphEngineError(f"unknown-org-edit-op:{self.op}")

    def to_wire_dict(self) -> dict[str, Any]:
        out: dict[str, Any] = {"op": self.op}
        out.update(self.payload)
        return out

    @classmethod
    def set_todo(cls, target_id: str, keyword: str) -> OrgEditOpSpec:
        return cls("set-todo", {"target_id": target_id, "keyword": keyword})

    @classmethod
    def upsert_properties(
        cls, target_id: str, properties: Mapping[str, str]
    ) -> OrgEditOpSpec:
        return cls(
            "upsert-properties",
            {"target_id": target_id, "properties": dict(properties)},
        )

    @classmethod
    def delete_properties(cls, target_id: str, keys: Sequence[str]) -> OrgEditOpSpec:
        return cls("delete-properties", {"target_id": target_id, "keys": list(keys)})

    @classmethod
    def set_checkbox(
        cls, target_id: str, item_index: int, checked: bool
    ) -> OrgEditOpSpec:
        return cls(
            "set-checkbox",
            {"target_id": target_id, "item_index": item_index, "checked": checked},
        )

    @classmethod
    def append_section(
        cls,
        *,
        level: int,
        title: str,
        todo: str | None = None,
        properties: Mapping[str, str] | None = None,
        body: str = "",
    ) -> OrgEditOpSpec:
        data: dict[str, Any] = {
            "level": level,
            "title": title,
            "body": body,
        }
        if todo is not None:
            data["todo"] = todo
        if properties is not None:
            data["properties"] = dict(properties)
        return cls("append-section", data)


@dataclass(frozen=True, slots=True)
class OrgFleetProposalSpec:
    """Concurrent worktree Org writeback proposal for `fleet_rebase`."""

    actor_id: str
    task_id: str
    worktree: str
    base_doc_digest: str
    edit_ops: tuple[OrgEditOpSpec, ...]
    fencing_epoch: int = 1
    base_layer_digest: str | None = None
    proposer_role: TrustRole = "observed-fact"

    def __post_init__(self) -> None:
        _validate_trust_role(self.proposer_role)

    def to_wire_dict(self) -> dict[str, Any]:
        out: dict[str, Any] = {
            "actor_id": self.actor_id,
            "task_id": self.task_id,
            "worktree": self.worktree,
            "fencing_epoch": self.fencing_epoch,
            "base_doc_digest": self.base_doc_digest,
            "proposer_role": self.proposer_role,
            "edit_ops": [op.to_wire_dict() for op in self.edit_ops],
        }
        if self.base_layer_digest is not None:
            out["base_layer_digest"] = self.base_layer_digest
        return out


@dataclass(frozen=True, slots=True)
class OrgOmissionEntry:
    """Explicit Omission Receipt item for every compressed or folded Org node (Slice 70)."""

    property_id: str
    source_id: str
    depth: int
    level: str
    reason: str
    omitted_bytes: int
    drill_down_level: int = 3


@dataclass(frozen=True, slots=True)
class OrgCompressionMetrics:
    """Real UTF-8 byte compression metrics emitted by the Two-Zone Progressive Renderer."""

    raw_org_bytes: int
    disclosed_slice_bytes: int
    total_rendered_bytes: int
    omitted_bytes: int
    compression_ratio_pct: int


@dataclass(frozen=True, slots=True)
class OrgBitemporalMutation:
    """Observed bi-temporal (`valid_time x knowledge_time`) causal mutation (Slice 73)."""

    id: str
    subject: str
    valid_time: int
    knowledge_time: int
    clock_domain: str = _DEFAULT_BITEMPORAL_CLOCK_DOMAIN

    def __post_init__(self) -> None:
        if not self.id.strip() or not self.subject.strip():
            raise GraphEngineError("invalid-bitemporal-mutation-id-or-subject")
        if (
            not isinstance(self.valid_time, int)
            or isinstance(self.valid_time, bool)
            or not isinstance(self.knowledge_time, int)
            or isinstance(self.knowledge_time, bool)
        ):
            raise GraphEngineError("invalid-bitemporal-mutation-coordinates")
        if not self.clock_domain.strip():
            raise GraphEngineError("invalid-bitemporal-mutation-clock-domain")

    def to_wire_dict(self) -> dict[str, Any]:
        return {
            "id": self.id,
            "subject": self.subject,
            "valid_time": self.valid_time,
            "knowledge_time": self.knowledge_time,
            "clock_domain": self.clock_domain,
        }


@dataclass(frozen=True, slots=True)
class OrgContractAdvisory:
    """Non-blocking `warning`/`info` Org Contract advisory diagnostic (Slice 73)."""

    source_path: str
    contract_id: str
    assertion_id: str
    severity: str
    message: str
    fix_hint: str = ""


@dataclass(frozen=True, slots=True)
class OrgGqlMatchedNode:
    """Org Element node returned with exact UTF-8 AST excerpt by native ISO GQL."""

    identity: str
    label: str
    source_id: str
    property_id: str
    title: str
    todo_type: str
    tags_csv: str
    byte_start: int
    byte_end: int
    raw_excerpt: str


@dataclass(frozen=True, slots=True)
class OrgGqlQueryResult:
    """Result of executing a bounded native ISO GQL query over Orgize Elements."""

    entry_path: str
    element_kind: str
    gql: str
    row_count: int
    rows: tuple[tuple[Any, ...], ...]
    matched_nodes: tuple[OrgGqlMatchedNode, ...]
    element_space_revision: str
    action_authorized: Literal[False] = False


@dataclass(frozen=True, slots=True)
class OrgImpactTrajectory:
    """Witness path emitted by `agentic-ai-lab-structural-impact-analyze`."""

    target_property_id: str
    target_title: str
    node_path: tuple[str, ...]
    relation_path: tuple[str, ...]


@dataclass(frozen=True, slots=True)
class OrgStructuralImpactResult:
    """Output-sensitive structural impact closure over Orgize `YuanxuGraph`."""

    entry_path: str
    status: str
    direction: str
    selected_relations: tuple[str, ...]
    changed_property_ids: tuple[str, ...]
    affected_property_ids: tuple[str, ...]
    trajectories: tuple[OrgImpactTrajectory, ...]
    unresolved_edge_count: int
    action_authorized: Literal[False] = False


@dataclass(frozen=True, slots=True)
class OrgMutationRecordReceipt:
    """Durable SQLite WAL receipt for recording a bitemporal mutation (Slice 74)."""

    entry_path: str
    recorded: bool
    changed: bool
    mutation_id: str
    subject: str
    total_mutations: int
    causal_event_id: str
    action_authorized: Literal[False] = False


@dataclass(frozen=True, slots=True)
class OrgCausalEventEntry:
    """Single durable causal event stored in the SQLite WAL causal log."""

    event_id: str
    obligation_id: str
    event_kind: str
    logical_position: int
    parent_ids: tuple[str, ...]
    valid_time: int
    knowledge_time: int


@dataclass(frozen=True, slots=True)
class OrgTemporalReplayResult:
    """Verified `:gerbil-ascent/temporal/lens` historical cut replay result (Slice 74)."""

    entry_path: str
    root_event_id: str
    start_valid_time: int
    end_valid_time: int
    as_of_knowledge_time: int
    horizon: int
    closed: bool
    status: str
    verification: str
    reachable_rows: tuple[tuple[str, ...], ...]
    evidence_verdicts: tuple[str, ...]
    cut_complete: bool
    event_count: int
    causal_events: tuple[OrgCausalEventEntry, ...]
    action_authorized: Literal[False] = False


@dataclass(frozen=True, slots=True)
class OrgHypotheticalCausalEvent:
    """Hypothetical event injected ONLY into an isolated `temporal-fork` (Slice 75)."""

    event_id: str
    valid_time: int
    knowledge_time: int
    parent_ids: tuple[str, ...] = ()

    def to_wire(self) -> dict[str, Any]:
        return {
            "event_id": self.event_id,
            "valid_time": self.valid_time,
            "knowledge_time": self.knowledge_time,
            "parent_ids": list(self.parent_ids),
        }


@dataclass(frozen=True, slots=True)
class OrgTemporalForkResult:
    """Verified `:gerbil-ascent/temporal/lens` counterfactual `temporal-fork` result (Slice 75)."""

    entry_path: str
    fork_name: str
    root_event_id: str
    scope_kind: str
    base_status: str
    forked_status: str
    forked_verification: str
    base_reachable_rows: tuple[tuple[str, ...], ...]
    forked_reachable_rows: tuple[tuple[str, ...], ...]
    added_rows: tuple[tuple[str, ...], ...]
    removed_rows: tuple[tuple[str, ...], ...]
    base_event_count: int
    forked_event_count: int
    action_authorized: Literal[False] = False


@dataclass(frozen=True, slots=True)
class OrgTemporalCompareResult:
    """Verified `:gerbil-ascent/temporal/lens` generation `temporal-compare` result (Slice 75)."""

    entry_path: str
    root_event_id: str
    before_generation: int
    after_generation: int
    before_event_count: int
    after_event_count: int
    before_status: str
    after_status: str
    added_rows: tuple[tuple[str, ...], ...]
    removed_rows: tuple[tuple[str, ...], ...]
    action_authorized: Literal[False] = False


@dataclass(frozen=True, slots=True)
class OrgActionableObligation:
    """Structured active-frontier obligation affordance for LLM/Agent turn harnesses (Slice 72)."""

    obligation_id: str
    title: str
    required_evidence_ids: tuple[str, ...]
    missing_evidence_ids: tuple[str, ...]
    min_trust_role: str
    disclosure_depth: int
    owner_actor: str = ""


@dataclass(frozen=True, slots=True)
class OrgAgentTurnPacket:
    """Two-Zone LLM/Agent Turn Packet separating KV-cacheable Zone-1 prefix from Zone-2 frontier."""

    entry_path: str
    cut: int
    generation: int
    frontier_mode: str
    zone1_prefix_text: str
    zone1_prefix_digest: str
    zone2_frontier_text: str
    actionable_obligations: tuple[OrgActionableObligation, ...]
    drillable_omissions: tuple[OrgOmissionEntry, ...]
    triggered_facet_instructions: tuple[tuple[str, str], ...]
    compression_metrics: OrgCompressionMetrics | None
    viewer_actor_id: str | None = None
    budget_max_bytes: int | None = None
    budget_shed_count: int = 0
    ledger_mode: LedgerMode = "inline"
    contract_advisories: tuple[OrgContractAdvisory, ...] = ()
    bitemporal_invalidated_ids: tuple[str, ...] = ()
    bitemporal_root_invalidated_ids: tuple[str, ...] = ()
    bitemporal_cascade_invalidated_ids: tuple[str, ...] = ()
    temporally_deferred_ids: tuple[str, ...] = ()
    temporally_overdue_ids: tuple[str, ...] = ()
    action_authorized: Literal[False] = False


@dataclass(frozen=True, slots=True)
class OrgTurnMetrics:
    """Per-turn progressive compression & KV-prefix stability telemetry for `OrgProgressiveTurnDriver`."""

    turn_index: int
    discharged_count: int
    active_frontier_count: int
    raw_org_bytes: int
    disclosed_slice_bytes: int
    compression_ratio_pct: int
    zone1_prefix_digest: str
    kv_prefix_cache_hit: bool


@dataclass(frozen=True, slots=True)
class OrgSessionSnapshot:
    """POO-free immutable snapshot of a solved `OrgContextSession.`."""

    schema: str
    entry_path: str
    entry_doc_digest: str
    layer_digest: str
    ordered_paths: tuple[str, ...]
    cut: int
    generation: int
    frontier_mode: str
    governance_healthy: bool
    discharged_obligation_ids: tuple[str, ...]
    unsatisfied_obligation_ids: tuple[str, ...]
    blocked_obligation_ids: tuple[str, ...]
    triggered_facets: tuple[str, ...]
    rendered_progressive_org: str
    active_frontier_obligation_ids: tuple[str, ...] = ()
    horizon_blocked_obligation_ids: tuple[str, ...] = ()
    persisted_discharged_ids: tuple[str, ...] = ()
    actionable_obligations: tuple[OrgActionableObligation, ...] = ()
    triggered_facet_instructions: tuple[tuple[str, str], ...] = ()
    flash_guidance_prompt: str = ""
    viewer_actor_id: str | None = None
    budget_max_bytes: int | None = None
    budget_shed_count: int = 0
    zone1_prefix_digest: str = ""
    zone1_prefix_text: str = ""
    zone2_frontier_text: str = ""
    omission_receipt: tuple[OrgOmissionEntry, ...] = ()
    compression_metrics: OrgCompressionMetrics | None = None
    ledger_mode: LedgerMode = "inline"
    contract_advisories: tuple[OrgContractAdvisory, ...] = ()
    bitemporal_invalidated_ids: tuple[str, ...] = ()
    bitemporal_root_invalidated_ids: tuple[str, ...] = ()
    bitemporal_cascade_invalidated_ids: tuple[str, ...] = ()
    bitemporal_cone_receipts: tuple[Mapping[str, Any], ...] = ()
    temporally_deferred_ids: tuple[str, ...] = ()
    temporally_overdue_ids: tuple[str, ...] = ()
    action_authorized: Literal[False] = False

    def to_turn_packet(self) -> OrgAgentTurnPacket:
        return OrgAgentTurnPacket(
            entry_path=self.entry_path,
            cut=self.cut,
            generation=self.generation,
            frontier_mode=self.frontier_mode,
            zone1_prefix_text=self.zone1_prefix_text,
            zone1_prefix_digest=self.zone1_prefix_digest,
            zone2_frontier_text=self.zone2_frontier_text,
            actionable_obligations=self.actionable_obligations,
            drillable_omissions=self.omission_receipt,
            triggered_facet_instructions=self.triggered_facet_instructions,
            compression_metrics=self.compression_metrics,
            viewer_actor_id=self.viewer_actor_id,
            budget_max_bytes=self.budget_max_bytes,
            budget_shed_count=self.budget_shed_count,
            ledger_mode=self.ledger_mode,
            contract_advisories=self.contract_advisories,
            bitemporal_invalidated_ids=self.bitemporal_invalidated_ids,
            bitemporal_root_invalidated_ids=self.bitemporal_root_invalidated_ids,
            bitemporal_cascade_invalidated_ids=self.bitemporal_cascade_invalidated_ids,
            temporally_deferred_ids=self.temporally_deferred_ids,
            temporally_overdue_ids=self.temporally_overdue_ids,
            action_authorized=False,
        )


@dataclass(frozen=True, slots=True)
class OrgMutationReceipt:
    """Immutable host receipt for governed workspace mutations (`action_authorized=False`)."""

    command: str
    ok: bool
    changed: bool
    reason: str
    entry_path: str
    entry_doc_digest: str
    exit_code: int
    applied_actor_ids: tuple[str, ...] = ()
    conflicts: tuple[Mapping[str, Any], ...] = ()
    lease_conflicts: tuple[Mapping[str, Any], ...] = ()
    claim_rejections: tuple[Mapping[str, Any], ...] = ()
    discharged_obligation_ids: tuple[str, ...] = ()
    unsatisfied_obligation_ids: tuple[str, ...] = ()
    ledger_mode: LedgerMode = "inline"
    journal_attestations_persisted: int = 0
    error: str | None = None
    action_authorized: Literal[False] = False


@dataclass(frozen=True, slots=True)
class OrgUpstreamSweepResult:
    """Selective multi-file upstream Org invalidation sweep result."""

    ok: bool
    updated_paths: tuple[str, ...]
    invalidated_entries: tuple[str, ...]
    unaffected_entries: tuple[str, ...]
    bitemporal_events: tuple[Mapping[str, Any], ...]
    action_authorized: Literal[False] = False


@dataclass(frozen=True, slots=True)
class OrgCacheStats:
    """Live telemetry from the warm `serve-stdio` content-verified session & unit memo cache."""

    ok: bool
    session_entries: int
    compiled_entries: int
    session_hits: int
    compiled_hits: int
    misses: int
    evictions: int
    file_memo_entries: int
    unit_memo_entries: int
    unit_memo_hits: int
    unit_memo_misses: int
    action_authorized: Literal[False] = False


@dataclass(frozen=True, slots=True)
class OrgEvidenceChainEntrySpec:
    """Typed prior evidence-chain entry sent to Scheme ASCENT frontier reconciliation (Slice 76)."""

    entry_id: str
    subject: str
    recorded_digest: str = ""
    status: str = "verified"
    source_kind: str = "evidence-record"
    direction: EvidenceDirection | None = None
    evidence_strength: EvidenceStrength = "strong-executable"
    evidence_kind: str = "certified-dossier"
    witness_digest: str = ""
    loc_weight: int = 1
    valid_time: int = 1
    knowledge_time: int = 1

    def __post_init__(self) -> None:
        if not isinstance(self.entry_id, str) or not self.entry_id.strip():
            raise GraphEngineError(f"invalid-evidence-entry-id:{self.entry_id!r}")
        if not isinstance(self.subject, str) or not self.subject.strip():
            raise GraphEngineError(f"invalid-evidence-subject:{self.subject!r}")
        if self.evidence_strength not in VALID_EVIDENCE_STRENGTHS:
            raise GraphEngineError(f"unknown-evidence-strength:{self.evidence_strength!r}")
        if self.direction is not None and self.direction not in VALID_EVIDENCE_DIRECTIONS:
            raise GraphEngineError(f"unknown-evidence-direction:{self.direction!r}")
        if isinstance(self.loc_weight, bool) or not isinstance(self.loc_weight, int) or self.loc_weight <= 0:
            raise GraphEngineError(f"invalid-loc-weight:{self.loc_weight!r}")

    def to_wire_dict(self) -> dict[str, Any]:
        out: dict[str, Any] = {
            "entry_id": self.entry_id,
            "subject": self.subject,
            "recorded_digest": self.recorded_digest,
            "status": self.status,
            "source_kind": self.source_kind,
            "evidence_strength": self.evidence_strength,
            "evidence_kind": self.evidence_kind,
            "witness_digest": self.witness_digest,
            "loc_weight": self.loc_weight,
            "valid_time": self.valid_time,
            "knowledge_time": self.knowledge_time,
        }
        if self.direction is not None:
            out["direction"] = self.direction
        return out


@dataclass(frozen=True, slots=True)
class OrgEvidenceSubjectStateSpec:
    """Current observed digest & working-tree dirtiness for a subject (Slice 76)."""

    subject: str
    current_digest: str = ""
    dirty: bool = False
    loc_weight: int = 1

    def __post_init__(self) -> None:
        if not isinstance(self.subject, str) or not self.subject.strip():
            raise GraphEngineError(f"invalid-subject-state:{self.subject!r}")
        if isinstance(self.loc_weight, bool) or not isinstance(self.loc_weight, int) or self.loc_weight <= 0:
            raise GraphEngineError(f"invalid-subject-loc-weight:{self.loc_weight!r}")

    def to_wire_dict(self) -> dict[str, Any]:
        return {
            "subject": self.subject,
            "current_digest": self.current_digest,
            "dirty": self.dirty,
            "loc_weight": self.loc_weight,
        }


@dataclass(frozen=True, slots=True)
class OrgEvidenceFrontierPolicySpec:
    """Policy for ASCENT Evidence-Chain Frontier reconciliation (Slice 76)."""

    preset: Literal["default", "strict-coding-review"] = "default"
    skip_covered_unchanged: bool | None = None
    reopen_on_digest_change: bool | None = None
    reopen_on_dirty: bool | None = None
    propagate_bitemporal_mutations: bool | None = None
    forbid_backtracking: bool | None = None
    require_strong_refutation_evidence: bool | None = None
    require_strong_evidence_for_all: bool | None = None
    exit_gate_target_pct: int | None = None

    def __post_init__(self) -> None:
        if self.preset not in VALID_FRONTIER_POLICY_PRESETS:
            raise GraphEngineError(f"unknown-frontier-policy-preset:{self.preset!r}")
        if self.exit_gate_target_pct is not None and (
            isinstance(self.exit_gate_target_pct, bool)
            or not isinstance(self.exit_gate_target_pct, int)
            or self.exit_gate_target_pct < 1
            or self.exit_gate_target_pct > 100
        ):
            raise GraphEngineError(
                f"invalid-exit-gate-target-pct:{self.exit_gate_target_pct!r}"
            )

    def to_wire_dict(self) -> dict[str, Any]:
        out: dict[str, Any] = {"preset": self.preset}
        for key, val in (
            ("skip_covered_unchanged", self.skip_covered_unchanged),
            ("reopen_on_digest_change", self.reopen_on_digest_change),
            ("reopen_on_dirty", self.reopen_on_dirty),
            ("propagate_bitemporal_mutations", self.propagate_bitemporal_mutations),
            ("forbid_backtracking", self.forbid_backtracking),
            ("require_strong_refutation_evidence", self.require_strong_refutation_evidence),
            ("require_strong_evidence_for_all", self.require_strong_evidence_for_all),
            ("exit_gate_target_pct", self.exit_gate_target_pct),
        ):
            if val is not None:
                out[key] = val
        return out


@dataclass(frozen=True, slots=True)
class OrgEvidenceProgressReview:
    """Finite exit-gate burndown metrics emitted by Scheme ASCENT frontier (Slice 76)."""

    total_scope_subjects: int
    covered_scope_subjects: int
    sealed_confirmed_count: int
    sealed_wrong_direction_count: int
    stale_reopened_count: int
    unexplored_count: int
    weak_evidence_rejected_count: int
    backtrack_violation_count: int
    covered_loc: int
    total_loc: int
    subject_coverage_pct: int
    loc_coverage_pct: int
    exit_gate_target_pct: int
    exit_gate_reached: bool
    review_phase_decision: str


@dataclass(frozen=True, slots=True)
class OrgEvidenceFrontierResult:
    """Read-only ASCENT Evidence-Chain Frontier reconciliation receipt (Slice 76)."""

    evidence_chain_digest: str
    bitemporal_cone_digest: str
    bitemporal_cone_dirty: bool
    cut: int
    covered_unchanged: tuple[Mapping[str, Any], ...]
    wrong_direction_sealed: tuple[Mapping[str, Any], ...]
    weak_evidence_rejected: tuple[Mapping[str, Any], ...]
    backtrack_violations: tuple[Mapping[str, Any], ...]
    stale_reverify: tuple[Mapping[str, Any], ...]
    unexplored_frontier: tuple[str, ...]
    bitemporal_mutation_subjects: tuple[str, ...]
    progress_review: OrgEvidenceProgressReview
    counts: Mapping[str, int]
    action_authorized: bool = False
    runtime_executed: bool = False


HypothesisBranchKind = Literal["read-discriminator", "destructive-remediation"]
HypothesisCellImpact = Literal["benign-observation", "destructive-under-alternative"]
VALID_HYPOTHESIS_BRANCH_KINDS: frozenset[str] = frozenset(
    {"read-discriminator", "destructive-remediation"}
)
VALID_HYPOTHESIS_CELL_IMPACTS: frozenset[str] = frozenset(
    {"benign-observation", "destructive-under-alternative"}
)


@dataclass(frozen=True, slots=True)
class OrgEvidenceLineageNodeSpec:
    """Evidence node with upstream premise lineage edges (Slice 77)."""

    evidence_id: str
    premise_ids: tuple[str, ...] = ()
    retracted: bool = False
    strong: bool = True
    fresh: bool = True
    digest: str = ""

    def __post_init__(self) -> None:
        if not isinstance(self.evidence_id, str) or not self.evidence_id.strip():
            raise GraphEngineError(f"invalid-lineage-evidence-id:{self.evidence_id!r}")
        for pid in self.premise_ids:
            if not isinstance(pid, str) or not pid.strip():
                raise GraphEngineError(f"invalid-lineage-premise-id:{pid!r}")

    def to_wire_dict(self) -> dict[str, Any]:
        return {
            "evidence_id": self.evidence_id,
            "premise_ids": list(self.premise_ids),
            "retracted": bool(self.retracted),
            "strong": bool(self.strong),
            "fresh": bool(self.fresh),
            "digest": self.digest,
        }


@dataclass(frozen=True, slots=True)
class OrgCompetingHypothesisSpec:
    """Competing security hypothesis preserving lineage, contradictions, and open questions (Slice 77)."""

    hypothesis_id: str
    claim: str
    supporting_evidence_ids: tuple[str, ...] = ()
    contradicting_evidence_ids: tuple[str, ...] = ()
    open_questions: tuple[str, ...] = ()
    missing_claim_count: int = 0
    model_fit_score: int = 0

    def __post_init__(self) -> None:
        if not isinstance(self.hypothesis_id, str) or not self.hypothesis_id.strip():
            raise GraphEngineError(f"invalid-hypothesis-id:{self.hypothesis_id!r}")
        if not isinstance(self.claim, str) or not self.claim.strip():
            raise GraphEngineError(f"invalid-hypothesis-claim:{self.claim!r}")
        if (
            isinstance(self.missing_claim_count, bool)
            or not isinstance(self.missing_claim_count, int)
            or self.missing_claim_count < 0
        ):
            raise GraphEngineError(
                f"invalid-missing-claim-count:{self.missing_claim_count!r}"
            )
        if (
            isinstance(self.model_fit_score, bool)
            or not isinstance(self.model_fit_score, int)
            or self.model_fit_score < 0
        ):
            raise GraphEngineError(f"invalid-model-fit-score:{self.model_fit_score!r}")

    def to_wire_dict(self) -> dict[str, Any]:
        return {
            "hypothesis_id": self.hypothesis_id,
            "claim": self.claim,
            "supporting_evidence_ids": list(self.supporting_evidence_ids),
            "contradicting_evidence_ids": list(self.contradicting_evidence_ids),
            "open_questions": list(self.open_questions),
            "missing_claim_count": self.missing_claim_count,
            "model_fit_score": self.model_fit_score,
        }


@dataclass(frozen=True, slots=True)
class OrgHypothesisBranchSpec:
    """Bounded POO branch proposal evaluated across every competing hypothesis (Slice 77)."""

    branch_id: str
    question: str
    proposer: str = "investigator"
    branch_kind: HypothesisBranchKind = "read-discriminator"
    evidence_refs: tuple[str, ...] = ()
    predicted_observations: Mapping[str, str] = field(default_factory=dict)
    cell_impacts: Mapping[str, HypothesisCellImpact] = field(default_factory=dict)

    def __post_init__(self) -> None:
        if not isinstance(self.branch_id, str) or not self.branch_id.strip():
            raise GraphEngineError(f"invalid-hypothesis-branch-id:{self.branch_id!r}")
        if not isinstance(self.question, str) or not self.question.strip():
            raise GraphEngineError(f"invalid-hypothesis-branch-question:{self.question!r}")
        if not isinstance(self.proposer, str) or not self.proposer.strip():
            raise GraphEngineError(f"invalid-hypothesis-branch-proposer:{self.proposer!r}")
        if self.branch_kind not in VALID_HYPOTHESIS_BRANCH_KINDS:
            raise GraphEngineError(f"unknown-hypothesis-branch-kind:{self.branch_kind!r}")
        for hid, imp in self.cell_impacts.items():
            if imp not in VALID_HYPOTHESIS_CELL_IMPACTS:
                raise GraphEngineError(f"unknown-hypothesis-cell-impact:{hid}={imp!r}")

    def to_wire_dict(self) -> dict[str, Any]:
        return {
            "branch_id": self.branch_id,
            "question": self.question,
            "proposer": self.proposer,
            "branch_kind": self.branch_kind,
            "evidence_refs": list(self.evidence_refs),
            "predicted_observations": {
                str(k): str(v) for k, v in self.predicted_observations.items()
            },
            "cell_impacts": {
                str(k): str(v) for k, v in self.cell_impacts.items()
            },
        }


@dataclass(frozen=True, slots=True)
class OrgHypothesisMatrixPolicySpec:
    """Bounded admission and exhaustiveness policy for competing-hypothesis evaluation (Slice 77)."""

    max_branches: int = 16
    claims_exhaustive: bool = False
    omitted_hypothesis_ids: tuple[str, ...] = ()

    def __post_init__(self) -> None:
        if (
            isinstance(self.max_branches, bool)
            or not isinstance(self.max_branches, int)
            or self.max_branches <= 0
        ):
            raise GraphEngineError(f"invalid-max-branches:{self.max_branches!r}")

    def to_wire_dict(self) -> dict[str, Any]:
        return {
            "max_branches": self.max_branches,
            "claims_exhaustive": bool(self.claims_exhaustive),
            "omitted_hypothesis_ids": list(self.omitted_hypothesis_ids),
        }


@dataclass(frozen=True, slots=True)
class OrgHypothesisStatusView:
    """Evaluated status, strong contradiction witnesses, and lineage staleness per hypothesis."""

    hypothesis_id: str
    claim: str
    status: str
    supporting_evidence_ids: tuple[str, ...]
    contradicting_evidence_ids: tuple[str, ...]
    strong_contradiction_witnesses: tuple[str, ...]
    stale_lineage_refs: tuple[str, ...]
    open_questions: tuple[str, ...]


@dataclass(frozen=True, slots=True)
class OrgHypothesisMatrixCell:
    """Single non-authoritative (Branch x Hypothesis) matrix cell (Slice 77)."""

    branch_id: str
    hypothesis_id: str
    hypothesis_status: str
    predicted_observation: str
    cell_impact: str
    evidence_lineage: tuple[str, ...]
    stale_lineage_refs: tuple[str, ...]
    lineage_stale: bool
    strong_contradiction_witnesses: tuple[str, ...]
    open_questions: tuple[str, ...]
    evidence_authenticated: bool = False
    attribution_established: bool = False
    tool_execution_granted: bool = False
    action_authorized: bool = False


@dataclass(frozen=True, slots=True)
class OrgHypothesisBranchVerdict:
    """Per-branch discrimination, universal safety, and non-authority verdict (Slice 77)."""

    branch_id: str
    question: str
    proposer: str
    branch_kind: str
    evaluated_hypothesis_count: int
    matrix_complete: bool
    discriminating_pairs: tuple[str, ...]
    discriminates_surviving_pair: bool
    unsafe_surviving_hypotheses: tuple[str, ...]
    safe_for_all_surviving: bool
    stale_lineage_refs: tuple[str, ...]
    lineage_blocked: bool
    omission_blocked: bool
    destructive_admissible: bool
    evidence_authenticated: bool = False
    attribution_established: bool = False
    tool_execution_granted: bool = False
    action_authorized: bool = False


@dataclass(frozen=True, slots=True)
class OrgHypothesisBranchMatrixResult:
    """Read-only ASCENT Competing-Hypotheses Branch Matrix receipt (Slice 77)."""

    semantic_digest: str
    hypothesis_count: int
    branch_count: int
    cell_count: int
    hypotheses: tuple[OrgHypothesisStatusView, ...]
    cells: tuple[OrgHypothesisMatrixCell, ...]
    branch_verdicts: tuple[OrgHypothesisBranchVerdict, ...]
    surviving_hypothesis_ids: tuple[str, ...]
    contradicted_hypothesis_ids: tuple[str, ...]
    lineage_invalidated_hypothesis_ids: tuple[str, ...]
    invalidated_evidence_ids: tuple[str, ...]
    claims_exhaustive: bool
    omitted_hypothesis_ids: tuple[str, ...]
    favored_path_collapsed: bool = False
    missing_claim_likelihood_inferred: bool = False
    evidence_authenticated: bool = False
    attribution_established: bool = False
    tool_execution_granted: bool = False
    action_authorized: bool = False
    runtime_executed: bool = False


@dataclass(frozen=True, slots=True)
class OrgEvidenceBitemporalSealSpec:
    """Bitemporal seal binding an evidence lineage node to a WAL subject (Slice 78)."""

    evidence_id: str
    subject_identity: str | None = None
    sealed_valid_time: int = 0
    sealed_knowledge_time: int = 0
    clock_domain: str = "org.bitemporal.epoch-sec.v1"

    def to_wire_dict(self) -> dict[str, Any]:
        if not self.evidence_id.strip():
            raise GraphEngineError("evidence-bitemporal-seal-empty-id")
        if self.sealed_valid_time < 0 or self.sealed_knowledge_time < 0:
            raise GraphEngineError("evidence-bitemporal-seal-negative-timestamp")
        if not self.clock_domain.strip():
            raise GraphEngineError("evidence-bitemporal-seal-empty-clock-domain")
        subj = self.subject_identity if self.subject_identity is not None else self.evidence_id
        if not subj.strip():
            raise GraphEngineError("evidence-bitemporal-seal-empty-subject")
        return {
            "evidence_id": self.evidence_id,
            "subject_identity": subj,
            "sealed_valid_time": int(self.sealed_valid_time),
            "sealed_knowledge_time": int(self.sealed_knowledge_time),
            "clock_domain": self.clock_domain,
        }


@dataclass(frozen=True, slots=True)
class OrgReadDiscriminatorCandidate:
    """Ranked read-only discriminating branch candidate (Slice 78, never destructive)."""

    branch_id: str
    question: str
    proposer: str
    branch_kind: str
    observation_cost: int
    discriminating_pairs: tuple[str, ...]
    discriminating_pair_count: int
    evaluated_hypothesis_count: int
    stale_lineage_refs: tuple[str, ...]
    lineage_blocked: bool = False
    safe_for_all_surviving: bool = True
    evidence_authenticated: bool = False
    attribution_established: bool = False
    tool_execution_granted: bool = False
    action_authorized: bool = False


@dataclass(frozen=True, slots=True)
class OrgJournalProjectedHypothesisResult:
    """Read-only WAL Journal-projected competing-hypotheses closure receipt (Slice 78)."""

    semantic_digest: str
    query_valid_time: int
    query_knowledge_time: int
    query_clock_domain: str
    journal_mutation_count: int
    reopened_evidence_ids: tuple[str, ...]
    invalidating_mutation_ids: tuple[str, ...]
    cone_uncertain_evidence_ids: tuple[str, ...]
    matrix: OrgHypothesisBranchMatrixResult
    read_discriminators: tuple[OrgReadDiscriminatorCandidate, ...]
    applied_observation_ids: tuple[str, ...] = ()
    applied_reseal_ids: tuple[str, ...] = ()
    favored_path_collapsed: bool = False
    missing_claim_likelihood_inferred: bool = False
    destructive_ranked: bool = False
    evidence_authenticated: bool = False
    attribution_established: bool = False
    tool_execution_granted: bool = False
    action_authorized: bool = False
    runtime_executed: bool = False


@dataclass(frozen=True, slots=True)
class OrgZone2HypothesisCard:
    """Selective Zone-2 L1/L2/L3 hypothesis disclosure card (Slice 79)."""

    hypothesis_id: str
    claim: str
    status: str
    disclosure_level: Literal["L1", "L2", "L3"]
    escalation_reason: str
    stale_lineage_refs: tuple[str, ...]
    supporting_evidence_ids: tuple[str, ...]
    surfaced_contradiction_ids: tuple[str, ...]
    surfaced_strong_witnesses: tuple[str, ...]
    surfaced_open_questions: tuple[str, ...]
    support_count: int
    contradiction_count: int
    open_question_count: int
    omitted_at_l1: bool
    evidence_authenticated: Literal[False] = False
    attribution_established: Literal[False] = False
    tool_execution_granted: Literal[False] = False
    action_authorized: Literal[False] = False


@dataclass(frozen=True, slots=True)
class OrgZone2HypothesisOmissionEntry:
    """Exact lossless omission receipt entry for an L1-folded clean hypothesis (Slice 79)."""

    hypothesis_id: str
    disclosure_level: Literal["L1"]
    reason: str
    support_count: int
    open_question_count: int
    drillable: Literal[True] = True


@dataclass(frozen=True, slots=True)
class OrgTwoZoneHypothesisTurnPacket:
    """Two-Zone KV-Prefix-Stable Hypothesis & Read-Discriminator Turn Packet (Slice 79)."""

    entry_path: str
    cut: int
    generation: int
    frontier_mode: str
    ledger_mode: str
    zone1_prefix_text: str
    zone1_prefix_digest: str
    base_zone2_frontier_text: str
    zone2_hypothesis_text: str
    zone2_frontier_text: str
    zone2_hypothesis_digest: str
    hypothesis_cards: tuple[OrgZone2HypothesisCard, ...]
    escalated_l3_hypothesis_ids: tuple[str, ...]
    contested_l2_hypothesis_ids: tuple[str, ...]
    folded_l1_hypothesis_ids: tuple[str, ...]
    hypothesis_omission_receipt: tuple[OrgZone2HypothesisOmissionEntry, ...]
    read_discriminators: tuple[OrgReadDiscriminatorCandidate, ...]
    reopened_evidence_ids: tuple[str, ...]
    invalidating_mutation_ids: tuple[str, ...]
    cone_uncertain_evidence_ids: tuple[str, ...]
    journal_mutation_count: int
    query_valid_time: int
    query_knowledge_time: int
    query_clock_domain: str
    full_unfiltered_hypothesis_bytes: int
    zone2_hypothesis_bytes: int
    hypothesis_compression_ratio_pct: int
    base_bitemporal_invalidated_ids: tuple[str, ...]
    base_actionable_obligation_count: int
    journal_hypothesis_result: OrgJournalProjectedHypothesisResult
    applied_observation_ids: tuple[str, ...] = ()
    applied_reseal_ids: tuple[str, ...] = ()
    favored_path_collapsed: Literal[False] = False
    missing_claim_likelihood_inferred: Literal[False] = False
    destructive_ranked: Literal[False] = False
    evidence_authenticated: Literal[False] = False
    attribution_established: Literal[False] = False
    tool_execution_granted: Literal[False] = False
    action_authorized: Literal[False] = False
    runtime_executed: Literal[False] = False


@dataclass(frozen=True, slots=True)
class OrgDiscriminatorObservationSpec:
    """Typed read-discriminator observation specification for WAL ingestion (Slice 80)."""

    observation_id: str
    branch_id: str
    evidence_id: str
    observed_value: str
    branch_kind: HypothesisBranchKind = "read-discriminator"
    proposer_role: TrustRole = "observed-fact"
    observed_valid_time: int = 0
    observed_knowledge_time: int = 0
    clock_domain: str = "org.bitemporal.epoch-sec.v1"
    requested_strong_witness: bool = True

    def to_wire_dict(self) -> dict[str, Any]:
        return {
            "observation_id": self.observation_id,
            "branch_id": self.branch_id,
            "branch_kind": self.branch_kind,
            "evidence_id": self.evidence_id,
            "observed_value": self.observed_value,
            "proposer_role": self.proposer_role,
            "observed_valid_time": int(self.observed_valid_time),
            "observed_knowledge_time": int(self.observed_knowledge_time),
            "clock_domain": self.clock_domain,
            "requested_strong_witness": bool(self.requested_strong_witness),
        }


@dataclass(frozen=True, slots=True)
class OrgEvidenceResealSpec:
    """Typed monotone bitemporal evidence re-seal specification (Slice 80)."""

    reseal_id: str
    evidence_id: str
    subject_identity: str = ""
    resealed_valid_time: int = 0
    resealed_knowledge_time: int = 0
    clock_domain: str = "org.bitemporal.epoch-sec.v1"
    proposer_role: TrustRole = "observed-fact"
    observation_ref: str = ""

    def to_wire_dict(self) -> dict[str, Any]:
        return {
            "reseal_id": self.reseal_id,
            "evidence_id": self.evidence_id,
            "subject_identity": self.subject_identity or self.evidence_id,
            "resealed_valid_time": int(self.resealed_valid_time),
            "resealed_knowledge_time": int(self.resealed_knowledge_time),
            "clock_domain": self.clock_domain,
            "proposer_role": self.proposer_role,
            "observation_ref": self.observation_ref,
        }


@dataclass(frozen=True, slots=True)
class OrgObservationRecordReceipt:
    """Durable SQLite WAL observation ingestion receipt (Slice 80, zero authority)."""

    recorded: bool
    changed: bool
    observation_id: str
    branch_id: str
    evidence_id: str
    observed_value: str
    proposer_role: str
    strong_witness: bool
    observed_valid_time: int
    observed_knowledge_time: int
    clock_domain: str
    total_observations: int
    causal_event_id: str
    digest: str
    evidence_authenticated: Literal[False] = False
    attribution_established: Literal[False] = False
    tool_execution_granted: Literal[False] = False
    action_authorized: Literal[False] = False
    runtime_executed: Literal[False] = False


@dataclass(frozen=True, slots=True)
class OrgEvidenceResealReceipt:
    """Durable SQLite WAL monotone evidence re-seal receipt (Slice 80, zero authority)."""

    recorded: bool
    changed: bool
    reseal_id: str
    evidence_id: str
    subject_identity: str
    resealed_valid_time: int
    resealed_knowledge_time: int
    clock_domain: str
    proposer_role: str
    observation_ref: str
    total_reseals: int
    causal_event_id: str
    digest: str
    evidence_authenticated: Literal[False] = False
    attribution_established: Literal[False] = False
    tool_execution_granted: Literal[False] = False
    action_authorized: Literal[False] = False
    runtime_executed: Literal[False] = False


@dataclass(frozen=True, slots=True)
class OrgConcurrentObservationConflict:
    """Symmetric fail-closed multi-investigator observation conflict (Slice 81)."""

    branch_id: str
    clock_domain: str
    observed_valid_time: int
    observation_id_a: str
    observed_value_a: str
    observation_id_b: str
    observed_value_b: str
    reason: str
    quarantined: bool
    digest: str


@dataclass(frozen=True, slots=True)
class OrgConcurrentResealConflict:
    """Fail-closed concurrent evidence re-seal incompatibility conflict (Slice 81)."""

    evidence_id: str
    reseal_id_a: str
    reseal_id_b: str
    subject_a: str
    subject_b: str
    clock_domain_a: str
    clock_domain_b: str
    reason: str
    quarantined: bool
    digest: str


@dataclass(frozen=True, slots=True)
class OrgConcurrentReconciliationReport:
    """Order-independent concurrent observation & re-seal conflict report (Slice 81)."""

    conflict_free: bool
    silent_conflict_overwritten: Literal[False]
    wal_mutated: Literal[False]
    admitted_observation_ids: tuple[str, ...]
    quarantined_observation_ids: tuple[str, ...]
    observation_conflicts: tuple[OrgConcurrentObservationConflict, ...]
    merged_reseal_ids: tuple[str, ...]
    quarantined_reseal_ids: tuple[str, ...]
    reseal_conflicts: tuple[OrgConcurrentResealConflict, ...]
    semantic_digest: str
    evidence_authenticated: Literal[False] = False
    attribution_established: Literal[False] = False
    tool_execution_granted: Literal[False] = False
    action_authorized: Literal[False] = False
    runtime_executed: Literal[False] = False


@dataclass(frozen=True, slots=True)
class OrgCounterfactualOutcomeProjection:
    """Single simulated outcome of a counterfactual read-discriminator fork (Slice 81)."""

    branch_id: str
    simulated_outcome: str
    replay_scope: Literal["hypothetical"]
    wal_mutated: Literal[False]
    surviving_hypothesis_ids: tuple[str, ...]
    contradicted_hypothesis_ids: tuple[str, ...]
    lineage_invalidated_hypothesis_ids: tuple[str, ...]
    eliminated_hypothesis_ids: tuple[str, ...]
    surviving_count: int
    contradicted_count: int
    lineage_invalidated_count: int
    eliminated_count: int
    semantic_digest: str
    evidence_authenticated: Literal[False] = False
    attribution_established: Literal[False] = False
    tool_execution_granted: Literal[False] = False
    action_authorized: Literal[False] = False
    runtime_executed: Literal[False] = False


@dataclass(frozen=True, slots=True)
class OrgCounterfactualDiscriminatorFork:
    """Minimax what-if fork projection for one read-discriminator branch (Slice 81)."""

    branch_id: str
    branch_kind: Literal["read-discriminator"]
    observation_cost: int
    replay_scope: Literal["hypothetical"]
    wal_mutated: Literal[False]
    initial_surviving_hypothesis_ids: tuple[str, ...]
    initial_surviving_count: int
    worst_case_remaining_surviving: int
    best_case_remaining_surviving: int
    guaranteed_eliminated_count: int
    outcome_projections: tuple[OrgCounterfactualOutcomeProjection, ...]
    favored_path_collapsed: Literal[False]
    missing_claim_likelihood_inferred: Literal[False]
    destructive_fork_rejected: Literal[True]
    semantic_digest: str
    evidence_authenticated: Literal[False] = False
    attribution_established: Literal[False] = False
    tool_execution_granted: Literal[False] = False
    action_authorized: Literal[False] = False
    runtime_executed: Literal[False] = False


@dataclass(frozen=True, slots=True)
class OrgWorkspaceCounterfactualForkResult:
    """Read-only SQLite WAL counterfactual fork & concurrent conflict audit (Slice 81)."""

    replay_scope: Literal["hypothetical"]
    wal_mutated: Literal[False]
    query_valid_time: int
    query_knowledge_time: int
    query_clock_domain: str
    zone1_prefix_digest: str
    concurrent_reconciliation: OrgConcurrentReconciliationReport
    fork_simulations: tuple[OrgCounterfactualDiscriminatorFork, ...]
    recommended_branch_ids: tuple[str, ...]
    favored_path_collapsed: Literal[False] = False
    missing_claim_likelihood_inferred: Literal[False] = False
    destructive_fork_rejected: Literal[True] = True
    evidence_authenticated: Literal[False] = False
    attribution_established: Literal[False] = False
    tool_execution_granted: Literal[False] = False
    action_authorized: Literal[False] = False
    runtime_executed: Literal[False] = False


@dataclass(frozen=True, slots=True)
class OrgConflictAdjudicationSpec:
    """Trust-floor gated multi-investigator conflict adjudication request (Slice 82)."""

    adjudication_id: str
    conflict_digest: str
    adjudicator_role: TrustRole = "signed-attestation"
    decision: Literal["select-observation", "mark-inconclusive"] = "mark-inconclusive"
    winning_observation_id: str = ""
    clock_domain: str = "org.bitemporal.epoch-sec.v1"
    adjudicated_valid_time: int = 0
    adjudicated_knowledge_time: int = 0
    rationale: str = ""

    def to_wire_dict(self) -> dict[str, Any]:
        return {
            "adjudication_id": self.adjudication_id,
            "conflict_digest": self.conflict_digest,
            "adjudicator_role": self.adjudicator_role,
            "decision": self.decision,
            "winning_observation_id": self.winning_observation_id,
            "clock_domain": self.clock_domain,
            "adjudicated_valid_time": int(self.adjudicated_valid_time),
            "adjudicated_knowledge_time": int(self.adjudicated_knowledge_time),
            "rationale": self.rationale,
        }


@dataclass(frozen=True, slots=True)
class OrgAdjudicatedReconciliationReport:
    """Append-only conflict reconciliation report after applying adjudications (Slice 82)."""

    conflict_free: bool
    raw_history_preserved: Literal[True]
    raw_observation_ids: tuple[str, ...]
    admitted_observation_ids: tuple[str, ...]
    superseded_observation_ids: tuple[str, ...]
    quarantined_observation_ids: tuple[str, ...]
    raw_observation_conflicts: tuple[OrgConcurrentObservationConflict, ...]
    unresolved_observation_conflicts: tuple[OrgConcurrentObservationConflict, ...]
    resolved_conflict_digests: tuple[str, ...]
    inconclusive_conflict_digests: tuple[str, ...]
    applied_adjudication_ids: tuple[str, ...]
    merged_reseal_ids: tuple[str, ...]
    quarantined_reseal_ids: tuple[str, ...]
    reseal_conflicts: tuple[OrgConcurrentResealConflict, ...]
    semantic_digest: str
    evidence_authenticated: Literal[False] = False
    attribution_established: Literal[False] = False
    tool_execution_granted: Literal[False] = False
    action_authorized: Literal[False] = False
    runtime_executed: Literal[False] = False


@dataclass(frozen=True, slots=True)
class OrgConflictAdjudicationReceipt:
    """Durable SQLite WAL receipt for a signed-attestation conflict adjudication (Slice 82)."""

    recorded: bool
    changed: bool
    adjudication_id: str
    conflict_digest: str
    adjudicator_role: str
    decision: str
    winning_observation_id: str
    clock_domain: str
    adjudicated_valid_time: int
    adjudicated_knowledge_time: int
    rationale: str
    branch_id: str
    total_adjudications: int
    raw_observation_count: int
    raw_history_preserved: Literal[True]
    causal_event_id: str
    digest: str
    zone1_prefix_digest: str
    adjudicated_reconciliation: OrgAdjudicatedReconciliationReport
    evidence_authenticated: Literal[False] = False
    attribution_established: Literal[False] = False
    tool_execution_granted: Literal[False] = False
    action_authorized: Literal[False] = False
    runtime_executed: Literal[False] = False


@dataclass(frozen=True, slots=True)
class OrgDecisionTreeChild:
    """One predicted-outcome branch edge in a bounded read-discriminator tree (Slice 82)."""

    predicted_outcome: str
    subtree: OrgDecisionTreeNode

    def to_wire_dict(self) -> dict[str, Any]:
        return {
            "predicted_outcome": self.predicted_outcome,
            "subtree": self.subtree.to_wire_dict(),
        }


@dataclass(frozen=True, slots=True)
class OrgDecisionTreeNode:
    """Node in a bounded-horizon read-discriminator decision tree (Slice 82)."""

    node_kind: Literal["leaf", "branch"]
    branch_id: str
    branch_kind: Literal["read-discriminator"]
    step_cost: int
    cumulative_cost: int
    depth: int
    remaining_surviving_count: int
    surviving_hypothesis_ids: tuple[str, ...]
    worst_case_remaining_surviving: int
    best_case_remaining_surviving: int
    worst_case_total_cost: int
    children: tuple[OrgDecisionTreeChild, ...]

    def to_wire_dict(self) -> dict[str, Any]:
        return {
            "node_kind": self.node_kind,
            "branch_id": self.branch_id,
            "branch_kind": self.branch_kind,
            "step_cost": self.step_cost,
            "cumulative_cost": self.cumulative_cost,
            "depth": self.depth,
            "remaining_surviving_count": self.remaining_surviving_count,
            "surviving_hypothesis_ids": list(self.surviving_hypothesis_ids),
            "worst_case_remaining_surviving": self.worst_case_remaining_surviving,
            "best_case_remaining_surviving": self.best_case_remaining_surviving,
            "worst_case_total_cost": self.worst_case_total_cost,
            "children": [c.to_wire_dict() for c in self.children],
        }


@dataclass(frozen=True, slots=True)
class OrgBoundedDecisionTreePlanResult:
    """Read-only SQLite WAL bounded-horizon sequential decision tree plan (Slice 82)."""

    replay_scope: Literal["hypothetical"]
    wal_mutated: Literal[False]
    query_valid_time: int
    query_knowledge_time: int
    query_clock_domain: str
    zone1_prefix_digest: str
    requested_max_depth: int
    effective_max_depth: int
    initial_surviving_hypothesis_ids: tuple[str, ...]
    initial_surviving_count: int
    recommended_first_branch_id: str
    tree_depth: int
    worst_case_remaining_surviving: int
    best_case_remaining_surviving: int
    guaranteed_eliminated_count: int
    worst_case_total_cost: int
    all_nodes_read_discriminators: Literal[True]
    excluded_destructive_branch_ids: tuple[str, ...]
    root_node: OrgDecisionTreeNode
    adjudicated_reconciliation: OrgAdjudicatedReconciliationReport
    favored_path_collapsed: Literal[False] = False
    missing_claim_likelihood_inferred: Literal[False] = False
    semantic_digest: str = ""
    invalidated_evidence_ids: tuple[str, ...] = ()
    lineage_signature_digest: str = ""
    evidence_authenticated: Literal[False] = False
    attribution_established: Literal[False] = False
    tool_execution_granted: Literal[False] = False
    action_authorized: Literal[False] = False
    runtime_executed: Literal[False] = False

    def to_wire_dict(self) -> dict[str, Any]:
        return {
            "replay_scope": self.replay_scope,
            "wal_mutated": False,
            "requested_max_depth": self.requested_max_depth,
            "effective_max_depth": self.effective_max_depth,
            "initial_surviving_hypothesis_ids": list(self.initial_surviving_hypothesis_ids),
            "initial_surviving_count": self.initial_surviving_count,
            "recommended_first_branch_id": self.recommended_first_branch_id,
            "tree_depth": self.tree_depth,
            "worst_case_remaining_surviving": self.worst_case_remaining_surviving,
            "best_case_remaining_surviving": self.best_case_remaining_surviving,
            "guaranteed_eliminated_count": self.guaranteed_eliminated_count,
            "worst_case_total_cost": self.worst_case_total_cost,
            "all_nodes_read_discriminators": True,
            "excluded_destructive_branch_ids": list(self.excluded_destructive_branch_ids),
            "root_node": self.root_node.to_wire_dict(),
            "adjudicated_reconciliation": {
                "admitted_observation_ids": list(
                    self.adjudicated_reconciliation.admitted_observation_ids
                ),
            },
            "invalidated_evidence_ids": list(self.invalidated_evidence_ids),
            "lineage_signature_digest": self.lineage_signature_digest,
            "semantic_digest": self.semantic_digest,
        }


@dataclass(frozen=True, slots=True)
class OrgDecisionTreeCursorStep:
    """One fast-path edge walked down a cached read-discriminator decision tree (Slice 83)."""

    step_index: int
    branch_id: str
    observation_id: str
    observed_value: str
    matched_outcome: str
    remaining_depth_after: int
    remaining_surviving_count_after: int


@dataclass(frozen=True, slots=True)
class OrgDecisionTreeCursorResult:
    """Read-only adaptive decision-tree cursor advancement & fail-closed replan result (Slice 83)."""

    scope: Literal["hypothetical"]
    wal_mutated: Literal[False]
    query_valid_time: int
    query_knowledge_time: int
    query_clock_domain: str
    zone1_prefix_digest: str
    status: Literal["on-track", "converged", "replan-required"]
    replan_reasons: tuple[str, ...]
    fast_path_hit: bool
    replan_executed: bool
    prior_plan_digest: str
    prior_lineage_signature_digest: str
    live_lineage_signature_digest: str
    prior_invalidated_evidence_ids: tuple[str, ...]
    live_invalidated_evidence_ids: tuple[str, ...]
    walked_steps: tuple[OrgDecisionTreeCursorStep, ...]
    walked_step_count: int
    prior_tree_depth: int
    active_node: OrgDecisionTreeNode
    remaining_depth: int
    recommended_next_branch_id: str
    remaining_surviving_hypothesis_ids: tuple[str, ...]
    remaining_surviving_count: int
    worst_case_remaining_surviving: int
    best_case_remaining_surviving: int
    worst_case_total_cost: int
    all_nodes_read_discriminators: Literal[True]
    excluded_destructive_branch_ids: tuple[str, ...]
    replanned_plan: OrgBoundedDecisionTreePlanResult | None
    adjudicated_reconciliation: OrgAdjudicatedReconciliationReport
    favored_path_collapsed: Literal[False] = False
    semantic_digest: str = ""
    evidence_authenticated: Literal[False] = False
    attribution_established: Literal[False] = False
    tool_execution_granted: Literal[False] = False
    action_authorized: Literal[False] = False
    destructive_auto_authorized: Literal[False] = False
    runtime_executed: Literal[False] = False


@dataclass(frozen=True, slots=True)
class OrgCandidateRemediationProposal:
    """Excluded destructive-remediation branch packaged strictly as an unexecuted candidate proposal (Slice 84)."""

    branch_id: str
    question: str
    proposer: str
    branch_kind: Literal["destructive-remediation"] = "destructive-remediation"
    evidence_refs: tuple[str, ...] = ()
    candidate_proposal_only: Literal[True] = True
    action_authorized: Literal[False] = False
    runtime_executed: Literal[False] = False

    def to_wire_dict(self) -> dict[str, Any]:
        return {
            "branch_id": self.branch_id,
            "question": self.question,
            "proposer": self.proposer,
            "branch_kind": self.branch_kind,
            "evidence_refs": list(self.evidence_refs),
            "candidate_proposal_only": True,
            "action_authorized": False,
            "runtime_executed": False,
        }


@dataclass(frozen=True, slots=True)
class OrgCompetingHypothesisHandoverSummary:
    """Per-hypothesis competing lineage, contradiction witness, and open-question record preserved in a handover envelope (Slice 84)."""

    hypothesis_id: str
    claim: str
    status: Literal["surviving", "contradicted-with-witness", "lineage-invalidated"]
    supporting_evidence_ids: tuple[str, ...] = ()
    contradicting_evidence_ids: tuple[str, ...] = ()
    strong_contradiction_witnesses: tuple[str, ...] = ()
    stale_lineage_refs: tuple[str, ...] = ()
    open_questions: tuple[str, ...] = ()

    def to_wire_dict(self) -> dict[str, Any]:
        return {
            "hypothesis_id": self.hypothesis_id,
            "claim": self.claim,
            "status": self.status,
            "supporting_evidence_ids": list(self.supporting_evidence_ids),
            "contradicting_evidence_ids": list(self.contradicting_evidence_ids),
            "strong_contradiction_witnesses": list(self.strong_contradiction_witnesses),
            "stale_lineage_refs": list(self.stale_lineage_refs),
            "open_questions": list(self.open_questions),
        }


@dataclass(frozen=True, slots=True)
class OrgInvestigationHandoverEnvelope:
    """Read-only, non-authoritative converged investigation handover envelope (Slice 84)."""

    scope: Literal["hypothetical"]
    wal_mutated: Literal[False]
    query_valid_time: int
    query_knowledge_time: int
    query_clock_domain: str
    zone1_prefix_digest: str
    status: Literal["ready-for-approval", "not-converged"]
    not_ready_reasons: tuple[str, ...]
    winning_hypothesis_id: str
    surviving_hypothesis_ids: tuple[str, ...]
    contradicted_hypothesis_ids: tuple[str, ...]
    lineage_invalidated_hypothesis_ids: tuple[str, ...]
    competing_hypothesis_count: int
    competing_hypothesis_summaries: tuple[OrgCompetingHypothesisHandoverSummary, ...]
    open_question_count: int
    open_questions: tuple[str, ...]
    candidate_proposals: tuple[OrgCandidateRemediationProposal, ...]
    sealed_invalidated_evidence_ids: tuple[str, ...]
    sealed_lineage_signature_digest: str
    sealed_clock_domain: str
    cursor_status: Literal["on-track", "converged", "replan-required"]
    cursor_semantic_digest: str
    prior_plan_digest: str
    adjudication_count: int
    unresolved_conflict_count: int
    envelope_digest: str
    favored_path_collapsed: Literal[False] = False
    evidence_authenticated: Literal[False] = False
    attribution_established: Literal[False] = False
    tool_execution_granted: Literal[False] = False
    action_authorized: Literal[False] = False
    destructive_auto_authorized: Literal[False] = False
    runtime_executed: Literal[False] = False

    def to_wire_dict(self) -> dict[str, Any]:
        return {
            "scope": self.scope,
            "wal_mutated": False,
            "status": self.status,
            "not_ready_reasons": list(self.not_ready_reasons),
            "winning_hypothesis_id": self.winning_hypothesis_id,
            "surviving_hypothesis_ids": list(self.surviving_hypothesis_ids),
            "contradicted_hypothesis_ids": list(self.contradicted_hypothesis_ids),
            "lineage_invalidated_hypothesis_ids": list(
                self.lineage_invalidated_hypothesis_ids
            ),
            "competing_hypothesis_count": self.competing_hypothesis_count,
            "competing_hypothesis_summaries": [
                s.to_wire_dict() for s in self.competing_hypothesis_summaries
            ],
            "open_question_count": self.open_question_count,
            "open_questions": list(self.open_questions),
            "candidate_proposals": [
                p.to_wire_dict() for p in self.candidate_proposals
            ],
            "sealed_invalidated_evidence_ids": list(
                self.sealed_invalidated_evidence_ids
            ),
            "sealed_lineage_signature_digest": self.sealed_lineage_signature_digest,
            "sealed_clock_domain": self.sealed_clock_domain,
            "cursor_status": self.cursor_status,
            "cursor_semantic_digest": self.cursor_semantic_digest,
            "prior_plan_digest": self.prior_plan_digest,
            "adjudication_count": self.adjudication_count,
            "unresolved_conflict_count": self.unresolved_conflict_count,
            "envelope_digest": self.envelope_digest,
            "favored_path_collapsed": False,
            "evidence_authenticated": False,
            "attribution_established": False,
            "tool_execution_granted": False,
            "action_authorized": False,
            "destructive_auto_authorized": False,
            "runtime_executed": False,
        }


@dataclass(frozen=True, slots=True)
class OrgHandoverApprovalAttestationSpec:
    """External signed-attestation & Cedar verdict request targeting one candidate remediation branch (Slice 84)."""

    attestation_id: str
    envelope_digest: str
    target_branch_id: str
    approver_id: str
    approver_role: TrustRole = "signed-attestation"
    cedar_decision: Literal["permit", "deny", "absent"] = "absent"
    cedar_policy_digest: str = ""
    clock_domain: str = "org.bitemporal.epoch-sec.v1"
    signature_ref: str = ""
    rationale: str = ""

    def to_wire_dict(self) -> dict[str, Any]:
        return {
            "attestation_id": self.attestation_id,
            "envelope_digest": self.envelope_digest,
            "target_branch_id": self.target_branch_id,
            "approver_id": self.approver_id,
            "approver_role": self.approver_role,
            "cedar_decision": self.cedar_decision,
            "cedar_policy_digest": self.cedar_policy_digest,
            "clock_domain": self.clock_domain,
            "signature_ref": self.signature_ref,
            "rationale": self.rationale,
        }


@dataclass(frozen=True, slots=True)
class OrgExternalHandoffVerdict:
    """Fail-closed 8-guard approval boundary verdict; never executes effects or mutates WAL (Slice 84)."""

    scope: Literal["hypothetical"]
    wal_mutated: Literal[False]
    query_valid_time: int
    query_knowledge_time: int
    query_clock_domain: str
    zone1_prefix_digest: str
    status: Literal["handoff-ready", "rejected"]
    rejection_reasons: tuple[str, ...]
    bound_envelope_digest: str
    bound_winning_hypothesis_id: str
    bound_target_branch_id: str
    bound_attestation_id: str
    bound_approver_id: str
    bound_cedar_policy_digest: str
    bound_clock_domain: str
    sealed_lineage_signature_digest: str
    live_lineage_signature_digest: str
    toctou_lineage_match: bool
    verdict_digest: str
    evidence_authenticated: Literal[False] = False
    attribution_established: Literal[False] = False
    tool_execution_granted: Literal[False] = False
    action_authorized: Literal[False] = False
    inference_layer_authorized: Literal[False] = False
    runtime_executed: Literal[False] = False

    def to_wire_dict(self) -> dict[str, Any]:
        return {
            "status": self.status,
            "rejection_reasons": list(self.rejection_reasons),
            "bound_envelope_digest": self.bound_envelope_digest,
            "bound_winning_hypothesis_id": self.bound_winning_hypothesis_id,
            "bound_target_branch_id": self.bound_target_branch_id,
            "bound_attestation_id": self.bound_attestation_id,
            "bound_approver_id": self.bound_approver_id,
            "bound_cedar_policy_digest": self.bound_cedar_policy_digest,
            "bound_clock_domain": self.bound_clock_domain,
            "sealed_lineage_signature_digest": self.sealed_lineage_signature_digest,
            "live_lineage_signature_digest": self.live_lineage_signature_digest,
            "toctou_lineage_match": bool(self.toctou_lineage_match),
            "verdict_digest": self.verdict_digest,
            "scope": self.scope,
            "wal_mutated": False,
            "action_authorized": False,
            "inference_layer_authorized": False,
            "runtime_executed": False,
        }


@dataclass(frozen=True, slots=True)
class OrgExternalExecutionReceiptSpec:
    """External Marlin/Cedar execution receipt submitted to redeem a one-shot handoff ticket (Slice 85)."""

    receipt_id: str
    ticket_digest: str
    envelope_digest: str
    winning_hypothesis_id: str
    target_branch_id: str
    attestation_id: str
    executor_id: str
    executor_role: Literal[
        "model-proposal", "operator-draft", "observed-fact", "signed-attestation"
    ] = "signed-attestation"
    cedar_decision: Literal["permit", "deny", "absent"] = "absent"
    cedar_policy_digest: str = ""
    clock_domain: str = "org.bitemporal.epoch-sec.v1"
    execution_time: int = 0
    outcome: Literal["succeeded", "failed", "rolled-back", "aborted"] = "succeeded"
    signature_ref: str = ""
    summary: str = ""
    receipt_digest: str = ""

    def to_wire_dict(self) -> dict[str, Any]:
        out: dict[str, Any] = {
            "receipt_id": self.receipt_id,
            "ticket_digest": self.ticket_digest,
            "envelope_digest": self.envelope_digest,
            "winning_hypothesis_id": self.winning_hypothesis_id,
            "target_branch_id": self.target_branch_id,
            "attestation_id": self.attestation_id,
            "executor_id": self.executor_id,
            "executor_role": self.executor_role,
            "cedar_decision": self.cedar_decision,
            "cedar_policy_digest": self.cedar_policy_digest,
            "clock_domain": self.clock_domain,
            "execution_time": int(self.execution_time),
            "outcome": self.outcome,
            "signature_ref": self.signature_ref,
            "summary": self.summary,
        }
        if self.receipt_digest:
            out["receipt_digest"] = self.receipt_digest
        return out


@dataclass(frozen=True, slots=True)
class OrgRedemptionLedgerEntry:
    """Durable append-only SQLite WAL redemption ledger entry (Slice 85)."""

    ticket_digest: str
    envelope_digest: str
    winning_hypothesis_id: str
    target_branch_id: str
    attestation_id: str
    receipt_id: str
    receipt_digest: str
    executor_id: str
    clock_domain: str
    execution_time: int
    outcome: Literal["succeeded", "failed", "rolled-back", "aborted"]
    summary: str = ""


@dataclass(frozen=True, slots=True)
class OrgTicketRedemptionResult:
    """Result of one-shot replay-proof handoff ticket redemption (Slice 85)."""

    status: Literal["redeemed", "idempotent-replay", "rejected"]
    rejection_reasons: tuple[str, ...]
    changed: bool
    ledger_before_count: int
    ledger_after_count: int
    redeemed_entry: OrgRedemptionLedgerEntry | None
    result_digest: str
    zone1_prefix_digest: str = ""
    follow_up_action_authorized: Literal[False] = False
    retroactive_hypothesis_authenticated: Literal[False] = False
    evidence_authenticated: Literal[False] = False
    attribution_established: Literal[False] = False
    tool_execution_granted: Literal[False] = False
    action_authorized: Literal[False] = False
    runtime_executed: Literal[False] = False


@dataclass(frozen=True, slots=True)
class OrgPostExecutionVerificationClosure:
    """Read-only non-collapsing post-execution bitemporal verification closure (Slice 85)."""

    scope: Literal["hypothetical"]
    wal_mutated: Literal[False]
    status: Literal["verified-stable", "regression-reopen-required", "awaiting-redemption"]
    reopen_reasons: tuple[str, ...]
    bound_envelope_digest: str
    bound_ticket_digest: str
    bound_winning_hypothesis_id: str
    bound_target_branch_id: str
    bound_receipt_id: str
    bound_execution_outcome: str
    post_surviving_hypothesis_ids: tuple[str, ...]
    competing_hypothesis_count: int
    competing_hypothesis_summaries: tuple[OrgCompetingHypothesisHandoverSummary, ...]
    open_question_count: int
    post_verification_zone1_digest: str
    zone1_prefix_digest: str
    verification_time: int
    clock_domain: str
    closure_digest: str
    follow_up_auto_authorized: Literal[False] = False
    retroactive_hypothesis_authenticated: Literal[False] = False
    evidence_authenticated: Literal[False] = False
    attribution_established: Literal[False] = False
    tool_execution_granted: Literal[False] = False
    action_authorized: Literal[False] = False
    runtime_executed: Literal[False] = False


@dataclass(frozen=True, slots=True)
class OrgTicketRevocationSpec:
    """Signed-attestation request to revoke an unredeemed handoff ticket (Slice 86)."""

    revocation_id: str
    ticket_digest: str
    envelope_digest: str
    revoker_id: str
    revoker_role: Literal[
        "model-proposal", "operator-draft", "observed-fact", "signed-attestation"
    ] = "signed-attestation"
    clock_domain: str = "org.bitemporal.epoch-sec.v1"
    revoked_at: int = 0
    reason_code: str = "operator-revoked"
    signature_ref: str = ""
    summary: str = ""
    revocation_digest: str = ""

    def to_wire_dict(self) -> dict[str, Any]:
        out: dict[str, Any] = {
            "revocation_id": self.revocation_id,
            "ticket_digest": self.ticket_digest,
            "envelope_digest": self.envelope_digest,
            "revoker_id": self.revoker_id,
            "revoker_role": self.revoker_role,
            "clock_domain": self.clock_domain,
            "revoked_at": int(self.revoked_at),
            "reason_code": self.reason_code,
            "signature_ref": self.signature_ref,
            "summary": self.summary,
        }
        if self.revocation_digest:
            out["revocation_digest"] = self.revocation_digest
        return out


@dataclass(frozen=True, slots=True)
class OrgTicketRevocationLedgerEntry:
    """Durable append-only SQLite WAL ticket revocation ledger entry (Slice 86)."""

    revocation_id: str
    revocation_digest: str
    ticket_digest: str
    envelope_digest: str
    revoker_id: str
    clock_domain: str
    revoked_at: int
    reason_code: str
    signature_ref: str = ""
    summary: str = ""


@dataclass(frozen=True, slots=True)
class OrgTicketRevocationResult:
    """Result of evaluating a handoff ticket revocation against SQLite WAL (Slice 86)."""

    status: Literal["revoked", "idempotent-replay", "rejected"]
    rejection_reasons: tuple[str, ...]
    changed: bool
    revocation_ledger_before_count: int
    revocation_ledger_after_count: int
    revocation_entry: OrgTicketRevocationLedgerEntry | None
    redemption_ledger_count: int
    zone1_prefix_digest: str = ""
    follow_up_action_authorized: Literal[False] = False
    prior_redemption_erased: Literal[False] = False
    evidence_authenticated: Literal[False] = False
    attribution_established: Literal[False] = False
    tool_execution_granted: Literal[False] = False
    action_authorized: Literal[False] = False
    runtime_executed: Literal[False] = False


@dataclass(frozen=True, slots=True)
class OrgInvestigationAuditArchiveBundle:
    """Immutable cross-session investigation audit archive bundle (Slice 86)."""

    scope: Literal["hypothetical"]
    wal_mutated: Literal[False]
    archive_digest: str
    envelope_digest: str
    verdict_status: Literal["handoff-ready", "rejected"]
    ticket_digest: str
    approval_time: int
    expires_at: int
    audit_time: int
    lifecycle_state: Literal[
        "verified-closed",
        "reopened-for-regression",
        "revoked-before-redemption",
        "expired-unredeemed",
        "awaiting-redemption",
    ]
    redemption_status: Literal["redeemed", "idempotent-replay", "rejected"]
    redemption_count: int
    revocation_count: int
    verification_status: Literal[
        "verified-stable", "regression-reopen-required", "awaiting-redemption"
    ]
    reopen_reasons: tuple[str, ...]
    competing_hypothesis_count: int
    zone1_prefix_digest: str
    post_verification_closure: OrgPostExecutionVerificationClosure
    follow_up_auto_authorized: Literal[False] = False
    retroactive_hypothesis_authenticated: Literal[False] = False
    evidence_authenticated: Literal[False] = False
    attribution_established: Literal[False] = False
    tool_execution_granted: Literal[False] = False
    action_authorized: Literal[False] = False
    runtime_executed: Literal[False] = False

    def to_claimed_wire_dict(self) -> dict[str, Any]:
        """Serialize to the canonical wire surface consumed by Slice 87 verify/diff RPCs."""
        return {
            "archive_digest": self.archive_digest,
            "envelope_digest": self.envelope_digest,
            "verdict_status": self.verdict_status,
            "ticket_digest": self.ticket_digest,
            "approval_time": self.approval_time,
            "expires_at": self.expires_at,
            "audit_time": self.audit_time,
            "lifecycle_state": self.lifecycle_state,
            "redemption_status": self.redemption_status,
            "redemption_count": self.redemption_count,
            "revocation_count": self.revocation_count,
            "verification_status": self.verification_status,
            "competing_hypothesis_count": self.competing_hypothesis_count,
            "zone1_prefix_digest": self.zone1_prefix_digest,
            "favored_path_collapsed": False,
            "action_authorized": self.action_authorized,
            "follow_up_auto_authorized": self.follow_up_auto_authorized,
            "retroactive_hypothesis_authenticated": self.retroactive_hypothesis_authenticated,
            "runtime_executed": self.runtime_executed,
            "wal_mutated": self.wal_mutated,
            "evidence_authenticated": self.evidence_authenticated,
            "attribution_established": self.attribution_established,
            "tool_execution_granted": self.tool_execution_granted,
            "authorizes_effect": False,
            "destructive_auto_authorized": False,
            "scope": self.scope,
        }


@dataclass(frozen=True, slots=True)
class OrgAuditArchiveVerificationReport:
    """Read-only offline audit archive integrity & cold-replay verification report (Slice 87)."""

    scope: Literal["hypothetical"]
    wal_mutated: Literal[False]
    report_digest: str
    status: Literal["verified-authentic", "tampered-or-drifted"]
    tamper_reasons: tuple[str, ...]
    claimed_archive_digest: str
    recomputed_archive_digest: str
    envelope_digest: str
    zone1_zero_drift: bool
    competing_hypotheses_preserved: bool
    zero_authority_verified: bool
    zone1_prefix_digest: str
    follow_up_auto_authorized: Literal[False] = False
    retroactive_hypothesis_authenticated: Literal[False] = False
    evidence_authenticated: Literal[False] = False
    attribution_established: Literal[False] = False
    tool_execution_granted: Literal[False] = False
    action_authorized: Literal[False] = False
    runtime_executed: Literal[False] = False


@dataclass(frozen=True, slots=True)
class OrgAuditArchiveCustodyDiff:
    """Read-only cross-session multi-archive chain-of-custody diff report (Slice 87)."""

    scope: Literal["hypothetical"]
    wal_mutated: Literal[False]
    diff_digest: str
    diff_kind: Literal[
        "identical-replay",
        "monotone-lifecycle-advance",
        "regression-reopened",
        "custody-divergence",
    ]
    divergence_reasons: tuple[str, ...]
    before_archive_digest: str
    after_archive_digest: str
    envelope_digest: str
    before_lifecycle: Literal[
        "verified-closed",
        "reopened-for-regression",
        "revoked-before-redemption",
        "expired-unredeemed",
        "awaiting-redemption",
    ]
    after_lifecycle: Literal[
        "verified-closed",
        "reopened-for-regression",
        "revoked-before-redemption",
        "expired-unredeemed",
        "awaiting-redemption",
    ]
    redemption_delta: int
    revocation_delta: int
    zone1_zero_drift: bool
    monotone_ledger_counters: bool
    follow_up_auto_authorized: Literal[False] = False
    retroactive_hypothesis_authenticated: Literal[False] = False
    evidence_authenticated: Literal[False] = False
    attribution_established: Literal[False] = False
    tool_execution_granted: Literal[False] = False
    action_authorized: Literal[False] = False
    runtime_executed: Literal[False] = False


@dataclass(frozen=True, slots=True)
class OrgAuditArchiveSealEntry:
    """Single immutable hash-chained cross-session audit archive seal entry (Slice 88)."""

    seal_id: str
    seq_index: int
    prev_seal_digest: str
    seal_digest: str
    archive_digest: str
    envelope_digest: str
    custody_transition: str
    sealed_at: int
    lifecycle_state: str
    zone1_prefix_digest: str


@dataclass(frozen=True, slots=True)
class OrgAuditSealAppendResult:
    """Deterministic result of appending an audit archive to the chained WAL seal ledger (Slice 88)."""

    scope: Literal["hypothetical"]
    wal_mutated: Literal[False]
    status: Literal["sealed-appended", "idempotent-replay", "rejected"]
    reject_reasons: tuple[str, ...]
    ledger_before_count: int
    ledger_after_count: int
    head_seal_digest: str
    custody_transition: str
    chain_valid: bool
    chain_entry_count: int
    verification_status: str
    appended_entry: OrgAuditArchiveSealEntry | None
    zone1_prefix_digest: str
    follow_up_auto_authorized: Literal[False] = False
    retroactive_hypothesis_authenticated: Literal[False] = False
    evidence_authenticated: Literal[False] = False
    attribution_established: Literal[False] = False
    tool_execution_granted: Literal[False] = False
    action_authorized: Literal[False] = False
    runtime_executed: Literal[False] = False


@dataclass(frozen=True, slots=True)
class OrgIndependentAuditorAttestationSpec:
    """Independent auditor attestation bound to a sealed audit archive entry (Slice 88)."""

    attestation_id: str
    auditor_id: str
    verified_seal_digest: str
    verified_archive_digest: str
    verified_envelope_digest: str
    clock_domain: str = "org.bitemporal.epoch-sec.v1"
    signed_at: int = 0
    auditor_role: str = "signed-attestation"
    attestation_digest: str = ""
    action_authorized: bool = False

    def to_wire_dict(self) -> dict[str, Any]:
        out: dict[str, Any] = {
            "attestation_id": self.attestation_id,
            "auditor_id": self.auditor_id,
            "auditor_role": self.auditor_role,
            "verified_seal_digest": self.verified_seal_digest,
            "verified_archive_digest": self.verified_archive_digest,
            "verified_envelope_digest": self.verified_envelope_digest,
            "clock_domain": self.clock_domain,
            "signed_at": int(self.signed_at),
            "action_authorized": bool(self.action_authorized),
        }
        if self.attestation_digest:
            out["attestation_digest"] = self.attestation_digest
        return out


@dataclass(frozen=True, slots=True)
class OrgAuditorAttestationRecordResult:
    """Result of recording an independent auditor attestation into the durable WAL (Slice 88)."""

    scope: Literal["hypothetical"]
    wal_mutated: Literal[False]
    status: Literal["recorded", "idempotent-replay", "rejected"]
    changed: bool
    reject_reasons: tuple[str, ...]
    ledger_before_count: int
    ledger_after_count: int
    attestation_id: str
    attestation_digest: str
    auditor_id: str
    verified_seal_digest: str
    target_clock_domain: str
    evidence_authenticated: Literal[False] = False
    attribution_established: Literal[False] = False
    tool_execution_granted: Literal[False] = False
    action_authorized: Literal[False] = False
    runtime_executed: Literal[False] = False


@dataclass(frozen=True, slots=True)
class OrgAuditorQuorumVerdict:
    """Read-only multi-auditor independent attestation quorum verdict (Slice 88)."""

    scope: Literal["hypothetical"]
    wal_mutated: Literal[False]
    status: Literal["quorum-reached", "quorum-pending", "quorum-rejected"]
    required_quorum: int
    distinct_valid_auditors: tuple[str, ...]
    distinct_valid_auditor_count: int
    hard_reject_reasons: tuple[str, ...]
    excluded_reasons: tuple[str, ...]
    target_seal_digest: str
    target_archive_digest: str
    target_envelope_digest: str
    target_clock_domain: str
    quorum_digest: str
    persisted_attestation_count: int
    extra_attestation_count: int
    seal_chain_valid: bool
    seal_chain_length: int
    follow_up_auto_authorized: Literal[False] = False
    retroactive_hypothesis_authenticated: Literal[False] = False
    evidence_authenticated: Literal[False] = False
    attribution_established: Literal[False] = False
    tool_execution_granted: Literal[False] = False
    action_authorized: Literal[False] = False
    runtime_executed: Literal[False] = False


@dataclass(frozen=True, slots=True)
class OrgAuditQuorumCertificate:
    """Self-contained portable cross-workspace audit quorum certificate bundle (Slice 89)."""

    scope: Literal["hypothetical"]
    wal_mutated: Literal[False]
    certificate_id: str
    workspace_id: str
    target_seal_digest: str
    target_clock_domain: str
    required_quorum: int
    seal_chain: tuple[dict[str, Any], ...]
    attestations: tuple[dict[str, Any], ...]
    claimed_chain_valid: bool
    claimed_quorum_status: Literal["quorum-reached", "quorum-pending", "quorum-rejected"]
    claimed_valid_auditor_count: int
    claimed_certificate_digest: str
    exported_at: int
    seal_chain_length: int
    persisted_attestation_count: int
    raw_wire_certificate: dict[str, Any]
    follow_up_auto_authorized: Literal[False] = False
    retroactive_hypothesis_authenticated: Literal[False] = False
    evidence_authenticated: Literal[False] = False
    attribution_established: Literal[False] = False
    tool_execution_granted: Literal[False] = False
    action_authorized: Literal[False] = False
    runtime_executed: Literal[False] = False

    def to_wire_dict(self) -> dict[str, Any]:
        return dict(self.raw_wire_certificate)


@dataclass(frozen=True, slots=True)
class OrgAuditCertificateVerificationReport:
    """Zero-WAL offline verification report for a portable audit quorum certificate (Slice 89)."""

    scope: Literal["hypothetical"]
    wal_mutated: Literal[False]
    offline_zero_wal: Literal[True]
    status: Literal["certificate-valid", "certificate-invalid"]
    violations: tuple[str, ...]
    certificate_id: str
    workspace_id: str
    target_seal_digest: str
    target_clock_domain: str
    recomputed_chain_valid: bool
    recomputed_quorum_status: Literal["quorum-reached", "quorum-pending", "quorum-rejected"]
    recomputed_distinct_valid_auditors: tuple[str, ...]
    recomputed_distinct_valid_auditor_count: int
    recomputed_certificate_digest: str
    follow_up_auto_authorized: Literal[False] = False
    retroactive_hypothesis_authenticated: Literal[False] = False
    evidence_authenticated: Literal[False] = False
    attribution_established: Literal[False] = False
    tool_execution_granted: Literal[False] = False
    action_authorized: Literal[False] = False
    runtime_executed: Literal[False] = False


@dataclass(frozen=True, slots=True)
class OrgFederatedAuditPortfolioReport:
    """Zero-WAL offline federated multi-workspace audit certificate portfolio report (Slice 89)."""

    scope: Literal["hypothetical"]
    wal_mutated: Literal[False]
    offline_zero_wal: Literal[True]
    status: Literal["all-certificates-verified", "portfolio-rejected"]
    violations: tuple[str, ...]
    expected_clock_domain: str
    certificate_count: int
    verified_certificate_count: int
    failed_certificate_count: int
    distinct_workspace_ids: tuple[str, ...]
    certificate_reports: tuple[OrgAuditCertificateVerificationReport, ...]
    follow_up_auto_authorized: Literal[False] = False
    retroactive_hypothesis_authenticated: Literal[False] = False
    evidence_authenticated: Literal[False] = False
    attribution_established: Literal[False] = False
    tool_execution_granted: Literal[False] = False
    action_authorized: Literal[False] = False
    runtime_executed: Literal[False] = False


@dataclass(frozen=True, slots=True)
class OrgAuditorKeyEpochSpec:
    """Auditor signing key-rotation epoch entry for offline CRL verification (Slice 90)."""

    auditor_id: str
    status: Literal["active", "rotated-out", "compromised-revoked"]
    valid_from: int
    valid_until: int
    key_epoch: int = 1

    def to_wire_dict(self) -> dict[str, Any]:
        return {
            "auditor_id": self.auditor_id,
            "key_epoch": self.key_epoch,
            "status": self.status,
            "valid_from": self.valid_from,
            "valid_until": self.valid_until,
        }


@dataclass(frozen=True, slots=True)
class OrgCertificateRevocationSpec:
    """Certificate revocation entry for offline CRL verification (Slice 90)."""

    revocation_id: str
    revoker_role: Literal["model-proposal", "operator-draft", "observed-fact", "signed-attestation"]
    target_certificate_id: str
    target_certificate_digest: str
    revoked_at: int = 0

    def to_wire_dict(self) -> dict[str, Any]:
        return {
            "revocation_id": self.revocation_id,
            "revoker_role": self.revoker_role,
            "target_certificate_id": self.target_certificate_id,
            "target_certificate_digest": self.target_certificate_digest,
            "revoked_at": self.revoked_at,
        }


@dataclass(frozen=True, slots=True)
class OrgAuditRevocationPolicySpec:
    """Offline-portable CRL & key-rotation epoch policy bundle (Slice 90)."""

    policy_id: str
    policy_clock_domain: str = "org.bitemporal.epoch-sec.v1"
    evaluation_time: int = 0
    key_epochs: tuple[OrgAuditorKeyEpochSpec | Mapping[str, Any], ...] = ()
    revocations: tuple[OrgCertificateRevocationSpec | Mapping[str, Any], ...] = ()

    def to_wire_dict(self) -> dict[str, Any]:
        return {
            "policy_id": self.policy_id,
            "policy_clock_domain": self.policy_clock_domain,
            "evaluation_time": self.evaluation_time,
            "key_epochs": [
                k.to_wire_dict() if isinstance(k, OrgAuditorKeyEpochSpec) else dict(k)
                for k in self.key_epochs
            ],
            "revocations": [
                r.to_wire_dict() if isinstance(r, OrgCertificateRevocationSpec) else dict(r)
                for r in self.revocations
            ],
        }


@dataclass(frozen=True, slots=True)
class OrgRevocationAwareCertificateReport:
    """Zero-WAL offline CRL + key-epoch verification report for one certificate (Slice 90)."""

    scope: Literal["hypothetical"]
    wal_mutated: Literal[False]
    offline_zero_wal: Literal[True]
    status: Literal["valid-unrevoked", "revoked-or-invalid"]
    violations: tuple[str, ...]
    certificate_id: str
    workspace_id: str
    policy_id: str
    policy_clock_domain: str
    base_status: Literal["certificate-valid", "certificate-invalid"]
    explicitly_revoked: bool
    matched_revocation_ids: tuple[str, ...]
    ignored_untrusted_revocation_count: int
    compromised_auditor_ids: tuple[str, ...]
    excluded_by_crl_attestation_count: int
    post_crl_quorum_status: Literal["quorum-reached", "quorum-pending", "quorum-rejected"]
    post_crl_distinct_valid_auditors: tuple[str, ...]
    post_crl_distinct_valid_auditor_count: int
    follow_up_auto_authorized: Literal[False] = False
    retroactive_hypothesis_authenticated: Literal[False] = False
    evidence_authenticated: Literal[False] = False
    attribution_established: Literal[False] = False
    tool_execution_granted: Literal[False] = False
    action_authorized: Literal[False] = False
    runtime_executed: Literal[False] = False


@dataclass(frozen=True, slots=True)
class OrgRevocationAwareFederatedPortfolioReport:
    """Zero-WAL offline CRL-aware federated multi-workspace portfolio report (Slice 90)."""

    scope: Literal["hypothetical"]
    wal_mutated: Literal[False]
    offline_zero_wal: Literal[True]
    status: Literal["all-certificates-valid-unrevoked", "portfolio-rejected-by-crl"]
    violations: tuple[str, ...]
    policy_id: str
    expected_clock_domain: str
    base_portfolio_status: Literal["all-certificates-verified", "portfolio-rejected"]
    total_certificate_count: int
    verified_unrevoked_count: int
    revoked_or_invalid_count: int
    verified_workspace_ids: tuple[str, ...]
    failed_workspace_ids: tuple[str, ...]
    certificate_crl_reports: tuple[OrgRevocationAwareCertificateReport, ...]
    follow_up_auto_authorized: Literal[False] = False
    retroactive_hypothesis_authenticated: Literal[False] = False
    evidence_authenticated: Literal[False] = False
    attribution_established: Literal[False] = False
    tool_execution_granted: Literal[False] = False
    action_authorized: Literal[False] = False
    runtime_executed: Literal[False] = False


@dataclass(frozen=True, slots=True)
class OrgCrlSnapshotEntrySpec:
    """One content-addressed CRL snapshot entry in a monotonic CRL chain (Slice 91)."""

    snapshot_id: str
    policy: OrgAuditRevocationPolicySpec | Mapping[str, Any]
    published_at: int = 0
    crl_seq_index: int = 0
    prev_snapshot_digest: str | None = None
    snapshot_digest: str | None = None

    def to_wire_dict(self) -> dict[str, Any]:
        pol_wire = (
            self.policy.to_wire_dict()
            if isinstance(self.policy, OrgAuditRevocationPolicySpec)
            else dict(self.policy)
        )
        out: dict[str, Any] = {
            "snapshot_id": self.snapshot_id,
            "crl_seq_index": self.crl_seq_index,
            "prev_snapshot_digest": self.prev_snapshot_digest,
            "published_at": self.published_at,
            "policy": pol_wire,
        }
        if self.snapshot_digest is not None:
            out["snapshot_digest"] = self.snapshot_digest
        return out


@dataclass(frozen=True, slots=True)
class OrgCrlIssuerAttestationSpec:
    """Signed attestation by an independent CRL issuer endorsing a CRL head digest (Slice 91)."""

    attestation_id: str
    issuer_id: str
    issuer_role: Literal["model-proposal", "operator-draft", "observed-fact", "signed-attestation"]
    signed_snapshot_digest: str
    clock_domain: str = "org.bitemporal.epoch-sec.v1"
    signed_at: int = 0

    def to_wire_dict(self) -> dict[str, Any]:
        return {
            "attestation_id": self.attestation_id,
            "issuer_id": self.issuer_id,
            "issuer_role": self.issuer_role,
            "signed_snapshot_digest": self.signed_snapshot_digest,
            "clock_domain": self.clock_domain,
            "signed_at": self.signed_at,
        }


@dataclass(frozen=True, slots=True)
class OrgCrlFreshnessPolicySpec:
    """Anti-rollback & bounded freshness policy enforced offline by the verifier (Slice 91)."""

    verifier_now: int
    max_crl_age: int
    target_clock_domain: str = "org.bitemporal.epoch-sec.v1"
    min_crl_seq_index: int = 0
    required_issuer_quorum: int = 1

    def to_wire_dict(self) -> dict[str, Any]:
        return {
            "target_clock_domain": self.target_clock_domain,
            "verifier_now": self.verifier_now,
            "max_crl_age": self.max_crl_age,
            "min_crl_seq_index": self.min_crl_seq_index,
            "required_issuer_quorum": self.required_issuer_quorum,
        }


@dataclass(frozen=True, slots=True)
class OrgCrlSnapshotChainAppendResult:
    """Result of zero-WAL pure canonical CRL snapshot chain append (Slice 91)."""

    offline_zero_wal: Literal[True]
    crl_snapshot_chain: tuple[dict[str, Any], ...]
    head_snapshot_id: str
    head_crl_seq_index: int
    head_snapshot_digest: str
    chain_length: int
    crl_chain_valid: bool
    wal_mutated: Literal[False] = False
    follow_up_auto_authorized: Literal[False] = False
    retroactive_hypothesis_authenticated: Literal[False] = False
    evidence_authenticated: Literal[False] = False
    attribution_established: Literal[False] = False
    tool_execution_granted: Literal[False] = False
    action_authorized: Literal[False] = False
    runtime_executed: Literal[False] = False


@dataclass(frozen=True, slots=True)
class OrgFreshnessVerifiedCertificateReport:
    """Zero-WAL offline CRL-chain + freshness-fenced certificate verification report (Slice 91)."""

    scope: Literal["hypothetical"]
    wal_mutated: Literal[False]
    offline_zero_wal: Literal[True]
    status: Literal["valid-fresh-unrevoked", "rejected-by-crl-chain-or-freshness"]
    violations: tuple[str, ...]
    certificate_id: str
    workspace_id: str
    target_clock_domain: str
    head_snapshot_id: str | None
    head_crl_seq_index: int | None
    head_published_at: int | None
    crl_age: int | None
    crl_chain_valid: bool
    issuer_quorum_reached: bool
    distinct_valid_issuers: tuple[str, ...]
    distinct_valid_issuer_count: int
    crl_report_status: Literal["valid-unrevoked", "revoked-or-invalid"] | None
    crl_report: OrgRevocationAwareCertificateReport | None
    follow_up_auto_authorized: Literal[False] = False
    retroactive_hypothesis_authenticated: Literal[False] = False
    evidence_authenticated: Literal[False] = False
    attribution_established: Literal[False] = False
    tool_execution_granted: Literal[False] = False
    action_authorized: Literal[False] = False
    runtime_executed: Literal[False] = False


@dataclass(frozen=True, slots=True)
class OrgFreshnessVerifiedFederatedPortfolioReport:
    """Zero-WAL offline CRL-chain + freshness-fenced federated portfolio report (Slice 91)."""

    scope: Literal["hypothetical"]
    wal_mutated: Literal[False]
    offline_zero_wal: Literal[True]
    status: Literal[
        "all-certificates-fresh-valid-unrevoked",
        "portfolio-rejected-by-crl-chain-or-freshness",
    ]
    violations: tuple[str, ...]
    target_clock_domain: str
    head_snapshot_id: str | None
    head_crl_seq_index: int | None
    head_published_at: int | None
    crl_age: int | None
    crl_chain_valid: bool
    issuer_quorum_reached: bool
    distinct_valid_issuers: tuple[str, ...]
    distinct_valid_issuer_count: int
    verified_unrevoked_count: int
    revoked_or_invalid_count: int
    portfolio_status: Literal["all-certificates-valid-unrevoked", "portfolio-rejected-by-crl"] | None
    follow_up_auto_authorized: Literal[False] = False
    retroactive_hypothesis_authenticated: Literal[False] = False
    evidence_authenticated: Literal[False] = False
    attribution_established: Literal[False] = False
    tool_execution_granted: Literal[False] = False
    action_authorized: Literal[False] = False
    runtime_executed: Literal[False] = False


@dataclass(frozen=True, slots=True)
class OrgCrlCheckpointAnchorSpec:
    """Signed CRL checkpoint anchor summarizing a genesis-to-k CRL chain prefix (Slice 92)."""

    checkpoint_id: str
    anchor_snapshot_id: str
    anchor_seq_index: int
    anchor_snapshot_digest: str
    anchor_published_at: int
    anchor_policy: OrgAuditRevocationPolicySpec | Mapping[str, Any]
    checkpoint_digest: str | None = None

    def to_wire_dict(self) -> dict[str, Any]:
        pol_wire = (
            self.anchor_policy.to_wire_dict()
            if isinstance(self.anchor_policy, OrgAuditRevocationPolicySpec)
            else dict(self.anchor_policy)
        )
        out: dict[str, Any] = {
            "checkpoint_id": self.checkpoint_id,
            "anchor_snapshot_id": self.anchor_snapshot_id,
            "anchor_seq_index": self.anchor_seq_index,
            "anchor_snapshot_digest": self.anchor_snapshot_digest,
            "anchor_published_at": self.anchor_published_at,
            "anchor_policy": pol_wire,
        }
        if self.checkpoint_digest is not None:
            out["checkpoint_digest"] = self.checkpoint_digest
        return out


@dataclass(frozen=True, slots=True)
class OrgCrlCompactionPolicySpec:
    """Offline bounded-window CRL compaction & freshness policy (Slice 92)."""

    freshness_policy: OrgCrlFreshnessPolicySpec | Mapping[str, Any]
    required_checkpoint_quorum: int = 1
    max_suffix_window_length: int = 0

    def to_wire_dict(self) -> dict[str, Any]:
        fp_wire = (
            self.freshness_policy.to_wire_dict()
            if isinstance(self.freshness_policy, OrgCrlFreshnessPolicySpec)
            else dict(self.freshness_policy)
        )
        return {
            "freshness_policy": fp_wire,
            "required_checkpoint_quorum": self.required_checkpoint_quorum,
            "max_suffix_window_length": self.max_suffix_window_length,
        }


@dataclass(frozen=True, slots=True)
class OrgCompactedCrlWindowBundleResult:
    """Result of zero-WAL canonical CRL chain compaction into checkpoint + suffix window (Slice 92)."""

    scope: Literal["hypothetical"]
    wal_mutated: Literal[False]
    offline_zero_wal: Literal[True]
    checkpoint: dict[str, Any]
    suffix_chain: tuple[dict[str, Any], ...]
    original_chain_length: int
    compacted_suffix_length: int
    pruned_prefix_count: int
    compacted_window_valid: bool
    follow_up_auto_authorized: Literal[False] = False
    retroactive_hypothesis_authenticated: Literal[False] = False
    evidence_authenticated: Literal[False] = False
    attribution_established: Literal[False] = False
    tool_execution_granted: Literal[False] = False
    action_authorized: Literal[False] = False
    runtime_executed: Literal[False] = False


@dataclass(frozen=True, slots=True)
class OrgCompactedCrlCertificateReport:
    """Zero-WAL offline checkpoint-anchored bounded-window certificate verification report (Slice 92)."""

    scope: Literal["hypothetical"]
    wal_mutated: Literal[False]
    offline_zero_wal: Literal[True]
    status: Literal[
        "valid-compacted-fresh-unrevoked",
        "rejected-by-compacted-crl-or-freshness",
    ]
    violations: tuple[str, ...]
    certificate_id: str
    workspace_id: str
    checkpoint_id: str
    anchor_seq_index: int
    head_snapshot_id: str
    head_crl_seq_index: int
    head_published_at: int
    suffix_length: int
    max_suffix_window_length: int
    crl_age: int
    checkpoint_valid: bool
    checkpoint_quorum_reached: bool
    distinct_checkpoint_issuers: tuple[str, ...]
    distinct_checkpoint_issuer_count: int
    window_bounded: bool
    suffix_chain_valid: bool
    head_issuer_quorum_reached: bool
    distinct_head_issuers: tuple[str, ...]
    distinct_head_issuer_count: int
    crl_report_status: Literal["valid-unrevoked", "rejected-by-crl-or-key-epoch", "revoked-or-invalid"]
    crl_report: OrgRevocationAwareCertificateReport
    follow_up_auto_authorized: Literal[False] = False
    retroactive_hypothesis_authenticated: Literal[False] = False
    evidence_authenticated: Literal[False] = False
    attribution_established: Literal[False] = False
    tool_execution_granted: Literal[False] = False
    action_authorized: Literal[False] = False
    runtime_executed: Literal[False] = False


@dataclass(frozen=True, slots=True)
class OrgCompactedCrlFederatedPortfolioReport:
    """Zero-WAL offline checkpoint-anchored bounded-window federated portfolio report (Slice 92)."""

    scope: Literal["hypothetical"]
    wal_mutated: Literal[False]
    offline_zero_wal: Literal[True]
    status: Literal[
        "all-certificates-compacted-fresh-valid-unrevoked",
        "portfolio-rejected-by-compacted-crl-or-freshness",
    ]
    violations: tuple[str, ...]
    target_clock_domain: str
    checkpoint_id: str
    anchor_seq_index: int
    head_snapshot_id: str
    head_crl_seq_index: int
    head_published_at: int
    suffix_length: int
    max_suffix_window_length: int
    crl_age: int
    checkpoint_valid: bool
    checkpoint_quorum_reached: bool
    distinct_checkpoint_issuers: tuple[str, ...]
    distinct_checkpoint_issuer_count: int
    window_bounded: bool
    suffix_chain_valid: bool
    head_issuer_quorum_reached: bool
    distinct_head_issuers: tuple[str, ...]
    distinct_head_issuer_count: int
    verified_unrevoked_count: int
    revoked_or_invalid_count: int
    portfolio_status: str
    follow_up_auto_authorized: Literal[False] = False
    retroactive_hypothesis_authenticated: Literal[False] = False
    evidence_authenticated: Literal[False] = False
    attribution_established: Literal[False] = False
    tool_execution_granted: Literal[False] = False
    action_authorized: Literal[False] = False
    runtime_executed: Literal[False] = False


@dataclass(frozen=True, slots=True)
class OrgCrlIssuerKeyEpochSpec:
    """CRL-issuer key-epoch registry entry for multi-epoch checkpoint relay (Slice 93)."""

    issuer_id: str
    status: Literal["active", "rotated-out", "compromised-revoked"]
    key_epoch: int = 1
    valid_from: int = 0
    valid_until: int = 0

    def to_wire_dict(self) -> dict[str, Any]:
        return {
            "issuer_id": self.issuer_id,
            "key_epoch": self.key_epoch,
            "status": self.status,
            "valid_from": self.valid_from,
            "valid_until": self.valid_until,
        }


@dataclass(frozen=True, slots=True)
class OrgCrlCheckpointRelayLinkSpec:
    """Signed checkpoint-to-checkpoint relay hop across CRL-issuer key rotations (Slice 93)."""

    link_id: str
    prev_checkpoint_digest: str
    next_checkpoint: OrgCrlCheckpointAnchorSpec | Mapping[str, Any]
    relay_attestations: Sequence[OrgCrlIssuerAttestationSpec | Mapping[str, Any]]
    relay_link_digest: str | None = None

    def to_wire_dict(self) -> dict[str, Any]:
        next_wire = (
            self.next_checkpoint.to_wire_dict()
            if isinstance(self.next_checkpoint, OrgCrlCheckpointAnchorSpec)
            else dict(self.next_checkpoint)
        )
        wire: dict[str, Any] = {
            "link_id": self.link_id,
            "prev_checkpoint_digest": self.prev_checkpoint_digest,
            "next_checkpoint": next_wire,
            "relay_attestations": [
                a.to_wire_dict() if isinstance(a, OrgCrlIssuerAttestationSpec) else dict(a)
                for a in self.relay_attestations
            ],
        }
        if self.relay_link_digest is not None:
            wire["relay_link_digest"] = self.relay_link_digest
        return wire


@dataclass(frozen=True, slots=True)
class OrgCrlRelayPolicySpec:
    """Offline multi-epoch chained checkpoint relay & key-rotation policy (Slice 93)."""

    compaction_policy: OrgCrlCompactionPolicySpec | Mapping[str, Any]
    required_relay_quorum: int = 1
    max_relay_hops: int = 0

    def to_wire_dict(self) -> dict[str, Any]:
        cp_wire = (
            self.compaction_policy.to_wire_dict()
            if isinstance(self.compaction_policy, OrgCrlCompactionPolicySpec)
            else dict(self.compaction_policy)
        )
        return {
            "compaction_policy": cp_wire,
            "required_relay_quorum": self.required_relay_quorum,
            "max_relay_hops": self.max_relay_hops,
        }


@dataclass(frozen=True, slots=True)
class OrgCrlRelayLinkResult:
    """Result of zero-WAL canonical checkpoint relay link creation (Slice 93)."""

    scope: Literal["hypothetical"]
    wal_mutated: Literal[False]
    offline_zero_wal: Literal[True]
    link_id: str
    prev_checkpoint_digest: str
    next_checkpoint: dict[str, Any]
    relay_link_digest: str
    relay_attestations: tuple[dict[str, Any], ...]
    follow_up_auto_authorized: Literal[False] = False
    retroactive_hypothesis_authenticated: Literal[False] = False
    evidence_authenticated: Literal[False] = False
    attribution_established: Literal[False] = False
    tool_execution_granted: Literal[False] = False
    action_authorized: Literal[False] = False
    runtime_executed: Literal[False] = False

    def to_wire_dict(self) -> dict[str, Any]:
        return {
            "link_id": self.link_id,
            "prev_checkpoint_digest": self.prev_checkpoint_digest,
            "next_checkpoint": dict(self.next_checkpoint),
            "relay_link_digest": self.relay_link_digest,
            "relay_attestations": [dict(a) for a in self.relay_attestations],
        }


@dataclass(frozen=True, slots=True)
class OrgRelayCrlCertificateReport:
    """Zero-WAL offline chained-checkpoint-relay & key-epoch-fenced certificate report (Slice 93)."""

    scope: Literal["hypothetical"]
    wal_mutated: Literal[False]
    offline_zero_wal: Literal[True]
    status: Literal[
        "valid-relay-fresh-unrevoked",
        "rejected-by-relay-crl-or-key-epoch",
    ]
    violations: tuple[str, ...]
    certificate_id: str
    workspace_id: str
    trust_anchor_checkpoint_id: str
    final_checkpoint_id: str
    relay_hop_count: int
    max_relay_hops: int
    suffix_window_length: int
    max_suffix_window_length: int
    head_snapshot_id: str
    head_seq_index: int
    head_published_at: int
    head_snapshot_digest: str
    crl_age: int
    trust_anchor_valid: bool
    trust_anchor_quorum_reached: bool
    distinct_trust_anchor_issuers: tuple[str, ...]
    distinct_trust_anchor_issuer_count: int
    relay_hops_bounded: bool
    relay_chain_valid: bool
    suffix_window_bounded: bool
    suffix_chain_valid: bool
    head_issuer_quorum_reached: bool
    distinct_head_issuers: tuple[str, ...]
    distinct_head_issuer_count: int
    crl_report_status: str
    certificate_crl_report: OrgRevocationAwareCertificateReport
    follow_up_auto_authorized: Literal[False] = False
    retroactive_hypothesis_authenticated: Literal[False] = False
    evidence_authenticated: Literal[False] = False
    attribution_established: Literal[False] = False
    tool_execution_granted: Literal[False] = False
    action_authorized: Literal[False] = False
    runtime_executed: Literal[False] = False


@dataclass(frozen=True, slots=True)
class OrgRelayCrlFederatedPortfolioReport:
    """Zero-WAL offline chained-checkpoint-relay & key-epoch-fenced federated portfolio report (Slice 93)."""

    scope: Literal["hypothetical"]
    wal_mutated: Literal[False]
    offline_zero_wal: Literal[True]
    status: Literal[
        "all-certificates-relay-fresh-valid-unrevoked",
        "portfolio-rejected-by-relay-crl-or-key-epoch",
    ]
    violations: tuple[str, ...]
    target_clock_domain: str
    trust_anchor_checkpoint_id: str
    final_checkpoint_id: str
    relay_hop_count: int
    max_relay_hops: int
    suffix_window_length: int
    max_suffix_window_length: int
    head_snapshot_id: str
    head_seq_index: int
    head_published_at: int
    head_snapshot_digest: str
    crl_age: int
    trust_anchor_valid: bool
    trust_anchor_quorum_reached: bool
    distinct_trust_anchor_issuers: tuple[str, ...]
    distinct_trust_anchor_issuer_count: int
    relay_hops_bounded: bool
    relay_chain_valid: bool
    suffix_window_bounded: bool
    suffix_chain_valid: bool
    head_issuer_quorum_reached: bool
    distinct_head_issuers: tuple[str, ...]
    distinct_head_issuer_count: int
    verified_unrevoked_count: int
    revoked_or_invalid_count: int
    portfolio_status: str
    follow_up_auto_authorized: Literal[False] = False
    retroactive_hypothesis_authenticated: Literal[False] = False
    evidence_authenticated: Literal[False] = False
    attribution_established: Literal[False] = False
    tool_execution_granted: Literal[False] = False
    action_authorized: Literal[False] = False
    runtime_executed: Literal[False] = False


def _validate_drill_downs(
    drill_downs: Mapping[str, int] | None,
) -> dict[str, int]:
    if not drill_downs:
        return {}
    out: dict[str, int] = {}
    for raw_key, raw_depth in drill_downs.items():
        if not isinstance(raw_key, str) or not raw_key.strip():
            raise GraphEngineError(f"invalid-drill-down-key:{raw_key!r}")
        if (
            not isinstance(raw_depth, int)
            or isinstance(raw_depth, bool)
            or raw_depth < 0
            or raw_depth > 3
        ):
            raise GraphEngineError(
                f"invalid-drill-down-depth:{raw_key}={raw_depth!r}"
            )
        out[raw_key.strip()] = raw_depth
    return out


def validate_host_wire_response(
    exit_code: int, payload: Mapping[str, Any], *, expect_session_schema: bool = False
) -> bool:
    """Enforces Lean 4 Slice 67 Section 2 client non-escalation & exit-code homomorphism."""
    if not isinstance(payload, Mapping):
        raise GraphEngineError("wire-response-not-json-object")
    if bool(payload.get("action_authorized", False)) or bool(
        payload.get("action-authorized?", False)
    ):
        raise GraphEngineError("wire-authority-escalation-blocked")

    if "ok" in payload:
        ok_val = payload["ok"]
        if not isinstance(ok_val, bool):
            raise GraphEngineError("wire-ok-flag-not-boolean")
        if ok_val and exit_code != 0:
            raise GraphEngineError(f"wire-exit-code-inconsistent:ok=True,exit={exit_code}")
        if (not ok_val) and exit_code == 0:
            raise GraphEngineError("wire-exit-code-inconsistent:ok=False,exit=0")
        return ok_val

    if expect_session_schema:
        if exit_code != 0:
            raise GraphEngineError(
                f"wire-exit-code-inconsistent:session-missing-ok,exit={exit_code}"
            )
        if payload.get("schema") != "agentic-ai-lab.graph-engine.org-context-session-wire.v1":
            raise GraphEngineError("wire-session-schema-mismatch")
        return True

    raise GraphEngineError("wire-response-missing-ok-field")


def validate_rpc_frame(
    expected_id: str, frame: Mapping[str, Any]
) -> tuple[int, dict[str, Any]]:
    """Enforces Lean 4 Slice 68 Section 1 request-ID correlation & zero-escalation RPC framing."""
    if not isinstance(frame, Mapping):
        raise GraphEngineError("rpc-frame-not-json-object")
    if frame.get("schema") != "agentic-ai-lab.graph-engine.org-host-rpc-response.v1":
        raise GraphEngineError(f"rpc-frame-schema-mismatch:{frame.get('schema')}")
    if str(frame.get("id", "")) != expected_id:
        raise GraphEngineError(
            f"rpc-request-id-mismatch:expected={expected_id},got={frame.get('id')}"
        )
    exit_code_raw = frame.get("exit_code")
    if not isinstance(exit_code_raw, int) or isinstance(exit_code_raw, bool):
        raise GraphEngineError("rpc-frame-exit-code-not-int")
    validate_host_wire_response(exit_code_raw, frame)
    result = frame.get("result")
    if not isinstance(result, dict):
        raise GraphEngineError("rpc-frame-result-not-json-object")
    if bool(result.get("action_authorized", False)) or bool(
        result.get("action-authorized?", False)
    ):
        raise GraphEngineError("wire-authority-escalation-blocked")
    return exit_code_raw, result


def _default_repo_root() -> Path:
    return Path(__file__).resolve().parents[4]


def _build_gerbil_env(repo_root: Path) -> dict[str, str]:
    env = dict(os.environ)
    for var in (
        "SDKROOT",
        "DEVELOPER_DIR",
        "CPATH",
        "LIBRARY_PATH",
        "C_INCLUDE_PATH",
        "CPLUS_INCLUDE_PATH",
        "MACOSX_DEPLOYMENT_TARGET",
        "DYLD_LIBRARY_PATH",
        "DYLD_FALLBACK_LIBRARY_PATH",
    ):
        env.pop(var, None)
    gerbil_path = repo_root / ".gerbil"
    dev_lib = repo_root / "dev" / ".gerbil" / "lib"
    load_parts = [str(gerbil_path / "lib")]
    if dev_lib.exists():
        load_parts.append(str(dev_lib))
    load_parts.append(str(repo_root))
    env["GERBIL_PATH"] = str(gerbil_path)
    env["GERBIL_LOADPATH"] = ":".join(load_parts)
    return env


class OrgWorkspaceClient:
    """Thin typed Python client over the authoritative Gerbil Scheme Org-Context host.

    Supports both:
      - One-shot cold subprocess mode (default)
      - Persistent warm `serve-stdio` JSON-Lines session mode (`with OrgWorkspaceClient(...) as c:`
        or `persistent=True`), reusing the warm Gerbil runtime & Lean-proved SHA-256
        content-addressed contract memo while isolating SQLite WAL handles per request.
    """

    def __init__(
        self,
        repo_root: str | Path | None = None,
        *,
        timeout_seconds: float = 120.0,
        max_heap: str = "2G",
        persistent: bool = False,
    ) -> None:
        self.repo_root = Path(repo_root) if repo_root is not None else _default_repo_root()
        self.cli_script = self.repo_root / "dev" / "durable" / "org-context-host.ss"
        if not self.cli_script.exists():
            raise FileNotFoundError(
                f"Authoritative Org-Context CLI driver missing: {self.cli_script}"
            )
        self.timeout_seconds = timeout_seconds
        self.max_heap = max_heap
        self._proc: subprocess.Popen[str] | None = None
        self._rpc_seq: int = 0
        if persistent:
            self.open()

    @property
    def is_persistent_open(self) -> bool:
        return self._proc is not None and self._proc.poll() is None

    def open(self) -> OrgWorkspaceClient:
        if self.is_persistent_open:
            return self
        argv = [
            "gxi",
            f"-:max-heap={self.max_heap},debug=q",
            str(self.cli_script),
            "serve-stdio",
        ]
        self._proc = subprocess.Popen(
            argv,
            cwd=str(self.repo_root),
            env=_build_gerbil_env(self.repo_root),
            stdin=subprocess.PIPE,
            stdout=subprocess.PIPE,
            stderr=subprocess.PIPE,
            text=True,
            bufsize=1,
        )
        # Immediate readiness handshake over the warm JSONL pipe
        if not self.ping():
            self.close()
            raise GraphEngineError("serve-stdio-handshake-failed")
        return self

    def close(self) -> None:
        proc = self._proc
        self._proc = None
        if proc is None:
            return
        try:
            if proc.poll() is None and proc.stdin is not None:
                try:
                    self._rpc_seq += 1
                    frame = json.dumps({"id": f"req-{self._rpc_seq}", "command": "shutdown"})
                    proc.stdin.write(frame + "\n")
                    proc.stdin.flush()
                except OSError:
                    pass
                try:
                    proc.stdin.close()
                except OSError:
                    pass
                try:
                    proc.wait(timeout=5.0)
                except subprocess.TimeoutExpired:
                    proc.terminate()
                    try:
                        proc.wait(timeout=3.0)
                    except subprocess.TimeoutExpired:
                        proc.kill()
                        proc.wait(timeout=2.0)
        finally:
            for stream in (proc.stdin, proc.stdout, proc.stderr):
                if stream is not None:
                    try:
                        stream.close()
                    except OSError:
                        pass

    def __enter__(self) -> OrgWorkspaceClient:
        return self.open()

    def __exit__(self, exc_type: Any, exc: Any, tb: Any) -> None:
        self.close()

    def _invoke_rpc(self, request_obj: Mapping[str, Any]) -> tuple[int, dict[str, Any]]:
        if not self.is_persistent_open or self._proc is None:
            raise GraphEngineError("serve-stdio-not-open")
        assert self._proc.stdin is not None and self._proc.stdout is not None
        self._rpc_seq += 1
        req_id = f"req-{self._rpc_seq}"
        wire_req = dict(request_obj)
        wire_req["id"] = req_id
        self._proc.stdin.write(json.dumps(wire_req, sort_keys=True) + "\n")
        self._proc.stdin.flush()
        raw_line = self._proc.stdout.readline()
        if not raw_line:
            stderr_tail = ""
            if self._proc.stderr is not None:
                try:
                    stderr_tail = self._proc.stderr.read().strip()
                except OSError:
                    pass
            self.close()
            raise GraphEngineError(
                f"serve-stdio-unexpected-eof:{stderr_tail}"
            )
        try:
            frame = json.loads(raw_line)
        except json.JSONDecodeError as exc:
            self.close()
            raise GraphEngineError(f"serve-stdio-invalid-json:{exc}") from exc
        try:
            return validate_rpc_frame(req_id, frame)
        except GraphEngineError:
            self.close()
            raise

    def ping(self) -> bool:
        exit_code, result = self._invoke_rpc({"command": "ping"})
        return exit_code == 0 and bool(result.get("ready", False))

    def cache_stats(self) -> OrgCacheStats:
        """Queries live Tier-1/Tier-2 session cache & Orgize unit contract memo telemetry."""
        exit_code, result = self._invoke_rpc({"command": "cache-stats"})
        ok = validate_host_wire_response(exit_code, result)
        if not ok:
            raise GraphEngineError(
                f"org-context-cache-stats-rejected:{result.get('error', 'unknown')}"
            )
        return OrgCacheStats(
            ok=True,
            session_entries=int(result.get("session_entries", 0)),
            compiled_entries=int(result.get("compiled_entries", 0)),
            session_hits=int(result.get("session_hits", 0)),
            compiled_hits=int(result.get("compiled_hits", 0)),
            misses=int(result.get("misses", 0)),
            evictions=int(result.get("evictions", 0)),
            file_memo_entries=int(result.get("file_memo_entries", 0)),
            unit_memo_entries=int(result.get("unit_memo_entries", 0)),
            unit_memo_hits=int(result.get("unit_memo_hits", 0)),
            unit_memo_misses=int(result.get("unit_memo_misses", 0)),
            action_authorized=False,
        )

    def evict_cache(self, workspace_root: str | Path | None = None) -> int:
        """Evicts cached sessions for one workspace (isolated) or globally across the daemon."""
        req: dict[str, Any] = {"command": "evict-cache"}
        if workspace_root is not None:
            req["workspace_root"] = str(workspace_root)
        exit_code, result = self._invoke_rpc(req)
        ok = validate_host_wire_response(exit_code, result)
        if not ok:
            raise GraphEngineError(
                f"org-context-evict-cache-rejected:{result.get('error', 'unknown')}"
            )
        return int(result.get("evicted", 0))

    def for_workspace(
        self,
        workspace_root: str | Path,
        journal_db: str | Path | None = None,
    ) -> OrgBoundWorkspaceHandle:
        """Returns a lightweight workspace-bound handle sharing this warm daemon process."""
        return OrgBoundWorkspaceHandle(
            client=self,
            workspace_root=Path(workspace_root),
            journal_db=Path(journal_db) if journal_db is not None else None,
        )

    def send_raw_rpc_line(self, raw_line: str) -> dict[str, Any]:
        """Sends one raw line to an open `serve-stdio` host (for fault-isolation tests)."""
        if not self.is_persistent_open or self._proc is None:
            raise GraphEngineError("serve-stdio-not-open")
        assert self._proc.stdin is not None and self._proc.stdout is not None
        self._proc.stdin.write(raw_line.rstrip("\n") + "\n")
        self._proc.stdin.flush()
        resp_line = self._proc.stdout.readline()
        if not resp_line:
            self.close()
            raise GraphEngineError("serve-stdio-unexpected-eof-on-raw-line")
        frame = json.loads(resp_line)
        if not isinstance(frame, dict):
            raise GraphEngineError("serve-stdio-non-object-frame")
        return frame

    def _invoke_cli(self, *cli_args: str) -> tuple[int, dict[str, Any]]:
        argv = [
            "gxi",
            f"-:max-heap={self.max_heap},debug=q",
            str(self.cli_script),
            *cli_args,
        ]
        proc = subprocess.run(
            argv,
            cwd=str(self.repo_root),
            env=_build_gerbil_env(self.repo_root),
            capture_output=True,
            text=True,
            timeout=self.timeout_seconds,
            check=False,
        )
        raw_stdout = proc.stdout.strip()
        if not raw_stdout:
            raise GraphEngineError(
                f"org-context-host produced empty stdout (exit={proc.returncode}): {proc.stderr.strip()}"
            )
        try:
            parsed = json.loads(raw_stdout)
        except json.JSONDecodeError as exc:
            raise GraphEngineError(
                f"org-context-host emitted invalid JSON (exit={proc.returncode}): {exc}"
            ) from exc
        if not isinstance(parsed, dict):
            raise GraphEngineError("org-context-host emitted non-object JSON payload")
        return proc.returncode, parsed

    def _invoke_with_json_request(
        self,
        subcommand: str,
        workspace_root: str | Path,
        entry_rel_path: str,
        journal_db: str | Path,
        request_payload: Mapping[str, Any],
    ) -> tuple[int, dict[str, Any]]:
        if self.is_persistent_open:
            rpc_req = dict(request_payload)
            rpc_req["command"] = subcommand
            rpc_req["workspace_root"] = str(workspace_root)
            rpc_req["entry_path"] = entry_rel_path
            rpc_req["journal_db"] = str(journal_db)
            return self._invoke_rpc(rpc_req)
        with tempfile.NamedTemporaryFile(
            mode="w", encoding="utf-8", suffix=".json", delete=False
        ) as handle:
            json.dump(request_payload, handle, sort_keys=True)
            req_path = Path(handle.name)
        try:
            return self._invoke_cli(
                subcommand,
                str(workspace_root),
                entry_rel_path,
                str(journal_db),
                str(req_path),
            )
        finally:
            req_path.unlink(missing_ok=True)

    @staticmethod
    def _decode_session(payload: Mapping[str, Any]) -> OrgSessionSnapshot:
        raw_omissions = payload.get("omission-receipt", ())
        omission_entries: list[OrgOmissionEntry] = []
        if isinstance(raw_omissions, list):
            for item in raw_omissions:
                if isinstance(item, Mapping):
                    omission_entries.append(
                        OrgOmissionEntry(
                            property_id=str(item.get("property_id", "")),
                            source_id=str(item.get("source_id", "")),
                            depth=int(item.get("depth", 0)),
                            level=str(item.get("level", "L0")),
                            reason=str(item.get("reason", "")),
                            omitted_bytes=int(item.get("omitted_bytes", 0)),
                            drill_down_level=int(item.get("drill_down_level", 3)),
                        )
                    )
        raw_comp = payload.get("compression-metrics")
        comp_metrics: OrgCompressionMetrics | None = None
        if isinstance(raw_comp, Mapping):
            comp_metrics = OrgCompressionMetrics(
                raw_org_bytes=int(raw_comp.get("raw_org_bytes", 0)),
                disclosed_slice_bytes=int(raw_comp.get("disclosed_slice_bytes", 0)),
                total_rendered_bytes=int(raw_comp.get("total_rendered_bytes", 0)),
                omitted_bytes=int(raw_comp.get("omitted_bytes", 0)),
                compression_ratio_pct=int(raw_comp.get("compression_ratio_pct", 0)),
            )
        raw_viewer = payload.get("viewer-actor-id", "")
        viewer_val = str(raw_viewer) if isinstance(raw_viewer, str) and raw_viewer.strip() else None
        raw_budget_max = int(payload.get("budget-max-bytes", 0) or 0)
        budget_max_val = raw_budget_max if raw_budget_max > 0 else None
        raw_actionable = payload.get("actionable-obligations", ())
        actionable_list: list[OrgActionableObligation] = []
        if isinstance(raw_actionable, list):
            for item in raw_actionable:
                if isinstance(item, Mapping):
                    actionable_list.append(
                        OrgActionableObligation(
                            obligation_id=str(item.get("obligation_id", "")),
                            title=str(item.get("title", "")),
                            required_evidence_ids=tuple(
                                str(x) for x in item.get("required_evidence_ids", ())
                            ),
                            missing_evidence_ids=tuple(
                                str(x) for x in item.get("missing_evidence_ids", ())
                            ),
                            min_trust_role=str(item.get("min_trust_role", "observed-fact")),
                            disclosure_depth=int(item.get("disclosure_depth", 2)),
                            owner_actor=str(item.get("owner_actor", "")),
                        )
                    )
        raw_facet_instrs = payload.get("triggered-facet-instructions", ())
        facet_instr_list: list[tuple[str, str]] = []
        if isinstance(raw_facet_instrs, list):
            for pair in raw_facet_instrs:
                if isinstance(pair, (list, tuple)) and len(pair) >= 2:
                    facet_instr_list.append((str(pair[0]), str(pair[1])))
        raw_advs = payload.get("contract-advisories", ())
        advisory_list: list[OrgContractAdvisory] = []
        if isinstance(raw_advs, list):
            for item in raw_advs:
                if isinstance(item, Mapping):
                    advisory_list.append(
                        OrgContractAdvisory(
                            source_path=str(item.get("source_path", "")),
                            contract_id=str(item.get("contract_id", "")),
                            assertion_id=str(item.get("assertion_id", "")),
                            severity=str(item.get("severity", "warning")),
                            message=str(item.get("message", "")),
                            fix_hint=str(item.get("fix_hint", "")),
                        )
                    )
        raw_lmode = str(payload.get("ledger-mode", "inline") or "inline")
        lmode_val: LedgerMode = "journal" if raw_lmode == "journal" else "inline"
        raw_cones = payload.get("bitemporal-cone-receipts", ())
        cone_list = tuple(item for item in raw_cones if isinstance(item, Mapping)) if isinstance(raw_cones, list) else ()
        return OrgSessionSnapshot(
            schema=str(payload["schema"]),
            entry_path=str(payload["entry-path"]),
            entry_doc_digest=str(payload["entry-doc-digest"]),
            layer_digest=str(payload["layer-digest"]),
            ordered_paths=tuple(str(p) for p in payload.get("ordered-paths", ())),
            cut=int(payload["cut"]),
            generation=int(payload["generation"]),
            frontier_mode=str(payload["frontier-mode"]),
            governance_healthy=bool(payload["governance-healthy?"]),
            discharged_obligation_ids=tuple(
                str(x) for x in payload.get("discharged-obligation-ids", ())
            ),
            unsatisfied_obligation_ids=tuple(
                str(x) for x in payload.get("unsatisfied-obligation-ids", ())
            ),
            blocked_obligation_ids=tuple(
                str(x) for x in payload.get("blocked-obligation-ids", ())
            ),
            triggered_facets=tuple(str(x) for x in payload.get("triggered-facets", ())),
            rendered_progressive_org=str(payload.get("rendered-progressive-org", "")),
            active_frontier_obligation_ids=tuple(
                str(x) for x in payload.get("active-frontier-obligation-ids", ())
            ),
            horizon_blocked_obligation_ids=tuple(
                str(x) for x in payload.get("horizon-blocked-obligation-ids", ())
            ),
            persisted_discharged_ids=tuple(
                str(x) for x in payload.get("persisted-discharged-ids", ())
            ),
            actionable_obligations=tuple(actionable_list),
            triggered_facet_instructions=tuple(facet_instr_list),
            flash_guidance_prompt=str(payload.get("flash-guidance-prompt", "")),
            viewer_actor_id=viewer_val,
            budget_max_bytes=budget_max_val,
            budget_shed_count=int(payload.get("budget-shed-count", 0) or 0),
            zone1_prefix_digest=str(payload.get("zone1-prefix-digest", "")),
            zone1_prefix_text=str(payload.get("zone1-prefix-text", "")),
            zone2_frontier_text=str(payload.get("zone2-frontier-text", "")),
            omission_receipt=tuple(omission_entries),
            compression_metrics=comp_metrics,
            ledger_mode=lmode_val,
            contract_advisories=tuple(advisory_list),
            bitemporal_invalidated_ids=tuple(
                str(x) for x in payload.get("bitemporal-invalidated-ids", ())
            ),
            bitemporal_root_invalidated_ids=tuple(
                str(x) for x in payload.get("bitemporal-root-invalidated-ids", ())
            ),
            bitemporal_cascade_invalidated_ids=tuple(
                str(x) for x in payload.get("bitemporal-cascade-invalidated-ids", ())
            ),
            bitemporal_cone_receipts=cone_list,
            temporally_deferred_ids=tuple(
                str(x) for x in payload.get("temporally-deferred-ids", ())
            ),
            temporally_overdue_ids=tuple(
                str(x) for x in payload.get("temporally-overdue-ids", ())
            ),
            action_authorized=False,
        )

    @staticmethod
    def _decode_mutation_receipt(
        command: str, exit_code: int, payload: Mapping[str, Any]
    ) -> OrgMutationReceipt:
        ok = validate_host_wire_response(exit_code, payload)
        return OrgMutationReceipt(
            command=command,
            ok=ok,
            changed=bool(payload.get("changed", False)),
            reason=str(payload.get("reason", payload.get("error", ""))),
            entry_path=str(payload.get("entry_path", "")),
            entry_doc_digest=str(payload.get("entry_doc_digest", "")),
            exit_code=exit_code,
            applied_actor_ids=tuple(str(x) for x in payload.get("applied_actor_ids", ())),
            conflicts=tuple(payload.get("conflicts", ())),
            lease_conflicts=tuple(payload.get("lease_conflicts", ())),
            claim_rejections=tuple(payload.get("claim_rejections", ())),
            discharged_obligation_ids=tuple(
                str(x) for x in payload.get("discharged_obligation_ids", ())
            ),
            unsatisfied_obligation_ids=tuple(
                str(x) for x in payload.get("unsatisfied_obligation_ids", ())
            ),
            ledger_mode=(
                "journal"
                if str(payload.get("ledger_mode", "inline") or "inline") == "journal"
                else "inline"
            ),
            journal_attestations_persisted=int(
                payload.get("journal_attestations_persisted", 0) or 0
            ),
            error=str(payload["error"]) if "error" in payload else None,
            action_authorized=False,
        )

    def inspect(
        self,
        workspace_root: str | Path,
        entry_rel_path: str,
        *,
        signals: Sequence[str] = (),
        focus_property_ids: Sequence[str] = (),
        drill_downs: Mapping[str, int] | None = None,
        evidence: Sequence[OrgEvidenceSpec] = (),
        viewer_actor_id: str | None = None,
        max_disclosed_bytes: int | None = None,
        journal_db: str | Path | None = None,
        ledger_mode: LedgerMode = "inline",
        valid_time: int | None = None,
        knowledge_time: int | None = None,
        bitemporal_mutations: Sequence[OrgBitemporalMutation] = (),
        cut: int = 1,
    ) -> OrgSessionSnapshot:
        _validate_ledger_mode(ledger_mode)
        validated_drills = _validate_drill_downs(drill_downs)
        if not isinstance(cut, int) or isinstance(cut, bool) or cut < 1:
            raise GraphEngineError(f"invalid-cut:{cut!r}")
        if viewer_actor_id is not None and (
            not isinstance(viewer_actor_id, str) or not viewer_actor_id.strip()
        ):
            raise GraphEngineError(f"invalid-viewer-actor-id:{viewer_actor_id!r}")
        if max_disclosed_bytes is not None and (
            not isinstance(max_disclosed_bytes, int)
            or isinstance(max_disclosed_bytes, bool)
            or max_disclosed_bytes <= 0
        ):
            raise GraphEngineError(
                f"invalid-max-disclosed-bytes:{max_disclosed_bytes!r}"
            )
        req_opts: dict[str, Any] = {
            "case_signals": list(signals),
            "focus_property_ids": list(focus_property_ids),
            "drill_downs": validated_drills,
            "evidence": [ev.to_wire_dict() for ev in evidence],
            "ledger_mode": ledger_mode,
            "cut": cut,
        }
        if viewer_actor_id is not None:
            req_opts["viewer_actor_id"] = viewer_actor_id.strip()
        if max_disclosed_bytes is not None:
            req_opts["max_disclosed_bytes"] = max_disclosed_bytes
        if journal_db is not None:
            req_opts["journal_db"] = str(journal_db)
        if valid_time is not None:
            req_opts["valid_time"] = valid_time
        if knowledge_time is not None:
            req_opts["knowledge_time"] = knowledge_time
        if bitemporal_mutations:
            req_opts["bitemporal_mutations"] = [
                m.to_wire_dict() for m in bitemporal_mutations
            ]
        if self.is_persistent_open:
            exit_code, payload = self._invoke_rpc(
                {
                    "command": "inspect",
                    "workspace_root": str(workspace_root),
                    "entry_path": entry_rel_path,
                    **req_opts,
                }
            )
        elif (
            validated_drills
            or evidence
            or viewer_actor_id is not None
            or max_disclosed_bytes is not None
            or journal_db is not None
            or ledger_mode != "inline"
            or valid_time is not None
            or knowledge_time is not None
            or bitemporal_mutations
            or cut != 1
        ):
            with tempfile.NamedTemporaryFile(
                mode="w", encoding="utf-8", suffix=".json", delete=False
            ) as handle:
                json.dump(req_opts, handle, sort_keys=True)
                req_path = Path(handle.name)
            try:
                exit_code, payload = self._invoke_cli(
                    "inspect-json",
                    str(workspace_root),
                    entry_rel_path,
                    str(req_path),
                )
            finally:
                req_path.unlink(missing_ok=True)
        else:
            exit_code, payload = self._invoke_cli(
                "inspect",
                str(workspace_root),
                entry_rel_path,
                ",".join(signals),
                ",".join(focus_property_ids),
            )
        ok = validate_host_wire_response(
            exit_code, payload, expect_session_schema=True
        )
        if not ok:
            raise GraphEngineError(
                f"org-context-inspect-rejected:{payload.get('error', 'unknown')}"
            )
        return self._decode_session(payload)

    def gql_query(
        self,
        workspace_root: str | Path,
        entry_rel_path: str,
        *,
        element_kind: str = "headline",
        relation: str | None = None,
        where_field: str | None = None,
        where_op: str = "exact",
        where_value: Any = None,
        bound: int = 128,
        cut: int = 1,
    ) -> OrgGqlQueryResult:
        """Executes a bounded native ISO GQL query over the workspace's Org Element graph."""
        req: dict[str, Any] = {
            "command": "gql-query",
            "workspace_root": str(workspace_root),
            "entry_path": entry_rel_path,
            "element_kind": element_kind,
            "where_op": where_op,
            "bound": bound,
            "cut": cut,
        }
        if relation is not None:
            req["relation"] = relation
        if where_field is not None:
            req["where_field"] = where_field
            req["where_value"] = where_value
        exit_code, payload = self._invoke_rpc(req)
        ok = validate_host_wire_response(exit_code, payload)
        if not ok:
            raise GraphEngineError(
                f"org-context-gql-query-rejected:{payload.get('error', 'unknown')}"
            )
        raw_nodes = payload.get("matched_nodes", ())
        matched: list[OrgGqlMatchedNode] = []
        if isinstance(raw_nodes, list):
            for item in raw_nodes:
                if isinstance(item, Mapping):
                    matched.append(
                        OrgGqlMatchedNode(
                            identity=str(item.get("identity", "")),
                            label=str(item.get("label", "")),
                            source_id=str(item.get("source_id", "")),
                            property_id=str(item.get("property_id", "")),
                            title=str(item.get("title", "")),
                            todo_type=str(item.get("todo_type", "")),
                            tags_csv=str(item.get("tags_csv", "")),
                            byte_start=int(item.get("byte_start", 0) or 0),
                            byte_end=int(item.get("byte_end", 0) or 0),
                            raw_excerpt=str(item.get("raw_excerpt", "")),
                        )
                    )
        raw_rows = payload.get("rows", ())
        rows_tuple = (
            tuple(tuple(r) for r in raw_rows if isinstance(r, list))
            if isinstance(raw_rows, list)
            else ()
        )
        return OrgGqlQueryResult(
            entry_path=str(payload.get("entry_path", entry_rel_path)),
            element_kind=str(payload.get("element_kind", element_kind)),
            gql=str(payload.get("gql", "")),
            row_count=int(payload.get("row_count", len(rows_tuple))),
            rows=rows_tuple,
            matched_nodes=tuple(matched),
            element_space_revision=str(payload.get("element_space_revision", "")),
            action_authorized=False,
        )

    def structural_impact(
        self,
        workspace_root: str | Path,
        entry_rel_path: str,
        changed_ids: Sequence[str],
        *,
        relations: Sequence[str] = ("DEPENDS_ON", "PARENT_OF", "EVOLVED_FROM"),
        direction: Literal["dependents", "dependencies"] = "dependents",
    ) -> OrgStructuralImpactResult:
        """Computes output-sensitive structural impact closure over Orgize `YuanxuGraph`."""
        req: dict[str, Any] = {
            "command": "structural-impact",
            "workspace_root": str(workspace_root),
            "entry_path": entry_rel_path,
            "changed_ids": list(changed_ids),
            "relations": list(relations),
            "direction": direction,
        }
        exit_code, payload = self._invoke_rpc(req)
        ok = validate_host_wire_response(exit_code, payload)
        if not ok:
            raise GraphEngineError(
                f"org-context-structural-impact-rejected:{payload.get('error', 'unknown')}"
            )
        raw_trajs = payload.get("trajectories", ())
        trajs: list[OrgImpactTrajectory] = []
        if isinstance(raw_trajs, list):
            for t in raw_trajs:
                if isinstance(t, Mapping):
                    trajs.append(
                        OrgImpactTrajectory(
                            target_property_id=str(t.get("target_property_id", "")),
                            target_title=str(t.get("target_title", "")),
                            node_path=tuple(str(x) for x in t.get("node_path", ())),
                            relation_path=tuple(str(x) for x in t.get("relation_path", ())),
                        )
                    )
        return OrgStructuralImpactResult(
            entry_path=str(payload.get("entry_path", entry_rel_path)),
            status=str(payload.get("status", "")),
            direction=str(payload.get("direction", direction)),
            selected_relations=tuple(str(x) for x in payload.get("selected_relations", ())),
            changed_property_ids=tuple(str(x) for x in payload.get("changed_property_ids", ())),
            affected_property_ids=tuple(str(x) for x in payload.get("affected_property_ids", ())),
            trajectories=tuple(trajs),
            unresolved_edge_count=int(payload.get("unresolved_edge_count", 0) or 0),
            action_authorized=False,
        )

    def record_mutation(
        self,
        workspace_root: str | Path,
        entry_rel_path: str,
        journal_db: str | Path,
        mutation: OrgBitemporalMutation,
    ) -> OrgMutationRecordReceipt:
        """Durably records a bitemporal mutation into the hash-chained SQLite WAL Journal."""
        req: dict[str, Any] = {
            "command": "record-mutation",
            "workspace_root": str(workspace_root),
            "entry_path": entry_rel_path,
            "journal_db": str(journal_db),
            "mutation_id": mutation.id,
            "subject": mutation.subject,
            "valid_time": mutation.valid_time,
            "knowledge_time": mutation.knowledge_time,
            "clock_domain": mutation.clock_domain,
        }
        exit_code, payload = self._invoke_rpc(req)
        ok = validate_host_wire_response(exit_code, payload)
        if not ok:
            raise GraphEngineError(
                f"org-context-record-mutation-rejected:{payload.get('error', 'unknown')}"
            )
        return OrgMutationRecordReceipt(
            entry_path=str(payload.get("entry_path", entry_rel_path)),
            recorded=bool(payload.get("recorded", False)),
            changed=bool(payload.get("changed", False)),
            mutation_id=str(payload.get("mutation_id", mutation.id)),
            subject=str(payload.get("subject", mutation.subject)),
            total_mutations=int(payload.get("total_mutations", 0) or 0),
            causal_event_id=str(payload.get("causal_event_id", "")),
            action_authorized=False,
        )

    def temporal_replay(
        self,
        workspace_root: str | Path,
        entry_rel_path: str,
        journal_db: str | Path,
        *,
        start_valid_time: int,
        end_valid_time: int,
        as_of_knowledge_time: int,
        root_event_id: str | None = None,
        horizon: int = 16,
        closed: bool = True,
    ) -> OrgTemporalReplayResult:
        """Executes verified `:gerbil-ascent/temporal/lens` historical cut replay from WAL."""
        req: dict[str, Any] = {
            "command": "temporal-replay",
            "workspace_root": str(workspace_root),
            "entry_path": entry_rel_path,
            "journal_db": str(journal_db),
            "start_valid_time": start_valid_time,
            "end_valid_time": end_valid_time,
            "as_of_knowledge_time": as_of_knowledge_time,
            "horizon": horizon,
            "closed": closed,
        }
        if root_event_id is not None:
            req["root_event_id"] = root_event_id
        exit_code, payload = self._invoke_rpc(req)
        ok = validate_host_wire_response(exit_code, payload)
        if not ok:
            raise GraphEngineError(
                f"org-context-temporal-replay-rejected:{payload.get('error', 'unknown')}"
            )
        raw_evs = payload.get("causal_events", ())
        ev_entries: list[OrgCausalEventEntry] = []
        if isinstance(raw_evs, list):
            for e in raw_evs:
                if isinstance(e, Mapping):
                    ev_entries.append(
                        OrgCausalEventEntry(
                            event_id=str(e.get("event_id", "")),
                            obligation_id=str(e.get("obligation_id", "")),
                            event_kind=str(e.get("event_kind", "")),
                            logical_position=int(e.get("logical_position", 0) or 0),
                            parent_ids=tuple(str(p) for p in e.get("parent_ids", ())),
                            valid_time=int(e.get("valid_time", 0) or 0),
                            knowledge_time=int(e.get("knowledge_time", 0) or 0),
                        )
                    )
        raw_rows = payload.get("reachable_rows", ())
        rows_t = (
            tuple(tuple(str(x) for x in r) for r in raw_rows if isinstance(r, list))
            if isinstance(raw_rows, list)
            else ()
        )
        return OrgTemporalReplayResult(
            entry_path=str(payload.get("entry_path", entry_rel_path)),
            root_event_id=str(payload.get("root_event_id", "")),
            start_valid_time=int(payload.get("start_valid_time", start_valid_time)),
            end_valid_time=int(payload.get("end_valid_time", end_valid_time)),
            as_of_knowledge_time=int(payload.get("as_of_knowledge_time", as_of_knowledge_time)),
            horizon=int(payload.get("horizon", horizon)),
            closed=bool(payload.get("closed", closed)),
            status=str(payload.get("status", "")),
            verification=str(payload.get("verification", "")),
            reachable_rows=rows_t,
            evidence_verdicts=tuple(str(v) for v in payload.get("evidence_verdicts", ())),
            cut_complete=bool(payload.get("cut_complete", False)),
            event_count=int(payload.get("event_count", len(ev_entries))),
            causal_events=tuple(ev_entries),
            action_authorized=False,
        )

    def temporal_fork(
        self,
        workspace_root: str | Path,
        entry_rel_path: str,
        journal_db: str | Path,
        *,
        fork_name: str,
        hypothetical_events: Sequence[OrgHypotheticalCausalEvent],
        start_valid_time: int,
        end_valid_time: int,
        as_of_knowledge_time: int,
        root_event_id: str | None = None,
        horizon: int = 16,
    ) -> OrgTemporalForkResult:
        """Executes isolated counterfactual `:gerbil-ascent/temporal/lens` `temporal-fork`."""
        req: dict[str, Any] = {
            "command": "temporal-fork",
            "workspace_root": str(workspace_root),
            "entry_path": entry_rel_path,
            "journal_db": str(journal_db),
            "fork_name": fork_name,
            "hypothetical_events": [e.to_wire() for e in hypothetical_events],
            "start_valid_time": start_valid_time,
            "end_valid_time": end_valid_time,
            "as_of_knowledge_time": as_of_knowledge_time,
            "horizon": horizon,
        }
        if root_event_id is not None:
            req["root_event_id"] = root_event_id
        exit_code, payload = self._invoke_rpc(req)
        ok = validate_host_wire_response(exit_code, payload)
        if not ok:
            raise GraphEngineError(
                f"org-context-temporal-fork-rejected:{payload.get('error', 'unknown')}"
            )

        def _rows(key: str) -> tuple[tuple[str, ...], ...]:
            raw = payload.get(key, ())
            return (
                tuple(tuple(str(x) for x in r) for r in raw if isinstance(r, list))
                if isinstance(raw, list)
                else ()
            )

        return OrgTemporalForkResult(
            entry_path=str(payload.get("entry_path", entry_rel_path)),
            fork_name=str(payload.get("fork_name", fork_name)),
            root_event_id=str(payload.get("root_event_id", "")),
            scope_kind=str(payload.get("scope_kind", "")),
            base_status=str(payload.get("base_status", "")),
            forked_status=str(payload.get("forked_status", "")),
            forked_verification=str(payload.get("forked_verification", "")),
            base_reachable_rows=_rows("base_reachable_rows"),
            forked_reachable_rows=_rows("forked_reachable_rows"),
            added_rows=_rows("added_rows"),
            removed_rows=_rows("removed_rows"),
            base_event_count=int(payload.get("base_event_count", 0) or 0),
            forked_event_count=int(payload.get("forked_event_count", 0) or 0),
            action_authorized=False,
        )

    def temporal_compare(
        self,
        workspace_root: str | Path,
        entry_rel_path: str,
        journal_db: str | Path,
        *,
        before_event_count: int,
        start_valid_time: int,
        end_valid_time: int,
        as_of_knowledge_time: int,
        after_event_count: int | None = None,
        root_event_id: str | None = None,
        horizon: int = 16,
    ) -> OrgTemporalCompareResult:
        """Compares two complete verified generations via real `temporal-compare`."""
        req: dict[str, Any] = {
            "command": "temporal-compare",
            "workspace_root": str(workspace_root),
            "entry_path": entry_rel_path,
            "journal_db": str(journal_db),
            "before_event_count": before_event_count,
            "start_valid_time": start_valid_time,
            "end_valid_time": end_valid_time,
            "as_of_knowledge_time": as_of_knowledge_time,
            "horizon": horizon,
        }
        if after_event_count is not None:
            req["after_event_count"] = after_event_count
        if root_event_id is not None:
            req["root_event_id"] = root_event_id
        exit_code, payload = self._invoke_rpc(req)
        ok = validate_host_wire_response(exit_code, payload)
        if not ok:
            raise GraphEngineError(
                f"org-context-temporal-compare-rejected:{payload.get('error', 'unknown')}"
            )

        def _rows(key: str) -> tuple[tuple[str, ...], ...]:
            raw = payload.get(key, ())
            return (
                tuple(tuple(str(x) for x in r) for r in raw if isinstance(r, list))
                if isinstance(raw, list)
                else ()
            )

        return OrgTemporalCompareResult(
            entry_path=str(payload.get("entry_path", entry_rel_path)),
            root_event_id=str(payload.get("root_event_id", "")),
            before_generation=int(payload.get("before_generation", 1) or 1),
            after_generation=int(payload.get("after_generation", 2) or 2),
            before_event_count=int(payload.get("before_event_count", before_event_count) or 0),
            after_event_count=int(payload.get("after_event_count", 0) or 0),
            before_status=str(payload.get("before_status", "")),
            after_status=str(payload.get("after_status", "")),
            added_rows=_rows("added_rows"),
            removed_rows=_rows("removed_rows"),
            action_authorized=False,
        )

    def reconcile_evidence_frontier(
        self,
        prior_entries: Sequence[OrgEvidenceChainEntrySpec],
        subject_states: Sequence[OrgEvidenceSubjectStateSpec],
        *,
        candidate_subjects: Sequence[str] = (),
        requested_subjects: Sequence[str] = (),
        policy: OrgEvidenceFrontierPolicySpec | Literal["default", "strict-coding-review"] | None = None,
        cut: int = 1,
    ) -> OrgEvidenceFrontierResult:
        """Runs Scheme ASCENT monotonic no-backtracking evidence-chain frontier (Slice 76)."""
        req: dict[str, Any] = {
            "command": "reconcile-evidence-frontier",
            "prior_entries": [e.to_wire_dict() for e in prior_entries],
            "subject_states": [s.to_wire_dict() for s in subject_states],
            "candidate_subjects": list(candidate_subjects),
            "requested_subjects": list(requested_subjects),
            "cut": cut,
        }
        if isinstance(policy, OrgEvidenceFrontierPolicySpec):
            req["policy"] = policy.to_wire_dict()
        elif isinstance(policy, str):
            if policy not in VALID_FRONTIER_POLICY_PRESETS:
                raise GraphEngineError(f"unknown-frontier-policy-preset:{policy!r}")
            req["policy"] = policy
        exit_code, payload = self._invoke_rpc(req)
        ok = validate_host_wire_response(exit_code, payload)
        if not ok:
            raise GraphEngineError(
                f"org-context-evidence-frontier-rejected:{payload.get('error', 'unknown')}"
            )
        if bool(payload.get("runtime_executed", False)):
            raise GraphEngineError("wire-runtime-execution-escalation-blocked")
        raw_prog = payload.get("progress_review")
        if not isinstance(raw_prog, Mapping):
            raise GraphEngineError("wire-evidence-frontier-missing-progress-review")
        raw_counts = payload.get("counts")
        counts_map: dict[str, int] = (
            {str(k): int(v) for k, v in raw_counts.items()}
            if isinstance(raw_counts, Mapping)
            else {}
        )

        def _mapping_tuple(key: str) -> tuple[Mapping[str, Any], ...]:
            raw = payload.get(key, ())
            return (
                tuple(dict(item) for item in raw if isinstance(item, Mapping))
                if isinstance(raw, list)
                else ()
            )

        return OrgEvidenceFrontierResult(
            evidence_chain_digest=str(payload["evidence_chain_digest"]),
            bitemporal_cone_digest=str(payload["bitemporal_cone_digest"]),
            bitemporal_cone_dirty=bool(payload["bitemporal_cone_dirty"]),
            cut=int(payload.get("cut", cut)),
            covered_unchanged=_mapping_tuple("covered_unchanged"),
            wrong_direction_sealed=_mapping_tuple("wrong_direction_sealed"),
            weak_evidence_rejected=_mapping_tuple("weak_evidence_rejected"),
            backtrack_violations=_mapping_tuple("backtrack_violations"),
            stale_reverify=_mapping_tuple("stale_reverify"),
            unexplored_frontier=tuple(
                str(x) for x in payload.get("unexplored_frontier", ())
            ),
            bitemporal_mutation_subjects=tuple(
                str(x) for x in payload.get("bitemporal_mutation_subjects", ())
            ),
            progress_review=OrgEvidenceProgressReview(
                total_scope_subjects=int(raw_prog["total_scope_subjects"]),
                covered_scope_subjects=int(raw_prog["covered_scope_subjects"]),
                sealed_confirmed_count=int(raw_prog["sealed_confirmed_count"]),
                sealed_wrong_direction_count=int(raw_prog["sealed_wrong_direction_count"]),
                stale_reopened_count=int(raw_prog["stale_reopened_count"]),
                unexplored_count=int(raw_prog["unexplored_count"]),
                weak_evidence_rejected_count=int(raw_prog["weak_evidence_rejected_count"]),
                backtrack_violation_count=int(raw_prog["backtrack_violation_count"]),
                covered_loc=int(raw_prog["covered_loc"]),
                total_loc=int(raw_prog["total_loc"]),
                subject_coverage_pct=int(raw_prog["subject_coverage_pct"]),
                loc_coverage_pct=int(raw_prog["loc_coverage_pct"]),
                exit_gate_target_pct=int(raw_prog["exit_gate_target_pct"]),
                exit_gate_reached=bool(raw_prog["exit_gate_reached"]),
                review_phase_decision=str(raw_prog["review_phase_decision"]),
            ),
            counts=counts_map,
            action_authorized=False,
            runtime_executed=False,
        )

    @staticmethod
    def _decode_hypothesis_branch_matrix_payload(
        payload: Mapping[str, Any],
    ) -> OrgHypothesisBranchMatrixResult:
        for forbidden_flag in (
            "evidence_authenticated",
            "attribution_established",
            "tool_execution_granted",
            "action_authorized",
            "runtime_executed",
        ):
            if bool(payload.get(forbidden_flag, False)):
                raise GraphEngineError(
                    f"wire-hypothesis-authority-escalation-blocked:{forbidden_flag}"
                )

        def _str_tuple(raw: Any) -> tuple[str, ...]:
            return tuple(str(x) for x in raw) if isinstance(raw, list) else ()

        hyp_views = tuple(
            OrgHypothesisStatusView(
                hypothesis_id=str(item["hypothesis_id"]),
                claim=str(item["claim"]),
                status=str(item["status"]),
                supporting_evidence_ids=_str_tuple(item.get("supporting_evidence_ids")),
                contradicting_evidence_ids=_str_tuple(item.get("contradicting_evidence_ids")),
                strong_contradiction_witnesses=_str_tuple(
                    item.get("strong_contradiction_witnesses")
                ),
                stale_lineage_refs=_str_tuple(item.get("stale_lineage_refs")),
                open_questions=_str_tuple(item.get("open_questions")),
            )
            for item in payload.get("hypotheses", ())
            if isinstance(item, Mapping)
        )
        cells = tuple(
            OrgHypothesisMatrixCell(
                branch_id=str(item["branch_id"]),
                hypothesis_id=str(item["hypothesis_id"]),
                hypothesis_status=str(item["hypothesis_status"]),
                predicted_observation=str(item.get("predicted_observation", "")),
                cell_impact=str(item["cell_impact"]),
                evidence_lineage=_str_tuple(item.get("evidence_lineage")),
                stale_lineage_refs=_str_tuple(item.get("stale_lineage_refs")),
                lineage_stale=bool(item["lineage_stale"]),
                strong_contradiction_witnesses=_str_tuple(
                    item.get("strong_contradiction_witnesses")
                ),
                open_questions=_str_tuple(item.get("open_questions")),
                evidence_authenticated=False,
                attribution_established=False,
                tool_execution_granted=False,
                action_authorized=False,
            )
            for item in payload.get("cells", ())
            if isinstance(item, Mapping)
        )
        verdicts = tuple(
            OrgHypothesisBranchVerdict(
                branch_id=str(item["branch_id"]),
                question=str(item["question"]),
                proposer=str(item["proposer"]),
                branch_kind=str(item["branch_kind"]),
                evaluated_hypothesis_count=int(item["evaluated_hypothesis_count"]),
                matrix_complete=bool(item["matrix_complete"]),
                discriminating_pairs=_str_tuple(item.get("discriminating_pairs")),
                discriminates_surviving_pair=bool(item["discriminates_surviving_pair"]),
                unsafe_surviving_hypotheses=_str_tuple(
                    item.get("unsafe_surviving_hypotheses")
                ),
                safe_for_all_surviving=bool(item["safe_for_all_surviving"]),
                stale_lineage_refs=_str_tuple(item.get("stale_lineage_refs")),
                lineage_blocked=bool(item["lineage_blocked"]),
                omission_blocked=bool(item["omission_blocked"]),
                destructive_admissible=bool(item["destructive_admissible"]),
                evidence_authenticated=False,
                attribution_established=False,
                tool_execution_granted=False,
                action_authorized=False,
            )
            for item in payload.get("branch_verdicts", ())
            if isinstance(item, Mapping)
        )
        return OrgHypothesisBranchMatrixResult(
            semantic_digest=str(payload["semantic_digest"]),
            hypothesis_count=int(payload["hypothesis_count"]),
            branch_count=int(payload["branch_count"]),
            cell_count=int(payload["cell_count"]),
            hypotheses=hyp_views,
            cells=cells,
            branch_verdicts=verdicts,
            surviving_hypothesis_ids=_str_tuple(payload.get("surviving_hypothesis_ids")),
            contradicted_hypothesis_ids=_str_tuple(
                payload.get("contradicted_hypothesis_ids")
            ),
            lineage_invalidated_hypothesis_ids=_str_tuple(
                payload.get("lineage_invalidated_hypothesis_ids")
            ),
            invalidated_evidence_ids=_str_tuple(payload.get("invalidated_evidence_ids")),
            claims_exhaustive=bool(payload["claims_exhaustive"]),
            omitted_hypothesis_ids=_str_tuple(payload.get("omitted_hypothesis_ids")),
            favored_path_collapsed=False,
            missing_claim_likelihood_inferred=False,
            evidence_authenticated=False,
            attribution_established=False,
            tool_execution_granted=False,
            action_authorized=False,
            runtime_executed=False,
        )

    def evaluate_hypothesis_branches(
        self,
        evidence_nodes: Sequence[OrgEvidenceLineageNodeSpec],
        hypotheses: Sequence[OrgCompetingHypothesisSpec],
        branches: Sequence[OrgHypothesisBranchSpec],
        *,
        policy: OrgHypothesisMatrixPolicySpec | None = None,
    ) -> OrgHypothesisBranchMatrixResult:
        """Runs Scheme Prepared-Session ASCENT competing-hypotheses branch matrix (Slice 77)."""
        req: dict[str, Any] = {
            "command": "evaluate-hypothesis-branches",
            "evidence_nodes": [n.to_wire_dict() for n in evidence_nodes],
            "hypotheses": [h.to_wire_dict() for h in hypotheses],
            "branches": [b.to_wire_dict() for b in branches],
        }
        if policy is not None:
            req["policy"] = policy.to_wire_dict()
        exit_code, payload = self._invoke_rpc(req)
        ok = validate_host_wire_response(exit_code, payload)
        if not ok:
            raise GraphEngineError(
                f"org-context-hypothesis-matrix-rejected:{payload.get('error', 'unknown')}"
            )
        return self._decode_hypothesis_branch_matrix_payload(payload)

    def _decode_journal_projected_hypothesis_payload(
        self, payload: Mapping[str, Any]
    ) -> OrgJournalProjectedHypothesisResult:
        for forbidden_flag in (
            "destructive_ranked",
            "favored_path_collapsed",
            "missing_claim_likelihood_inferred",
            "evidence_authenticated",
            "attribution_established",
            "tool_execution_granted",
            "action_authorized",
            "runtime_executed",
        ):
            if bool(payload.get(forbidden_flag, False)):
                raise GraphEngineError(
                    f"wire-workspace-hypothesis-invariant-violation:{forbidden_flag}"
                )

        def _str_tuple(raw: Any) -> tuple[str, ...]:
            return tuple(str(x) for x in raw) if isinstance(raw, list) else ()

        raw_matrix = payload.get("matrix")
        if not isinstance(raw_matrix, Mapping):
            raise GraphEngineError("wire-workspace-hypothesis-missing-matrix")
        matrix = self._decode_hypothesis_branch_matrix_payload(raw_matrix)

        rdisc_list: list[OrgReadDiscriminatorCandidate] = []
        for item in payload.get("read_discriminators", ()):
            if not isinstance(item, Mapping):
                continue
            if str(item.get("branch_kind", "")) != "read-discriminator":
                raise GraphEngineError("wire-workspace-hypothesis-destructive-ranked")
            if bool(item.get("action_authorized", False)) or bool(
                item.get("tool_execution_granted", False)
            ):
                raise GraphEngineError("wire-workspace-hypothesis-candidate-authority-leak")
            rdisc_list.append(
                OrgReadDiscriminatorCandidate(
                    branch_id=str(item["branch_id"]),
                    question=str(item["question"]),
                    proposer=str(item["proposer"]),
                    branch_kind="read-discriminator",
                    observation_cost=int(item["observation_cost"]),
                    discriminating_pairs=_str_tuple(item.get("discriminating_pairs")),
                    discriminating_pair_count=int(item["discriminating_pair_count"]),
                    evaluated_hypothesis_count=int(item["evaluated_hypothesis_count"]),
                    stale_lineage_refs=_str_tuple(item.get("stale_lineage_refs")),
                    lineage_blocked=False,
                    safe_for_all_surviving=True,
                    evidence_authenticated=False,
                    attribution_established=False,
                    tool_execution_granted=False,
                    action_authorized=False,
                )
            )
        return OrgJournalProjectedHypothesisResult(
            semantic_digest=str(payload["semantic_digest"]),
            query_valid_time=int(payload["query_valid_time"]),
            query_knowledge_time=int(payload["query_knowledge_time"]),
            query_clock_domain=str(payload["query_clock_domain"]),
            journal_mutation_count=int(payload["journal_mutation_count"]),
            reopened_evidence_ids=_str_tuple(payload.get("reopened_evidence_ids")),
            invalidating_mutation_ids=_str_tuple(payload.get("invalidating_mutation_ids")),
            cone_uncertain_evidence_ids=_str_tuple(
                payload.get("cone_uncertain_evidence_ids")
            ),
            matrix=matrix,
            read_discriminators=tuple(rdisc_list),
            applied_observation_ids=_str_tuple(payload.get("applied_observation_ids")),
            applied_reseal_ids=_str_tuple(payload.get("applied_reseal_ids")),
            favored_path_collapsed=False,
            missing_claim_likelihood_inferred=False,
            destructive_ranked=False,
            evidence_authenticated=False,
            attribution_established=False,
            tool_execution_granted=False,
            action_authorized=False,
            runtime_executed=False,
        )

    def workspace_evaluate_hypotheses(
        self,
        entry_rel_path: str,
        journal_db: str | Path,
        evidence_nodes: Sequence[OrgEvidenceLineageNodeSpec],
        hypotheses: Sequence[OrgCompetingHypothesisSpec],
        branches: Sequence[OrgHypothesisBranchSpec],
        *,
        query_valid_time: int = 0,
        query_knowledge_time: int = 0,
        query_clock_domain: str = "org.bitemporal.epoch-sec.v1",
        evidence_seals: Sequence[OrgEvidenceBitemporalSealSpec] = (),
        policy: OrgHypothesisMatrixPolicySpec | None = None,
        branch_costs: Mapping[str, int] | None = None,
        extra_mutations: Sequence[OrgBitemporalMutation] = (),
    ) -> OrgJournalProjectedHypothesisResult:
        """Projects durable SQLite WAL mutations onto evidence lineage and ranks read-only discriminators (Slice 78)."""
        req: dict[str, Any] = {
            "command": "workspace-evaluate-hypotheses",
            "entry_path": entry_rel_path,
            "journal_db": str(journal_db),
            "query_valid_time": int(query_valid_time),
            "query_knowledge_time": int(query_knowledge_time),
            "query_clock_domain": query_clock_domain,
            "evidence_nodes": [n.to_wire_dict() for n in evidence_nodes],
            "hypotheses": [h.to_wire_dict() for h in hypotheses],
            "branches": [b.to_wire_dict() for b in branches],
            "evidence_seals": [s.to_wire_dict() for s in evidence_seals],
        }
        if policy is not None:
            req["policy"] = policy.to_wire_dict()
        if branch_costs is not None:
            req["branch_costs"] = {str(k): int(v) for k, v in branch_costs.items()}
        if extra_mutations:
            req["extra_mutations"] = [m.to_wire_dict() for m in extra_mutations]
        exit_code, payload = self._invoke_rpc(req)
        ok = validate_host_wire_response(exit_code, payload)
        if not ok:
            raise GraphEngineError(
                f"org-context-workspace-hypotheses-rejected:{payload.get('error', 'unknown')}"
            )
        return self._decode_journal_projected_hypothesis_payload(payload)

    def workspace_hypothesis_turn_packet(
        self,
        workspace_root: str | Path,
        entry_rel_path: str,
        journal_db: str | Path,
        evidence_nodes: Sequence[OrgEvidenceLineageNodeSpec],
        hypotheses: Sequence[OrgCompetingHypothesisSpec],
        branches: Sequence[OrgHypothesisBranchSpec],
        *,
        query_valid_time: int = 0,
        query_knowledge_time: int = 0,
        query_clock_domain: str = "org.bitemporal.epoch-sec.v1",
        evidence_seals: Sequence[OrgEvidenceBitemporalSealSpec] = (),
        policy: OrgHypothesisMatrixPolicySpec | None = None,
        branch_costs: Mapping[str, int] | None = None,
        extra_mutations: Sequence[OrgBitemporalMutation] = (),
        drill_down_hypothesis_ids: Sequence[str] = (),
        drill_downs: Mapping[str, int] | None = None,
        viewer_actor_id: str | None = None,
        max_disclosed_bytes: int | None = None,
        ledger_mode: LedgerMode = "journal",
        cut: int = 1,
    ) -> OrgTwoZoneHypothesisTurnPacket:
        """Builds a Two-Zone KV-Prefix-Stable Hypothesis Turn Packet in one warm RPC round trip (Slice 79)."""
        _validate_ledger_mode(ledger_mode)
        clean_drills = _validate_drill_downs(drill_downs)
        req: dict[str, Any] = {
            "command": "workspace-hypothesis-turn-packet",
            "workspace_root": str(workspace_root),
            "entry_path": entry_rel_path,
            "journal_db": str(journal_db),
            "ledger_mode": ledger_mode,
            "cut": int(cut),
            "query_valid_time": int(query_valid_time),
            "query_knowledge_time": int(query_knowledge_time),
            "query_clock_domain": query_clock_domain,
            "evidence_nodes": [n.to_wire_dict() for n in evidence_nodes],
            "hypotheses": [h.to_wire_dict() for h in hypotheses],
            "branches": [b.to_wire_dict() for b in branches],
            "evidence_seals": [s.to_wire_dict() for s in evidence_seals],
            "drill_down_hypothesis_ids": [str(x) for x in drill_down_hypothesis_ids],
        }
        if clean_drills:
            req["drill_downs"] = clean_drills
        if viewer_actor_id is not None:
            req["viewer_actor_id"] = viewer_actor_id
        if max_disclosed_bytes is not None:
            req["max_disclosed_bytes"] = int(max_disclosed_bytes)
        if policy is not None:
            req["policy"] = policy.to_wire_dict()
        if branch_costs is not None:
            req["branch_costs"] = {str(k): int(v) for k, v in branch_costs.items()}
        if extra_mutations:
            req["extra_mutations"] = [m.to_wire_dict() for m in extra_mutations]
        exit_code, payload = self._invoke_rpc(req)
        ok = validate_host_wire_response(exit_code, payload)
        if not ok:
            raise GraphEngineError(
                f"org-context-hypothesis-turn-packet-rejected:{payload.get('error', 'unknown')}"
            )
        for forbidden_flag in (
            "destructive_ranked",
            "favored_path_collapsed",
            "missing_claim_likelihood_inferred",
            "evidence_authenticated",
            "attribution_established",
            "tool_execution_granted",
            "action_authorized",
            "runtime_executed",
        ):
            if bool(payload.get(forbidden_flag, False)):
                raise GraphEngineError(
                    f"wire-hypothesis-turn-packet-invariant-violation:{forbidden_flag}"
                )

        def _str_tuple(raw: Any) -> tuple[str, ...]:
            return tuple(str(x) for x in raw) if isinstance(raw, list) else ()

        raw_jres = payload.get("journal_hypothesis_result")
        if not isinstance(raw_jres, Mapping):
            raise GraphEngineError("wire-hypothesis-turn-packet-missing-journal-result")
        jres = self._decode_journal_projected_hypothesis_payload(raw_jres)

        cards: list[OrgZone2HypothesisCard] = []
        for item in payload.get("hypothesis_cards", ()):
            if not isinstance(item, Mapping):
                continue
            lvl = str(item.get("disclosure_level", ""))
            if lvl not in ("L1", "L2", "L3"):
                raise GraphEngineError(
                    f"wire-hypothesis-turn-packet-invalid-level:{lvl}"
                )
            for flag in (
                "evidence_authenticated",
                "attribution_established",
                "tool_execution_granted",
                "action_authorized",
            ):
                if bool(item.get(flag, False)):
                    raise GraphEngineError(
                        f"wire-hypothesis-card-authority-leak:{flag}"
                    )
            cards.append(
                OrgZone2HypothesisCard(
                    hypothesis_id=str(item["hypothesis_id"]),
                    claim=str(item.get("claim", "")),
                    status=str(item["status"]),
                    disclosure_level=lvl,  # type: ignore[arg-type]
                    escalation_reason=str(item["escalation_reason"]),
                    stale_lineage_refs=_str_tuple(item.get("stale_lineage_refs")),
                    supporting_evidence_ids=_str_tuple(
                        item.get("supporting_evidence_ids")
                    ),
                    surfaced_contradiction_ids=_str_tuple(
                        item.get("surfaced_contradiction_ids")
                    ),
                    surfaced_strong_witnesses=_str_tuple(
                        item.get("surfaced_strong_witnesses")
                    ),
                    surfaced_open_questions=_str_tuple(
                        item.get("surfaced_open_questions")
                    ),
                    support_count=int(item["support_count"]),
                    contradiction_count=int(item["contradiction_count"]),
                    open_question_count=int(item["open_question_count"]),
                    omitted_at_l1=bool(item["omitted_at_l1"]),
                    evidence_authenticated=False,
                    attribution_established=False,
                    tool_execution_granted=False,
                    action_authorized=False,
                )
            )

        omissions: list[OrgZone2HypothesisOmissionEntry] = []
        for item in payload.get("hypothesis_omission_receipt", ()):
            if not isinstance(item, Mapping):
                continue
            if str(item.get("disclosure_level", "")) != "L1" or not bool(
                item.get("drillable", False)
            ):
                raise GraphEngineError("wire-hypothesis-omission-receipt-malformed")
            omissions.append(
                OrgZone2HypothesisOmissionEntry(
                    hypothesis_id=str(item["hypothesis_id"]),
                    disclosure_level="L1",
                    reason=str(item["reason"]),
                    support_count=int(item["support_count"]),
                    open_question_count=int(item["open_question_count"]),
                    drillable=True,
                )
            )

        return OrgTwoZoneHypothesisTurnPacket(
            entry_path=str(payload["entry_path"]),
            cut=int(payload["cut"]),
            generation=int(payload["generation"]),
            frontier_mode=str(payload["frontier_mode"]),
            ledger_mode=str(payload["ledger_mode"]),
            zone1_prefix_text=str(payload["zone1_prefix_text"]),
            zone1_prefix_digest=str(payload["zone1_prefix_digest"]),
            base_zone2_frontier_text=str(payload["base_zone2_frontier_text"]),
            zone2_hypothesis_text=str(payload["zone2_hypothesis_text"]),
            zone2_frontier_text=str(payload["zone2_frontier_text"]),
            zone2_hypothesis_digest=str(payload["zone2_hypothesis_digest"]),
            hypothesis_cards=tuple(cards),
            escalated_l3_hypothesis_ids=_str_tuple(
                payload.get("escalated_l3_hypothesis_ids")
            ),
            contested_l2_hypothesis_ids=_str_tuple(
                payload.get("contested_l2_hypothesis_ids")
            ),
            folded_l1_hypothesis_ids=_str_tuple(
                payload.get("folded_l1_hypothesis_ids")
            ),
            hypothesis_omission_receipt=tuple(omissions),
            read_discriminators=jres.read_discriminators,
            reopened_evidence_ids=_str_tuple(payload.get("reopened_evidence_ids")),
            invalidating_mutation_ids=_str_tuple(
                payload.get("invalidating_mutation_ids")
            ),
            cone_uncertain_evidence_ids=_str_tuple(
                payload.get("cone_uncertain_evidence_ids")
            ),
            journal_mutation_count=int(payload["journal_mutation_count"]),
            query_valid_time=int(payload["query_valid_time"]),
            query_knowledge_time=int(payload["query_knowledge_time"]),
            query_clock_domain=str(payload["query_clock_domain"]),
            full_unfiltered_hypothesis_bytes=int(
                payload["full_unfiltered_hypothesis_bytes"]
            ),
            zone2_hypothesis_bytes=int(payload["zone2_hypothesis_bytes"]),
            hypothesis_compression_ratio_pct=int(
                payload["hypothesis_compression_ratio_pct"]
            ),
            base_bitemporal_invalidated_ids=_str_tuple(
                payload.get("base_bitemporal_invalidated_ids")
            ),
            base_actionable_obligation_count=int(
                payload["base_actionable_obligation_count"]
            ),
            journal_hypothesis_result=jres,
            applied_observation_ids=_str_tuple(payload.get("applied_observation_ids")),
            applied_reseal_ids=_str_tuple(payload.get("applied_reseal_ids")),
            favored_path_collapsed=False,
            missing_claim_likelihood_inferred=False,
            destructive_ranked=False,
            evidence_authenticated=False,
            attribution_established=False,
            tool_execution_granted=False,
            action_authorized=False,
            runtime_executed=False,
        )

    def workspace_record_observation(
        self,
        entry_rel_path: str,
        journal_db: str | Path,
        observation: OrgDiscriminatorObservationSpec,
        *,
        query_clock_domain: str | None = None,
    ) -> OrgObservationRecordReceipt:
        """Durably ingests a trust-floor gated read-discriminator observation into SQLite WAL (Slice 80)."""
        req: dict[str, Any] = {
            "command": "workspace-record-observation",
            "entry_path": entry_rel_path,
            "journal_db": str(Path(journal_db).resolve()),
            **observation.to_wire_dict(),
        }
        if query_clock_domain is not None:
            req["query_clock_domain"] = query_clock_domain
        exit_code, payload = self._invoke_rpc(req)
        ok = validate_host_wire_response(exit_code, payload)
        if not ok:
            raise GraphEngineError(
                f"org-context-record-observation-rejected:{payload.get('error', 'unknown')}"
            )
        for forbidden_flag in (
            "evidence_authenticated",
            "attribution_established",
            "tool_execution_granted",
            "action_authorized",
            "runtime_executed",
        ):
            if bool(payload.get(forbidden_flag, False)):
                raise GraphEngineError(
                    f"wire-observation-receipt-authority-leak:{forbidden_flag}"
                )
        return OrgObservationRecordReceipt(
            recorded=bool(payload["recorded"]),
            changed=bool(payload["changed"]),
            observation_id=str(payload["observation_id"]),
            branch_id=str(payload["branch_id"]),
            evidence_id=str(payload["evidence_id"]),
            observed_value=str(payload["observed_value"]),
            proposer_role=str(payload["proposer_role"]),
            strong_witness=bool(payload["strong_witness"]),
            observed_valid_time=int(payload["observed_valid_time"]),
            observed_knowledge_time=int(payload["observed_knowledge_time"]),
            clock_domain=str(payload["clock_domain"]),
            total_observations=int(payload["total_observations"]),
            causal_event_id=str(payload["causal_event_id"]),
            digest=str(payload["digest"]),
            evidence_authenticated=False,
            attribution_established=False,
            tool_execution_granted=False,
            action_authorized=False,
            runtime_executed=False,
        )

    def workspace_reseal_evidence(
        self,
        entry_rel_path: str,
        journal_db: str | Path,
        reseal: OrgEvidenceResealSpec,
        *,
        base_evidence_seals: Sequence[OrgEvidenceBitemporalSealSpec] = (),
    ) -> OrgEvidenceResealReceipt:
        """Durably records a monotone bitemporal evidence re-seal into SQLite WAL (Slice 80)."""
        req: dict[str, Any] = {
            "command": "workspace-reseal-evidence",
            "entry_path": entry_rel_path,
            "journal_db": str(Path(journal_db).resolve()),
            "base_evidence_seals": [s.to_wire_dict() for s in base_evidence_seals],
            **reseal.to_wire_dict(),
        }
        exit_code, payload = self._invoke_rpc(req)
        ok = validate_host_wire_response(exit_code, payload)
        if not ok:
            raise GraphEngineError(
                f"org-context-reseal-evidence-rejected:{payload.get('error', 'unknown')}"
            )
        for forbidden_flag in (
            "evidence_authenticated",
            "attribution_established",
            "tool_execution_granted",
            "action_authorized",
            "runtime_executed",
        ):
            if bool(payload.get(forbidden_flag, False)):
                raise GraphEngineError(
                    f"wire-reseal-receipt-authority-leak:{forbidden_flag}"
                )
        return OrgEvidenceResealReceipt(
            recorded=bool(payload["recorded"]),
            changed=bool(payload["changed"]),
            reseal_id=str(payload["reseal_id"]),
            evidence_id=str(payload["evidence_id"]),
            subject_identity=str(payload["subject_identity"]),
            resealed_valid_time=int(payload["resealed_valid_time"]),
            resealed_knowledge_time=int(payload["resealed_knowledge_time"]),
            clock_domain=str(payload["clock_domain"]),
            proposer_role=str(payload["proposer_role"]),
            observation_ref=str(payload["observation_ref"]),
            total_reseals=int(payload["total_reseals"]),
            causal_event_id=str(payload["causal_event_id"]),
            digest=str(payload["digest"]),
            evidence_authenticated=False,
            attribution_established=False,
            tool_execution_granted=False,
            action_authorized=False,
            runtime_executed=False,
        )

    def workspace_counterfactual_discriminator_fork(
        self,
        workspace_root: str | Path,
        entry_rel_path: str,
        journal_db: str | Path,
        evidence_nodes: Sequence[OrgEvidenceLineageNodeSpec],
        hypotheses: Sequence[OrgCompetingHypothesisSpec],
        branches: Sequence[OrgHypothesisBranchSpec],
        *,
        target_branch_id: str | None = None,
        candidate_outcomes: Sequence[str] = (),
        observations: Sequence[OrgDiscriminatorObservationSpec] = (),
        evidence_reseals: Sequence[OrgEvidenceResealSpec] = (),
        query_valid_time: int = 0,
        query_knowledge_time: int = 0,
        query_clock_domain: str = "org.bitemporal.epoch-sec.v1",
        evidence_seals: Sequence[OrgEvidenceBitemporalSealSpec] = (),
        policy: OrgHypothesisMatrixPolicySpec | None = None,
        branch_costs: Mapping[str, int] | None = None,
        extra_mutations: Sequence[OrgBitemporalMutation] = (),
    ) -> OrgWorkspaceCounterfactualForkResult:
        """Read-only SQLite WAL counterfactual what-if fork & concurrent conflict audit (Slice 81)."""
        req: dict[str, Any] = {
            "command": "workspace-counterfactual-discriminator-fork",
            "workspace_root": str(Path(workspace_root).resolve()),
            "entry_path": entry_rel_path,
            "journal_db": str(Path(journal_db).resolve()),
            "evidence_nodes": [n.to_wire_dict() for n in evidence_nodes],
            "hypotheses": [h.to_wire_dict() for h in hypotheses],
            "branches": [b.to_wire_dict() for b in branches],
            "evidence_seals": [s.to_wire_dict() for s in evidence_seals],
            "query_valid_time": int(query_valid_time),
            "query_knowledge_time": int(query_knowledge_time),
            "query_clock_domain": query_clock_domain,
        }
        if target_branch_id is not None:
            req["target_branch_id"] = target_branch_id
        if candidate_outcomes:
            req["candidate_outcomes"] = list(candidate_outcomes)
        if observations:
            req["observations"] = [o.to_wire_dict() for o in observations]
        if evidence_reseals:
            req["evidence_reseals"] = [r.to_wire_dict() for r in evidence_reseals]
        if policy is not None:
            req["policy"] = policy.to_wire_dict()
        if branch_costs:
            req["branch_costs"] = {str(k): int(v) for k, v in branch_costs.items()}
        if extra_mutations:
            req["extra_mutations"] = [m.to_wire_dict() for m in extra_mutations]

        exit_code, payload = self._invoke_rpc(req)
        ok = validate_host_wire_response(exit_code, payload)
        if not ok:
            raise GraphEngineError(
                f"org-context-counterfactual-fork-rejected:{payload.get('error', 'unknown')}"
            )
        if payload.get("replay_scope") != "hypothetical":
            raise GraphEngineError(
                f"wire-counterfactual-fork-invalid-scope:{payload.get('replay_scope')!r}"
            )
        if bool(payload.get("wal_mutated", True)):
            raise GraphEngineError("wire-counterfactual-fork-wal-mutation-violation")
        for forbidden_flag in (
            "favored_path_collapsed",
            "missing_claim_likelihood_inferred",
            "evidence_authenticated",
            "attribution_established",
            "tool_execution_granted",
            "action_authorized",
            "runtime_executed",
        ):
            if bool(payload.get(forbidden_flag, False)):
                raise GraphEngineError(
                    f"wire-counterfactual-fork-invariant-violation:{forbidden_flag}"
                )
        def _str_tuple(raw: Any) -> tuple[str, ...]:
            return tuple(str(x) for x in (raw or ()))

        raw_conc = payload["concurrent_reconciliation"]
        if bool(raw_conc.get("silent_conflict_overwritten", False)) or bool(
            raw_conc.get("wal_mutated", False)
        ):
            raise GraphEngineError("wire-concurrent-reconciliation-invariant-violation")
        conc = OrgConcurrentReconciliationReport(
            conflict_free=bool(raw_conc["conflict_free"]),
            silent_conflict_overwritten=False,
            wal_mutated=False,
            admitted_observation_ids=_str_tuple(raw_conc.get("admitted_observation_ids")),
            quarantined_observation_ids=_str_tuple(
                raw_conc.get("quarantined_observation_ids")
            ),
            observation_conflicts=tuple(
                OrgConcurrentObservationConflict(
                    branch_id=str(c["branch_id"]),
                    clock_domain=str(c["clock_domain"]),
                    observed_valid_time=int(c["observed_valid_time"]),
                    observation_id_a=str(c["observation_id_a"]),
                    observed_value_a=str(c["observed_value_a"]),
                    observation_id_b=str(c["observation_id_b"]),
                    observed_value_b=str(c["observed_value_b"]),
                    reason=str(c["reason"]),
                    quarantined=bool(c["quarantined"]),
                    digest=str(c["digest"]),
                )
                for c in raw_conc.get("observation_conflicts", ())
            ),
            merged_reseal_ids=_str_tuple(raw_conc.get("merged_reseal_ids")),
            quarantined_reseal_ids=_str_tuple(raw_conc.get("quarantined_reseal_ids")),
            reseal_conflicts=tuple(
                OrgConcurrentResealConflict(
                    evidence_id=str(c["evidence_id"]),
                    reseal_id_a=str(c["reseal_id_a"]),
                    reseal_id_b=str(c["reseal_id_b"]),
                    subject_a=str(c["subject_a"]),
                    subject_b=str(c["subject_b"]),
                    clock_domain_a=str(c["clock_domain_a"]),
                    clock_domain_b=str(c["clock_domain_b"]),
                    reason=str(c["reason"]),
                    quarantined=bool(c["quarantined"]),
                    digest=str(c["digest"]),
                )
                for c in raw_conc.get("reseal_conflicts", ())
            ),
            semantic_digest=str(raw_conc["semantic_digest"]),
            evidence_authenticated=False,
            attribution_established=False,
            tool_execution_granted=False,
            action_authorized=False,
            runtime_executed=False,
        )
        sims: list[OrgCounterfactualDiscriminatorFork] = []
        for raw_f in payload.get("fork_simulations", ()):
            if raw_f.get("branch_kind") != "read-discriminator":
                raise GraphEngineError(
                    f"wire-counterfactual-fork-non-read-branch:{raw_f.get('branch_kind')!r}"
                )
            if bool(raw_f.get("wal_mutated", True)) or bool(
                raw_f.get("action_authorized", False)
            ):
                raise GraphEngineError("wire-counterfactual-fork-entry-violation")
            projs = tuple(
                OrgCounterfactualOutcomeProjection(
                    branch_id=str(p["branch_id"]),
                    simulated_outcome=str(p["simulated_outcome"]),
                    replay_scope="hypothetical",
                    wal_mutated=False,
                    surviving_hypothesis_ids=_str_tuple(
                        p.get("surviving_hypothesis_ids")
                    ),
                    contradicted_hypothesis_ids=_str_tuple(
                        p.get("contradicted_hypothesis_ids")
                    ),
                    lineage_invalidated_hypothesis_ids=_str_tuple(
                        p.get("lineage_invalidated_hypothesis_ids")
                    ),
                    eliminated_hypothesis_ids=_str_tuple(
                        p.get("eliminated_hypothesis_ids")
                    ),
                    surviving_count=int(p["surviving_count"]),
                    contradicted_count=int(p["contradicted_count"]),
                    lineage_invalidated_count=int(p["lineage_invalidated_count"]),
                    eliminated_count=int(p["eliminated_count"]),
                    semantic_digest=str(p["semantic_digest"]),
                    evidence_authenticated=False,
                    attribution_established=False,
                    tool_execution_granted=False,
                    action_authorized=False,
                    runtime_executed=False,
                )
                for p in raw_f.get("outcome_projections", ())
            )
            sims.append(
                OrgCounterfactualDiscriminatorFork(
                    branch_id=str(raw_f["branch_id"]),
                    branch_kind="read-discriminator",
                    observation_cost=int(raw_f["observation_cost"]),
                    replay_scope="hypothetical",
                    wal_mutated=False,
                    initial_surviving_hypothesis_ids=_str_tuple(
                        raw_f.get("initial_surviving_hypothesis_ids")
                    ),
                    initial_surviving_count=int(raw_f["initial_surviving_count"]),
                    worst_case_remaining_surviving=int(
                        raw_f["worst_case_remaining_surviving"]
                    ),
                    best_case_remaining_surviving=int(
                        raw_f["best_case_remaining_surviving"]
                    ),
                    guaranteed_eliminated_count=int(
                        raw_f["guaranteed_eliminated_count"]
                    ),
                    outcome_projections=projs,
                    favored_path_collapsed=False,
                    missing_claim_likelihood_inferred=False,
                    destructive_fork_rejected=True,
                    semantic_digest=str(raw_f["semantic_digest"]),
                    evidence_authenticated=False,
                    attribution_established=False,
                    tool_execution_granted=False,
                    action_authorized=False,
                    runtime_executed=False,
                )
            )
        return OrgWorkspaceCounterfactualForkResult(
            replay_scope="hypothetical",
            wal_mutated=False,
            query_valid_time=int(payload["query_valid_time"]),
            query_knowledge_time=int(payload["query_knowledge_time"]),
            query_clock_domain=str(payload["query_clock_domain"]),
            zone1_prefix_digest=str(payload.get("zone1_prefix_digest", "")),
            concurrent_reconciliation=conc,
            fork_simulations=tuple(sims),
            recommended_branch_ids=_str_tuple(payload.get("recommended_branch_ids")),
            favored_path_collapsed=False,
            missing_claim_likelihood_inferred=False,
            destructive_fork_rejected=True,
            evidence_authenticated=False,
            attribution_established=False,
            tool_execution_granted=False,
            action_authorized=False,
            runtime_executed=False,
        )

    @staticmethod
    def _decode_adjudicated_reconciliation(
        raw_rep: Mapping[str, Any],
    ) -> OrgAdjudicatedReconciliationReport:
        if not bool(raw_rep.get("raw_history_preserved", False)):
            raise GraphEngineError("wire-adjudicated-reconciliation-raw-history-violation")
        for forbidden_flag in (
            "evidence_authenticated",
            "attribution_established",
            "tool_execution_granted",
            "action_authorized",
            "runtime_executed",
        ):
            if bool(raw_rep.get(forbidden_flag, False)):
                raise GraphEngineError(
                    f"wire-adjudicated-reconciliation-authority-violation:{forbidden_flag}"
                )

        def _str_tuple(raw: Any) -> tuple[str, ...]:
            return tuple(str(x) for x in (raw or ()))

        def _obs_conflicts(raw: Any) -> tuple[OrgConcurrentObservationConflict, ...]:
            return tuple(
                OrgConcurrentObservationConflict(
                    branch_id=str(c["branch_id"]),
                    clock_domain=str(c["clock_domain"]),
                    observed_valid_time=int(c["observed_valid_time"]),
                    observation_id_a=str(c["observation_id_a"]),
                    observed_value_a=str(c["observed_value_a"]),
                    observation_id_b=str(c["observation_id_b"]),
                    observed_value_b=str(c["observed_value_b"]),
                    reason=str(c["reason"]),
                    quarantined=bool(c["quarantined"]),
                    digest=str(c["digest"]),
                )
                for c in (raw or ())
            )

        return OrgAdjudicatedReconciliationReport(
            conflict_free=bool(raw_rep["conflict_free"]),
            raw_history_preserved=True,
            raw_observation_ids=_str_tuple(raw_rep.get("raw_observation_ids")),
            admitted_observation_ids=_str_tuple(raw_rep.get("admitted_observation_ids")),
            superseded_observation_ids=_str_tuple(raw_rep.get("superseded_observation_ids")),
            quarantined_observation_ids=_str_tuple(raw_rep.get("quarantined_observation_ids")),
            raw_observation_conflicts=_obs_conflicts(raw_rep.get("raw_observation_conflicts")),
            unresolved_observation_conflicts=_obs_conflicts(
                raw_rep.get("unresolved_observation_conflicts")
            ),
            resolved_conflict_digests=_str_tuple(raw_rep.get("resolved_conflict_digests")),
            inconclusive_conflict_digests=_str_tuple(
                raw_rep.get("inconclusive_conflict_digests")
            ),
            applied_adjudication_ids=_str_tuple(raw_rep.get("applied_adjudication_ids")),
            merged_reseal_ids=_str_tuple(raw_rep.get("merged_reseal_ids")),
            quarantined_reseal_ids=_str_tuple(raw_rep.get("quarantined_reseal_ids")),
            reseal_conflicts=tuple(
                OrgConcurrentResealConflict(
                    evidence_id=str(c["evidence_id"]),
                    reseal_id_a=str(c["reseal_id_a"]),
                    reseal_id_b=str(c["reseal_id_b"]),
                    subject_a=str(c["subject_a"]),
                    subject_b=str(c["subject_b"]),
                    clock_domain_a=str(c["clock_domain_a"]),
                    clock_domain_b=str(c["clock_domain_b"]),
                    reason=str(c["reason"]),
                    quarantined=bool(c["quarantined"]),
                    digest=str(c["digest"]),
                )
                for c in (raw_rep.get("reseal_conflicts") or ())
            ),
            semantic_digest=str(raw_rep["semantic_digest"]),
            evidence_authenticated=False,
            attribution_established=False,
            tool_execution_granted=False,
            action_authorized=False,
            runtime_executed=False,
        )

    @classmethod
    def _decode_decision_tree_node(
        cls,
        raw_node: Mapping[str, Any],
    ) -> OrgDecisionTreeNode:
        node_kind = str(raw_node["node_kind"])
        if node_kind not in ("leaf", "branch"):
            raise GraphEngineError(f"wire-decision-tree-invalid-node-kind:{node_kind!r}")
        branch_kind = str(raw_node.get("branch_kind", "read-discriminator"))
        if branch_kind != "read-discriminator":
            raise GraphEngineError(f"wire-decision-tree-non-read-branch:{branch_kind!r}")
        children = tuple(
            OrgDecisionTreeChild(
                predicted_outcome=str(ch["predicted_outcome"]),
                subtree=cls._decode_decision_tree_node(ch["subtree"]),
            )
            for ch in (raw_node.get("children") or ())
        )
        return OrgDecisionTreeNode(
            node_kind="leaf" if node_kind == "leaf" else "branch",
            branch_id=str(raw_node.get("branch_id", "")),
            branch_kind="read-discriminator",
            step_cost=int(raw_node["step_cost"]),
            cumulative_cost=int(raw_node["cumulative_cost"]),
            depth=int(raw_node["depth"]),
            remaining_surviving_count=int(raw_node["remaining_surviving_count"]),
            surviving_hypothesis_ids=tuple(
                str(x) for x in (raw_node.get("surviving_hypothesis_ids") or ())
            ),
            worst_case_remaining_surviving=int(raw_node["worst_case_remaining_surviving"]),
            best_case_remaining_surviving=int(raw_node["best_case_remaining_surviving"]),
            worst_case_total_cost=int(raw_node["worst_case_total_cost"]),
            children=children,
        )

    def workspace_adjudicate_observation_conflict(
        self,
        workspace_root: str | Path,
        entry_rel_path: str,
        journal_db: str | Path,
        adjudication: OrgConflictAdjudicationSpec,
    ) -> OrgConflictAdjudicationReceipt:
        """Trust-floor gated durable SQLite WAL conflict adjudication ceremony (Slice 82)."""
        req: dict[str, Any] = {
            "command": "workspace-adjudicate-observation-conflict",
            "workspace_root": str(Path(workspace_root).resolve()),
            "entry_path": entry_rel_path,
            "journal_db": str(Path(journal_db).resolve()),
            **adjudication.to_wire_dict(),
        }
        exit_code, payload = self._invoke_rpc(req)
        ok = validate_host_wire_response(exit_code, payload)
        if not ok:
            raise GraphEngineError(
                f"org-context-conflict-adjudication-rejected:{payload.get('error', 'unknown')}"
            )
        if not bool(payload.get("raw_history_preserved", False)):
            raise GraphEngineError("wire-conflict-adjudication-raw-history-violation")
        for forbidden_flag in (
            "evidence_authenticated",
            "attribution_established",
            "tool_execution_granted",
            "action_authorized",
            "runtime_executed",
        ):
            if bool(payload.get(forbidden_flag, False)):
                raise GraphEngineError(
                    f"wire-conflict-adjudication-authority-violation:{forbidden_flag}"
                )
        adj_rep = self._decode_adjudicated_reconciliation(
            payload["adjudicated_reconciliation"]
        )
        return OrgConflictAdjudicationReceipt(
            recorded=bool(payload["recorded"]),
            changed=bool(payload["changed"]),
            adjudication_id=str(payload["adjudication_id"]),
            conflict_digest=str(payload["conflict_digest"]),
            adjudicator_role=str(payload["adjudicator_role"]),
            decision=str(payload["decision"]),
            winning_observation_id=str(payload.get("winning_observation_id", "")),
            clock_domain=str(payload["clock_domain"]),
            adjudicated_valid_time=int(payload["adjudicated_valid_time"]),
            adjudicated_knowledge_time=int(payload["adjudicated_knowledge_time"]),
            rationale=str(payload.get("rationale", "")),
            branch_id=str(payload["branch_id"]),
            total_adjudications=int(payload["total_adjudications"]),
            raw_observation_count=int(payload["raw_observation_count"]),
            raw_history_preserved=True,
            causal_event_id=str(payload.get("causal_event_id", "")),
            digest=str(payload["digest"]),
            zone1_prefix_digest=str(payload.get("zone1_prefix_digest", "")),
            adjudicated_reconciliation=adj_rep,
            evidence_authenticated=False,
            attribution_established=False,
            tool_execution_granted=False,
            action_authorized=False,
            runtime_executed=False,
        )

    def workspace_plan_discriminator_tree(
        self,
        workspace_root: str | Path,
        entry_rel_path: str,
        journal_db: str | Path,
        evidence_nodes: Sequence[OrgEvidenceLineageNodeSpec],
        hypotheses: Sequence[OrgCompetingHypothesisSpec],
        branches: Sequence[OrgHypothesisBranchSpec],
        *,
        max_depth: int = 2,
        observations: Sequence[OrgDiscriminatorObservationSpec] = (),
        evidence_reseals: Sequence[OrgEvidenceResealSpec] = (),
        adjudications: Sequence[OrgConflictAdjudicationSpec] = (),
        query_valid_time: int = 0,
        query_knowledge_time: int = 0,
        query_clock_domain: str = "org.bitemporal.epoch-sec.v1",
        evidence_seals: Sequence[OrgEvidenceBitemporalSealSpec] = (),
        policy: OrgHypothesisMatrixPolicySpec | None = None,
        branch_costs: Mapping[str, int] | None = None,
        extra_mutations: Sequence[OrgBitemporalMutation] = (),
    ) -> OrgBoundedDecisionTreePlanResult:
        """Read-only SQLite WAL bounded-horizon sequential read-discriminator decision tree (Slice 82)."""
        req: dict[str, Any] = {
            "command": "workspace-plan-discriminator-tree",
            "workspace_root": str(Path(workspace_root).resolve()),
            "entry_path": entry_rel_path,
            "journal_db": str(Path(journal_db).resolve()),
            "evidence_nodes": [n.to_wire_dict() for n in evidence_nodes],
            "hypotheses": [h.to_wire_dict() for h in hypotheses],
            "branches": [b.to_wire_dict() for b in branches],
            "evidence_seals": [s.to_wire_dict() for s in evidence_seals],
            "query_valid_time": int(query_valid_time),
            "query_knowledge_time": int(query_knowledge_time),
            "query_clock_domain": query_clock_domain,
            "max_depth": int(max_depth),
        }
        if observations:
            req["observations"] = [o.to_wire_dict() for o in observations]
        if evidence_reseals:
            req["evidence_reseals"] = [r.to_wire_dict() for r in evidence_reseals]
        if adjudications:
            req["adjudications"] = [a.to_wire_dict() for a in adjudications]
        if policy is not None:
            req["policy"] = policy.to_wire_dict()
        if branch_costs:
            req["branch_costs"] = {str(k): int(v) for k, v in branch_costs.items()}
        if extra_mutations:
            req["extra_mutations"] = [m.to_wire_dict() for m in extra_mutations]

        exit_code, payload = self._invoke_rpc(req)
        ok = validate_host_wire_response(exit_code, payload)
        if not ok:
            raise GraphEngineError(
                f"org-context-decision-tree-plan-rejected:{payload.get('error', 'unknown')}"
            )
        if payload.get("replay_scope") != "hypothetical":
            raise GraphEngineError(
                f"wire-decision-tree-invalid-scope:{payload.get('replay_scope')!r}"
            )
        if bool(payload.get("wal_mutated", True)):
            raise GraphEngineError("wire-decision-tree-wal-mutation-violation")
        if not bool(payload.get("all_nodes_read_discriminators", False)):
            raise GraphEngineError("wire-decision-tree-destructive-branch-leak")
        for forbidden_flag in (
            "favored_path_collapsed",
            "missing_claim_likelihood_inferred",
            "evidence_authenticated",
            "attribution_established",
            "tool_execution_granted",
            "action_authorized",
            "runtime_executed",
        ):
            if bool(payload.get(forbidden_flag, False)):
                raise GraphEngineError(
                    f"wire-decision-tree-invariant-violation:{forbidden_flag}"
                )
        root_node = self._decode_decision_tree_node(payload["root_node"])
        adj_rep = self._decode_adjudicated_reconciliation(
            payload["adjudicated_reconciliation"]
        )
        return OrgBoundedDecisionTreePlanResult(
            replay_scope="hypothetical",
            wal_mutated=False,
            query_valid_time=int(payload["query_valid_time"]),
            query_knowledge_time=int(payload["query_knowledge_time"]),
            query_clock_domain=str(payload["query_clock_domain"]),
            zone1_prefix_digest=str(payload.get("zone1_prefix_digest", "")),
            requested_max_depth=int(payload["requested_max_depth"]),
            effective_max_depth=int(payload["effective_max_depth"]),
            initial_surviving_hypothesis_ids=tuple(
                str(x) for x in (payload.get("initial_surviving_hypothesis_ids") or ())
            ),
            initial_surviving_count=int(payload["initial_surviving_count"]),
            recommended_first_branch_id=str(payload.get("recommended_first_branch_id", "")),
            tree_depth=int(payload["tree_depth"]),
            worst_case_remaining_surviving=int(payload["worst_case_remaining_surviving"]),
            best_case_remaining_surviving=int(payload["best_case_remaining_surviving"]),
            guaranteed_eliminated_count=int(payload["guaranteed_eliminated_count"]),
            worst_case_total_cost=int(payload["worst_case_total_cost"]),
            all_nodes_read_discriminators=True,
            excluded_destructive_branch_ids=tuple(
                str(x) for x in (payload.get("excluded_destructive_branch_ids") or ())
            ),
            root_node=root_node,
            adjudicated_reconciliation=adj_rep,
            favored_path_collapsed=False,
            missing_claim_likelihood_inferred=False,
            semantic_digest=str(payload["semantic_digest"]),
            invalidated_evidence_ids=tuple(
                str(x) for x in (payload.get("invalidated_evidence_ids") or ())
            ),
            lineage_signature_digest=str(payload.get("lineage_signature_digest", "")),
            evidence_authenticated=False,
            attribution_established=False,
            tool_execution_granted=False,
            action_authorized=False,
            runtime_executed=False,
        )

    def _decode_embedded_decision_tree_plan(
        self,
        raw: Mapping[str, Any],
        *,
        query_valid_time: int,
        query_knowledge_time: int,
        query_clock_domain: str,
        zone1_prefix_digest: str,
    ) -> OrgBoundedDecisionTreePlanResult:
        if raw.get("replay_scope") != "hypothetical":
            raise GraphEngineError(
                f"wire-replanned-tree-invalid-scope:{raw.get('replay_scope')!r}"
            )
        if bool(raw.get("wal_mutated", True)):
            raise GraphEngineError("wire-replanned-tree-wal-mutation-violation")
        if not bool(raw.get("all_nodes_read_discriminators", False)):
            raise GraphEngineError("wire-replanned-tree-destructive-branch-leak")
        return OrgBoundedDecisionTreePlanResult(
            replay_scope="hypothetical",
            wal_mutated=False,
            query_valid_time=int(raw.get("query_valid_time", query_valid_time)),
            query_knowledge_time=int(raw.get("query_knowledge_time", query_knowledge_time)),
            query_clock_domain=str(raw.get("query_clock_domain", query_clock_domain)),
            zone1_prefix_digest=str(raw.get("zone1_prefix_digest", zone1_prefix_digest)),
            requested_max_depth=int(raw["requested_max_depth"]),
            effective_max_depth=int(raw["effective_max_depth"]),
            initial_surviving_hypothesis_ids=tuple(
                str(x) for x in (raw.get("initial_surviving_hypothesis_ids") or ())
            ),
            initial_surviving_count=int(raw["initial_surviving_count"]),
            recommended_first_branch_id=str(raw.get("recommended_first_branch_id", "")),
            tree_depth=int(raw["tree_depth"]),
            worst_case_remaining_surviving=int(raw["worst_case_remaining_surviving"]),
            best_case_remaining_surviving=int(raw["best_case_remaining_surviving"]),
            guaranteed_eliminated_count=int(raw["guaranteed_eliminated_count"]),
            worst_case_total_cost=int(raw["worst_case_total_cost"]),
            all_nodes_read_discriminators=True,
            excluded_destructive_branch_ids=tuple(
                str(x) for x in (raw.get("excluded_destructive_branch_ids") or ())
            ),
            root_node=self._decode_decision_tree_node(raw["root_node"]),
            adjudicated_reconciliation=self._decode_adjudicated_reconciliation(
                raw["adjudicated_reconciliation"]
            ),
            favored_path_collapsed=False,
            missing_claim_likelihood_inferred=False,
            semantic_digest=str(raw["semantic_digest"]),
            invalidated_evidence_ids=tuple(
                str(x) for x in (raw.get("invalidated_evidence_ids") or ())
            ),
            lineage_signature_digest=str(raw.get("lineage_signature_digest", "")),
            evidence_authenticated=False,
            attribution_established=False,
            tool_execution_granted=False,
            action_authorized=False,
            runtime_executed=False,
        )

    def workspace_advance_discriminator_tree(
        self,
        workspace_root: str | Path,
        entry_rel_path: str,
        journal_db: str | Path,
        prior_plan: OrgBoundedDecisionTreePlanResult | Mapping[str, Any],
        evidence_nodes: Sequence[OrgEvidenceLineageNodeSpec],
        hypotheses: Sequence[OrgCompetingHypothesisSpec],
        branches: Sequence[OrgHypothesisBranchSpec],
        *,
        observations: Sequence[OrgDiscriminatorObservationSpec] = (),
        evidence_reseals: Sequence[OrgEvidenceResealSpec] = (),
        adjudications: Sequence[OrgConflictAdjudicationSpec] = (),
        baseline_observation_ids: Sequence[str] | None = None,
        prior_invalidated_evidence_ids: Sequence[str] | None = None,
        expected_prior_plan_digest: str | None = None,
        max_depth: int | None = None,
        query_valid_time: int = 0,
        query_knowledge_time: int = 0,
        query_clock_domain: str = "org.bitemporal.epoch-sec.v1",
        evidence_seals: Sequence[OrgEvidenceBitemporalSealSpec] = (),
        policy: OrgHypothesisMatrixPolicySpec | None = None,
        branch_costs: Mapping[str, int] | None = None,
        extra_mutations: Sequence[OrgBitemporalMutation] = (),
    ) -> OrgDecisionTreeCursorResult:
        """Read-only SQLite WAL adaptive decision-tree cursor advancement & fail-closed replanning (Slice 83)."""
        prior_wire = (
            prior_plan.to_wire_dict()
            if isinstance(prior_plan, OrgBoundedDecisionTreePlanResult)
            else dict(prior_plan)
        )
        req: dict[str, Any] = {
            "command": "workspace-advance-discriminator-tree",
            "workspace_root": str(Path(workspace_root).resolve()),
            "entry_path": entry_rel_path,
            "journal_db": str(Path(journal_db).resolve()),
            "prior_plan": prior_wire,
            "evidence_nodes": [n.to_wire_dict() for n in evidence_nodes],
            "hypotheses": [h.to_wire_dict() for h in hypotheses],
            "branches": [b.to_wire_dict() for b in branches],
            "evidence_seals": [s.to_wire_dict() for s in evidence_seals],
            "query_valid_time": int(query_valid_time),
            "query_knowledge_time": int(query_knowledge_time),
            "query_clock_domain": query_clock_domain,
        }
        if observations:
            req["observations"] = [o.to_wire_dict() for o in observations]
        if evidence_reseals:
            req["evidence_reseals"] = [r.to_wire_dict() for r in evidence_reseals]
        if adjudications:
            req["adjudications"] = [a.to_wire_dict() for a in adjudications]
        if baseline_observation_ids is not None:
            req["baseline_observation_ids"] = [str(x) for x in baseline_observation_ids]
        if prior_invalidated_evidence_ids is not None:
            req["prior_invalidated_evidence_ids"] = [str(x) for x in prior_invalidated_evidence_ids]
        if expected_prior_plan_digest is not None:
            req["expected_prior_plan_digest"] = str(expected_prior_plan_digest)
        if max_depth is not None:
            req["max_depth"] = int(max_depth)
        if policy is not None:
            req["policy"] = policy.to_wire_dict()
        if branch_costs:
            req["branch_costs"] = {str(k): int(v) for k, v in branch_costs.items()}
        if extra_mutations:
            req["extra_mutations"] = [m.to_wire_dict() for m in extra_mutations]

        exit_code, payload = self._invoke_rpc(req)
        ok = validate_host_wire_response(exit_code, payload)
        if not ok:
            raise GraphEngineError(
                f"org-context-decision-tree-cursor-rejected:{payload.get('error', 'unknown')}"
            )
        if payload.get("scope") != "hypothetical":
            raise GraphEngineError(
                f"wire-decision-tree-cursor-invalid-scope:{payload.get('scope')!r}"
            )
        if bool(payload.get("wal_mutated", True)):
            raise GraphEngineError("wire-decision-tree-cursor-wal-mutation-violation")
        if not bool(payload.get("all_nodes_read_discriminators", False)):
            raise GraphEngineError("wire-decision-tree-cursor-destructive-branch-leak")
        for forbidden_flag in (
            "favored_path_collapsed",
            "evidence_authenticated",
            "attribution_established",
            "tool_execution_granted",
            "action_authorized",
            "destructive_auto_authorized",
            "runtime_executed",
        ):
            if bool(payload.get(forbidden_flag, False)):
                raise GraphEngineError(
                    f"wire-decision-tree-cursor-invariant-violation:{forbidden_flag}"
                )
        status_str = str(payload["status"])
        if status_str not in ("on-track", "converged", "replan-required"):
            raise GraphEngineError(f"wire-decision-tree-cursor-invalid-status:{status_str!r}")
        qvt = int(payload["query_valid_time"])
        qkt = int(payload["query_knowledge_time"])
        qdom = str(payload["query_clock_domain"])
        z1 = str(payload.get("zone1_prefix_digest", ""))
        active_node = self._decode_decision_tree_node(payload["active_node"])
        adj_rep = self._decode_adjudicated_reconciliation(
            payload["adjudicated_reconciliation"]
        )
        raw_replanned = payload.get("replanned_plan")
        replanned_plan = (
            self._decode_embedded_decision_tree_plan(
                raw_replanned,
                query_valid_time=qvt,
                query_knowledge_time=qkt,
                query_clock_domain=qdom,
                zone1_prefix_digest=z1,
            )
            if isinstance(raw_replanned, Mapping)
            else None
        )
        steps = tuple(
            OrgDecisionTreeCursorStep(
                step_index=int(st["step_index"]),
                branch_id=str(st["branch_id"]),
                observation_id=str(st["observation_id"]),
                observed_value=str(st["observed_value"]),
                matched_outcome=str(st["matched_outcome"]),
                remaining_depth_after=int(st["remaining_depth_after"]),
                remaining_surviving_count_after=int(st["remaining_surviving_count_after"]),
            )
            for st in (payload.get("walked_steps") or ())
        )
        return OrgDecisionTreeCursorResult(
            scope="hypothetical",
            wal_mutated=False,
            query_valid_time=qvt,
            query_knowledge_time=qkt,
            query_clock_domain=qdom,
            zone1_prefix_digest=z1,
            status=status_str,  # type: ignore[arg-type]
            replan_reasons=tuple(str(x) for x in (payload.get("replan_reasons") or ())),
            fast_path_hit=bool(payload["fast_path_hit"]),
            replan_executed=bool(payload["replan_executed"]),
            prior_plan_digest=str(payload["prior_plan_digest"]),
            prior_lineage_signature_digest=str(payload["prior_lineage_signature_digest"]),
            live_lineage_signature_digest=str(payload["live_lineage_signature_digest"]),
            prior_invalidated_evidence_ids=tuple(
                str(x) for x in (payload.get("prior_invalidated_evidence_ids") or ())
            ),
            live_invalidated_evidence_ids=tuple(
                str(x) for x in (payload.get("live_invalidated_evidence_ids") or ())
            ),
            walked_steps=steps,
            walked_step_count=int(payload["walked_step_count"]),
            prior_tree_depth=int(payload["prior_tree_depth"]),
            active_node=active_node,
            remaining_depth=int(payload["remaining_depth"]),
            recommended_next_branch_id=str(payload.get("recommended_next_branch_id", "")),
            remaining_surviving_hypothesis_ids=tuple(
                str(x) for x in (payload.get("remaining_surviving_hypothesis_ids") or ())
            ),
            remaining_surviving_count=int(payload["remaining_surviving_count"]),
            worst_case_remaining_surviving=int(payload["worst_case_remaining_surviving"]),
            best_case_remaining_surviving=int(payload["best_case_remaining_surviving"]),
            worst_case_total_cost=int(payload["worst_case_total_cost"]),
            all_nodes_read_discriminators=True,
            excluded_destructive_branch_ids=tuple(
                str(x) for x in (payload.get("excluded_destructive_branch_ids") or ())
            ),
            replanned_plan=replanned_plan,
            adjudicated_reconciliation=adj_rep,
            favored_path_collapsed=False,
            semantic_digest=str(payload["semantic_digest"]),
            evidence_authenticated=False,
            attribution_established=False,
            tool_execution_granted=False,
            action_authorized=False,
            destructive_auto_authorized=False,
            runtime_executed=False,
        )

    def workspace_build_handover_envelope(
        self,
        workspace_root: str | Path,
        entry_rel_path: str,
        journal_db: str | Path,
        prior_plan: OrgBoundedDecisionTreePlanResult | Mapping[str, Any],
        evidence_nodes: Sequence[OrgEvidenceLineageNodeSpec],
        hypotheses: Sequence[OrgCompetingHypothesisSpec],
        branches: Sequence[OrgHypothesisBranchSpec],
        *,
        observations: Sequence[OrgDiscriminatorObservationSpec] = (),
        evidence_reseals: Sequence[OrgEvidenceResealSpec] = (),
        adjudications: Sequence[OrgConflictAdjudicationSpec] = (),
        baseline_observation_ids: Sequence[str] | None = None,
        prior_invalidated_evidence_ids: Sequence[str] | None = None,
        expected_prior_plan_digest: str | None = None,
        max_depth: int | None = None,
        query_valid_time: int = 0,
        query_knowledge_time: int = 0,
        query_clock_domain: str = "org.bitemporal.epoch-sec.v1",
        evidence_seals: Sequence[OrgEvidenceBitemporalSealSpec] = (),
        policy: OrgHypothesisMatrixPolicySpec | None = None,
        branch_costs: Mapping[str, int] | None = None,
        extra_mutations: Sequence[OrgBitemporalMutation] = (),
    ) -> OrgInvestigationHandoverEnvelope:
        """Read-only SQLite WAL converged investigation handover envelope sealing (Slice 84)."""
        prior_wire = (
            prior_plan.to_wire_dict()
            if isinstance(prior_plan, OrgBoundedDecisionTreePlanResult)
            else dict(prior_plan)
        )
        req: dict[str, Any] = {
            "command": "workspace-build-handover-envelope",
            "workspace_root": str(Path(workspace_root).resolve()),
            "entry_path": entry_rel_path,
            "journal_db": str(Path(journal_db).resolve()),
            "prior_plan": prior_wire,
            "evidence_nodes": [n.to_wire_dict() for n in evidence_nodes],
            "hypotheses": [h.to_wire_dict() for h in hypotheses],
            "branches": [b.to_wire_dict() for b in branches],
            "evidence_seals": [s.to_wire_dict() for s in evidence_seals],
            "query_valid_time": int(query_valid_time),
            "query_knowledge_time": int(query_knowledge_time),
            "query_clock_domain": query_clock_domain,
        }
        if observations:
            req["observations"] = [o.to_wire_dict() for o in observations]
        if evidence_reseals:
            req["evidence_reseals"] = [r.to_wire_dict() for r in evidence_reseals]
        if adjudications:
            req["adjudications"] = [a.to_wire_dict() for a in adjudications]
        if baseline_observation_ids is not None:
            req["baseline_observation_ids"] = [str(x) for x in baseline_observation_ids]
        if prior_invalidated_evidence_ids is not None:
            req["prior_invalidated_evidence_ids"] = [
                str(x) for x in prior_invalidated_evidence_ids
            ]
        if expected_prior_plan_digest is not None:
            req["expected_prior_plan_digest"] = str(expected_prior_plan_digest)
        if max_depth is not None:
            req["max_depth"] = int(max_depth)
        if policy is not None:
            req["policy"] = policy.to_wire_dict()
        if branch_costs:
            req["branch_costs"] = {str(k): int(v) for k, v in branch_costs.items()}
        if extra_mutations:
            req["extra_mutations"] = [m.to_wire_dict() for m in extra_mutations]

        exit_code, payload = self._invoke_rpc(req)
        ok = validate_host_wire_response(exit_code, payload)
        if not ok:
            raise GraphEngineError(
                f"org-context-handover-envelope-rejected:{payload.get('error', 'unknown')}"
            )
        if payload.get("scope") != "hypothetical":
            raise GraphEngineError(
                f"wire-handover-envelope-invalid-scope:{payload.get('scope')!r}"
            )
        if bool(payload.get("wal_mutated", True)):
            raise GraphEngineError("wire-handover-envelope-wal-mutation-violation")
        for forbidden_flag in (
            "favored_path_collapsed",
            "evidence_authenticated",
            "attribution_established",
            "tool_execution_granted",
            "action_authorized",
            "destructive_auto_authorized",
            "runtime_executed",
        ):
            if bool(payload.get(forbidden_flag, False)):
                raise GraphEngineError(
                    f"wire-handover-envelope-invariant-violation:{forbidden_flag}"
                )
        status_str = str(payload["status"])
        if status_str not in ("ready-for-approval", "not-converged"):
            raise GraphEngineError(
                f"wire-handover-envelope-invalid-status:{status_str!r}"
            )
        cursor_status_str = str(payload["cursor_status"])
        if cursor_status_str not in ("on-track", "converged", "replan-required"):
            raise GraphEngineError(
                f"wire-handover-envelope-invalid-cursor-status:{cursor_status_str!r}"
            )
        summaries: list[OrgCompetingHypothesisHandoverSummary] = []
        for s in payload.get("competing_hypothesis_summaries") or ():
            st = str(s["status"])
            if st not in ("surviving", "contradicted-with-witness", "lineage-invalidated"):
                raise GraphEngineError(f"wire-handover-summary-invalid-status:{st!r}")
            summaries.append(
                OrgCompetingHypothesisHandoverSummary(
                    hypothesis_id=str(s["hypothesis_id"]),
                    claim=str(s["claim"]),
                    status=st,  # type: ignore[arg-type]
                    supporting_evidence_ids=tuple(
                        str(x) for x in (s.get("supporting_evidence_ids") or ())
                    ),
                    contradicting_evidence_ids=tuple(
                        str(x) for x in (s.get("contradicting_evidence_ids") or ())
                    ),
                    strong_contradiction_witnesses=tuple(
                        str(x) for x in (s.get("strong_contradiction_witnesses") or ())
                    ),
                    stale_lineage_refs=tuple(
                        str(x) for x in (s.get("stale_lineage_refs") or ())
                    ),
                    open_questions=tuple(
                        str(x) for x in (s.get("open_questions") or ())
                    ),
                )
            )
        candidates: list[OrgCandidateRemediationProposal] = []
        for p in payload.get("candidate_proposals") or ():
            if (
                str(p.get("branch_kind", "")) != "destructive-remediation"
                or not bool(p.get("candidate_proposal_only", False))
                or bool(p.get("action_authorized", False))
                or bool(p.get("runtime_executed", False))
            ):
                raise GraphEngineError("wire-handover-candidate-proposal-invariant-violation")
            candidates.append(
                OrgCandidateRemediationProposal(
                    branch_id=str(p["branch_id"]),
                    question=str(p["question"]),
                    proposer=str(p["proposer"]),
                    branch_kind="destructive-remediation",
                    evidence_refs=tuple(str(x) for x in (p.get("evidence_refs") or ())),
                    candidate_proposal_only=True,
                    action_authorized=False,
                    runtime_executed=False,
                )
            )
        return OrgInvestigationHandoverEnvelope(
            scope="hypothetical",
            wal_mutated=False,
            query_valid_time=int(payload["query_valid_time"]),
            query_knowledge_time=int(payload["query_knowledge_time"]),
            query_clock_domain=str(payload["query_clock_domain"]),
            zone1_prefix_digest=str(payload.get("zone1_prefix_digest", "")),
            status=status_str,  # type: ignore[arg-type]
            not_ready_reasons=tuple(
                str(x) for x in (payload.get("not_ready_reasons") or ())
            ),
            winning_hypothesis_id=str(payload.get("winning_hypothesis_id", "")),
            surviving_hypothesis_ids=tuple(
                str(x) for x in (payload.get("surviving_hypothesis_ids") or ())
            ),
            contradicted_hypothesis_ids=tuple(
                str(x) for x in (payload.get("contradicted_hypothesis_ids") or ())
            ),
            lineage_invalidated_hypothesis_ids=tuple(
                str(x)
                for x in (payload.get("lineage_invalidated_hypothesis_ids") or ())
            ),
            competing_hypothesis_count=int(payload["competing_hypothesis_count"]),
            competing_hypothesis_summaries=tuple(summaries),
            open_question_count=int(payload["open_question_count"]),
            open_questions=tuple(str(x) for x in (payload.get("open_questions") or ())),
            candidate_proposals=tuple(candidates),
            sealed_invalidated_evidence_ids=tuple(
                str(x) for x in (payload.get("sealed_invalidated_evidence_ids") or ())
            ),
            sealed_lineage_signature_digest=str(
                payload["sealed_lineage_signature_digest"]
            ),
            sealed_clock_domain=str(payload["sealed_clock_domain"]),
            cursor_status=cursor_status_str,  # type: ignore[arg-type]
            cursor_semantic_digest=str(payload.get("cursor_semantic_digest", "")),
            prior_plan_digest=str(payload.get("prior_plan_digest", "")),
            adjudication_count=int(payload.get("adjudication_count", 0)),
            unresolved_conflict_count=int(payload.get("unresolved_conflict_count", 0)),
            envelope_digest=str(payload["envelope_digest"]),
            favored_path_collapsed=False,
            evidence_authenticated=False,
            attribution_established=False,
            tool_execution_granted=False,
            action_authorized=False,
            destructive_auto_authorized=False,
            runtime_executed=False,
        )

    def workspace_evaluate_handover_approval(
        self,
        workspace_root: str | Path,
        entry_rel_path: str,
        journal_db: str | Path,
        envelope: OrgInvestigationHandoverEnvelope | Mapping[str, Any],
        attestation: OrgHandoverApprovalAttestationSpec | Mapping[str, Any],
        evidence_nodes: Sequence[OrgEvidenceLineageNodeSpec],
        *,
        evidence_seals: Sequence[OrgEvidenceBitemporalSealSpec] = (),
        observations: Sequence[OrgDiscriminatorObservationSpec] = (),
        evidence_reseals: Sequence[OrgEvidenceResealSpec] = (),
        adjudications: Sequence[OrgConflictAdjudicationSpec] = (),
        query_valid_time: int = 0,
        query_knowledge_time: int = 0,
        query_clock_domain: str = "org.bitemporal.epoch-sec.v1",
        extra_mutations: Sequence[OrgBitemporalMutation] = (),
        live_unresolved_conflict: bool = False,
    ) -> OrgExternalHandoffVerdict:
        """Read-only SQLite WAL 8-guard external signed-attestation / Cedar approval gate (Slice 84)."""
        env_wire = (
            envelope.to_wire_dict()
            if isinstance(envelope, OrgInvestigationHandoverEnvelope)
            else dict(envelope)
        )
        att_wire = (
            attestation.to_wire_dict()
            if isinstance(attestation, OrgHandoverApprovalAttestationSpec)
            else dict(attestation)
        )
        req: dict[str, Any] = {
            "command": "workspace-evaluate-handover-approval",
            "workspace_root": str(Path(workspace_root).resolve()),
            "entry_path": entry_rel_path,
            "journal_db": str(Path(journal_db).resolve()),
            "envelope": env_wire,
            "attestation": att_wire,
            "evidence_nodes": [n.to_wire_dict() for n in evidence_nodes],
            "evidence_seals": [s.to_wire_dict() for s in evidence_seals],
            "query_valid_time": int(query_valid_time),
            "query_knowledge_time": int(query_knowledge_time),
            "query_clock_domain": query_clock_domain,
            "live_unresolved_conflict": bool(live_unresolved_conflict),
        }
        if observations:
            req["observations"] = [o.to_wire_dict() for o in observations]
        if evidence_reseals:
            req["evidence_reseals"] = [r.to_wire_dict() for r in evidence_reseals]
        if adjudications:
            req["adjudications"] = [a.to_wire_dict() for a in adjudications]
        if extra_mutations:
            req["extra_mutations"] = [m.to_wire_dict() for m in extra_mutations]

        exit_code, payload = self._invoke_rpc(req)
        ok = validate_host_wire_response(exit_code, payload)
        if not ok:
            raise GraphEngineError(
                f"org-context-handover-approval-rejected:{payload.get('error', 'unknown')}"
            )
        if payload.get("scope") != "hypothetical":
            raise GraphEngineError(
                f"wire-handover-approval-invalid-scope:{payload.get('scope')!r}"
            )
        if bool(payload.get("wal_mutated", True)):
            raise GraphEngineError("wire-handover-approval-wal-mutation-violation")
        for forbidden_flag in (
            "evidence_authenticated",
            "attribution_established",
            "tool_execution_granted",
            "action_authorized",
            "inference_layer_authorized",
            "runtime_executed",
        ):
            if bool(payload.get(forbidden_flag, False)):
                raise GraphEngineError(
                    f"wire-handover-approval-invariant-violation:{forbidden_flag}"
                )
        status_str = str(payload["status"])
        if status_str not in ("handoff-ready", "rejected"):
            raise GraphEngineError(
                f"wire-handover-approval-invalid-status:{status_str!r}"
            )
        return OrgExternalHandoffVerdict(
            scope="hypothetical",
            wal_mutated=False,
            query_valid_time=int(payload["query_valid_time"]),
            query_knowledge_time=int(payload["query_knowledge_time"]),
            query_clock_domain=str(payload["query_clock_domain"]),
            zone1_prefix_digest=str(payload.get("zone1_prefix_digest", "")),
            status=status_str,  # type: ignore[arg-type]
            rejection_reasons=tuple(
                str(x) for x in (payload.get("rejection_reasons") or ())
            ),
            bound_envelope_digest=str(payload.get("bound_envelope_digest", "")),
            bound_winning_hypothesis_id=str(
                payload.get("bound_winning_hypothesis_id", "")
            ),
            bound_target_branch_id=str(payload.get("bound_target_branch_id", "")),
            bound_attestation_id=str(payload.get("bound_attestation_id", "")),
            bound_approver_id=str(payload.get("bound_approver_id", "")),
            bound_cedar_policy_digest=str(payload.get("bound_cedar_policy_digest", "")),
            bound_clock_domain=str(payload.get("bound_clock_domain", "")),
            sealed_lineage_signature_digest=str(
                payload["sealed_lineage_signature_digest"]
            ),
            live_lineage_signature_digest=str(
                payload["live_lineage_signature_digest"]
            ),
            toctou_lineage_match=bool(payload["toctou_lineage_match"]),
            verdict_digest=str(payload["verdict_digest"]),
            evidence_authenticated=False,
            attribution_established=False,
            tool_execution_granted=False,
            action_authorized=False,
            inference_layer_authorized=False,
            runtime_executed=False,
        )

    def workspace_redeem_handoff_receipt(
        self,
        workspace_root: str | Path,
        entry_rel_path: str,
        journal_db: str | Path,
        verdict: OrgExternalHandoffVerdict | Mapping[str, Any],
        receipt: OrgExternalExecutionReceiptSpec | Mapping[str, Any],
        *,
        approval_time: int = 0,
        expires_at: int | None = None,
        sealed_clock_domain: str = "",
    ) -> OrgTicketRedemptionResult:
        """One-shot idempotent handoff ticket redemption against durable SQLite WAL (Slices 85 & 86)."""
        verdict_wire = (
            verdict.to_wire_dict()
            if isinstance(verdict, OrgExternalHandoffVerdict)
            else dict(verdict)
        )
        receipt_wire = (
            receipt.to_wire_dict()
            if isinstance(receipt, OrgExternalExecutionReceiptSpec)
            else dict(receipt)
        )
        req: dict[str, Any] = {
            "command": "workspace-redeem-handoff-receipt",
            "workspace_root": str(Path(workspace_root).resolve()),
            "entry_path": entry_rel_path,
            "journal_db": str(Path(journal_db).resolve()),
            "verdict": verdict_wire,
            "receipt": receipt_wire,
            "approval_time": int(approval_time),
        }
        if expires_at is not None:
            req["expires_at"] = int(expires_at)
        if sealed_clock_domain:
            req["sealed_clock_domain"] = sealed_clock_domain
        exit_code, payload = self._invoke_rpc(req)
        ok = validate_host_wire_response(exit_code, payload)
        if not ok:
            raise GraphEngineError(
                f"org-context-handoff-redemption-rejected:{payload.get('error', 'unknown')}"
            )
        for forbidden_flag in (
            "follow_up_action_authorized",
            "retroactive_hypothesis_authenticated",
            "evidence_authenticated",
            "attribution_established",
            "tool_execution_granted",
            "action_authorized",
            "runtime_executed",
        ):
            if bool(payload.get(forbidden_flag, False)):
                raise GraphEngineError(
                    f"wire-handoff-redemption-invariant-violation:{forbidden_flag}"
                )
        status_str = str(payload["status"])
        if status_str not in ("redeemed", "idempotent-replay", "rejected"):
            raise GraphEngineError(
                f"wire-handoff-redemption-invalid-status:{status_str!r}"
            )
        raw_entry = payload.get("redeemed_entry")
        entry_obj: OrgRedemptionLedgerEntry | None = None
        if isinstance(raw_entry, Mapping):
            out_str = str(raw_entry["outcome"])
            if out_str not in ("succeeded", "failed", "rolled-back", "aborted"):
                raise GraphEngineError(
                    f"wire-handoff-redemption-invalid-outcome:{out_str!r}"
                )
            entry_obj = OrgRedemptionLedgerEntry(
                ticket_digest=str(raw_entry["ticket_digest"]),
                envelope_digest=str(raw_entry["envelope_digest"]),
                winning_hypothesis_id=str(raw_entry["winning_hypothesis_id"]),
                target_branch_id=str(raw_entry["target_branch_id"]),
                attestation_id=str(raw_entry["attestation_id"]),
                receipt_id=str(raw_entry["receipt_id"]),
                receipt_digest=str(raw_entry["receipt_digest"]),
                executor_id=str(raw_entry["executor_id"]),
                clock_domain=str(raw_entry["clock_domain"]),
                execution_time=int(raw_entry["execution_time"]),
                outcome=out_str,  # type: ignore[arg-type]
                summary=str(raw_entry.get("summary", "")),
            )
        return OrgTicketRedemptionResult(
            status=status_str,  # type: ignore[arg-type]
            rejection_reasons=tuple(
                str(x) for x in (payload.get("rejection_reasons") or ())
            ),
            changed=bool(payload["changed"]),
            ledger_before_count=int(payload["ledger_before_count"]),
            ledger_after_count=int(payload["ledger_after_count"]),
            redeemed_entry=entry_obj,
            result_digest=str(payload["result_digest"]),
            zone1_prefix_digest=str(payload.get("zone1_prefix_digest", "")),
            follow_up_action_authorized=False,
            retroactive_hypothesis_authenticated=False,
            evidence_authenticated=False,
            attribution_established=False,
            tool_execution_granted=False,
            action_authorized=False,
            runtime_executed=False,
        )

    @staticmethod
    def _parse_post_execution_closure(
        payload: Mapping[str, Any],
    ) -> OrgPostExecutionVerificationClosure:
        if payload.get("scope") != "hypothetical":
            raise GraphEngineError(
                f"wire-post-execution-invalid-scope:{payload.get('scope')!r}"
            )
        if bool(payload.get("wal_mutated", True)):
            raise GraphEngineError("wire-post-execution-wal-mutation-violation")
        for forbidden_flag in (
            "follow_up_auto_authorized",
            "retroactive_hypothesis_authenticated",
            "evidence_authenticated",
            "attribution_established",
            "tool_execution_granted",
            "action_authorized",
            "runtime_executed",
        ):
            if bool(payload.get(forbidden_flag, False)):
                raise GraphEngineError(
                    f"wire-post-execution-invariant-violation:{forbidden_flag}"
                )
        status_str = str(payload["status"])
        if status_str not in (
            "verified-stable",
            "regression-reopen-required",
            "awaiting-redemption",
        ):
            raise GraphEngineError(
                f"wire-post-execution-invalid-status:{status_str!r}"
            )
        summaries = tuple(
            OrgCompetingHypothesisHandoverSummary(
                hypothesis_id=str(s["hypothesis_id"]),
                claim=str(s["claim"]),
                status=str(s["status"]),  # type: ignore[arg-type]
                supporting_evidence_ids=tuple(
                    str(x) for x in (s.get("supporting_evidence_ids") or ())
                ),
                contradicting_evidence_ids=tuple(
                    str(x) for x in (s.get("contradicting_evidence_ids") or ())
                ),
                strong_contradiction_witnesses=tuple(
                    str(x) for x in (s.get("strong_contradiction_witnesses") or ())
                ),
                stale_lineage_refs=tuple(
                    str(x) for x in (s.get("stale_lineage_refs") or ())
                ),
                open_questions=tuple(
                    str(x) for x in (s.get("open_questions") or ())
                ),
            )
            for s in (payload.get("competing_hypothesis_summaries") or ())
        )
        return OrgPostExecutionVerificationClosure(
            scope="hypothetical",
            wal_mutated=False,
            status=status_str,  # type: ignore[arg-type]
            reopen_reasons=tuple(
                str(x) for x in (payload.get("reopen_reasons") or ())
            ),
            bound_envelope_digest=str(payload["bound_envelope_digest"]),
            bound_ticket_digest=str(payload.get("bound_ticket_digest", "")),
            bound_winning_hypothesis_id=str(
                payload.get("bound_winning_hypothesis_id", "")
            ),
            bound_target_branch_id=str(payload.get("bound_target_branch_id", "")),
            bound_receipt_id=str(payload.get("bound_receipt_id", "")),
            bound_execution_outcome=str(payload.get("bound_execution_outcome", "")),
            post_surviving_hypothesis_ids=tuple(
                str(x) for x in (payload.get("post_surviving_hypothesis_ids") or ())
            ),
            competing_hypothesis_count=int(payload["competing_hypothesis_count"]),
            competing_hypothesis_summaries=summaries,
            open_question_count=int(payload["open_question_count"]),
            post_verification_zone1_digest=str(
                payload.get("post_verification_zone1_digest", "")
            ),
            zone1_prefix_digest=str(
                payload.get(
                    "zone1_prefix_digest",
                    payload.get("post_verification_zone1_digest", ""),
                )
            ),
            verification_time=int(payload["verification_time"]),
            clock_domain=str(payload["clock_domain"]),
            closure_digest=str(payload["closure_digest"]),
            follow_up_auto_authorized=False,
            retroactive_hypothesis_authenticated=False,
            evidence_authenticated=False,
            attribution_established=False,
            tool_execution_granted=False,
            action_authorized=False,
            runtime_executed=False,
        )

    def workspace_verify_post_execution(
        self,
        workspace_root: str | Path,
        entry_rel_path: str,
        journal_db: str | Path,
        envelope_digest: str,
        evidence_nodes: Sequence[OrgEvidenceLineageNodeSpec],
        hypotheses: Sequence[OrgCompetingHypothesisSpec],
        branches: Sequence[OrgHypothesisBranchSpec],
        *,
        ticket_digest: str = "",
        evidence_seals: Sequence[OrgEvidenceBitemporalSealSpec] = (),
        observations: Sequence[OrgDiscriminatorObservationSpec] = (),
        evidence_reseals: Sequence[OrgEvidenceResealSpec] = (),
        adjudications: Sequence[OrgConflictAdjudicationSpec] = (),
        verification_time: int = 0,
        query_valid_time: int | None = None,
        query_knowledge_time: int | None = None,
        query_clock_domain: str = "org.bitemporal.epoch-sec.v1",
        extra_mutations: Sequence[OrgBitemporalMutation] = (),
        unresolved_post_execution_conflict: bool = False,
        policy: OrgHypothesisMatrixPolicySpec | None = None,
    ) -> OrgPostExecutionVerificationClosure:
        """Read-only post-execution non-collapsing bitemporal verification closure (Slice 85)."""
        qvt = int(verification_time if query_valid_time is None else query_valid_time)
        qkt = int(verification_time if query_knowledge_time is None else query_knowledge_time)
        req: dict[str, Any] = {
            "command": "workspace-verify-post-execution",
            "workspace_root": str(Path(workspace_root).resolve()),
            "entry_path": entry_rel_path,
            "journal_db": str(Path(journal_db).resolve()),
            "envelope_digest": envelope_digest,
            "evidence_nodes": [n.to_wire_dict() for n in evidence_nodes],
            "hypotheses": [h.to_wire_dict() for h in hypotheses],
            "branches": [b.to_wire_dict() for b in branches],
            "evidence_seals": [s.to_wire_dict() for s in evidence_seals],
            "verification_time": int(verification_time),
            "query_valid_time": qvt,
            "query_knowledge_time": qkt,
            "query_clock_domain": query_clock_domain,
            "unresolved_post_execution_conflict": bool(unresolved_post_execution_conflict),
        }
        if ticket_digest:
            req["ticket_digest"] = ticket_digest
        if observations:
            req["observations"] = [o.to_wire_dict() for o in observations]
        if evidence_reseals:
            req["evidence_reseals"] = [r.to_wire_dict() for r in evidence_reseals]
        if adjudications:
            req["adjudications"] = [a.to_wire_dict() for a in adjudications]
        if extra_mutations:
            req["extra_mutations"] = [m.to_wire_dict() for m in extra_mutations]
        if policy is not None:
            req["policy"] = policy.to_wire_dict()

        exit_code, payload = self._invoke_rpc(req)
        ok = validate_host_wire_response(exit_code, payload)
        if not ok:
            raise GraphEngineError(
                f"org-context-post-execution-verification-rejected:{payload.get('error', 'unknown')}"
            )
        return self._parse_post_execution_closure(payload)

    def workspace_revoke_handoff_ticket(
        self,
        workspace_root: str | Path,
        entry_rel_path: str,
        journal_db: str | Path,
        verdict: OrgExternalHandoffVerdict | Mapping[str, Any],
        revocation: OrgTicketRevocationSpec | Mapping[str, Any],
        *,
        approval_time: int = 0,
        sealed_clock_domain: str = "",
    ) -> OrgTicketRevocationResult:
        """Append-only signed-attestation handoff ticket revocation against SQLite WAL (Slice 86)."""
        verdict_wire = (
            verdict.to_wire_dict()
            if isinstance(verdict, OrgExternalHandoffVerdict)
            else dict(verdict)
        )
        rev_wire = (
            revocation.to_wire_dict()
            if isinstance(revocation, OrgTicketRevocationSpec)
            else dict(revocation)
        )
        req: dict[str, Any] = {
            "command": "workspace-revoke-handoff-ticket",
            "workspace_root": str(Path(workspace_root).resolve()),
            "entry_path": entry_rel_path,
            "journal_db": str(Path(journal_db).resolve()),
            "verdict": verdict_wire,
            "revocation": rev_wire,
            "approval_time": int(approval_time),
        }
        if sealed_clock_domain:
            req["sealed_clock_domain"] = sealed_clock_domain
        exit_code, payload = self._invoke_rpc(req)
        ok = validate_host_wire_response(exit_code, payload)
        if not ok:
            raise GraphEngineError(
                f"org-context-handoff-revocation-rejected:{payload.get('error', 'unknown')}"
            )
        for forbidden_flag in (
            "follow_up_action_authorized",
            "prior_redemption_erased",
            "evidence_authenticated",
            "attribution_established",
            "tool_execution_granted",
            "action_authorized",
            "runtime_executed",
        ):
            if bool(payload.get(forbidden_flag, False)):
                raise GraphEngineError(
                    f"wire-handoff-revocation-invariant-violation:{forbidden_flag}"
                )
        status_str = str(payload["status"])
        if status_str not in ("revoked", "idempotent-replay", "rejected"):
            raise GraphEngineError(
                f"wire-handoff-revocation-invalid-status:{status_str!r}"
            )
        raw_entry = payload.get("revocation_entry")
        entry_obj: OrgTicketRevocationLedgerEntry | None = None
        if isinstance(raw_entry, Mapping):
            entry_obj = OrgTicketRevocationLedgerEntry(
                revocation_id=str(raw_entry["revocation_id"]),
                revocation_digest=str(raw_entry["revocation_digest"]),
                ticket_digest=str(raw_entry["ticket_digest"]),
                envelope_digest=str(raw_entry["envelope_digest"]),
                revoker_id=str(raw_entry["revoker_id"]),
                clock_domain=str(raw_entry["clock_domain"]),
                revoked_at=int(raw_entry["revoked_at"]),
                reason_code=str(raw_entry["reason_code"]),
                signature_ref=str(raw_entry.get("signature_ref", "")),
                summary=str(raw_entry.get("summary", "")),
            )
        return OrgTicketRevocationResult(
            status=status_str,  # type: ignore[arg-type]
            rejection_reasons=tuple(
                str(x) for x in (payload.get("rejection_reasons") or ())
            ),
            changed=bool(payload["changed"]),
            revocation_ledger_before_count=int(payload["revocation_ledger_before_count"]),
            revocation_ledger_after_count=int(payload["revocation_ledger_after_count"]),
            revocation_entry=entry_obj,
            redemption_ledger_count=int(payload["redemption_ledger_count"]),
            zone1_prefix_digest=str(payload.get("zone1_prefix_digest", "")),
            follow_up_action_authorized=False,
            prior_redemption_erased=False,
            evidence_authenticated=False,
            attribution_established=False,
            tool_execution_granted=False,
            action_authorized=False,
            runtime_executed=False,
        )

    def workspace_export_audit_archive(
        self,
        workspace_root: str | Path,
        entry_rel_path: str,
        journal_db: str | Path,
        verdict: OrgExternalHandoffVerdict | Mapping[str, Any],
        evidence_nodes: Sequence[OrgEvidenceLineageNodeSpec],
        hypotheses: Sequence[OrgCompetingHypothesisSpec],
        branches: Sequence[OrgHypothesisBranchSpec],
        *,
        envelope_digest: str = "",
        approval_time: int = 0,
        expires_at: int = 0,
        verification_time: int = 0,
        audit_time: int | None = None,
        evidence_seals: Sequence[OrgEvidenceBitemporalSealSpec] = (),
        observations: Sequence[OrgDiscriminatorObservationSpec] = (),
        evidence_reseals: Sequence[OrgEvidenceResealSpec] = (),
        adjudications: Sequence[OrgConflictAdjudicationSpec] = (),
        query_valid_time: int | None = None,
        query_knowledge_time: int | None = None,
        query_clock_domain: str = "org.bitemporal.epoch-sec.v1",
        extra_mutations: Sequence[OrgBitemporalMutation] = (),
        unresolved_post_execution_conflict: bool = False,
        policy: OrgHypothesisMatrixPolicySpec | None = None,
    ) -> OrgInvestigationAuditArchiveBundle:
        """Read-only immutable cross-session investigation audit archive closure (Slice 86)."""
        verdict_wire = (
            verdict.to_wire_dict()
            if isinstance(verdict, OrgExternalHandoffVerdict)
            else dict(verdict)
        )
        qvt = int(verification_time if query_valid_time is None else query_valid_time)
        qkt = int(verification_time if query_knowledge_time is None else query_knowledge_time)
        at = int(verification_time if audit_time is None else audit_time)
        req: dict[str, Any] = {
            "command": "workspace-export-audit-archive",
            "workspace_root": str(Path(workspace_root).resolve()),
            "entry_path": entry_rel_path,
            "journal_db": str(Path(journal_db).resolve()),
            "verdict": verdict_wire,
            "evidence_nodes": [n.to_wire_dict() for n in evidence_nodes],
            "hypotheses": [h.to_wire_dict() for h in hypotheses],
            "branches": [b.to_wire_dict() for b in branches],
            "evidence_seals": [s.to_wire_dict() for s in evidence_seals],
            "approval_time": int(approval_time),
            "expires_at": int(expires_at),
            "verification_time": int(verification_time),
            "audit_time": at,
            "query_valid_time": qvt,
            "query_knowledge_time": qkt,
            "query_clock_domain": query_clock_domain,
            "unresolved_post_execution_conflict": bool(unresolved_post_execution_conflict),
        }
        if envelope_digest:
            req["envelope_digest"] = envelope_digest
        if observations:
            req["observations"] = [o.to_wire_dict() for o in observations]
        if evidence_reseals:
            req["evidence_reseals"] = [r.to_wire_dict() for r in evidence_reseals]
        if adjudications:
            req["adjudications"] = [a.to_wire_dict() for a in adjudications]
        if extra_mutations:
            req["extra_mutations"] = [m.to_wire_dict() for m in extra_mutations]
        if policy is not None:
            req["policy"] = policy.to_wire_dict()

        exit_code, payload = self._invoke_rpc(req)
        ok = validate_host_wire_response(exit_code, payload)
        if not ok:
            raise GraphEngineError(
                f"org-context-audit-archive-rejected:{payload.get('error', 'unknown')}"
            )
        if payload.get("scope") != "hypothetical":
            raise GraphEngineError(
                f"wire-audit-archive-invalid-scope:{payload.get('scope')!r}"
            )
        if bool(payload.get("wal_mutated", True)):
            raise GraphEngineError("wire-audit-archive-wal-mutation-violation")
        for forbidden_flag in (
            "follow_up_auto_authorized",
            "retroactive_hypothesis_authenticated",
            "evidence_authenticated",
            "attribution_established",
            "tool_execution_granted",
            "action_authorized",
            "runtime_executed",
        ):
            if bool(payload.get(forbidden_flag, False)):
                raise GraphEngineError(
                    f"wire-audit-archive-invariant-violation:{forbidden_flag}"
                )
        lifecycle_str = str(payload["lifecycle_state"])
        if lifecycle_str not in (
            "verified-closed",
            "reopened-for-regression",
            "revoked-before-redemption",
            "expired-unredeemed",
            "awaiting-redemption",
        ):
            raise GraphEngineError(
                f"wire-audit-archive-invalid-lifecycle:{lifecycle_str!r}"
            )
        raw_closure = payload.get("post_verification_closure")
        if not isinstance(raw_closure, Mapping):
            raise GraphEngineError("wire-audit-archive-missing-post-verification-closure")
        closure = self._parse_post_execution_closure(raw_closure)
        return OrgInvestigationAuditArchiveBundle(
            scope="hypothetical",
            wal_mutated=False,
            archive_digest=str(payload["archive_digest"]),
            envelope_digest=str(payload["envelope_digest"]),
            verdict_status=str(payload["verdict_status"]),  # type: ignore[arg-type]
            ticket_digest=str(payload.get("ticket_digest", "")),
            approval_time=int(payload["approval_time"]),
            expires_at=int(payload["expires_at"]),
            audit_time=int(payload["audit_time"]),
            lifecycle_state=lifecycle_str,  # type: ignore[arg-type]
            redemption_status=str(payload["redemption_status"]),  # type: ignore[arg-type]
            redemption_count=int(payload["redemption_count"]),
            revocation_count=int(payload["revocation_count"]),
            verification_status=str(payload["verification_status"]),  # type: ignore[arg-type]
            reopen_reasons=tuple(
                str(x) for x in (payload.get("reopen_reasons") or ())
            ),
            competing_hypothesis_count=int(payload["competing_hypothesis_count"]),
            zone1_prefix_digest=str(payload.get("zone1_prefix_digest", "")),
            post_verification_closure=closure,
            follow_up_auto_authorized=False,
            retroactive_hypothesis_authenticated=False,
            evidence_authenticated=False,
            attribution_established=False,
            tool_execution_granted=False,
            action_authorized=False,
            runtime_executed=False,
        )

    def workspace_verify_audit_archive(
        self,
        workspace_root: str | Path,
        entry_rel_path: str,
        journal_db: str | Path,
        verdict: OrgExternalHandoffVerdict | Mapping[str, Any],
        claimed_archive: OrgInvestigationAuditArchiveBundle | Mapping[str, Any],
        evidence_nodes: Sequence[OrgEvidenceLineageNodeSpec],
        hypotheses: Sequence[OrgCompetingHypothesisSpec],
        branches: Sequence[OrgHypothesisBranchSpec],
        *,
        envelope_digest: str = "",
        approval_time: int = 0,
        expires_at: int = 0,
        verification_time: int = 0,
        audit_time: int | None = None,
        evidence_seals: Sequence[OrgEvidenceBitemporalSealSpec] = (),
        observations: Sequence[OrgDiscriminatorObservationSpec] = (),
        evidence_reseals: Sequence[OrgEvidenceResealSpec] = (),
        adjudications: Sequence[OrgConflictAdjudicationSpec] = (),
        query_valid_time: int | None = None,
        query_knowledge_time: int | None = None,
        query_clock_domain: str = "org.bitemporal.epoch-sec.v1",
        extra_mutations: Sequence[OrgBitemporalMutation] = (),
        unresolved_post_execution_conflict: bool = False,
        policy: OrgHypothesisMatrixPolicySpec | None = None,
    ) -> OrgAuditArchiveVerificationReport:
        """Read-only offline cold-replay audit archive verifier (Slice 87)."""
        verdict_wire = (
            verdict.to_wire_dict()
            if isinstance(verdict, OrgExternalHandoffVerdict)
            else dict(verdict)
        )
        claimed_wire = (
            claimed_archive.to_claimed_wire_dict()
            if isinstance(claimed_archive, OrgInvestigationAuditArchiveBundle)
            else dict(claimed_archive)
        )
        qvt = int(verification_time if query_valid_time is None else query_valid_time)
        qkt = int(verification_time if query_knowledge_time is None else query_knowledge_time)
        at = int(verification_time if audit_time is None else audit_time)
        req: dict[str, Any] = {
            "command": "workspace-verify-audit-archive",
            "workspace_root": str(Path(workspace_root).resolve()),
            "entry_path": entry_rel_path,
            "journal_db": str(Path(journal_db).resolve()),
            "verdict": verdict_wire,
            "claimed_archive": claimed_wire,
            "evidence_nodes": [n.to_wire_dict() for n in evidence_nodes],
            "hypotheses": [h.to_wire_dict() for h in hypotheses],
            "branches": [b.to_wire_dict() for b in branches],
            "evidence_seals": [s.to_wire_dict() for s in evidence_seals],
            "approval_time": int(approval_time),
            "expires_at": int(expires_at),
            "verification_time": int(verification_time),
            "audit_time": at,
            "query_valid_time": qvt,
            "query_knowledge_time": qkt,
            "query_clock_domain": query_clock_domain,
            "unresolved_post_execution_conflict": bool(unresolved_post_execution_conflict),
        }
        if envelope_digest:
            req["envelope_digest"] = envelope_digest
        if observations:
            req["observations"] = [o.to_wire_dict() for o in observations]
        if evidence_reseals:
            req["evidence_reseals"] = [r.to_wire_dict() for r in evidence_reseals]
        if adjudications:
            req["adjudications"] = [a.to_wire_dict() for a in adjudications]
        if extra_mutations:
            req["extra_mutations"] = [m.to_wire_dict() for m in extra_mutations]
        if policy is not None:
            req["policy"] = policy.to_wire_dict()

        exit_code, payload = self._invoke_rpc(req)
        ok = validate_host_wire_response(exit_code, payload)
        if not ok:
            raise GraphEngineError(
                f"org-context-audit-verify-rejected:{payload.get('error', 'unknown')}"
            )
        if payload.get("scope") != "hypothetical":
            raise GraphEngineError(
                f"wire-audit-verify-invalid-scope:{payload.get('scope')!r}"
            )
        if bool(payload.get("wal_mutated", True)):
            raise GraphEngineError("wire-audit-verify-wal-mutation-violation")
        for forbidden_flag in (
            "follow_up_auto_authorized",
            "retroactive_hypothesis_authenticated",
            "evidence_authenticated",
            "attribution_established",
            "tool_execution_granted",
            "action_authorized",
            "runtime_executed",
        ):
            if bool(payload.get(forbidden_flag, False)):
                raise GraphEngineError(
                    f"wire-audit-verify-invariant-violation:{forbidden_flag}"
                )
        status_str = str(payload["status"])
        if status_str not in ("verified-authentic", "tampered-or-drifted"):
            raise GraphEngineError(f"wire-audit-verify-invalid-status:{status_str!r}")
        return OrgAuditArchiveVerificationReport(
            scope="hypothetical",
            wal_mutated=False,
            report_digest=str(payload["report_digest"]),
            status=status_str,  # type: ignore[arg-type]
            tamper_reasons=tuple(
                str(x) for x in (payload.get("tamper_reasons") or ())
            ),
            claimed_archive_digest=str(payload["claimed_archive_digest"]),
            recomputed_archive_digest=str(payload["recomputed_archive_digest"]),
            envelope_digest=str(payload["envelope_digest"]),
            zone1_zero_drift=bool(payload["zone1_zero_drift"]),
            competing_hypotheses_preserved=bool(payload["competing_hypotheses_preserved"]),
            zero_authority_verified=bool(payload["zero_authority_verified"]),
            zone1_prefix_digest=str(payload.get("zone1_prefix_digest", "")),
            follow_up_auto_authorized=False,
            retroactive_hypothesis_authenticated=False,
            evidence_authenticated=False,
            attribution_established=False,
            tool_execution_granted=False,
            action_authorized=False,
            runtime_executed=False,
        )

    def workspace_diff_audit_archives(
        self,
        before_archive: OrgInvestigationAuditArchiveBundle | Mapping[str, Any],
        after_archive: OrgInvestigationAuditArchiveBundle | Mapping[str, Any],
    ) -> OrgAuditArchiveCustodyDiff:
        """Pure offline cross-session multi-archive chain-of-custody diff (Slice 87)."""
        before_wire = (
            before_archive.to_claimed_wire_dict()
            if isinstance(before_archive, OrgInvestigationAuditArchiveBundle)
            else dict(before_archive)
        )
        after_wire = (
            after_archive.to_claimed_wire_dict()
            if isinstance(after_archive, OrgInvestigationAuditArchiveBundle)
            else dict(after_archive)
        )
        req: dict[str, Any] = {
            "command": "workspace-diff-audit-archives",
            "before_archive": before_wire,
            "after_archive": after_wire,
        }
        exit_code, payload = self._invoke_rpc(req)
        ok = validate_host_wire_response(exit_code, payload)
        if not ok:
            raise GraphEngineError(
                f"org-context-audit-diff-rejected:{payload.get('error', 'unknown')}"
            )
        if payload.get("scope") != "hypothetical":
            raise GraphEngineError(
                f"wire-audit-diff-invalid-scope:{payload.get('scope')!r}"
            )
        if bool(payload.get("wal_mutated", True)):
            raise GraphEngineError("wire-audit-diff-wal-mutation-violation")
        for forbidden_flag in (
            "follow_up_auto_authorized",
            "retroactive_hypothesis_authenticated",
            "evidence_authenticated",
            "attribution_established",
            "tool_execution_granted",
            "action_authorized",
            "runtime_executed",
        ):
            if bool(payload.get(forbidden_flag, False)):
                raise GraphEngineError(
                    f"wire-audit-diff-invariant-violation:{forbidden_flag}"
                )
        diff_kind_str = str(payload["diff_kind"])
        if diff_kind_str not in (
            "identical-replay",
            "monotone-lifecycle-advance",
            "regression-reopened",
            "custody-divergence",
        ):
            raise GraphEngineError(
                f"wire-audit-diff-invalid-kind:{diff_kind_str!r}"
            )
        return OrgAuditArchiveCustodyDiff(
            scope="hypothetical",
            wal_mutated=False,
            diff_digest=str(payload["diff_digest"]),
            diff_kind=diff_kind_str,  # type: ignore[arg-type]
            divergence_reasons=tuple(
                str(x) for x in (payload.get("divergence_reasons") or ())
            ),
            before_archive_digest=str(payload["before_archive_digest"]),
            after_archive_digest=str(payload["after_archive_digest"]),
            envelope_digest=str(payload["envelope_digest"]),
            before_lifecycle=str(payload["before_lifecycle"]),  # type: ignore[arg-type]
            after_lifecycle=str(payload["after_lifecycle"]),  # type: ignore[arg-type]
            redemption_delta=int(payload["redemption_delta"]),
            revocation_delta=int(payload["revocation_delta"]),
            zone1_zero_drift=bool(payload["zone1_zero_drift"]),
            monotone_ledger_counters=bool(payload["monotone_ledger_counters"]),
            follow_up_auto_authorized=False,
            retroactive_hypothesis_authenticated=False,
            evidence_authenticated=False,
            attribution_established=False,
            tool_execution_granted=False,
            action_authorized=False,
            runtime_executed=False,
        )

    def workspace_seal_audit_archive(
        self,
        workspace_root: str | Path,
        entry_rel_path: str,
        journal_db: str | Path,
        seal_id: str,
        verdict: OrgExternalHandoffVerdict | Mapping[str, Any],
        evidence_nodes: Sequence[OrgEvidenceLineageNodeSpec],
        hypotheses: Sequence[OrgCompetingHypothesisSpec],
        branches: Sequence[OrgHypothesisBranchSpec],
        *,
        prev_seal_digest: str | None = None,
        sealed_at: int = 0,
        claimed_archive: OrgInvestigationAuditArchiveBundle | Mapping[str, Any] | None = None,
        envelope_digest: str = "",
        approval_time: int = 0,
        expires_at: int = 0,
        verification_time: int = 0,
        audit_time: int | None = None,
        evidence_seals: Sequence[OrgEvidenceBitemporalSealSpec] = (),
        observations: Sequence[OrgDiscriminatorObservationSpec] = (),
        evidence_reseals: Sequence[OrgEvidenceResealSpec] = (),
        adjudications: Sequence[OrgConflictAdjudicationSpec] = (),
        query_valid_time: int | None = None,
        query_knowledge_time: int | None = None,
        query_clock_domain: str = "org.bitemporal.epoch-sec.v1",
        extra_mutations: Sequence[OrgBitemporalMutation] = (),
        unresolved_post_execution_conflict: bool = False,
        policy: OrgHypothesisMatrixPolicySpec | None = None,
    ) -> OrgAuditSealAppendResult:
        """Append a verified audit archive surface to the chained WAL seal ledger (Slice 88)."""
        verdict_wire = (
            verdict.to_wire_dict()
            if isinstance(verdict, OrgExternalHandoffVerdict)
            else dict(verdict)
        )
        qvt = int(verification_time if query_valid_time is None else query_valid_time)
        qkt = int(verification_time if query_knowledge_time is None else query_knowledge_time)
        at = int(verification_time if audit_time is None else audit_time)
        req: dict[str, Any] = {
            "command": "workspace-seal-audit-archive",
            "workspace_root": str(Path(workspace_root).resolve()),
            "entry_path": entry_rel_path,
            "journal_db": str(Path(journal_db).resolve()),
            "seal_id": seal_id,
            "sealed_at": int(sealed_at),
            "verdict": verdict_wire,
            "evidence_nodes": [n.to_wire_dict() for n in evidence_nodes],
            "hypotheses": [h.to_wire_dict() for h in hypotheses],
            "branches": [b.to_wire_dict() for b in branches],
            "evidence_seals": [s.to_wire_dict() for s in evidence_seals],
            "approval_time": int(approval_time),
            "expires_at": int(expires_at),
            "verification_time": int(verification_time),
            "audit_time": at,
            "query_valid_time": qvt,
            "query_knowledge_time": qkt,
            "query_clock_domain": query_clock_domain,
            "unresolved_post_execution_conflict": bool(unresolved_post_execution_conflict),
        }
        if prev_seal_digest is not None:
            req["prev_seal_digest"] = prev_seal_digest
        if claimed_archive is not None:
            req["claimed_archive"] = (
                claimed_archive.to_claimed_wire_dict()
                if isinstance(claimed_archive, OrgInvestigationAuditArchiveBundle)
                else dict(claimed_archive)
            )
        if envelope_digest:
            req["envelope_digest"] = envelope_digest
        if observations:
            req["observations"] = [o.to_wire_dict() for o in observations]
        if evidence_reseals:
            req["evidence_reseals"] = [r.to_wire_dict() for r in evidence_reseals]
        if adjudications:
            req["adjudications"] = [a.to_wire_dict() for a in adjudications]
        if extra_mutations:
            req["extra_mutations"] = [m.to_wire_dict() for m in extra_mutations]
        if policy is not None:
            req["policy"] = policy.to_wire_dict()

        exit_code, payload = self._invoke_rpc(req)
        ok = validate_host_wire_response(exit_code, payload)
        if not ok:
            raise GraphEngineError(
                f"org-context-audit-seal-rejected:{payload.get('error', 'unknown')}"
            )
        if payload.get("scope") != "hypothetical":
            raise GraphEngineError(
                f"wire-audit-seal-invalid-scope:{payload.get('scope')!r}"
            )
        for forbidden_flag in (
            "follow_up_auto_authorized",
            "retroactive_hypothesis_authenticated",
            "evidence_authenticated",
            "attribution_established",
            "tool_execution_granted",
            "action_authorized",
            "runtime_executed",
        ):
            if bool(payload.get(forbidden_flag, False)):
                raise GraphEngineError(
                    f"wire-audit-seal-invariant-violation:{forbidden_flag}"
                )
        status_str = str(payload["status"])
        if status_str not in ("sealed-appended", "idempotent-replay", "rejected"):
            raise GraphEngineError(f"wire-audit-seal-invalid-status:{status_str!r}")
        raw_entry = payload.get("appended_entry")
        parsed_entry: OrgAuditArchiveSealEntry | None = None
        if isinstance(raw_entry, Mapping):
            surf = raw_entry.get("surface") or {}
            parsed_entry = OrgAuditArchiveSealEntry(
                seal_id=str(raw_entry["seal_id"]),
                seq_index=int(raw_entry["seq_index"]),
                prev_seal_digest=str(raw_entry.get("prev_seal_digest", "")),
                seal_digest=str(raw_entry["seal_digest"]),
                archive_digest=str(surf.get("archive_digest", "")),
                envelope_digest=str(surf.get("envelope_digest", "")),
                custody_transition=str(raw_entry.get("custody_transition", "")),
                sealed_at=int(raw_entry["sealed_at"]),
                lifecycle_state=str(surf.get("lifecycle_state", "")),
                zone1_prefix_digest=str(surf.get("zone1_prefix_digest", "")),
            )
        cver = payload.get("chain_verification") or {}
        return OrgAuditSealAppendResult(
            scope="hypothetical",
            wal_mutated=False,
            status=status_str,  # type: ignore[arg-type]
            reject_reasons=tuple(str(x) for x in (payload.get("reject_reasons") or ())),
            ledger_before_count=int(payload["ledger_before_count"]),
            ledger_after_count=int(payload["ledger_after_count"]),
            head_seal_digest=str(payload.get("head_seal_digest", "")),
            custody_transition=str(payload.get("custody_transition", "")),
            chain_valid=bool(cver.get("valid", payload.get("chain_valid", False))),
            chain_entry_count=int(cver.get("entry_count", payload["ledger_after_count"])),
            verification_status=str(payload.get("verification_status", "")),
            appended_entry=parsed_entry,
            zone1_prefix_digest=str(payload.get("zone1_prefix_digest", "")),
            follow_up_auto_authorized=False,
            retroactive_hypothesis_authenticated=False,
            evidence_authenticated=False,
            attribution_established=False,
            tool_execution_granted=False,
            action_authorized=False,
            runtime_executed=False,
        )

    def workspace_record_auditor_attestation(
        self,
        workspace_root: str | Path,
        entry_rel_path: str,
        journal_db: str | Path,
        attestation: OrgIndependentAuditorAttestationSpec | Mapping[str, Any],
        *,
        target_clock_domain: str = "org.bitemporal.epoch-sec.v1",
    ) -> OrgAuditorAttestationRecordResult:
        """Record an independent signed-attestation auditor verification in WAL (Slice 88)."""
        att_wire = (
            attestation.to_wire_dict()
            if isinstance(attestation, OrgIndependentAuditorAttestationSpec)
            else dict(attestation)
        )
        req: dict[str, Any] = {
            "command": "workspace-record-auditor-attestation",
            "workspace_root": str(Path(workspace_root).resolve()),
            "entry_path": entry_rel_path,
            "journal_db": str(Path(journal_db).resolve()),
            "target_clock_domain": target_clock_domain,
            "attestation": att_wire,
        }
        exit_code, payload = self._invoke_rpc(req)
        ok = validate_host_wire_response(exit_code, payload)
        if not ok:
            raise GraphEngineError(
                f"org-context-auditor-attestation-rejected:{payload.get('error', 'unknown')}"
            )
        if payload.get("scope") != "hypothetical":
            raise GraphEngineError(
                f"wire-auditor-attestation-invalid-scope:{payload.get('scope')!r}"
            )
        for forbidden_flag in (
            "evidence_authenticated",
            "attribution_established",
            "tool_execution_granted",
            "action_authorized",
            "runtime_executed",
        ):
            if bool(payload.get(forbidden_flag, False)):
                raise GraphEngineError(
                    f"wire-auditor-attestation-invariant-violation:{forbidden_flag}"
                )
        status_str = str(payload["status"])
        if status_str not in ("recorded", "idempotent-replay", "rejected"):
            raise GraphEngineError(
                f"wire-auditor-attestation-invalid-status:{status_str!r}"
            )
        return OrgAuditorAttestationRecordResult(
            scope="hypothetical",
            wal_mutated=False,
            status=status_str,  # type: ignore[arg-type]
            changed=bool(payload["changed"]),
            reject_reasons=tuple(str(x) for x in (payload.get("reject_reasons") or ())),
            ledger_before_count=int(payload["ledger_before_count"]),
            ledger_after_count=int(payload["ledger_after_count"]),
            attestation_id=str(payload["attestation_id"]),
            attestation_digest=str(payload["attestation_digest"]),
            auditor_id=str(payload["auditor_id"]),
            verified_seal_digest=str(payload["verified_seal_digest"]),
            target_clock_domain=str(payload.get("target_clock_domain", target_clock_domain)),
            evidence_authenticated=False,
            attribution_established=False,
            tool_execution_granted=False,
            action_authorized=False,
            runtime_executed=False,
        )

    def workspace_evaluate_auditor_quorum(
        self,
        workspace_root: str | Path,
        entry_rel_path: str,
        journal_db: str | Path,
        *,
        seal_digest: str = "",
        required_quorum: int = 2,
        target_clock_domain: str = "org.bitemporal.epoch-sec.v1",
        extra_attestations: Sequence[OrgIndependentAuditorAttestationSpec | Mapping[str, Any]] = (),
    ) -> OrgAuditorQuorumVerdict:
        """Read-only evaluation of multi-auditor independent attestation quorum (Slice 88)."""
        req: dict[str, Any] = {
            "command": "workspace-evaluate-auditor-quorum",
            "workspace_root": str(Path(workspace_root).resolve()),
            "entry_path": entry_rel_path,
            "journal_db": str(Path(journal_db).resolve()),
            "required_quorum": int(required_quorum),
            "target_clock_domain": target_clock_domain,
            "extra_attestations": [
                a.to_wire_dict()
                if isinstance(a, OrgIndependentAuditorAttestationSpec)
                else dict(a)
                for a in extra_attestations
            ],
        }
        if seal_digest:
            req["seal_digest"] = seal_digest
        exit_code, payload = self._invoke_rpc(req)
        ok = validate_host_wire_response(exit_code, payload)
        if not ok:
            raise GraphEngineError(
                f"org-context-auditor-quorum-rejected:{payload.get('error', 'unknown')}"
            )
        if payload.get("scope") != "hypothetical":
            raise GraphEngineError(
                f"wire-auditor-quorum-invalid-scope:{payload.get('scope')!r}"
            )
        if bool(payload.get("wal_mutated", True)):
            raise GraphEngineError("wire-auditor-quorum-wal-mutation-violation")
        for forbidden_flag in (
            "follow_up_auto_authorized",
            "retroactive_hypothesis_authenticated",
            "evidence_authenticated",
            "attribution_established",
            "tool_execution_granted",
            "action_authorized",
            "runtime_executed",
        ):
            if bool(payload.get(forbidden_flag, False)):
                raise GraphEngineError(
                    f"wire-auditor-quorum-invariant-violation:{forbidden_flag}"
                )
        status_str = str(payload["status"])
        if status_str not in ("quorum-reached", "quorum-pending", "quorum-rejected"):
            raise GraphEngineError(f"wire-auditor-quorum-invalid-status:{status_str!r}")
        return OrgAuditorQuorumVerdict(
            scope="hypothetical",
            wal_mutated=False,
            status=status_str,  # type: ignore[arg-type]
            required_quorum=int(payload["required_quorum"]),
            distinct_valid_auditors=tuple(
                str(x) for x in (payload.get("distinct_valid_auditors") or ())
            ),
            distinct_valid_auditor_count=int(payload["distinct_valid_auditor_count"]),
            hard_reject_reasons=tuple(
                str(x) for x in (payload.get("hard_reject_reasons") or ())
            ),
            excluded_reasons=tuple(
                str(x) for x in (payload.get("excluded_reasons") or ())
            ),
            target_seal_digest=str(payload["target_seal_digest"]),
            target_archive_digest=str(payload["target_archive_digest"]),
            target_envelope_digest=str(payload["target_envelope_digest"]),
            target_clock_domain=str(payload["target_clock_domain"]),
            quorum_digest=str(payload["quorum_digest"]),
            persisted_attestation_count=int(payload.get("persisted_attestation_count", 0)),
            extra_attestation_count=int(payload.get("extra_attestation_count", 0)),
            seal_chain_valid=bool(payload.get("seal_chain_valid", False)),
            seal_chain_length=int(payload.get("seal_chain_length", 0)),
            follow_up_auto_authorized=False,
            retroactive_hypothesis_authenticated=False,
            evidence_authenticated=False,
            attribution_established=False,
            tool_execution_granted=False,
            action_authorized=False,
            runtime_executed=False,
        )

    def _decode_audit_certificate_verification_report(
        self, payload: Mapping[str, Any]
    ) -> OrgAuditCertificateVerificationReport:
        if payload.get("scope") != "hypothetical":
            raise GraphEngineError(
                f"wire-audit-certificate-verify-invalid-scope:{payload.get('scope')!r}"
            )
        if bool(payload.get("wal_mutated", True)):
            raise GraphEngineError("wire-audit-certificate-verify-wal-mutation-violation")
        for forbidden_flag in (
            "favored_path_collapsed",
            "evidence_authenticated",
            "attribution_established",
            "tool_execution_granted",
            "action_authorized",
            "destructive_auto_authorized",
            "follow_up_auto_authorized",
            "retroactive_hypothesis_authenticated",
            "runtime_executed",
        ):
            if bool(payload.get(forbidden_flag, False)):
                raise GraphEngineError(
                    f"wire-audit-certificate-verify-invariant-violation:{forbidden_flag}"
                )
        status_str = str(payload["status"])
        if status_str not in ("certificate-valid", "certificate-invalid"):
            raise GraphEngineError(
                f"wire-audit-certificate-verify-invalid-status:{status_str!r}"
            )
        q_status = str(payload["recomputed_quorum_status"])
        if q_status not in ("quorum-reached", "quorum-pending", "quorum-rejected"):
            raise GraphEngineError(
                f"wire-audit-certificate-verify-invalid-quorum-status:{q_status!r}"
            )
        return OrgAuditCertificateVerificationReport(
            scope="hypothetical",
            wal_mutated=False,
            offline_zero_wal=True,
            status=status_str,  # type: ignore[arg-type]
            violations=tuple(str(x) for x in (payload.get("violations") or ())),
            certificate_id=str(payload["certificate_id"]),
            workspace_id=str(payload["workspace_id"]),
            target_seal_digest=str(payload["target_seal_digest"]),
            target_clock_domain=str(payload["target_clock_domain"]),
            recomputed_chain_valid=bool(payload["recomputed_chain_valid"]),
            recomputed_quorum_status=q_status,  # type: ignore[arg-type]
            recomputed_distinct_valid_auditors=tuple(
                str(x) for x in (payload.get("recomputed_distinct_valid_auditors") or ())
            ),
            recomputed_distinct_valid_auditor_count=int(
                payload["recomputed_distinct_valid_auditor_count"]
            ),
            recomputed_certificate_digest=str(payload["recomputed_certificate_digest"]),
            follow_up_auto_authorized=False,
            retroactive_hypothesis_authenticated=False,
            evidence_authenticated=False,
            attribution_established=False,
            tool_execution_granted=False,
            action_authorized=False,
            runtime_executed=False,
        )

    def workspace_export_audit_certificate(
        self,
        workspace_root: str | Path,
        entry_rel_path: str,
        journal_db: str | Path,
        certificate_id: str,
        workspace_id: str,
        *,
        target_seal_digest: str = "",
        target_clock_domain: str = "org.bitemporal.epoch-sec.v1",
        required_quorum: int = 2,
        exported_at: int = 0,
        extra_attestations: Sequence[OrgIndependentAuditorAttestationSpec | Mapping[str, Any]] = (),
    ) -> OrgAuditQuorumCertificate:
        """Read-only WAL export of a portable audit quorum certificate bundle (Slice 89)."""
        req: dict[str, Any] = {
            "command": "workspace-export-audit-certificate",
            "workspace_root": str(Path(workspace_root).resolve()),
            "entry_path": entry_rel_path,
            "journal_db": str(Path(journal_db).resolve()),
            "certificate_id": certificate_id,
            "workspace_id": workspace_id,
            "target_clock_domain": target_clock_domain,
            "required_quorum": int(required_quorum),
            "exported_at": int(exported_at),
        }
        if target_seal_digest:
            req["target_seal_digest"] = target_seal_digest
        if extra_attestations:
            req["extra_attestations"] = [
                a.to_wire_dict() if isinstance(a, OrgIndependentAuditorAttestationSpec) else dict(a)
                for a in extra_attestations
            ]
        exit_code, payload = self._invoke_rpc(req)
        ok = validate_host_wire_response(exit_code, payload)
        if not ok:
            raise GraphEngineError(
                f"org-context-export-audit-certificate-rejected:{payload.get('error', 'unknown')}"
            )
        if payload.get("scope") != "hypothetical":
            raise GraphEngineError(
                f"wire-audit-certificate-invalid-scope:{payload.get('scope')!r}"
            )
        if bool(payload.get("wal_mutated", True)):
            raise GraphEngineError("wire-audit-certificate-wal-mutation-violation")
        for forbidden_flag in (
            "favored_path_collapsed",
            "evidence_authenticated",
            "attribution_established",
            "tool_execution_granted",
            "action_authorized",
            "destructive_auto_authorized",
            "follow_up_auto_authorized",
            "retroactive_hypothesis_authenticated",
            "runtime_executed",
        ):
            if bool(payload.get(forbidden_flag, False)):
                raise GraphEngineError(
                    f"wire-audit-certificate-invariant-violation:{forbidden_flag}"
                )
        q_status = str(payload["claimed_quorum_status"])
        if q_status not in ("quorum-reached", "quorum-pending", "quorum-rejected"):
            raise GraphEngineError(
                f"wire-audit-certificate-invalid-quorum-status:{q_status!r}"
            )
        return OrgAuditQuorumCertificate(
            scope="hypothetical",
            wal_mutated=False,
            certificate_id=str(payload["certificate_id"]),
            workspace_id=str(payload["workspace_id"]),
            target_seal_digest=str(payload["target_seal_digest"]),
            target_clock_domain=str(payload["target_clock_domain"]),
            required_quorum=int(payload["required_quorum"]),
            seal_chain=tuple(dict(x) for x in (payload.get("seal_chain") or ())),
            attestations=tuple(dict(x) for x in (payload.get("attestations") or ())),
            claimed_chain_valid=bool(payload["claimed_chain_valid"]),
            claimed_quorum_status=q_status,  # type: ignore[arg-type]
            claimed_valid_auditor_count=int(payload["claimed_valid_auditor_count"]),
            claimed_certificate_digest=str(payload["claimed_certificate_digest"]),
            exported_at=int(payload["exported_at"]),
            seal_chain_length=int(payload.get("seal_chain_length", 0)),
            persisted_attestation_count=int(payload.get("persisted_attestation_count", 0)),
            raw_wire_certificate=dict(payload),
            follow_up_auto_authorized=False,
            retroactive_hypothesis_authenticated=False,
            evidence_authenticated=False,
            attribution_established=False,
            tool_execution_granted=False,
            action_authorized=False,
            runtime_executed=False,
        )

    def workspace_verify_audit_certificate(
        self,
        certificate: OrgAuditQuorumCertificate | Mapping[str, Any],
    ) -> OrgAuditCertificateVerificationReport:
        """100% zero-WAL offline verification of a portable audit quorum certificate (Slice 89)."""
        cert_wire = (
            certificate.to_wire_dict()
            if isinstance(certificate, OrgAuditQuorumCertificate)
            else dict(certificate)
        )
        req: dict[str, Any] = {
            "command": "workspace-verify-audit-certificate",
            "certificate": cert_wire,
        }
        exit_code, payload = self._invoke_rpc(req)
        ok = validate_host_wire_response(exit_code, payload)
        if not ok:
            raise GraphEngineError(
                f"org-context-verify-audit-certificate-rejected:{payload.get('error', 'unknown')}"
            )
        if not bool(payload.get("offline_zero_wal", False)):
            raise GraphEngineError("wire-audit-certificate-verify-not-zero-wal")
        return self._decode_audit_certificate_verification_report(payload)

    def workspace_evaluate_federated_audit_portfolio(
        self,
        certificates: Sequence[OrgAuditQuorumCertificate | Mapping[str, Any]],
        *,
        expected_clock_domain: str = "org.bitemporal.epoch-sec.v1",
    ) -> OrgFederatedAuditPortfolioReport:
        """100% zero-WAL offline federated multi-workspace audit certificate verifier (Slice 89)."""
        req: dict[str, Any] = {
            "command": "workspace-evaluate-federated-audit-portfolio",
            "expected_clock_domain": expected_clock_domain,
            "certificates": [
                c.to_wire_dict() if isinstance(c, OrgAuditQuorumCertificate) else dict(c)
                for c in certificates
            ],
        }
        exit_code, payload = self._invoke_rpc(req)
        ok = validate_host_wire_response(exit_code, payload)
        if not ok:
            raise GraphEngineError(
                f"org-context-federated-audit-portfolio-rejected:{payload.get('error', 'unknown')}"
            )
        if payload.get("scope") != "hypothetical":
            raise GraphEngineError(
                f"wire-federated-portfolio-invalid-scope:{payload.get('scope')!r}"
            )
        if bool(payload.get("wal_mutated", True)):
            raise GraphEngineError("wire-federated-portfolio-wal-mutation-violation")
        if not bool(payload.get("offline_zero_wal", False)):
            raise GraphEngineError("wire-federated-portfolio-not-zero-wal")
        for forbidden_flag in (
            "favored_path_collapsed",
            "evidence_authenticated",
            "attribution_established",
            "tool_execution_granted",
            "action_authorized",
            "destructive_auto_authorized",
            "follow_up_auto_authorized",
            "retroactive_hypothesis_authenticated",
            "runtime_executed",
        ):
            if bool(payload.get(forbidden_flag, False)):
                raise GraphEngineError(
                    f"wire-federated-portfolio-invariant-violation:{forbidden_flag}"
                )
        status_str = str(payload["status"])
        if status_str not in ("all-certificates-verified", "portfolio-rejected"):
            raise GraphEngineError(
                f"wire-federated-portfolio-invalid-status:{status_str!r}"
            )
        reports = tuple(
            self._decode_audit_certificate_verification_report(r)
            for r in (payload.get("certificate_reports") or ())
        )
        return OrgFederatedAuditPortfolioReport(
            scope="hypothetical",
            wal_mutated=False,
            offline_zero_wal=True,
            status=status_str,  # type: ignore[arg-type]
            violations=tuple(str(x) for x in (payload.get("violations") or ())),
            expected_clock_domain=str(payload["expected_clock_domain"]),
            certificate_count=int(payload["certificate_count"]),
            verified_certificate_count=int(payload["verified_certificate_count"]),
            failed_certificate_count=int(payload["failed_certificate_count"]),
            distinct_workspace_ids=tuple(
                str(x) for x in (payload.get("distinct_workspace_ids") or ())
            ),
            certificate_reports=reports,
            follow_up_auto_authorized=False,
            retroactive_hypothesis_authenticated=False,
            evidence_authenticated=False,
            attribution_established=False,
            tool_execution_granted=False,
            action_authorized=False,
            runtime_executed=False,
        )

    @staticmethod
    def _decode_revocation_aware_certificate_report(
        payload: Mapping[str, Any],
    ) -> OrgRevocationAwareCertificateReport:
        if payload.get("scope") != "hypothetical":
            raise GraphEngineError(
                f"wire-crl-certificate-invalid-scope:{payload.get('scope')!r}"
            )
        if bool(payload.get("wal_mutated", True)):
            raise GraphEngineError("wire-crl-certificate-wal-mutation-violation")
        for forbidden_flag in (
            "favored_path_collapsed",
            "evidence_authenticated",
            "attribution_established",
            "tool_execution_granted",
            "action_authorized",
            "destructive_auto_authorized",
            "follow_up_auto_authorized",
            "retroactive_hypothesis_authenticated",
            "runtime_executed",
        ):
            if bool(payload.get(forbidden_flag, False)):
                raise GraphEngineError(
                    f"wire-crl-certificate-invariant-violation:{forbidden_flag}"
                )
        status_str = str(payload["status"])
        if status_str not in ("valid-unrevoked", "revoked-or-invalid"):
            raise GraphEngineError(f"wire-crl-certificate-invalid-status:{status_str!r}")
        base_str = str(payload["base_status"])
        if base_str not in ("certificate-valid", "certificate-invalid"):
            raise GraphEngineError(f"wire-crl-certificate-invalid-base-status:{base_str!r}")
        quorum_str = str(payload["post_crl_quorum_status"])
        if quorum_str not in ("quorum-reached", "quorum-pending", "quorum-rejected"):
            raise GraphEngineError(f"wire-crl-certificate-invalid-quorum:{quorum_str!r}")
        return OrgRevocationAwareCertificateReport(
            scope="hypothetical",
            wal_mutated=False,
            offline_zero_wal=True,
            status=status_str,  # type: ignore[arg-type]
            violations=tuple(str(x) for x in (payload.get("violations") or ())),
            certificate_id=str(payload["certificate_id"]),
            workspace_id=str(payload["workspace_id"]),
            policy_id=str(payload["policy_id"]),
            policy_clock_domain=str(payload["policy_clock_domain"]),
            base_status=base_str,  # type: ignore[arg-type]
            explicitly_revoked=bool(payload["explicitly_revoked"]),
            matched_revocation_ids=tuple(
                str(x) for x in (payload.get("matched_revocation_ids") or ())
            ),
            ignored_untrusted_revocation_count=int(payload["ignored_untrusted_revocation_count"]),
            compromised_auditor_ids=tuple(
                str(x) for x in (payload.get("compromised_auditor_ids") or ())
            ),
            excluded_by_crl_attestation_count=int(payload["excluded_by_crl_attestation_count"]),
            post_crl_quorum_status=quorum_str,  # type: ignore[arg-type]
            post_crl_distinct_valid_auditors=tuple(
                str(x) for x in (payload.get("post_crl_distinct_valid_auditors") or ())
            ),
            post_crl_distinct_valid_auditor_count=int(
                payload["post_crl_distinct_valid_auditor_count"]
            ),
            follow_up_auto_authorized=False,
            retroactive_hypothesis_authenticated=False,
            evidence_authenticated=False,
            attribution_established=False,
            tool_execution_granted=False,
            action_authorized=False,
            runtime_executed=False,
        )

    def workspace_verify_audit_certificate_crl(
        self,
        revocation_policy: OrgAuditRevocationPolicySpec | Mapping[str, Any],
        certificate: OrgAuditQuorumCertificate | Mapping[str, Any],
    ) -> OrgRevocationAwareCertificateReport:
        """100% zero-WAL offline CRL + key-epoch verification of one certificate (Slice 90)."""
        pol_wire = (
            revocation_policy.to_wire_dict()
            if isinstance(revocation_policy, OrgAuditRevocationPolicySpec)
            else dict(revocation_policy)
        )
        cert_wire = (
            certificate.to_wire_dict()
            if isinstance(certificate, OrgAuditQuorumCertificate)
            else dict(certificate)
        )
        req: dict[str, Any] = {
            "command": "workspace-verify-audit-certificate-crl",
            "revocation_policy": pol_wire,
            "certificate": cert_wire,
        }
        exit_code, payload = self._invoke_rpc(req)
        ok = validate_host_wire_response(exit_code, payload)
        if not ok:
            raise GraphEngineError(
                f"org-context-verify-audit-certificate-crl-rejected:{payload.get('error', 'unknown')}"
            )
        if not bool(payload.get("offline_zero_wal", False)):
            raise GraphEngineError("wire-crl-certificate-verify-not-zero-wal")
        return self._decode_revocation_aware_certificate_report(payload)

    def workspace_evaluate_federated_portfolio_crl(
        self,
        revocation_policy: OrgAuditRevocationPolicySpec | Mapping[str, Any],
        certificates: Sequence[OrgAuditQuorumCertificate | Mapping[str, Any]],
        *,
        expected_clock_domain: str = "org.bitemporal.epoch-sec.v1",
    ) -> OrgRevocationAwareFederatedPortfolioReport:
        """100% zero-WAL offline CRL-aware federated multi-workspace verifier (Slice 90)."""
        pol_wire = (
            revocation_policy.to_wire_dict()
            if isinstance(revocation_policy, OrgAuditRevocationPolicySpec)
            else dict(revocation_policy)
        )
        req: dict[str, Any] = {
            "command": "workspace-evaluate-federated-portfolio-crl",
            "expected_clock_domain": expected_clock_domain,
            "revocation_policy": pol_wire,
            "certificates": [
                c.to_wire_dict() if isinstance(c, OrgAuditQuorumCertificate) else dict(c)
                for c in certificates
            ],
        }
        exit_code, payload = self._invoke_rpc(req)
        ok = validate_host_wire_response(exit_code, payload)
        if not ok:
            raise GraphEngineError(
                f"org-context-federated-portfolio-crl-rejected:{payload.get('error', 'unknown')}"
            )
        if payload.get("scope") != "hypothetical":
            raise GraphEngineError(
                f"wire-crl-federated-portfolio-invalid-scope:{payload.get('scope')!r}"
            )
        if bool(payload.get("wal_mutated", True)):
            raise GraphEngineError("wire-crl-federated-portfolio-wal-mutation-violation")
        if not bool(payload.get("offline_zero_wal", False)):
            raise GraphEngineError("wire-crl-federated-portfolio-not-zero-wal")
        for forbidden_flag in (
            "favored_path_collapsed",
            "evidence_authenticated",
            "attribution_established",
            "tool_execution_granted",
            "action_authorized",
            "destructive_auto_authorized",
            "follow_up_auto_authorized",
            "retroactive_hypothesis_authenticated",
            "runtime_executed",
        ):
            if bool(payload.get(forbidden_flag, False)):
                raise GraphEngineError(
                    f"wire-crl-federated-portfolio-invariant-violation:{forbidden_flag}"
                )
        status_str = str(payload["status"])
        if status_str not in ("all-certificates-valid-unrevoked", "portfolio-rejected-by-crl"):
            raise GraphEngineError(
                f"wire-crl-federated-portfolio-invalid-status:{status_str!r}"
            )
        base_str = str(payload["base_portfolio_status"])
        if base_str not in ("all-certificates-verified", "portfolio-rejected"):
            raise GraphEngineError(
                f"wire-crl-federated-portfolio-invalid-base-status:{base_str!r}"
            )
        reports = tuple(
            self._decode_revocation_aware_certificate_report(r)
            for r in (payload.get("certificate_crl_reports") or ())
        )
        return OrgRevocationAwareFederatedPortfolioReport(
            scope="hypothetical",
            wal_mutated=False,
            offline_zero_wal=True,
            status=status_str,  # type: ignore[arg-type]
            violations=tuple(str(x) for x in (payload.get("violations") or ())),
            policy_id=str(payload["policy_id"]),
            expected_clock_domain=str(payload["expected_clock_domain"]),
            base_portfolio_status=base_str,  # type: ignore[arg-type]
            total_certificate_count=int(payload["total_certificate_count"]),
            verified_unrevoked_count=int(payload["verified_unrevoked_count"]),
            revoked_or_invalid_count=int(payload["revoked_or_invalid_count"]),
            verified_workspace_ids=tuple(
                str(x) for x in (payload.get("verified_workspace_ids") or ())
            ),
            failed_workspace_ids=tuple(
                str(x) for x in (payload.get("failed_workspace_ids") or ())
            ),
            certificate_crl_reports=reports,
            follow_up_auto_authorized=False,
            retroactive_hypothesis_authenticated=False,
            evidence_authenticated=False,
            attribution_established=False,
            tool_execution_granted=False,
            action_authorized=False,
            runtime_executed=False,
        )

    def workspace_append_crl_snapshot(
        self,
        snapshot_id: str,
        published_at: int,
        policy: OrgAuditRevocationPolicySpec | Mapping[str, Any],
        *,
        prev_chain: Sequence[OrgCrlSnapshotEntrySpec | Mapping[str, Any]] = (),
    ) -> OrgCrlSnapshotChainAppendResult:
        """100% zero-WAL canonical hash-chained CRL snapshot appender (Slice 91)."""
        pol_wire = (
            policy.to_wire_dict()
            if isinstance(policy, OrgAuditRevocationPolicySpec)
            else dict(policy)
        )
        req: dict[str, Any] = {
            "command": "workspace-append-crl-snapshot",
            "prev_chain": [
                s.to_wire_dict() if isinstance(s, OrgCrlSnapshotEntrySpec) else dict(s)
                for s in prev_chain
            ],
            "snapshot_id": snapshot_id,
            "published_at": int(published_at),
            "policy": pol_wire,
        }
        exit_code, payload = self._invoke_rpc(req)
        ok = validate_host_wire_response(exit_code, payload)
        if not ok:
            raise GraphEngineError(
                f"org-context-append-crl-snapshot-rejected:{payload.get('error', 'unknown')}"
            )
        if bool(payload.get("wal_mutated", True)):
            raise GraphEngineError("wire-append-crl-snapshot-wal-mutation-violation")
        if not bool(payload.get("offline_zero_wal", False)):
            raise GraphEngineError("wire-append-crl-snapshot-not-zero-wal")
        for forbidden_flag in (
            "action_authorized",
            "follow_up_auto_authorized",
            "retroactive_hypothesis_authenticated",
            "runtime_executed",
        ):
            if bool(payload.get(forbidden_flag, False)):
                raise GraphEngineError(
                    f"wire-append-crl-snapshot-invariant-violation:{forbidden_flag}"
                )
        raw_chain = payload.get("crl_snapshot_chain")
        if not isinstance(raw_chain, list):
            raise GraphEngineError("wire-append-crl-snapshot-invalid-chain")
        return OrgCrlSnapshotChainAppendResult(
            offline_zero_wal=True,
            crl_snapshot_chain=tuple(dict(item) for item in raw_chain),
            head_snapshot_id=str(payload["head_snapshot_id"]),
            head_crl_seq_index=int(payload["head_crl_seq_index"]),
            head_snapshot_digest=str(payload["head_snapshot_digest"]),
            chain_length=int(payload["chain_length"]),
            crl_chain_valid=bool(payload["crl_chain_valid"]),
            wal_mutated=False,
            follow_up_auto_authorized=False,
            retroactive_hypothesis_authenticated=False,
            evidence_authenticated=False,
            attribution_established=False,
            tool_execution_granted=False,
            action_authorized=False,
            runtime_executed=False,
        )

    def workspace_verify_audit_certificate_crl_chain(
        self,
        freshness_policy: OrgCrlFreshnessPolicySpec | Mapping[str, Any],
        crl_snapshot_chain: Sequence[OrgCrlSnapshotEntrySpec | Mapping[str, Any]],
        issuer_attestations: Sequence[OrgCrlIssuerAttestationSpec | Mapping[str, Any]],
        certificate: OrgAuditQuorumCertificate | Mapping[str, Any],
    ) -> OrgFreshnessVerifiedCertificateReport:
        """100% zero-WAL offline CRL snapshot chain + freshness-fenced certificate verifier (Slice 91)."""
        fp_wire = (
            freshness_policy.to_wire_dict()
            if isinstance(freshness_policy, OrgCrlFreshnessPolicySpec)
            else dict(freshness_policy)
        )
        cert_wire = (
            certificate.to_wire_dict()
            if isinstance(certificate, OrgAuditQuorumCertificate)
            else dict(certificate)
        )
        req: dict[str, Any] = {
            "command": "workspace-verify-audit-certificate-crl-chain",
            "freshness_policy": fp_wire,
            "crl_snapshot_chain": [
                s.to_wire_dict() if isinstance(s, OrgCrlSnapshotEntrySpec) else dict(s)
                for s in crl_snapshot_chain
            ],
            "issuer_attestations": [
                a.to_wire_dict() if isinstance(a, OrgCrlIssuerAttestationSpec) else dict(a)
                for a in issuer_attestations
            ],
            "certificate": cert_wire,
        }
        exit_code, payload = self._invoke_rpc(req)
        ok = validate_host_wire_response(exit_code, payload)
        if not ok:
            raise GraphEngineError(
                f"org-context-verify-audit-certificate-crl-chain-rejected:{payload.get('error', 'unknown')}"
            )
        if payload.get("scope") != "hypothetical":
            raise GraphEngineError(
                f"wire-crl-chain-cert-invalid-scope:{payload.get('scope')!r}"
            )
        if bool(payload.get("wal_mutated", True)):
            raise GraphEngineError("wire-crl-chain-cert-wal-mutation-violation")
        if not bool(payload.get("offline_zero_wal", False)):
            raise GraphEngineError("wire-crl-chain-cert-not-zero-wal")
        for forbidden_flag in (
            "favored_path_collapsed",
            "evidence_authenticated",
            "attribution_established",
            "tool_execution_granted",
            "action_authorized",
            "destructive_auto_authorized",
            "follow_up_auto_authorized",
            "retroactive_hypothesis_authenticated",
            "runtime_executed",
        ):
            if bool(payload.get(forbidden_flag, False)):
                raise GraphEngineError(
                    f"wire-crl-chain-cert-invariant-violation:{forbidden_flag}"
                )
        status_str = str(payload["status"])
        if status_str not in ("valid-fresh-unrevoked", "rejected-by-crl-chain-or-freshness"):
            raise GraphEngineError(f"wire-crl-chain-cert-invalid-status:{status_str!r}")
        raw_sub = payload.get("crl_report")
        sub_report = (
            self._decode_revocation_aware_certificate_report(raw_sub)
            if isinstance(raw_sub, Mapping)
            else None
        )
        raw_sub_status = payload.get("crl_report_status")
        sub_status = str(raw_sub_status) if isinstance(raw_sub_status, str) else None
        raw_head_id = payload.get("head_snapshot_id")
        raw_head_seq = payload.get("head_crl_seq_index")
        raw_head_pub = payload.get("head_published_at")
        raw_age = payload.get("crl_age")
        return OrgFreshnessVerifiedCertificateReport(
            scope="hypothetical",
            wal_mutated=False,
            offline_zero_wal=True,
            status=status_str,  # type: ignore[arg-type]
            violations=tuple(str(x) for x in (payload.get("violations") or ())),
            certificate_id=str(payload["certificate_id"]),
            workspace_id=str(payload["workspace_id"]),
            target_clock_domain=str(payload["target_clock_domain"]),
            head_snapshot_id=str(raw_head_id) if isinstance(raw_head_id, str) else None,
            head_crl_seq_index=int(raw_head_seq) if isinstance(raw_head_seq, int) and not isinstance(raw_head_seq, bool) else None,
            head_published_at=int(raw_head_pub) if isinstance(raw_head_pub, int) and not isinstance(raw_head_pub, bool) else None,
            crl_age=int(raw_age) if isinstance(raw_age, int) and not isinstance(raw_age, bool) else None,
            crl_chain_valid=bool(payload["crl_chain_valid"]),
            issuer_quorum_reached=bool(payload["issuer_quorum_reached"]),
            distinct_valid_issuers=tuple(
                str(x) for x in (payload.get("distinct_valid_issuers") or ())
            ),
            distinct_valid_issuer_count=int(payload["distinct_valid_issuer_count"]),
            crl_report_status=sub_status,  # type: ignore[arg-type]
            crl_report=sub_report,
            follow_up_auto_authorized=False,
            retroactive_hypothesis_authenticated=False,
            evidence_authenticated=False,
            attribution_established=False,
            tool_execution_granted=False,
            action_authorized=False,
            runtime_executed=False,
        )

    def workspace_evaluate_federated_portfolio_crl_chain(
        self,
        freshness_policy: OrgCrlFreshnessPolicySpec | Mapping[str, Any],
        crl_snapshot_chain: Sequence[OrgCrlSnapshotEntrySpec | Mapping[str, Any]],
        issuer_attestations: Sequence[OrgCrlIssuerAttestationSpec | Mapping[str, Any]],
        certificates: Sequence[OrgAuditQuorumCertificate | Mapping[str, Any]],
    ) -> OrgFreshnessVerifiedFederatedPortfolioReport:
        """100% zero-WAL offline CRL snapshot chain + freshness-fenced federated portfolio verifier (Slice 91)."""
        fp_wire = (
            freshness_policy.to_wire_dict()
            if isinstance(freshness_policy, OrgCrlFreshnessPolicySpec)
            else dict(freshness_policy)
        )
        req: dict[str, Any] = {
            "command": "workspace-evaluate-federated-portfolio-crl-chain",
            "freshness_policy": fp_wire,
            "crl_snapshot_chain": [
                s.to_wire_dict() if isinstance(s, OrgCrlSnapshotEntrySpec) else dict(s)
                for s in crl_snapshot_chain
            ],
            "issuer_attestations": [
                a.to_wire_dict() if isinstance(a, OrgCrlIssuerAttestationSpec) else dict(a)
                for a in issuer_attestations
            ],
            "certificates": [
                c.to_wire_dict() if isinstance(c, OrgAuditQuorumCertificate) else dict(c)
                for c in certificates
            ],
        }
        exit_code, payload = self._invoke_rpc(req)
        ok = validate_host_wire_response(exit_code, payload)
        if not ok:
            raise GraphEngineError(
                f"org-context-federated-portfolio-crl-chain-rejected:{payload.get('error', 'unknown')}"
            )
        if payload.get("scope") != "hypothetical":
            raise GraphEngineError(
                f"wire-crl-chain-portfolio-invalid-scope:{payload.get('scope')!r}"
            )
        if bool(payload.get("wal_mutated", True)):
            raise GraphEngineError("wire-crl-chain-portfolio-wal-mutation-violation")
        if not bool(payload.get("offline_zero_wal", False)):
            raise GraphEngineError("wire-crl-chain-portfolio-not-zero-wal")
        for forbidden_flag in (
            "favored_path_collapsed",
            "evidence_authenticated",
            "attribution_established",
            "tool_execution_granted",
            "action_authorized",
            "destructive_auto_authorized",
            "follow_up_auto_authorized",
            "retroactive_hypothesis_authenticated",
            "runtime_executed",
        ):
            if bool(payload.get(forbidden_flag, False)):
                raise GraphEngineError(
                    f"wire-crl-chain-portfolio-invariant-violation:{forbidden_flag}"
                )
        status_str = str(payload["status"])
        if status_str not in (
            "all-certificates-fresh-valid-unrevoked",
            "portfolio-rejected-by-crl-chain-or-freshness",
        ):
            raise GraphEngineError(f"wire-crl-chain-portfolio-invalid-status:{status_str!r}")
        raw_p_status = payload.get("portfolio_status")
        p_status = str(raw_p_status) if isinstance(raw_p_status, str) else None
        raw_head_id = payload.get("head_snapshot_id")
        raw_head_seq = payload.get("head_crl_seq_index")
        raw_head_pub = payload.get("head_published_at")
        raw_age = payload.get("crl_age")
        return OrgFreshnessVerifiedFederatedPortfolioReport(
            scope="hypothetical",
            wal_mutated=False,
            offline_zero_wal=True,
            status=status_str,  # type: ignore[arg-type]
            violations=tuple(str(x) for x in (payload.get("violations") or ())),
            target_clock_domain=str(payload["target_clock_domain"]),
            head_snapshot_id=str(raw_head_id) if isinstance(raw_head_id, str) else None,
            head_crl_seq_index=int(raw_head_seq) if isinstance(raw_head_seq, int) and not isinstance(raw_head_seq, bool) else None,
            head_published_at=int(raw_head_pub) if isinstance(raw_head_pub, int) and not isinstance(raw_head_pub, bool) else None,
            crl_age=int(raw_age) if isinstance(raw_age, int) and not isinstance(raw_age, bool) else None,
            crl_chain_valid=bool(payload["crl_chain_valid"]),
            issuer_quorum_reached=bool(payload["issuer_quorum_reached"]),
            distinct_valid_issuers=tuple(
                str(x) for x in (payload.get("distinct_valid_issuers") or ())
            ),
            distinct_valid_issuer_count=int(payload["distinct_valid_issuer_count"]),
            verified_unrevoked_count=int(payload["verified_unrevoked_count"]),
            revoked_or_invalid_count=int(payload["revoked_or_invalid_count"]),
            portfolio_status=p_status,  # type: ignore[arg-type]
            follow_up_auto_authorized=False,
            retroactive_hypothesis_authenticated=False,
            evidence_authenticated=False,
            attribution_established=False,
            tool_execution_granted=False,
            action_authorized=False,
            runtime_executed=False,
        )

    def workspace_compact_crl_chain(
        self,
        checkpoint_id: str,
        crl_snapshot_chain: Sequence[OrgCrlSnapshotEntrySpec | Mapping[str, Any]],
        *,
        anchor_seq_index: int | None = None,
    ) -> OrgCompactedCrlWindowBundleResult:
        """100% zero-WAL canonical CRL chain compaction into checkpoint + suffix window (Slice 92)."""
        req: dict[str, Any] = {
            "command": "workspace-compact-crl-chain",
            "checkpoint_id": checkpoint_id,
            "crl_snapshot_chain": [
                s.to_wire_dict() if isinstance(s, OrgCrlSnapshotEntrySpec) else dict(s)
                for s in crl_snapshot_chain
            ],
        }
        if anchor_seq_index is not None:
            req["anchor_seq_index"] = int(anchor_seq_index)
        exit_code, payload = self._invoke_rpc(req)
        ok = validate_host_wire_response(exit_code, payload)
        if not ok:
            raise GraphEngineError(
                f"org-context-compact-crl-chain-rejected:{payload.get('error', 'unknown')}"
            )
        if payload.get("scope") != "hypothetical":
            raise GraphEngineError(
                f"wire-compact-crl-chain-invalid-scope:{payload.get('scope')!r}"
            )
        if bool(payload.get("wal_mutated", True)):
            raise GraphEngineError("wire-compact-crl-chain-wal-mutation-violation")
        if not bool(payload.get("offline_zero_wal", False)):
            raise GraphEngineError("wire-compact-crl-chain-not-zero-wal")
        for forbidden_flag in (
            "favored_path_collapsed",
            "evidence_authenticated",
            "attribution_established",
            "tool_execution_granted",
            "action_authorized",
            "destructive_auto_authorized",
            "follow_up_auto_authorized",
            "retroactive_hypothesis_authenticated",
            "runtime_executed",
        ):
            if bool(payload.get(forbidden_flag, False)):
                raise GraphEngineError(
                    f"wire-compact-crl-chain-invariant-violation:{forbidden_flag}"
                )
        raw_cp = payload.get("checkpoint")
        raw_suffix = payload.get("suffix_chain")
        if not isinstance(raw_cp, Mapping) or not isinstance(raw_suffix, list):
            raise GraphEngineError("wire-compact-crl-chain-invalid-bundle")
        return OrgCompactedCrlWindowBundleResult(
            scope="hypothetical",
            wal_mutated=False,
            offline_zero_wal=True,
            checkpoint=dict(raw_cp),
            suffix_chain=tuple(dict(item) for item in raw_suffix),
            original_chain_length=int(payload["original_chain_length"]),
            compacted_suffix_length=int(payload["compacted_suffix_length"]),
            pruned_prefix_count=int(payload["pruned_prefix_count"]),
            compacted_window_valid=bool(payload["compacted_window_valid"]),
            follow_up_auto_authorized=False,
            retroactive_hypothesis_authenticated=False,
            evidence_authenticated=False,
            attribution_established=False,
            tool_execution_granted=False,
            action_authorized=False,
            runtime_executed=False,
        )

    def workspace_verify_audit_certificate_compacted_crl(
        self,
        compaction_policy: OrgCrlCompactionPolicySpec | Mapping[str, Any],
        checkpoint: OrgCrlCheckpointAnchorSpec | Mapping[str, Any],
        checkpoint_attestations: Sequence[OrgCrlIssuerAttestationSpec | Mapping[str, Any]],
        suffix_chain: Sequence[OrgCrlSnapshotEntrySpec | Mapping[str, Any]],
        head_issuer_attestations: Sequence[OrgCrlIssuerAttestationSpec | Mapping[str, Any]],
        certificate: OrgAuditQuorumCertificate | Mapping[str, Any],
    ) -> OrgCompactedCrlCertificateReport:
        """100% zero-WAL offline checkpoint-anchored bounded-window certificate verifier (Slice 92)."""
        pol_wire = (
            compaction_policy.to_wire_dict()
            if isinstance(compaction_policy, OrgCrlCompactionPolicySpec)
            else dict(compaction_policy)
        )
        cp_wire = (
            checkpoint.to_wire_dict()
            if isinstance(checkpoint, OrgCrlCheckpointAnchorSpec)
            else dict(checkpoint)
        )
        cert_wire = (
            certificate.to_wire_dict()
            if isinstance(certificate, OrgAuditQuorumCertificate)
            else dict(certificate)
        )
        req: dict[str, Any] = {
            "command": "workspace-verify-audit-certificate-compacted-crl",
            "compaction_policy": pol_wire,
            "checkpoint": cp_wire,
            "checkpoint_attestations": [
                a.to_wire_dict() if isinstance(a, OrgCrlIssuerAttestationSpec) else dict(a)
                for a in checkpoint_attestations
            ],
            "suffix_chain": [
                s.to_wire_dict() if isinstance(s, OrgCrlSnapshotEntrySpec) else dict(s)
                for s in suffix_chain
            ],
            "head_issuer_attestations": [
                a.to_wire_dict() if isinstance(a, OrgCrlIssuerAttestationSpec) else dict(a)
                for a in head_issuer_attestations
            ],
            "certificate": cert_wire,
        }
        exit_code, payload = self._invoke_rpc(req)
        ok = validate_host_wire_response(exit_code, payload)
        if not ok:
            raise GraphEngineError(
                f"org-context-verify-audit-certificate-compacted-crl-rejected:{payload.get('error', 'unknown')}"
            )
        if payload.get("scope") != "hypothetical":
            raise GraphEngineError(
                f"wire-compacted-crl-cert-invalid-scope:{payload.get('scope')!r}"
            )
        if bool(payload.get("wal_mutated", True)):
            raise GraphEngineError("wire-compacted-crl-cert-wal-mutation-violation")
        if not bool(payload.get("offline_zero_wal", False)):
            raise GraphEngineError("wire-compacted-crl-cert-not-zero-wal")
        for forbidden_flag in (
            "favored_path_collapsed",
            "evidence_authenticated",
            "attribution_established",
            "tool_execution_granted",
            "action_authorized",
            "destructive_auto_authorized",
            "follow_up_auto_authorized",
            "retroactive_hypothesis_authenticated",
            "runtime_executed",
        ):
            if bool(payload.get(forbidden_flag, False)):
                raise GraphEngineError(
                    f"wire-compacted-crl-cert-invariant-violation:{forbidden_flag}"
                )
        status_str = str(payload["status"])
        if status_str not in (
            "valid-compacted-fresh-unrevoked",
            "rejected-by-compacted-crl-or-freshness",
        ):
            raise GraphEngineError(f"wire-compacted-crl-cert-invalid-status:{status_str!r}")
        raw_sub = payload.get("crl_report")
        if not isinstance(raw_sub, Mapping):
            raise GraphEngineError("wire-compacted-crl-cert-missing-crl-report")
        sub_report = self._decode_revocation_aware_certificate_report(raw_sub)
        return OrgCompactedCrlCertificateReport(
            scope="hypothetical",
            wal_mutated=False,
            offline_zero_wal=True,
            status=status_str,  # type: ignore[arg-type]
            violations=tuple(str(x) for x in (payload.get("violations") or ())),
            certificate_id=str(payload["certificate_id"]),
            workspace_id=str(payload["workspace_id"]),
            checkpoint_id=str(payload["checkpoint_id"]),
            anchor_seq_index=int(payload["anchor_seq_index"]),
            head_snapshot_id=str(payload["head_snapshot_id"]),
            head_crl_seq_index=int(payload["head_crl_seq_index"]),
            head_published_at=int(payload["head_published_at"]),
            suffix_length=int(payload["suffix_length"]),
            max_suffix_window_length=int(payload["max_suffix_window_length"]),
            crl_age=int(payload["crl_age"]),
            checkpoint_valid=bool(payload["checkpoint_valid"]),
            checkpoint_quorum_reached=bool(payload["checkpoint_quorum_reached"]),
            distinct_checkpoint_issuers=tuple(
                str(x) for x in (payload.get("distinct_checkpoint_issuers") or ())
            ),
            distinct_checkpoint_issuer_count=int(payload["distinct_checkpoint_issuer_count"]),
            window_bounded=bool(payload["window_bounded"]),
            suffix_chain_valid=bool(payload["suffix_chain_valid"]),
            head_issuer_quorum_reached=bool(payload["head_issuer_quorum_reached"]),
            distinct_head_issuers=tuple(
                str(x) for x in (payload.get("distinct_head_issuers") or ())
            ),
            distinct_head_issuer_count=int(payload["distinct_head_issuer_count"]),
            crl_report_status=str(payload["crl_report_status"]),  # type: ignore[arg-type]
            crl_report=sub_report,
            follow_up_auto_authorized=False,
            retroactive_hypothesis_authenticated=False,
            evidence_authenticated=False,
            attribution_established=False,
            tool_execution_granted=False,
            action_authorized=False,
            runtime_executed=False,
        )

    def workspace_evaluate_federated_portfolio_compacted_crl(
        self,
        compaction_policy: OrgCrlCompactionPolicySpec | Mapping[str, Any],
        checkpoint: OrgCrlCheckpointAnchorSpec | Mapping[str, Any],
        checkpoint_attestations: Sequence[OrgCrlIssuerAttestationSpec | Mapping[str, Any]],
        suffix_chain: Sequence[OrgCrlSnapshotEntrySpec | Mapping[str, Any]],
        head_issuer_attestations: Sequence[OrgCrlIssuerAttestationSpec | Mapping[str, Any]],
        certificates: Sequence[OrgAuditQuorumCertificate | Mapping[str, Any]],
    ) -> OrgCompactedCrlFederatedPortfolioReport:
        """100% zero-WAL offline checkpoint-anchored bounded-window federated portfolio verifier (Slice 92)."""
        pol_wire = (
            compaction_policy.to_wire_dict()
            if isinstance(compaction_policy, OrgCrlCompactionPolicySpec)
            else dict(compaction_policy)
        )
        cp_wire = (
            checkpoint.to_wire_dict()
            if isinstance(checkpoint, OrgCrlCheckpointAnchorSpec)
            else dict(checkpoint)
        )
        req: dict[str, Any] = {
            "command": "workspace-evaluate-federated-portfolio-compacted-crl",
            "compaction_policy": pol_wire,
            "checkpoint": cp_wire,
            "checkpoint_attestations": [
                a.to_wire_dict() if isinstance(a, OrgCrlIssuerAttestationSpec) else dict(a)
                for a in checkpoint_attestations
            ],
            "suffix_chain": [
                s.to_wire_dict() if isinstance(s, OrgCrlSnapshotEntrySpec) else dict(s)
                for s in suffix_chain
            ],
            "head_issuer_attestations": [
                a.to_wire_dict() if isinstance(a, OrgCrlIssuerAttestationSpec) else dict(a)
                for a in head_issuer_attestations
            ],
            "certificates": [
                c.to_wire_dict() if isinstance(c, OrgAuditQuorumCertificate) else dict(c)
                for c in certificates
            ],
        }
        exit_code, payload = self._invoke_rpc(req)
        ok = validate_host_wire_response(exit_code, payload)
        if not ok:
            raise GraphEngineError(
                f"org-context-federated-portfolio-compacted-crl-rejected:{payload.get('error', 'unknown')}"
            )
        if payload.get("scope") != "hypothetical":
            raise GraphEngineError(
                f"wire-compacted-crl-portfolio-invalid-scope:{payload.get('scope')!r}"
            )
        if bool(payload.get("wal_mutated", True)):
            raise GraphEngineError("wire-compacted-crl-portfolio-wal-mutation-violation")
        if not bool(payload.get("offline_zero_wal", False)):
            raise GraphEngineError("wire-compacted-crl-portfolio-not-zero-wal")
        for forbidden_flag in (
            "favored_path_collapsed",
            "evidence_authenticated",
            "attribution_established",
            "tool_execution_granted",
            "action_authorized",
            "destructive_auto_authorized",
            "follow_up_auto_authorized",
            "retroactive_hypothesis_authenticated",
            "runtime_executed",
        ):
            if bool(payload.get(forbidden_flag, False)):
                raise GraphEngineError(
                    f"wire-compacted-crl-portfolio-invariant-violation:{forbidden_flag}"
                )
        status_str = str(payload["status"])
        if status_str not in (
            "all-certificates-compacted-fresh-valid-unrevoked",
            "portfolio-rejected-by-compacted-crl-or-freshness",
        ):
            raise GraphEngineError(
                f"wire-compacted-crl-portfolio-invalid-status:{status_str!r}"
            )
        return OrgCompactedCrlFederatedPortfolioReport(
            scope="hypothetical",
            wal_mutated=False,
            offline_zero_wal=True,
            status=status_str,  # type: ignore[arg-type]
            violations=tuple(str(x) for x in (payload.get("violations") or ())),
            target_clock_domain=str(payload["target_clock_domain"]),
            checkpoint_id=str(payload["checkpoint_id"]),
            anchor_seq_index=int(payload["anchor_seq_index"]),
            head_snapshot_id=str(payload["head_snapshot_id"]),
            head_crl_seq_index=int(payload["head_crl_seq_index"]),
            head_published_at=int(payload["head_published_at"]),
            suffix_length=int(payload["suffix_length"]),
            max_suffix_window_length=int(payload["max_suffix_window_length"]),
            crl_age=int(payload["crl_age"]),
            checkpoint_valid=bool(payload["checkpoint_valid"]),
            checkpoint_quorum_reached=bool(payload["checkpoint_quorum_reached"]),
            distinct_checkpoint_issuers=tuple(
                str(x) for x in (payload.get("distinct_checkpoint_issuers") or ())
            ),
            distinct_checkpoint_issuer_count=int(payload["distinct_checkpoint_issuer_count"]),
            window_bounded=bool(payload["window_bounded"]),
            suffix_chain_valid=bool(payload["suffix_chain_valid"]),
            head_issuer_quorum_reached=bool(payload["head_issuer_quorum_reached"]),
            distinct_head_issuers=tuple(
                str(x) for x in (payload.get("distinct_head_issuers") or ())
            ),
            distinct_head_issuer_count=int(payload["distinct_head_issuer_count"]),
            verified_unrevoked_count=int(payload["verified_unrevoked_count"]),
            revoked_or_invalid_count=int(payload["revoked_or_invalid_count"]),
            portfolio_status=str(payload["portfolio_status"]),
            follow_up_auto_authorized=False,
            retroactive_hypothesis_authenticated=False,
            evidence_authenticated=False,
            attribution_established=False,
            tool_execution_granted=False,
            action_authorized=False,
            runtime_executed=False,
        )

    def workspace_create_crl_relay_link(
        self,
        link_id: str,
        prev_checkpoint: OrgCrlCheckpointAnchorSpec | Mapping[str, Any],
        next_checkpoint: OrgCrlCheckpointAnchorSpec | Mapping[str, Any],
        relay_attestations: Sequence[OrgCrlIssuerAttestationSpec | Mapping[str, Any]],
    ) -> OrgCrlRelayLinkResult:
        """100% zero-WAL canonical checkpoint relay link creation (Slice 93)."""
        prev_wire = (
            prev_checkpoint.to_wire_dict()
            if isinstance(prev_checkpoint, OrgCrlCheckpointAnchorSpec)
            else dict(prev_checkpoint)
        )
        next_wire = (
            next_checkpoint.to_wire_dict()
            if isinstance(next_checkpoint, OrgCrlCheckpointAnchorSpec)
            else dict(next_checkpoint)
        )
        req: dict[str, Any] = {
            "command": "workspace-create-crl-relay-link",
            "link_id": str(link_id),
            "prev_checkpoint": prev_wire,
            "next_checkpoint": next_wire,
            "relay_attestations": [
                a.to_wire_dict() if isinstance(a, OrgCrlIssuerAttestationSpec) else dict(a)
                for a in relay_attestations
            ],
        }
        exit_code, payload = self._invoke_rpc(req)
        ok = validate_host_wire_response(exit_code, payload)
        if not ok:
            raise GraphEngineError(
                f"org-context-create-crl-relay-link-rejected:{payload.get('error', 'unknown')}"
            )
        if payload.get("scope") != "hypothetical":
            raise GraphEngineError(
                f"wire-crl-relay-link-invalid-scope:{payload.get('scope')!r}"
            )
        if bool(payload.get("wal_mutated", True)):
            raise GraphEngineError("wire-crl-relay-link-wal-mutation-violation")
        if not bool(payload.get("offline_zero_wal", False)):
            raise GraphEngineError("wire-crl-relay-link-not-zero-wal")
        for forbidden_flag in (
            "favored_path_collapsed",
            "evidence_authenticated",
            "attribution_established",
            "tool_execution_granted",
            "action_authorized",
            "destructive_auto_authorized",
            "follow_up_auto_authorized",
            "retroactive_hypothesis_authenticated",
            "runtime_executed",
        ):
            if bool(payload.get(forbidden_flag, False)):
                raise GraphEngineError(
                    f"wire-crl-relay-link-invariant-violation:{forbidden_flag}"
                )
        raw_next = payload.get("next_checkpoint")
        raw_atts = payload.get("relay_attestations")
        if not isinstance(raw_next, Mapping) or not isinstance(raw_atts, list):
            raise GraphEngineError("wire-crl-relay-link-invalid-payload")
        return OrgCrlRelayLinkResult(
            scope="hypothetical",
            wal_mutated=False,
            offline_zero_wal=True,
            link_id=str(payload["link_id"]),
            prev_checkpoint_digest=str(payload["prev_checkpoint_digest"]),
            next_checkpoint=dict(raw_next),
            relay_link_digest=str(payload["relay_link_digest"]),
            relay_attestations=tuple(dict(item) for item in raw_atts),
            follow_up_auto_authorized=False,
            retroactive_hypothesis_authenticated=False,
            evidence_authenticated=False,
            attribution_established=False,
            tool_execution_granted=False,
            action_authorized=False,
            runtime_executed=False,
        )

    def _build_crl_relay_common_request(
        self,
        command: str,
        relay_policy: OrgCrlRelayPolicySpec | Mapping[str, Any],
        issuer_key_epochs: Sequence[OrgCrlIssuerKeyEpochSpec | Mapping[str, Any]],
        trust_anchor_checkpoint: OrgCrlCheckpointAnchorSpec | Mapping[str, Any],
        trust_anchor_attestations: Sequence[OrgCrlIssuerAttestationSpec | Mapping[str, Any]],
        relay_links: Sequence[
            OrgCrlCheckpointRelayLinkSpec | OrgCrlRelayLinkResult | Mapping[str, Any]
        ],
        suffix_chain: Sequence[OrgCrlSnapshotEntrySpec | Mapping[str, Any]],
        head_issuer_attestations: Sequence[OrgCrlIssuerAttestationSpec | Mapping[str, Any]],
    ) -> dict[str, Any]:
        rp_wire = (
            relay_policy.to_wire_dict()
            if isinstance(relay_policy, OrgCrlRelayPolicySpec)
            else dict(relay_policy)
        )
        cp_wire = (
            trust_anchor_checkpoint.to_wire_dict()
            if isinstance(trust_anchor_checkpoint, OrgCrlCheckpointAnchorSpec)
            else dict(trust_anchor_checkpoint)
        )
        return {
            "command": command,
            "relay_policy": rp_wire,
            "issuer_key_epochs": [
                k.to_wire_dict() if isinstance(k, OrgCrlIssuerKeyEpochSpec) else dict(k)
                for k in issuer_key_epochs
            ],
            "trust_anchor_checkpoint": cp_wire,
            "trust_anchor_attestations": [
                a.to_wire_dict() if isinstance(a, OrgCrlIssuerAttestationSpec) else dict(a)
                for a in trust_anchor_attestations
            ],
            "relay_links": [
                lnk.to_wire_dict()
                if isinstance(lnk, (OrgCrlCheckpointRelayLinkSpec, OrgCrlRelayLinkResult))
                else dict(lnk)
                for lnk in relay_links
            ],
            "suffix_chain": [
                s.to_wire_dict() if isinstance(s, OrgCrlSnapshotEntrySpec) else dict(s)
                for s in suffix_chain
            ],
            "head_issuer_attestations": [
                a.to_wire_dict() if isinstance(a, OrgCrlIssuerAttestationSpec) else dict(a)
                for a in head_issuer_attestations
            ],
        }

    def workspace_verify_audit_certificate_checkpoint_relay(
        self,
        relay_policy: OrgCrlRelayPolicySpec | Mapping[str, Any],
        issuer_key_epochs: Sequence[OrgCrlIssuerKeyEpochSpec | Mapping[str, Any]],
        trust_anchor_checkpoint: OrgCrlCheckpointAnchorSpec | Mapping[str, Any],
        trust_anchor_attestations: Sequence[OrgCrlIssuerAttestationSpec | Mapping[str, Any]],
        relay_links: Sequence[
            OrgCrlCheckpointRelayLinkSpec | OrgCrlRelayLinkResult | Mapping[str, Any]
        ],
        suffix_chain: Sequence[OrgCrlSnapshotEntrySpec | Mapping[str, Any]],
        head_issuer_attestations: Sequence[OrgCrlIssuerAttestationSpec | Mapping[str, Any]],
        certificate: OrgAuditQuorumCertificate | Mapping[str, Any],
    ) -> OrgRelayCrlCertificateReport:
        """100% zero-WAL offline chained-checkpoint-relay & key-epoch certificate verifier (Slice 93)."""
        req = self._build_crl_relay_common_request(
            "workspace-verify-audit-certificate-checkpoint-relay",
            relay_policy,
            issuer_key_epochs,
            trust_anchor_checkpoint,
            trust_anchor_attestations,
            relay_links,
            suffix_chain,
            head_issuer_attestations,
        )
        req["certificate"] = (
            certificate.to_wire_dict()
            if isinstance(certificate, OrgAuditQuorumCertificate)
            else dict(certificate)
        )
        exit_code, payload = self._invoke_rpc(req)
        ok = validate_host_wire_response(exit_code, payload)
        if not ok:
            raise GraphEngineError(
                f"org-context-verify-audit-certificate-checkpoint-relay-rejected:{payload.get('error', 'unknown')}"
            )
        if payload.get("scope") != "hypothetical":
            raise GraphEngineError(
                f"wire-relay-crl-cert-invalid-scope:{payload.get('scope')!r}"
            )
        if bool(payload.get("wal_mutated", True)):
            raise GraphEngineError("wire-relay-crl-cert-wal-mutation-violation")
        if not bool(payload.get("offline_zero_wal", False)):
            raise GraphEngineError("wire-relay-crl-cert-not-zero-wal")
        for forbidden_flag in (
            "favored_path_collapsed",
            "evidence_authenticated",
            "attribution_established",
            "tool_execution_granted",
            "action_authorized",
            "destructive_auto_authorized",
            "follow_up_auto_authorized",
            "retroactive_hypothesis_authenticated",
            "runtime_executed",
        ):
            if bool(payload.get(forbidden_flag, False)):
                raise GraphEngineError(
                    f"wire-relay-crl-cert-invariant-violation:{forbidden_flag}"
                )
        status_str = str(payload["status"])
        if status_str not in (
            "valid-relay-fresh-unrevoked",
            "rejected-by-relay-crl-or-key-epoch",
        ):
            raise GraphEngineError(f"wire-relay-crl-cert-invalid-status:{status_str!r}")
        raw_sub = payload.get("certificate_crl_report")
        if not isinstance(raw_sub, Mapping):
            raise GraphEngineError("wire-relay-crl-cert-missing-certificate-crl-report")
        sub_report = self._decode_revocation_aware_certificate_report(raw_sub)
        return OrgRelayCrlCertificateReport(
            scope="hypothetical",
            wal_mutated=False,
            offline_zero_wal=True,
            status=status_str,  # type: ignore[arg-type]
            violations=tuple(str(x) for x in (payload.get("violations") or ())),
            certificate_id=str(payload["certificate_id"]),
            workspace_id=str(payload["workspace_id"]),
            trust_anchor_checkpoint_id=str(payload["trust_anchor_checkpoint_id"]),
            final_checkpoint_id=str(payload["final_checkpoint_id"]),
            relay_hop_count=int(payload["relay_hop_count"]),
            max_relay_hops=int(payload["max_relay_hops"]),
            suffix_window_length=int(payload["suffix_window_length"]),
            max_suffix_window_length=int(payload["max_suffix_window_length"]),
            head_snapshot_id=str(payload["head_snapshot_id"]),
            head_seq_index=int(payload["head_seq_index"]),
            head_published_at=int(payload["head_published_at"]),
            head_snapshot_digest=str(payload["head_snapshot_digest"]),
            crl_age=int(payload["crl_age"]),
            trust_anchor_valid=bool(payload["trust_anchor_valid"]),
            trust_anchor_quorum_reached=bool(payload["trust_anchor_quorum_reached"]),
            distinct_trust_anchor_issuers=tuple(
                str(x) for x in (payload.get("distinct_trust_anchor_issuers") or ())
            ),
            distinct_trust_anchor_issuer_count=int(payload["distinct_trust_anchor_issuer_count"]),
            relay_hops_bounded=bool(payload["relay_hops_bounded"]),
            relay_chain_valid=bool(payload["relay_chain_valid"]),
            suffix_window_bounded=bool(payload["suffix_window_bounded"]),
            suffix_chain_valid=bool(payload["suffix_chain_valid"]),
            head_issuer_quorum_reached=bool(payload["head_issuer_quorum_reached"]),
            distinct_head_issuers=tuple(
                str(x) for x in (payload.get("distinct_head_issuers") or ())
            ),
            distinct_head_issuer_count=int(payload["distinct_head_issuer_count"]),
            crl_report_status=str(payload["crl_report_status"]),
            certificate_crl_report=sub_report,
            follow_up_auto_authorized=False,
            retroactive_hypothesis_authenticated=False,
            evidence_authenticated=False,
            attribution_established=False,
            tool_execution_granted=False,
            action_authorized=False,
            runtime_executed=False,
        )

    def workspace_evaluate_federated_portfolio_checkpoint_relay(
        self,
        relay_policy: OrgCrlRelayPolicySpec | Mapping[str, Any],
        issuer_key_epochs: Sequence[OrgCrlIssuerKeyEpochSpec | Mapping[str, Any]],
        trust_anchor_checkpoint: OrgCrlCheckpointAnchorSpec | Mapping[str, Any],
        trust_anchor_attestations: Sequence[OrgCrlIssuerAttestationSpec | Mapping[str, Any]],
        relay_links: Sequence[
            OrgCrlCheckpointRelayLinkSpec | OrgCrlRelayLinkResult | Mapping[str, Any]
        ],
        suffix_chain: Sequence[OrgCrlSnapshotEntrySpec | Mapping[str, Any]],
        head_issuer_attestations: Sequence[OrgCrlIssuerAttestationSpec | Mapping[str, Any]],
        certificates: Sequence[OrgAuditQuorumCertificate | Mapping[str, Any]],
    ) -> OrgRelayCrlFederatedPortfolioReport:
        """100% zero-WAL offline chained-checkpoint-relay & key-epoch federated portfolio verifier (Slice 93)."""
        req = self._build_crl_relay_common_request(
            "workspace-evaluate-federated-portfolio-checkpoint-relay",
            relay_policy,
            issuer_key_epochs,
            trust_anchor_checkpoint,
            trust_anchor_attestations,
            relay_links,
            suffix_chain,
            head_issuer_attestations,
        )
        req["certificates"] = [
            c.to_wire_dict() if isinstance(c, OrgAuditQuorumCertificate) else dict(c)
            for c in certificates
        ]
        exit_code, payload = self._invoke_rpc(req)
        ok = validate_host_wire_response(exit_code, payload)
        if not ok:
            raise GraphEngineError(
                f"org-context-federated-portfolio-checkpoint-relay-rejected:{payload.get('error', 'unknown')}"
            )
        if payload.get("scope") != "hypothetical":
            raise GraphEngineError(
                f"wire-relay-crl-portfolio-invalid-scope:{payload.get('scope')!r}"
            )
        if bool(payload.get("wal_mutated", True)):
            raise GraphEngineError("wire-relay-crl-portfolio-wal-mutation-violation")
        if not bool(payload.get("offline_zero_wal", False)):
            raise GraphEngineError("wire-relay-crl-portfolio-not-zero-wal")
        for forbidden_flag in (
            "favored_path_collapsed",
            "evidence_authenticated",
            "attribution_established",
            "tool_execution_granted",
            "action_authorized",
            "destructive_auto_authorized",
            "follow_up_auto_authorized",
            "retroactive_hypothesis_authenticated",
            "runtime_executed",
        ):
            if bool(payload.get(forbidden_flag, False)):
                raise GraphEngineError(
                    f"wire-relay-crl-portfolio-invariant-violation:{forbidden_flag}"
                )
        status_str = str(payload["status"])
        if status_str not in (
            "all-certificates-relay-fresh-valid-unrevoked",
            "portfolio-rejected-by-relay-crl-or-key-epoch",
        ):
            raise GraphEngineError(
                f"wire-relay-crl-portfolio-invalid-status:{status_str!r}"
            )
        return OrgRelayCrlFederatedPortfolioReport(
            scope="hypothetical",
            wal_mutated=False,
            offline_zero_wal=True,
            status=status_str,  # type: ignore[arg-type]
            violations=tuple(str(x) for x in (payload.get("violations") or ())),
            target_clock_domain=str(payload["target_clock_domain"]),
            trust_anchor_checkpoint_id=str(payload["trust_anchor_checkpoint_id"]),
            final_checkpoint_id=str(payload["final_checkpoint_id"]),
            relay_hop_count=int(payload["relay_hop_count"]),
            max_relay_hops=int(payload["max_relay_hops"]),
            suffix_window_length=int(payload["suffix_window_length"]),
            max_suffix_window_length=int(payload["max_suffix_window_length"]),
            head_snapshot_id=str(payload["head_snapshot_id"]),
            head_seq_index=int(payload["head_seq_index"]),
            head_published_at=int(payload["head_published_at"]),
            head_snapshot_digest=str(payload["head_snapshot_digest"]),
            crl_age=int(payload["crl_age"]),
            trust_anchor_valid=bool(payload["trust_anchor_valid"]),
            trust_anchor_quorum_reached=bool(payload["trust_anchor_quorum_reached"]),
            distinct_trust_anchor_issuers=tuple(
                str(x) for x in (payload.get("distinct_trust_anchor_issuers") or ())
            ),
            distinct_trust_anchor_issuer_count=int(payload["distinct_trust_anchor_issuer_count"]),
            relay_hops_bounded=bool(payload["relay_hops_bounded"]),
            relay_chain_valid=bool(payload["relay_chain_valid"]),
            suffix_window_bounded=bool(payload["suffix_window_bounded"]),
            suffix_chain_valid=bool(payload["suffix_chain_valid"]),
            head_issuer_quorum_reached=bool(payload["head_issuer_quorum_reached"]),
            distinct_head_issuers=tuple(
                str(x) for x in (payload.get("distinct_head_issuers") or ())
            ),
            distinct_head_issuer_count=int(payload["distinct_head_issuer_count"]),
            verified_unrevoked_count=int(payload["verified_unrevoked_count"]),
            revoked_or_invalid_count=int(payload["revoked_or_invalid_count"]),
            portfolio_status=str(payload["portfolio_status"]),
            follow_up_auto_authorized=False,
            retroactive_hypothesis_authenticated=False,
            evidence_authenticated=False,
            attribution_established=False,
            tool_execution_granted=False,
            action_authorized=False,
            runtime_executed=False,
        )

    def sweep_upstream_invalidation(
        self,
        workspace_root: str | Path,
        entry_paths: Sequence[str],
        updated_paths: Sequence[str],
    ) -> OrgUpstreamSweepResult:
        if self.is_persistent_open:
            exit_code, payload = self._invoke_rpc(
                {
                    "command": "sweep",
                    "workspace_root": str(workspace_root),
                    "entry_paths": list(entry_paths),
                    "updated_paths": list(updated_paths),
                }
            )
        else:
            exit_code, payload = self._invoke_cli(
                "sweep",
                str(workspace_root),
                ",".join(entry_paths),
                ",".join(updated_paths),
            )
        ok = validate_host_wire_response(exit_code, payload)
        if not ok:
            raise GraphEngineError(
                f"org-context-sweep-rejected:{payload.get('error', 'unknown')}"
            )
        return OrgUpstreamSweepResult(
            ok=True,
            updated_paths=tuple(str(x) for x in payload.get("updated_paths", ())),
            invalidated_entries=tuple(
                str(x) for x in payload.get("invalidated_entries", ())
            ),
            unaffected_entries=tuple(
                str(x) for x in payload.get("unaffected_entries", ())
            ),
            bitemporal_events=tuple(payload.get("bitemporal_events", ())),
            action_authorized=False,
        )

    def project_and_commit(
        self,
        workspace_root: str | Path,
        entry_rel_path: str,
        journal_db: str | Path,
        *,
        evidence: Sequence[OrgEvidenceSpec] = (),
        proposer_role: TrustRole = "observed-fact",
        task_id: str = "py-project-actor",
        worktree: str = "wt/py",
        cut: int = 1,
        case_signals: Sequence[str] = (),
        focus_property_ids: Sequence[str] = (),
        ledger_mode: LedgerMode = "inline",
        valid_time: int | None = None,
        knowledge_time: int | None = None,
        bitemporal_mutations: Sequence[OrgBitemporalMutation] = (),
    ) -> OrgMutationReceipt:
        _validate_trust_role(proposer_role)
        _validate_ledger_mode(ledger_mode)
        req: dict[str, Any] = {
            "task_id": task_id,
            "worktree": worktree,
            "cut": cut,
            "proposer_role": proposer_role,
            "ledger_mode": ledger_mode,
            "evidence": [ev.to_wire_dict() for ev in evidence],
            "case_signals": list(case_signals),
            "focus_property_ids": list(focus_property_ids),
        }
        if valid_time is not None:
            req["valid_time"] = valid_time
        if knowledge_time is not None:
            req["knowledge_time"] = knowledge_time
        if bitemporal_mutations:
            req["bitemporal_mutations"] = [
                m.to_wire_dict() for m in bitemporal_mutations
            ]
        exit_code, payload = self._invoke_with_json_request(
            "project-and-commit", workspace_root, entry_rel_path, journal_db, req
        )
        return self._decode_mutation_receipt("project-and-commit", exit_code, payload)

    def apply_edits(
        self,
        workspace_root: str | Path,
        entry_rel_path: str,
        journal_db: str | Path,
        edit_ops: Sequence[OrgEditOpSpec],
        *,
        evidence: Sequence[OrgEvidenceSpec] = (),
        proposer_role: TrustRole = "model-proposal",
        task_id: str = "py-edit-actor",
        worktree: str = "wt/py",
        cut: int = 1,
        case_signals: Sequence[str] = (),
    ) -> OrgMutationReceipt:
        _validate_trust_role(proposer_role)
        req = {
            "task_id": task_id,
            "worktree": worktree,
            "cut": cut,
            "proposer_role": proposer_role,
            "evidence": [ev.to_wire_dict() for ev in evidence],
            "edit_ops": [op.to_wire_dict() for op in edit_ops],
            "case_signals": list(case_signals),
        }
        exit_code, payload = self._invoke_with_json_request(
            "apply-edits", workspace_root, entry_rel_path, journal_db, req
        )
        return self._decode_mutation_receipt("apply-edits", exit_code, payload)

    def claim(
        self,
        workspace_root: str | Path,
        entry_rel_path: str,
        journal_db: str | Path,
        *,
        node_id: str,
        actor_id: str,
        worktree: str = "wt/py",
        lease_epoch: int = 1,
        now: int = 0,
        ttl: int = 120,
        proposer_role: TrustRole = "observed-fact",
    ) -> OrgMutationReceipt:
        _validate_trust_role(proposer_role)
        req = {
            "node_id": node_id,
            "actor_id": actor_id,
            "task_id": actor_id,
            "worktree": worktree,
            "lease_epoch": lease_epoch,
            "now": now,
            "ttl": ttl,
            "proposer_role": proposer_role,
        }
        exit_code, payload = self._invoke_with_json_request(
            "claim", workspace_root, entry_rel_path, journal_db, req
        )
        return self._decode_mutation_receipt("claim", exit_code, payload)

    def handover(
        self,
        workspace_root: str | Path,
        entry_rel_path: str,
        journal_db: str | Path,
        *,
        node_id: str,
        from_actor_id: str,
        next_actor_id: str,
        worktree: str = "wt/py",
        lease_epoch: int = 2,
        custody_oid: str = "custody:transfer",
        now: int = 0,
        ttl: int = 120,
        proposer_role: TrustRole = "observed-fact",
    ) -> OrgMutationReceipt:
        _validate_trust_role(proposer_role)
        req = {
            "node_id": node_id,
            "from_actor_id": from_actor_id,
            "next_actor_id": next_actor_id,
            "task_id": from_actor_id,
            "worktree": worktree,
            "lease_epoch": lease_epoch,
            "custody_oid": custody_oid,
            "now": now,
            "ttl": ttl,
            "proposer_role": proposer_role,
        }
        exit_code, payload = self._invoke_with_json_request(
            "handover", workspace_root, entry_rel_path, journal_db, req
        )
        return self._decode_mutation_receipt("handover", exit_code, payload)

    def fleet_rebase(
        self,
        workspace_root: str | Path,
        entry_rel_path: str,
        journal_db: str | Path,
        proposals: Sequence[OrgFleetProposalSpec],
        *,
        coordinator_id: str = "py-fleet-coord",
        evidence: Sequence[OrgEvidenceSpec] = (),
        now: int = 0,
        max_proposer_role: TrustRole = "observed-fact",
    ) -> OrgMutationReceipt:
        _validate_trust_role(max_proposer_role)
        req = {
            "coordinator_id": coordinator_id,
            "now": now,
            "max_proposer_role": max_proposer_role,
            "evidence": [ev.to_wire_dict() for ev in evidence],
            "proposals": [p.to_wire_dict() for p in proposals],
        }
        exit_code, payload = self._invoke_with_json_request(
            "fleet-rebase", workspace_root, entry_rel_path, journal_db, req
        )
        return self._decode_mutation_receipt("fleet-rebase", exit_code, payload)

    def recover(
        self,
        workspace_root: str | Path,
        entry_rel_path: str,
        journal_db: str | Path,
    ) -> tuple[bool, OrgSessionSnapshot | None, Mapping[str, Any]]:
        if self.is_persistent_open:
            exit_code, payload = self._invoke_rpc(
                {
                    "command": "recover",
                    "workspace_root": str(workspace_root),
                    "entry_path": entry_rel_path,
                    "journal_db": str(journal_db),
                }
            )
        else:
            exit_code, payload = self._invoke_cli(
                "recover", str(workspace_root), entry_rel_path, str(journal_db)
            )
        ok = validate_host_wire_response(
            exit_code, payload, expect_session_schema=(exit_code == 0 and "ok" not in payload)
        )
        if not ok:
            return False, None, payload
        return True, self._decode_session(payload), payload


class OrgBoundWorkspaceHandle:
    """Lightweight multi-workspace view sharing one warm `OrgWorkspaceClient` daemon."""

    def __init__(
        self,
        client: OrgWorkspaceClient,
        workspace_root: Path,
        journal_db: Path | None = None,
    ) -> None:
        self.client = client
        self.workspace_root = workspace_root
        self.journal_db = journal_db

    def _require_db(self, journal_db: str | Path | None) -> str | Path:
        db = journal_db if journal_db is not None else self.journal_db
        if db is None:
            raise GraphEngineError("bound-workspace-handle-missing-journal-db")
        return db

    def inspect(
        self,
        entry_rel_path: str,
        *,
        signals: Sequence[str] = (),
        focus_property_ids: Sequence[str] = (),
        drill_downs: Mapping[str, int] | None = None,
        evidence: Sequence[OrgEvidenceSpec] = (),
        viewer_actor_id: str | None = None,
        max_disclosed_bytes: int | None = None,
        journal_db: str | Path | None = None,
        ledger_mode: LedgerMode = "inline",
        valid_time: int | None = None,
        knowledge_time: int | None = None,
        bitemporal_mutations: Sequence[OrgBitemporalMutation] = (),
        cut: int = 1,
    ) -> OrgSessionSnapshot:
        eff_db = journal_db if journal_db is not None else self.journal_db
        return self.client.inspect(
            self.workspace_root,
            entry_rel_path,
            signals=signals,
            focus_property_ids=focus_property_ids,
            drill_downs=drill_downs,
            evidence=evidence,
            viewer_actor_id=viewer_actor_id,
            max_disclosed_bytes=max_disclosed_bytes,
            journal_db=eff_db if ledger_mode == "journal" or journal_db is not None else None,
            ledger_mode=ledger_mode,
            valid_time=valid_time,
            knowledge_time=knowledge_time,
            bitemporal_mutations=bitemporal_mutations,
            cut=cut,
        )

    def gql_query(
        self,
        entry_rel_path: str,
        *,
        element_kind: str = "headline",
        relation: str | None = None,
        where_field: str | None = None,
        where_op: str = "exact",
        where_value: Any = None,
        bound: int = 128,
        cut: int = 1,
    ) -> OrgGqlQueryResult:
        return self.client.gql_query(
            self.workspace_root,
            entry_rel_path,
            element_kind=element_kind,
            relation=relation,
            where_field=where_field,
            where_op=where_op,
            where_value=where_value,
            bound=bound,
            cut=cut,
        )

    def structural_impact(
        self,
        entry_rel_path: str,
        changed_ids: Sequence[str],
        *,
        relations: Sequence[str] = ("DEPENDS_ON", "PARENT_OF", "EVOLVED_FROM"),
        direction: Literal["dependents", "dependencies"] = "dependents",
    ) -> OrgStructuralImpactResult:
        return self.client.structural_impact(
            self.workspace_root,
            entry_rel_path,
            changed_ids,
            relations=relations,
            direction=direction,
        )

    def record_mutation(
        self,
        entry_rel_path: str,
        mutation: OrgBitemporalMutation,
        *,
        journal_db: str | Path | None = None,
    ) -> OrgMutationRecordReceipt:
        return self.client.record_mutation(
            self.workspace_root,
            entry_rel_path,
            self._require_db(journal_db),
            mutation,
        )

    def temporal_replay(
        self,
        entry_rel_path: str,
        *,
        start_valid_time: int,
        end_valid_time: int,
        as_of_knowledge_time: int,
        root_event_id: str | None = None,
        horizon: int = 16,
        closed: bool = True,
        journal_db: str | Path | None = None,
    ) -> OrgTemporalReplayResult:
        return self.client.temporal_replay(
            self.workspace_root,
            entry_rel_path,
            self._require_db(journal_db),
            start_valid_time=start_valid_time,
            end_valid_time=end_valid_time,
            as_of_knowledge_time=as_of_knowledge_time,
            root_event_id=root_event_id,
            horizon=horizon,
            closed=closed,
        )

    def temporal_fork(
        self,
        entry_rel_path: str,
        *,
        fork_name: str,
        hypothetical_events: Sequence[OrgHypotheticalCausalEvent],
        start_valid_time: int,
        end_valid_time: int,
        as_of_knowledge_time: int,
        root_event_id: str | None = None,
        horizon: int = 16,
        journal_db: str | Path | None = None,
    ) -> OrgTemporalForkResult:
        return self.client.temporal_fork(
            self.workspace_root,
            entry_rel_path,
            self._require_db(journal_db),
            fork_name=fork_name,
            hypothetical_events=hypothetical_events,
            start_valid_time=start_valid_time,
            end_valid_time=end_valid_time,
            as_of_knowledge_time=as_of_knowledge_time,
            root_event_id=root_event_id,
            horizon=horizon,
        )

    def temporal_compare(
        self,
        entry_rel_path: str,
        *,
        before_event_count: int,
        start_valid_time: int,
        end_valid_time: int,
        as_of_knowledge_time: int,
        after_event_count: int | None = None,
        root_event_id: str | None = None,
        horizon: int = 16,
        journal_db: str | Path | None = None,
    ) -> OrgTemporalCompareResult:
        return self.client.temporal_compare(
            self.workspace_root,
            entry_rel_path,
            self._require_db(journal_db),
            before_event_count=before_event_count,
            after_event_count=after_event_count,
            start_valid_time=start_valid_time,
            end_valid_time=end_valid_time,
            as_of_knowledge_time=as_of_knowledge_time,
            root_event_id=root_event_id,
            horizon=horizon,
        )

    def graph_workspace(
        self,
        entry_rel_path: str,
        *,
        viewer_actor_id: str | None = None,
        max_disclosed_bytes: int | None = None,
        ledger_mode: LedgerMode = "journal",
    ) -> GraphOrgWorkspace:
        """Returns the converged zero-jargon `GraphOrgWorkspace` facade (defaults to clean journal mode)."""
        return GraphOrgWorkspace(
            handle=self,
            entry_rel_path=entry_rel_path,
            viewer_actor_id=viewer_actor_id,
            max_disclosed_bytes=max_disclosed_bytes,
            ledger_mode=ledger_mode,
        )

    def hypothesis_turn_packet(
        self,
        entry_rel_path: str,
        evidence_nodes: Sequence[OrgEvidenceLineageNodeSpec],
        hypotheses: Sequence[OrgCompetingHypothesisSpec],
        branches: Sequence[OrgHypothesisBranchSpec],
        *,
        query_valid_time: int = 0,
        query_knowledge_time: int = 0,
        query_clock_domain: str = "org.bitemporal.epoch-sec.v1",
        evidence_seals: Sequence[OrgEvidenceBitemporalSealSpec] = (),
        policy: OrgHypothesisMatrixPolicySpec | None = None,
        branch_costs: Mapping[str, int] | None = None,
        extra_mutations: Sequence[OrgBitemporalMutation] = (),
        drill_down_hypothesis_ids: Sequence[str] = (),
        drill_downs: Mapping[str, int] | None = None,
        viewer_actor_id: str | None = None,
        max_disclosed_bytes: int | None = None,
        ledger_mode: LedgerMode = "journal",
        cut: int = 1,
        journal_db: str | Path | None = None,
    ) -> OrgTwoZoneHypothesisTurnPacket:
        return self.client.workspace_hypothesis_turn_packet(
            self.workspace_root,
            entry_rel_path,
            self._require_db(journal_db),
            evidence_nodes,
            hypotheses,
            branches,
            query_valid_time=query_valid_time,
            query_knowledge_time=query_knowledge_time,
            query_clock_domain=query_clock_domain,
            evidence_seals=evidence_seals,
            policy=policy,
            branch_costs=branch_costs,
            extra_mutations=extra_mutations,
            drill_down_hypothesis_ids=drill_down_hypothesis_ids,
            drill_downs=drill_downs,
            viewer_actor_id=viewer_actor_id,
            max_disclosed_bytes=max_disclosed_bytes,
            ledger_mode=ledger_mode,
            cut=cut,
        )

    def record_observation(
        self,
        entry_rel_path: str,
        observation: OrgDiscriminatorObservationSpec,
        *,
        query_clock_domain: str | None = None,
        journal_db: str | Path | None = None,
    ) -> OrgObservationRecordReceipt:
        return self.client.workspace_record_observation(
            entry_rel_path,
            self._require_db(journal_db),
            observation,
            query_clock_domain=query_clock_domain,
        )

    def reseal_evidence(
        self,
        entry_rel_path: str,
        reseal: OrgEvidenceResealSpec,
        *,
        base_evidence_seals: Sequence[OrgEvidenceBitemporalSealSpec] = (),
        journal_db: str | Path | None = None,
    ) -> OrgEvidenceResealReceipt:
        return self.client.workspace_reseal_evidence(
            entry_rel_path,
            self._require_db(journal_db),
            reseal,
            base_evidence_seals=base_evidence_seals,
        )

    def counterfactual_discriminator_fork(
        self,
        entry_rel_path: str,
        evidence_nodes: Sequence[OrgEvidenceLineageNodeSpec],
        hypotheses: Sequence[OrgCompetingHypothesisSpec],
        branches: Sequence[OrgHypothesisBranchSpec],
        *,
        target_branch_id: str | None = None,
        candidate_outcomes: Sequence[str] = (),
        observations: Sequence[OrgDiscriminatorObservationSpec] = (),
        evidence_reseals: Sequence[OrgEvidenceResealSpec] = (),
        query_valid_time: int = 0,
        query_knowledge_time: int = 0,
        query_clock_domain: str = "org.bitemporal.epoch-sec.v1",
        evidence_seals: Sequence[OrgEvidenceBitemporalSealSpec] = (),
        policy: OrgHypothesisMatrixPolicySpec | None = None,
        branch_costs: Mapping[str, int] | None = None,
        extra_mutations: Sequence[OrgBitemporalMutation] = (),
        journal_db: str | Path | None = None,
    ) -> OrgWorkspaceCounterfactualForkResult:
        return self.client.workspace_counterfactual_discriminator_fork(
            self.workspace_root,
            entry_rel_path,
            self._require_db(journal_db),
            evidence_nodes,
            hypotheses,
            branches,
            target_branch_id=target_branch_id,
            candidate_outcomes=candidate_outcomes,
            observations=observations,
            evidence_reseals=evidence_reseals,
            query_valid_time=query_valid_time,
            query_knowledge_time=query_knowledge_time,
            query_clock_domain=query_clock_domain,
            evidence_seals=evidence_seals,
            policy=policy,
            branch_costs=branch_costs,
            extra_mutations=extra_mutations,
        )

    def adjudicate_observation_conflict(
        self,
        entry_rel_path: str,
        adjudication: OrgConflictAdjudicationSpec,
        *,
        journal_db: str | Path | None = None,
    ) -> OrgConflictAdjudicationReceipt:
        return self.client.workspace_adjudicate_observation_conflict(
            self.workspace_root,
            entry_rel_path,
            self._require_db(journal_db),
            adjudication,
        )

    def plan_discriminator_tree(
        self,
        entry_rel_path: str,
        evidence_nodes: Sequence[OrgEvidenceLineageNodeSpec],
        hypotheses: Sequence[OrgCompetingHypothesisSpec],
        branches: Sequence[OrgHypothesisBranchSpec],
        *,
        max_depth: int = 2,
        observations: Sequence[OrgDiscriminatorObservationSpec] = (),
        evidence_reseals: Sequence[OrgEvidenceResealSpec] = (),
        adjudications: Sequence[OrgConflictAdjudicationSpec] = (),
        query_valid_time: int = 0,
        query_knowledge_time: int = 0,
        query_clock_domain: str = "org.bitemporal.epoch-sec.v1",
        evidence_seals: Sequence[OrgEvidenceBitemporalSealSpec] = (),
        policy: OrgHypothesisMatrixPolicySpec | None = None,
        branch_costs: Mapping[str, int] | None = None,
        extra_mutations: Sequence[OrgBitemporalMutation] = (),
        journal_db: str | Path | None = None,
    ) -> OrgBoundedDecisionTreePlanResult:
        return self.client.workspace_plan_discriminator_tree(
            self.workspace_root,
            entry_rel_path,
            self._require_db(journal_db),
            evidence_nodes,
            hypotheses,
            branches,
            max_depth=max_depth,
            observations=observations,
            evidence_reseals=evidence_reseals,
            adjudications=adjudications,
            query_valid_time=query_valid_time,
            query_knowledge_time=query_knowledge_time,
            query_clock_domain=query_clock_domain,
            evidence_seals=evidence_seals,
            policy=policy,
            branch_costs=branch_costs,
            extra_mutations=extra_mutations,
        )

    def advance_discriminator_tree(
        self,
        entry_rel_path: str,
        prior_plan: OrgBoundedDecisionTreePlanResult | Mapping[str, Any],
        evidence_nodes: Sequence[OrgEvidenceLineageNodeSpec],
        hypotheses: Sequence[OrgCompetingHypothesisSpec],
        branches: Sequence[OrgHypothesisBranchSpec],
        *,
        observations: Sequence[OrgDiscriminatorObservationSpec] = (),
        evidence_reseals: Sequence[OrgEvidenceResealSpec] = (),
        adjudications: Sequence[OrgConflictAdjudicationSpec] = (),
        baseline_observation_ids: Sequence[str] | None = None,
        prior_invalidated_evidence_ids: Sequence[str] | None = None,
        expected_prior_plan_digest: str | None = None,
        max_depth: int | None = None,
        query_valid_time: int = 0,
        query_knowledge_time: int = 0,
        query_clock_domain: str = "org.bitemporal.epoch-sec.v1",
        evidence_seals: Sequence[OrgEvidenceBitemporalSealSpec] = (),
        policy: OrgHypothesisMatrixPolicySpec | None = None,
        branch_costs: Mapping[str, int] | None = None,
        extra_mutations: Sequence[OrgBitemporalMutation] = (),
        journal_db: str | Path | None = None,
    ) -> OrgDecisionTreeCursorResult:
        return self.client.workspace_advance_discriminator_tree(
            self.workspace_root,
            entry_rel_path,
            self._require_db(journal_db),
            prior_plan,
            evidence_nodes,
            hypotheses,
            branches,
            observations=observations,
            evidence_reseals=evidence_reseals,
            adjudications=adjudications,
            baseline_observation_ids=baseline_observation_ids,
            prior_invalidated_evidence_ids=prior_invalidated_evidence_ids,
            expected_prior_plan_digest=expected_prior_plan_digest,
            max_depth=max_depth,
            query_valid_time=query_valid_time,
            query_knowledge_time=query_knowledge_time,
            query_clock_domain=query_clock_domain,
            evidence_seals=evidence_seals,
            policy=policy,
            branch_costs=branch_costs,
            extra_mutations=extra_mutations,
        )

    def build_handover_envelope(
        self,
        entry_rel_path: str,
        prior_plan: OrgBoundedDecisionTreePlanResult | Mapping[str, Any],
        evidence_nodes: Sequence[OrgEvidenceLineageNodeSpec],
        hypotheses: Sequence[OrgCompetingHypothesisSpec],
        branches: Sequence[OrgHypothesisBranchSpec],
        *,
        observations: Sequence[OrgDiscriminatorObservationSpec] = (),
        evidence_reseals: Sequence[OrgEvidenceResealSpec] = (),
        adjudications: Sequence[OrgConflictAdjudicationSpec] = (),
        baseline_observation_ids: Sequence[str] | None = None,
        prior_invalidated_evidence_ids: Sequence[str] | None = None,
        expected_prior_plan_digest: str | None = None,
        max_depth: int | None = None,
        query_valid_time: int = 0,
        query_knowledge_time: int = 0,
        query_clock_domain: str = "org.bitemporal.epoch-sec.v1",
        evidence_seals: Sequence[OrgEvidenceBitemporalSealSpec] = (),
        policy: OrgHypothesisMatrixPolicySpec | None = None,
        branch_costs: Mapping[str, int] | None = None,
        extra_mutations: Sequence[OrgBitemporalMutation] = (),
        journal_db: str | Path | None = None,
    ) -> OrgInvestigationHandoverEnvelope:
        return self.client.workspace_build_handover_envelope(
            self.workspace_root,
            entry_rel_path,
            self._require_db(journal_db),
            prior_plan,
            evidence_nodes,
            hypotheses,
            branches,
            observations=observations,
            evidence_reseals=evidence_reseals,
            adjudications=adjudications,
            baseline_observation_ids=baseline_observation_ids,
            prior_invalidated_evidence_ids=prior_invalidated_evidence_ids,
            expected_prior_plan_digest=expected_prior_plan_digest,
            max_depth=max_depth,
            query_valid_time=query_valid_time,
            query_knowledge_time=query_knowledge_time,
            query_clock_domain=query_clock_domain,
            evidence_seals=evidence_seals,
            policy=policy,
            branch_costs=branch_costs,
            extra_mutations=extra_mutations,
        )

    def evaluate_handover_approval(
        self,
        entry_rel_path: str,
        envelope: OrgInvestigationHandoverEnvelope | Mapping[str, Any],
        attestation: OrgHandoverApprovalAttestationSpec | Mapping[str, Any],
        evidence_nodes: Sequence[OrgEvidenceLineageNodeSpec],
        *,
        evidence_seals: Sequence[OrgEvidenceBitemporalSealSpec] = (),
        observations: Sequence[OrgDiscriminatorObservationSpec] = (),
        evidence_reseals: Sequence[OrgEvidenceResealSpec] = (),
        adjudications: Sequence[OrgConflictAdjudicationSpec] = (),
        query_valid_time: int = 0,
        query_knowledge_time: int = 0,
        query_clock_domain: str = "org.bitemporal.epoch-sec.v1",
        extra_mutations: Sequence[OrgBitemporalMutation] = (),
        live_unresolved_conflict: bool = False,
        journal_db: str | Path | None = None,
    ) -> OrgExternalHandoffVerdict:
        return self.client.workspace_evaluate_handover_approval(
            self.workspace_root,
            entry_rel_path,
            self._require_db(journal_db),
            envelope,
            attestation,
            evidence_nodes,
            evidence_seals=evidence_seals,
            observations=observations,
            evidence_reseals=evidence_reseals,
            adjudications=adjudications,
            query_valid_time=query_valid_time,
            query_knowledge_time=query_knowledge_time,
            query_clock_domain=query_clock_domain,
            extra_mutations=extra_mutations,
            live_unresolved_conflict=live_unresolved_conflict,
        )

    def redeem_handoff_receipt(
        self,
        entry_rel_path: str,
        verdict: OrgExternalHandoffVerdict | Mapping[str, Any],
        receipt: OrgExternalExecutionReceiptSpec | Mapping[str, Any],
        *,
        approval_time: int = 0,
        expires_at: int | None = None,
        sealed_clock_domain: str = "",
        journal_db: str | Path | None = None,
    ) -> OrgTicketRedemptionResult:
        return self.client.workspace_redeem_handoff_receipt(
            self.workspace_root,
            entry_rel_path,
            self._require_db(journal_db),
            verdict,
            receipt,
            approval_time=approval_time,
            expires_at=expires_at,
            sealed_clock_domain=sealed_clock_domain,
        )

    def revoke_handoff_ticket(
        self,
        entry_rel_path: str,
        verdict: OrgExternalHandoffVerdict | Mapping[str, Any],
        revocation: OrgTicketRevocationSpec | Mapping[str, Any],
        *,
        approval_time: int = 0,
        sealed_clock_domain: str = "",
        journal_db: str | Path | None = None,
    ) -> OrgTicketRevocationResult:
        return self.client.workspace_revoke_handoff_ticket(
            self.workspace_root,
            entry_rel_path,
            self._require_db(journal_db),
            verdict,
            revocation,
            approval_time=approval_time,
            sealed_clock_domain=sealed_clock_domain,
        )

    def export_audit_archive(
        self,
        entry_rel_path: str,
        verdict: OrgExternalHandoffVerdict | Mapping[str, Any],
        evidence_nodes: Sequence[OrgEvidenceLineageNodeSpec],
        hypotheses: Sequence[OrgCompetingHypothesisSpec],
        branches: Sequence[OrgHypothesisBranchSpec],
        *,
        envelope_digest: str = "",
        approval_time: int = 0,
        expires_at: int = 0,
        verification_time: int = 0,
        audit_time: int | None = None,
        evidence_seals: Sequence[OrgEvidenceBitemporalSealSpec] = (),
        observations: Sequence[OrgDiscriminatorObservationSpec] = (),
        evidence_reseals: Sequence[OrgEvidenceResealSpec] = (),
        adjudications: Sequence[OrgConflictAdjudicationSpec] = (),
        query_valid_time: int | None = None,
        query_knowledge_time: int | None = None,
        query_clock_domain: str = "org.bitemporal.epoch-sec.v1",
        extra_mutations: Sequence[OrgBitemporalMutation] = (),
        unresolved_post_execution_conflict: bool = False,
        policy: OrgHypothesisMatrixPolicySpec | None = None,
        journal_db: str | Path | None = None,
    ) -> OrgInvestigationAuditArchiveBundle:
        return self.client.workspace_export_audit_archive(
            self.workspace_root,
            entry_rel_path,
            self._require_db(journal_db),
            verdict,
            evidence_nodes,
            hypotheses,
            branches,
            envelope_digest=envelope_digest,
            approval_time=approval_time,
            expires_at=expires_at,
            verification_time=verification_time,
            audit_time=audit_time,
            evidence_seals=evidence_seals,
            observations=observations,
            evidence_reseals=evidence_reseals,
            adjudications=adjudications,
            query_valid_time=query_valid_time,
            query_knowledge_time=query_knowledge_time,
            query_clock_domain=query_clock_domain,
            extra_mutations=extra_mutations,
            unresolved_post_execution_conflict=unresolved_post_execution_conflict,
            policy=policy,
        )

    def verify_audit_archive(
        self,
        entry_rel_path: str,
        verdict: OrgExternalHandoffVerdict | Mapping[str, Any],
        claimed_archive: OrgInvestigationAuditArchiveBundle | Mapping[str, Any],
        evidence_nodes: Sequence[OrgEvidenceLineageNodeSpec],
        hypotheses: Sequence[OrgCompetingHypothesisSpec],
        branches: Sequence[OrgHypothesisBranchSpec],
        *,
        envelope_digest: str = "",
        approval_time: int = 0,
        expires_at: int = 0,
        verification_time: int = 0,
        audit_time: int | None = None,
        evidence_seals: Sequence[OrgEvidenceBitemporalSealSpec] = (),
        observations: Sequence[OrgDiscriminatorObservationSpec] = (),
        evidence_reseals: Sequence[OrgEvidenceResealSpec] = (),
        adjudications: Sequence[OrgConflictAdjudicationSpec] = (),
        query_valid_time: int | None = None,
        query_knowledge_time: int | None = None,
        query_clock_domain: str = "org.bitemporal.epoch-sec.v1",
        extra_mutations: Sequence[OrgBitemporalMutation] = (),
        unresolved_post_execution_conflict: bool = False,
        policy: OrgHypothesisMatrixPolicySpec | None = None,
        journal_db: str | Path | None = None,
    ) -> OrgAuditArchiveVerificationReport:
        return self.client.workspace_verify_audit_archive(
            self.workspace_root,
            entry_rel_path,
            self._require_db(journal_db),
            verdict,
            claimed_archive,
            evidence_nodes,
            hypotheses,
            branches,
            envelope_digest=envelope_digest,
            approval_time=approval_time,
            expires_at=expires_at,
            verification_time=verification_time,
            audit_time=audit_time,
            evidence_seals=evidence_seals,
            observations=observations,
            evidence_reseals=evidence_reseals,
            adjudications=adjudications,
            query_valid_time=query_valid_time,
            query_knowledge_time=query_knowledge_time,
            query_clock_domain=query_clock_domain,
            extra_mutations=extra_mutations,
            unresolved_post_execution_conflict=unresolved_post_execution_conflict,
            policy=policy,
        )

    def diff_audit_archives(
        self,
        before_archive: OrgInvestigationAuditArchiveBundle | Mapping[str, Any],
        after_archive: OrgInvestigationAuditArchiveBundle | Mapping[str, Any],
    ) -> OrgAuditArchiveCustodyDiff:
        return self.client.workspace_diff_audit_archives(before_archive, after_archive)

    def seal_audit_archive(
        self,
        entry_rel_path: str,
        seal_id: str,
        verdict: OrgExternalHandoffVerdict | Mapping[str, Any],
        evidence_nodes: Sequence[OrgEvidenceLineageNodeSpec],
        hypotheses: Sequence[OrgCompetingHypothesisSpec],
        branches: Sequence[OrgHypothesisBranchSpec],
        *,
        prev_seal_digest: str | None = None,
        sealed_at: int = 0,
        claimed_archive: OrgInvestigationAuditArchiveBundle | Mapping[str, Any] | None = None,
        envelope_digest: str = "",
        approval_time: int = 0,
        expires_at: int = 0,
        verification_time: int = 0,
        audit_time: int | None = None,
        evidence_seals: Sequence[OrgEvidenceBitemporalSealSpec] = (),
        observations: Sequence[OrgDiscriminatorObservationSpec] = (),
        evidence_reseals: Sequence[OrgEvidenceResealSpec] = (),
        adjudications: Sequence[OrgConflictAdjudicationSpec] = (),
        query_valid_time: int | None = None,
        query_knowledge_time: int | None = None,
        query_clock_domain: str = "org.bitemporal.epoch-sec.v1",
        extra_mutations: Sequence[OrgBitemporalMutation] = (),
        unresolved_post_execution_conflict: bool = False,
        policy: OrgHypothesisMatrixPolicySpec | None = None,
        journal_db: str | Path | None = None,
    ) -> OrgAuditSealAppendResult:
        return self.client.workspace_seal_audit_archive(
            self.workspace_root,
            entry_rel_path,
            self._require_db(journal_db),
            seal_id,
            verdict,
            evidence_nodes,
            hypotheses,
            branches,
            prev_seal_digest=prev_seal_digest,
            sealed_at=sealed_at,
            claimed_archive=claimed_archive,
            envelope_digest=envelope_digest,
            approval_time=approval_time,
            expires_at=expires_at,
            verification_time=verification_time,
            audit_time=audit_time,
            evidence_seals=evidence_seals,
            observations=observations,
            evidence_reseals=evidence_reseals,
            adjudications=adjudications,
            query_valid_time=query_valid_time,
            query_knowledge_time=query_knowledge_time,
            query_clock_domain=query_clock_domain,
            extra_mutations=extra_mutations,
            unresolved_post_execution_conflict=unresolved_post_execution_conflict,
            policy=policy,
        )

    def record_auditor_attestation(
        self,
        entry_rel_path: str,
        attestation: OrgIndependentAuditorAttestationSpec | Mapping[str, Any],
        *,
        target_clock_domain: str = "org.bitemporal.epoch-sec.v1",
        journal_db: str | Path | None = None,
    ) -> OrgAuditorAttestationRecordResult:
        return self.client.workspace_record_auditor_attestation(
            self.workspace_root,
            entry_rel_path,
            self._require_db(journal_db),
            attestation,
            target_clock_domain=target_clock_domain,
        )

    def evaluate_auditor_quorum(
        self,
        entry_rel_path: str,
        *,
        seal_digest: str = "",
        required_quorum: int = 2,
        target_clock_domain: str = "org.bitemporal.epoch-sec.v1",
        extra_attestations: Sequence[OrgIndependentAuditorAttestationSpec | Mapping[str, Any]] = (),
        journal_db: str | Path | None = None,
    ) -> OrgAuditorQuorumVerdict:
        return self.client.workspace_evaluate_auditor_quorum(
            self.workspace_root,
            entry_rel_path,
            self._require_db(journal_db),
            seal_digest=seal_digest,
            required_quorum=required_quorum,
            target_clock_domain=target_clock_domain,
            extra_attestations=extra_attestations,
        )

    def export_audit_certificate(
        self,
        entry_rel_path: str,
        certificate_id: str,
        workspace_id: str,
        *,
        target_seal_digest: str = "",
        target_clock_domain: str = "org.bitemporal.epoch-sec.v1",
        required_quorum: int = 2,
        exported_at: int = 0,
        extra_attestations: Sequence[OrgIndependentAuditorAttestationSpec | Mapping[str, Any]] = (),
        journal_db: str | Path | None = None,
    ) -> OrgAuditQuorumCertificate:
        return self.client.workspace_export_audit_certificate(
            self.workspace_root,
            entry_rel_path,
            self._require_db(journal_db),
            certificate_id,
            workspace_id,
            target_seal_digest=target_seal_digest,
            target_clock_domain=target_clock_domain,
            required_quorum=required_quorum,
            exported_at=exported_at,
            extra_attestations=extra_attestations,
        )

    def verify_audit_certificate(
        self,
        certificate: OrgAuditQuorumCertificate | Mapping[str, Any],
    ) -> OrgAuditCertificateVerificationReport:
        return self.client.workspace_verify_audit_certificate(certificate)

    def evaluate_federated_audit_portfolio(
        self,
        certificates: Sequence[OrgAuditQuorumCertificate | Mapping[str, Any]],
        *,
        expected_clock_domain: str = "org.bitemporal.epoch-sec.v1",
    ) -> OrgFederatedAuditPortfolioReport:
        return self.client.workspace_evaluate_federated_audit_portfolio(
            certificates,
            expected_clock_domain=expected_clock_domain,
        )

    def verify_audit_certificate_crl(
        self,
        revocation_policy: OrgAuditRevocationPolicySpec | Mapping[str, Any],
        certificate: OrgAuditQuorumCertificate | Mapping[str, Any],
    ) -> OrgRevocationAwareCertificateReport:
        return self.client.workspace_verify_audit_certificate_crl(
            revocation_policy, certificate
        )

    def evaluate_federated_portfolio_crl(
        self,
        revocation_policy: OrgAuditRevocationPolicySpec | Mapping[str, Any],
        certificates: Sequence[OrgAuditQuorumCertificate | Mapping[str, Any]],
        *,
        expected_clock_domain: str = "org.bitemporal.epoch-sec.v1",
    ) -> OrgRevocationAwareFederatedPortfolioReport:
        return self.client.workspace_evaluate_federated_portfolio_crl(
            revocation_policy,
            certificates,
            expected_clock_domain=expected_clock_domain,
        )

    def append_crl_snapshot(
        self,
        snapshot_id: str,
        published_at: int,
        policy: OrgAuditRevocationPolicySpec | Mapping[str, Any],
        *,
        prev_chain: Sequence[OrgCrlSnapshotEntrySpec | Mapping[str, Any]] = (),
    ) -> OrgCrlSnapshotChainAppendResult:
        return self.client.workspace_append_crl_snapshot(
            snapshot_id, published_at, policy, prev_chain=prev_chain
        )

    def verify_audit_certificate_crl_chain(
        self,
        freshness_policy: OrgCrlFreshnessPolicySpec | Mapping[str, Any],
        crl_snapshot_chain: Sequence[OrgCrlSnapshotEntrySpec | Mapping[str, Any]],
        issuer_attestations: Sequence[OrgCrlIssuerAttestationSpec | Mapping[str, Any]],
        certificate: OrgAuditQuorumCertificate | Mapping[str, Any],
    ) -> OrgFreshnessVerifiedCertificateReport:
        return self.client.workspace_verify_audit_certificate_crl_chain(
            freshness_policy, crl_snapshot_chain, issuer_attestations, certificate
        )

    def evaluate_federated_portfolio_crl_chain(
        self,
        freshness_policy: OrgCrlFreshnessPolicySpec | Mapping[str, Any],
        crl_snapshot_chain: Sequence[OrgCrlSnapshotEntrySpec | Mapping[str, Any]],
        issuer_attestations: Sequence[OrgCrlIssuerAttestationSpec | Mapping[str, Any]],
        certificates: Sequence[OrgAuditQuorumCertificate | Mapping[str, Any]],
    ) -> OrgFreshnessVerifiedFederatedPortfolioReport:
        return self.client.workspace_evaluate_federated_portfolio_crl_chain(
            freshness_policy, crl_snapshot_chain, issuer_attestations, certificates
        )

    def compact_crl_chain(
        self,
        checkpoint_id: str,
        crl_snapshot_chain: Sequence[OrgCrlSnapshotEntrySpec | Mapping[str, Any]],
        *,
        anchor_seq_index: int | None = None,
    ) -> OrgCompactedCrlWindowBundleResult:
        return self.client.workspace_compact_crl_chain(
            checkpoint_id, crl_snapshot_chain, anchor_seq_index=anchor_seq_index
        )

    def verify_audit_certificate_compacted_crl(
        self,
        compaction_policy: OrgCrlCompactionPolicySpec | Mapping[str, Any],
        checkpoint: OrgCrlCheckpointAnchorSpec | Mapping[str, Any],
        checkpoint_attestations: Sequence[OrgCrlIssuerAttestationSpec | Mapping[str, Any]],
        suffix_chain: Sequence[OrgCrlSnapshotEntrySpec | Mapping[str, Any]],
        head_issuer_attestations: Sequence[OrgCrlIssuerAttestationSpec | Mapping[str, Any]],
        certificate: OrgAuditQuorumCertificate | Mapping[str, Any],
    ) -> OrgCompactedCrlCertificateReport:
        return self.client.workspace_verify_audit_certificate_compacted_crl(
            compaction_policy,
            checkpoint,
            checkpoint_attestations,
            suffix_chain,
            head_issuer_attestations,
            certificate,
        )

    def evaluate_federated_portfolio_compacted_crl(
        self,
        compaction_policy: OrgCrlCompactionPolicySpec | Mapping[str, Any],
        checkpoint: OrgCrlCheckpointAnchorSpec | Mapping[str, Any],
        checkpoint_attestations: Sequence[OrgCrlIssuerAttestationSpec | Mapping[str, Any]],
        suffix_chain: Sequence[OrgCrlSnapshotEntrySpec | Mapping[str, Any]],
        head_issuer_attestations: Sequence[OrgCrlIssuerAttestationSpec | Mapping[str, Any]],
        certificates: Sequence[OrgAuditQuorumCertificate | Mapping[str, Any]],
    ) -> OrgCompactedCrlFederatedPortfolioReport:
        return self.client.workspace_evaluate_federated_portfolio_compacted_crl(
            compaction_policy,
            checkpoint,
            checkpoint_attestations,
            suffix_chain,
            head_issuer_attestations,
            certificates,
        )

    def create_crl_relay_link(
        self,
        link_id: str,
        prev_checkpoint: OrgCrlCheckpointAnchorSpec | Mapping[str, Any],
        next_checkpoint: OrgCrlCheckpointAnchorSpec | Mapping[str, Any],
        relay_attestations: Sequence[OrgCrlIssuerAttestationSpec | Mapping[str, Any]],
    ) -> OrgCrlRelayLinkResult:
        return self.client.workspace_create_crl_relay_link(
            link_id, prev_checkpoint, next_checkpoint, relay_attestations
        )

    def verify_audit_certificate_checkpoint_relay(
        self,
        relay_policy: OrgCrlRelayPolicySpec | Mapping[str, Any],
        issuer_key_epochs: Sequence[OrgCrlIssuerKeyEpochSpec | Mapping[str, Any]],
        trust_anchor_checkpoint: OrgCrlCheckpointAnchorSpec | Mapping[str, Any],
        trust_anchor_attestations: Sequence[OrgCrlIssuerAttestationSpec | Mapping[str, Any]],
        relay_links: Sequence[
            OrgCrlCheckpointRelayLinkSpec | OrgCrlRelayLinkResult | Mapping[str, Any]
        ],
        suffix_chain: Sequence[OrgCrlSnapshotEntrySpec | Mapping[str, Any]],
        head_issuer_attestations: Sequence[OrgCrlIssuerAttestationSpec | Mapping[str, Any]],
        certificate: OrgAuditQuorumCertificate | Mapping[str, Any],
    ) -> OrgRelayCrlCertificateReport:
        return self.client.workspace_verify_audit_certificate_checkpoint_relay(
            relay_policy,
            issuer_key_epochs,
            trust_anchor_checkpoint,
            trust_anchor_attestations,
            relay_links,
            suffix_chain,
            head_issuer_attestations,
            certificate,
        )

    def evaluate_federated_portfolio_checkpoint_relay(
        self,
        relay_policy: OrgCrlRelayPolicySpec | Mapping[str, Any],
        issuer_key_epochs: Sequence[OrgCrlIssuerKeyEpochSpec | Mapping[str, Any]],
        trust_anchor_checkpoint: OrgCrlCheckpointAnchorSpec | Mapping[str, Any],
        trust_anchor_attestations: Sequence[OrgCrlIssuerAttestationSpec | Mapping[str, Any]],
        relay_links: Sequence[
            OrgCrlCheckpointRelayLinkSpec | OrgCrlRelayLinkResult | Mapping[str, Any]
        ],
        suffix_chain: Sequence[OrgCrlSnapshotEntrySpec | Mapping[str, Any]],
        head_issuer_attestations: Sequence[OrgCrlIssuerAttestationSpec | Mapping[str, Any]],
        certificates: Sequence[OrgAuditQuorumCertificate | Mapping[str, Any]],
    ) -> OrgRelayCrlFederatedPortfolioReport:
        return self.client.workspace_evaluate_federated_portfolio_checkpoint_relay(
            relay_policy,
            issuer_key_epochs,
            trust_anchor_checkpoint,
            trust_anchor_attestations,
            relay_links,
            suffix_chain,
            head_issuer_attestations,
            certificates,
        )

    def verify_post_execution(
        self,
        entry_rel_path: str,
        envelope_digest: str,
        evidence_nodes: Sequence[OrgEvidenceLineageNodeSpec],
        hypotheses: Sequence[OrgCompetingHypothesisSpec],
        branches: Sequence[OrgHypothesisBranchSpec],
        *,
        ticket_digest: str = "",
        evidence_seals: Sequence[OrgEvidenceBitemporalSealSpec] = (),
        observations: Sequence[OrgDiscriminatorObservationSpec] = (),
        evidence_reseals: Sequence[OrgEvidenceResealSpec] = (),
        adjudications: Sequence[OrgConflictAdjudicationSpec] = (),
        verification_time: int = 0,
        query_valid_time: int | None = None,
        query_knowledge_time: int | None = None,
        query_clock_domain: str = "org.bitemporal.epoch-sec.v1",
        extra_mutations: Sequence[OrgBitemporalMutation] = (),
        unresolved_post_execution_conflict: bool = False,
        policy: OrgHypothesisMatrixPolicySpec | None = None,
        journal_db: str | Path | None = None,
    ) -> OrgPostExecutionVerificationClosure:
        return self.client.workspace_verify_post_execution(
            self.workspace_root,
            entry_rel_path,
            self._require_db(journal_db),
            envelope_digest,
            evidence_nodes,
            hypotheses,
            branches,
            ticket_digest=ticket_digest,
            evidence_seals=evidence_seals,
            observations=observations,
            evidence_reseals=evidence_reseals,
            adjudications=adjudications,
            verification_time=verification_time,
            query_valid_time=query_valid_time,
            query_knowledge_time=query_knowledge_time,
            query_clock_domain=query_clock_domain,
            extra_mutations=extra_mutations,
            unresolved_post_execution_conflict=unresolved_post_execution_conflict,
            policy=policy,
        )

    def sweep_upstream_invalidation(
        self,
        entry_paths: Sequence[str],
        updated_paths: Sequence[str],
    ) -> OrgUpstreamSweepResult:
        return self.client.sweep_upstream_invalidation(
            self.workspace_root, entry_paths, updated_paths
        )

    def project_and_commit(
        self,
        entry_rel_path: str,
        *,
        journal_db: str | Path | None = None,
        evidence: Sequence[OrgEvidenceSpec] = (),
        proposer_role: TrustRole = "observed-fact",
        task_id: str = "py-project-actor",
        worktree: str = "wt/py",
        cut: int = 1,
        case_signals: Sequence[str] = (),
        focus_property_ids: Sequence[str] = (),
        ledger_mode: LedgerMode = "inline",
        valid_time: int | None = None,
        knowledge_time: int | None = None,
        bitemporal_mutations: Sequence[OrgBitemporalMutation] = (),
    ) -> OrgMutationReceipt:
        return self.client.project_and_commit(
            self.workspace_root,
            entry_rel_path,
            self._require_db(journal_db),
            evidence=evidence,
            proposer_role=proposer_role,
            task_id=task_id,
            worktree=worktree,
            cut=cut,
            case_signals=case_signals,
            focus_property_ids=focus_property_ids,
            ledger_mode=ledger_mode,
            valid_time=valid_time,
            knowledge_time=knowledge_time,
            bitemporal_mutations=bitemporal_mutations,
        )

    def apply_edits(
        self,
        entry_rel_path: str,
        edit_ops: Sequence[OrgEditOpSpec],
        *,
        journal_db: str | Path | None = None,
        evidence: Sequence[OrgEvidenceSpec] = (),
        proposer_role: TrustRole = "model-proposal",
        task_id: str = "py-edit-actor",
        worktree: str = "wt/py",
        cut: int = 1,
        case_signals: Sequence[str] = (),
    ) -> OrgMutationReceipt:
        return self.client.apply_edits(
            self.workspace_root,
            entry_rel_path,
            self._require_db(journal_db),
            edit_ops,
            evidence=evidence,
            proposer_role=proposer_role,
            task_id=task_id,
            worktree=worktree,
            cut=cut,
            case_signals=case_signals,
        )

    def claim(
        self,
        entry_rel_path: str,
        *,
        node_id: str,
        actor_id: str,
        journal_db: str | Path | None = None,
        worktree: str = "wt/py",
        lease_epoch: int = 1,
        now: int = 0,
        ttl: int = 120,
        proposer_role: TrustRole = "observed-fact",
    ) -> OrgMutationReceipt:
        return self.client.claim(
            self.workspace_root,
            entry_rel_path,
            self._require_db(journal_db),
            node_id=node_id,
            actor_id=actor_id,
            worktree=worktree,
            lease_epoch=lease_epoch,
            now=now,
            ttl=ttl,
            proposer_role=proposer_role,
        )

    def handover(
        self,
        entry_rel_path: str,
        *,
        node_id: str,
        from_actor_id: str,
        next_actor_id: str,
        journal_db: str | Path | None = None,
        worktree: str = "wt/py",
        lease_epoch: int = 2,
        custody_oid: str = "custody:transfer",
        now: int = 0,
        ttl: int = 120,
        proposer_role: TrustRole = "observed-fact",
    ) -> OrgMutationReceipt:
        return self.client.handover(
            self.workspace_root,
            entry_rel_path,
            self._require_db(journal_db),
            node_id=node_id,
            from_actor_id=from_actor_id,
            next_actor_id=next_actor_id,
            worktree=worktree,
            lease_epoch=lease_epoch,
            custody_oid=custody_oid,
            now=now,
            ttl=ttl,
            proposer_role=proposer_role,
        )

    def fleet_rebase(
        self,
        entry_rel_path: str,
        proposals: Sequence[OrgFleetProposalSpec],
        *,
        journal_db: str | Path | None = None,
        coordinator_id: str = "py-fleet-coord",
        evidence: Sequence[OrgEvidenceSpec] = (),
        now: int = 0,
        max_proposer_role: TrustRole = "observed-fact",
    ) -> OrgMutationReceipt:
        return self.client.fleet_rebase(
            self.workspace_root,
            entry_rel_path,
            self._require_db(journal_db),
            proposals,
            coordinator_id=coordinator_id,
            evidence=evidence,
            now=now,
            max_proposer_role=max_proposer_role,
        )

    def recover(
        self,
        entry_rel_path: str,
        *,
        journal_db: str | Path | None = None,
    ) -> tuple[bool, OrgSessionSnapshot | None, Mapping[str, Any]]:
        return self.client.recover(
            self.workspace_root, entry_rel_path, self._require_db(journal_db)
        )

    def evict_cache(self) -> int:
        return self.client.evict_cache(self.workspace_root)

    def turn_driver(
        self,
        entry_rel_path: str,
        *,
        viewer_actor_id: str | None = None,
        max_disclosed_bytes: int | None = None,
        ledger_mode: LedgerMode = "inline",
    ) -> OrgProgressiveTurnDriver:
        """Creates a closed-loop Two-Zone progressive turn driver bound to `entry_rel_path`."""
        return OrgProgressiveTurnDriver(
            handle=self,
            entry_rel_path=entry_rel_path,
            viewer_actor_id=viewer_actor_id,
            max_disclosed_bytes=max_disclosed_bytes,
            ledger_mode=ledger_mode,
        )


class OrgProgressiveTurnDriver:
    """Thin zero-domain-logic closed-loop Agent turn driver over `OrgBoundWorkspaceHandle`.

    Every semantic decision (Orgize parsing, ASCENT frontier solve, attestation
    verification, SQLite WAL writeback) stays strictly inside the Gerbil Scheme host.
    Supports BOTH clean externalized SQLite WAL Journal attestations (`ledger_mode="journal"`)
    and stateless inline attestations (`ledger_mode="inline"`), plus native ISO GQL
    drill-down and bitemporal causal-cone observation.
    """

    def __init__(
        self,
        handle: OrgBoundWorkspaceHandle,
        entry_rel_path: str,
        *,
        viewer_actor_id: str | None = None,
        max_disclosed_bytes: int | None = None,
        ledger_mode: LedgerMode = "inline",
    ) -> None:
        _validate_ledger_mode(ledger_mode)
        self.handle = handle
        self.entry_rel_path = entry_rel_path
        self.viewer_actor_id = viewer_actor_id
        self.max_disclosed_bytes = max_disclosed_bytes
        self.ledger_mode: LedgerMode = ledger_mode
        self._history: list[OrgTurnMetrics] = []
        self._baseline_zone1_digest: str | None = None
        self._last_snapshot: OrgSessionSnapshot | None = None

    @property
    def history(self) -> tuple[OrgTurnMetrics, ...]:
        return tuple(self._history)

    @property
    def last_snapshot(self) -> OrgSessionSnapshot | None:
        return self._last_snapshot

    @property
    def kv_prefix_stable(self) -> bool:
        if not self._history:
            return True
        first = self._history[0].zone1_prefix_digest
        return all(m.zone1_prefix_digest == first for m in self._history)

    @property
    def mean_compression_ratio_pct(self) -> float:
        if not self._history:
            return 0.0
        return sum(m.compression_ratio_pct for m in self._history) / len(self._history)

    def _record_snapshot(self, snap: OrgSessionSnapshot) -> OrgAgentTurnPacket:
        self._last_snapshot = snap
        kv_hit = (
            self._baseline_zone1_digest is not None
            and snap.zone1_prefix_digest == self._baseline_zone1_digest
        )
        if self._baseline_zone1_digest is None and snap.zone1_prefix_digest:
            self._baseline_zone1_digest = snap.zone1_prefix_digest
        comp = snap.compression_metrics
        self._history.append(
            OrgTurnMetrics(
                turn_index=len(self._history) + 1,
                discharged_count=len(snap.discharged_obligation_ids),
                active_frontier_count=len(snap.active_frontier_obligation_ids),
                raw_org_bytes=comp.raw_org_bytes if comp is not None else 0,
                disclosed_slice_bytes=comp.disclosed_slice_bytes if comp is not None else 0,
                compression_ratio_pct=comp.compression_ratio_pct if comp is not None else 0,
                zone1_prefix_digest=snap.zone1_prefix_digest,
                kv_prefix_cache_hit=kv_hit,
            )
        )
        return snap.to_turn_packet()

    def observe(
        self,
        *,
        drill_downs: Mapping[str, int] | None = None,
        signals: Sequence[str] = (),
        focus_property_ids: Sequence[str] = (),
        valid_time: int | None = None,
        knowledge_time: int | None = None,
        bitemporal_mutations: Sequence[OrgBitemporalMutation] = (),
    ) -> OrgAgentTurnPacket:
        """Observes the live progressive frontier purely from disk/Journal (ZERO carried-over evidence)."""
        snap = self.handle.inspect(
            self.entry_rel_path,
            signals=signals,
            focus_property_ids=focus_property_ids,
            drill_downs=drill_downs,
            viewer_actor_id=self.viewer_actor_id,
            max_disclosed_bytes=self.max_disclosed_bytes,
            ledger_mode=self.ledger_mode,
            valid_time=valid_time,
            knowledge_time=knowledge_time,
            bitemporal_mutations=bitemporal_mutations,
        )
        return self._record_snapshot(snap)

    def gql_query(
        self,
        *,
        element_kind: str = "headline",
        relation: str | None = None,
        where_field: str | None = None,
        where_op: str = "exact",
        where_value: Any = None,
        bound: int = 128,
    ) -> OrgGqlQueryResult:
        """Runs a native ISO GQL query over the driver's Org workspace graph."""
        return self.handle.gql_query(
            self.entry_rel_path,
            element_kind=element_kind,
            relation=relation,
            where_field=where_field,
            where_op=where_op,
            where_value=where_value,
            bound=bound,
        )

    def drill_down(
        self, node_ids: Sequence[str], *, level: int = 3
    ) -> OrgAgentTurnPacket:
        """Losslessly drills down on omitted Org nodes from the Omission Receipt."""
        return self.observe(drill_downs={nid: level for nid in node_ids})

    def submit_and_commit(
        self,
        evidence: Sequence[OrgEvidenceSpec],
        *,
        proposer_role: TrustRole = "observed-fact",
        task_id: str = "py-turn-driver",
        worktree: str = "wt/driver",
        valid_time: int | None = None,
        knowledge_time: int | None = None,
    ) -> tuple[OrgMutationReceipt, OrgAgentTurnPacket]:
        """Atomically persists verified discharge attestations and observes the next frontier."""
        rcpt = self.handle.project_and_commit(
            self.entry_rel_path,
            evidence=evidence,
            proposer_role=proposer_role,
            task_id=task_id,
            worktree=worktree,
            ledger_mode=self.ledger_mode,
            valid_time=valid_time,
            knowledge_time=knowledge_time,
        )
        pkt = self.observe(valid_time=valid_time, knowledge_time=knowledge_time)
        return rcpt, pkt

    def observe_with_hypotheses(
        self,
        evidence_nodes: Sequence[OrgEvidenceLineageNodeSpec],
        hypotheses: Sequence[OrgCompetingHypothesisSpec],
        branches: Sequence[OrgHypothesisBranchSpec],
        *,
        query_valid_time: int = 0,
        query_knowledge_time: int = 0,
        query_clock_domain: str = "org.bitemporal.epoch-sec.v1",
        evidence_seals: Sequence[OrgEvidenceBitemporalSealSpec] = (),
        policy: OrgHypothesisMatrixPolicySpec | None = None,
        branch_costs: Mapping[str, int] | None = None,
        extra_mutations: Sequence[OrgBitemporalMutation] = (),
        drill_down_hypothesis_ids: Sequence[str] = (),
        drill_downs: Mapping[str, int] | None = None,
        cut: int = 1,
        journal_db: str | Path | None = None,
    ) -> OrgTwoZoneHypothesisTurnPacket:
        """Observes a Two-Zone KV-Prefix-Stable Hypothesis Turn Packet and records Zone-1 stability telemetry (Slice 79)."""
        pkt = self.handle.hypothesis_turn_packet(
            self.entry_rel_path,
            evidence_nodes,
            hypotheses,
            branches,
            query_valid_time=query_valid_time,
            query_knowledge_time=query_knowledge_time,
            query_clock_domain=query_clock_domain,
            evidence_seals=evidence_seals,
            policy=policy,
            branch_costs=branch_costs,
            extra_mutations=extra_mutations,
            drill_down_hypothesis_ids=drill_down_hypothesis_ids,
            drill_downs=drill_downs,
            viewer_actor_id=self.viewer_actor_id,
            max_disclosed_bytes=self.max_disclosed_bytes,
            ledger_mode=self.ledger_mode,
            cut=cut,
            journal_db=journal_db,
        )
        kv_hit = (
            self._baseline_zone1_digest is not None
            and pkt.zone1_prefix_digest == self._baseline_zone1_digest
        )
        if self._baseline_zone1_digest is None and pkt.zone1_prefix_digest:
            self._baseline_zone1_digest = pkt.zone1_prefix_digest
        self._history.append(
            OrgTurnMetrics(
                turn_index=len(self._history) + 1,
                discharged_count=0,
                active_frontier_count=pkt.base_actionable_obligation_count,
                raw_org_bytes=pkt.full_unfiltered_hypothesis_bytes,
                disclosed_slice_bytes=pkt.zone2_hypothesis_bytes,
                compression_ratio_pct=pkt.hypothesis_compression_ratio_pct,
                zone1_prefix_digest=pkt.zone1_prefix_digest,
                kv_prefix_cache_hit=kv_hit,
            )
        )
        return pkt


class GraphOrgWorkspace:
    """Converged zero-jargon `graph-engine` Org workspace facade (defaults to clean `journal` mode).

    Six plain verbs over pure natural-language Org + Orgize `Org Contract` +
    native ISO GQL + `temporal-causality` (bitemporal cone, structural impact &
    ASCENT Temporal Lens replay) + externalized SQLite WAL Journal:
      - `view(...)`
      - `query_gql(...)`
      - `structural_impact(...)`
      - `commit(...)`
      - `record_mutation(...)`
      - `temporal_replay(...)`
    """

    def __init__(
        self,
        handle: OrgBoundWorkspaceHandle,
        entry_rel_path: str,
        *,
        viewer_actor_id: str | None = None,
        max_disclosed_bytes: int | None = None,
        ledger_mode: LedgerMode = "journal",
    ) -> None:
        self._driver = OrgProgressiveTurnDriver(
            handle=handle,
            entry_rel_path=entry_rel_path,
            viewer_actor_id=viewer_actor_id,
            max_disclosed_bytes=max_disclosed_bytes,
            ledger_mode=ledger_mode,
        )

    @property
    def handle(self) -> OrgBoundWorkspaceHandle:
        return self._driver.handle

    @property
    def entry_rel_path(self) -> str:
        return self._driver.entry_rel_path

    @property
    def kv_prefix_stable(self) -> bool:
        return self._driver.kv_prefix_stable

    @property
    def last_snapshot(self) -> OrgSessionSnapshot | None:
        return self._driver.last_snapshot

    def view(
        self,
        *,
        drill_downs: Mapping[str, int] | None = None,
        valid_time: int | None = None,
        knowledge_time: int | None = None,
        bitemporal_mutations: Sequence[OrgBitemporalMutation] = (),
    ) -> OrgAgentTurnPacket:
        return self._driver.observe(
            drill_downs=drill_downs,
            valid_time=valid_time,
            knowledge_time=knowledge_time,
            bitemporal_mutations=bitemporal_mutations,
        )

    def query_gql(
        self,
        *,
        element_kind: str = "headline",
        relation: str | None = None,
        where_field: str | None = None,
        where_op: str = "exact",
        where_value: Any = None,
        bound: int = 128,
    ) -> OrgGqlQueryResult:
        return self._driver.gql_query(
            element_kind=element_kind,
            relation=relation,
            where_field=where_field,
            where_op=where_op,
            where_value=where_value,
            bound=bound,
        )

    def structural_impact(
        self,
        changed_ids: Sequence[str],
        *,
        relations: Sequence[str] = ("DEPENDS_ON", "PARENT_OF", "EVOLVED_FROM"),
        direction: Literal["dependents", "dependencies"] = "dependents",
    ) -> OrgStructuralImpactResult:
        return self._driver.handle.structural_impact(
            self._driver.entry_rel_path,
            changed_ids,
            relations=relations,
            direction=direction,
        )

    def commit(
        self,
        evidence: Sequence[OrgEvidenceSpec],
        *,
        proposer_role: TrustRole = "observed-fact",
        valid_time: int | None = None,
        knowledge_time: int | None = None,
    ) -> tuple[OrgMutationReceipt, OrgAgentTurnPacket]:
        return self._driver.submit_and_commit(
            evidence,
            proposer_role=proposer_role,
            valid_time=valid_time,
            knowledge_time=knowledge_time,
        )

    def record_mutation(
        self, mutation: OrgBitemporalMutation
    ) -> OrgMutationRecordReceipt:
        return self._driver.handle.record_mutation(
            self._driver.entry_rel_path, mutation
        )

    def temporal_replay(
        self,
        *,
        start_valid_time: int,
        end_valid_time: int,
        as_of_knowledge_time: int,
        root_event_id: str | None = None,
        horizon: int = 16,
        closed: bool = True,
    ) -> OrgTemporalReplayResult:
        return self._driver.handle.temporal_replay(
            self._driver.entry_rel_path,
            start_valid_time=start_valid_time,
            end_valid_time=end_valid_time,
            as_of_knowledge_time=as_of_knowledge_time,
            root_event_id=root_event_id,
            horizon=horizon,
            closed=closed,
        )

    def what_if_fork(
        self,
        *,
        fork_name: str,
        hypothetical_events: Sequence[OrgHypotheticalCausalEvent],
        start_valid_time: int,
        end_valid_time: int,
        as_of_knowledge_time: int,
        root_event_id: str | None = None,
        horizon: int = 16,
    ) -> OrgTemporalForkResult:
        return self._driver.handle.temporal_fork(
            self._driver.entry_rel_path,
            fork_name=fork_name,
            hypothetical_events=hypothetical_events,
            start_valid_time=start_valid_time,
            end_valid_time=end_valid_time,
            as_of_knowledge_time=as_of_knowledge_time,
            root_event_id=root_event_id,
            horizon=horizon,
        )

    def compare_generations(
        self,
        *,
        before_event_count: int,
        start_valid_time: int,
        end_valid_time: int,
        as_of_knowledge_time: int,
        after_event_count: int | None = None,
        root_event_id: str | None = None,
        horizon: int = 16,
    ) -> OrgTemporalCompareResult:
        return self._driver.handle.temporal_compare(
            self._driver.entry_rel_path,
            before_event_count=before_event_count,
            after_event_count=after_event_count,
            start_valid_time=start_valid_time,
            end_valid_time=end_valid_time,
            as_of_knowledge_time=as_of_knowledge_time,
            root_event_id=root_event_id,
            horizon=horizon,
        )

    def reconcile_evidence_frontier(
        self,
        prior_entries: Sequence[OrgEvidenceChainEntrySpec],
        subject_states: Sequence[OrgEvidenceSubjectStateSpec],
        *,
        candidate_subjects: Sequence[str] = (),
        requested_subjects: Sequence[str] = (),
        policy: OrgEvidenceFrontierPolicySpec | Literal["default", "strict-coding-review"] | None = None,
        cut: int = 1,
    ) -> OrgEvidenceFrontierResult:
        return self._driver.handle.client.reconcile_evidence_frontier(
            prior_entries,
            subject_states,
            candidate_subjects=candidate_subjects,
            requested_subjects=requested_subjects,
            policy=policy,
            cut=cut,
        )

    def evaluate_hypothesis_branches(
        self,
        evidence_nodes: Sequence[OrgEvidenceLineageNodeSpec],
        hypotheses: Sequence[OrgCompetingHypothesisSpec],
        branches: Sequence[OrgHypothesisBranchSpec],
        *,
        policy: OrgHypothesisMatrixPolicySpec | None = None,
    ) -> OrgHypothesisBranchMatrixResult:
        return self._driver.handle.client.evaluate_hypothesis_branches(
            evidence_nodes,
            hypotheses,
            branches,
            policy=policy,
        )

    def workspace_evaluate_hypotheses(
        self,
        evidence_nodes: Sequence[OrgEvidenceLineageNodeSpec],
        hypotheses: Sequence[OrgCompetingHypothesisSpec],
        branches: Sequence[OrgHypothesisBranchSpec],
        *,
        query_valid_time: int = 0,
        query_knowledge_time: int = 0,
        query_clock_domain: str = "org.bitemporal.epoch-sec.v1",
        evidence_seals: Sequence[OrgEvidenceBitemporalSealSpec] = (),
        policy: OrgHypothesisMatrixPolicySpec | None = None,
        branch_costs: Mapping[str, int] | None = None,
        extra_mutations: Sequence[OrgBitemporalMutation] = (),
        journal_db: str | Path | None = None,
    ) -> OrgJournalProjectedHypothesisResult:
        return self._driver.handle.client.workspace_evaluate_hypotheses(
            self._driver.entry_rel_path,
            self._driver.handle._require_db(journal_db),
            evidence_nodes,
            hypotheses,
            branches,
            query_valid_time=query_valid_time,
            query_knowledge_time=query_knowledge_time,
            query_clock_domain=query_clock_domain,
            evidence_seals=evidence_seals,
            policy=policy,
            branch_costs=branch_costs,
            extra_mutations=extra_mutations,
        )

    def hypothesis_turn_packet(
        self,
        evidence_nodes: Sequence[OrgEvidenceLineageNodeSpec],
        hypotheses: Sequence[OrgCompetingHypothesisSpec],
        branches: Sequence[OrgHypothesisBranchSpec],
        *,
        query_valid_time: int = 0,
        query_knowledge_time: int = 0,
        query_clock_domain: str = "org.bitemporal.epoch-sec.v1",
        evidence_seals: Sequence[OrgEvidenceBitemporalSealSpec] = (),
        policy: OrgHypothesisMatrixPolicySpec | None = None,
        branch_costs: Mapping[str, int] | None = None,
        extra_mutations: Sequence[OrgBitemporalMutation] = (),
        drill_down_hypothesis_ids: Sequence[str] = (),
        drill_downs: Mapping[str, int] | None = None,
        cut: int = 1,
        journal_db: str | Path | None = None,
    ) -> OrgTwoZoneHypothesisTurnPacket:
        """Fetches a Two-Zone KV-Prefix-Stable Hypothesis Turn Packet and tracks `kv_prefix_stable` (Slice 79)."""
        return self._driver.observe_with_hypotheses(
            evidence_nodes,
            hypotheses,
            branches,
            query_valid_time=query_valid_time,
            query_knowledge_time=query_knowledge_time,
            query_clock_domain=query_clock_domain,
            evidence_seals=evidence_seals,
            policy=policy,
            branch_costs=branch_costs,
            extra_mutations=extra_mutations,
            drill_down_hypothesis_ids=drill_down_hypothesis_ids,
            drill_downs=drill_downs,
            cut=cut,
            journal_db=journal_db,
        )

    def record_observation(
        self,
        observation: OrgDiscriminatorObservationSpec,
        *,
        query_clock_domain: str | None = None,
        journal_db: str | Path | None = None,
    ) -> OrgObservationRecordReceipt:
        """Durably ingests a trust-floor gated read-discriminator observation into SQLite WAL (Slice 80)."""
        return self._driver.handle.record_observation(
            self._driver.entry_rel_path,
            observation,
            query_clock_domain=query_clock_domain,
            journal_db=journal_db,
        )

    def reseal_evidence(
        self,
        reseal: OrgEvidenceResealSpec,
        *,
        base_evidence_seals: Sequence[OrgEvidenceBitemporalSealSpec] = (),
        journal_db: str | Path | None = None,
    ) -> OrgEvidenceResealReceipt:
        """Durably records a monotone bitemporal evidence re-seal into SQLite WAL (Slice 80)."""
        return self._driver.handle.reseal_evidence(
            self._driver.entry_rel_path,
            reseal,
            base_evidence_seals=base_evidence_seals,
            journal_db=journal_db,
        )

    def counterfactual_discriminator_fork(
        self,
        evidence_nodes: Sequence[OrgEvidenceLineageNodeSpec],
        hypotheses: Sequence[OrgCompetingHypothesisSpec],
        branches: Sequence[OrgHypothesisBranchSpec],
        *,
        target_branch_id: str | None = None,
        candidate_outcomes: Sequence[str] = (),
        observations: Sequence[OrgDiscriminatorObservationSpec] = (),
        evidence_reseals: Sequence[OrgEvidenceResealSpec] = (),
        query_valid_time: int = 0,
        query_knowledge_time: int = 0,
        query_clock_domain: str = "org.bitemporal.epoch-sec.v1",
        evidence_seals: Sequence[OrgEvidenceBitemporalSealSpec] = (),
        policy: OrgHypothesisMatrixPolicySpec | None = None,
        branch_costs: Mapping[str, int] | None = None,
        extra_mutations: Sequence[OrgBitemporalMutation] = (),
        journal_db: str | Path | None = None,
    ) -> OrgWorkspaceCounterfactualForkResult:
        """Read-only SQLite WAL counterfactual what-if fork & concurrent conflict audit (Slice 81)."""
        return self._driver.handle.counterfactual_discriminator_fork(
            self._driver.entry_rel_path,
            evidence_nodes,
            hypotheses,
            branches,
            target_branch_id=target_branch_id,
            candidate_outcomes=candidate_outcomes,
            observations=observations,
            evidence_reseals=evidence_reseals,
            query_valid_time=query_valid_time,
            query_knowledge_time=query_knowledge_time,
            query_clock_domain=query_clock_domain,
            evidence_seals=evidence_seals,
            policy=policy,
            branch_costs=branch_costs,
            extra_mutations=extra_mutations,
            journal_db=journal_db,
        )

    def adjudicate_observation_conflict(
        self,
        adjudication: OrgConflictAdjudicationSpec,
        *,
        journal_db: str | Path | None = None,
    ) -> OrgConflictAdjudicationReceipt:
        """Trust-floor gated durable SQLite WAL conflict adjudication ceremony (Slice 82)."""
        return self._driver.handle.adjudicate_observation_conflict(
            self._driver.entry_rel_path,
            adjudication,
            journal_db=journal_db,
        )

    def plan_discriminator_tree(
        self,
        evidence_nodes: Sequence[OrgEvidenceLineageNodeSpec],
        hypotheses: Sequence[OrgCompetingHypothesisSpec],
        branches: Sequence[OrgHypothesisBranchSpec],
        *,
        max_depth: int = 2,
        observations: Sequence[OrgDiscriminatorObservationSpec] = (),
        evidence_reseals: Sequence[OrgEvidenceResealSpec] = (),
        adjudications: Sequence[OrgConflictAdjudicationSpec] = (),
        query_valid_time: int = 0,
        query_knowledge_time: int = 0,
        query_clock_domain: str = "org.bitemporal.epoch-sec.v1",
        evidence_seals: Sequence[OrgEvidenceBitemporalSealSpec] = (),
        policy: OrgHypothesisMatrixPolicySpec | None = None,
        branch_costs: Mapping[str, int] | None = None,
        extra_mutations: Sequence[OrgBitemporalMutation] = (),
        journal_db: str | Path | None = None,
    ) -> OrgBoundedDecisionTreePlanResult:
        """Read-only SQLite WAL bounded-horizon sequential read-discriminator decision tree (Slice 82)."""
        return self._driver.handle.plan_discriminator_tree(
            self._driver.entry_rel_path,
            evidence_nodes,
            hypotheses,
            branches,
            max_depth=max_depth,
            observations=observations,
            evidence_reseals=evidence_reseals,
            adjudications=adjudications,
            query_valid_time=query_valid_time,
            query_knowledge_time=query_knowledge_time,
            query_clock_domain=query_clock_domain,
            evidence_seals=evidence_seals,
            policy=policy,
            branch_costs=branch_costs,
            extra_mutations=extra_mutations,
            journal_db=journal_db,
        )

    def advance_discriminator_tree(
        self,
        prior_plan: OrgBoundedDecisionTreePlanResult | Mapping[str, Any],
        evidence_nodes: Sequence[OrgEvidenceLineageNodeSpec],
        hypotheses: Sequence[OrgCompetingHypothesisSpec],
        branches: Sequence[OrgHypothesisBranchSpec],
        *,
        observations: Sequence[OrgDiscriminatorObservationSpec] = (),
        evidence_reseals: Sequence[OrgEvidenceResealSpec] = (),
        adjudications: Sequence[OrgConflictAdjudicationSpec] = (),
        baseline_observation_ids: Sequence[str] | None = None,
        prior_invalidated_evidence_ids: Sequence[str] | None = None,
        expected_prior_plan_digest: str | None = None,
        max_depth: int | None = None,
        query_valid_time: int = 0,
        query_knowledge_time: int = 0,
        query_clock_domain: str = "org.bitemporal.epoch-sec.v1",
        evidence_seals: Sequence[OrgEvidenceBitemporalSealSpec] = (),
        policy: OrgHypothesisMatrixPolicySpec | None = None,
        branch_costs: Mapping[str, int] | None = None,
        extra_mutations: Sequence[OrgBitemporalMutation] = (),
        journal_db: str | Path | None = None,
    ) -> OrgDecisionTreeCursorResult:
        """Read-only SQLite WAL adaptive decision-tree cursor advancement & fail-closed replanning (Slice 83)."""
        return self._driver.handle.advance_discriminator_tree(
            self._driver.entry_rel_path,
            prior_plan,
            evidence_nodes,
            hypotheses,
            branches,
            observations=observations,
            evidence_reseals=evidence_reseals,
            adjudications=adjudications,
            baseline_observation_ids=baseline_observation_ids,
            prior_invalidated_evidence_ids=prior_invalidated_evidence_ids,
            expected_prior_plan_digest=expected_prior_plan_digest,
            max_depth=max_depth,
            query_valid_time=query_valid_time,
            query_knowledge_time=query_knowledge_time,
            query_clock_domain=query_clock_domain,
            evidence_seals=evidence_seals,
            policy=policy,
            branch_costs=branch_costs,
            extra_mutations=extra_mutations,
            journal_db=journal_db,
        )

    def build_handover_envelope(
        self,
        prior_plan: OrgBoundedDecisionTreePlanResult | Mapping[str, Any],
        evidence_nodes: Sequence[OrgEvidenceLineageNodeSpec],
        hypotheses: Sequence[OrgCompetingHypothesisSpec],
        branches: Sequence[OrgHypothesisBranchSpec],
        *,
        observations: Sequence[OrgDiscriminatorObservationSpec] = (),
        evidence_reseals: Sequence[OrgEvidenceResealSpec] = (),
        adjudications: Sequence[OrgConflictAdjudicationSpec] = (),
        baseline_observation_ids: Sequence[str] | None = None,
        prior_invalidated_evidence_ids: Sequence[str] | None = None,
        expected_prior_plan_digest: str | None = None,
        max_depth: int | None = None,
        query_valid_time: int = 0,
        query_knowledge_time: int = 0,
        query_clock_domain: str = "org.bitemporal.epoch-sec.v1",
        evidence_seals: Sequence[OrgEvidenceBitemporalSealSpec] = (),
        policy: OrgHypothesisMatrixPolicySpec | None = None,
        branch_costs: Mapping[str, int] | None = None,
        extra_mutations: Sequence[OrgBitemporalMutation] = (),
        journal_db: str | Path | None = None,
    ) -> OrgInvestigationHandoverEnvelope:
        """Read-only SQLite WAL converged investigation handover envelope sealing (Slice 84)."""
        return self._driver.handle.build_handover_envelope(
            self._driver.entry_rel_path,
            prior_plan,
            evidence_nodes,
            hypotheses,
            branches,
            observations=observations,
            evidence_reseals=evidence_reseals,
            adjudications=adjudications,
            baseline_observation_ids=baseline_observation_ids,
            prior_invalidated_evidence_ids=prior_invalidated_evidence_ids,
            expected_prior_plan_digest=expected_prior_plan_digest,
            max_depth=max_depth,
            query_valid_time=query_valid_time,
            query_knowledge_time=query_knowledge_time,
            query_clock_domain=query_clock_domain,
            evidence_seals=evidence_seals,
            policy=policy,
            branch_costs=branch_costs,
            extra_mutations=extra_mutations,
            journal_db=journal_db,
        )

    def evaluate_handover_approval(
        self,
        envelope: OrgInvestigationHandoverEnvelope | Mapping[str, Any],
        attestation: OrgHandoverApprovalAttestationSpec | Mapping[str, Any],
        evidence_nodes: Sequence[OrgEvidenceLineageNodeSpec],
        *,
        evidence_seals: Sequence[OrgEvidenceBitemporalSealSpec] = (),
        observations: Sequence[OrgDiscriminatorObservationSpec] = (),
        evidence_reseals: Sequence[OrgEvidenceResealSpec] = (),
        adjudications: Sequence[OrgConflictAdjudicationSpec] = (),
        query_valid_time: int = 0,
        query_knowledge_time: int = 0,
        query_clock_domain: str = "org.bitemporal.epoch-sec.v1",
        extra_mutations: Sequence[OrgBitemporalMutation] = (),
        live_unresolved_conflict: bool = False,
        journal_db: str | Path | None = None,
    ) -> OrgExternalHandoffVerdict:
        """Read-only SQLite WAL 8-guard external signed-attestation / Cedar approval gate (Slice 84)."""
        return self._driver.handle.evaluate_handover_approval(
            self._driver.entry_rel_path,
            envelope,
            attestation,
            evidence_nodes,
            evidence_seals=evidence_seals,
            observations=observations,
            evidence_reseals=evidence_reseals,
            adjudications=adjudications,
            query_valid_time=query_valid_time,
            query_knowledge_time=query_knowledge_time,
            query_clock_domain=query_clock_domain,
            extra_mutations=extra_mutations,
            live_unresolved_conflict=live_unresolved_conflict,
            journal_db=journal_db,
        )

    def redeem_handoff_receipt(
        self,
        verdict: OrgExternalHandoffVerdict | Mapping[str, Any],
        receipt: OrgExternalExecutionReceiptSpec | Mapping[str, Any],
        *,
        approval_time: int = 0,
        expires_at: int | None = None,
        sealed_clock_domain: str = "",
        journal_db: str | Path | None = None,
    ) -> OrgTicketRedemptionResult:
        """One-shot idempotent handoff ticket redemption against durable SQLite WAL (Slices 85 & 86)."""
        return self._driver.handle.redeem_handoff_receipt(
            self._driver.entry_rel_path,
            verdict,
            receipt,
            approval_time=approval_time,
            expires_at=expires_at,
            sealed_clock_domain=sealed_clock_domain,
            journal_db=journal_db,
        )

    def revoke_handoff_ticket(
        self,
        verdict: OrgExternalHandoffVerdict | Mapping[str, Any],
        revocation: OrgTicketRevocationSpec | Mapping[str, Any],
        *,
        approval_time: int = 0,
        sealed_clock_domain: str = "",
        journal_db: str | Path | None = None,
    ) -> OrgTicketRevocationResult:
        """Append-only signed-attestation handoff ticket revocation against SQLite WAL (Slice 86)."""
        return self._driver.handle.revoke_handoff_ticket(
            self._driver.entry_rel_path,
            verdict,
            revocation,
            approval_time=approval_time,
            sealed_clock_domain=sealed_clock_domain,
            journal_db=journal_db,
        )

    def export_audit_archive(
        self,
        verdict: OrgExternalHandoffVerdict | Mapping[str, Any],
        evidence_nodes: Sequence[OrgEvidenceLineageNodeSpec],
        hypotheses: Sequence[OrgCompetingHypothesisSpec],
        branches: Sequence[OrgHypothesisBranchSpec],
        *,
        envelope_digest: str = "",
        approval_time: int = 0,
        expires_at: int = 0,
        verification_time: int = 0,
        audit_time: int | None = None,
        evidence_seals: Sequence[OrgEvidenceBitemporalSealSpec] = (),
        observations: Sequence[OrgDiscriminatorObservationSpec] = (),
        evidence_reseals: Sequence[OrgEvidenceResealSpec] = (),
        adjudications: Sequence[OrgConflictAdjudicationSpec] = (),
        query_valid_time: int | None = None,
        query_knowledge_time: int | None = None,
        query_clock_domain: str = "org.bitemporal.epoch-sec.v1",
        extra_mutations: Sequence[OrgBitemporalMutation] = (),
        unresolved_post_execution_conflict: bool = False,
        policy: OrgHypothesisMatrixPolicySpec | None = None,
        journal_db: str | Path | None = None,
    ) -> OrgInvestigationAuditArchiveBundle:
        """Read-only immutable cross-session investigation audit archive closure (Slice 86)."""
        return self._driver.handle.export_audit_archive(
            self._driver.entry_rel_path,
            verdict,
            evidence_nodes,
            hypotheses,
            branches,
            envelope_digest=envelope_digest,
            approval_time=approval_time,
            expires_at=expires_at,
            verification_time=verification_time,
            audit_time=audit_time,
            evidence_seals=evidence_seals,
            observations=observations,
            evidence_reseals=evidence_reseals,
            adjudications=adjudications,
            query_valid_time=query_valid_time,
            query_knowledge_time=query_knowledge_time,
            query_clock_domain=query_clock_domain,
            extra_mutations=extra_mutations,
            unresolved_post_execution_conflict=unresolved_post_execution_conflict,
            policy=policy,
            journal_db=journal_db,
        )

    def verify_audit_archive(
        self,
        verdict: OrgExternalHandoffVerdict | Mapping[str, Any],
        claimed_archive: OrgInvestigationAuditArchiveBundle | Mapping[str, Any],
        evidence_nodes: Sequence[OrgEvidenceLineageNodeSpec],
        hypotheses: Sequence[OrgCompetingHypothesisSpec],
        branches: Sequence[OrgHypothesisBranchSpec],
        *,
        envelope_digest: str = "",
        approval_time: int = 0,
        expires_at: int = 0,
        verification_time: int = 0,
        audit_time: int | None = None,
        evidence_seals: Sequence[OrgEvidenceBitemporalSealSpec] = (),
        observations: Sequence[OrgDiscriminatorObservationSpec] = (),
        evidence_reseals: Sequence[OrgEvidenceResealSpec] = (),
        adjudications: Sequence[OrgConflictAdjudicationSpec] = (),
        query_valid_time: int | None = None,
        query_knowledge_time: int | None = None,
        query_clock_domain: str = "org.bitemporal.epoch-sec.v1",
        extra_mutations: Sequence[OrgBitemporalMutation] = (),
        unresolved_post_execution_conflict: bool = False,
        policy: OrgHypothesisMatrixPolicySpec | None = None,
        journal_db: str | Path | None = None,
    ) -> OrgAuditArchiveVerificationReport:
        """Read-only offline cold-replay audit archive integrity verifier (Slice 87)."""
        return self._driver.handle.verify_audit_archive(
            self._driver.entry_rel_path,
            verdict,
            claimed_archive,
            evidence_nodes,
            hypotheses,
            branches,
            envelope_digest=envelope_digest,
            approval_time=approval_time,
            expires_at=expires_at,
            verification_time=verification_time,
            audit_time=audit_time,
            evidence_seals=evidence_seals,
            observations=observations,
            evidence_reseals=evidence_reseals,
            adjudications=adjudications,
            query_valid_time=query_valid_time,
            query_knowledge_time=query_knowledge_time,
            query_clock_domain=query_clock_domain,
            extra_mutations=extra_mutations,
            unresolved_post_execution_conflict=unresolved_post_execution_conflict,
            policy=policy,
            journal_db=journal_db,
        )

    def diff_audit_archives(
        self,
        before_archive: OrgInvestigationAuditArchiveBundle | Mapping[str, Any],
        after_archive: OrgInvestigationAuditArchiveBundle | Mapping[str, Any],
    ) -> OrgAuditArchiveCustodyDiff:
        """Pure offline cross-session multi-archive custody diff (Slice 87)."""
        return self._driver.handle.diff_audit_archives(before_archive, after_archive)

    def seal_audit_archive(
        self,
        seal_id: str,
        verdict: OrgExternalHandoffVerdict | Mapping[str, Any],
        evidence_nodes: Sequence[OrgEvidenceLineageNodeSpec],
        hypotheses: Sequence[OrgCompetingHypothesisSpec],
        branches: Sequence[OrgHypothesisBranchSpec],
        *,
        prev_seal_digest: str | None = None,
        sealed_at: int = 0,
        claimed_archive: OrgInvestigationAuditArchiveBundle | Mapping[str, Any] | None = None,
        envelope_digest: str = "",
        approval_time: int = 0,
        expires_at: int = 0,
        verification_time: int = 0,
        audit_time: int | None = None,
        evidence_seals: Sequence[OrgEvidenceBitemporalSealSpec] = (),
        observations: Sequence[OrgDiscriminatorObservationSpec] = (),
        evidence_reseals: Sequence[OrgEvidenceResealSpec] = (),
        adjudications: Sequence[OrgConflictAdjudicationSpec] = (),
        query_valid_time: int | None = None,
        query_knowledge_time: int | None = None,
        query_clock_domain: str = "org.bitemporal.epoch-sec.v1",
        extra_mutations: Sequence[OrgBitemporalMutation] = (),
        unresolved_post_execution_conflict: bool = False,
        policy: OrgHypothesisMatrixPolicySpec | None = None,
        journal_db: str | Path | None = None,
    ) -> OrgAuditSealAppendResult:
        """Append a verified audit archive surface to the chained WAL seal ledger (Slice 88)."""
        return self._driver.handle.seal_audit_archive(
            self._driver.entry_rel_path,
            seal_id,
            verdict,
            evidence_nodes,
            hypotheses,
            branches,
            prev_seal_digest=prev_seal_digest,
            sealed_at=sealed_at,
            claimed_archive=claimed_archive,
            envelope_digest=envelope_digest,
            approval_time=approval_time,
            expires_at=expires_at,
            verification_time=verification_time,
            audit_time=audit_time,
            evidence_seals=evidence_seals,
            observations=observations,
            evidence_reseals=evidence_reseals,
            adjudications=adjudications,
            query_valid_time=query_valid_time,
            query_knowledge_time=query_knowledge_time,
            query_clock_domain=query_clock_domain,
            extra_mutations=extra_mutations,
            unresolved_post_execution_conflict=unresolved_post_execution_conflict,
            policy=policy,
            journal_db=journal_db,
        )

    def record_auditor_attestation(
        self,
        attestation: OrgIndependentAuditorAttestationSpec | Mapping[str, Any],
        *,
        target_clock_domain: str = "org.bitemporal.epoch-sec.v1",
        journal_db: str | Path | None = None,
    ) -> OrgAuditorAttestationRecordResult:
        """Record an independent signed-attestation auditor verification in WAL (Slice 88)."""
        return self._driver.handle.record_auditor_attestation(
            self._driver.entry_rel_path,
            attestation,
            target_clock_domain=target_clock_domain,
            journal_db=journal_db,
        )

    def evaluate_auditor_quorum(
        self,
        *,
        seal_digest: str = "",
        required_quorum: int = 2,
        target_clock_domain: str = "org.bitemporal.epoch-sec.v1",
        extra_attestations: Sequence[OrgIndependentAuditorAttestationSpec | Mapping[str, Any]] = (),
        journal_db: str | Path | None = None,
    ) -> OrgAuditorQuorumVerdict:
        """Read-only evaluation of multi-auditor independent attestation quorum (Slice 88)."""
        return self._driver.handle.evaluate_auditor_quorum(
            self._driver.entry_rel_path,
            seal_digest=seal_digest,
            required_quorum=required_quorum,
            target_clock_domain=target_clock_domain,
            extra_attestations=extra_attestations,
            journal_db=journal_db,
        )

    def export_audit_certificate(
        self,
        certificate_id: str,
        workspace_id: str,
        *,
        target_seal_digest: str = "",
        target_clock_domain: str = "org.bitemporal.epoch-sec.v1",
        required_quorum: int = 2,
        exported_at: int = 0,
        extra_attestations: Sequence[OrgIndependentAuditorAttestationSpec | Mapping[str, Any]] = (),
        journal_db: str | Path | None = None,
    ) -> OrgAuditQuorumCertificate:
        """Read-only WAL export of a portable audit quorum certificate bundle (Slice 89)."""
        return self._driver.handle.export_audit_certificate(
            self._driver.entry_rel_path,
            certificate_id,
            workspace_id,
            target_seal_digest=target_seal_digest,
            target_clock_domain=target_clock_domain,
            required_quorum=required_quorum,
            exported_at=exported_at,
            extra_attestations=extra_attestations,
            journal_db=journal_db,
        )

    def verify_audit_certificate(
        self,
        certificate: OrgAuditQuorumCertificate | Mapping[str, Any],
    ) -> OrgAuditCertificateVerificationReport:
        """100% zero-WAL offline verification of a portable audit quorum certificate (Slice 89)."""
        return self._driver.handle.verify_audit_certificate(certificate)

    def evaluate_federated_audit_portfolio(
        self,
        certificates: Sequence[OrgAuditQuorumCertificate | Mapping[str, Any]],
        *,
        expected_clock_domain: str = "org.bitemporal.epoch-sec.v1",
    ) -> OrgFederatedAuditPortfolioReport:
        """100% zero-WAL offline federated multi-workspace audit certificate verifier (Slice 89)."""
        return self._driver.handle.evaluate_federated_audit_portfolio(
            certificates,
            expected_clock_domain=expected_clock_domain,
        )

    def verify_audit_certificate_crl(
        self,
        revocation_policy: OrgAuditRevocationPolicySpec | Mapping[str, Any],
        certificate: OrgAuditQuorumCertificate | Mapping[str, Any],
    ) -> OrgRevocationAwareCertificateReport:
        """100% zero-WAL offline CRL + key-epoch verification of one certificate (Slice 90)."""
        return self._driver.handle.verify_audit_certificate_crl(
            revocation_policy, certificate
        )

    def evaluate_federated_portfolio_crl(
        self,
        revocation_policy: OrgAuditRevocationPolicySpec | Mapping[str, Any],
        certificates: Sequence[OrgAuditQuorumCertificate | Mapping[str, Any]],
        *,
        expected_clock_domain: str = "org.bitemporal.epoch-sec.v1",
    ) -> OrgRevocationAwareFederatedPortfolioReport:
        """100% zero-WAL offline CRL-aware federated multi-workspace verifier (Slice 90)."""
        return self._driver.handle.evaluate_federated_portfolio_crl(
            revocation_policy,
            certificates,
            expected_clock_domain=expected_clock_domain,
        )

    def append_crl_snapshot(
        self,
        snapshot_id: str,
        published_at: int,
        policy: OrgAuditRevocationPolicySpec | Mapping[str, Any],
        *,
        prev_chain: Sequence[OrgCrlSnapshotEntrySpec | Mapping[str, Any]] = (),
    ) -> OrgCrlSnapshotChainAppendResult:
        """100% zero-WAL canonical hash-chained CRL snapshot appender (Slice 91)."""
        return self._driver.handle.append_crl_snapshot(
            snapshot_id, published_at, policy, prev_chain=prev_chain
        )

    def verify_audit_certificate_crl_chain(
        self,
        freshness_policy: OrgCrlFreshnessPolicySpec | Mapping[str, Any],
        crl_snapshot_chain: Sequence[OrgCrlSnapshotEntrySpec | Mapping[str, Any]],
        issuer_attestations: Sequence[OrgCrlIssuerAttestationSpec | Mapping[str, Any]],
        certificate: OrgAuditQuorumCertificate | Mapping[str, Any],
    ) -> OrgFreshnessVerifiedCertificateReport:
        """100% zero-WAL offline CRL snapshot chain + freshness-fenced certificate verifier (Slice 91)."""
        return self._driver.handle.verify_audit_certificate_crl_chain(
            freshness_policy, crl_snapshot_chain, issuer_attestations, certificate
        )

    def evaluate_federated_portfolio_crl_chain(
        self,
        freshness_policy: OrgCrlFreshnessPolicySpec | Mapping[str, Any],
        crl_snapshot_chain: Sequence[OrgCrlSnapshotEntrySpec | Mapping[str, Any]],
        issuer_attestations: Sequence[OrgCrlIssuerAttestationSpec | Mapping[str, Any]],
        certificates: Sequence[OrgAuditQuorumCertificate | Mapping[str, Any]],
    ) -> OrgFreshnessVerifiedFederatedPortfolioReport:
        """100% zero-WAL offline CRL snapshot chain + freshness-fenced federated portfolio verifier (Slice 91)."""
        return self._driver.handle.evaluate_federated_portfolio_crl_chain(
            freshness_policy, crl_snapshot_chain, issuer_attestations, certificates
        )

    def compact_crl_chain(
        self,
        checkpoint_id: str,
        crl_snapshot_chain: Sequence[OrgCrlSnapshotEntrySpec | Mapping[str, Any]],
        *,
        anchor_seq_index: int | None = None,
    ) -> OrgCompactedCrlWindowBundleResult:
        """100% zero-WAL canonical CRL chain compaction into checkpoint + suffix window (Slice 92)."""
        return self._driver.handle.compact_crl_chain(
            checkpoint_id, crl_snapshot_chain, anchor_seq_index=anchor_seq_index
        )

    def verify_audit_certificate_compacted_crl(
        self,
        compaction_policy: OrgCrlCompactionPolicySpec | Mapping[str, Any],
        checkpoint: OrgCrlCheckpointAnchorSpec | Mapping[str, Any],
        checkpoint_attestations: Sequence[OrgCrlIssuerAttestationSpec | Mapping[str, Any]],
        suffix_chain: Sequence[OrgCrlSnapshotEntrySpec | Mapping[str, Any]],
        head_issuer_attestations: Sequence[OrgCrlIssuerAttestationSpec | Mapping[str, Any]],
        certificate: OrgAuditQuorumCertificate | Mapping[str, Any],
    ) -> OrgCompactedCrlCertificateReport:
        """100% zero-WAL offline checkpoint-anchored bounded-window certificate verifier (Slice 92)."""
        return self._driver.handle.verify_audit_certificate_compacted_crl(
            compaction_policy,
            checkpoint,
            checkpoint_attestations,
            suffix_chain,
            head_issuer_attestations,
            certificate,
        )

    def evaluate_federated_portfolio_compacted_crl(
        self,
        compaction_policy: OrgCrlCompactionPolicySpec | Mapping[str, Any],
        checkpoint: OrgCrlCheckpointAnchorSpec | Mapping[str, Any],
        checkpoint_attestations: Sequence[OrgCrlIssuerAttestationSpec | Mapping[str, Any]],
        suffix_chain: Sequence[OrgCrlSnapshotEntrySpec | Mapping[str, Any]],
        head_issuer_attestations: Sequence[OrgCrlIssuerAttestationSpec | Mapping[str, Any]],
        certificates: Sequence[OrgAuditQuorumCertificate | Mapping[str, Any]],
    ) -> OrgCompactedCrlFederatedPortfolioReport:
        """100% zero-WAL offline checkpoint-anchored bounded-window federated portfolio verifier (Slice 92)."""
        return self._driver.handle.evaluate_federated_portfolio_compacted_crl(
            compaction_policy,
            checkpoint,
            checkpoint_attestations,
            suffix_chain,
            head_issuer_attestations,
            certificates,
        )

    def create_crl_relay_link(
        self,
        link_id: str,
        prev_checkpoint: OrgCrlCheckpointAnchorSpec | Mapping[str, Any],
        next_checkpoint: OrgCrlCheckpointAnchorSpec | Mapping[str, Any],
        relay_attestations: Sequence[OrgCrlIssuerAttestationSpec | Mapping[str, Any]],
    ) -> OrgCrlRelayLinkResult:
        """100% zero-WAL canonical checkpoint relay link creation (Slice 93)."""
        return self._driver.handle.create_crl_relay_link(
            link_id, prev_checkpoint, next_checkpoint, relay_attestations
        )

    def verify_audit_certificate_checkpoint_relay(
        self,
        relay_policy: OrgCrlRelayPolicySpec | Mapping[str, Any],
        issuer_key_epochs: Sequence[OrgCrlIssuerKeyEpochSpec | Mapping[str, Any]],
        trust_anchor_checkpoint: OrgCrlCheckpointAnchorSpec | Mapping[str, Any],
        trust_anchor_attestations: Sequence[OrgCrlIssuerAttestationSpec | Mapping[str, Any]],
        relay_links: Sequence[
            OrgCrlCheckpointRelayLinkSpec | OrgCrlRelayLinkResult | Mapping[str, Any]
        ],
        suffix_chain: Sequence[OrgCrlSnapshotEntrySpec | Mapping[str, Any]],
        head_issuer_attestations: Sequence[OrgCrlIssuerAttestationSpec | Mapping[str, Any]],
        certificate: OrgAuditQuorumCertificate | Mapping[str, Any],
    ) -> OrgRelayCrlCertificateReport:
        """100% zero-WAL offline chained-checkpoint-relay & key-epoch certificate verifier (Slice 93)."""
        return self._driver.handle.verify_audit_certificate_checkpoint_relay(
            relay_policy,
            issuer_key_epochs,
            trust_anchor_checkpoint,
            trust_anchor_attestations,
            relay_links,
            suffix_chain,
            head_issuer_attestations,
            certificate,
        )

    def evaluate_federated_portfolio_checkpoint_relay(
        self,
        relay_policy: OrgCrlRelayPolicySpec | Mapping[str, Any],
        issuer_key_epochs: Sequence[OrgCrlIssuerKeyEpochSpec | Mapping[str, Any]],
        trust_anchor_checkpoint: OrgCrlCheckpointAnchorSpec | Mapping[str, Any],
        trust_anchor_attestations: Sequence[OrgCrlIssuerAttestationSpec | Mapping[str, Any]],
        relay_links: Sequence[
            OrgCrlCheckpointRelayLinkSpec | OrgCrlRelayLinkResult | Mapping[str, Any]
        ],
        suffix_chain: Sequence[OrgCrlSnapshotEntrySpec | Mapping[str, Any]],
        head_issuer_attestations: Sequence[OrgCrlIssuerAttestationSpec | Mapping[str, Any]],
        certificates: Sequence[OrgAuditQuorumCertificate | Mapping[str, Any]],
    ) -> OrgRelayCrlFederatedPortfolioReport:
        """100% zero-WAL offline chained-checkpoint-relay & key-epoch federated portfolio verifier (Slice 93)."""
        return self._driver.handle.evaluate_federated_portfolio_checkpoint_relay(
            relay_policy,
            issuer_key_epochs,
            trust_anchor_checkpoint,
            trust_anchor_attestations,
            relay_links,
            suffix_chain,
            head_issuer_attestations,
            certificates,
        )

    def verify_post_execution(
        self,
        envelope_digest: str,
        evidence_nodes: Sequence[OrgEvidenceLineageNodeSpec],
        hypotheses: Sequence[OrgCompetingHypothesisSpec],
        branches: Sequence[OrgHypothesisBranchSpec],
        *,
        ticket_digest: str = "",
        evidence_seals: Sequence[OrgEvidenceBitemporalSealSpec] = (),
        observations: Sequence[OrgDiscriminatorObservationSpec] = (),
        evidence_reseals: Sequence[OrgEvidenceResealSpec] = (),
        adjudications: Sequence[OrgConflictAdjudicationSpec] = (),
        verification_time: int = 0,
        query_valid_time: int | None = None,
        query_knowledge_time: int | None = None,
        query_clock_domain: str = "org.bitemporal.epoch-sec.v1",
        extra_mutations: Sequence[OrgBitemporalMutation] = (),
        unresolved_post_execution_conflict: bool = False,
        policy: OrgHypothesisMatrixPolicySpec | None = None,
        journal_db: str | Path | None = None,
    ) -> OrgPostExecutionVerificationClosure:
        """Read-only post-execution non-collapsing bitemporal verification closure (Slice 85)."""
        return self._driver.handle.verify_post_execution(
            self._driver.entry_rel_path,
            envelope_digest,
            evidence_nodes,
            hypotheses,
            branches,
            ticket_digest=ticket_digest,
            evidence_seals=evidence_seals,
            observations=observations,
            evidence_reseals=evidence_reseals,
            adjudications=adjudications,
            verification_time=verification_time,
            query_valid_time=query_valid_time,
            query_knowledge_time=query_knowledge_time,
            query_clock_domain=query_clock_domain,
            extra_mutations=extra_mutations,
            unresolved_post_execution_conflict=unresolved_post_execution_conflict,
            policy=policy,
            journal_db=journal_db,
        )
