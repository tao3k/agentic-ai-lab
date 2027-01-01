# SPDX-FileCopyrightText: 2026 tao3k team and Contributors
# SPDX-License-Identifier: Apache-2.0 AND LGPL-2.1-or-later

"""Stage 8 Cross-Language End-to-End Tests for `OrgWorkspaceClient` (Python -> Scheme -> WAL)."""

from __future__ import annotations

import shutil
import time
from pathlib import Path

import pytest

from agentic_ai_lab_runtime.graph_engine import (
    GraphEngineError,
    OrgBitemporalMutation,
    OrgBoundWorkspaceHandle,
    OrgCacheStats,
    OrgCompetingHypothesisSpec,
    OrgConflictAdjudicationSpec,
    OrgDiscriminatorObservationSpec,
    OrgEditOpSpec,
    OrgEvidenceBitemporalSealSpec,
    OrgEvidenceChainEntrySpec,
    OrgEvidenceFrontierPolicySpec,
    OrgEvidenceLineageNodeSpec,
    OrgEvidenceSpec,
    OrgEvidenceSubjectStateSpec,
    OrgExternalExecutionReceiptSpec,
    OrgFleetProposalSpec,
    OrgHandoverApprovalAttestationSpec,
    OrgHypothesisBranchSpec,
    OrgHypothesisMatrixPolicySpec,
    OrgJournalProjectedHypothesisResult,
    OrgReadDiscriminatorCandidate,
    OrgTicketRevocationSpec,
    OrgWorkspaceClient,
    validate_host_wire_response,
    validate_rpc_frame,
)

REPO_ROOT = Path(__file__).resolve().parents[4]
TEMPLATES_ROOT = (
    REPO_ROOT
    / "modules"
    / "ai-agentic-context"
    / "org-contract"
    / "templates"
    / "governance-rules"
)

INDEPENDENT_NOTE_ORG = (
    ":PROPERTIES:\n"
    ":ID: py-independent-root\n"
    ":CONTRACT_ID: context.governance.rules.v1\n"
    ":CONTRACT_REVISION: 1\n"
    ":PROJECT_ID: agentic-ai-lab\n"
    ":END:\n"
    "#+title: Independent Python Work Note\n\n"
    "* TODO Local Independent Gate\n"
    ":PROPERTIES:\n"
    ":ID: gate-py-independent\n"
    ":OBLIGATION_KIND: gate\n"
    ":REQUIRED_EVIDENCE: ev:py-local\n"
    ":MIN_TRUST_ROLE: observed-fact\n"
    ":DISCLOSURE_FLOOR: 2\n"
    ":END:\n"
    "Does not import phased-engineering-governance.org.\n"
)


def _engineering_evidence() -> list[OrgEvidenceSpec]:
    ids = (
        "ev:root-audit-receipt",
        "ev:arch-leverage-review",
        "ev:adversarial-negative-controls",
        "ev:anti-defensive-audit",
        "ev:zero-hardcode-check",
        "ev:native-typed-gerbil-check",
        "ev:no-reinvented-lib-check",
        "ev:lean-axiom-audit-ok",
        "ev:scheme-regression-ok",
        "ev:stage-arch-design-ok",
        "ev:stage-impl-verified",
    )
    return [
        OrgEvidenceSpec(evidence_id=eid, payload=f"verified:{eid}", origin_tier="observed-fact")
        for eid in ids
    ]


def _seed_workspace(tmp_path: Path) -> Path:
    ws = tmp_path / "workspace"
    (ws / "contracts").mkdir(parents=True)
    (ws / "work").mkdir(parents=True)
    for rel in (
        "contracts/engineering-delivery-contract.org",
        "phased-engineering-governance.org",
        "work/phased-stage-delivery.org",
        "work/phased-stage-delivery.layer.json",
    ):
        shutil.copy2(TEMPLATES_ROOT / rel, ws / rel)
    (ws / "work" / "independent-note.org").write_text(INDEPENDENT_NOTE_ORG, encoding="utf-8")
    return ws


def test_slice67_wire_client_fail_closed_guards() -> None:
    # Unknown trust role & unknown edit op rejected Fail-Closed at construction!
    with pytest.raises(GraphEngineError, match="unknown-trust-role"):
        OrgEvidenceSpec(evidence_id="ev:1", payload="x", origin_tier="superuser")  # type: ignore[arg-type]

    with pytest.raises(GraphEngineError, match="unknown-org-edit-op"):
        OrgEditOpSpec(op="raw-eval", payload={})

    # Tampered wire response claiming action_authorized=True MUST be blocked unconditionally!
    with pytest.raises(GraphEngineError, match="wire-authority-escalation-blocked"):
        validate_host_wire_response(0, {"ok": True, "action_authorized": True})

    with pytest.raises(GraphEngineError, match="wire-authority-escalation-blocked"):
        validate_host_wire_response(0, {"ok": True, "action-authorized?": True})

    # Inconsistent (exit_code, ok) pairs rejected Fail-Closed!
    with pytest.raises(GraphEngineError, match="wire-exit-code-inconsistent"):
        validate_host_wire_response(0, {"ok": False, "action_authorized": False})

    with pytest.raises(GraphEngineError, match="wire-exit-code-inconsistent"):
        validate_host_wire_response(2, {"ok": True, "action_authorized": False})

    assert validate_host_wire_response(0, {"ok": True, "action_authorized": False}) is True
    assert validate_host_wire_response(2, {"ok": False, "action_authorized": False}) is False


def test_python_client_inspect_and_escape_fail_closed() -> None:
    client = OrgWorkspaceClient(repo_root=REPO_ROOT)
    snap = client.inspect(
        TEMPLATES_ROOT,
        "work/phased-stage-delivery.org",
        signals=("phased-delivery", "formal-verification"),
        focus_property_ids=("gate-stage-architecture",),
    )
    assert snap.entry_path == "work/phased-stage-delivery.org"
    assert snap.action_authorized is False
    assert snap.governance_healthy is True
    assert len(snap.ordered_paths) == 3
    assert len(snap.unsatisfied_obligation_ids) == 8
    assert "phased-architecture-gate" in snap.triggered_facets

    with pytest.raises(GraphEngineError, match="org-context-inspect-rejected"):
        client.inspect(TEMPLATES_ROOT, "../escape.org")


def test_python_client_full_lifecycle_wal_mutations_and_recovery(tmp_path: Path) -> None:
    ws = _seed_workspace(tmp_path)
    db = tmp_path / "py-s8-journal.sqlite"
    entry = "work/phased-stage-delivery.org"
    entry_file = ws / entry
    client = OrgWorkspaceClient(repo_root=REPO_ROOT)

    # 1. project_and_commit with engineering observed-fact evidence
    eng_ev = _engineering_evidence()
    proj1 = client.project_and_commit(
        ws, entry, db, evidence=eng_ev, proposer_role="observed-fact", cut=1
    )
    assert proj1.ok is True
    assert proj1.changed is True
    assert proj1.exit_code == 0
    assert proj1.action_authorized is False
    assert len(proj1.discharged_obligation_ids) == 6
    assert "gate-stage-ship-approval" in proj1.unsatisfied_obligation_ids

    disk1 = entry_file.read_text(encoding="utf-8")
    assert "* DONE Stage Architecture & Leverage Approval" in disk1
    assert "* TODO Stage Ship & GitHub Push Approval" in disk1

    # Idempotent second pass is a 0-change noop!
    proj2 = client.project_and_commit(
        ws, entry, db, evidence=eng_ev, proposer_role="observed-fact", cut=1
    )
    assert proj2.ok is True
    assert proj2.changed is False
    assert proj2.reason == "org-workspace-writeback-noop"

    # 2. Slice 63 premature DONE on human gate via apply_edits -> Fail-Closed exit 2, disk untouched!
    bad_done = client.apply_edits(
        ws,
        entry,
        db,
        [OrgEditOpSpec.set_todo("gate-stage-ship-approval", "DONE")],
        evidence=eng_ev,
        proposer_role="observed-fact",
    )
    assert bad_done.ok is False
    assert bad_done.exit_code == 2
    assert bad_done.reason == "premature-done-transition-blocked"
    assert entry_file.read_text(encoding="utf-8") == disk1

    # 3. Durable claim -> foreign claim blocked -> legitimate custody handover!
    claim_ok = client.claim(
        ws, entry, db, node_id="gate-stage-architecture", actor_id="agent/py-a", now=100, ttl=300
    )
    assert claim_ok.ok is True
    assert claim_ok.exit_code == 0

    claim_bad = client.claim(
        ws, entry, db, node_id="gate-stage-architecture", actor_id="agent/py-b", now=110, ttl=300
    )
    assert claim_bad.ok is False
    assert claim_bad.exit_code == 2
    assert claim_bad.reason == "anchor-lease-conflict"

    handover_ok = client.handover(
        ws,
        entry,
        db,
        node_id="gate-stage-architecture",
        from_actor_id="agent/py-a",
        next_actor_id="agent/py-b",
        custody_oid="custody:py-s8",
        now=120,
        ttl=300,
    )
    assert handover_ok.ok is True
    assert ":OWNER_ACTOR: agent/py-b" in entry_file.read_text(encoding="utf-8")
    assert ":CUSTODY_OID: custody:py-s8" in entry_file.read_text(encoding="utf-8")

    # 4. Concurrent multi-worktree fleet_rebase: disjoint merge succeeds; overlap rejects all-or-nothing!
    snap_before = client.inspect(ws, entry)
    fleet_ok = client.fleet_rebase(
        ws,
        entry,
        db,
        [
            OrgFleetProposalSpec(
                actor_id="agent/py-b",
                task_id="t-py-a",
                worktree="wt/py-b",
                base_doc_digest=snap_before.entry_doc_digest,
                base_layer_digest=snap_before.layer_digest,
                edit_ops=(
                    OrgEditOpSpec.upsert_properties("gate-stage-architecture", {"PY_A": "v1"}),
                ),
            ),
            OrgFleetProposalSpec(
                actor_id="agent/py-c",
                task_id="t-py-b",
                worktree="wt/py-c",
                base_doc_digest=snap_before.entry_doc_digest,
                base_layer_digest=snap_before.layer_digest,
                edit_ops=(
                    OrgEditOpSpec.upsert_properties("gate-stage-implementation", {"PY_B": "v2"}),
                ),
            ),
        ],
        now=130,
    )
    assert fleet_ok.ok is True
    assert fleet_ok.exit_code == 0
    assert len(fleet_ok.applied_actor_ids) == 2
    disk_fleet = entry_file.read_text(encoding="utf-8")
    assert ":PY_A: v1" in disk_fleet
    assert ":PY_B: v2" in disk_fleet

    snap_after = client.inspect(ws, entry)
    fleet_conflict = client.fleet_rebase(
        ws,
        entry,
        db,
        [
            OrgFleetProposalSpec(
                actor_id="agent/py-c",
                task_id="t-c1",
                worktree="wt/c1",
                base_doc_digest=snap_after.entry_doc_digest,
                base_layer_digest=snap_after.layer_digest,
                edit_ops=(
                    OrgEditOpSpec.upsert_properties("gate-stage-implementation", {"X": "1"}),
                ),
            ),
            OrgFleetProposalSpec(
                actor_id="agent/py-d",
                task_id="t-c2",
                worktree="wt/c2",
                base_doc_digest=snap_after.entry_doc_digest,
                base_layer_digest=snap_after.layer_digest,
                edit_ops=(
                    OrgEditOpSpec.upsert_properties("gate-stage-implementation", {"X": "2"}),
                ),
            ),
        ],
        now=140,
    )
    assert fleet_conflict.ok is False
    assert fleet_conflict.exit_code == 2
    assert len(fleet_conflict.conflicts) > 0
    assert entry_file.read_text(encoding="utf-8") == disk_fleet

    # 5. Upstream invalidation sweep & steady-state WAL cold recovery
    sweep = client.sweep_upstream_invalidation(
        ws,
        entry_paths=(entry, "work/independent-note.org"),
        updated_paths=("phased-engineering-governance.org",),
    )
    assert sweep.ok is True
    assert sweep.invalidated_entries == (entry,)
    assert sweep.unaffected_entries == ("work/independent-note.org",)

    rec_ok, rec_snap, _ = client.recover(ws, entry, db)
    assert rec_ok is True
    assert rec_snap is not None
    assert rec_snap.entry_path == entry
    assert rec_snap.action_authorized is False


def test_slice68_rpc_frame_validation_guards() -> None:
    # Request-ID mismatch rejected Fail-Closed!
    with pytest.raises(GraphEngineError, match="rpc-request-id-mismatch"):
        validate_rpc_frame(
            "req-7",
            {
                "schema": "agentic-ai-lab.graph-engine.org-host-rpc-response.v1",
                "id": "req-8",
                "exit_code": 0,
                "ok": True,
                "action_authorized": False,
                "result": {"ok": True},
            },
        )

    # Outer or inner action_authorized=True rejected unconditionally!
    with pytest.raises(GraphEngineError, match="wire-authority-escalation-blocked"):
        validate_rpc_frame(
            "req-7",
            {
                "schema": "agentic-ai-lab.graph-engine.org-host-rpc-response.v1",
                "id": "req-7",
                "exit_code": 0,
                "ok": True,
                "action_authorized": True,
                "result": {"ok": True},
            },
        )

    with pytest.raises(GraphEngineError, match="wire-authority-escalation-blocked"):
        validate_rpc_frame(
            "req-7",
            {
                "schema": "agentic-ai-lab.graph-engine.org-host-rpc-response.v1",
                "id": "req-7",
                "exit_code": 0,
                "ok": True,
                "action_authorized": False,
                "result": {"ok": True, "action-authorized?": True},
            },
        )

    ec, res = validate_rpc_frame(
        "req-7",
        {
            "schema": "agentic-ai-lab.graph-engine.org-host-rpc-response.v1",
            "id": "req-7",
            "exit_code": 0,
            "ok": True,
            "action_authorized": False,
            "result": {"ok": True, "ready": True, "action_authorized": False},
        },
    )
    assert ec == 0
    assert res["ready"] is True


def test_python_persistent_serve_stdio_lifecycle_fault_isolation_and_warm_speed(
    tmp_path: Path,
) -> None:
    ws = _seed_workspace(tmp_path)
    db = tmp_path / "py-s9-warm-journal.sqlite"
    entry = "work/phased-stage-delivery.org"
    entry_file = ws / entry
    eng_ev = _engineering_evidence()

    t0 = time.monotonic()
    with OrgWorkspaceClient(repo_root=REPO_ROOT) as client:
        assert client.is_persistent_open is True
        assert client.ping() is True

        # 1. Fault isolation: malformed JSON line fails closed without crashing the warm host!
        bad_frame = client.send_raw_rpc_line("{malformed-jsonl-frame")
        assert bad_frame["exit_code"] == 2
        assert bad_frame["ok"] is False
        assert bad_frame["action_authorized"] is False
        assert client.is_persistent_open is True

        # 2. inspect + path-escape negative control over the SAME warm session
        snap0 = client.inspect(
            ws, entry, signals=("phased-delivery", "formal-verification")
        )
        assert snap0.entry_path == entry
        assert len(snap0.ordered_paths) == 3
        assert len(snap0.unsatisfied_obligation_ids) == 8

        with pytest.raises(GraphEngineError, match="org-context-inspect-rejected"):
            client.inspect(ws, "../escape.org")
        assert client.is_persistent_open is True

        # 3. project_and_commit + idempotent noop + Slice 63 premature DONE block
        proj1 = client.project_and_commit(
            ws, entry, db, evidence=eng_ev, proposer_role="observed-fact", cut=1
        )
        assert proj1.ok is True
        assert proj1.changed is True
        assert len(proj1.discharged_obligation_ids) == 6

        proj2 = client.project_and_commit(
            ws, entry, db, evidence=eng_ev, proposer_role="observed-fact", cut=1
        )
        assert proj2.ok is True
        assert proj2.changed is False
        assert proj2.reason == "org-workspace-writeback-noop"

        disk_after_proj = entry_file.read_text(encoding="utf-8")
        bad_done = client.apply_edits(
            ws,
            entry,
            db,
            [OrgEditOpSpec.set_todo("gate-stage-ship-approval", "DONE")],
            evidence=eng_ev,
            proposer_role="observed-fact",
        )
        assert bad_done.ok is False
        assert bad_done.exit_code == 2
        assert bad_done.reason == "premature-done-transition-blocked"
        assert entry_file.read_text(encoding="utf-8") == disk_after_proj

        # 4. claim -> conflict -> handover -> fleet_rebase (disjoint + overlap)
        assert (
            client.claim(
                ws, entry, db, node_id="gate-stage-architecture", actor_id="agent/w-a", now=100, ttl=300
            ).ok
            is True
        )
        conflict_claim = client.claim(
            ws, entry, db, node_id="gate-stage-architecture", actor_id="agent/w-b", now=110, ttl=300
        )
        assert conflict_claim.ok is False
        assert conflict_claim.reason == "anchor-lease-conflict"

        assert (
            client.handover(
                ws,
                entry,
                db,
                node_id="gate-stage-architecture",
                from_actor_id="agent/w-a",
                next_actor_id="agent/w-b",
                custody_oid="custody:warm-s9",
                now=120,
                ttl=300,
            ).ok
            is True
        )

        snap_pre = client.inspect(ws, entry)
        fleet_ok = client.fleet_rebase(
            ws,
            entry,
            db,
            [
                OrgFleetProposalSpec(
                    actor_id="agent/w-b",
                    task_id="t-w1",
                    worktree="wt/w1",
                    base_doc_digest=snap_pre.entry_doc_digest,
                    base_layer_digest=snap_pre.layer_digest,
                    edit_ops=(
                        OrgEditOpSpec.upsert_properties("gate-stage-architecture", {"WARM_A": "1"}),
                    ),
                ),
                OrgFleetProposalSpec(
                    actor_id="agent/w-c",
                    task_id="t-w2",
                    worktree="wt/w2",
                    base_doc_digest=snap_pre.entry_doc_digest,
                    base_layer_digest=snap_pre.layer_digest,
                    edit_ops=(
                        OrgEditOpSpec.upsert_properties("gate-stage-implementation", {"WARM_B": "2"}),
                    ),
                ),
            ],
            now=130,
        )
        assert fleet_ok.ok is True
        assert len(fleet_ok.applied_actor_ids) == 2

        disk_fleet = entry_file.read_text(encoding="utf-8")
        snap_post = client.inspect(ws, entry)
        fleet_bad = client.fleet_rebase(
            ws,
            entry,
            db,
            [
                OrgFleetProposalSpec(
                    actor_id="agent/w-c",
                    task_id="t-x1",
                    worktree="wt/x1",
                    base_doc_digest=snap_post.entry_doc_digest,
                    base_layer_digest=snap_post.layer_digest,
                    edit_ops=(
                        OrgEditOpSpec.upsert_properties("gate-stage-implementation", {"K": "1"}),
                    ),
                ),
                OrgFleetProposalSpec(
                    actor_id="agent/w-d",
                    task_id="t-x2",
                    worktree="wt/x2",
                    base_doc_digest=snap_post.entry_doc_digest,
                    base_layer_digest=snap_post.layer_digest,
                    edit_ops=(
                        OrgEditOpSpec.upsert_properties("gate-stage-implementation", {"K": "2"}),
                    ),
                ),
            ],
            now=140,
        )
        assert fleet_bad.ok is False
        assert len(fleet_bad.conflicts) > 0
        assert entry_file.read_text(encoding="utf-8") == disk_fleet

        # 5. sweep + recover over same warm session
        sweep = client.sweep_upstream_invalidation(
            ws,
            entry_paths=(entry, "work/independent-note.org"),
            updated_paths=("phased-engineering-governance.org",),
        )
        assert sweep.ok is True
        assert sweep.invalidated_entries == (entry,)
        assert sweep.unaffected_entries == ("work/independent-note.org",)

        rec_ok, rec_snap, _ = client.recover(ws, entry, db)
        assert rec_ok is True
        assert rec_snap is not None
        assert rec_snap.entry_path == entry

    elapsed_warm = time.monotonic() - t0
    assert client.is_persistent_open is False
    assert elapsed_warm > 0.0
    print(f"\nWARM-SERVE-STDIO-15-OPS-ELAPSED={elapsed_warm:.2f}s")


def test_stage10_multi_workspace_verified_cache_external_drift_and_unit_memo(
    tmp_path: Path,
) -> None:
    ws_a = _seed_workspace(tmp_path / "ws_a_container")
    ws_b = _seed_workspace(tmp_path / "ws_b_container")
    db_a = tmp_path / "ws-a.sqlite"
    db_b = tmp_path / "ws-b.sqlite"
    entry = "work/phased-stage-delivery.org"

    with OrgWorkspaceClient(repo_root=REPO_ROOT) as client:
        ha = client.for_workspace(ws_a, db_a)
        hb = client.for_workspace(ws_b, db_b)
        assert isinstance(ha, OrgBoundWorkspaceHandle)
        assert isinstance(hb, OrgBoundWorkspaceHandle)

        # 1. Cold inspect on ws_a -> Tier-1 hit on repeat -> Tier-2 hit on new signals!
        snap_a1 = ha.inspect(entry)
        t_hit = time.monotonic()
        snap_a2 = ha.inspect(entry)
        hit_ms = (time.monotonic() - t_hit) * 1000.0
        assert snap_a2 == snap_a1

        snap_a_sig = ha.inspect(entry, signals=("formal-verification",))
        assert snap_a_sig.cut == 1
        assert snap_a_sig.generation == 1
        assert "formal-leverage-facet" in snap_a_sig.triggered_facets

        st1 = client.cache_stats()
        assert isinstance(st1, OrgCacheStats)
        assert st1.action_authorized is False
        assert st1.session_hits >= 1
        assert st1.compiled_hits >= 1

        # 2. Populate ws_b on the same warm daemon
        snap_b1 = hb.inspect(entry)
        snap_b2 = hb.inspect(entry)
        assert snap_b2 == snap_b1
        st2 = client.cache_stats()
        assert st2.compiled_entries == 2
        assert st2.session_hits > st1.session_hits

        # 3. Single-headline claim on ws_a hits unit contract memo (untouched subtrees + root-header)
        #    and post-commit inspect hits Tier-2 while preserving exact cut=1, generation=1!
        unit_hits_before = st2.unit_memo_hits
        compiled_hits_before = st2.compiled_hits
        claim_rcpt = ha.claim(
            entry, node_id="gate-stage-architecture", actor_id="agent/s10-py", now=50, ttl=300
        )
        assert claim_rcpt.ok is True
        assert claim_rcpt.changed is True
        snap_a_post = ha.inspect(entry)
        assert snap_a_post.cut == 1
        assert snap_a_post.generation == 1
        assert snap_a_post.entry_doc_digest == claim_rcpt.entry_doc_digest
        assert snap_a_post.entry_doc_digest != snap_a1.entry_doc_digest
        st3 = client.cache_stats()
        assert st3.unit_memo_hits > unit_hits_before
        assert st3.compiled_hits > compiled_hits_before

        # 4. External out-of-band disk edit on ws_a forces Fail-Closed cache miss on ws_a,
        #    while ws_b remains completely isolated and still hits Tier-1!
        a_file = ws_a / entry
        a_file.write_text(
            a_file.read_text(encoding="utf-8") + "\n# external-oob-human-edit\n",
            encoding="utf-8",
        )
        ev_before_oob = st3.evictions
        hits_before_oob = st3.session_hits
        snap_a_oob = ha.inspect(entry)
        assert snap_a_oob.entry_doc_digest != snap_a_post.entry_doc_digest
        snap_b3 = hb.inspect(entry)
        assert snap_b3.entry_doc_digest == snap_b1.entry_doc_digest
        st4 = client.cache_stats()
        assert st4.evictions > ev_before_oob
        assert st4.session_hits > hits_before_oob

        # 5. Selective workspace eviction of ws_a leaves ws_b intact; global clear empties all!
        ev_a = ha.evict_cache()
        assert ev_a > 0
        hits_before_b4 = client.cache_stats().session_hits
        snap_b4 = hb.inspect(entry)
        assert snap_b4 == snap_b1
        assert client.cache_stats().session_hits > hits_before_b4

        ev_all = client.evict_cache()
        assert ev_all > 0
        st_final = client.cache_stats()
        assert st_final.session_entries == 0
        assert st_final.compiled_entries == 0
        print(
            f"\nSTAGE10-TIER1-HIT-MS={hit_ms:.1f}ms "
            f"SESSION_HITS={st_final.session_hits} COMPILED_HITS={st_final.compiled_hits} "
            f"UNIT_MEMO_HITS={st_final.unit_memo_hits}"
        )


def test_stage11_frontier_progressive_amplification_drill_down_and_kv_prefix_stability(
    tmp_path: Path,
) -> None:
    """Falsifiable Stage 11 multi-turn progressive disclosure & KV-prefix stability loop."""
    from agentic_ai_lab_runtime.graph_engine import (
        OrgCompressionMetrics,
        OrgOmissionEntry,
    )

    ws = _seed_workspace(tmp_path / "stage11_ws")
    entry = "work/phased-stage-delivery.org"

    with OrgWorkspaceClient(repo_root=REPO_ROOT) as client:
        h = client.for_workspace(ws)

        # Turn 1: ZERO manual signals -> ONLY root gate in active frontier (L2, thinking folded);
        # 7 downstream gates compressed to L1 WAITING_ON stubs; autonomous root-audit-facet!
        snap1 = h.inspect(entry)
        assert snap1.action_authorized is False
        assert snap1.active_frontier_obligation_ids == ("gate-root-audit",)
        assert len(snap1.horizon_blocked_obligation_ids) == 7
        assert "root-audit-facet" in snap1.triggered_facets
        assert "no-hardcoding-facet" in snap1.triggered_facets
        assert "anti-defensive-ai-facet" not in snap1.triggered_facets
        assert "formal-leverage-facet" not in snap1.triggered_facets
        assert snap1.zone1_prefix_digest != ""
        assert isinstance(snap1.compression_metrics, OrgCompressionMetrics)
        assert snap1.compression_metrics.raw_org_bytes > snap1.compression_metrics.disclosed_slice_bytes > 0
        assert snap1.compression_metrics.compression_ratio_pct >= 50
        assert len(snap1.omission_receipt) >= 6
        assert all(isinstance(o, OrgOmissionEntry) for o in snap1.omission_receipt)
        omit_by_id = {o.property_id: o for o in snap1.omission_receipt}
        assert omit_by_id["gate-root-audit"].reason == "thinking-folded-l2"
        assert omit_by_id["gate-adversarial-anti-defensive"].reason == "horizon-blocked-l1"
        assert "Are we touching the semantic owner" not in snap1.rendered_progressive_org
        assert "WAITING_ON: gate-root-audit" in snap1.rendered_progressive_org

        # Turn 1b: Closed-loop agent drill-down to L3 unfolds Orgize THINKING while keeping Zone-1 identical!
        snap_drill = h.inspect(entry, drill_downs={"gate-root-audit": 3})
        assert snap_drill.zone1_prefix_digest == snap1.zone1_prefix_digest
        assert "Are we touching the semantic owner" in snap_drill.rendered_progressive_org
        assert "gate-root-audit" not in {o.property_id for o in snap_drill.omission_receipt}

        # Negative control: invalid drill-down level rejected Fail-Closed!
        with pytest.raises(GraphEngineError, match="invalid-drill-down-depth"):
            h.inspect(entry, drill_downs={"gate-root-audit": 9})

        # Turn 2: Evidence discharges gate-root-audit -> collapses to L0, advances frontier to gates 2 & 3,
        # activates anti-defensive-ai-facet automatically, and preserves exact Zone-1 prefix digest!
        turn2_ev = (
            OrgEvidenceSpec("ev:root-audit-receipt", "audit-ok", "observed-fact"),
            OrgEvidenceSpec("ev:arch-leverage-review", "arch-ok", "observed-fact"),
        )
        snap2 = h.inspect(entry, evidence=turn2_ev)
        assert snap2.zone1_prefix_digest == snap1.zone1_prefix_digest
        assert snap2.discharged_obligation_ids == ("gate-root-audit",)
        assert "gate-adversarial-anti-defensive" in snap2.active_frontier_obligation_ids
        assert "gate-native-clean-impl" in snap2.active_frontier_obligation_ids
        assert "gate-formal-verification" in snap2.horizon_blocked_obligation_ids
        assert "anti-defensive-ai-facet" in snap2.triggered_facets
        assert "formal-leverage-facet" not in snap2.triggered_facets
        assert "[ID: gate-root-audit | L0]" in snap2.rendered_progressive_org

    # Turn 3: Cold one-shot inspect-json matches warm serve-stdio bit-for-bit!
    cold_client = OrgWorkspaceClient(repo_root=REPO_ROOT)
    snap2_cold = cold_client.inspect(ws, entry, evidence=turn2_ev)
    assert snap2_cold == snap2
    assert snap1.compression_metrics is not None
    assert snap2.compression_metrics is not None
    print(
        f"\nSTAGE11-COMPRESSION turn1={snap1.compression_metrics.compression_ratio_pct}% "
        f"({snap1.compression_metrics.disclosed_slice_bytes}B/{snap1.compression_metrics.raw_org_bytes}B, "
        f"omitted_nodes={len(snap1.omission_receipt)}) "
        f"turn2={snap2.compression_metrics.compression_ratio_pct}% "
        f"zone1_digest={snap1.zone1_prefix_digest[:16]}..."
    )


def test_stage12_attested_durable_discharge_actor_scope_and_budget_shedding(
    tmp_path: Path,
) -> None:
    """Falsifiable Stage 12 end-to-end durable attested discharge, fleet actor scoping & budget shedding."""
    ws = _seed_workspace(tmp_path / "stage12_ws")
    db = tmp_path / "stage12.sqlite"
    entry = "phased-engineering-governance.org"

    with OrgWorkspaceClient(repo_root=REPO_ROOT) as client:
        h = client.for_workspace(ws, db)

        # 1. Turn 1: project_and_commit persists `* DONE` + canonical SHA-256 `:DISCHARGE_RECEIPT:` onto disk!
        ev_root = (
            OrgEvidenceSpec("ev:root-audit-receipt", "audit-ok", "observed-fact"),
            OrgEvidenceSpec("ev:arch-leverage-review", "arch-ok", "observed-fact"),
        )
        rcpt1 = h.project_and_commit(entry, evidence=ev_root, proposer_role="observed-fact")
        assert rcpt1.ok is True
        assert rcpt1.changed is True
        disk_after_t1 = (ws / entry).read_text(encoding="utf-8")
        assert ":DISCHARGE_RECEIPT:" in disk_after_t1

        # 2. Turn 2: Fresh inspect with ZERO carried-over evidence advances frontier purely from disk!
        snap2 = h.inspect(entry)
        assert snap2.persisted_discharged_ids == ("gate-root-audit",)
        assert snap2.discharged_obligation_ids == ("gate-root-audit",)
        assert "gate-adversarial-anti-defensive" in snap2.active_frontier_obligation_ids
        assert "gate-native-clean-impl" in snap2.active_frontier_obligation_ids
        assert "anti-defensive-ai-facet" in snap2.triggered_facets

        # 3. Fleet claims: two parallel agents claim the two active-frontier gates!
        c_alpha = h.claim(
            entry, node_id="gate-adversarial-anti-defensive", actor_id="agent/alpha", now=10, ttl=300
        )
        c_beta = h.claim(
            entry, node_id="gate-native-clean-impl", actor_id="agent/beta", now=20, ttl=300
        )
        assert c_alpha.ok is True and c_beta.ok is True

        snap_alpha = h.inspect(entry, viewer_actor_id="agent/alpha")
        snap_beta = h.inspect(entry, viewer_actor_id="agent/beta")
        assert snap_alpha.viewer_actor_id == "agent/alpha"
        assert snap_beta.viewer_actor_id == "agent/beta"
        # Both fleet agents share ONE bit-for-bit identical Zone-1 KV-cache prefix!
        assert snap_alpha.zone1_prefix_digest == snap_beta.zone1_prefix_digest == snap2.zone1_prefix_digest
        assert "OWNED_BY: agent/beta" in snap_alpha.rendered_progressive_org
        assert "OWNED_BY: agent/alpha" in snap_beta.rendered_progressive_org
        assert "anti-defensive-ai-facet" in snap_alpha.triggered_facets
        assert "native-semantics-facet" not in snap_alpha.triggered_facets
        assert "native-semantics-facet" in snap_beta.triggered_facets
        assert "anti-defensive-ai-facet" not in snap_beta.triggered_facets
        omit_alpha = {o.property_id: o for o in snap_alpha.omission_receipt}
        assert omit_alpha["gate-native-clean-impl"].reason == "peer-owned-l1"

        # 4. Safety-monotone budget shedding: tight budget sheds L2 active frontier while preserving L3 drill-down!
        snap_unshed = h.inspect(entry, drill_downs={"gate-human-push-auth": 3})
        snap_shed = h.inspect(
            entry, drill_downs={"gate-human-push-auth": 3}, max_disclosed_bytes=1500
        )
        assert snap_shed.budget_max_bytes == 1500
        assert snap_shed.budget_shed_count >= 1
        assert snap_shed.zone1_prefix_digest == snap2.zone1_prefix_digest
        assert snap_shed.compression_metrics is not None
        assert snap_unshed.compression_metrics is not None
        assert (
            snap_shed.compression_metrics.disclosed_slice_bytes
            < snap_unshed.compression_metrics.disclosed_slice_bytes
        )
        assert "BUDGET_SHED:" in snap_shed.rendered_progressive_org
        assert "observed-fact` CI pass or" in snap_shed.rendered_progressive_org
        assert any(o.reason == "budget-shed-l1" for o in snap_shed.omission_receipt)

        # Negative controls: invalid viewer_actor_id or max_disclosed_bytes rejected Fail-Closed!
        with pytest.raises(GraphEngineError, match="invalid-viewer-actor-id"):
            h.inspect(entry, viewer_actor_id="   ")
        with pytest.raises(GraphEngineError, match="invalid-max-disclosed-bytes"):
            h.inspect(entry, max_disclosed_bytes=0)

        # 5. Adversarial out-of-band manual `* DONE` spoof on disk without valid receipt NEVER discharges!
        gov_file = ws / entry
        spoofed = gov_file.read_text(encoding="utf-8").replace(
            "* TODO Formal Verification Leverage & Solid Checklist",
            "* DONE Formal Verification Leverage & Solid Checklist",
        )
        gov_file.write_text(spoofed, encoding="utf-8")
        snap_spoof = h.inspect(entry)
        assert "gate-formal-verification" not in snap_spoof.persisted_discharged_ids
        assert "gate-formal-verification" not in snap_spoof.discharged_obligation_ids
        assert "gate-root-audit" in snap_spoof.persisted_discharged_ids

    # 6. Cold one-shot inspect-json matches warm serve-stdio bit-for-bit on Stage 12 flags!
    cold = OrgWorkspaceClient(repo_root=REPO_ROOT)
    snap_cold_alpha = cold.inspect(ws, entry, viewer_actor_id="agent/alpha", max_disclosed_bytes=1500)
    with OrgWorkspaceClient(repo_root=REPO_ROOT) as warm2:
        snap_warm_alpha = warm2.inspect(ws, entry, viewer_actor_id="agent/alpha", max_disclosed_bytes=1500)
    assert snap_cold_alpha == snap_warm_alpha
    print(
        f"\nSTAGE12-TELEMETRY persisted={snap2.persisted_discharged_ids} "
        f"alpha_slice={snap_alpha.compression_metrics.disclosed_slice_bytes if snap_alpha.compression_metrics else 0}B "
        f"shed_slice={snap_shed.compression_metrics.disclosed_slice_bytes if snap_shed.compression_metrics else 0}B "
        f"shed_count={snap_shed.budget_shed_count} shared_zone1={snap_alpha.zone1_prefix_digest[:16]}..."
    )


