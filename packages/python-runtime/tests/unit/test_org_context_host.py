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
    OrgEditOpSpec,
    OrgEvidenceSpec,
    OrgFleetProposalSpec,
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
                base_import_digest=snap_before.import_digest,
                edit_ops=(
                    OrgEditOpSpec.upsert_properties("gate-stage-architecture", {"PY_A": "v1"}),
                ),
            ),
            OrgFleetProposalSpec(
                actor_id="agent/py-c",
                task_id="t-py-b",
                worktree="wt/py-c",
                base_doc_digest=snap_before.entry_doc_digest,
                base_import_digest=snap_before.import_digest,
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
                base_import_digest=snap_after.import_digest,
                edit_ops=(
                    OrgEditOpSpec.upsert_properties("gate-stage-implementation", {"X": "1"}),
                ),
            ),
            OrgFleetProposalSpec(
                actor_id="agent/py-d",
                task_id="t-c2",
                worktree="wt/c2",
                base_doc_digest=snap_after.entry_doc_digest,
                base_import_digest=snap_after.import_digest,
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
                    base_import_digest=snap_pre.import_digest,
                    edit_ops=(
                        OrgEditOpSpec.upsert_properties("gate-stage-architecture", {"WARM_A": "1"}),
                    ),
                ),
                OrgFleetProposalSpec(
                    actor_id="agent/w-c",
                    task_id="t-w2",
                    worktree="wt/w2",
                    base_doc_digest=snap_pre.entry_doc_digest,
                    base_import_digest=snap_pre.import_digest,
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
                    base_import_digest=snap_post.import_digest,
                    edit_ops=(
                        OrgEditOpSpec.upsert_properties("gate-stage-implementation", {"K": "1"}),
                    ),
                ),
                OrgFleetProposalSpec(
                    actor_id="agent/w-d",
                    task_id="t-x2",
                    worktree="wt/x2",
                    base_doc_digest=snap_post.entry_doc_digest,
                    base_import_digest=snap_post.import_digest,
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