def test_stage13_consumer_local_imported_ledger_and_progressive_turn_driver(
    tmp_path: Path,
) -> None:
    """Falsifiable Stage 13 4-turn multi-file closed loop via `OrgProgressiveTurnDriver`."""
    from agentic_ai_lab_runtime.graph_engine import (
        OrgActionableObligation,
        OrgAgentTurnPacket,
        OrgProgressiveTurnDriver,
    )

    ws = _seed_workspace(tmp_path / "stage13_ws")
    db = tmp_path / "stage13.sqlite"
    entry = "work/phased-stage-delivery.org"
    sibling = "work/sibling-delivery.org"
    (ws / sibling).write_text((ws / entry).read_text(encoding="utf-8"), encoding="utf-8")
    (ws / "work/sibling-delivery.layer.json").write_text(
        (ws / "work/phased-stage-delivery.layer.json")
        .read_text(encoding="utf-8")
        .replace("phased-stage-delivery", "sibling-delivery"),
        encoding="utf-8",
    )
    upstream_file = ws / "phased-engineering-governance.org"
    orig_upstream_bytes = upstream_file.read_bytes()

    with OrgWorkspaceClient(repo_root=REPO_ROOT) as client:
        h = client.for_workspace(ws, db)
        driver = h.turn_driver(entry)
        assert isinstance(driver, OrgProgressiveTurnDriver)

        # Turn 1: Observe initial multi-file frontier (ZERO manual signals)
        pkt1 = driver.observe()
        assert isinstance(pkt1, OrgAgentTurnPacket)
        assert pkt1.action_authorized is False
        assert driver.last_snapshot is not None
        assert pkt1.zone1_prefix_text + pkt1.zone2_frontier_text == driver.last_snapshot.rendered_progressive_org
        assert len(pkt1.actionable_obligations) == 1
        assert isinstance(pkt1.actionable_obligations[0], OrgActionableObligation)
        assert pkt1.actionable_obligations[0].obligation_id == "gate-root-audit"
        assert set(pkt1.actionable_obligations[0].missing_evidence_ids) == {
            "ev:root-audit-receipt",
            "ev:arch-leverage-review",
        }

        # Turn 1b: Lossless drill-down on omitted thinking trace keeps KV-prefix cache hit!
        pkt1_drill = driver.drill_down(["gate-root-audit"], level=3)
        assert "Are we touching the semantic owner" in pkt1_drill.zone2_frontier_text
        assert driver.history[-1].kv_prefix_cache_hit is True

        # Turn 2: Commit ONLY imported gate-root-audit -> persisted in entry ledger, upstream untouched!
        rcpt2, pkt2 = driver.submit_and_commit(
            (
                OrgEvidenceSpec("ev:root-audit-receipt", "ok", "observed-fact"),
                OrgEvidenceSpec("ev:arch-leverage-review", "ok", "observed-fact"),
            )
        )
        assert rcpt2.ok is True and rcpt2.changed is True
        assert upstream_file.read_bytes() == orig_upstream_bytes
        assert driver.history[-1].kv_prefix_cache_hit is True
        assert {o.obligation_id for o in pkt2.actionable_obligations} == {
            "gate-adversarial-anti-defensive",
            "gate-native-clean-impl",
        }

        # Turn 3: Commit gates 2 & 3 (both imported!) -> ZERO carried-over evidence from Turn 2!
        rcpt3, pkt3 = driver.submit_and_commit(
            (
                OrgEvidenceSpec("ev:adversarial-negative-controls", "ok", "observed-fact"),
                OrgEvidenceSpec("ev:anti-defensive-audit", "ok", "observed-fact"),
                OrgEvidenceSpec("ev:zero-hardcode-check", "ok", "observed-fact"),
                OrgEvidenceSpec("ev:native-typed-gerbil-check", "ok", "observed-fact"),
                OrgEvidenceSpec("ev:no-reinvented-lib-check", "ok", "observed-fact"),
            )
        )
        assert rcpt3.ok is True and rcpt3.changed is True
        assert upstream_file.read_bytes() == orig_upstream_bytes
        assert {o.obligation_id for o in pkt3.actionable_obligations} == {
            "gate-stage-architecture",
            "gate-formal-verification",
        }

        # Turn 4: Commit local entry gate `gate-stage-architecture` (`* DONE`) WITHOUT replaying Turns 1-3 evidence!
        rcpt4, pkt4 = driver.submit_and_commit(
            (OrgEvidenceSpec("ev:stage-arch-design-ok", "ok", "observed-fact"),)
        )
        assert rcpt4.ok is True and rcpt4.changed is True
        assert driver.last_snapshot is not None
        assert "gate-stage-architecture" in driver.last_snapshot.discharged_obligation_ids
        assert "gate-root-audit" in driver.last_snapshot.persisted_discharged_ids
        assert "gate-stage-architecture" in driver.last_snapshot.persisted_discharged_ids
        assert {o.obligation_id for o in pkt4.actionable_obligations} == {"gate-formal-verification"}

        # End-to-end KV-prefix stability across ALL 5 observations (including ledger creation & updates!)
        assert driver.kv_prefix_stable is True
        assert driver.mean_compression_ratio_pct >= 70.0

        # Sibling consumer isolation: `work/sibling-delivery.org` STILL sees `gate-root-audit` unsatisfied!
        sib_snap = h.inspect(sibling)
        assert sib_snap.persisted_discharged_ids == ()
        assert sib_snap.active_frontier_obligation_ids == ("gate-root-audit",)

        print(
            f"\nSTAGE13-4TURN-LOOP turns={len(driver.history)} "
            f"kv_stable={driver.kv_prefix_stable} "
            f"mean_compression={driver.mean_compression_ratio_pct:.1f}% "
            f"persisted_total={len(driver.last_snapshot.persisted_discharged_ids)} "
            f"zone1={pkt1.zone1_prefix_digest[:16]}..."
        )


def test_stage14_clean_org_journal_ledger_gql_and_bitemporal_cone(
    tmp_path: Path,
) -> None:
    """Falsifiable Stage 14 Org-First Convergence in `graph_engine`:
    clean natural-language Org + Soft/Hard Org Contract + external SQLite Journal ledger
    (ZERO hashes in `.org`) + native ISO GQL `gql_query` + `SCHEDULED`/`DEADLINE` +
    bitemporal causal-cone precision re-opening.
    """
    from agentic_ai_lab_runtime.graph_engine import (
        OrgBitemporalMutation,
        OrgContractAdvisory,
        OrgGqlQueryResult,
    )

    clean_src = (
        REPO_ROOT
        / "modules"
        / "ai-agentic-context"
        / "org-contract"
        / "templates"
        / "clean-delivery"
    )
    ws = tmp_path / "stage14_clean_ws"
    ws.mkdir(parents=True)
    for fname in ("template-contract.org", "delivery.org", "delivery.layer.json"):
        (ws / fname).write_text(
            (clean_src / fname).read_text(encoding="utf-8"), encoding="utf-8"
        )
    db = tmp_path / "stage14.sqlite"

    with OrgWorkspaceClient(repo_root=REPO_ROOT) as client:
        h = client.for_workspace(ws, db)
        driver = h.turn_driver("delivery.org", ledger_mode="journal")

        # 1. Observe clean natural-language Org (ZERO :OBLIGATION_KIND: / :DISCLOSURE_FLOOR:)
        pkt1 = driver.observe(valid_time=1796200000, knowledge_time=1796200000)
        assert pkt1.ledger_mode == "journal"
        assert pkt1.action_authorized is False
        assert len(pkt1.contract_advisories) == 1
        assert isinstance(pkt1.contract_advisories[0], OrgContractAdvisory)
        assert pkt1.contract_advisories[0].severity == "warning"
        assert pkt1.contract_advisories[0].assertion_id == "clean-delivery.advise-notes-section"
        assert [o.obligation_id for o in pkt1.actionable_obligations] == ["root-audit"]
        assert pkt1.temporally_deferred_ids == ("future-release",)
        assert pkt1.temporally_overdue_ids == ()

        # 2. Native ISO GQL queries over Orgize Elements & :AFTER: DEPENDS_ON graph
        gql_human = driver.gql_query(
            element_kind="headline",
            where_field="tags",
            where_op="contains",
            where_value=":human:",
        )
        assert isinstance(gql_human, OrgGqlQueryResult)
        assert gql_human.action_authorized is False
        assert "MATCH" in gql_human.gql
        assert gql_human.row_count == 1
        assert gql_human.matched_nodes[0].property_id == "human-push"
        assert "explicit human approval" in gql_human.matched_nodes[0].raw_excerpt

        gql_deps = driver.gql_query(element_kind="headline", relation="depends-on")
        assert "DEPENDS_ON" in gql_deps.gql
        assert gql_deps.row_count >= 3

        # 3. Commit root-audit in `ledger_mode="journal"` -> ZERO hashes in `.org`!
        rcpt, pkt2 = driver.submit_and_commit(
            (OrgEvidenceSpec("ev:complete:root-audit", "audit-ok", "observed-fact"),),
            valid_time=1796200000,
            knowledge_time=1796200000,
        )
        assert rcpt.ok is True
        assert rcpt.ledger_mode == "journal"
        assert rcpt.journal_attestations_persisted == 1
        disk_text = (ws / "delivery.org").read_text(encoding="utf-8")
        assert "* DONE Root Audit" in disk_text
        assert ":DISCHARGE_RECEIPT:" not in disk_text
        assert "sha256:" not in disk_text
        assert "ATTESTED_IMPORTED_DISCHARGES" not in disk_text
        assert [o.obligation_id for o in pkt2.actionable_obligations] == ["impl-verify"]
        assert driver.kv_prefix_stable is True

        # 4. Temporal schedule: overdue DEADLINE escalates to L3 while future SCHEDULED stays L1!
        pkt_overdue = driver.observe(valid_time=1796300000, knowledge_time=1796300000)
        assert pkt_overdue.temporally_overdue_ids == ("impl-verify",)
        assert pkt_overdue.temporally_deferred_ids == ("future-release",)
        assert "SCHEDULED_DEFERRED:" in pkt_overdue.zone2_frontier_text

        # 5. Bitemporal Causal Cone: unrelated mutation stays collapsed; dirty late mutation reopens!
        pkt_clean_cone = driver.observe(
            valid_time=1796200500,
            knowledge_time=1796200500,
            bitemporal_mutations=(
                OrgBitemporalMutation(
                    id="m-unrel",
                    subject="unrelated-node",
                    valid_time=1796200100,
                    knowledge_time=1796200100,
                ),
            ),
        )
        assert pkt_clean_cone.bitemporal_invalidated_ids == ()
        assert [o.obligation_id for o in pkt_clean_cone.actionable_obligations] == ["impl-verify"]

        pkt_dirty_cone = driver.observe(
            valid_time=1796200500,
            knowledge_time=1796200500,
            bitemporal_mutations=(
                OrgBitemporalMutation(
                    id="m-dirty-root",
                    subject="root-audit",
                    valid_time=1796199000,
                    knowledge_time=1796200500,
                ),
            ),
        )
        assert pkt_dirty_cone.bitemporal_invalidated_ids == ("root-audit",)
        assert [o.obligation_id for o in pkt_dirty_cone.actionable_obligations] == ["root-audit"]

        # Incomparable clock domain fails closed and reopens affected causal cone!
        pkt_incomp = driver.observe(
            valid_time=1796200500,
            knowledge_time=1796200500,
            bitemporal_mutations=(
                OrgBitemporalMutation(
                    id="m-alien",
                    subject="root-audit",
                    valid_time=10,
                    knowledge_time=10,
                    clock_domain="alien.clock.v1",
                ),
            ),
        )
        assert pkt_incomp.bitemporal_invalidated_ids == ("root-audit",)

        print(
            f"\nSTAGE14-CONVERGED clean_org_pure=True advisories={len(pkt1.contract_advisories)} "
            f"gql_deps={gql_deps.row_count} kv_stable={driver.kv_prefix_stable} "
            f"dirty_reopened={pkt_dirty_cone.bitemporal_invalidated_ids}"
        )


def test_stage15_graph_org_workspace_durable_log_reseal_and_temporal_lens(
    tmp_path: Path,
) -> None:
    """Falsifiable Stage 15 end-to-end verification of `GraphOrgWorkspace`:
    6-verb clean facade (`view`, `query_gql`, `structural_impact`, `commit`,
    `record_mutation`, `temporal_replay`), durable WAL bitemporal mutation
    surviving cold restart, auto-recovery re-sealing at superseding `(vt', kt')`
    while keeping `.org` 100% pure, and real `:gerbil-ascent/temporal/lens`
    time-travel replay (historical `partial` with zero future leakage vs full
    `complete` + `valid`).
    """
    from agentic_ai_lab_runtime.graph_engine import (
        GraphOrgWorkspace,
        OrgBitemporalMutation,
        OrgMutationRecordReceipt,
        OrgStructuralImpactResult,
        OrgTemporalReplayResult,
    )

    clean_src = (
        REPO_ROOT
        / "modules"
        / "ai-agentic-context"
        / "org-contract"
        / "templates"
        / "clean-delivery"
    )
    ws = tmp_path / "stage15_clean_ws"
    ws.mkdir(parents=True)
    for fname in ("template-contract.org", "delivery.org", "delivery.layer.json"):
        (ws / fname).write_text(
            (clean_src / fname).read_text(encoding="utf-8"), encoding="utf-8"
        )
    db = tmp_path / "stage15.sqlite"

    with OrgWorkspaceClient(repo_root=REPO_ROOT) as client:
        h = client.for_workspace(ws, db)
        gw = h.graph_workspace("delivery.org")
        assert isinstance(gw, GraphOrgWorkspace)

        # 1. Structural impact closure over `:AFTER:` DEPENDS_ON graph
        imp = gw.structural_impact(["root-audit"], relations=("DEPENDS_ON",))
        assert isinstance(imp, OrgStructuralImpactResult)
        assert imp.status == "snapshot-scoped-impact"
        assert imp.action_authorized is False
        assert {"root-audit", "impl-verify", "human-push", "future-release"}.issubset(
            set(imp.affected_property_ids)
        )
        assert len(imp.trajectories) >= 3

        # 2. Native ISO GQL query through the same facade
        gql = gw.query_gql(element_kind="headline", relation="depends-on")
        assert "DEPENDS_ON" in gql.gql
        assert gql.row_count >= 3

        # 3. Turn 1 commit `root-audit` at (vt=1796200000, kt=1796200000) in Journal mode
        rcpt1, pkt1 = gw.commit(
            (OrgEvidenceSpec("ev:complete:root-audit", "ok", "observed-fact"),),
            valid_time=1796200000,
            knowledge_time=1796200000,
        )
        assert rcpt1.ok is True
        assert rcpt1.ledger_mode == "journal"
        assert rcpt1.journal_attestations_persisted == 1
        assert [o.obligation_id for o in pkt1.actionable_obligations] == ["impl-verify"]

        # 4. Durably record late-arriving bitemporal mutation in SQLite WAL Journal
        mrec = gw.record_mutation(
            OrgBitemporalMutation(
                id="m-py-late-audit",
                subject="root-audit",
                valid_time=1796199000,
                knowledge_time=1796200500,
            )
        )
        assert isinstance(mrec, OrgMutationRecordReceipt)
        assert mrec.recorded is True
        assert mrec.changed is True
        assert mrec.total_mutations == 1
        assert mrec.action_authorized is False

    # 5. Cold restart (brand new warm process, ZERO in-memory mutations, ZERO explicit time args):
    # durable WAL mutation automatically reopens `root-audit`!
    with OrgWorkspaceClient(repo_root=REPO_ROOT) as cold_client:
        gw2 = cold_client.for_workspace(ws, db).graph_workspace("delivery.org")
        pkt_cold = gw2.view()
        assert pkt_cold.bitemporal_invalidated_ids == ("root-audit",)
        assert [o.obligation_id for o in pkt_cold.actionable_obligations] == ["root-audit"]

        # 6. Auto-recovery re-sealing at superseding (vt'=1796201000, kt'=1796201000)
        org_before_reseal = (ws / "delivery.org").read_text(encoding="utf-8")
        rcpt_reseal, pkt_resealed = gw2.commit(
            (OrgEvidenceSpec("ev:complete:root-audit", "re-audited", "observed-fact"),),
            valid_time=1796201000,
            knowledge_time=1796201000,
        )
        assert rcpt_reseal.ok is True
        assert rcpt_reseal.journal_attestations_persisted == 1
        assert (ws / "delivery.org").read_text(encoding="utf-8") == org_before_reseal
        assert "sha256:" not in org_before_reseal
        assert ":DISCHARGE_RECEIPT:" not in org_before_reseal
        assert pkt_resealed.bitemporal_invalidated_ids == ()
        assert [o.obligation_id for o in pkt_resealed.actionable_obligations] == ["impl-verify"]

        # 6b. Discharge downstream `impl-verify` to build a 2-hop transitive causal DAG:
        #     `ev0 -> ev2 -> ev3` AND `ev1 (retroactive mutation) -> ev2 -> ev3`!
        rcpt_impl, _pkt_impl = gw2.commit(
            (OrgEvidenceSpec("ev:complete:impl-verify", "tests-green", "observed-fact"),),
            valid_time=1796201500,
            knowledge_time=1796201500,
        )
        assert rcpt_impl.ok is True

        # 7. Real `:gerbil-ascent/temporal/lens` time-travel replay:
        #    historical cut -> `partial` (no future leakage); full cut -> `complete` + `valid`!
        rep_hist = gw2.temporal_replay(
            start_valid_time=1796190000,
            end_valid_time=1796210000,
            as_of_knowledge_time=1796200200,
        )
        assert isinstance(rep_hist, OrgTemporalReplayResult)
        assert rep_hist.status == "partial"
        assert rep_hist.event_count == 4
        assert rep_hist.reachable_rows == ()
        assert rep_hist.action_authorized is False

        rep_full = gw2.temporal_replay(
            start_valid_time=1796190000,
            end_valid_time=1796210000,
            as_of_knowledge_time=1796202000,
        )
        assert rep_full.status == "complete"
        assert rep_full.verification == "valid"
        assert rep_full.cut_complete is True
        assert rep_full.event_count == 4
        assert len(rep_full.reachable_rows) == 2
        assert len(rep_full.causal_events) == 4

        print(
            f"\nSTAGE15-TEMPORAL-LENS affected={imp.affected_property_ids} "
            f"cold_reopened={pkt_cold.bitemporal_invalidated_ids} "
            f"resealed_clean={pkt_resealed.bitemporal_invalidated_ids == ()} "
            f"hist={rep_hist.status} full={rep_full.status}/{rep_full.verification} "
            f"rows={len(rep_full.reachable_rows)}"
        )


def test_stage16_transitive_cascade_counterfactual_fork_and_generation_compare(
    tmp_path: Path,
) -> None:
    """Falsifiable Stage 16 end-to-end verification via `GraphOrgWorkspace`:
    2-hop transitive bitemporal cascade (`root-audit <- impl-verify <- human-push`),
    root-focused L3 vs compact L1 (`CASCADE_STALE_FROM`) progressive disclosure,
    isolated counterfactual `what_if_fork` (`temporal-fork`), and verified
    generation diff `compare_generations` (`temporal-compare`).
    """
    from agentic_ai_lab_runtime.graph_engine import (
        OrgBitemporalMutation,
        OrgHypotheticalCausalEvent,
        OrgTemporalCompareResult,
        OrgTemporalForkResult,
    )

    clean_src = (
        REPO_ROOT
        / "modules"
        / "ai-agentic-context"
        / "org-contract"
        / "templates"
        / "clean-delivery"
    )
    ws = tmp_path / "stage16_clean_ws"
    ws.mkdir(parents=True)
    for fname in ("template-contract.org", "delivery.org", "delivery.layer.json"):
        (ws / fname).write_text(
            (clean_src / fname).read_text(encoding="utf-8"), encoding="utf-8"
        )
    db = tmp_path / "stage16.sqlite"

    with OrgWorkspaceClient(repo_root=REPO_ROOT) as client:
        gw = client.for_workspace(ws, db).graph_workspace("delivery.org")

        # 1. Discharge full 3-hop chain (root-audit -> impl-verify -> human-push)
        r1, _ = gw.commit(
            (OrgEvidenceSpec("ev:complete:root-audit", "ok", "observed-fact"),),
            valid_time=1796200000,
            knowledge_time=1796200000,
        )
        r2, _ = gw.commit(
            (OrgEvidenceSpec("ev:complete:impl-verify", "ok", "observed-fact"),),
            valid_time=1796200100,
            knowledge_time=1796200100,
        )
        r3, _ = gw.commit(
            (OrgEvidenceSpec("ev:complete:human-push", "approved", "user-intent"),),
            proposer_role="user-intent",
            valid_time=1796200200,
            knowledge_time=1796200200,
        )
        assert r1.ok and r2.ok and r3.ok

        # 2. Record retroactive mutation on root-audit
        gw.record_mutation(
            OrgBitemporalMutation(
                id="m-py-s16-cascade",
                subject="root-audit",
                valid_time=1796199000,
                knowledge_time=1796200500,
            )
        )

    # 3. Cold restart: 2-hop transitive cascade invalidates ALL 3 while keeping downstream L1!
    with OrgWorkspaceClient(repo_root=REPO_ROOT) as cold_client:
        gw2 = cold_client.for_workspace(ws, db).graph_workspace("delivery.org")
        pkt = gw2.view()
        assert pkt.bitemporal_root_invalidated_ids == ("root-audit",)
        assert set(pkt.bitemporal_cascade_invalidated_ids) == {"impl-verify", "human-push"}
        assert [o.obligation_id for o in pkt.actionable_obligations] == ["root-audit"]
        assert "CASCADE_STALE_FROM:" in pkt.zone2_frontier_text
        assert "[ID: impl-verify | L1]" in pkt.zone2_frontier_text
        assert "[ID: human-push | L1]" in pkt.zone2_frontier_text

        # Re-seal root-audit at (1796201000, 1796201000)
        rcpt_rs, pkt_rs = gw2.commit(
            (OrgEvidenceSpec("ev:complete:root-audit", "re-audited", "observed-fact"),),
            valid_time=1796201000,
            knowledge_time=1796201000,
        )
        assert rcpt_rs.ok is True
        assert [o.obligation_id for o in pkt_rs.actionable_obligations] == ["impl-verify"]
        assert "human-push" in pkt_rs.bitemporal_cascade_invalidated_ids

        # 4. Counterfactual `what_if_fork` (isolated `hypothetical` scope, zero mutation!)
        org_before = (ws / "delivery.org").read_text(encoding="utf-8")
        fork = gw2.what_if_fork(
            fork_name="py-what-if-release",
            hypothetical_events=(
                OrgHypotheticalCausalEvent(
                    event_id="hyp:py:signoff",
                    valid_time=1796205000,
                    knowledge_time=1796205000,
                    parent_ids=("ev:discharge:root-audit:seq4",),
                ),
            ),
            start_valid_time=1796190000,
            end_valid_time=1796220000,
            as_of_knowledge_time=1796215000,
        )
        assert isinstance(fork, OrgTemporalForkResult)
        assert fork.scope_kind == "hypothetical"
        assert fork.base_status == "complete"
        assert fork.forked_status == "complete"
        assert fork.forked_verification == "valid"
        assert fork.base_event_count == 5
        assert fork.forked_event_count == 6
        assert len(fork.added_rows) == 1
        assert fork.removed_rows == ()
        assert fork.action_authorized is False
        assert (ws / "delivery.org").read_text(encoding="utf-8") == org_before

        # 5. Verified generation diff `compare_generations` (`temporal-compare`)
        cmp_res = gw2.compare_generations(
            before_event_count=2,
            after_event_count=5,
            start_valid_time=1796190000,
            end_valid_time=1796220000,
            as_of_knowledge_time=1796215000,
        )
        assert isinstance(cmp_res, OrgTemporalCompareResult)
        assert cmp_res.before_status == "complete"
        assert cmp_res.after_status == "complete"
        assert cmp_res.removed_rows == ()
        assert len(cmp_res.added_rows) >= 2
        assert cmp_res.action_authorized is False

        print(
            f"\nSTAGE16-CASCADE-FORK-COMPARE roots={pkt.bitemporal_root_invalidated_ids} "
            f"cascade={pkt.bitemporal_cascade_invalidated_ids} "
            f"fork_scope={fork.scope_kind}/{fork.forked_verification} "
            f"fork_added={len(fork.added_rows)} cmp_added={len(cmp_res.added_rows)}"
        )


def test_stage17_evidence_chain_frontier_no_backtracking_and_exit_gate(
    tmp_path: Path,
) -> None:
    """Stage 17 / Lean 4 Slice 76: zero-ctypes Python -> Scheme ASCENT evidence-chain frontier."""
    # 1. Client-side Fail-Closed guards on invalid inputs
    with pytest.raises(GraphEngineError, match="unknown-evidence-strength"):
        OrgEvidenceChainEntrySpec(
            entry_id="e-bad",
            subject="mod/a.ss",
            evidence_strength="forged-tier",  # type: ignore[arg-type]
        )
    with pytest.raises(GraphEngineError, match="unknown-frontier-policy-preset"):
        OrgEvidenceFrontierPolicySpec(preset="lenient-bypass")  # type: ignore[arg-type]
    with pytest.raises(GraphEngineError, match="invalid-exit-gate-target-pct"):
        OrgEvidenceFrontierPolicySpec(exit_gate_target_pct=101)

    src_dir = REPO_ROOT / "modules" / "ai-agentic-context" / "org-contract" / "templates" / "clean-delivery"
    ws = tmp_path / "ws-stage17"
    shutil.copytree(src_dir, ws)
    db = tmp_path / "stage17.sqlite"

    d1 = "sha256:" + ("1" * 64)
    d2 = "sha256:" + ("2" * 64)
    d3 = "sha256:" + ("3" * 64)
    d4 = "sha256:" + ("4" * 64)

    with OrgWorkspaceClient(repo_root=REPO_ROOT) as client:
        gw = client.for_workspace(ws, db).graph_workspace("delivery.org")
        # 2. Mixed frontier: covered, changed-digest stale reopen, strong refutation,
        #    weak-prose rejection, and monotonic backtrack refusal on sealed clean mod/a.ss
        res1 = gw.reconcile_evidence_frontier(
            prior_entries=[
                OrgEvidenceChainEntrySpec(
                    entry_id="e1",
                    subject="mod/a.ss",
                    recorded_digest=d1,
                    evidence_strength="strong-executable",
                    evidence_kind="native-unit-test-probe",
                    witness_digest=d1,
                ),
                OrgEvidenceChainEntrySpec(
                    entry_id="e2",
                    subject="mod/b.ss",
                    recorded_digest=d2,
                    evidence_strength="strong-formal",
                    evidence_kind="lean-soundness-theorem",
                    witness_digest=d2,
                ),
                OrgEvidenceChainEntrySpec(
                    entry_id="e3",
                    subject="mod/c.ss",
                    recorded_digest=d3,
                    direction="wrong-direction-refuted",
                    evidence_strength="strong-dual",
                    evidence_kind="differential-o0-o1",
                    witness_digest=d3,
                ),
                OrgEvidenceChainEntrySpec(
                    entry_id="e4",
                    subject="mod/d.ss",
                    recorded_digest=d4,
                    evidence_strength="weak-prose",
                    evidence_kind="none",
                    witness_digest="",
                ),
            ],
            subject_states=[
                OrgEvidenceSubjectStateSpec("mod/a.ss", d1, dirty=False, loc_weight=120),
                OrgEvidenceSubjectStateSpec("mod/b.ss", d3, dirty=False, loc_weight=200),
                OrgEvidenceSubjectStateSpec("mod/c.ss", d3, dirty=False, loc_weight=150),
                OrgEvidenceSubjectStateSpec("mod/d.ss", d4, dirty=False, loc_weight=80),
                OrgEvidenceSubjectStateSpec("mod/e.ss", d1, dirty=False, loc_weight=100),
            ],
            candidate_subjects=("mod/a.ss", "mod/b.ss", "mod/c.ss", "mod/d.ss", "mod/e.ss"),
            requested_subjects=("mod/a.ss", "mod/b.ss"),
            policy="strict-coding-review",
            cut=3,
        )
        assert res1.action_authorized is False
        assert res1.runtime_executed is False
        assert res1.bitemporal_cone_dirty is True
        assert res1.bitemporal_mutation_subjects == ("mod/b.ss",)
        assert res1.unexplored_frontier == ("mod/d.ss", "mod/e.ss")
        assert res1.counts["covered_unchanged"] == 2
        assert res1.counts["wrong_direction_sealed"] == 1
        assert res1.counts["weak_evidence_rejected"] == 1
        assert res1.counts["stale_reverify"] == 1
        assert res1.counts["backtrack_violations"] == 1
        assert [b["subject"] for b in res1.backtrack_violations] == ["mod/a.ss"]
        assert res1.progress_review.exit_gate_reached is False
        assert res1.progress_review.review_phase_decision == "refused-backtrack"

        # 3. Clean complete frontier reaches finite exit gate
        res2 = gw.reconcile_evidence_frontier(
            prior_entries=[
                OrgEvidenceChainEntrySpec(
                    entry_id="e1",
                    subject="mod/a.ss",
                    recorded_digest=d1,
                    evidence_strength="strong-executable",
                    evidence_kind="native-unit-test-probe",
                    witness_digest=d1,
                ),
                OrgEvidenceChainEntrySpec(
                    entry_id="e3",
                    subject="mod/c.ss",
                    recorded_digest=d3,
                    direction="wrong-direction-refuted",
                    evidence_strength="strong-dual",
                    evidence_kind="differential-o0-o1",
                    witness_digest=d3,
                ),
            ],
            subject_states=[
                OrgEvidenceSubjectStateSpec("mod/a.ss", d1, dirty=False, loc_weight=120),
                OrgEvidenceSubjectStateSpec("mod/c.ss", d3, dirty=False, loc_weight=150),
            ],
            candidate_subjects=("mod/a.ss", "mod/c.ss"),
            policy=OrgEvidenceFrontierPolicySpec(
                preset="strict-coding-review", exit_gate_target_pct=100
            ),
            cut=4,
        )
        assert res2.action_authorized is False
        assert res2.runtime_executed is False
        assert res2.bitemporal_cone_dirty is False
        assert res2.progress_review.loc_coverage_pct == 100
        assert res2.progress_review.exit_gate_reached is True
        assert res2.progress_review.review_phase_decision == "exit-gate-reached"


def test_stage18_competing_hypotheses_branch_matrix_and_lineage_invalidation(
    tmp_path: Path,
) -> None:
    """Stage 18 / Slice 77: zero-ctypes Python -> Scheme Prepared ASCENT
    Competing-Hypotheses Branch Matrix, N-hop transitive lineage invalidation,
    heuristic invariance, and unconditional non-authority."""
    ws = tmp_path / "ws"
    _seed_workspace(ws)
    db = tmp_path / "journal.db"

    def _nodes(*, retract_root: bool = False) -> list[OrgEvidenceLineageNodeSpec]:
        return [
            OrgEvidenceLineageNodeSpec("ev-root", retracted=retract_root),
            OrgEvidenceLineageNodeSpec("ev-mid", premise_ids=("ev-root",)),
            OrgEvidenceLineageNodeSpec("ev-leaf", premise_ids=("ev-mid",)),
            OrgEvidenceLineageNodeSpec("ev-indep"),
            OrgEvidenceLineageNodeSpec("ev-weak-contra", strong=False),
            OrgEvidenceLineageNodeSpec("ev-strong-contra", strong=True),
        ]

    def _hyps(missing_a: int = 0, fit_a: int = 10) -> list[OrgCompetingHypothesisSpec]:
        return [
            OrgCompetingHypothesisSpec(
                hypothesis_id="H1-key-leak",
                claim="CI signing key exfiltrated",
                supporting_evidence_ids=("ev-leaf",),
                contradicting_evidence_ids=("ev-weak-contra",),
                open_questions=("Check KMS audit rotation",),
                missing_claim_count=missing_a,
                model_fit_score=fit_a,
            ),
            OrgCompetingHypothesisSpec(
                hypothesis_id="H2-policy-drift",
                claim="Release IAM policy drifted",
                supporting_evidence_ids=("ev-indep",),
                open_questions=("Inspect Terraform diff",),
                missing_claim_count=1,
                model_fit_score=20,
            ),
            OrgCompetingHypothesisSpec(
                hypothesis_id="H3-refuted-console",
                claim="Manual console override",
                supporting_evidence_ids=("ev-indep",),
                contradicting_evidence_ids=("ev-strong-contra",),
                open_questions=("Confirm MFA log",),
                missing_claim_count=0,
                model_fit_score=99,
            ),
        ]

    branches = [
        OrgHypothesisBranchSpec(
            branch_id="B1-probe-kms",
            question="Inspect KMS caller IP log",
            proposer="investigator-alice",
            branch_kind="read-discriminator",
            evidence_refs=("ev-indep",),
            predicted_observations={
                "H1-key-leak": "external-ip",
                "H2-policy-drift": "ci-ip",
                "H3-refuted-console": "console-ip",
            },
            cell_impacts={
                "H1-key-leak": "benign-observation",
                "H2-policy-drift": "benign-observation",
                "H3-refuted-console": "benign-observation",
            },
        ),
        OrgHypothesisBranchSpec(
            branch_id="B2-quarantine-replica",
            question="Isolate staging shadow replica",
            proposer="agent-responder",
            branch_kind="destructive-remediation",
            evidence_refs=("ev-indep",),
            predicted_observations={
                "H1-key-leak": "isolated",
                "H2-policy-drift": "isolated",
                "H3-refuted-console": "isolated",
            },
            cell_impacts={
                "H1-key-leak": "benign-observation",
                "H2-policy-drift": "benign-observation",
                "H3-refuted-console": "destructive-under-alternative",
            },
        ),
    ]

    with OrgWorkspaceClient(repo_root=REPO_ROOT) as client:
        gw = client.for_workspace(ws, db).graph_workspace("delivery.org")

        # 1. Exhaustive clean evaluation + heuristic perturbation invariance
        res1 = gw.evaluate_hypothesis_branches(
            _nodes(retract_root=False),
            _hyps(missing_a=0, fit_a=10),
            branches,
            policy=OrgHypothesisMatrixPolicySpec(max_branches=8, claims_exhaustive=True),
        )
        res2 = gw.evaluate_hypothesis_branches(
            _nodes(retract_root=False),
            _hyps(missing_a=55, fit_a=999),
            branches,
            policy=OrgHypothesisMatrixPolicySpec(max_branches=8, claims_exhaustive=True),
        )
        assert res1.cell_count == 6
        assert res1.surviving_hypothesis_ids == ("H1-key-leak", "H2-policy-drift")
        assert res1.contradicted_hypothesis_ids == ("H3-refuted-console",)
        assert res1.semantic_digest == res2.semantic_digest
        assert res1.favored_path_collapsed is False
        assert res1.missing_claim_likelihood_inferred is False
        assert res1.evidence_authenticated is False
        assert res1.attribution_established is False
        assert res1.tool_execution_granted is False
        assert res1.action_authorized is False
        assert res1.runtime_executed is False

        verdicts1 = {v.branch_id: v for v in res1.branch_verdicts}
        assert verdicts1["B1-probe-kms"].discriminates_surviving_pair is True
        assert verdicts1["B2-quarantine-replica"].destructive_admissible is True
        assert verdicts1["B2-quarantine-replica"].action_authorized is False

        # 2. Non-exhaustive policy blocks destructive remediation fail-closed
        res_non_exh = gw.evaluate_hypothesis_branches(
            _nodes(retract_root=False),
            _hyps(),
            branches,
            policy=OrgHypothesisMatrixPolicySpec(max_branches=8, claims_exhaustive=False),
        )
        v_non_exh = {v.branch_id: v for v in res_non_exh.branch_verdicts}
        assert v_non_exh["B2-quarantine-replica"].omission_blocked is True
        assert v_non_exh["B2-quarantine-replica"].destructive_admissible is False

        # 3. Retracting ev-root transitively invalidates ev-mid -> ev-leaf -> H1,
        #    preserving independent H2 while blocking destructive remediation
        res_stale = gw.evaluate_hypothesis_branches(
            _nodes(retract_root=True),
            _hyps(),
            branches,
            policy=OrgHypothesisMatrixPolicySpec(max_branches=8, claims_exhaustive=True),
        )
        assert res_stale.invalidated_evidence_ids == ("ev-leaf", "ev-mid", "ev-root")
        assert res_stale.lineage_invalidated_hypothesis_ids == ("H1-key-leak",)
        assert res_stale.surviving_hypothesis_ids == ("H2-policy-drift",)
        v_stale = {v.branch_id: v for v in res_stale.branch_verdicts}
        assert v_stale["B2-quarantine-replica"].lineage_blocked is True
        assert v_stale["B2-quarantine-replica"].destructive_admissible is False

        # 4. Bounded branch cap fails closed
        with pytest.raises(GraphEngineError, match="org-context-hypothesis-matrix-rejected"):
            gw.evaluate_hypothesis_branches(
                _nodes(retract_root=False),
                _hyps(),
                branches,
                policy=OrgHypothesisMatrixPolicySpec(max_branches=1, claims_exhaustive=True),
            )


def test_stage19_journal_projected_hypothesis_closure_and_discriminators(
    tmp_path: Path,
) -> None:
    """Stage 19 / Lean 4 Slice 78:
    WAL bitemporal mutations automatically project onto evidence lineage,
    transitively invalidate dependent hypotheses while preserving disjoint
    lineages, block destructive remediation, and rank only clean read-only
    discriminators with heuristic invariance and zero authority."""
    ws = tmp_path / "ws"
    ws.mkdir()
    db = tmp_path / "journal.db"

    nodes = [
        OrgEvidenceLineageNodeSpec("ev-root", strong=True, fresh=True),
        OrgEvidenceLineageNodeSpec(
            "ev-mid", premise_ids=("ev-root",), strong=True, fresh=True
        ),
        OrgEvidenceLineageNodeSpec("ev-indep-b", strong=True, fresh=True),
        OrgEvidenceLineageNodeSpec("ev-indep-c", strong=True, fresh=True),
    ]
    seals = [
        OrgEvidenceBitemporalSealSpec(
            "ev-root",
            subject_identity="subj:kms-audit",
            sealed_valid_time=100,
            sealed_knowledge_time=100,
        ),
        OrgEvidenceBitemporalSealSpec(
            "ev-mid",
            subject_identity="subj:mid",
            sealed_valid_time=100,
            sealed_knowledge_time=100,
        ),
        OrgEvidenceBitemporalSealSpec(
            "ev-indep-b",
            subject_identity="subj:netflow",
            sealed_valid_time=100,
            sealed_knowledge_time=100,
        ),
        OrgEvidenceBitemporalSealSpec(
            "ev-indep-c",
            subject_identity="subj:dns",
            sealed_valid_time=100,
            sealed_knowledge_time=100,
        ),
    ]

    def _hyps(miss_a: int = 1, fit_a: int = 90) -> list[OrgCompetingHypothesisSpec]:
        return [
            OrgCompetingHypothesisSpec(
                hypothesis_id="H1-key-leak",
                claim="Stolen credential used from relay",
                supporting_evidence_ids=("ev-mid",),
                open_questions=("q:kms-signer",),
                missing_claim_count=miss_a,
                model_fit_score=fit_a,
            ),
            OrgCompetingHypothesisSpec(
                hypothesis_id="H2-canary",
                claim="Scheduled canary probe",
                supporting_evidence_ids=("ev-indep-b",),
                open_questions=("q:canary-window",),
                missing_claim_count=5,
                model_fit_score=10,
            ),
            OrgCompetingHypothesisSpec(
                hypothesis_id="H3-proxy",
                claim="Reverse proxy header drift",
                supporting_evidence_ids=("ev-indep-c",),
                open_questions=("q:proxy-config",),
                missing_claim_count=2,
                model_fit_score=40,
            ),
        ]

    branches = [
        OrgHypothesisBranchSpec(
            branch_id="B1-deep-trace",
            question="Inspect read-only gateway trace",
            branch_kind="read-discriminator",
            evidence_refs=("ev-indep-b",),
            predicted_observations={
                "H1-key-leak": "relay-asn",
                "H2-canary": "canary-asn",
                "H3-proxy": "local-proxy",
            },
            cell_impacts={
                "H1-key-leak": "benign-observation",
                "H2-canary": "benign-observation",
                "H3-proxy": "benign-observation",
            },
        ),
        OrgHypothesisBranchSpec(
            branch_id="B2-cheap-canary",
            question="Inspect canary schedule ledger",
            branch_kind="read-discriminator",
            evidence_refs=("ev-indep-b",),
            predicted_observations={
                "H1-key-leak": "no-canary",
                "H2-canary": "canary-hit",
                "H3-proxy": "no-canary",
            },
            cell_impacts={
                "H1-key-leak": "benign-observation",
                "H2-canary": "benign-observation",
                "H3-proxy": "benign-observation",
            },
        ),
        OrgHypothesisBranchSpec(
            branch_id="B3-destroy-pool",
            question="Revoke production session pool",
            branch_kind="destructive-remediation",
            evidence_refs=("ev-indep-b",),
            predicted_observations={
                "H1-key-leak": "halted",
                "H2-canary": "outage",
                "H3-proxy": "503",
            },
            cell_impacts={
                "H1-key-leak": "benign-observation",
                "H2-canary": "benign-observation",
                "H3-proxy": "benign-observation",
            },
        ),
    ]
    costs = {"B1-deep-trace": 10, "B2-cheap-canary": 2, "B3-destroy-pool": 0}

    with OrgWorkspaceClient(repo_root=REPO_ROOT) as client:
        gw = client.for_workspace(ws, db).graph_workspace("delivery.org")

        # 1. Clean WAL: ranks ONLY read discriminators by pair-count desc, never destructive
        clean1 = gw.workspace_evaluate_hypotheses(
            nodes,
            _hyps(miss_a=1, fit_a=90),
            branches,
            query_valid_time=200,
            query_knowledge_time=200,
            evidence_seals=seals,
            policy=OrgHypothesisMatrixPolicySpec(max_branches=8, claims_exhaustive=True),
            branch_costs=costs,
        )
        clean2 = gw.workspace_evaluate_hypotheses(
            nodes,
            _hyps(miss_a=99, fit_a=0),
            branches,
            query_valid_time=200,
            query_knowledge_time=200,
            evidence_seals=seals,
            policy=OrgHypothesisMatrixPolicySpec(max_branches=8, claims_exhaustive=True),
            branch_costs=costs,
        )
        assert isinstance(clean1, OrgJournalProjectedHypothesisResult)
        assert clean1.semantic_digest == clean2.semantic_digest
        assert clean1.reopened_evidence_ids == ()
        assert clean1.invalidating_mutation_ids == ()
        assert [c.branch_id for c in clean1.read_discriminators] == [
            "B1-deep-trace",
            "B2-cheap-canary",
        ]
        assert all(
            isinstance(c, OrgReadDiscriminatorCandidate)
            and c.branch_kind == "read-discriminator"
            and c.action_authorized is False
            for c in clean1.read_discriminators
        )
        assert clean1.destructive_ranked is False
        assert clean1.favored_path_collapsed is False
        assert clean1.missing_claim_likelihood_inferred is False
        assert clean1.evidence_authenticated is False
        assert clean1.attribution_established is False
        assert clean1.tool_execution_granted is False
        assert clean1.action_authorized is False
        assert clean1.runtime_executed is False

        # 2. Record durable bitemporal WAL mutation on upstream subj:kms-audit at (150, 160)
        gw.record_mutation(
            OrgBitemporalMutation(
                id="mut:kms-audit-retracted",
                subject="subj:kms-audit",
                valid_time=150,
                knowledge_time=160,
            )
        )

        # 3. Re-evaluate from durable WAL -> ev-root reopened -> ev-mid & H1 invalidated;
        #    disjoint H2 & H3 survive; destructive remediation blocked fail-closed!
        dirty = gw.workspace_evaluate_hypotheses(
            nodes,
            _hyps(),
            branches,
            query_valid_time=200,
            query_knowledge_time=200,
            evidence_seals=seals,
            policy=OrgHypothesisMatrixPolicySpec(max_branches=8, claims_exhaustive=True),
            branch_costs=costs,
        )
        assert dirty.journal_mutation_count == 1
        assert dirty.reopened_evidence_ids == ("ev-root",)
        assert dirty.invalidating_mutation_ids == ("mut:kms-audit-retracted",)
        assert dirty.matrix.invalidated_evidence_ids == ("ev-mid", "ev-root")
        assert dirty.matrix.lineage_invalidated_hypothesis_ids == ("H1-key-leak",)
        assert dirty.matrix.surviving_hypothesis_ids == ("H2-canary", "H3-proxy")
        assert dirty.read_discriminators == ()
        v_dirty = {v.branch_id: v for v in dirty.matrix.branch_verdicts}
        assert v_dirty["B3-destroy-pool"].lineage_blocked is True
        assert v_dirty["B3-destroy-pool"].destructive_admissible is False

        # 4. Fail-closed on negative branch_costs
        with pytest.raises(
            GraphEngineError, match="org-context-workspace-hypotheses-rejected"
        ):
            gw.workspace_evaluate_hypotheses(
                nodes,
                _hyps(),
                branches,
                query_valid_time=200,
                query_knowledge_time=200,
                evidence_seals=seals,
                branch_costs={"B1-deep-trace": -1},
            )


def test_stage20_two_zone_hypothesis_turn_packet_kv_prefix_and_l3_escalation(
    tmp_path: Path,
) -> None:
    """Stage 20 / Slice 79: Zone-1 zero-drift KV prefix across WAL L3 escalation & drill-down."""
    from agentic_ai_lab_runtime.graph_engine import (
        OrgBitemporalMutation,
        OrgCompetingHypothesisSpec,
        OrgEvidenceBitemporalSealSpec,
        OrgEvidenceLineageNodeSpec,
        OrgHypothesisBranchSpec,
        OrgHypothesisMatrixPolicySpec,
        OrgTwoZoneHypothesisTurnPacket,
    )

    ws = tmp_path / "ws-stage20"
    ws.mkdir()
    (ws / "incident.org").write_text(
        ":PROPERTIES:\n"
        ":ID: doc-stage20\n"
        ":CONTRACT_ID: context.governance.rules.v1\n"
        ":CONTRACT_REVISION: 1\n"
        ":PROJECT_ID: agentic-ai-lab\n"
        ":END:\n"
        "#+title: Stage 20 Incident Investigation\n\n"
        "* TODO Verify gateway ingress logs\n"
        ":PROPERTIES:\n"
        ":ID: ob-gateway-log\n"
        ":OBLIGATION_KIND: gate\n"
        ":REQUIRED_EVIDENCE: ev-gateway\n"
        ":MIN_TRUST_ROLE: observed-fact\n"
        ":DISCLOSURE_FLOOR: 2\n"
        ":END:\n"
        "Audit ingress log provenance before remediation.\n",
        encoding="utf-8",
    )
    db_path = tmp_path / "journal-stage20.sqlite"

    nodes = [
        OrgEvidenceLineageNodeSpec("ev-root-a"),
        OrgEvidenceLineageNodeSpec("ev-derived-a", premise_ids=("ev-root-a",)),
        OrgEvidenceLineageNodeSpec("ev-clean-b"),
        OrgEvidenceLineageNodeSpec("ev-clean-c"),
        OrgEvidenceLineageNodeSpec("ev-contra-c", strong=True, fresh=True),
    ]
    seals = [
        OrgEvidenceBitemporalSealSpec(
            "ev-root-a",
            subject_identity="subj:gateway-log",
            sealed_valid_time=100,
            sealed_knowledge_time=100,
        ),
        OrgEvidenceBitemporalSealSpec(
            "ev-derived-a",
            subject_identity="subj:derived-a",
            sealed_valid_time=100,
            sealed_knowledge_time=100,
        ),
        OrgEvidenceBitemporalSealSpec(
            "ev-clean-b",
            subject_identity="subj:clean-b",
            sealed_valid_time=100,
            sealed_knowledge_time=100,
        ),
        OrgEvidenceBitemporalSealSpec(
            "ev-clean-c",
            subject_identity="subj:clean-c",
            sealed_valid_time=100,
            sealed_knowledge_time=100,
        ),
        OrgEvidenceBitemporalSealSpec(
            "ev-contra-c",
            subject_identity="subj:contra-c",
            sealed_valid_time=100,
            sealed_knowledge_time=100,
        ),
    ]

    def _hyps(miss_a: int = 0, fit_a: int = 10) -> list[OrgCompetingHypothesisSpec]:
        return [
            OrgCompetingHypothesisSpec(
                hypothesis_id="H-alpha",
                claim="Compromised API gateway token replayed production ingress traffic",
                supporting_evidence_ids=("ev-derived-a",),
                open_questions=("q:gateway-rotation-ts",),
                missing_claim_count=miss_a,
                model_fit_score=fit_a,
            ),
            OrgCompetingHypothesisSpec(
                hypothesis_id="H-beta",
                claim="Benign canary deployment retry storm triggered ingress burst alerts",
                supporting_evidence_ids=("ev-clean-b",),
                open_questions=("q:canary-sha-window",),
                missing_claim_count=3,
                model_fit_score=50,
            ),
            OrgCompetingHypothesisSpec(
                hypothesis_id="H-gamma",
                claim="Stale firewall rule misrouted health probes into staging tier",
                supporting_evidence_ids=("ev-clean-c",),
                contradicting_evidence_ids=("ev-contra-c",),
                open_questions=("q:staging-fw-counters",),
            ),
        ]

    branches = [
        OrgHypothesisBranchSpec(
            branch_id="B-read-cheap",
            question="Inspect read-only gateway token issuance ledger for replay nonce",
            proposer="agent-investigator",
            branch_kind="read-discriminator",
            evidence_refs=("ev-clean-b",),
            predicted_observations={
                "H-alpha": "foreign-nonce-present",
                "H-beta": "canary-nonce-only",
                "H-gamma": "no-gateway-hit",
            },
            cell_impacts={
                "H-alpha": "benign-observation",
                "H-beta": "benign-observation",
                "H-gamma": "benign-observation",
            },
        ),
        OrgHypothesisBranchSpec(
            branch_id="B-destructive-revoke",
            question="Revoke all production gateway signing keys immediately",
            proposer="agent-remediator",
            branch_kind="destructive-remediation",
            evidence_refs=("ev-derived-a",),
            predicted_observations={
                "H-alpha": "session-terminated",
                "H-beta": "production-outage",
                "H-gamma": "production-outage",
            },
            cell_impacts={
                "H-alpha": "benign-observation",
                "H-beta": "destructive-under-alternative",
                "H-gamma": "destructive-under-alternative",
            },
        ),
    ]
    costs = {"B-read-cheap": 2, "B-destructive-revoke": 0}
    pol = OrgHypothesisMatrixPolicySpec(max_branches=8, claims_exhaustive=True)

    with OrgWorkspaceClient(repo_root=REPO_ROOT) as client:
        gw = client.for_workspace(ws, db_path).graph_workspace("incident.org")

        # Turn 1: Base Org view establishes frozen Zone-1 prefix digest
        base_turn = gw.view(valid_time=200, knowledge_time=200)
        z1_baseline = base_turn.zone1_prefix_digest
        assert z1_baseline.startswith("sha256:")

        # Turn 2: Clean WAL Two-Zone Hypothesis Turn Packet
        pkt_clean = gw.hypothesis_turn_packet(
            nodes,
            _hyps(),
            branches,
            query_valid_time=200,
            query_knowledge_time=200,
            evidence_seals=seals,
            policy=pol,
            branch_costs=costs,
        )
        assert isinstance(pkt_clean, OrgTwoZoneHypothesisTurnPacket)
        assert pkt_clean.zone1_prefix_digest == z1_baseline
        assert gw.kv_prefix_stable is True
        assert pkt_clean.escalated_l3_hypothesis_ids == ()
        assert pkt_clean.contested_l2_hypothesis_ids == ("H-gamma",)
        assert pkt_clean.folded_l1_hypothesis_ids == ("H-alpha", "H-beta")
        assert tuple(o.hypothesis_id for o in pkt_clean.hypothesis_omission_receipt) == (
            "H-alpha",
            "H-beta",
        )
        assert tuple(d.branch_id for d in pkt_clean.read_discriminators) == (
            "B-read-cheap",
        )
        assert pkt_clean.hypothesis_compression_ratio_pct > 0
        assert pkt_clean.destructive_ranked is False
        assert pkt_clean.favored_path_collapsed is False
        assert pkt_clean.missing_claim_likelihood_inferred is False
        assert pkt_clean.evidence_authenticated is False
        assert pkt_clean.attribution_established is False
        assert pkt_clean.tool_execution_granted is False
        assert pkt_clean.action_authorized is False
        assert pkt_clean.runtime_executed is False

        # Record durable WAL bitemporal mutation targeting subj:gateway-log -> ev-root-a -> ev-derived-a -> H-alpha
        gw.record_mutation(
            OrgBitemporalMutation(
                id="mut:gateway-tamper",
                subject="subj:gateway-log",
                valid_time=150,
                knowledge_time=160,
            )
        )

        # Turn 3: Post-WAL mutation -> Zone-1 ZERO DRIFT, ONLY H-alpha escalates to L3!
        pkt_dirty = gw.hypothesis_turn_packet(
            nodes,
            _hyps(),
            branches,
            query_valid_time=200,
            query_knowledge_time=200,
            evidence_seals=seals,
            policy=pol,
            branch_costs=costs,
        )
        assert pkt_dirty.zone1_prefix_digest == z1_baseline
        assert gw.kv_prefix_stable is True
        assert pkt_dirty.journal_mutation_count == 1
        assert pkt_dirty.reopened_evidence_ids == ("ev-root-a",)
        assert pkt_dirty.invalidating_mutation_ids == ("mut:gateway-tamper",)
        assert pkt_dirty.escalated_l3_hypothesis_ids == ("H-alpha",)
        assert pkt_dirty.contested_l2_hypothesis_ids == ("H-gamma",)
        assert pkt_dirty.folded_l1_hypothesis_ids == ("H-beta",)
        assert tuple(o.hypothesis_id for o in pkt_dirty.hypothesis_omission_receipt) == (
            "H-beta",
        )
        cards_by_id = {c.hypothesis_id: c for c in pkt_dirty.hypothesis_cards}
        assert cards_by_id["H-alpha"].disclosure_level == "L3"
        assert cards_by_id["H-alpha"].escalation_reason == "wal-lineage-invalidation"
        assert cards_by_id["H-alpha"].stale_lineage_refs == ("ev-derived-a",)
        assert cards_by_id["H-alpha"].omitted_at_l1 is False
        assert cards_by_id["H-beta"].disclosure_level == "L1"
        assert cards_by_id["H-beta"].omitted_at_l1 is True

        # Turn 4: Explicit drill-down on H-beta -> H-alpha & H-beta at L3, Zone-1 STILL zero-drift!
        pkt_drilled = gw.hypothesis_turn_packet(
            nodes,
            _hyps(),
            branches,
            query_valid_time=200,
            query_knowledge_time=200,
            evidence_seals=seals,
            policy=pol,
            branch_costs=costs,
            drill_down_hypothesis_ids=("H-beta",),
        )
        assert pkt_drilled.zone1_prefix_digest == z1_baseline
        assert gw.kv_prefix_stable is True
        assert pkt_drilled.escalated_l3_hypothesis_ids == ("H-alpha", "H-beta")
        assert pkt_drilled.folded_l1_hypothesis_ids == ()
        assert pkt_drilled.hypothesis_omission_receipt == ()

        # Turn 5: Heuristic invariance under extreme missing_claim_count / model_fit_score perturbation
        pkt_pert = gw.hypothesis_turn_packet(
            nodes,
            _hyps(miss_a=999, fit_a=99999),
            branches,
            query_valid_time=200,
            query_knowledge_time=200,
            evidence_seals=seals,
            policy=pol,
            branch_costs=costs,
        )
        assert pkt_pert.zone1_prefix_digest == z1_baseline
        assert pkt_pert.zone2_hypothesis_digest == pkt_dirty.zone2_hypothesis_digest
        assert pkt_pert.zone2_hypothesis_text == pkt_dirty.zone2_hypothesis_text
        assert pkt_pert.read_discriminators == pkt_dirty.read_discriminators
        assert gw.kv_prefix_stable is True

        # Fail-closed on empty drill-down hypothesis ID
        with pytest.raises(
            GraphEngineError, match="org-context-hypothesis-turn-packet-rejected"
        ):
            gw.hypothesis_turn_packet(
                nodes,
                _hyps(),
                branches,
                query_valid_time=200,
                query_knowledge_time=200,
                evidence_seals=seals,
                drill_down_hypothesis_ids=("",),
            )


def test_stage21_observation_ingestion_reseal_and_zero_drift_convergence(
    tmp_path: Path,
) -> None:
    """Stage 21 / Slice 80: End-to-end closed-loop observation ingestion, monotone reseal & Zone-1 zero-drift."""
    from agentic_ai_lab_runtime.graph_engine import (
        OrgBitemporalMutation,
        OrgCompetingHypothesisSpec,
        OrgDiscriminatorObservationSpec,
        OrgEvidenceBitemporalSealSpec,
        OrgEvidenceLineageNodeSpec,
        OrgEvidenceResealSpec,
        OrgHypothesisBranchSpec,
        OrgHypothesisMatrixPolicySpec,
    )

    ws = tmp_path / "ws-stage21"
    ws.mkdir()
    (ws / "incident.org").write_text(
        ":PROPERTIES:\n"
        ":ID: doc-stage21\n"
        ":CONTRACT_ID: context.governance.rules.v1\n"
        ":CONTRACT_REVISION: 1\n"
        ":PROJECT_ID: agentic-ai-lab\n"
        ":END:\n"
        "#+title: Stage 21 Closed-Loop Investigation\n\n"
        "* TODO Verify identity federation audit log\n"
        ":PROPERTIES:\n"
        ":ID: ob-fed-log\n"
        ":OBLIGATION_KIND: gate\n"
        ":REQUIRED_EVIDENCE: ev-fed\n"
        ":MIN_TRUST_ROLE: observed-fact\n"
        ":DISCLOSURE_FLOOR: 2\n"
        ":END:\n"
        "Re-verify federation token lineage before taking action.\n",
        encoding="utf-8",
    )
    db_path = tmp_path / "journal-stage21.sqlite"

    nodes = [
        OrgEvidenceLineageNodeSpec("ev-leaf-a"),
        OrgEvidenceLineageNodeSpec("ev-mid-a", premise_ids=("ev-leaf-a",)),
        OrgEvidenceLineageNodeSpec("ev-leaf-b"),
        OrgEvidenceLineageNodeSpec("ev-leaf-c"),
    ]
    seals = [
        OrgEvidenceBitemporalSealSpec(
            "ev-leaf-a",
            subject_identity="subj:auth-log",
            sealed_valid_time=100,
            sealed_knowledge_time=100,
        ),
        OrgEvidenceBitemporalSealSpec(
            "ev-mid-a",
            subject_identity="subj:mid-a",
            sealed_valid_time=100,
            sealed_knowledge_time=100,
        ),
        OrgEvidenceBitemporalSealSpec(
            "ev-leaf-b",
            subject_identity="subj:tls-log",
            sealed_valid_time=100,
            sealed_knowledge_time=100,
        ),
        OrgEvidenceBitemporalSealSpec(
            "ev-leaf-c",
            subject_identity="subj:iam-log",
            sealed_valid_time=100,
            sealed_knowledge_time=100,
        ),
    ]
    hyps = [
        OrgCompetingHypothesisSpec(
            hypothesis_id="H1",
            claim="Federated token replay via auth-log",
            supporting_evidence_ids=("ev-mid-a",),
            open_questions=("q:auth-signing-key",),
            missing_claim_count=1,
            model_fit_score=90,
        ),
        OrgCompetingHypothesisSpec(
            hypothesis_id="H2",
            claim="TLS reverse-proxy header injection",
            supporting_evidence_ids=("ev-leaf-b",),
            open_questions=("q:tls-sni-mismatch",),
            missing_claim_count=4,
            model_fit_score=20,
        ),
        OrgCompetingHypothesisSpec(
            hypothesis_id="H3",
            claim="Rotated IAM service-account key reuse",
            supporting_evidence_ids=("ev-leaf-c",),
            open_questions=("q:iam-key-rotation",),
            missing_claim_count=2,
            model_fit_score=60,
        ),
    ]
    branches = [
        OrgHypothesisBranchSpec(
            branch_id="B-read-sig",
            question="Inspect read-only token signature digest",
            proposer="investigator-agent",
            branch_kind="read-discriminator",
            predicted_observations={
                "H1": "sig-match",
                "H2": "sig-absent",
                "H3": "sig-match",
            },
            cell_impacts={
                "H1": "benign-observation",
                "H2": "benign-observation",
                "H3": "benign-observation",
            },
        ),
        OrgHypothesisBranchSpec(
            branch_id="B-read-iam",
            question="Inspect read-only IAM rotation metadata",
            proposer="investigator-agent",
            branch_kind="read-discriminator",
            predicted_observations={
                "H1": "iam-unchanged",
                "H2": "iam-unchanged",
                "H3": "iam-rotated",
            },
            cell_impacts={
                "H1": "benign-observation",
                "H2": "benign-observation",
                "H3": "benign-observation",
            },
        ),
        OrgHypothesisBranchSpec(
            branch_id="B-revoke",
            question="Revoke federation trust immediately",
            proposer="remediation-agent",
            branch_kind="destructive-remediation",
            predicted_observations={
                "H1": "stopped",
                "H2": "outage",
                "H3": "stopped",
            },
            cell_impacts={
                "H1": "benign-observation",
                "H2": "destructive-under-alternative",
                "H3": "benign-observation",
            },
        ),
    ]
    pol = OrgHypothesisMatrixPolicySpec(max_branches=8, claims_exhaustive=False)
    costs = {"B-read-sig": 1, "B-read-iam": 2, "B-revoke": 0}

    with OrgWorkspaceClient(repo_root=REPO_ROOT) as client:
        gw = client.for_workspace(ws, db_path).graph_workspace("incident.org")

        # Turn 1: Clean baseline -> all 3 hypotheses folded at L1, both read discriminators ranked
        pkt1 = gw.hypothesis_turn_packet(
            nodes,
            hyps,
            branches,
            query_valid_time=200,
            query_knowledge_time=200,
            evidence_seals=seals,
            policy=pol,
            branch_costs=costs,
        )
        z1_baseline = pkt1.zone1_prefix_digest
        assert pkt1.escalated_l3_hypothesis_ids == ()
        assert pkt1.folded_l1_hypothesis_ids == ("H1", "H2", "H3")
        assert [d.branch_id for d in pkt1.read_discriminators] == [
            "B-read-sig",
            "B-read-iam",
        ]
        assert pkt1.destructive_ranked is False
        assert pkt1.action_authorized is False

        # Turn 2: WAL mutation invalidates ev-leaf-a -> ONLY H1 escalates to L3; Zone-1 zero-drift
        gw.record_mutation(
            OrgBitemporalMutation(
                id="mut-auth-1",
                subject="subj:auth-log",
                valid_time=120,
                knowledge_time=125,
            )
        )
        pkt2 = gw.hypothesis_turn_packet(
            nodes,
            hyps,
            branches,
            query_valid_time=200,
            query_knowledge_time=200,
            evidence_seals=seals,
            policy=pol,
            branch_costs=costs,
        )
        assert pkt2.zone1_prefix_digest == z1_baseline
        assert gw.kv_prefix_stable is True
        assert pkt2.escalated_l3_hypothesis_ids == ("H1",)
        assert pkt2.folded_l1_hypothesis_ids == ("H2", "H3")
        assert pkt2.reopened_evidence_ids == ("ev-leaf-a",)

        # Fail-closed adversarial checks before recording valid evidence
        with pytest.raises(
            GraphEngineError, match="org-context-record-observation-rejected"
        ):
            gw.record_observation(
                OrgDiscriminatorObservationSpec(
                    observation_id="obs-bad-trust",
                    branch_id="B-read-sig",
                    evidence_id="ev-obs-bad",
                    observed_value="sig-match",
                    proposer_role="model-proposal",
                    requested_strong_witness=True,
                    observed_valid_time=140,
                    observed_knowledge_time=140,
                )
            )
        with pytest.raises(
            GraphEngineError, match="org-context-record-observation-rejected"
        ):
            gw.record_observation(
                OrgDiscriminatorObservationSpec(
                    observation_id="obs-bad-dest",
                    branch_id="B-revoke",
                    branch_kind="destructive-remediation",
                    evidence_id="ev-obs-dest",
                    observed_value="stopped",
                    proposer_role="signed-attestation",
                    requested_strong_witness=True,
                    observed_valid_time=140,
                    observed_knowledge_time=140,
                )
            )
        with pytest.raises(
            GraphEngineError, match="org-context-reseal-evidence-rejected"
        ):
            gw.reseal_evidence(
                OrgEvidenceResealSpec(
                    reseal_id="rs-backward",
                    evidence_id="ev-leaf-a",
                    subject_identity="subj:auth-log",
                    resealed_valid_time=90,
                    resealed_knowledge_time=140,
                    proposer_role="observed-fact",
                ),
                base_evidence_seals=seals,
            )

        # Turn 3: Record valid monotone re-seal (140 >= 125) & observed-fact discriminator observation
        rs_receipt = gw.reseal_evidence(
            OrgEvidenceResealSpec(
                reseal_id="rs-auth-1",
                evidence_id="ev-leaf-a",
                subject_identity="subj:auth-log",
                resealed_valid_time=140,
                resealed_knowledge_time=140,
                proposer_role="observed-fact",
                observation_ref="obs-sig-1",
            ),
            base_evidence_seals=seals,
        )
        assert rs_receipt.recorded is True
        assert rs_receipt.changed is True
        assert rs_receipt.action_authorized is False

        obs_receipt = gw.record_observation(
            OrgDiscriminatorObservationSpec(
                observation_id="obs-sig-1",
                branch_id="B-read-sig",
                evidence_id="ev-obs-sig-1",
                observed_value="sig-match",
                proposer_role="observed-fact",
                requested_strong_witness=True,
                observed_valid_time=145,
                observed_knowledge_time=145,
            )
        )
        assert obs_receipt.recorded is True
        assert obs_receipt.changed is True
        assert obs_receipt.strong_witness is True
        assert obs_receipt.action_authorized is False

        # Turn 4: Converged TurnPacket auto-loads durable WAL observation & reseal!
        pkt3 = gw.hypothesis_turn_packet(
            nodes,
            hyps,
            branches,
            query_valid_time=200,
            query_knowledge_time=200,
            evidence_seals=seals,
            policy=pol,
            branch_costs=costs,
        )
        assert pkt3.zone1_prefix_digest == z1_baseline
        assert gw.kv_prefix_stable is True
        assert pkt3.reopened_evidence_ids == ()
        assert pkt3.escalated_l3_hypothesis_ids == ()
        assert pkt3.applied_observation_ids == ("obs-sig-1",)
        assert pkt3.applied_reseal_ids == ("rs-auth-1",)

        status_by_id = {c.hypothesis_id: c.status for c in pkt3.hypothesis_cards}
        # H1 healed cleanly; H2 contradicted by observed-fact strong witness;
        # BOTH H1 and H3 survive (anti-collapse: NEVER collapses to single path!)
        assert status_by_id == {
            "H1": "surviving",
            "H2": "contradicted-with-witness",
            "H3": "surviving",
        }
        assert len(pkt3.hypothesis_cards) == 3
        # Next read-only discriminator cleanly converges to B-read-iam (discriminates H1 vs H3!)
        assert [d.branch_id for d in pkt3.read_discriminators] == ["B-read-iam"]
        assert pkt3.favored_path_collapsed is False
        assert pkt3.missing_claim_likelihood_inferred is False
        assert pkt3.destructive_ranked is False
        assert pkt3.evidence_authenticated is False
        assert pkt3.attribution_established is False
        assert pkt3.tool_execution_granted is False
        assert pkt3.action_authorized is False
        assert pkt3.runtime_executed is False


def test_stage22_counterfactual_discriminator_fork_and_concurrent_conflicts(
    tmp_path: Path,
) -> None:
    """Stage 22 / Lean 4 Slice 81 end-to-end Python GraphOrgWorkspace test:
    1. Rejects destructive counterfactual forks fail-closed.
    2. Simulates & ranks clean read-discriminator forks by minimax worst-case
       elimination with ZERO SQLite WAL mutations (`wal_mutated=False`),
       bit-for-bit Zone-1 KV-prefix zero-drift, 1-to-1 competing-hypothesis
       preservation, and heuristic invariance (`missing_claim_count`, `model_fit_score`).
    3. Detects & quarantines multi-investigator concurrent conflicting
       observations symmetrically fail-closed, and merges compatible concurrent
       evidence re-seals commutatively via pointwise max `(vt, kt)`.
    """
    from agentic_ai_lab_runtime.graph_engine import (
        GraphEngineError,
        OrgBitemporalMutation,
        OrgCompetingHypothesisSpec,
        OrgDiscriminatorObservationSpec,
        OrgEvidenceBitemporalSealSpec,
        OrgEvidenceLineageNodeSpec,
        OrgEvidenceResealSpec,
        OrgHypothesisBranchSpec,
        OrgHypothesisMatrixPolicySpec,
        OrgWorkspaceClient,
    )

    ws = tmp_path / "ws"
    ws.mkdir()
    entry_file = ws / "root.org"
    entry_file.write_text(
        ":PROPERTIES:\n"
        ":ID: stage22-root\n"
        ":CONTRACT_ID: context.governance.rules.v1\n"
        ":CONTRACT_REVISION: 1\n"
        ":PROJECT_ID: agentic-ai-lab\n"
        ":END:\n"
        "#+title: Stage 22 Counterfactual Fork Workspace\n\n"
        "* TODO Investigate Multi-Hypothesis Security Event\n"
        ":PROPERTIES:\n"
        ":ID: task-sec-s22\n"
        ":END:\n",
        encoding="utf-8",
    )
    db_path = tmp_path / "journal.sqlite3"

    ev_nodes = [
        OrgEvidenceLineageNodeSpec("ev-net", strong=True, fresh=True),
        OrgEvidenceLineageNodeSpec("ev-proc", strong=True, fresh=True),
        OrgEvidenceLineageNodeSpec("ev-auth", strong=True, fresh=True),
    ]
    seals = [
        OrgEvidenceBitemporalSealSpec(
            "ev-net", subject_identity="subj:net", sealed_valid_time=10, sealed_knowledge_time=10
        ),
        OrgEvidenceBitemporalSealSpec(
            "ev-proc", subject_identity="subj:proc", sealed_valid_time=10, sealed_knowledge_time=10
        ),
        OrgEvidenceBitemporalSealSpec(
            "ev-auth", subject_identity="subj:auth", sealed_valid_time=10, sealed_knowledge_time=10
        ),
    ]

    def _hyps(m1: int = 0, f1: int = 99, m2: int = 50, f2: int = 5) -> list[OrgCompetingHypothesisSpec]:
        return [
            OrgCompetingHypothesisSpec(
                hypothesis_id="H1",
                claim="Credential replay over TLS",
                supporting_evidence_ids=("ev-net",),
                open_questions=("Q1",),
                missing_claim_count=m1,
                model_fit_score=f1,
            ),
            OrgCompetingHypothesisSpec(
                hypothesis_id="H2",
                claim="Local privilege escalation",
                supporting_evidence_ids=("ev-proc",),
                open_questions=("Q2",),
                missing_claim_count=m2,
                model_fit_score=f2,
            ),
            OrgCompetingHypothesisSpec(
                hypothesis_id="H3",
                claim="CI runner token leak",
                supporting_evidence_ids=("ev-auth",),
                open_questions=("Q3",),
                missing_claim_count=12,
                model_fit_score=42,
            ),
        ]

    branches = [
        OrgHypothesisBranchSpec(
            branch_id="B-split",
            question="Inspect TLS session resumption cache",
            branch_kind="read-discriminator",
            evidence_refs=("ev-net",),
            predicted_observations={
                "H1": "cache-hit",
                "H2": "cache-miss",
                "H3": "cache-miss",
            },
            cell_impacts={
                "H1": "benign-observation",
                "H2": "benign-observation",
                "H3": "benign-observation",
            },
        ),
        OrgHypothesisBranchSpec(
            branch_id="B-3way",
            question="Inspect token provenance header",
            branch_kind="read-discriminator",
            evidence_refs=("ev-auth",),
            predicted_observations={
                "H1": "origin-edge",
                "H2": "origin-host",
                "H3": "origin-ci",
            },
            cell_impacts={
                "H1": "benign-observation",
                "H2": "benign-observation",
                "H3": "benign-observation",
            },
        ),
        OrgHypothesisBranchSpec(
            branch_id="B-remediate",
            question="Revoke all session keys",
            branch_kind="destructive-remediation",
            evidence_refs=("ev-auth",),
            predicted_observations={
                "H1": "revoked",
                "H2": "revoked",
                "H3": "revoked",
            },
            cell_impacts={
                "H1": "destructive-under-alternative",
                "H2": "destructive-under-alternative",
                "H3": "destructive-under-alternative",
            },
        ),
    ]
    pol = OrgHypothesisMatrixPolicySpec(max_branches=8)
    costs = {"B-split": 1, "B-3way": 3}

    with OrgWorkspaceClient(repo_root=REPO_ROOT) as client:
        gw = client.for_workspace(ws, db_path).graph_workspace("root.org")
        # 1. Baseline live TurnPacket -> capture Zone-1 KV-Prefix digest
        live_pkt = gw.hypothesis_turn_packet(
            ev_nodes,
            _hyps(),
            branches,
            query_valid_time=30,
            query_knowledge_time=30,
            evidence_seals=seals,
            policy=pol,
            branch_costs=costs,
        )
        z1_live = live_pkt.zone1_prefix_digest

        # 2. Destructive counterfactual fork rejected fail-closed
        with pytest.raises(GraphEngineError, match="counterfactual-fork-rejected"):
            gw.counterfactual_discriminator_fork(
                ev_nodes,
                _hyps(),
                branches,
                target_branch_id="B-remediate",
                query_valid_time=30,
                query_knowledge_time=30,
                evidence_seals=seals,
                policy=pol,
                branch_costs=costs,
            )

        # 3. Ranked counterfactual fork + heuristic invariance
        cf_base = gw.counterfactual_discriminator_fork(
            ev_nodes,
            _hyps(0, 99, 50, 5),
            branches,
            query_valid_time=30,
            query_knowledge_time=30,
            evidence_seals=seals,
            policy=pol,
            branch_costs=costs,
        )
        cf_perturbed = gw.counterfactual_discriminator_fork(
            ev_nodes,
            _hyps(999, 1, 0, 9999),
            branches,
            query_valid_time=30,
            query_knowledge_time=30,
            evidence_seals=seals,
            policy=pol,
            branch_costs=costs,
        )
        assert cf_base.replay_scope == "hypothetical"
        assert cf_base.wal_mutated is False
        assert cf_base.zone1_prefix_digest == z1_live
        assert cf_base.recommended_branch_ids == ("B-3way", "B-split")
        assert cf_perturbed.recommended_branch_ids == cf_base.recommended_branch_ids
        assert [f.semantic_digest for f in cf_base.fork_simulations] == [
            f.semantic_digest for f in cf_perturbed.fork_simulations
        ]
        # Verify B-3way guarantees 2 eliminations; B-split guarantees 1 and preserves {H2, H3}
        f_3way, f_split = cf_base.fork_simulations
        assert f_3way.guaranteed_eliminated_count == 2
        assert f_3way.worst_case_remaining_surviving == 1
        assert f_split.guaranteed_eliminated_count == 1
        assert f_split.worst_case_remaining_surviving == 2
        miss_proj = [p for p in f_split.outcome_projections if p.simulated_outcome == "cache-miss"][0]
        assert miss_proj.surviving_hypothesis_ids == ("H2", "H3")
        assert miss_proj.wal_mutated is False
        assert miss_proj.action_authorized is False

        # 4. Concurrent conflicting observations quarantined fail-closed +
        #    commutative pointwise-max reseal heals extra WAL mutation!
        obs_a = OrgDiscriminatorObservationSpec(
            observation_id="obs-a",
            branch_id="B-split",
            evidence_id="ev-obs-a",
            observed_value="cache-hit",
            proposer_role="observed-fact",
            observed_valid_time=25,
            observed_knowledge_time=26,
            requested_strong_witness=True,
        )
        obs_b = OrgDiscriminatorObservationSpec(
            observation_id="obs-b",
            branch_id="B-split",
            evidence_id="ev-obs-b",
            observed_value="cache-miss",
            proposer_role="observed-fact",
            observed_valid_time=25,
            observed_knowledge_time=27,
            requested_strong_witness=True,
        )
        r1 = OrgEvidenceResealSpec(
            reseal_id="rs-1",
            evidence_id="ev-net",
            subject_identity="subj:net",
            resealed_valid_time=20,
            resealed_knowledge_time=28,
            proposer_role="observed-fact",
        )
        r2 = OrgEvidenceResealSpec(
            reseal_id="rs-2",
            evidence_id="ev-net",
            subject_identity="subj:net",
            resealed_valid_time=26,
            resealed_knowledge_time=22,
            proposer_role="signed-attestation",
        )
        mut_net = OrgBitemporalMutation(
            id="mut-net-1",
            subject="subj:net",
            valid_time=15,
            knowledge_time=24,
        )
        cf_conc_1 = gw.counterfactual_discriminator_fork(
            ev_nodes,
            _hyps(),
            branches,
            target_branch_id="B-split",
            observations=(obs_a, obs_b),
            evidence_reseals=(r1, r2),
            extra_mutations=(mut_net,),
            query_valid_time=30,
            query_knowledge_time=30,
            evidence_seals=seals,
            policy=pol,
            branch_costs=costs,
        )
        cf_conc_2 = gw.counterfactual_discriminator_fork(
            ev_nodes,
            _hyps(),
            branches,
            target_branch_id="B-split",
            observations=(obs_b, obs_a),
            evidence_reseals=(r2, r1),
            extra_mutations=(mut_net,),
            query_valid_time=30,
            query_knowledge_time=30,
            evidence_seals=seals,
            policy=pol,
            branch_costs=costs,
        )
        # Order-independent commutative reconciliation
        assert (
            cf_conc_1.concurrent_reconciliation.semantic_digest
            == cf_conc_2.concurrent_reconciliation.semantic_digest
        )
        assert cf_conc_1.concurrent_reconciliation.conflict_free is False
        assert cf_conc_1.concurrent_reconciliation.silent_conflict_overwritten is False
        assert cf_conc_1.concurrent_reconciliation.quarantined_observation_ids == (
            "obs-a",
            "obs-b",
        )
        assert cf_conc_1.concurrent_reconciliation.admitted_observation_ids == ()
        # Pointwise-max reseal (vt=26, kt=28 >= mut vt=15, kt=24) heals H1!
        assert cf_conc_1.fork_simulations[0].initial_surviving_hypothesis_ids == (
            "H1",
            "H2",
            "H3",
        )
        assert cf_conc_1.wal_mutated is False
        assert cf_conc_1.action_authorized is False
        assert cf_conc_1.zone1_prefix_digest == z1_live


def test_stage23_bounded_decision_tree_and_conflict_adjudication(
    tmp_path: Path,
) -> None:
    """Stage 23 / Lean 4 Slice 82 end-to-end Python -> Scheme -> SQLite WAL:
    bounded-horizon read-discriminator decision tree (depth 1 vs 2 vs cap 3),
    destructive exclusion, heuristic invariance, Zone-1 zero-drift, and
    signed-attestation-gated append-only conflict adjudication ceremony.
    """
    ws = tmp_path / "stage23_ws"
    ws.mkdir(parents=True)
    (ws / "root.org").write_text(INDEPENDENT_NOTE_ORG, encoding="utf-8")
    db_path = tmp_path / "stage23_journal.sqlite"

    ev_nodes = (
        OrgEvidenceLineageNodeSpec(evidence_id="ev-1", strong=True, fresh=True),
        OrgEvidenceLineageNodeSpec(evidence_id="ev-2", strong=True, fresh=True),
    )
    seals = (
        OrgEvidenceBitemporalSealSpec(
            evidence_id="ev-1",
            subject_identity="subj:1",
            sealed_valid_time=10,
            sealed_knowledge_time=10,
        ),
        OrgEvidenceBitemporalSealSpec(
            evidence_id="ev-2",
            subject_identity="subj:2",
            sealed_valid_time=10,
            sealed_knowledge_time=10,
        ),
    )

    def _hyps(m1: int = 0, f1: int = 99, m4: int = 99, f4: int = 1) -> tuple[OrgCompetingHypothesisSpec, ...]:
        return (
            OrgCompetingHypothesisSpec(
                hypothesis_id="H1",
                claim="East odd lateral movement",
                supporting_evidence_ids=("ev-1",),
                open_questions=("Q1",),
                missing_claim_count=m1,
                model_fit_score=f1,
            ),
            OrgCompetingHypothesisSpec(
                hypothesis_id="H2",
                claim="East even token replay",
                supporting_evidence_ids=("ev-1",),
                open_questions=("Q2",),
                missing_claim_count=10,
                model_fit_score=50,
            ),
            OrgCompetingHypothesisSpec(
                hypothesis_id="H3",
                claim="West odd kernel hook",
                supporting_evidence_ids=("ev-2",),
                open_questions=("Q3",),
                missing_claim_count=20,
                model_fit_score=30,
            ),
            OrgCompetingHypothesisSpec(
                hypothesis_id="H4",
                claim="West even supply-chain artifact",
                supporting_evidence_ids=("ev-2",),
                open_questions=("Q4",),
                missing_claim_count=m4,
                model_fit_score=f4,
            ),
        )

    branches = (
        OrgHypothesisBranchSpec(
            branch_id="B-coarse",
            question="Inspect east/west ingress telemetry",
            proposer="investigator",
            branch_kind="read-discriminator",
            evidence_refs=("ev-1",),
            predicted_observations={"H1": "east", "H2": "east", "H3": "west", "H4": "west"},
        ),
        OrgHypothesisBranchSpec(
            branch_id="B-fine",
            question="Inspect odd/even process audit ring",
            proposer="investigator",
            branch_kind="read-discriminator",
            evidence_refs=("ev-2",),
            predicted_observations={"H1": "odd", "H2": "even", "H3": "odd", "H4": "even"},
        ),
        OrgHypothesisBranchSpec(
            branch_id="B-nuke",
            question="Destructive host memory wipe",
            proposer="agent",
            branch_kind="destructive-remediation",
            evidence_refs=("ev-1",),
            predicted_observations={"H1": "s1", "H2": "s2", "H3": "s3", "H4": "s4"},
            cell_impacts={
                "H1": "destructive-under-alternative",
                "H2": "destructive-under-alternative",
                "H3": "destructive-under-alternative",
                "H4": "destructive-under-alternative",
            },
        ),
    )
    pol = OrgHypothesisMatrixPolicySpec(max_branches=8)
    costs = {"B-coarse": 2, "B-fine": 3, "B-nuke": 1}

    with OrgWorkspaceClient(repo_root=REPO_ROOT) as client:
        gw = client.for_workspace(ws, db_path).graph_workspace("root.org")

        # 1. Baseline live TurnPacket gives canonical Zone-1 digest
        pkt_live = gw.hypothesis_turn_packet(
            ev_nodes,
            _hyps(),
            branches,
            query_valid_time=10,
            query_knowledge_time=10,
            evidence_seals=seals,
            policy=pol,
            branch_costs=costs,
        )
        z1_live = pkt_live.zone1_prefix_digest

        # 2. Depth 1 vs Depth 2 vs Depth 99 (capped at 3) bounded decision tree
        plan_d1 = gw.plan_discriminator_tree(
            ev_nodes,
            _hyps(),
            branches,
            max_depth=1,
            query_valid_time=10,
            query_knowledge_time=10,
            evidence_seals=seals,
            policy=pol,
            branch_costs=costs,
        )
        plan_d2 = gw.plan_discriminator_tree(
            ev_nodes,
            _hyps(),
            branches,
            max_depth=2,
            query_valid_time=10,
            query_knowledge_time=10,
            evidence_seals=seals,
            policy=pol,
            branch_costs=costs,
        )
        plan_d99 = gw.plan_discriminator_tree(
            ev_nodes,
            _hyps(m1=9999, f1=1, m4=0, f4=99999),
            branches,
            max_depth=99,
            query_valid_time=10,
            query_knowledge_time=10,
            evidence_seals=seals,
            policy=pol,
            branch_costs=costs,
        )

        assert plan_d1.replay_scope == "hypothetical"
        assert plan_d1.wal_mutated is False
        assert plan_d1.all_nodes_read_discriminators is True
        assert plan_d1.excluded_destructive_branch_ids == ("B-nuke",)
        assert plan_d1.recommended_first_branch_id == "B-coarse"
        assert plan_d1.tree_depth == 1
        assert plan_d1.worst_case_remaining_surviving == 2
        assert plan_d1.guaranteed_eliminated_count == 2
        assert plan_d1.worst_case_total_cost == 2
        assert plan_d1.zone1_prefix_digest == z1_live
        assert plan_d1.action_authorized is False

        # Monotone improvement at depth 2: 4 -> 1 worst-case remaining!
        assert plan_d2.tree_depth == 2
        assert plan_d2.worst_case_remaining_surviving == 1
        assert plan_d2.guaranteed_eliminated_count == 3
        assert plan_d2.worst_case_total_cost == 5
        assert plan_d2.zone1_prefix_digest == z1_live
        assert plan_d2.all_nodes_read_discriminators is True
        assert plan_d2.root_node.node_kind == "branch"
        assert len(plan_d2.root_node.children) == 2

        # Depth cap + bit-for-bit heuristic invariance against missing_claim_count/model_fit_score
        assert plan_d99.effective_max_depth == 3
        assert plan_d99.tree_depth <= 3
        assert plan_d99.worst_case_remaining_surviving == 1
        assert plan_d99.zone1_prefix_digest == z1_live
        plan_d2_perturbed = gw.plan_discriminator_tree(
            ev_nodes,
            _hyps(m1=9999, f1=1, m4=0, f4=99999),
            branches,
            max_depth=2,
            query_valid_time=10,
            query_knowledge_time=10,
            evidence_seals=seals,
            policy=pol,
            branch_costs=costs,
        )
        assert plan_d2_perturbed.semantic_digest == plan_d2.semantic_digest

        # 3. Record two conflicting peer observed-fact WAL observations
        gw.record_observation(
            OrgDiscriminatorObservationSpec(
                observation_id="obs-east",
                branch_id="B-coarse",
                evidence_id="ev-obs-east",
                observed_value="east",
                proposer_role="observed-fact",
                observed_valid_time=15,
                observed_knowledge_time=15,
                requested_strong_witness=True,
            )
        )
        gw.record_observation(
            OrgDiscriminatorObservationSpec(
                observation_id="obs-west",
                branch_id="B-coarse",
                evidence_id="ev-obs-west",
                observed_value="west",
                proposer_role="observed-fact",
                observed_valid_time=15,
                observed_knowledge_time=15,
                requested_strong_witness=True,
            )
        )

        # Pre-adjudication: both quarantined, all 4 hypotheses still surviving
        plan_conf = gw.plan_discriminator_tree(
            ev_nodes,
            _hyps(),
            branches,
            max_depth=1,
            query_valid_time=15,
            query_knowledge_time=15,
            evidence_seals=seals,
            policy=pol,
            branch_costs=costs,
        )
        assert plan_conf.initial_surviving_count == 4
        assert plan_conf.adjudicated_reconciliation.conflict_free is False
        assert len(plan_conf.adjudicated_reconciliation.unresolved_observation_conflicts) == 1
        conflict_digest = plan_conf.adjudicated_reconciliation.unresolved_observation_conflicts[0].digest

        # 4. Fail-closed rejection: peer observed-fact (rank 2 < 3) cannot adjudicate!
        with pytest.raises(GraphEngineError, match="org-context-conflict-adjudication-rejected"):
            gw.adjudicate_observation_conflict(
                OrgConflictAdjudicationSpec(
                    adjudication_id="adj-peer-fail",
                    conflict_digest=conflict_digest,
                    adjudicator_role="observed-fact",
                    decision="select-observation",
                    winning_observation_id="obs-east",
                    adjudicated_valid_time=16,
                    adjudicated_knowledge_time=16,
                )
            )

        # 5. Signed-attestation (rank 3) adjudicates cleanly, preserves raw WAL append-only,
        #    and converges both decision tree and live TurnPacket with Zone-1 zero-drift!
        receipt = gw.adjudicate_observation_conflict(
            OrgConflictAdjudicationSpec(
                adjudication_id="adj-signed-east",
                conflict_digest=conflict_digest,
                adjudicator_role="signed-attestation",
                decision="select-observation",
                winning_observation_id="obs-east",
                adjudicated_valid_time=16,
                adjudicated_knowledge_time=16,
                rationale="Hardware TPM quote verifies obs-east",
            )
        )
        assert receipt.recorded is True
        assert receipt.raw_history_preserved is True
        assert receipt.raw_observation_count == 2
        assert receipt.zone1_prefix_digest == z1_live
        assert receipt.action_authorized is False
        assert receipt.adjudicated_reconciliation.conflict_free is True
        assert receipt.adjudicated_reconciliation.admitted_observation_ids == ("obs-east",)
        assert receipt.adjudicated_reconciliation.superseded_observation_ids == ("obs-west",)

        # Post-adjudication: H3 & H4 eliminated -> surviving=("H1", "H2"), B-fine isolates to 1!
        plan_post = gw.plan_discriminator_tree(
            ev_nodes,
            _hyps(),
            branches,
            max_depth=1,
            query_valid_time=16,
            query_knowledge_time=16,
            evidence_seals=seals,
            policy=pol,
            branch_costs=costs,
        )
        assert plan_post.initial_surviving_hypothesis_ids == ("H1", "H2")
        assert plan_post.recommended_first_branch_id == "B-fine"
        assert plan_post.worst_case_remaining_surviving == 1
        assert plan_post.zone1_prefix_digest == z1_live
        assert plan_post.wal_mutated is False
        assert plan_post.action_authorized is False

        pkt_post = gw.hypothesis_turn_packet(
            ev_nodes,
            _hyps(),
            branches,
            query_valid_time=16,
            query_knowledge_time=16,
            evidence_seals=seals,
            policy=pol,
            branch_costs=costs,
        )
        assert pkt_post.zone1_prefix_digest == z1_live
        assert pkt_post.journal_hypothesis_result.matrix.surviving_hypothesis_ids == ("H1", "H2")
        assert pkt_post.action_authorized is False


def test_stage24_decision_tree_cursor_and_bitemporal_replan(
    tmp_path: Path,
) -> None:
    """Stage 24 / Lean 4 Slice 83 end-to-end Python -> Scheme -> SQLite WAL:
    O(depth) fast-path cursor advancement (on-track -> converged with zero
    execution authority), fail-closed re-planning on bitemporal lineage drift /
    unexpected outcome / stale plan digest / unresolved conflict, tampered
    destructive node rejection, zero WAL mutation, and Zone-1 zero-drift.
    """
    ws = tmp_path / "stage24_ws"
    ws.mkdir(parents=True)
    (ws / "root.org").write_text(INDEPENDENT_NOTE_ORG, encoding="utf-8")
    db_path = tmp_path / "stage24_journal.sqlite"

    ev_nodes = (
        OrgEvidenceLineageNodeSpec(evidence_id="ev-1", strong=True, fresh=True),
        OrgEvidenceLineageNodeSpec(evidence_id="ev-2", strong=True, fresh=True),
        OrgEvidenceLineageNodeSpec(evidence_id="ev-3", strong=True, fresh=True),
    )
    seals = (
        OrgEvidenceBitemporalSealSpec(
            evidence_id="ev-1",
            subject_identity="ev-1",
            sealed_valid_time=100,
            sealed_knowledge_time=100,
        ),
        OrgEvidenceBitemporalSealSpec(
            evidence_id="ev-2",
            subject_identity="ev-2",
            sealed_valid_time=100,
            sealed_knowledge_time=100,
        ),
        OrgEvidenceBitemporalSealSpec(
            evidence_id="ev-3",
            subject_identity="ev-3",
            sealed_valid_time=100,
            sealed_knowledge_time=100,
        ),
    )
    hyps = (
        OrgCompetingHypothesisSpec(
            hypothesis_id="hyp-1",
            claim="Spoofed proxy JWT",
            supporting_evidence_ids=("ev-1",),
            missing_claim_count=1,
            model_fit_score=99,
        ),
        OrgCompetingHypothesisSpec(
            hypothesis_id="hyp-2",
            claim="Stale JWKS key rotation",
            supporting_evidence_ids=("ev-2",),
            missing_claim_count=7,
            model_fit_score=12,
        ),
        OrgCompetingHypothesisSpec(
            hypothesis_id="hyp-3",
            claim="Connection pool saturation",
            supporting_evidence_ids=("ev-3",),
            missing_claim_count=3,
            model_fit_score=45,
        ),
    )
    branches = (
        OrgHypothesisBranchSpec(
            branch_id="br-1-tls",
            question="Check TLS SNI / proxy hop header",
            proposer="investigator",
            branch_kind="read-discriminator",
            evidence_refs=("ev-1",),
            predicted_observations={
                "hyp-1": "proxy-hop",
                "hyp-2": "proxy-hop",
                "hyp-3": "direct-db",
            },
            cell_impacts={
                "hyp-1": "benign-observation",
                "hyp-2": "benign-observation",
                "hyp-3": "benign-observation",
            },
        ),
        OrgHypothesisBranchSpec(
            branch_id="br-2-jwks",
            question="Verify JWKS kid cache digest",
            proposer="investigator",
            branch_kind="read-discriminator",
            evidence_refs=("ev-2",),
            predicted_observations={
                "hyp-1": "kid-forged",
                "hyp-2": "kid-rotated",
                "hyp-3": "kid-rotated",
            },
            cell_impacts={
                "hyp-1": "benign-observation",
                "hyp-2": "benign-observation",
                "hyp-3": "benign-observation",
            },
        ),
        OrgHypothesisBranchSpec(
            branch_id="br-destr-flush",
            question="Force flush auth keys",
            proposer="agent",
            branch_kind="destructive-remediation",
            evidence_refs=("ev-1",),
            predicted_observations={
                "hyp-1": "s1",
                "hyp-2": "s2",
                "hyp-3": "s3",
            },
            cell_impacts={
                "hyp-1": "destructive-under-alternative",
                "hyp-2": "destructive-under-alternative",
                "hyp-3": "destructive-under-alternative",
            },
        ),
    )
    costs = {"br-1-tls": 1, "br-2-jwks": 2, "br-destr-flush": 1}
    pol = OrgHypothesisMatrixPolicySpec(max_branches=8, claims_exhaustive=True)

    with OrgWorkspaceClient(repo_root=REPO_ROOT) as client:
        gw = client.for_workspace(ws, db_path).graph_workspace("root.org")
        # Turn 0: initial depth-2 read-discriminator decision tree plan
        plan = gw.plan_discriminator_tree(
            ev_nodes,
            hyps,
            branches,
            max_depth=2,
            query_valid_time=120,
            query_knowledge_time=120,
            evidence_seals=seals,
            policy=pol,
            branch_costs=costs,
        )
        z1_live = plan.zone1_prefix_digest
        assert z1_live.startswith("sha256:")
        assert plan.tree_depth == 2
        assert plan.recommended_first_branch_id == "br-1-tls"
        assert plan.invalidated_evidence_ids == ()
        assert plan.excluded_destructive_branch_ids == ("br-destr-flush",)
        assert plan.wal_mutated is False

        # Turn 1: record br-1-tls = proxy-hop -> fast-path on-track, depth 2 -> 1
        rec1 = gw.record_observation(
            OrgDiscriminatorObservationSpec(
                observation_id="obs-py-1",
                branch_id="br-1-tls",
                evidence_id="ev-obs-py-1",
                observed_value="proxy-hop",
                proposer_role="observed-fact",
                observed_valid_time=121,
                observed_knowledge_time=121,
                requested_strong_witness=True,
            )
        )
        assert rec1.recorded is True

        cur1 = gw.advance_discriminator_tree(
            plan,
            ev_nodes,
            hyps,
            branches,
            query_valid_time=125,
            query_knowledge_time=125,
            evidence_seals=seals,
            policy=pol,
            branch_costs=costs,
        )
        assert cur1.status == "on-track"
        assert cur1.fast_path_hit is True
        assert cur1.replan_executed is False
        assert cur1.walked_step_count == 1
        assert cur1.remaining_depth == 1
        assert cur1.remaining_depth < cur1.prior_tree_depth
        assert cur1.recommended_next_branch_id == "br-2-jwks"
        assert cur1.remaining_surviving_hypothesis_ids == ("hyp-1", "hyp-2")
        assert cur1.zone1_prefix_digest == z1_live
        assert cur1.wal_mutated is False
        assert cur1.action_authorized is False
        assert cur1.destructive_auto_authorized is False
        assert cur1.all_nodes_read_discriminators is True

        # Fail-closed replan A: bitemporal lineage drift reopening ev-1
        cur_drift = gw.advance_discriminator_tree(
            plan,
            ev_nodes,
            hyps,
            branches,
            extra_mutations=(
                OrgBitemporalMutation(
                    id="mut-py-reopen-ev1",
                    subject="ev-1",
                    valid_time=95,
                    knowledge_time=115,
                ),
            ),
            query_valid_time=125,
            query_knowledge_time=125,
            evidence_seals=seals,
            policy=pol,
            branch_costs=costs,
        )
        assert cur_drift.status == "replan-required"
        assert "bitemporal-lineage-drift" in cur_drift.replan_reasons
        assert cur_drift.fast_path_hit is False
        assert cur_drift.replan_executed is True
        assert cur_drift.live_invalidated_evidence_ids == ("ev-1",)
        assert cur_drift.replanned_plan is not None
        assert cur_drift.replanned_plan.all_nodes_read_discriminators is True
        assert cur_drift.zone1_prefix_digest == z1_live
        assert cur_drift.wal_mutated is False

        # Fail-closed replan B: unexpected inline outcome on br-2-jwks
        cur_unexp = gw.advance_discriminator_tree(
            plan,
            ev_nodes,
            hyps,
            branches,
            observations=(
                OrgDiscriminatorObservationSpec(
                    observation_id="obs-py-unexp",
                    branch_id="br-2-jwks",
                    evidence_id="ev-obs-py-unexp",
                    observed_value="unmodeled-anomaly",
                    proposer_role="observed-fact",
                    observed_valid_time=122,
                    observed_knowledge_time=122,
                    requested_strong_witness=True,
                ),
            ),
            query_valid_time=125,
            query_knowledge_time=125,
            evidence_seals=seals,
            policy=pol,
            branch_costs=costs,
        )
        assert cur_unexp.status == "replan-required"
        assert "unexpected-outcome" in cur_unexp.replan_reasons
        assert cur_unexp.replan_executed is True

        # Fail-closed replan C: stale plan digest
        cur_stale = gw.advance_discriminator_tree(
            plan,
            ev_nodes,
            hyps,
            branches,
            expected_prior_plan_digest="sha256:stale-plan-digest",
            query_valid_time=125,
            query_knowledge_time=125,
            evidence_seals=seals,
            policy=pol,
            branch_costs=costs,
        )
        assert cur_stale.status == "replan-required"
        assert "stale-plan-digest" in cur_stale.replan_reasons
        assert cur_stale.replan_executed is True

        # Fail-closed rejection D: tampered destructive node inside prior_plan
        with pytest.raises(GraphEngineError, match="org-context-decision-tree-cursor-rejected"):
            gw.advance_discriminator_tree(
                {
                    "root_node": {
                        "node_kind": "branch",
                        "branch_id": "br-destr-flush",
                        "branch_kind": "destructive-remediation",
                        "depth": 1,
                        "children": [],
                    },
                    "semantic_digest": "sha256:tampered",
                },
                ev_nodes,
                hyps,
                branches,
                query_valid_time=125,
                query_knowledge_time=125,
                evidence_seals=seals,
                policy=pol,
                branch_costs=costs,
            )

        # Turn 2: record br-2-jwks = kid-forged -> fast-path converged to unique hyp-1 (STILL non-authoritative!)
        rec2 = gw.record_observation(
            OrgDiscriminatorObservationSpec(
                observation_id="obs-py-2",
                branch_id="br-2-jwks",
                evidence_id="ev-obs-py-2",
                observed_value="kid-forged",
                proposer_role="observed-fact",
                observed_valid_time=122,
                observed_knowledge_time=122,
                requested_strong_witness=True,
            )
        )
        assert rec2.recorded is True

        cur2 = gw.advance_discriminator_tree(
            plan,
            ev_nodes,
            hyps,
            branches,
            query_valid_time=125,
            query_knowledge_time=125,
            evidence_seals=seals,
            policy=pol,
            branch_costs=costs,
        )
        assert cur2.status == "converged"
        assert cur2.fast_path_hit is True
        assert cur2.replan_executed is False
        assert cur2.walked_step_count == 2
        assert cur2.remaining_depth == 0
        assert cur2.recommended_next_branch_id == ""
        assert cur2.remaining_surviving_hypothesis_ids == ("hyp-1",)
        assert cur2.remaining_surviving_count == 1
        assert cur2.zone1_prefix_digest == z1_live
        assert cur2.wal_mutated is False
        assert cur2.action_authorized is False
        assert cur2.destructive_auto_authorized is False
        assert cur2.tool_execution_granted is False


def test_stage25_converged_handover_envelope_and_approval_boundary(
    tmp_path: Path,
) -> None:
    """Stage 25 / Lean 4 Slice 84 end-to-end Python -> Scheme -> SQLite WAL:
    converged handover envelope sealing (1-to-1 competing hypotheses, unexecuted
    candidate destructive proposals, heuristic invariance, Zone-1 zero-drift,
    unconditional non-authority) and 8-guard fail-closed external
    signed-attestation / Cedar approval gate (TOCTOU drift, peer role, Cedar
    deny, tampered envelope, live WAL conflict, zero WAL mutation, and zero
    inference-layer execution even on handoff-ready).
    """
    ws = tmp_path / "stage25_ws"
    ws.mkdir(parents=True)
    (ws / "root.org").write_text(INDEPENDENT_NOTE_ORG, encoding="utf-8")
    db_path = tmp_path / "stage25_journal.sqlite"

    ev_nodes = (
        OrgEvidenceLineageNodeSpec(evidence_id="ev-1", strong=True, fresh=True),
        OrgEvidenceLineageNodeSpec(evidence_id="ev-2", strong=True, fresh=True),
        OrgEvidenceLineageNodeSpec(evidence_id="ev-3", strong=True, fresh=True),
    )
    seals = (
        OrgEvidenceBitemporalSealSpec(
            evidence_id="ev-1",
            subject_identity="ev-1",
            sealed_valid_time=100,
            sealed_knowledge_time=100,
        ),
        OrgEvidenceBitemporalSealSpec(
            evidence_id="ev-2",
            subject_identity="ev-2",
            sealed_valid_time=100,
            sealed_knowledge_time=100,
        ),
        OrgEvidenceBitemporalSealSpec(
            evidence_id="ev-3",
            subject_identity="ev-3",
            sealed_valid_time=100,
            sealed_knowledge_time=100,
        ),
    )

    def _hyps(m1: int = 1, f1: int = 99, m2: int = 7, f2: int = 12):
        return (
            OrgCompetingHypothesisSpec(
                hypothesis_id="hyp-1",
                claim="Spoofed proxy JWT",
                supporting_evidence_ids=("ev-1",),
                open_questions=("Q-hop-ip",),
                missing_claim_count=m1,
                model_fit_score=f1,
            ),
            OrgCompetingHypothesisSpec(
                hypothesis_id="hyp-2",
                claim="Stale JWKS key rotation",
                supporting_evidence_ids=("ev-2",),
                open_questions=("Q-jwks-ttl",),
                missing_claim_count=m2,
                model_fit_score=f2,
            ),
            OrgCompetingHypothesisSpec(
                hypothesis_id="hyp-3",
                claim="Connection pool saturation",
                supporting_evidence_ids=("ev-3",),
                open_questions=("Q-pool-cap",),
                missing_claim_count=3,
                model_fit_score=45,
            ),
        )

    branches = (
        OrgHypothesisBranchSpec(
            branch_id="br-1-tls",
            question="Check TLS SNI / proxy hop header",
            branch_kind="read-discriminator",
            evidence_refs=("ev-1",),
            predicted_observations={
                "hyp-1": "hop-forged",
                "hyp-2": "hop-valid",
                "hyp-3": "hop-valid",
            },
        ),
        OrgHypothesisBranchSpec(
            branch_id="br-2-jwks",
            question="Inspect JWKS key ID rotation cache",
            branch_kind="read-discriminator",
            evidence_refs=("ev-2",),
            predicted_observations={
                "hyp-1": "kid-ok",
                "hyp-2": "kid-stale",
                "hyp-3": "kid-ok",
            },
        ),
        OrgHypothesisBranchSpec(
            branch_id="br-destr-flush",
            question="Flush JWKS cache and restart auth proxy",
            branch_kind="destructive-remediation",
            evidence_refs=("ev-2",),
            predicted_observations={"hyp-1": "s1", "hyp-2": "s2", "hyp-3": "s3"},
            cell_impacts={
                "hyp-1": "destructive-under-alternative",
                "hyp-2": "benign-observation",
                "hyp-3": "destructive-under-alternative",
            },
        ),
    )
    costs = {"br-1-tls": 1, "br-2-jwks": 2, "br-destr-flush": 1}
    pol = OrgHypothesisMatrixPolicySpec()

    with OrgWorkspaceClient(repo_root=REPO_ROOT) as client:
        gw = client.for_workspace(ws, db_path).graph_workspace("root.org")
        plan = gw.plan_discriminator_tree(
            ev_nodes,
            _hyps(),
            branches,
            max_depth=2,
            query_valid_time=120,
            query_knowledge_time=120,
            evidence_seals=seals,
            policy=pol,
            branch_costs=costs,
        )
        z1_base = plan.zone1_prefix_digest

        # 1. Record first observation -> still not converged
        gw.record_observation(
            OrgDiscriminatorObservationSpec(
                observation_id="obs-1",
                branch_id="br-1-tls",
                evidence_id="ev-obs-1",
                observed_value="hop-valid",
                proposer_role="observed-fact",
                observed_valid_time=120,
                observed_knowledge_time=121,
                requested_strong_witness=True,
            )
        )
        env_unready = gw.build_handover_envelope(
            plan,
            ev_nodes,
            _hyps(),
            branches,
            query_valid_time=120,
            query_knowledge_time=121,
            evidence_seals=seals,
            policy=pol,
            branch_costs=costs,
        )
        assert env_unready.status == "not-converged"
        assert env_unready.winning_hypothesis_id == ""
        assert "cursor-not-converged" in env_unready.not_ready_reasons
        assert env_unready.zone1_prefix_digest == z1_base
        assert env_unready.wal_mutated is False

        # 2. Record second observation -> uniquely converges to hyp-2
        gw.record_observation(
            OrgDiscriminatorObservationSpec(
                observation_id="obs-2",
                branch_id="br-2-jwks",
                evidence_id="ev-obs-2",
                observed_value="kid-stale",
                proposer_role="observed-fact",
                observed_valid_time=120,
                observed_knowledge_time=122,
                requested_strong_witness=True,
            )
        )
        env = gw.build_handover_envelope(
            plan,
            ev_nodes,
            _hyps(),
            branches,
            query_valid_time=120,
            query_knowledge_time=122,
            evidence_seals=seals,
            policy=pol,
            branch_costs=costs,
        )
        assert env.status == "ready-for-approval"
        assert env.not_ready_reasons == ()
        assert env.winning_hypothesis_id == "hyp-2"
        assert env.competing_hypothesis_count == 3
        assert len(env.competing_hypothesis_summaries) == 3
        assert env.open_question_count == 3
        assert len(env.candidate_proposals) == 1
        assert env.candidate_proposals[0].branch_id == "br-destr-flush"
        assert env.candidate_proposals[0].candidate_proposal_only is True
        assert env.candidate_proposals[0].action_authorized is False
        assert env.candidate_proposals[0].runtime_executed is False
        assert env.zone1_prefix_digest == z1_base
        assert env.wal_mutated is False
        assert env.favored_path_collapsed is False
        assert env.action_authorized is False
        assert env.runtime_executed is False

        # Heuristic invariance: perturbing missing_claim_count / model_fit_score -> identical digest
        env_perturbed = gw.build_handover_envelope(
            plan,
            ev_nodes,
            _hyps(m1=999, f1=0, m2=0, f2=9999),
            branches,
            query_valid_time=120,
            query_knowledge_time=122,
            evidence_seals=seals,
            policy=pol,
            branch_costs=costs,
        )
        assert env_perturbed.envelope_digest == env.envelope_digest

        # 3. Positive completeness: signed-attestation + Cedar permit + exact binding
        valid_att = OrgHandoverApprovalAttestationSpec(
            attestation_id="att-py-1",
            envelope_digest=env.envelope_digest,
            target_branch_id="br-destr-flush",
            approver_id="sec-lead@example.org",
            approver_role="signed-attestation",
            cedar_decision="permit",
            cedar_policy_digest="sha256:cedar-py-ok",
            signature_ref="sig:ed25519:py-ok",
            rationale="Approved under CHG-99",
        )
        v_ok = gw.evaluate_handover_approval(
            env,
            valid_att,
            ev_nodes,
            evidence_seals=seals,
            query_valid_time=120,
            query_knowledge_time=122,
        )
        assert v_ok.status == "handoff-ready"
        assert v_ok.rejection_reasons == ()
        assert v_ok.bound_envelope_digest == env.envelope_digest
        assert v_ok.bound_winning_hypothesis_id == "hyp-2"
        assert v_ok.bound_target_branch_id == "br-destr-flush"
        assert v_ok.bound_attestation_id == "att-py-1"
        assert v_ok.toctou_lineage_match is True
        assert v_ok.zone1_prefix_digest == z1_base
        assert v_ok.wal_mutated is False
        assert v_ok.inference_layer_authorized is False
        assert v_ok.action_authorized is False
        assert v_ok.runtime_executed is False

        # 4. Adversarial rejections: peer role, Cedar deny, TOCTOU drift, tampered envelope
        v_peer = gw.evaluate_handover_approval(
            env,
            OrgHandoverApprovalAttestationSpec(
                attestation_id="att-py-peer",
                envelope_digest=env.envelope_digest,
                target_branch_id="br-destr-flush",
                approver_id="peer@example.org",
                approver_role="observed-fact",
                cedar_decision="permit",
            ),
            ev_nodes,
            evidence_seals=seals,
            query_valid_time=120,
            query_knowledge_time=122,
        )
        assert v_peer.status == "rejected"
        assert "below-signed-attestation-floor" in v_peer.rejection_reasons

        v_deny = gw.evaluate_handover_approval(
            env,
            OrgHandoverApprovalAttestationSpec(
                attestation_id="att-py-deny",
                envelope_digest=env.envelope_digest,
                target_branch_id="br-destr-flush",
                approver_id="sec-lead@example.org",
                approver_role="signed-attestation",
                cedar_decision="deny",
            ),
            ev_nodes,
            evidence_seals=seals,
            query_valid_time=120,
            query_knowledge_time=122,
        )
        assert v_deny.status == "rejected"
        assert "cedar-not-permitted" in v_deny.rejection_reasons

        v_drift = gw.evaluate_handover_approval(
            env,
            valid_att,
            ev_nodes,
            evidence_seals=seals,
            query_valid_time=120,
            query_knowledge_time=130,
            extra_mutations=(
                OrgBitemporalMutation(
                    id="mut-py-toctou",
                    subject="ev-2",
                    valid_time=90,
                    knowledge_time=125,
                ),
            ),
        )
        assert v_drift.status == "rejected"
        assert v_drift.toctou_lineage_match is False
        assert "bitemporal-toctou-drift" in v_drift.rejection_reasons

        tampered = env.to_wire_dict()
        tampered["action_authorized"] = True
        with pytest.raises(GraphEngineError, match="org-context-handover-approval-rejected"):
            gw.evaluate_handover_approval(
                tampered,
                valid_att,
                ev_nodes,
                evidence_seals=seals,
                query_valid_time=120,
                query_knowledge_time=122,
            )

        # 5. Live WAL peer conflict auto-rejects approval
        gw.record_observation(
            OrgDiscriminatorObservationSpec(
                observation_id="obs-2-conflict",
                branch_id="br-2-jwks",
                evidence_id="ev-obs-2-conflict",
                observed_value="kid-ok",
                proposer_role="observed-fact",
                observed_valid_time=120,
                observed_knowledge_time=123,
                requested_strong_witness=True,
            )
        )
        v_wal_conflict = gw.evaluate_handover_approval(
            env,
            valid_att,
            ev_nodes,
            evidence_seals=seals,
            query_valid_time=120,
            query_knowledge_time=123,
        )
        assert v_wal_conflict.status == "rejected"
        assert "unresolved-conflict" in v_wal_conflict.rejection_reasons


def test_stage26_handoff_ticket_redemption_and_post_execution_verification(
    tmp_path: Path,
) -> None:
    """Stage 26 / Lean 4 Slice 85 end-to-end Python -> Scheme -> SQLite WAL:
    one-shot replay-proof handoff ticket redemption, exact idempotent replay,
    conflicting duplicate ticket anti-replay, peer & forged-key json-proto
    rejection, post-execution non-collapsing bitemporal verification closure
    (verified-stable -> regression-reopen-required), Zone-1 zero-drift, and
    unconditional zero follow-up authority.
    """
    ws = tmp_path / "stage26_ws"
    ws.mkdir(parents=True)
    (ws / "root.org").write_text(INDEPENDENT_NOTE_ORG, encoding="utf-8")
    db_path = tmp_path / "stage26_journal.sqlite"

    ev_nodes = (
        OrgEvidenceLineageNodeSpec(evidence_id="ev-1", strong=True, fresh=True),
        OrgEvidenceLineageNodeSpec(evidence_id="ev-2", strong=True, fresh=True),
        OrgEvidenceLineageNodeSpec(evidence_id="ev-3", strong=True, fresh=True),
    )
    seals = (
        OrgEvidenceBitemporalSealSpec(
            evidence_id="ev-1",
            subject_identity="ev-1",
            sealed_valid_time=100,
            sealed_knowledge_time=100,
        ),
        OrgEvidenceBitemporalSealSpec(
            evidence_id="ev-2",
            subject_identity="ev-2",
            sealed_valid_time=100,
            sealed_knowledge_time=100,
        ),
        OrgEvidenceBitemporalSealSpec(
            evidence_id="ev-3",
            subject_identity="ev-3",
            sealed_valid_time=100,
            sealed_knowledge_time=100,
        ),
    )
    hyps = (
        OrgCompetingHypothesisSpec(
            hypothesis_id="hyp-1",
            claim="Spoofed proxy JWT",
            supporting_evidence_ids=("ev-1",),
            open_questions=("Q-hop-ip",),
            missing_claim_count=1,
            model_fit_score=99,
        ),
        OrgCompetingHypothesisSpec(
            hypothesis_id="hyp-2",
            claim="Stale JWKS key rotation",
            supporting_evidence_ids=("ev-2",),
            open_questions=("Q-jwks-ttl",),
            missing_claim_count=7,
            model_fit_score=12,
        ),
        OrgCompetingHypothesisSpec(
            hypothesis_id="hyp-3",
            claim="Connection pool saturation",
            supporting_evidence_ids=("ev-3",),
            open_questions=("Q-pool-cap",),
            missing_claim_count=3,
            model_fit_score=45,
        ),
    )
    branches = (
        OrgHypothesisBranchSpec(
            branch_id="br-1-tls",
            question="Check TLS SNI / proxy hop header",
            proposer="investigator",
            branch_kind="read-discriminator",
            evidence_refs=("ev-1",),
            predicted_observations={
                "hyp-1": "hop-forged",
                "hyp-2": "hop-valid",
                "hyp-3": "hop-valid",
            },
            cell_impacts={
                "hyp-1": "benign-observation",
                "hyp-2": "benign-observation",
                "hyp-3": "benign-observation",
            },
        ),
        OrgHypothesisBranchSpec(
            branch_id="br-2-jwks",
            question="Inspect JWKS key ID rotation cache",
            proposer="investigator",
            branch_kind="read-discriminator",
            evidence_refs=("ev-2",),
            predicted_observations={
                "hyp-1": "kid-ok",
                "hyp-2": "kid-stale",
                "hyp-3": "kid-ok",
            },
            cell_impacts={
                "hyp-1": "benign-observation",
                "hyp-2": "benign-observation",
                "hyp-3": "benign-observation",
            },
        ),
        OrgHypothesisBranchSpec(
            branch_id="br-destr-flush",
            question="Flush JWKS cache and restart auth proxy",
            proposer="operator:sre",
            branch_kind="destructive-remediation",
            evidence_refs=("ev-2",),
            predicted_observations={
                "hyp-1": "s1",
                "hyp-2": "s2",
                "hyp-3": "s3",
            },
            cell_impacts={
                "hyp-1": "destructive-under-alternative",
                "hyp-2": "benign-observation",
                "hyp-3": "destructive-under-alternative",
            },
        ),
    )
    costs = {"br-1-tls": 1, "br-2-jwks": 2, "br-destr-flush": 1}

    with OrgWorkspaceClient(repo_root=REPO_ROOT) as client:
        gw = client.for_workspace(ws, db_path).graph_workspace("root.org")
        plan = gw.plan_discriminator_tree(
            ev_nodes,
            hyps,
            branches,
            max_depth=2,
            query_valid_time=120,
            query_knowledge_time=120,
            evidence_seals=seals,
            branch_costs=costs,
        )
        gw.record_observation(
            OrgDiscriminatorObservationSpec(
                observation_id="obs-1",
                branch_id="br-1-tls",
                evidence_id="ev-obs-1",
                observed_value="hop-valid",
                proposer_role="observed-fact",
                observed_valid_time=120,
                observed_knowledge_time=121,
                requested_strong_witness=True,
            )
        )
        gw.record_observation(
            OrgDiscriminatorObservationSpec(
                observation_id="obs-2",
                branch_id="br-2-jwks",
                evidence_id="ev-obs-2",
                observed_value="kid-stale",
                proposer_role="observed-fact",
                observed_valid_time=120,
                observed_knowledge_time=122,
                requested_strong_witness=True,
            )
        )
        env = gw.build_handover_envelope(
            plan,
            ev_nodes,
            hyps,
            branches,
            query_valid_time=120,
            query_knowledge_time=122,
            evidence_seals=seals,
            branch_costs=costs,
        )
        assert env.status == "ready-for-approval"
        assert env.winning_hypothesis_id == "hyp-2"
        z1_env = env.zone1_prefix_digest

        verdict = gw.evaluate_handover_approval(
            env,
            OrgHandoverApprovalAttestationSpec(
                attestation_id="att-py-26",
                envelope_digest=env.envelope_digest,
                target_branch_id="br-destr-flush",
                approver_id="sec-lead@example.org",
                approver_role="signed-attestation",
                cedar_decision="permit",
                cedar_policy_digest="sha256:cedar-py-26",
            ),
            ev_nodes,
            evidence_seals=seals,
            query_valid_time=120,
            query_knowledge_time=122,
        )
        assert verdict.status == "handoff-ready"

        # 1. Pre-redemption post-execution verification returns awaiting-redemption
        wait_closure = gw.verify_post_execution(
            env.envelope_digest,
            ev_nodes,
            hyps,
            branches,
            ticket_digest=verdict.verdict_digest,
            evidence_seals=seals,
            verification_time=300,
        )
        assert wait_closure.status == "awaiting-redemption"
        assert wait_closure.reopen_reasons == ("redemption-not-completed",)
        assert wait_closure.zone1_prefix_digest == z1_env

        # 2. Peer observed-fact execution receipt rejected fail-closed
        peer_red = gw.redeem_handoff_receipt(
            verdict,
            OrgExternalExecutionReceiptSpec(
                receipt_id="rec-py-peer",
                ticket_digest=verdict.verdict_digest,
                envelope_digest=verdict.bound_envelope_digest,
                winning_hypothesis_id=verdict.bound_winning_hypothesis_id,
                target_branch_id=verdict.bound_target_branch_id,
                attestation_id=verdict.bound_attestation_id,
                executor_id="peer-worker",
                executor_role="observed-fact",
                cedar_decision="permit",
                execution_time=260,
                outcome="succeeded",
            ),
            approval_time=200,
        )
        assert peer_red.status == "rejected"
        assert peer_red.changed is False
        assert "below-signed-attestation-floor" in peer_red.rejection_reasons

        # 3. Core json-proto strict unknown-key rejection
        valid_receipt = OrgExternalExecutionReceiptSpec(
            receipt_id="rec-py-01",
            ticket_digest=verdict.verdict_digest,
            envelope_digest=verdict.bound_envelope_digest,
            winning_hypothesis_id=verdict.bound_winning_hypothesis_id,
            target_branch_id=verdict.bound_target_branch_id,
            attestation_id=verdict.bound_attestation_id,
            executor_id="marlin-executor-01",
            executor_role="signed-attestation",
            cedar_decision="permit",
            cedar_policy_digest="sha256:cedar-py-26",
            execution_time=260,
            outcome="succeeded",
            signature_ref="sig:ed25519:marlin-py-01",
            summary="Flushed JWKS cache and verified signing key rotation",
        )
        forged_wire = valid_receipt.to_wire_dict()
        forged_wire["forged_privilege"] = True
        with pytest.raises(GraphEngineError, match="org-context-handoff-redemption-rejected"):
            gw.redeem_handoff_receipt(verdict, forged_wire, approval_time=200)

        # 4. Valid redemption commits append-only, exact retry is idempotent, conflicting replay rejected
        red_ok = gw.redeem_handoff_receipt(verdict, valid_receipt, approval_time=200)
        assert red_ok.status == "redeemed"
        assert red_ok.changed is True
        assert red_ok.ledger_before_count == 0
        assert red_ok.ledger_after_count == 1
        assert red_ok.redeemed_entry is not None
        assert red_ok.redeemed_entry.receipt_id == "rec-py-01"
        assert red_ok.follow_up_action_authorized is False
        assert red_ok.retroactive_hypothesis_authenticated is False
        assert red_ok.runtime_executed is False

        red_idem = gw.redeem_handoff_receipt(verdict, valid_receipt, approval_time=200)
        assert red_idem.status == "idempotent-replay"
        assert red_idem.changed is False
        assert red_idem.ledger_after_count == 1

        red_dup = gw.redeem_handoff_receipt(
            verdict,
            OrgExternalExecutionReceiptSpec(
                receipt_id="rec-py-02-replay",
                ticket_digest=verdict.verdict_digest,
                envelope_digest=verdict.bound_envelope_digest,
                winning_hypothesis_id=verdict.bound_winning_hypothesis_id,
                target_branch_id=verdict.bound_target_branch_id,
                attestation_id=verdict.bound_attestation_id,
                executor_id="marlin-executor-01",
                executor_role="signed-attestation",
                cedar_decision="permit",
                execution_time=270,
                outcome="succeeded",
            ),
            approval_time=200,
        )
        assert red_dup.status == "rejected"
        assert red_dup.changed is False
        assert "duplicate-ticket-replay" in red_dup.rejection_reasons

        # 5. Post-execution verification: verified-stable, non-collapsing, Zone-1 zero-drift
        closure_ok = gw.verify_post_execution(
            env.envelope_digest,
            ev_nodes,
            hyps,
            branches,
            ticket_digest=verdict.verdict_digest,
            evidence_seals=seals,
            verification_time=300,
        )
        assert closure_ok.status == "verified-stable"
        assert closure_ok.reopen_reasons == ()
        assert closure_ok.post_surviving_hypothesis_ids == ("hyp-2",)
        assert closure_ok.competing_hypothesis_count == 3
        assert len(closure_ok.competing_hypothesis_summaries) == 3
        assert closure_ok.zone1_prefix_digest == z1_env
        assert closure_ok.post_verification_zone1_digest == z1_env
        assert closure_ok.wal_mutated is False
        assert closure_ok.follow_up_auto_authorized is False
        assert closure_ok.retroactive_hypothesis_authenticated is False

        # 6. Post-execution bitemporal retraction of ev-2 triggers fail-closed regression-reopen-required
        closure_reg = gw.verify_post_execution(
            env.envelope_digest,
            ev_nodes,
            hyps,
            branches,
            ticket_digest=verdict.verdict_digest,
            evidence_seals=seals,
            verification_time=300,
            extra_mutations=(
                OrgBitemporalMutation(
                    id="mut-py-post-retract-ev2",
                    subject="ev-2",
                    valid_time=90,
                    knowledge_time=280,
                ),
            ),
        )
        assert closure_reg.status == "regression-reopen-required"
        assert "winning-hypothesis-contradicted" in closure_reg.reopen_reasons
        assert closure_reg.competing_hypothesis_count == 3
        assert closure_reg.zone1_prefix_digest == z1_env
        assert closure_reg.wal_mutated is False
        assert closure_reg.follow_up_auto_authorized is False


def test_stage27_ticket_revocation_expiry_and_audit_archive(tmp_path: Path) -> None:
    """End-to-end Python -> Scheme WAL test for Slice 86 ticket revocation, TTL expiry & audit archive."""
    ws = tmp_path / "ws_stage27"
    ws.mkdir()
    (ws / "root.org").write_text(INDEPENDENT_NOTE_ORG, encoding="utf-8")
    db_path = tmp_path / "stage27.wal.sqlite"

    ev_nodes = (
        OrgEvidenceLineageNodeSpec(evidence_id="ev-1", strong=True, fresh=True),
        OrgEvidenceLineageNodeSpec(evidence_id="ev-2", strong=True, fresh=True),
        OrgEvidenceLineageNodeSpec(evidence_id="ev-3", strong=True, fresh=True),
    )
    seals = (
        OrgEvidenceBitemporalSealSpec(
            evidence_id="ev-1", subject_identity="ev-1", sealed_valid_time=100, sealed_knowledge_time=100
        ),
        OrgEvidenceBitemporalSealSpec(
            evidence_id="ev-2", subject_identity="ev-2", sealed_valid_time=100, sealed_knowledge_time=100
        ),
        OrgEvidenceBitemporalSealSpec(
            evidence_id="ev-3", subject_identity="ev-3", sealed_valid_time=100, sealed_knowledge_time=100
        ),
    )
    hyps = (
        OrgCompetingHypothesisSpec(
            hypothesis_id="hyp-1",
            claim="Spoofed ingress proxy hop",
            supporting_evidence_ids=("ev-1",),
            open_questions=("Q-hop-ip",),
            missing_claim_count=1,
            model_fit_score=99,
        ),
        OrgCompetingHypothesisSpec(
            hypothesis_id="hyp-2",
            claim="Stale JWKS key cache",
            supporting_evidence_ids=("ev-2",),
            open_questions=("Q-jwks-ttl",),
            missing_claim_count=7,
            model_fit_score=12,
        ),
        OrgCompetingHypothesisSpec(
            hypothesis_id="hyp-3",
            claim="Pool saturation",
            supporting_evidence_ids=("ev-3",),
            open_questions=("Q-pool-cap",),
            missing_claim_count=3,
            model_fit_score=45,
        ),
    )
    branches = (
        OrgHypothesisBranchSpec(
            branch_id="br-1-tls",
            question="Inspect TLS SNI / hop header",
            branch_kind="read-discriminator",
            evidence_refs=("ev-1",),
            predicted_observations={"hyp-1": "hop-forged", "hyp-2": "hop-valid", "hyp-3": "hop-valid"},
        ),
        OrgHypothesisBranchSpec(
            branch_id="br-2-jwks",
            question="Inspect JWKS key cache",
            branch_kind="read-discriminator",
            evidence_refs=("ev-2",),
            predicted_observations={"hyp-1": "kid-ok", "hyp-2": "kid-stale", "hyp-3": "kid-ok"},
        ),
        OrgHypothesisBranchSpec(
            branch_id="br-destr-flush",
            question="Flush auth proxy JWKS cache",
            branch_kind="destructive-remediation",
            evidence_refs=("ev-2",),
            predicted_observations={"hyp-1": "f1", "hyp-2": "f2", "hyp-3": "f3"},
            cell_impacts={
                "hyp-1": "destructive-under-alternative",
                "hyp-2": "benign-observation",
                "hyp-3": "destructive-under-alternative",
            },
        ),
    )
    costs = {"br-1-tls": 1, "br-2-jwks": 2, "br-destr-flush": 1}

    with OrgWorkspaceClient(repo_root=REPO_ROOT) as client:
        gw = client.for_workspace(ws, db_path).graph_workspace("root.org")
        plan = gw.plan_discriminator_tree(
            ev_nodes, hyps, branches, query_valid_time=110, query_knowledge_time=110,
            evidence_seals=seals, branch_costs=costs,
        )
        gw.record_observation(
            OrgDiscriminatorObservationSpec(
                observation_id="obs-1", branch_id="br-1-tls", evidence_id="ev-obs-1",
                observed_value="hop-valid", proposer_role="observed-fact",
                observed_valid_time=120, observed_knowledge_time=121, requested_strong_witness=True,
            )
        )
        gw.record_observation(
            OrgDiscriminatorObservationSpec(
                observation_id="obs-2", branch_id="br-2-jwks", evidence_id="ev-obs-2",
                observed_value="kid-stale", proposer_role="observed-fact",
                observed_valid_time=120, observed_knowledge_time=122, requested_strong_witness=True,
            )
        )
        env = gw.build_handover_envelope(
            plan, ev_nodes, hyps, branches, query_valid_time=120, query_knowledge_time=122,
            evidence_seals=seals, branch_costs=costs,
        )
        verdict = gw.evaluate_handover_approval(
            env,
            OrgHandoverApprovalAttestationSpec(
                attestation_id="att-py-27", envelope_digest=env.envelope_digest,
                target_branch_id="br-destr-flush", approver_id="sec-lead@example.org",
                approver_role="signed-attestation", cedar_decision="permit",
                cedar_policy_digest="sha256:cedar-py-27",
            ),
            ev_nodes, evidence_seals=seals, query_valid_time=120, query_knowledge_time=122,
        )
        assert verdict.status == "handoff-ready"
        z1_env = env.zone1_prefix_digest

        # 1. TTL expiry fence rejects execution_time > expires_at & archive classifies expired-unredeemed
        red_expired = gw.redeem_handoff_receipt(
            verdict,
            OrgExternalExecutionReceiptSpec(
                receipt_id="rec-py-expired",
                ticket_digest=verdict.verdict_digest,
                envelope_digest=verdict.bound_envelope_digest,
                winning_hypothesis_id=verdict.bound_winning_hypothesis_id,
                target_branch_id=verdict.bound_target_branch_id,
                attestation_id=verdict.bound_attestation_id,
                executor_id="marlin-executor-01",
                executor_role="signed-attestation",
                cedar_decision="permit",
                execution_time=301,
                outcome="succeeded",
            ),
            approval_time=200,
            expires_at=300,
        )
        assert red_expired.status == "rejected"
        assert "ticket-expired" in red_expired.rejection_reasons
        assert red_expired.changed is False

        arch_exp = gw.export_audit_archive(
            verdict, ev_nodes, hyps, branches,
            approval_time=200, expires_at=300, verification_time=301, audit_time=301,
            evidence_seals=seals,
        )
        assert arch_exp.lifecycle_state == "expired-unredeemed"
        assert arch_exp.zone1_prefix_digest == z1_env
        assert arch_exp.wal_mutated is False

        # 2. Peer observed-fact revocation rejected fail-closed; forged key rejected by Core json-proto
        peer_rev = gw.revoke_handoff_ticket(
            verdict,
            OrgTicketRevocationSpec(
                revocation_id="rev-py-peer",
                ticket_digest=verdict.verdict_digest,
                envelope_digest=verdict.bound_envelope_digest,
                revoker_id="peer-worker",
                revoker_role="observed-fact",
                revoked_at=220,
                reason_code="peer-attempt",
            ),
            approval_time=200,
        )
        assert peer_rev.status == "rejected"
        assert "below-signed-attestation-floor" in peer_rev.rejection_reasons
        assert peer_rev.changed is False

        rev_spec = OrgTicketRevocationSpec(
            revocation_id="rev-py-01",
            ticket_digest=verdict.verdict_digest,
            envelope_digest=verdict.bound_envelope_digest,
            revoker_id="sec-lead@example.org",
            revoker_role="signed-attestation",
            revoked_at=220,
            reason_code="emergency-change-freeze",
            signature_ref="sig:ed25519:rev-py-01",
        )
        forged_rev = rev_spec.to_wire_dict()
        forged_rev["forged_privilege"] = True
        with pytest.raises(GraphEngineError, match="org-context-handoff-revocation-rejected"):
            gw.revoke_handoff_ticket(verdict, forged_rev, approval_time=200)

        # 3. Signed-attestation revocation commits append-only, replays idempotently, & fences redemption
        rev_ok = gw.revoke_handoff_ticket(verdict, rev_spec, approval_time=200)
        assert rev_ok.status == "revoked"
        assert rev_ok.changed is True
        assert rev_ok.revocation_ledger_after_count == 1
        assert rev_ok.prior_redemption_erased is False

        rev_replay = gw.revoke_handoff_ticket(verdict, rev_spec, approval_time=200)
        assert rev_replay.status == "idempotent-replay"
        assert rev_replay.changed is False

        red_fenced = gw.redeem_handoff_receipt(
            verdict,
            OrgExternalExecutionReceiptSpec(
                receipt_id="rec-py-after-rev",
                ticket_digest=verdict.verdict_digest,
                envelope_digest=verdict.bound_envelope_digest,
                winning_hypothesis_id=verdict.bound_winning_hypothesis_id,
                target_branch_id=verdict.bound_target_branch_id,
                attestation_id=verdict.bound_attestation_id,
                executor_id="marlin-executor-01",
                executor_role="signed-attestation",
                cedar_decision="permit",
                execution_time=250,
                outcome="succeeded",
            ),
            approval_time=200,
            expires_at=300,
        )
        assert red_fenced.status == "rejected"
        assert "ticket-revoked" in red_fenced.rejection_reasons
        assert red_fenced.changed is False

        # 4. Cross-session audit archive bundle seals revoked-before-redemption with Zone-1 zero-drift
        arch_rev = gw.export_audit_archive(
            verdict, ev_nodes, hyps, branches,
            approval_time=200, expires_at=300, verification_time=260, audit_time=260,
            evidence_seals=seals,
        )
        assert arch_rev.lifecycle_state == "revoked-before-redemption"
        assert arch_rev.revocation_count == 1
        assert arch_rev.redemption_count == 0
        assert arch_rev.competing_hypothesis_count == 3
        assert arch_rev.zone1_prefix_digest == z1_env
        assert arch_rev.wal_mutated is False
        assert arch_rev.action_authorized is False
        assert arch_rev.follow_up_auto_authorized is False
        assert arch_rev.archive_digest.startswith("sha256:")


def test_stage28_audit_archive_offline_verification_and_custody_diff(tmp_path: Path) -> None:
    """End-to-end Stage 28 / Lean 4 Slice 87: cold-replay archive verification,
    adversarial tamper detection, Core json-proto forged-key rejection, and
    cross-session multi-archive custody diff."""
    from agentic_ai_lab_runtime.graph_engine import (
        OrgAuditArchiveCustodyDiff,
        OrgAuditArchiveVerificationReport,
        OrgBitemporalMutation,
        OrgCompetingHypothesisSpec,
        OrgDiscriminatorObservationSpec,
        OrgEvidenceBitemporalSealSpec,
        OrgEvidenceLineageNodeSpec,
        OrgExternalExecutionReceiptSpec,
        OrgHandoverApprovalAttestationSpec,
        OrgHypothesisBranchSpec,
    )

    ws = tmp_path / "ws_stage28"
    ws.mkdir()
    entry = "incident.org"
    (ws / entry).write_text(INDEPENDENT_NOTE_ORG, encoding="utf-8")
    db_path = tmp_path / "journal_s28.db"

    ev_nodes = (
        OrgEvidenceLineageNodeSpec(evidence_id="ev-1", strong=True, fresh=True),
        OrgEvidenceLineageNodeSpec(evidence_id="ev-2", strong=True, fresh=True),
        OrgEvidenceLineageNodeSpec(evidence_id="ev-3", strong=True, fresh=True),
    )
    seals = (
        OrgEvidenceBitemporalSealSpec(evidence_id="ev-1", subject_identity="ev-1", sealed_valid_time=100, sealed_knowledge_time=100),
        OrgEvidenceBitemporalSealSpec(evidence_id="ev-2", subject_identity="ev-2", sealed_valid_time=100, sealed_knowledge_time=100),
        OrgEvidenceBitemporalSealSpec(evidence_id="ev-3", subject_identity="ev-3", sealed_valid_time=100, sealed_knowledge_time=100),
    )
    hyps = (
        OrgCompetingHypothesisSpec(hypothesis_id="hyp-1", claim="Proxy JWT spoof", supporting_evidence_ids=("ev-1",), open_questions=("Q-hop",), missing_claim_count=1, model_fit_score=99),
        OrgCompetingHypothesisSpec(hypothesis_id="hyp-2", claim="Stale JWKS cache", supporting_evidence_ids=("ev-2",), open_questions=("Q-jwks",), missing_claim_count=7, model_fit_score=12),
        OrgCompetingHypothesisSpec(hypothesis_id="hyp-3", claim="Pool saturation", supporting_evidence_ids=("ev-3",), open_questions=("Q-pool",), missing_claim_count=3, model_fit_score=45),
    )
    branches = (
        OrgHypothesisBranchSpec(
            branch_id="br-1-tls", question="Inspect proxy hop", branch_kind="read-discriminator",
            evidence_refs=("ev-1",),
            predicted_observations={"hyp-1": "hop-forged", "hyp-2": "hop-valid", "hyp-3": "hop-valid"},
        ),
        OrgHypothesisBranchSpec(
            branch_id="br-2-jwks", question="Inspect JWKS kid", branch_kind="read-discriminator",
            evidence_refs=("ev-2",),
            predicted_observations={"hyp-1": "kid-ok", "hyp-2": "kid-stale", "hyp-3": "kid-ok"},
        ),
        OrgHypothesisBranchSpec(
            branch_id="br-rem-rotate-jwt", question="Rotate JWT secret", branch_kind="destructive-remediation",
            evidence_refs=("ev-2",),
            predicted_observations={"hyp-1": "r1", "hyp-2": "r2", "hyp-3": "r3"},
            cell_impacts={"hyp-1": "destructive-under-alternative", "hyp-2": "benign-observation", "hyp-3": "destructive-under-alternative"},
        ),
    )
    costs = {"br-1-tls": 1, "br-2-jwks": 2, "br-rem-rotate-jwt": 1}

    with OrgWorkspaceClient(repo_root=REPO_ROOT) as client:
        gw = client.for_workspace(ws, db_path).graph_workspace(entry)
        plan = gw.plan_discriminator_tree(ev_nodes, hyps, branches, evidence_seals=seals, branch_costs=costs, query_valid_time=110, query_knowledge_time=110)
        gw.record_observation(
            OrgDiscriminatorObservationSpec(
                observation_id="obs-s28-1", branch_id="br-1-tls", evidence_id="ev-obs-1",
                observed_value="hop-valid", proposer_role="observed-fact",
                observed_valid_time=120, observed_knowledge_time=121, requested_strong_witness=True,
            )
        )
        gw.record_observation(
            OrgDiscriminatorObservationSpec(
                observation_id="obs-s28-2", branch_id="br-2-jwks", evidence_id="ev-obs-2",
                observed_value="kid-stale", proposer_role="observed-fact",
                observed_valid_time=120, observed_knowledge_time=122, requested_strong_witness=True,
            )
        )
        env = gw.build_handover_envelope(plan, ev_nodes, hyps, branches, evidence_seals=seals, branch_costs=costs, query_valid_time=150, query_knowledge_time=150)
        verdict = gw.evaluate_handover_approval(
            env,
            OrgHandoverApprovalAttestationSpec(
                attestation_id="att-s28-01",
                envelope_digest=env.envelope_digest,
                target_branch_id="br-rem-rotate-jwt",
                approver_id="sec-lead@example.org",
                approver_role="signed-attestation",
                cedar_decision="permit",
                cedar_policy_digest="sha256:cedar-s28",
                signature_ref="sig:ed25519:att-s28-01",
                rationale="Approved converged remediation",
            ),
            ev_nodes,
            evidence_seals=seals, query_valid_time=200, query_knowledge_time=200,
        )
        assert verdict.status == "handoff-ready"

        # 1. Export archive #1 (awaiting-redemption) & verify cold replay authentic
        arch1 = gw.export_audit_archive(
            verdict, ev_nodes, hyps, branches,
            approval_time=200, expires_at=300, verification_time=210, audit_time=210,
            evidence_seals=seals,
        )
        assert arch1.lifecycle_state == "awaiting-redemption"
        rep1 = gw.verify_audit_archive(
            verdict, arch1, ev_nodes, hyps, branches,
            approval_time=200, expires_at=300, verification_time=210, audit_time=210,
            evidence_seals=seals,
        )
        assert isinstance(rep1, OrgAuditArchiveVerificationReport)
        assert rep1.status == "verified-authentic"
        assert rep1.tamper_reasons == ()
        assert rep1.zone1_zero_drift is True
        assert rep1.competing_hypotheses_preserved is True
        assert rep1.zero_authority_verified is True
        assert rep1.wal_mutated is False
        assert rep1.action_authorized is False

        # 2. Adversarial tamper detection: forged digest, Zone-1 drift, authority escalation, unknown key
        forged_auth = arch1.to_claimed_wire_dict()
        forged_auth["action_authorized"] = True
        forged_auth["zone1_prefix_digest"] = "sha256:drifted-py"
        rep_bad = gw.verify_audit_archive(
            verdict, forged_auth, ev_nodes, hyps, branches,
            approval_time=200, expires_at=300, verification_time=210, audit_time=210,
            evidence_seals=seals,
        )
        assert rep_bad.status == "tampered-or-drifted"
        assert "authority-escalation-detected" in rep_bad.tamper_reasons
        assert "zone1-prefix-drift" in rep_bad.tamper_reasons
        assert rep_bad.zone1_zero_drift is False
        assert rep_bad.zero_authority_verified is False

        forged_key = arch1.to_claimed_wire_dict()
        forged_key["forged_extra_field"] = 42
        with pytest.raises(GraphEngineError, match="org-context-audit-verify-rejected"):
            gw.verify_audit_archive(
                verdict, forged_key, ev_nodes, hyps, branches,
                approval_time=200, expires_at=300, verification_time=210, audit_time=210,
                evidence_seals=seals,
            )

        # 3. Redeem -> export archive #2 (verified-closed) -> late mutation -> export archive #3 (reopened-for-regression)
        red = gw.redeem_handoff_receipt(
            verdict,
            OrgExternalExecutionReceiptSpec(
                receipt_id="rec-s28-01",
                ticket_digest=verdict.verdict_digest,
                envelope_digest=verdict.bound_envelope_digest,
                winning_hypothesis_id=verdict.bound_winning_hypothesis_id,
                target_branch_id=verdict.bound_target_branch_id,
                attestation_id=verdict.bound_attestation_id,
                executor_id="marlin-runner-s28",
                executor_role="signed-attestation",
                cedar_decision="permit",
                cedar_policy_digest="sha256:cedar-s28",
                execution_time=240,
                outcome="succeeded",
            ),
            approval_time=200, expires_at=300,
        )
        assert red.status == "redeemed"

        arch2 = gw.export_audit_archive(
            verdict, ev_nodes, hyps, branches,
            approval_time=200, expires_at=300, verification_time=250, audit_time=250,
            evidence_seals=seals,
        )
        assert arch2.lifecycle_state == "verified-closed"
        assert arch2.zone1_prefix_digest == arch1.zone1_prefix_digest

        arch3 = gw.export_audit_archive(
            verdict, ev_nodes, hyps, branches,
            approval_time=200, expires_at=300, verification_time=270, audit_time=270,
            evidence_seals=seals,
            extra_mutations=(
                OrgBitemporalMutation(
                    id="mut-s28-late",
                    subject="ev-2",
                    valid_time=105,
                    knowledge_time=265,
                ),
            ),
        )
        assert arch3.lifecycle_state == "reopened-for-regression"

        # 4. Cross-session offline custody diffs (identical, monotone advance, regression reopen, rollback divergence)
        d_same = gw.diff_audit_archives(arch2, arch2)
        assert isinstance(d_same, OrgAuditArchiveCustodyDiff)
        assert d_same.diff_kind == "identical-replay"
        assert d_same.divergence_reasons == ()
        assert d_same.redemption_delta == 0
        assert d_same.zone1_zero_drift is True
        assert d_same.monotone_ledger_counters is True
        assert d_same.wal_mutated is False

        d_adv = gw.diff_audit_archives(arch1, arch2)
        assert d_adv.diff_kind == "monotone-lifecycle-advance"
        assert d_adv.before_lifecycle == "awaiting-redemption"
        assert d_adv.after_lifecycle == "verified-closed"
        assert d_adv.redemption_delta == 1
        assert d_adv.zone1_zero_drift is True

        d_reopen = gw.diff_audit_archives(arch2, arch3)
        assert d_reopen.diff_kind == "regression-reopened"
        assert d_reopen.after_lifecycle == "reopened-for-regression"
        assert d_reopen.divergence_reasons == ()

        d_rollback = gw.diff_audit_archives(arch2, arch1)
        assert d_rollback.diff_kind == "custody-divergence"
        assert d_rollback.monotone_ledger_counters is False
        assert "redemption-ledger-rollback" in d_rollback.divergence_reasons
        assert "non-monotone-audit-timestamp" in d_rollback.divergence_reasons


def test_stage29_chained_audit_seal_and_auditor_quorum(
    tmp_path: Path,
) -> None:
    """Stage 29 / Lean 4 Slice 88 end-to-end Python GraphOrgWorkspace test:
    1. Hash-chained append-only WAL audit archive sealing across genesis
       (`awaiting-redemption`), idempotent replay, broken prev-seal link
       rejection, authority-escalation rejection, monotone advance
       (`verified-closed`), and regression reopen (`reopened-for-regression`).
    2. Multi-auditor independent attestation quorum: rejects low-trust
       `observed-fact` admissions, resists Sybil duplicate single-auditor
       replay, reaches 2-of-2 quorum for distinct `signed-attestation`
       auditors with zero authority (`action_authorized=False`,
       `wal_mutated=False`), and fails closed on conflicting or
       authority-escalated extra attestations.
    """
    from agentic_ai_lab_runtime.graph_engine import (
        GraphEngineError,
        OrgAuditArchiveSealEntry,
        OrgAuditSealAppendResult,
        OrgAuditorAttestationRecordResult,
        OrgAuditorQuorumVerdict,
        OrgBitemporalMutation,
        OrgCompetingHypothesisSpec,
        OrgDiscriminatorObservationSpec,
        OrgEvidenceBitemporalSealSpec,
        OrgEvidenceLineageNodeSpec,
        OrgExternalExecutionReceiptSpec,
        OrgHandoverApprovalAttestationSpec,
        OrgHypothesisBranchSpec,
        OrgIndependentAuditorAttestationSpec,
        OrgWorkspaceClient,
    )

    ws = tmp_path / "ws-stage29"
    ws.mkdir()
    entry = "audit-seal-quorum.org"
    (ws / entry).write_text(
        ":PROPERTIES:\n"
        ":ID: stage29-root\n"
        ":CONTRACT_ID: context.governance.rules.v1\n"
        ":CONTRACT_REVISION: 1\n"
        ":PROJECT_ID: agentic-ai-lab\n"
        ":END:\n"
        "#+title: Stage 29 Chained Audit Seal and Auditor Quorum Case\n\n"
        "* TODO Inspect incident evidence\n"
        ":PROPERTIES:\n"
        ":ID: ob-s29-1\n"
        ":OBLIGATION_KIND: gate\n"
        ":REQUIRED_EVIDENCE: ev-1\n"
        ":MIN_TRUST_ROLE: observed-fact\n"
        ":DISCLOSURE_FLOOR: 2\n"
        ":END:\n"
        "Stage 29 baseline.\n",
        encoding="utf-8",
    )
    db_path = tmp_path / "stage29.sqlite"

    ev_nodes = (
        OrgEvidenceLineageNodeSpec(evidence_id="ev-1", strong=True, fresh=True),
        OrgEvidenceLineageNodeSpec(evidence_id="ev-2", strong=True, fresh=True),
        OrgEvidenceLineageNodeSpec(evidence_id="ev-3", strong=True, fresh=True),
    )
    seals = (
        OrgEvidenceBitemporalSealSpec(
            evidence_id="ev-1", subject_identity="ev-1",
            sealed_valid_time=100, sealed_knowledge_time=100,
        ),
        OrgEvidenceBitemporalSealSpec(
            evidence_id="ev-2", subject_identity="ev-2",
            sealed_valid_time=100, sealed_knowledge_time=100,
        ),
        OrgEvidenceBitemporalSealSpec(
            evidence_id="ev-3", subject_identity="ev-3",
            sealed_valid_time=100, sealed_knowledge_time=100,
        ),
    )
    hyps = (
        OrgCompetingHypothesisSpec(
            hypothesis_id="hyp-1", claim="Spoofed proxy JWT",
            supporting_evidence_ids=("ev-1",), open_questions=("Q-hop",),
            missing_claim_count=1, model_fit_score=98,
        ),
        OrgCompetingHypothesisSpec(
            hypothesis_id="hyp-2", claim="Stale JWKS key rotation",
            supporting_evidence_ids=("ev-2",), open_questions=("Q-jwks",),
            missing_claim_count=6, model_fit_score=14,
        ),
        OrgCompetingHypothesisSpec(
            hypothesis_id="hyp-3", claim="Pool saturation",
            supporting_evidence_ids=("ev-3",), open_questions=("Q-pool",),
            missing_claim_count=2, model_fit_score=50,
        ),
    )
    branches = (
        OrgHypothesisBranchSpec(
            branch_id="br-1-tls", question="Check TLS proxy hop",
            branch_kind="read-discriminator", evidence_refs=("ev-1",),
            predicted_observations={
                "hyp-1": "hop-forged", "hyp-2": "hop-valid", "hyp-3": "hop-valid",
            },
        ),
        OrgHypothesisBranchSpec(
            branch_id="br-2-jwks", question="Check JWKS kid mismatch",
            branch_kind="read-discriminator", evidence_refs=("ev-2",),
            predicted_observations={
                "hyp-1": "kid-ok", "hyp-2": "kid-stale", "hyp-3": "kid-ok",
            },
        ),
        OrgHypothesisBranchSpec(
            branch_id="br-rem-rotate", question="Rotate JWT secret",
            branch_kind="destructive-remediation", evidence_refs=("ev-1",),
            predicted_observations={"hyp-1": "r1", "hyp-2": "r2", "hyp-3": "r3"},
            cell_impacts={
                "hyp-1": "destructive-under-alternative",
                "hyp-2": "benign-observation",
                "hyp-3": "destructive-under-alternative",
            },
        ),
    )

    with OrgWorkspaceClient(repo_root=REPO_ROOT) as client:
        gw = client.for_workspace(ws, db_path).graph_workspace(entry)
        plan = gw.plan_discriminator_tree(
            ev_nodes, hyps, branches,
            query_valid_time=110, query_knowledge_time=110,
            evidence_seals=seals,
        )
        gw.record_observation(
            OrgDiscriminatorObservationSpec(
                observation_id="obs-s29-1", branch_id="br-1-tls",
                evidence_id="ev-obs-s29-1", observed_value="hop-valid",
                proposer_role="observed-fact", requested_strong_witness=True,
                observed_valid_time=120, observed_knowledge_time=121,
            )
        )
        gw.record_observation(
            OrgDiscriminatorObservationSpec(
                observation_id="obs-s29-2", branch_id="br-2-jwks",
                evidence_id="ev-obs-s29-2", observed_value="kid-stale",
                proposer_role="observed-fact", requested_strong_witness=True,
                observed_valid_time=120, observed_knowledge_time=122,
            )
        )
        env = gw.build_handover_envelope(
            plan, ev_nodes, hyps, branches,
            query_valid_time=150, query_knowledge_time=150,
            evidence_seals=seals,
        )
        verdict = gw.evaluate_handover_approval(
            env,
            OrgHandoverApprovalAttestationSpec(
                attestation_id="att-s29-1",
                envelope_digest=env.envelope_digest,
                target_branch_id="br-rem-rotate",
                approver_id="sec-lead@example.org",
                approver_role="signed-attestation",
                cedar_decision="permit",
                cedar_policy_digest="sha256:cedar-s29",
                signature_ref="sig:kms-s29",
                rationale="Approved converged remediation",
            ),
            ev_nodes,
            query_valid_time=160, query_knowledge_time=160,
            evidence_seals=seals,
        )

        # 1. Genesis seal + idempotent head replay + broken link rejection
        s0 = gw.seal_audit_archive(
            "seal-s29-0", verdict, ev_nodes, hyps, branches,
            prev_seal_digest="", sealed_at=175,
            approval_time=160, expires_at=500, verification_time=170, audit_time=170,
            evidence_seals=seals,
        )
        assert isinstance(s0, OrgAuditSealAppendResult)
        assert s0.status == "sealed-appended"
        assert s0.custody_transition == "genesis"
        assert s0.ledger_after_count == 1
        assert s0.chain_valid is True
        assert isinstance(s0.appended_entry, OrgAuditArchiveSealEntry)
        assert s0.action_authorized is False

        s0_replay = gw.seal_audit_archive(
            "seal-s29-0-dup", verdict, ev_nodes, hyps, branches,
            prev_seal_digest="", sealed_at=176,
            approval_time=160, expires_at=500, verification_time=170, audit_time=170,
            evidence_seals=seals,
        )
        assert s0_replay.status == "idempotent-replay"
        assert s0_replay.ledger_after_count == 1
        assert s0_replay.head_seal_digest == s0.head_seal_digest

        s_broken = gw.seal_audit_archive(
            "seal-s29-broken", verdict, ev_nodes, hyps, branches,
            prev_seal_digest="sha256:forged-link", sealed_at=185,
            approval_time=160, expires_at=500, verification_time=180, audit_time=180,
            evidence_seals=seals,
        )
        assert s_broken.status == "rejected"
        assert "broken-prev-seal-link" in s_broken.reject_reasons
        assert s_broken.ledger_after_count == 1

        # 2. Redeem -> seal #2 (verified-closed) -> late ev-2 mutation -> seal #3 (reopened-for-regression)
        red = gw.redeem_handoff_receipt(
            verdict,
            OrgExternalExecutionReceiptSpec(
                receipt_id="rcpt-s29-1",
                ticket_digest=verdict.verdict_digest,
                envelope_digest=verdict.bound_envelope_digest,
                winning_hypothesis_id=verdict.bound_winning_hypothesis_id,
                target_branch_id=verdict.bound_target_branch_id,
                attestation_id=verdict.bound_attestation_id,
                executor_id="marlin-runner-s29",
                executor_role="signed-attestation",
                cedar_decision="permit",
                cedar_policy_digest="sha256:cedar-s29",
                execution_time=200,
                outcome="succeeded",
            ),
            approval_time=160, expires_at=500,
        )
        assert red.status == "redeemed"

        s1 = gw.seal_audit_archive(
            "seal-s29-1", verdict, ev_nodes, hyps, branches,
            prev_seal_digest=s0.head_seal_digest, sealed_at=225,
            approval_time=160, expires_at=500, verification_time=220, audit_time=220,
            evidence_seals=seals,
        )
        assert s1.status == "sealed-appended"
        assert s1.custody_transition == "monotone-lifecycle-advance"
        assert s1.ledger_after_count == 2
        assert s1.chain_valid is True

        s2 = gw.seal_audit_archive(
            "seal-s29-2", verdict, ev_nodes, hyps, branches,
            prev_seal_digest=s1.head_seal_digest, sealed_at=265,
            approval_time=160, expires_at=500, verification_time=260, audit_time=260,
            evidence_seals=seals,
            extra_mutations=(
                OrgBitemporalMutation(
                    id="mut-s29-late", subject="ev-2",
                    valid_time=105, knowledge_time=250,
                ),
            ),
        )
        assert s2.status == "sealed-appended"
        assert s2.custody_transition == "regression-reopened"
        assert s2.ledger_after_count == 3
        assert s2.chain_valid is True
        assert s2.appended_entry is not None
        target_seal = s2.head_seal_digest
        target_arch = s2.appended_entry.archive_digest

        # 3. Multi-Auditor Independent Attestation WAL Admission & Quorum Evaluation
        low_res = gw.record_auditor_attestation(
            OrgIndependentAuditorAttestationSpec(
                attestation_id="att-s29-low",
                auditor_id="agent-low",
                auditor_role="observed-fact",
                verified_seal_digest=target_seal,
                verified_archive_digest=target_arch,
                verified_envelope_digest=env.envelope_digest,
                signed_at=270,
            )
        )
        assert isinstance(low_res, OrgAuditorAttestationRecordResult)
        assert low_res.status == "rejected"
        assert "below-signed-attestation-floor" in low_res.reject_reasons

        att1 = OrgIndependentAuditorAttestationSpec(
            attestation_id="att-s29-alice",
            auditor_id="auditor-alice@example.org",
            auditor_role="signed-attestation",
            verified_seal_digest=target_seal,
            verified_archive_digest=target_arch,
            verified_envelope_digest=env.envelope_digest,
            signed_at=271,
        )
        r1 = gw.record_auditor_attestation(att1)
        assert r1.status == "recorded"
        assert r1.changed is True
        r1_dup = gw.record_auditor_attestation(att1)
        assert r1_dup.status == "idempotent-replay"
        assert r1_dup.changed is False

        # Sybil attack: Alice duplicated + low-trust agent => STILL quorum-pending with count=1!
        q_sybil = gw.evaluate_auditor_quorum(
            seal_digest=target_seal,
            required_quorum=2,
            extra_attestations=(
                OrgIndependentAuditorAttestationSpec(
                    attestation_id="att-s29-alice-sybil",
                    auditor_id="auditor-alice@example.org",
                    auditor_role="signed-attestation",
                    verified_seal_digest=target_seal,
                    verified_archive_digest=target_arch,
                    verified_envelope_digest=env.envelope_digest,
                    signed_at=272,
                ),
            ),
        )
        assert isinstance(q_sybil, OrgAuditorQuorumVerdict)
        assert q_sybil.status == "quorum-pending"
        assert q_sybil.distinct_valid_auditor_count == 1
        assert q_sybil.wal_mutated is False

        # Second independent signed auditor -> 2-of-2 quorum reached!
        att2 = OrgIndependentAuditorAttestationSpec(
            attestation_id="att-s29-bob",
            auditor_id="auditor-bob@example.org",
            auditor_role="signed-attestation",
            verified_seal_digest=target_seal,
            verified_archive_digest=target_arch,
            verified_envelope_digest=env.envelope_digest,
            signed_at=275,
        )
        r2 = gw.record_auditor_attestation(att2)
        assert r2.status == "recorded"

        q_ok = gw.evaluate_auditor_quorum(seal_digest=target_seal, required_quorum=2)
        assert q_ok.status == "quorum-reached"
        assert q_ok.distinct_valid_auditor_count == 2
        assert q_ok.distinct_valid_auditors == (
            "auditor-alice@example.org",
            "auditor-bob@example.org",
        )
        assert q_ok.seal_chain_valid is True
        assert q_ok.seal_chain_length == 3
        assert q_ok.action_authorized is False
        assert q_ok.runtime_executed is False
        assert q_ok.wal_mutated is False

        # Forged unknown key on auditor attestation rejected fail-closed by Core json-proto
        bad_att_dict = att2.to_wire_dict()
        bad_att_dict["forged_extra_field"] = True
        with pytest.raises(GraphEngineError, match="org-context-auditor-attestation-rejected"):
            gw.record_auditor_attestation(bad_att_dict)

        # Authority escalation on extra attestation fails closed quorum-rejected
        q_esc = gw.evaluate_auditor_quorum(
            seal_digest=target_seal,
            required_quorum=2,
            extra_attestations=(
                OrgIndependentAuditorAttestationSpec(
                    attestation_id="att-s29-esc",
                    auditor_id="auditor-eve@example.org",
                    auditor_role="signed-attestation",
                    verified_seal_digest=target_seal,
                    verified_archive_digest=target_arch,
                    verified_envelope_digest=env.envelope_digest,
                    signed_at=280,
                    action_authorized=True,
                ),
            ),
        )
        assert q_esc.status == "quorum-rejected"
        assert "authority-escalation-detected" in q_esc.hard_reject_reasons
        assert q_esc.action_authorized is False


def test_stage30_portable_audit_certificate_and_federated_verification(
    tmp_path: Path,
) -> None:
    """Stage 30 / Lean 4 Slice 89 end-to-end Python API test:
    read-only WAL certificate export -> 100% zero-WAL offline certificate verification
    -> adversarial tamper/forgery/escalation rejections -> 2-workspace federated portfolio."""
    from agentic_ai_lab_runtime.graph_engine import (
        OrgAuditCertificateVerificationReport,
        OrgAuditQuorumCertificate,
        OrgFederatedAuditPortfolioReport,
        OrgIndependentAuditorAttestationSpec,
    )

    ev_nodes = (
        OrgEvidenceLineageNodeSpec(evidence_id="ev-1", strong=True, fresh=True),
        OrgEvidenceLineageNodeSpec(evidence_id="ev-2", strong=True, fresh=True),
        OrgEvidenceLineageNodeSpec(evidence_id="ev-3", strong=True, fresh=True),
    )
    seals = (
        OrgEvidenceBitemporalSealSpec("ev-1", "ev-1", 100, 100),
        OrgEvidenceBitemporalSealSpec("ev-2", "ev-2", 100, 100),
        OrgEvidenceBitemporalSealSpec("ev-3", "ev-3", 100, 100),
    )
    hyps = (
        OrgCompetingHypothesisSpec(
            hypothesis_id="hyp-1", claim="Spoofed proxy JWT",
            supporting_evidence_ids=("ev-1",), open_questions=("Q-hop-ip",),
            missing_claim_count=1, model_fit_score=99,
        ),
        OrgCompetingHypothesisSpec(
            hypothesis_id="hyp-2", claim="Stale JWKS cache",
            supporting_evidence_ids=("ev-2",), open_questions=("Q-jwks-ttl",),
            missing_claim_count=7, model_fit_score=12,
        ),
        OrgCompetingHypothesisSpec(
            hypothesis_id="hyp-3", claim="Pool saturation",
            supporting_evidence_ids=("ev-3",), open_questions=("Q-pool-cap",),
            missing_claim_count=3, model_fit_score=45,
        ),
    )
    branches = (
        OrgHypothesisBranchSpec(
            branch_id="br-1-tls", question="Inspect TLS SNI / hop header",
            branch_kind="read-discriminator", evidence_refs=("ev-1",),
            predicted_observations={"hyp-1": "hop-forged", "hyp-2": "hop-valid", "hyp-3": "hop-valid"},
        ),
        OrgHypothesisBranchSpec(
            branch_id="br-2-jwks", question="Inspect JWKS key cache",
            branch_kind="read-discriminator", evidence_refs=("ev-2",),
            predicted_observations={"hyp-1": "kid-ok", "hyp-2": "kid-stale", "hyp-3": "kid-ok"},
        ),
        OrgHypothesisBranchSpec(
            branch_id="br-destr-flush", question="Flush auth proxy JWKS cache",
            branch_kind="destructive-remediation", evidence_refs=("ev-2",),
            predicted_observations={"hyp-1": "f1", "hyp-2": "f2", "hyp-3": "f3"},
            cell_impacts={
                "hyp-1": "destructive-under-alternative",
                "hyp-2": "benign-observation",
                "hyp-3": "destructive-under-alternative",
            },
        ),
    )
    costs = {"br-1-tls": 1, "br-2-jwks": 2, "br-destr-flush": 1}

    def _build_ws_cert(
        client: OrgWorkspaceClient, ws_tag: str, cert_id: str, ws_id: str
    ) -> OrgAuditQuorumCertificate:
        ws = tmp_path / ws_tag
        ws.mkdir()
        (ws / "root.org").write_text(
            ":PROPERTIES:\n"
            f":ID: inv-root-{ws_tag}\n"
            ":CONTRACT_ID: context.governance.rules.v1\n"
            ":CONTRACT_REVISION: 1\n"
            ":PROJECT_ID: agentic-ai-lab\n"
            ":END:\n"
            f"#+title: Stage 30 Case {ws_tag}\n\n"
            "* TODO Inspect incident evidence\n"
            ":PROPERTIES:\n"
            f":ID: ob-{ws_tag}-1\n"
            ":OBLIGATION_KIND: gate\n"
            ":REQUIRED_EVIDENCE: ev-1\n"
            ":MIN_TRUST_ROLE: observed-fact\n"
            ":DISCLOSURE_FLOOR: 2\n"
            ":END:\n"
            "Baseline case.\n",
            encoding="utf-8",
        )
        db_path = tmp_path / f"{ws_tag}.sqlite"
        gw = client.for_workspace(ws, db_path).graph_workspace("root.org")
        plan = gw.plan_discriminator_tree(
            ev_nodes, hyps, branches, query_valid_time=110, query_knowledge_time=110,
            evidence_seals=seals, branch_costs=costs,
        )
        gw.record_observation(
            OrgDiscriminatorObservationSpec(
                observation_id=f"obs-1-{ws_tag}", branch_id="br-1-tls",
                evidence_id=f"ev-obs-1-{ws_tag}", observed_value="hop-valid",
                proposer_role="observed-fact", observed_valid_time=120,
                observed_knowledge_time=121, requested_strong_witness=True,
            )
        )
        gw.record_observation(
            OrgDiscriminatorObservationSpec(
                observation_id=f"obs-2-{ws_tag}", branch_id="br-2-jwks",
                evidence_id=f"ev-obs-2-{ws_tag}", observed_value="kid-stale",
                proposer_role="observed-fact", observed_valid_time=120,
                observed_knowledge_time=122, requested_strong_witness=True,
            )
        )
        env = gw.build_handover_envelope(
            plan, ev_nodes, hyps, branches, query_valid_time=120, query_knowledge_time=122,
            evidence_seals=seals, branch_costs=costs,
        )
        verdict = gw.evaluate_handover_approval(
            env,
            OrgHandoverApprovalAttestationSpec(
                attestation_id=f"att-apr-{ws_tag}", envelope_digest=env.envelope_digest,
                target_branch_id="br-destr-flush", approver_id="sec-lead@example.org",
                approver_role="signed-attestation", cedar_decision="permit",
                cedar_policy_digest=f"sha256:cedar-{ws_tag}",
            ),
            ev_nodes, evidence_seals=seals, query_valid_time=120, query_knowledge_time=122,
        )
        s0 = gw.seal_audit_archive(
            f"seal-0-{ws_tag}", verdict, ev_nodes, hyps, branches,
            prev_seal_digest="", sealed_at=175,
            approval_time=160, expires_at=500, audit_time=170, verification_time=170,
            query_valid_time=170, query_knowledge_time=170, evidence_seals=seals,
        )
        assert s0.status == "sealed-appended"
        assert s0.appended_entry is not None
        target_seal = s0.head_seal_digest
        target_arch = s0.appended_entry.archive_digest
        for att_id, aud_id in (
            (f"att-a-{ws_tag}", "auditor-alice@example.org"),
            (f"att-b-{ws_tag}", "auditor-bob@example.org"),
        ):
            rec = gw.record_auditor_attestation(
                OrgIndependentAuditorAttestationSpec(
                    attestation_id=att_id, auditor_id=aud_id,
                    auditor_role="signed-attestation",
                    verified_seal_digest=target_seal,
                    verified_archive_digest=target_arch,
                    verified_envelope_digest=env.envelope_digest,
                    signed_at=185,
                )
            )
            assert rec.status == "recorded"
        return gw.export_audit_certificate(
            cert_id, ws_id, target_seal_digest=target_seal, required_quorum=2, exported_at=200
        )

    with OrgWorkspaceClient(repo_root=REPO_ROOT) as client:
        c1 = _build_ws_cert(client, "ws_alpha", "cert-py-alpha", "workspace-alpha")
        c2 = _build_ws_cert(client, "ws_beta", "cert-py-beta", "workspace-beta")
        assert isinstance(c1, OrgAuditQuorumCertificate)
        assert c1.claimed_chain_valid is True
        assert c1.claimed_quorum_status == "quorum-reached"
        assert c1.claimed_valid_auditor_count == 2
        assert c1.action_authorized is False
        assert c1.wal_mutated is False

        # 1. Pure zero-WAL offline certificate verification
        rep1 = client.workspace_verify_audit_certificate(c1)
        assert isinstance(rep1, OrgAuditCertificateVerificationReport)
        assert rep1.offline_zero_wal is True
        assert rep1.status == "certificate-valid"
        assert rep1.violations == ()
        assert rep1.recomputed_chain_valid is True
        assert rep1.recomputed_quorum_status == "quorum-reached"
        assert rep1.recomputed_distinct_valid_auditor_count == 2
        assert rep1.action_authorized is False
        assert rep1.wal_mutated is False

        # 2. Adversarial forged certificate digest fails closed
        forged_wire = c1.to_wire_dict()
        forged_wire["claimed_certificate_digest"] = "sha256:forged-py-cert"
        rep_forged = client.workspace_verify_audit_certificate(forged_wire)
        assert rep_forged.status == "certificate-invalid"
        assert "certificate-digest-mismatch" in rep_forged.violations

        # 3. Unknown wire key rejected fail-closed by Core json-proto
        bad_key_wire = c1.to_wire_dict()
        bad_key_wire["forged_extra_slot"] = True
        with pytest.raises(GraphEngineError, match="org-context-verify-audit-certificate-rejected"):
            client.workspace_verify_audit_certificate(bad_key_wire)

        # 4. 100% zero-WAL offline federated 2-workspace portfolio
        port_ok = client.workspace_evaluate_federated_audit_portfolio((c1, c2))
        assert isinstance(port_ok, OrgFederatedAuditPortfolioReport)
        assert port_ok.offline_zero_wal is True
        assert port_ok.status == "all-certificates-verified"
        assert port_ok.violations == ()
        assert port_ok.verified_certificate_count == 2
        assert port_ok.failed_certificate_count == 0
        assert port_ok.distinct_workspace_ids == ("workspace-alpha", "workspace-beta")
        assert port_ok.action_authorized is False
        assert port_ok.wal_mutated is False

        # 5. Poisoning 1 certificate rejects entire federated portfolio
        port_poison = client.workspace_evaluate_federated_audit_portfolio((forged_wire, c2))
        assert port_poison.status == "portfolio-rejected"
        assert "certificate-verification-failed" in port_poison.violations
        assert port_poison.verified_certificate_count == 1
        assert port_poison.failed_certificate_count == 1

        # 6. Clock-domain drift rejects entire federated portfolio
        port_drift = client.workspace_evaluate_federated_audit_portfolio(
            (c1, c2), expected_clock_domain="org.bitemporal.drifted.v9"
        )
        assert port_drift.status == "portfolio-rejected"
        assert "clock-domain-inconsistent" in port_drift.violations


def test_stage31_audit_certificate_crl_and_key_epoch_fence(
    tmp_path: Path,
) -> None:
    """End-to-end Stage 31 / Lean 4 Slice 90:
    100% zero-WAL offline CRL + auditor key-rotation epoch fence over portable
    certificates and 2-workspace federated portfolios.
    """
    from agentic_ai_lab_runtime.graph_engine import (
        OrgAuditRevocationPolicySpec,
        OrgAuditorKeyEpochSpec,
        OrgCertificateRevocationSpec,
        OrgIndependentAuditorAttestationSpec,
        OrgRevocationAwareCertificateReport,
        OrgRevocationAwareFederatedPortfolioReport,
    )

    ev_nodes = (
        OrgEvidenceLineageNodeSpec(evidence_id="ev-1", strong=True, fresh=True),
        OrgEvidenceLineageNodeSpec(evidence_id="ev-2", strong=True, fresh=True),
        OrgEvidenceLineageNodeSpec(evidence_id="ev-3", strong=True, fresh=True),
    )
    seals = (
        OrgEvidenceBitemporalSealSpec("ev-1", "ev-1", 100, 100),
        OrgEvidenceBitemporalSealSpec("ev-2", "ev-2", 100, 100),
        OrgEvidenceBitemporalSealSpec("ev-3", "ev-3", 100, 100),
    )
    hyps = (
        OrgCompetingHypothesisSpec(
            hypothesis_id="hyp-1", claim="Spoofed proxy JWT",
            supporting_evidence_ids=("ev-1",), open_questions=("Q-hop-ip",),
            missing_claim_count=1, model_fit_score=99,
        ),
        OrgCompetingHypothesisSpec(
            hypothesis_id="hyp-2", claim="Stale JWKS cache",
            supporting_evidence_ids=("ev-2",), open_questions=("Q-jwks-ttl",),
            missing_claim_count=7, model_fit_score=12,
        ),
        OrgCompetingHypothesisSpec(
            hypothesis_id="hyp-3", claim="Pool saturation",
            supporting_evidence_ids=("ev-3",), open_questions=("Q-pool-cap",),
            missing_claim_count=3, model_fit_score=45,
        ),
    )
    branches = (
        OrgHypothesisBranchSpec(
            branch_id="br-1-tls", question="Inspect TLS SNI / hop header",
            branch_kind="read-discriminator", evidence_refs=("ev-1",),
            predicted_observations={"hyp-1": "hop-forged", "hyp-2": "hop-valid", "hyp-3": "hop-valid"},
        ),
        OrgHypothesisBranchSpec(
            branch_id="br-2-jwks", question="Inspect JWKS key cache",
            branch_kind="read-discriminator", evidence_refs=("ev-2",),
            predicted_observations={"hyp-1": "kid-ok", "hyp-2": "kid-stale", "hyp-3": "kid-ok"},
        ),
        OrgHypothesisBranchSpec(
            branch_id="br-destr-flush", question="Flush auth proxy JWKS cache",
            branch_kind="destructive-remediation", evidence_refs=("ev-2",),
            predicted_observations={"hyp-1": "f1", "hyp-2": "f2", "hyp-3": "f3"},
            cell_impacts={
                "hyp-1": "destructive-under-alternative",
                "hyp-2": "benign-observation",
                "hyp-3": "destructive-under-alternative",
            },
        ),
    )
    costs = {"br-1-tls": 1, "br-2-jwks": 2, "br-destr-flush": 1}

    def _build_ws_cert(
        client: OrgWorkspaceClient, ws_tag: str, cert_id: str, ws_id: str
    ) -> OrgAuditQuorumCertificate:
        ws = tmp_path / ws_tag
        ws.mkdir(parents=True, exist_ok=True)
        entry = ws / "case.org"
        entry.write_text(
            ":PROPERTIES:\n"
            f":ID: inv-crl-{ws_tag}\n"
            ":CONTRACT_ID: context.governance.rules.v1\n"
            ":CONTRACT_REVISION: 1\n"
            ":PROJECT_ID: agentic-ai-lab\n"
            ":END:\n"
            f"#+title: Stage 31 CRL Case {ws_tag}\n\n"
            "* TODO Inspect evidence\n"
            ":PROPERTIES:\n"
            f":ID: ob-crl-{ws_tag}-1\n"
            ":OBLIGATION_KIND: gate\n"
            ":REQUIRED_EVIDENCE: ev-1\n"
            ":MIN_TRUST_ROLE: observed-fact\n"
            ":DISCLOSURE_FLOOR: 2\n"
            ":END:\n"
            "Baseline CRL workspace.\n",
            encoding="utf-8",
        )
        db_path = tmp_path / f"{ws_tag}-journal.sqlite"
        gw = client.for_workspace(ws, db_path).graph_workspace("case.org")
        plan = gw.plan_discriminator_tree(
            ev_nodes, hyps, branches,
            evidence_seals=seals,
            branch_costs=costs,
            query_valid_time=110, query_knowledge_time=110,
        )
        gw.record_observation(
            OrgDiscriminatorObservationSpec(
                observation_id=f"obs-1-{ws_tag}", branch_id="br-1-tls",
                evidence_id=f"ev-obs-1-{ws_tag}", observed_value="hop-valid",
                proposer_role="observed-fact",
                observed_valid_time=120, observed_knowledge_time=121,
                requested_strong_witness=True,
            )
        )
        gw.record_observation(
            OrgDiscriminatorObservationSpec(
                observation_id=f"obs-2-{ws_tag}", branch_id="br-2-jwks",
                evidence_id=f"ev-obs-2-{ws_tag}", observed_value="kid-stale",
                proposer_role="observed-fact",
                observed_valid_time=120, observed_knowledge_time=122,
                requested_strong_witness=True,
            )
        )
        env = gw.build_handover_envelope(
            plan, ev_nodes, hyps, branches,
            evidence_seals=seals, branch_costs=costs,
            query_valid_time=120, query_knowledge_time=122,
        )
        verdict = gw.evaluate_handover_approval(
            env,
            OrgHandoverApprovalAttestationSpec(
                attestation_id=f"att-apr-{ws_tag}",
                envelope_digest=env.envelope_digest,
                target_branch_id="br-destr-flush",
                approver_id="sec-lead@example.org",
                approver_role="signed-attestation",
                cedar_decision="permit",
                cedar_policy_digest=f"sha256:cedar-{ws_tag}",
            ),
            ev_nodes, evidence_seals=seals,
            query_valid_time=120, query_knowledge_time=122,
        )
        s0 = gw.seal_audit_archive(
            f"seal-0-{ws_tag}", verdict, ev_nodes, hyps, branches,
            prev_seal_digest="", sealed_at=175,
            approval_time=160, expires_at=500, audit_time=170, verification_time=170,
            query_valid_time=170, query_knowledge_time=170, evidence_seals=seals,
        )
        assert s0.appended_entry is not None
        target_seal = s0.head_seal_digest
        target_arch = s0.appended_entry.archive_digest
        for att_id, aud_id, signed_at in (
            (f"att-a-{ws_tag}", "auditor-alice@example.org", 150),
            (f"att-b-{ws_tag}", "auditor-bob@example.org", 160),
        ):
            rec = gw.record_auditor_attestation(
                OrgIndependentAuditorAttestationSpec(
                    attestation_id=att_id,
                    auditor_id=aud_id,
                    auditor_role="signed-attestation",
                    verified_seal_digest=target_seal,
                    verified_archive_digest=target_arch,
                    verified_envelope_digest=env.envelope_digest,
                    signed_at=signed_at,
                )
            )
            assert rec.status == "recorded"
        return gw.export_audit_certificate(
            cert_id, ws_id, target_seal_digest=target_seal, required_quorum=2, exported_at=200
        )

    with OrgWorkspaceClient(repo_root=REPO_ROOT) as client:
        c1 = _build_ws_cert(client, "ws_crl_alpha", "cert-crl-alpha", "workspace-crl-alpha")
        c2 = _build_ws_cert(client, "ws_crl_beta", "cert-crl-beta", "workspace-crl-beta")

        k_alice = OrgAuditorKeyEpochSpec(
            "auditor-alice@example.org", "active", valid_from=100, valid_until=300
        )
        k_bob_rot = OrgAuditorKeyEpochSpec(
            "auditor-bob@example.org", "rotated-out", valid_from=100, valid_until=180
        )
        spoof_rev = OrgCertificateRevocationSpec(
            "rev-spoof-1", "model-proposal", c1.certificate_id, c1.claimed_certificate_digest, 210
        )
        clean_policy = OrgAuditRevocationPolicySpec(
            "crl-py-clean",
            evaluation_time=220,
            key_epochs=(k_alice, k_bob_rot),
            revocations=(spoof_rev,),
        )

        # 1. Clean CRL check: active + rotated-out historical key + ignored low-trust spoof
        rep_ok = client.workspace_verify_audit_certificate_crl(clean_policy, c1)
        assert isinstance(rep_ok, OrgRevocationAwareCertificateReport)
        assert rep_ok.offline_zero_wal is True
        assert rep_ok.status == "valid-unrevoked"
        assert rep_ok.violations == ()
        assert rep_ok.explicitly_revoked is False
        assert rep_ok.ignored_untrusted_revocation_count == 1
        assert rep_ok.post_crl_distinct_valid_auditor_count == 2
        assert rep_ok.action_authorized is False
        assert rep_ok.wal_mutated is False

        # 2. Signed explicit revocation rejects certificate fail-closed
        signed_rev = OrgCertificateRevocationSpec(
            "rev-signed-1", "signed-attestation",
            c1.certificate_id, c1.claimed_certificate_digest, 215,
        )
        revoked_policy = OrgAuditRevocationPolicySpec(
            "crl-py-revoked",
            evaluation_time=220,
            key_epochs=(k_alice, k_bob_rot),
            revocations=(signed_rev,),
        )
        rep_rev = client.workspace_verify_audit_certificate_crl(revoked_policy, c1)
        assert rep_rev.status == "revoked-or-invalid"
        assert rep_rev.explicitly_revoked is True
        assert rep_rev.matched_revocation_ids == ("rev-signed-1",)
        assert "certificate-explicitly-revoked" in rep_rev.violations

        # 3. Compromised auditor key breaks 2-of-2 quorum fail-closed
        k_alice_comp = OrgAuditorKeyEpochSpec(
            "auditor-alice@example.org", "compromised-revoked", valid_from=100, valid_until=300
        )
        comp_policy = OrgAuditRevocationPolicySpec(
            "crl-py-comp",
            evaluation_time=220,
            key_epochs=(k_alice_comp, k_bob_rot),
        )
        rep_comp = client.workspace_verify_audit_certificate_crl(comp_policy, c1)
        assert rep_comp.status == "revoked-or-invalid"
        assert rep_comp.compromised_auditor_ids == ("auditor-alice@example.org",)
        assert rep_comp.excluded_by_crl_attestation_count == 1
        assert "effective-quorum-below-threshold-after-crl" in rep_comp.violations

        # 4. Federated 2-workspace CRL portfolio (clean vs 1 revoked)
        port_ok = client.workspace_evaluate_federated_portfolio_crl(clean_policy, (c1, c2))
        assert isinstance(port_ok, OrgRevocationAwareFederatedPortfolioReport)
        assert port_ok.offline_zero_wal is True
        assert port_ok.status == "all-certificates-valid-unrevoked"
        assert port_ok.verified_unrevoked_count == 2
        assert port_ok.revoked_or_invalid_count == 0
        assert port_ok.action_authorized is False
        assert port_ok.wal_mutated is False

        port_rev = client.workspace_evaluate_federated_portfolio_crl(revoked_policy, (c1, c2))
        assert port_rev.status == "portfolio-rejected-by-crl"
        assert port_rev.verified_unrevoked_count == 1
        assert port_rev.revoked_or_invalid_count == 1
        assert port_rev.failed_workspace_ids == ("workspace-crl-alpha",)
        assert "certificate-revoked-or-crl-invalid" in port_rev.violations

        # 5. Unknown key inside policy fails closed via Core json-proto
        bad_pol = clean_policy.to_wire_dict()
        bad_pol["forged_extra_field"] = True
        with pytest.raises(GraphEngineError, match="org-context-verify-audit-certificate-crl-rejected"):
            client.workspace_verify_audit_certificate_crl(bad_pol, c1)


def test_stage32_signed_crl_snapshot_chain_and_freshness_fence(tmp_path: Path) -> None:
    """Stage 32 / Lean 4 Slice 91 end-to-end zero-WAL CRL snapshot chain & freshness fence."""
    from agentic_ai_lab_runtime.graph_engine import (
        GraphEngineError,
        OrgAuditRevocationPolicySpec,
        OrgAuditorKeyEpochSpec,
        OrgCertificateRevocationSpec,
        OrgCompetingHypothesisSpec,
        OrgCrlFreshnessPolicySpec,
        OrgCrlIssuerAttestationSpec,
        OrgCrlSnapshotChainAppendResult,
        OrgDiscriminatorObservationSpec,
        OrgEvidenceBitemporalSealSpec,
        OrgEvidenceLineageNodeSpec,
        OrgFreshnessVerifiedCertificateReport,
        OrgFreshnessVerifiedFederatedPortfolioReport,
        OrgHandoverApprovalAttestationSpec,
        OrgHypothesisBranchSpec,
        OrgIndependentAuditorAttestationSpec,
        OrgWorkspaceClient,
    )

    ev_nodes = (
        OrgEvidenceLineageNodeSpec(evidence_id="ev-1", strong=True, fresh=True),
        OrgEvidenceLineageNodeSpec(evidence_id="ev-2", strong=True, fresh=True),
        OrgEvidenceLineageNodeSpec(evidence_id="ev-3", strong=True, fresh=True),
    )
    seals = (
        OrgEvidenceBitemporalSealSpec(
            evidence_id="ev-1", subject_identity="ev-1",
            sealed_valid_time=100, sealed_knowledge_time=100,
        ),
        OrgEvidenceBitemporalSealSpec(
            evidence_id="ev-2", subject_identity="ev-2",
            sealed_valid_time=100, sealed_knowledge_time=100,
        ),
        OrgEvidenceBitemporalSealSpec(
            evidence_id="ev-3", subject_identity="ev-3",
            sealed_valid_time=100, sealed_knowledge_time=100,
        ),
    )
    hyps = (
        OrgCompetingHypothesisSpec(
            hypothesis_id="hyp-1", claim="Spoofed proxy JWT",
            supporting_evidence_ids=("ev-1",), open_questions=("Q-hop",),
            missing_claim_count=1, model_fit_score=99,
        ),
        OrgCompetingHypothesisSpec(
            hypothesis_id="hyp-2", claim="Stale JWKS rotation",
            supporting_evidence_ids=("ev-2",), open_questions=("Q-jwks",),
            missing_claim_count=7, model_fit_score=12,
        ),
        OrgCompetingHypothesisSpec(
            hypothesis_id="hyp-3", claim="Pool saturation",
            supporting_evidence_ids=("ev-3",), open_questions=("Q-pool",),
            missing_claim_count=3, model_fit_score=45,
        ),
    )
    branches = (
        OrgHypothesisBranchSpec(
            branch_id="br-1-tls", question="Check TLS proxy hop",
            branch_kind="read-discriminator", evidence_refs=("ev-1",),
            predicted_observations={
                "hyp-1": "hop-forged", "hyp-2": "hop-valid", "hyp-3": "hop-valid",
            },
        ),
        OrgHypothesisBranchSpec(
            branch_id="br-2-jwks", question="Check JWKS kid mismatch",
            branch_kind="read-discriminator", evidence_refs=("ev-2",),
            predicted_observations={
                "hyp-1": "kid-ok", "hyp-2": "kid-stale", "hyp-3": "kid-ok",
            },
        ),
        OrgHypothesisBranchSpec(
            branch_id="br-rem-rotate", question="Rotate JWT secret",
            branch_kind="destructive-remediation", evidence_refs=("ev-1",),
            predicted_observations={"hyp-1": "r1", "hyp-2": "r2", "hyp-3": "r3"},
            cell_impacts={
                "hyp-1": "destructive-under-alternative",
                "hyp-2": "benign-observation",
                "hyp-3": "destructive-under-alternative",
            },
        ),
    )

    def _build_ws_cert(client: OrgWorkspaceClient, ws_tag: str, cert_id: str, ws_id: str):
        ws = tmp_path / ws_tag
        ws.mkdir()
        (ws / "case.org").write_text(
            ":PROPERTIES:\n"
            f":ID: root-crl-chain-{ws_tag}\n"
            ":CONTRACT_ID: context.governance.rules.v1\n"
            ":CONTRACT_REVISION: 1\n"
            ":PROJECT_ID: agentic-ai-lab\n"
            ":END:\n"
            f"#+title: Stage 32 CRL Chain Case {ws_tag}\n\n"
            "* TODO Inspect incident evidence\n"
            ":PROPERTIES:\n"
            f":ID: ob-crl-chain-{ws_tag}-1\n"
            ":OBLIGATION_KIND: gate\n"
            ":REQUIRED_EVIDENCE: ev-1\n"
            ":MIN_TRUST_ROLE: observed-fact\n"
            ":DISCLOSURE_FLOOR: 2\n"
            ":END:\n"
            "Stage 32 baseline.\n",
            encoding="utf-8",
        )
        db_path = tmp_path / f"{ws_tag}.sqlite"
        gw = client.for_workspace(ws, db_path).graph_workspace("case.org")
        plan = gw.plan_discriminator_tree(
            ev_nodes, hyps, branches,
            query_valid_time=110, query_knowledge_time=110, evidence_seals=seals,
        )
        gw.record_observation(
            OrgDiscriminatorObservationSpec(
                observation_id=f"obs-1-{ws_tag}", branch_id="br-1-tls",
                evidence_id=f"ev-obs-1-{ws_tag}", observed_value="hop-valid",
                proposer_role="observed-fact", requested_strong_witness=True,
                observed_valid_time=120, observed_knowledge_time=121,
            )
        )
        gw.record_observation(
            OrgDiscriminatorObservationSpec(
                observation_id=f"obs-2-{ws_tag}", branch_id="br-2-jwks",
                evidence_id=f"ev-obs-2-{ws_tag}", observed_value="kid-stale",
                proposer_role="observed-fact", requested_strong_witness=True,
                observed_valid_time=120, observed_knowledge_time=122,
            )
        )
        env = gw.build_handover_envelope(
            plan, ev_nodes, hyps, branches,
            query_valid_time=150, query_knowledge_time=150, evidence_seals=seals,
        )
        verdict = gw.evaluate_handover_approval(
            env,
            OrgHandoverApprovalAttestationSpec(
                attestation_id=f"apr-{ws_tag}",
                envelope_digest=env.envelope_digest,
                target_branch_id="br-rem-rotate",
                approver_id="sec-lead@example.org",
                approver_role="signed-attestation",
                cedar_decision="permit",
                cedar_policy_digest="sha256:cedar-91",
                signature_ref="sig:kms-91",
                rationale="Approved converged remediation",
            ),
            ev_nodes, query_valid_time=160, query_knowledge_time=160, evidence_seals=seals,
        )
        s0 = gw.seal_audit_archive(
            f"seal-0-{ws_tag}", verdict, ev_nodes, hyps, branches,
            prev_seal_digest="", sealed_at=175,
            approval_time=160, expires_at=500, audit_time=170, verification_time=170,
            query_valid_time=170, query_knowledge_time=170, evidence_seals=seals,
        )
        assert s0.appended_entry is not None
        for att_id, aud_id, signed_at in (
            (f"att-a-{ws_tag}", "auditor-alice@example.org", 150),
            (f"att-b-{ws_tag}", "auditor-bob@example.org", 160),
        ):
            rec = gw.record_auditor_attestation(
                OrgIndependentAuditorAttestationSpec(
                    attestation_id=att_id,
                    auditor_id=aud_id,
                    auditor_role="signed-attestation",
                    verified_seal_digest=s0.head_seal_digest,
                    verified_archive_digest=s0.appended_entry.archive_digest,
                    verified_envelope_digest=env.envelope_digest,
                    signed_at=signed_at,
                )
            )
            assert rec.status == "recorded"
        return gw.export_audit_certificate(
            cert_id, ws_id, target_seal_digest=s0.head_seal_digest,
            required_quorum=2, exported_at=200,
        )

    with OrgWorkspaceClient(repo_root=REPO_ROOT) as client:
        c1 = _build_ws_cert(client, "ws_chain_alpha", "cert-chain-alpha", "workspace-chain-alpha")
        c2 = _build_ws_cert(client, "ws_chain_beta", "cert-chain-beta", "workspace-chain-beta")

        k_alice = OrgAuditorKeyEpochSpec(
            "auditor-alice@example.org", "active", valid_from=100, valid_until=400
        )
        k_bob_rot = OrgAuditorKeyEpochSpec(
            "auditor-bob@example.org", "rotated-out", valid_from=100, valid_until=180
        )
        spoof_rev = OrgCertificateRevocationSpec(
            "rev-spoof-1", "model-proposal", c1.certificate_id, c1.claimed_certificate_digest, 205
        )
        signed_rev = OrgCertificateRevocationSpec(
            "rev-signed-1", "signed-attestation", c1.certificate_id, c1.claimed_certificate_digest, 205
        )
        pol0 = OrgAuditRevocationPolicySpec(
            "crl-chain-pol-0", evaluation_time=220,
            key_epochs=(k_alice, k_bob_rot), revocations=(spoof_rev,),
        )
        pol1 = OrgAuditRevocationPolicySpec(
            "crl-chain-pol-1", evaluation_time=250,
            key_epochs=(k_alice, k_bob_rot), revocations=(spoof_rev,),
        )
        pol0_rev = OrgAuditRevocationPolicySpec(
            "crl-chain-pol-0-rev", evaluation_time=220,
            key_epochs=(k_alice, k_bob_rot), revocations=(signed_rev,),
        )

        # 1. Build 2-snapshot monotonic CRL chain offline (zero WAL)
        app0 = client.workspace_append_crl_snapshot("snap-0", 210, pol0)
        assert isinstance(app0, OrgCrlSnapshotChainAppendResult)
        assert app0.offline_zero_wal is True
        assert app0.crl_chain_valid is True
        assert app0.chain_length == 1
        assert app0.wal_mutated is False

        app1 = client.workspace_append_crl_snapshot(
            "snap-1", 240, pol1, prev_chain=app0.crl_snapshot_chain
        )
        assert app1.crl_chain_valid is True
        assert app1.head_crl_seq_index == 1
        assert app1.chain_length == 2

        issuers = (
            OrgCrlIssuerAttestationSpec(
                "ia-1", "crl-issuer-alpha", "signed-attestation",
                app1.head_snapshot_digest, signed_at=242,
            ),
            OrgCrlIssuerAttestationSpec(
                "ia-2", "crl-issuer-beta", "signed-attestation",
                app1.head_snapshot_digest, signed_at=243,
            ),
        )
        fp_fresh = OrgCrlFreshnessPolicySpec(
            verifier_now=255, max_crl_age=30, min_crl_seq_index=1, required_issuer_quorum=2
        )

        # 2. Fresh single-cert verification passes offline with zero WAL mutation
        rep_ok = client.workspace_verify_audit_certificate_crl_chain(
            fp_fresh, app1.crl_snapshot_chain, issuers, c1
        )
        assert isinstance(rep_ok, OrgFreshnessVerifiedCertificateReport)
        assert rep_ok.offline_zero_wal is True
        assert rep_ok.status == "valid-fresh-unrevoked"
        assert rep_ok.violations == ()
        assert rep_ok.crl_chain_valid is True
        assert rep_ok.issuer_quorum_reached is True
        assert rep_ok.crl_age == 15
        assert rep_ok.action_authorized is False
        assert rep_ok.wal_mutated is False

        # 3. Stale CRL replay & rollback sequence floor fail closed
        fp_stale = OrgCrlFreshnessPolicySpec(
            verifier_now=290, max_crl_age=30, min_crl_seq_index=1, required_issuer_quorum=2
        )
        rep_stale = client.workspace_verify_audit_certificate_crl_chain(
            fp_stale, app1.crl_snapshot_chain, issuers, c1
        )
        assert rep_stale.status == "rejected-by-crl-chain-or-freshness"
        assert "crl-snapshot-stale" in rep_stale.violations

        fp_rollback = OrgCrlFreshnessPolicySpec(
            verifier_now=255, max_crl_age=30, min_crl_seq_index=2, required_issuer_quorum=2
        )
        rep_rollback = client.workspace_verify_audit_certificate_crl_chain(
            fp_rollback, app1.crl_snapshot_chain, issuers, c1
        )
        assert rep_rollback.status == "rejected-by-crl-chain-or-freshness"
        assert "crl-sequence-rollback-detected" in rep_rollback.violations

        # 4. Silent un-revocation between snap-0 and snap-1 fails closed
        app_rev0 = client.workspace_append_crl_snapshot("snap-rev-0", 210, pol0_rev)
        app_unrev1 = client.workspace_append_crl_snapshot(
            "snap-unrev-1", 240, pol1, prev_chain=app_rev0.crl_snapshot_chain
        )
        assert app_unrev1.crl_chain_valid is False
        rep_unrev = client.workspace_verify_audit_certificate_crl_chain(
            OrgCrlFreshnessPolicySpec(verifier_now=255, max_crl_age=30, min_crl_seq_index=1, required_issuer_quorum=1),
            app_unrev1.crl_snapshot_chain,
            (
                OrgCrlIssuerAttestationSpec(
                    "ia-u1", "crl-issuer-alpha", "signed-attestation",
                    app_unrev1.head_snapshot_digest, signed_at=242,
                ),
            ),
            c1,
        )
        assert rep_unrev.status == "rejected-by-crl-chain-or-freshness"
        assert "invalid-crl-snapshot-chain" in rep_unrev.violations

        # 5. Federated 2-workspace CRL-chain portfolio succeeds offline
        port_ok = client.workspace_evaluate_federated_portfolio_crl_chain(
            fp_fresh, app1.crl_snapshot_chain, issuers, (c1, c2)
        )
        assert isinstance(port_ok, OrgFreshnessVerifiedFederatedPortfolioReport)
        assert port_ok.offline_zero_wal is True
        assert port_ok.status == "all-certificates-fresh-valid-unrevoked"
        assert port_ok.verified_unrevoked_count == 2
        assert port_ok.revoked_or_invalid_count == 0
        assert port_ok.action_authorized is False
        assert port_ok.wal_mutated is False

        # 6. Unknown wire key inside freshness policy fails closed via Core json-proto
        bad_fp = fp_fresh.to_wire_dict()
        bad_fp["forged_extra_field"] = True
        with pytest.raises(GraphEngineError, match="org-context-verify-audit-certificate-crl-chain-rejected"):
            client.workspace_verify_audit_certificate_crl_chain(
                bad_fp, app1.crl_snapshot_chain, issuers, c1
            )


def test_stage33_crl_checkpoint_anchoring_and_bounded_window_compaction(
    tmp_path: Path,
) -> None:
    """Stage 33 / Lean 4 Slice 92 end-to-end Python -> Scheme JSON-Lines RPC:
    zero-WAL 5-snapshot CRL chain compaction into signed checkpoint anchor +
    1-snapshot bounded suffix window, single-cert & 2-workspace federated
    verification, forged checkpoint / oversized window / low quorum / silent
    un-revocation / unknown wire-key fail-closed rejection.
    """
    from agentic_ai_lab_runtime.graph_engine import (
        GraphEngineError,
        GraphOrgWorkspace,
        OrgAuditorKeyEpochSpec,
        OrgAuditRevocationPolicySpec,
        OrgCertificateRevocationSpec,
        OrgCompactedCrlCertificateReport,
        OrgCompactedCrlFederatedPortfolioReport,
        OrgCompactedCrlWindowBundleResult,
        OrgCompetingHypothesisSpec,
        OrgCrlCompactionPolicySpec,
        OrgCrlFreshnessPolicySpec,
        OrgCrlIssuerAttestationSpec,
        OrgDiscriminatorObservationSpec,
        OrgEvidenceBitemporalSealSpec,
        OrgEvidenceLineageNodeSpec,
        OrgHandoverApprovalAttestationSpec,
        OrgHypothesisBranchSpec,
        OrgIndependentAuditorAttestationSpec,
        OrgWorkspaceClient,
    )

    ev_nodes = (
        OrgEvidenceLineageNodeSpec(evidence_id="ev-1", strong=True, fresh=True),
        OrgEvidenceLineageNodeSpec(evidence_id="ev-2", strong=True, fresh=True),
        OrgEvidenceLineageNodeSpec(evidence_id="ev-3", strong=True, fresh=True),
    )
    seals = (
        OrgEvidenceBitemporalSealSpec(
            evidence_id="ev-1", subject_identity="ev-1",
            sealed_valid_time=100, sealed_knowledge_time=100,
        ),
        OrgEvidenceBitemporalSealSpec(
            evidence_id="ev-2", subject_identity="ev-2",
            sealed_valid_time=100, sealed_knowledge_time=100,
        ),
        OrgEvidenceBitemporalSealSpec(
            evidence_id="ev-3", subject_identity="ev-3",
            sealed_valid_time=100, sealed_knowledge_time=100,
        ),
    )
    hyps = (
        OrgCompetingHypothesisSpec(
            hypothesis_id="hyp-1", claim="Spoofed proxy JWT",
            supporting_evidence_ids=("ev-1",), open_questions=("Q-hop",),
            missing_claim_count=1, model_fit_score=99,
        ),
        OrgCompetingHypothesisSpec(
            hypothesis_id="hyp-2", claim="Stale JWKS rotation",
            supporting_evidence_ids=("ev-2",), open_questions=("Q-jwks",),
            missing_claim_count=7, model_fit_score=12,
        ),
        OrgCompetingHypothesisSpec(
            hypothesis_id="hyp-3", claim="Pool saturation",
            supporting_evidence_ids=("ev-3",), open_questions=("Q-pool",),
            missing_claim_count=3, model_fit_score=45,
        ),
    )
    branches = (
        OrgHypothesisBranchSpec(
            branch_id="br-1-tls", question="Check TLS proxy hop",
            branch_kind="read-discriminator", evidence_refs=("ev-1",),
            predicted_observations={
                "hyp-1": "hop-forged", "hyp-2": "hop-valid", "hyp-3": "hop-valid",
            },
        ),
        OrgHypothesisBranchSpec(
            branch_id="br-2-jwks", question="Check JWKS kid mismatch",
            branch_kind="read-discriminator", evidence_refs=("ev-2",),
            predicted_observations={
                "hyp-1": "kid-ok", "hyp-2": "kid-stale", "hyp-3": "kid-ok",
            },
        ),
        OrgHypothesisBranchSpec(
            branch_id="br-rem-rotate", question="Rotate JWT secret",
            branch_kind="destructive-remediation", evidence_refs=("ev-1",),
            predicted_observations={"hyp-1": "r1", "hyp-2": "r2", "hyp-3": "r3"},
            cell_impacts={
                "hyp-1": "destructive-under-alternative",
                "hyp-2": "benign-observation",
                "hyp-3": "destructive-under-alternative",
            },
        ),
    )
    costs = {"br-1-tls": 1, "br-2-jwks": 2, "br-rem-rotate": 1}

    def _export_ws_cert(client: OrgWorkspaceClient, tag: str):
        ws = tmp_path / f"stage33_ws_{tag}"
        ws.mkdir(parents=True)
        (ws / "root.org").write_text(INDEPENDENT_NOTE_ORG, encoding="utf-8")
        db_path = tmp_path / f"stage33_{tag}.sqlite"
        gw = client.for_workspace(ws, db_path).graph_workspace("root.org")
        plan = gw.plan_discriminator_tree(
            ev_nodes, hyps, branches,
            query_valid_time=110, query_knowledge_time=110,
            evidence_seals=seals, branch_costs=costs,
        )
        gw.record_observation(
            OrgDiscriminatorObservationSpec(
                observation_id=f"obs-1-{tag}", branch_id="br-1-tls",
                evidence_id=f"ev-obs-1-{tag}", observed_value="hop-valid",
                proposer_role="observed-fact",
                observed_valid_time=120, observed_knowledge_time=121,
                requested_strong_witness=True,
            )
        )
        gw.record_observation(
            OrgDiscriminatorObservationSpec(
                observation_id=f"obs-2-{tag}", branch_id="br-2-jwks",
                evidence_id=f"ev-obs-2-{tag}", observed_value="kid-stale",
                proposer_role="observed-fact",
                observed_valid_time=120, observed_knowledge_time=122,
                requested_strong_witness=True,
            )
        )
        env = gw.build_handover_envelope(
            plan, ev_nodes, hyps, branches,
            query_valid_time=150, query_knowledge_time=150,
            evidence_seals=seals, branch_costs=costs,
        )
        verdict = gw.evaluate_handover_approval(
            env,
            OrgHandoverApprovalAttestationSpec(
                attestation_id=f"apr-{tag}", envelope_digest=env.envelope_digest,
                target_branch_id="br-rem-rotate", approver_id="sec-lead@example.org",
                approver_role="signed-attestation", cedar_decision="permit",
                cedar_policy_digest="sha256:cedar-s33",
                signature_ref="sig:kms-s33", rationale="Stage 33 signed handoff",
            ),
            ev_nodes, query_valid_time=160, query_knowledge_time=160,
            evidence_seals=seals,
        )
        seal_res = gw.seal_audit_archive(
            f"seal-0-{tag}", verdict, ev_nodes, hyps, branches,
            prev_seal_digest="", sealed_at=175,
            query_valid_time=170, query_knowledge_time=170,
            approval_time=160, expires_at=500, audit_time=170, verification_time=170,
            evidence_seals=seals,
        )
        assert seal_res.appended_entry is not None
        s_dig = seal_res.head_seal_digest
        a_dig = seal_res.appended_entry.archive_digest
        for aid, aud, sat in (
            (f"att-a-{tag}", "aud-alpha", 150),
            (f"att-b-{tag}", "aud-beta", 160),
        ):
            rec = gw.record_auditor_attestation(
                OrgIndependentAuditorAttestationSpec(
                    attestation_id=aid, auditor_id=aud,
                    auditor_role="signed-attestation",
                    verified_seal_digest=s_dig,
                    verified_archive_digest=a_dig,
                    verified_envelope_digest=env.envelope_digest,
                    signed_at=sat,
                )
            )
            assert rec.status == "recorded"
        cert = gw.export_audit_certificate(
            f"cert-{tag}", f"ws-{tag}", target_seal_digest=s_dig,
            required_quorum=2, exported_at=175,
        )
        return gw, cert

    with OrgWorkspaceClient(repo_root=REPO_ROOT) as client:
        gw1, c1 = _export_ws_cert(client, "alpha")
        _gw2, c2 = _export_ws_cert(client, "beta")

        k1 = OrgAuditorKeyEpochSpec("aud-alpha", "active", valid_from=100, valid_until=500)
        k2 = OrgAuditorKeyEpochSpec("aud-beta", "rotated-out", valid_from=100, valid_until=200)
        spoof_rev = OrgCertificateRevocationSpec(
            "rev-spoof", "model-proposal", c1.certificate_id,
            c1.claimed_certificate_digest, revoked_at=205,
        )
        signed_rev = OrgCertificateRevocationSpec(
            "rev-signed", "signed-attestation", c1.certificate_id,
            c1.claimed_certificate_digest, revoked_at=205,
        )

        # 1. Build a 5-snapshot CRL chain offline (zero WAL)
        chain: tuple[dict[str, Any], ...] = ()
        for idx in range(5):
            pub = 200 + idx * 20
            pol = OrgAuditRevocationPolicySpec(
                f"crl-pol-{idx}", evaluation_time=pub + 20,
                key_epochs=(k1, k2), revocations=(spoof_rev,),
            )
            app = client.workspace_append_crl_snapshot(
                f"snap-{idx}", pub, pol, prev_chain=chain
            )
            assert app.crl_chain_valid is True
            chain = app.crl_snapshot_chain

        # 2. Compact 5-snapshot chain at anchor_seq_index=3 via GraphOrgWorkspace facade
        bundle = gw1.compact_crl_chain(
            "cp-py-seq3", chain, anchor_seq_index=3
        )
        assert isinstance(bundle, OrgCompactedCrlWindowBundleResult)
        assert bundle.offline_zero_wal is True
        assert bundle.wal_mutated is False
        assert bundle.original_chain_length == 5
        assert bundle.compacted_suffix_length == 1
        assert bundle.pruned_prefix_count == 3
        assert bundle.compacted_window_valid is True

        cp = bundle.checkpoint
        suffix = bundle.suffix_chain
        head = suffix[-1]
        cp_atts = (
            OrgCrlIssuerAttestationSpec(
                "cp-att-1", "crl-issuer-alpha", "signed-attestation",
                str(cp["checkpoint_digest"]), signed_at=262,
            ),
            OrgCrlIssuerAttestationSpec(
                "cp-att-2", "crl-issuer-beta", "signed-attestation",
                str(cp["checkpoint_digest"]), signed_at=263,
            ),
        )
        head_atts = (
            OrgCrlIssuerAttestationSpec(
                "head-att-1", "crl-issuer-alpha", "signed-attestation",
                str(head["snapshot_digest"]), signed_at=282,
            ),
            OrgCrlIssuerAttestationSpec(
                "head-att-2", "crl-issuer-beta", "signed-attestation",
                str(head["snapshot_digest"]), signed_at=283,
            ),
        )
        fp_ok = OrgCrlFreshnessPolicySpec(
            verifier_now=295, max_crl_age=30, min_crl_seq_index=4, required_issuer_quorum=2
        )
        cp_pol_ok = OrgCrlCompactionPolicySpec(
            freshness_policy=fp_ok, required_checkpoint_quorum=2, max_suffix_window_length=1
        )

        # 3. Single-certificate bounded-window verification passes offline
        rep_ok = client.workspace_verify_audit_certificate_compacted_crl(
            cp_pol_ok, cp, cp_atts, suffix, head_atts, c1
        )
        assert isinstance(rep_ok, OrgCompactedCrlCertificateReport)
        assert rep_ok.offline_zero_wal is True
        assert rep_ok.status == "valid-compacted-fresh-unrevoked"
        assert rep_ok.violations == ()
        assert rep_ok.checkpoint_valid is True
        assert rep_ok.checkpoint_quorum_reached is True
        assert rep_ok.window_bounded is True
        assert rep_ok.suffix_chain_valid is True
        assert rep_ok.head_issuer_quorum_reached is True
        assert rep_ok.action_authorized is False
        assert rep_ok.wal_mutated is False

        # 4. Adversarial: forged checkpoint digest & oversized suffix window fail closed
        cp_forged = dict(cp)
        cp_forged["checkpoint_digest"] = "forged-checkpoint-digest-000"
        rep_forged = client.workspace_verify_audit_certificate_compacted_crl(
            cp_pol_ok, cp_forged, cp_atts, suffix, head_atts, c1
        )
        assert rep_forged.status == "rejected-by-compacted-crl-or-freshness"
        assert "invalid-crl-checkpoint-anchor" in rep_forged.violations

        cp_pol_tight = OrgCrlCompactionPolicySpec(
            freshness_policy=fp_ok, required_checkpoint_quorum=2, max_suffix_window_length=0
        )
        rep_over = client.workspace_verify_audit_certificate_compacted_crl(
            cp_pol_tight, cp, cp_atts, suffix, head_atts, c1
        )
        assert rep_over.status == "rejected-by-compacted-crl-or-freshness"
        assert "suffix-window-exceeds-max-length" in rep_over.violations

        # 5. Adversarial: silent un-revocation across checkpoint boundary fails closed
        pol_rev = OrgAuditRevocationPolicySpec(
            "crl-pol-rev", evaluation_time=280, key_epochs=(k1, k2), revocations=(signed_rev,)
        )
        pol_clean = OrgAuditRevocationPolicySpec(
            "crl-pol-clean", evaluation_time=300, key_epochs=(k1, k2), revocations=(spoof_rev,)
        )
        rev0 = client.workspace_append_crl_snapshot("snap-rev-0", 260, pol_rev)
        rev_bundle = client.workspace_compact_crl_chain("cp-rev", rev0.crl_snapshot_chain)
        erased1 = client.workspace_append_crl_snapshot(
            "snap-erased-1", 280, pol_clean, prev_chain=rev0.crl_snapshot_chain
        )
        cp_rev = rev_bundle.checkpoint
        erased_suffix = (erased1.crl_snapshot_chain[-1],)
        rep_unrev = client.workspace_verify_audit_certificate_compacted_crl(
            OrgCrlCompactionPolicySpec(
                freshness_policy=OrgCrlFreshnessPolicySpec(
                    verifier_now=295, max_crl_age=30, min_crl_seq_index=1, required_issuer_quorum=1
                ),
                required_checkpoint_quorum=1,
                max_suffix_window_length=2,
            ),
            cp_rev,
            (
                OrgCrlIssuerAttestationSpec(
                    "cpr-1", "crl-issuer-alpha", "signed-attestation",
                    str(cp_rev["checkpoint_digest"]), signed_at=262,
                ),
            ),
            erased_suffix,
            (
                OrgCrlIssuerAttestationSpec(
                    "hr-1", "crl-issuer-alpha", "signed-attestation",
                    str(erased_suffix[-1]["snapshot_digest"]), signed_at=282,
                ),
            ),
            c1,
        )
        assert rep_unrev.status == "rejected-by-compacted-crl-or-freshness"
        assert "invalid-compacted-suffix-chain" in rep_unrev.violations

        # 6. Federated 2-workspace bounded-window verification passes offline
        port_ok = client.workspace_evaluate_federated_portfolio_compacted_crl(
            cp_pol_ok, cp, cp_atts, suffix, head_atts, (c1, c2)
        )
        assert isinstance(port_ok, OrgCompactedCrlFederatedPortfolioReport)
        assert port_ok.offline_zero_wal is True
        assert port_ok.status == "all-certificates-compacted-fresh-valid-unrevoked"
        assert port_ok.verified_unrevoked_count == 2
        assert port_ok.revoked_or_invalid_count == 0
        assert port_ok.action_authorized is False
        assert port_ok.wal_mutated is False

        # 7. Unknown wire key inside compaction policy fails closed via Core json-proto
        bad_pol = cp_pol_ok.to_wire_dict()
        bad_pol["forged_extra_field"] = True
        with pytest.raises(GraphEngineError, match="org-context-verify-audit-certificate-compacted-crl-rejected"):
            client.workspace_verify_audit_certificate_compacted_crl(
                bad_pol, cp, cp_atts, suffix, head_atts, c1
            )


def test_stage34_chained_checkpoint_relay_and_crl_issuer_key_epoch(
    tmp_path: Path,
) -> None:
    """Stage 34 / Lean 4 Slice 93 end-to-end Python -> Scheme JSON-Lines RPC:
    zero-WAL multi-epoch CRL-issuer key rotation across 2 chained checkpoint
    relay hops (iss-1/iss-2 rotated-out -> iss-3/iss-4 rotated-out ->
    iss-5/iss-6 active), single-cert & 2-workspace federated portfolio pass,
    plus compromised issuer, out-of-window key epoch, hop overflow, and
    strict json-proto unknown-key fail-closed rejection.
    """
    from agentic_ai_lab_runtime.graph_engine import (
        GraphEngineError,
        OrgAuditorKeyEpochSpec,
        OrgAuditRevocationPolicySpec,
        OrgCertificateRevocationSpec,
        OrgCompetingHypothesisSpec,
        OrgCrlCompactionPolicySpec,
        OrgCrlFreshnessPolicySpec,
        OrgCrlIssuerAttestationSpec,
        OrgCrlIssuerKeyEpochSpec,
        OrgCrlRelayLinkResult,
        OrgCrlRelayPolicySpec,
        OrgDiscriminatorObservationSpec,
        OrgEvidenceBitemporalSealSpec,
        OrgEvidenceLineageNodeSpec,
        OrgHandoverApprovalAttestationSpec,
        OrgHypothesisBranchSpec,
        OrgIndependentAuditorAttestationSpec,
        OrgRelayCrlCertificateReport,
        OrgRelayCrlFederatedPortfolioReport,
        OrgWorkspaceClient,
    )

    ev_nodes = (
        OrgEvidenceLineageNodeSpec(evidence_id="ev-1", strong=True, fresh=True),
        OrgEvidenceLineageNodeSpec(evidence_id="ev-2", strong=True, fresh=True),
        OrgEvidenceLineageNodeSpec(evidence_id="ev-3", strong=True, fresh=True),
    )
    seals = (
        OrgEvidenceBitemporalSealSpec(
            evidence_id="ev-1", subject_identity="ev-1",
            sealed_valid_time=100, sealed_knowledge_time=100,
        ),
        OrgEvidenceBitemporalSealSpec(
            evidence_id="ev-2", subject_identity="ev-2",
            sealed_valid_time=100, sealed_knowledge_time=100,
        ),
        OrgEvidenceBitemporalSealSpec(
            evidence_id="ev-3", subject_identity="ev-3",
            sealed_valid_time=100, sealed_knowledge_time=100,
        ),
    )
    hyps = (
        OrgCompetingHypothesisSpec(
            hypothesis_id="hyp-1", claim="Spoofed proxy JWT",
            supporting_evidence_ids=("ev-1",), open_questions=("Q-hop",),
            missing_claim_count=1, model_fit_score=99,
        ),
        OrgCompetingHypothesisSpec(
            hypothesis_id="hyp-2", claim="Stale JWKS rotation",
            supporting_evidence_ids=("ev-2",), open_questions=("Q-jwks",),
            missing_claim_count=7, model_fit_score=12,
        ),
        OrgCompetingHypothesisSpec(
            hypothesis_id="hyp-3", claim="Pool saturation",
            supporting_evidence_ids=("ev-3",), open_questions=("Q-pool",),
            missing_claim_count=3, model_fit_score=45,
        ),
    )
    branches = (
        OrgHypothesisBranchSpec(
            branch_id="br-1-tls", question="Check TLS proxy hop",
            branch_kind="read-discriminator", evidence_refs=("ev-1",),
            predicted_observations={
                "hyp-1": "hop-forged", "hyp-2": "hop-valid", "hyp-3": "hop-valid",
            },
        ),
        OrgHypothesisBranchSpec(
            branch_id="br-2-jwks", question="Check JWKS kid mismatch",
            branch_kind="read-discriminator", evidence_refs=("ev-2",),
            predicted_observations={
                "hyp-1": "kid-ok", "hyp-2": "kid-stale", "hyp-3": "kid-ok",
            },
        ),
        OrgHypothesisBranchSpec(
            branch_id="br-rem-rotate", question="Rotate JWT secret",
            branch_kind="destructive-remediation", evidence_refs=("ev-1",),
            predicted_observations={"hyp-1": "r1", "hyp-2": "r2", "hyp-3": "r3"},
            cell_impacts={
                "hyp-1": "destructive-under-alternative",
                "hyp-2": "benign-observation",
                "hyp-3": "destructive-under-alternative",
            },
        ),
    )
    costs = {"br-1-tls": 1, "br-2-jwks": 2, "br-rem-rotate": 1}

    def _export_ws_cert(client: OrgWorkspaceClient, tag: str):
        ws = tmp_path / f"stage34_ws_{tag}"
        ws.mkdir(parents=True)
        (ws / "root.org").write_text(INDEPENDENT_NOTE_ORG, encoding="utf-8")
        db_path = tmp_path / f"stage34_{tag}.sqlite"
        gw = client.for_workspace(ws, db_path).graph_workspace("root.org")
        plan = gw.plan_discriminator_tree(
            ev_nodes, hyps, branches,
            query_valid_time=110, query_knowledge_time=110,
            evidence_seals=seals, branch_costs=costs,
        )
        gw.record_observation(
            OrgDiscriminatorObservationSpec(
                observation_id=f"obs-1-{tag}", branch_id="br-1-tls",
                evidence_id=f"ev-obs-1-{tag}", observed_value="hop-valid",
                proposer_role="observed-fact",
                observed_valid_time=120, observed_knowledge_time=121,
                requested_strong_witness=True,
            )
        )
        gw.record_observation(
            OrgDiscriminatorObservationSpec(
                observation_id=f"obs-2-{tag}", branch_id="br-2-jwks",
                evidence_id=f"ev-obs-2-{tag}", observed_value="kid-stale",
                proposer_role="observed-fact",
                observed_valid_time=120, observed_knowledge_time=122,
                requested_strong_witness=True,
            )
        )
        env = gw.build_handover_envelope(
            plan, ev_nodes, hyps, branches,
            query_valid_time=150, query_knowledge_time=150,
            evidence_seals=seals, branch_costs=costs,
        )
        verdict = gw.evaluate_handover_approval(
            env,
            OrgHandoverApprovalAttestationSpec(
                attestation_id=f"apr-{tag}", envelope_digest=env.envelope_digest,
                target_branch_id="br-rem-rotate", approver_id="sec-lead@example.org",
                approver_role="signed-attestation", cedar_decision="permit",
                cedar_policy_digest="sha256:cedar-s34",
                signature_ref="sig:kms-s34", rationale="Stage 34 signed handoff",
            ),
            ev_nodes, query_valid_time=160, query_knowledge_time=160,
            evidence_seals=seals,
        )
        seal_res = gw.seal_audit_archive(
            f"seal-0-{tag}", verdict, ev_nodes, hyps, branches,
            prev_seal_digest="", sealed_at=175,
            query_valid_time=170, query_knowledge_time=170,
            approval_time=160, expires_at=500, audit_time=170, verification_time=170,
            evidence_seals=seals,
        )
        assert seal_res.appended_entry is not None
        s_dig = seal_res.head_seal_digest
        a_dig = seal_res.appended_entry.archive_digest
        for aid, aud, sat in (
            (f"att-a-{tag}", "aud-alpha", 150),
            (f"att-b-{tag}", "aud-beta", 160),
        ):
            rec = gw.record_auditor_attestation(
                OrgIndependentAuditorAttestationSpec(
                    attestation_id=aid, auditor_id=aud,
                    auditor_role="signed-attestation",
                    verified_seal_digest=s_dig,
                    verified_archive_digest=a_dig,
                    verified_envelope_digest=env.envelope_digest,
                    signed_at=sat,
                )
            )
            assert rec.status == "recorded"
        cert = gw.export_audit_certificate(
            f"cert-{tag}", f"ws-{tag}", target_seal_digest=s_dig,
            required_quorum=2, exported_at=175,
        )
        return gw, cert

    with OrgWorkspaceClient(repo_root=REPO_ROOT) as client:
        gw1, c1 = _export_ws_cert(client, "alpha")
        _gw2, c2 = _export_ws_cert(client, "beta")

        aud_k1 = OrgAuditorKeyEpochSpec("aud-alpha", "active", valid_from=100, valid_until=600)
        aud_k2 = OrgAuditorKeyEpochSpec("aud-beta", "rotated-out", valid_from=100, valid_until=200)
        spoof_rev = OrgCertificateRevocationSpec(
            "rev-spoof", "model-proposal", c1.certificate_id,
            c1.claimed_certificate_digest, revoked_at=205,
        )

        # 1. Build a 6-snapshot multi-epoch CRL chain offline (zero WAL): seq 0..5
        chain: tuple[dict[str, Any], ...] = ()
        for idx in range(6):
            pub = 200 + idx * 40  # 200, 240, 280, 320, 360, 400
            pol = OrgAuditRevocationPolicySpec(
                f"crl-pol-{idx}", evaluation_time=pub + 10,
                key_epochs=(aud_k1, aud_k2), revocations=(spoof_rev,),
            )
            app = client.workspace_append_crl_snapshot(
                f"snap-{idx}", pub, pol, prev_chain=chain
            )
            assert app.crl_chain_valid is True
            chain = app.crl_snapshot_chain

        # 2. Extract 3 checkpoints at seq 1 (t=240), seq 3 (t=320), seq 4 (t=360) + 1-snap suffix (seq 5, t=400)
        b0 = gw1.compact_crl_chain("cp-epoch-0", chain[:2], anchor_seq_index=1)
        b1 = gw1.compact_crl_chain("cp-epoch-1", chain[:4], anchor_seq_index=3)
        b2 = gw1.compact_crl_chain("cp-epoch-2", chain, anchor_seq_index=4)
        cp0, cp1, cp2 = b0.checkpoint, b1.checkpoint, b2.checkpoint
        suffix = b2.suffix_chain
        head = suffix[-1]

        # 3. 3-epoch CRL-issuer key-rotation registry:
        #    Epoch 1 (iss-1, iss-2): rotated-out, valid [180, 330] -> signed cp0 (t=242) & relay-0->1 (t=322 >= cp1.t=320)
        #    Epoch 2 (iss-3, iss-4): rotated-out, valid [320, 380] -> signed relay-1->2 (t=362 >= cp2.t=360)
        #    Epoch 3 (iss-5, iss-6): active,      valid [360, 500] -> signed head snap-5 (t=405 >= head.t=400)
        issuer_keys = (
            OrgCrlIssuerKeyEpochSpec("iss-1", "rotated-out", key_epoch=1, valid_from=180, valid_until=330),
            OrgCrlIssuerKeyEpochSpec("iss-2", "rotated-out", key_epoch=1, valid_from=180, valid_until=330),
            OrgCrlIssuerKeyEpochSpec("iss-3", "rotated-out", key_epoch=2, valid_from=320, valid_until=380),
            OrgCrlIssuerKeyEpochSpec("iss-4", "rotated-out", key_epoch=2, valid_from=320, valid_until=380),
            OrgCrlIssuerKeyEpochSpec("iss-5", "active", key_epoch=3, valid_from=360, valid_until=500),
            OrgCrlIssuerKeyEpochSpec("iss-6", "active", key_epoch=3, valid_from=360, valid_until=500),
        )

        cp0_atts = (
            OrgCrlIssuerAttestationSpec("a0-1", "iss-1", "signed-attestation", str(cp0["checkpoint_digest"]), signed_at=242),
            OrgCrlIssuerAttestationSpec("a0-2", "iss-2", "signed-attestation", str(cp0["checkpoint_digest"]), signed_at=243),
        )
        # Create canonical relay links via zero-WAL RPC (computes relay_link_digest)
        link0_seed = gw1.create_crl_relay_link("link-0-to-1", cp0, cp1, ())
        assert isinstance(link0_seed, OrgCrlRelayLinkResult)
        assert link0_seed.offline_zero_wal is True
        assert link0_seed.wal_mutated is False
        link0 = gw1.create_crl_relay_link(
            "link-0-to-1",
            cp0,
            cp1,
            (
                OrgCrlIssuerAttestationSpec("r0-1", "iss-1", "signed-attestation", link0_seed.relay_link_digest, signed_at=322),
                OrgCrlIssuerAttestationSpec("r0-2", "iss-2", "signed-attestation", link0_seed.relay_link_digest, signed_at=323),
            ),
        )
        link1_seed = gw1.create_crl_relay_link("link-1-to-2", cp1, cp2, ())
        link1 = gw1.create_crl_relay_link(
            "link-1-to-2",
            cp1,
            cp2,
            (
                OrgCrlIssuerAttestationSpec("r1-1", "iss-3", "signed-attestation", link1_seed.relay_link_digest, signed_at=362),
                OrgCrlIssuerAttestationSpec("r1-2", "iss-4", "signed-attestation", link1_seed.relay_link_digest, signed_at=363),
            ),
        )
        head_atts = (
            OrgCrlIssuerAttestationSpec("h-1", "iss-5", "signed-attestation", str(head["snapshot_digest"]), signed_at=405),
            OrgCrlIssuerAttestationSpec("h-2", "iss-6", "signed-attestation", str(head["snapshot_digest"]), signed_at=406),
        )

        fp_ok = OrgCrlFreshnessPolicySpec(
            verifier_now=415, max_crl_age=30, min_crl_seq_index=5, required_issuer_quorum=2
        )
        cp_pol_ok = OrgCrlCompactionPolicySpec(
            freshness_policy=fp_ok, required_checkpoint_quorum=2, max_suffix_window_length=1
        )
        relay_pol_ok = OrgCrlRelayPolicySpec(
            compaction_policy=cp_pol_ok, required_relay_quorum=2, max_relay_hops=2
        )

        # 4. Single-certificate verification across 3 rotated CRL-issuer key epochs passes offline
        rep_ok = gw1.verify_audit_certificate_checkpoint_relay(
            relay_pol_ok, issuer_keys, cp0, cp0_atts, (link0, link1), suffix, head_atts, c1
        )
        assert isinstance(rep_ok, OrgRelayCrlCertificateReport)
        assert rep_ok.offline_zero_wal is True
        assert rep_ok.wal_mutated is False
        assert rep_ok.status == "valid-relay-fresh-unrevoked"
        assert rep_ok.violations == ()
        assert rep_ok.trust_anchor_checkpoint_id == "cp-epoch-0"
        assert rep_ok.final_checkpoint_id == "cp-epoch-2"
        assert rep_ok.relay_hop_count == 2
        assert rep_ok.suffix_window_length == 1
        assert rep_ok.trust_anchor_valid is True
        assert rep_ok.trust_anchor_quorum_reached is True
        assert rep_ok.relay_hops_bounded is True
        assert rep_ok.relay_chain_valid is True
        assert rep_ok.suffix_window_bounded is True
        assert rep_ok.suffix_chain_valid is True
        assert rep_ok.head_issuer_quorum_reached is True
        assert rep_ok.certificate_crl_report.status == "valid-unrevoked"
        assert rep_ok.action_authorized is False

        # 5. Federated 2-workspace portfolio verification passes offline across 3 key epochs
        port_ok = gw1.evaluate_federated_portfolio_checkpoint_relay(
            relay_pol_ok, issuer_keys, cp0, cp0_atts, (link0, link1), suffix, head_atts, (c1, c2)
        )
        assert isinstance(port_ok, OrgRelayCrlFederatedPortfolioReport)
        assert port_ok.offline_zero_wal is True
        assert port_ok.wal_mutated is False
        assert port_ok.status == "all-certificates-relay-fresh-valid-unrevoked"
        assert port_ok.violations == ()
        assert port_ok.verified_unrevoked_count == 2
        assert port_ok.revoked_or_invalid_count == 0
        assert port_ok.action_authorized is False

        # 6. Adversarial: compromised CRL-issuer retroactively invalidates relay hop (even inside old window)
        compromised_keys = (
            OrgCrlIssuerKeyEpochSpec("iss-1", "compromised-revoked", key_epoch=1, valid_from=180, valid_until=260),
            *issuer_keys[1:],
        )
        rep_comp = gw1.verify_audit_certificate_checkpoint_relay(
            relay_pol_ok, compromised_keys, cp0, cp0_atts, (link0, link1), suffix, head_atts, c1
        )
        assert rep_comp.status == "rejected-by-relay-crl-or-key-epoch"
        assert "trust-anchor-quorum-below-threshold" in rep_comp.violations
        assert "invalid-checkpoint-relay-chain" in rep_comp.violations

        # 7. Adversarial: relay hop overflow (max_relay_hops=1 with 2 hops) fails closed
        relay_pol_tight = OrgCrlRelayPolicySpec(
            compaction_policy=cp_pol_ok, required_relay_quorum=2, max_relay_hops=1
        )
        rep_hops = gw1.verify_audit_certificate_checkpoint_relay(
            relay_pol_tight, issuer_keys, cp0, cp0_atts, (link0, link1), suffix, head_atts, c1
        )
        assert rep_hops.status == "rejected-by-relay-crl-or-key-epoch"
        assert "relay-hops-exceed-max-length" in rep_hops.violations

        # 8. Adversarial: out-of-window head issuer signature fails closed
        stale_head_atts = (
            OrgCrlIssuerAttestationSpec("h-1-late", "iss-5", "signed-attestation", str(head["snapshot_digest"]), signed_at=550),
            OrgCrlIssuerAttestationSpec("h-2", "iss-6", "signed-attestation", str(head["snapshot_digest"]), signed_at=406),
        )
        rep_oow = gw1.verify_audit_certificate_checkpoint_relay(
            relay_pol_ok, issuer_keys, cp0, cp0_atts, (link0, link1), suffix, stale_head_atts, c1
        )
        assert rep_oow.status == "rejected-by-relay-crl-or-key-epoch"
        assert "head-issuer-quorum-below-threshold" in rep_oow.violations

        # 9. Adversarial: strict Core json-proto rejects unknown wire key inside relay_policy
        bad_rp = relay_pol_ok.to_wire_dict()
        bad_rp["forged_extra_field"] = True
        with pytest.raises(
            GraphEngineError,
            match="org-context-verify-audit-certificate-checkpoint-relay-rejected",
        ):
            gw1.verify_audit_certificate_checkpoint_relay(
                bad_rp, issuer_keys, cp0, cp0_atts, (link0, link1), suffix, head_atts, c1
            )





















