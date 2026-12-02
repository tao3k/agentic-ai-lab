-- SPDX-FileCopyrightText: 2026 tao3k team and Contributors
-- SPDX-License-Identifier: Apache-2.0 AND LGPL-2.1-or-later

import «66-org-context-session-fleet-workspace-host»
import «67-json-wire-decoder-and-cross-language-host-boundary»

/-!
# Slice 68: Persistent JSON-Lines (`serve-stdio`) Host Session Isolation,
#           Request-ID Correlation & Warm-vs-Cold Extensional Equivalence

Formal kernel backing Stage 9:
  - `modules/graph-engine/features/sqlite-turso/org-workspace-host.ss`
    (`org-workspace-host-handle-json-request`, `org-workspace-host-serve-stdio!`)
  - `packages/python-runtime/src/agentic_ai_lab_runtime/_org_context_host.py`
    (`OrgWorkspaceClient` persistent `serve-stdio` context manager)

Proves three load-bearing persistent-host invariants:
  1. **Request-ID Correlation & Zero-Escalation RPC Framing**:
     A client validates an RPC frame ONLY when `resp.respId = req.reqId`,
     `resp.actionAuthorized = false`, and `(resp.ok, resp.exitCode)` satisfies
     the Slice 67 exit-code homomorphism.
  2. **Per-Request Fault Isolation & Memo Soundness Preservation**:
     A malformed JSON line or rejected mutation leaves BOTH `(WAL, Disk)`
     bit-for-bit invariant AND `MemoSound` preserved, emits `exitCode = 2`,
     and never poisons subsequent requests in the same warm session.
  3. **Warm Persistent vs. Cold One-Shot Extensional Equivalence**:
     For ANY finite stream of requests, running on a warm persistent server
     sharing a sound content-addressed contract memo produces the EXACT SAME
     sequence of `(reqId, exitCode, ok)` responses and final `(WAL, Disk)`
     state as running every request in an isolated cold process (`memo = []`).
-/

namespace PersistentJsonlHostSessionIsolation

open OrgContextSessionFleetHost
open JsonWireCrossLanguageHostBoundary

/-! ## Section 1: Request-ID Correlation & RPC Frame Validation -/

structure RpcFrameResponse where
  respId : Nat
  exitCode : Nat
  ok : Bool
  actionAuthorized : Bool
  deriving DecidableEq, Repr

inductive RpcFrameError where
  | requestIdMismatch
  | wireError (err : ClientWireError)
  deriving DecidableEq, Repr

def validateRpcFrame (expectedId : Nat) (frame : RpcFrameResponse) :
    Except RpcFrameError Bool :=
  if frame.respId != expectedId then
    .error .requestIdMismatch
  else
    match validateClientWireResponse
      { exitCode := frame.exitCode, ok := frame.ok, actionAuthorized := frame.actionAuthorized } with
    | .error e => .error (.wireError e)
    | .ok b => .ok b

theorem rpc_frame_id_mismatch_rejected
    (expectedId : Nat) (frame : RpcFrameResponse)
    (hNe : frame.respId ≠ expectedId) :
    validateRpcFrame expectedId frame = .error .requestIdMismatch := by
  have hBne : (frame.respId != expectedId) = true := by
    simp [hNe]
  simp [validateRpcFrame, hBne]

theorem rpc_frame_authority_escalation_rejected
    (expectedId : Nat) (frame : RpcFrameResponse)
    (hId : frame.respId = expectedId)
    (hEsc : frame.actionAuthorized = true) :
    validateRpcFrame expectedId frame = .error (.wireError .authorityEscalationBlocked) := by
  simp [validateRpcFrame, hId, client_blocks_any_action_authorized_claim, hEsc]

theorem rpc_frame_ok_true_guarantees_correlation_inert_and_zero_exit
    (expectedId : Nat) (frame : RpcFrameResponse)
    (hVal : validateRpcFrame expectedId frame = .ok true) :
    frame.respId = expectedId ∧ frame.actionAuthorized = false ∧ frame.ok = true ∧ frame.exitCode = 0 := by
  unfold validateRpcFrame at hVal
  by_cases hId : frame.respId = expectedId
  · simp only [hId, bne_self_eq_false, Bool.false_eq_true, ↓reduceIte] at hVal
    cases hWire : validateClientWireResponse
      { exitCode := frame.exitCode, ok := frame.ok, actionAuthorized := frame.actionAuthorized } with
    | error e =>
        simp [hWire] at hVal
    | ok b =>
        simp [hWire] at hVal
        subst hVal
        rcases client_ok_true_guarantees_inert_and_zero_exit _ hWire with ⟨hAuth, hOk, hExit⟩
        exact ⟨hId, hAuth, hOk, hExit⟩
  · have hBne : (frame.respId != expectedId) = true := by simp [hId]
    simp [hBne] at hVal

/-! ## Section 2: Per-Request Fault Isolation & Warm vs. Cold Equivalence -/

inductive HostRpcCommand where
  | malformedJson
  | inspectDoc (contractKey : ContractEvalKey)
  | mutateDoc (contractKey : ContractEvalKey)
              (rawRole : String)
              (rawOps : List String)
              (guards : FleetCommitGuards)
              (mergedAfterDigest : Digest)
  deriving DecidableEq, Repr

structure HostRpcRequest where
  reqId : Nat
  cmd : HostRpcCommand
  deriving DecidableEq, Repr

structure WarmServerState where
  memo : ContractMemo
  ws : PersistentWorkspaceState
  deriving DecidableEq, Repr

def stepWarmServer
    (evalFresh : ContractEvalKey → Bool)
    (st : WarmServerState)
    (req : HostRpcRequest) :
    RpcFrameResponse × WarmServerState :=
  match req.cmd with
  | .malformedJson =>
      ({ respId := req.reqId, exitCode := 2, ok := false, actionAuthorized := false }, st)
  | .inspectDoc ck =>
      let (ok, nextMemo) := evalWithMemo evalFresh st.memo ck
      ({ respId := req.reqId, exitCode := emitHostExitCode ok, ok := ok, actionAuthorized := false },
       { memo := nextMemo, ws := st.ws })
  | .mutateDoc ck rawRole rawOps guards mergedAfter =>
      let (contractOk, nextMemo) := evalWithMemo evalFresh st.memo ck
      if contractOk then
        let (ec, ok, nextWs) := executeCrossLanguageMutation st.ws rawRole rawOps guards mergedAfter
        ({ respId := req.reqId, exitCode := ec, ok := ok, actionAuthorized := false },
         { memo := nextMemo, ws := nextWs })
      else
        ({ respId := req.reqId, exitCode := 2, ok := false, actionAuthorized := false },
         { memo := nextMemo, ws := st.ws })

def stepColdOneShot
    (evalFresh : ContractEvalKey → Bool)
    (ws : PersistentWorkspaceState)
    (req : HostRpcRequest) :
    RpcFrameResponse × PersistentWorkspaceState :=
  let (resp, st') := stepWarmServer evalFresh { memo := [], ws := ws } req
  (resp, st'.ws)

theorem stepWarmServer_preserves_memo_soundness
    (evalFresh : ContractEvalKey → Bool)
    (st : WarmServerState)
    (req : HostRpcRequest)
    (hSound : MemoSound evalFresh st.memo) :
    MemoSound evalFresh (stepWarmServer evalFresh st req).2.memo := by
  unfold stepWarmServer
  cases hCmd : req.cmd with
  | malformedJson =>
      exact hSound
  | inspectDoc ck =>
      exact evalWithMemo_preserves_soundness evalFresh st.memo ck hSound
  | mutateDoc ck rawRole rawOps guards mergedAfter =>
      dsimp only
      split
      · exact evalWithMemo_preserves_soundness evalFresh st.memo ck hSound
      · exact evalWithMemo_preserves_soundness evalFresh st.memo ck hSound

theorem stepWarmServer_malformed_isolated
    (evalFresh : ContractEvalKey → Bool)
    (st : WarmServerState)
    (reqId : Nat) :
    stepWarmServer evalFresh st { reqId := reqId, cmd := .malformedJson } =
      ({ respId := reqId, exitCode := 2, ok := false, actionAuthorized := false }, st) :=
  rfl

theorem stepWarmServer_matches_cold_oneshot
    (evalFresh : ContractEvalKey → Bool)
    (st : WarmServerState)
    (req : HostRpcRequest)
    (hSound : MemoSound evalFresh st.memo) :
    (stepWarmServer evalFresh st req).1 = (stepColdOneShot evalFresh st.ws req).1 ∧
    (stepWarmServer evalFresh st req).2.ws = (stepColdOneShot evalFresh st.ws req).2 := by
  have hEmptySound : MemoSound evalFresh [] := by
    intro k v hMem
    cases hMem
  unfold stepColdOneShot stepWarmServer
  cases hCmd : req.cmd with
  | malformedJson =>
      exact ⟨rfl, rfl⟩
  | inspectDoc ck =>
      have hWarmEq : (evalWithMemo evalFresh st.memo ck).1 = evalFresh ck :=
        evalWithMemo_result_eq_fresh evalFresh st.memo ck hSound
      have hColdEq : (evalWithMemo evalFresh [] ck).1 = evalFresh ck :=
        evalWithMemo_result_eq_fresh evalFresh [] ck hEmptySound
      simp [hWarmEq, hColdEq]
  | mutateDoc ck rawRole rawOps guards mergedAfter =>
      have hWarmEq : (evalWithMemo evalFresh st.memo ck).1 = evalFresh ck :=
        evalWithMemo_result_eq_fresh evalFresh st.memo ck hSound
      have hColdEq : (evalWithMemo evalFresh [] ck).1 = evalFresh ck :=
        evalWithMemo_result_eq_fresh evalFresh [] ck hEmptySound
      dsimp only
      rw [hWarmEq, hColdEq]
      cases evalFresh ck <;> exact ⟨rfl, rfl⟩

/-! ## Section 3: Multi-Request Stream Equivalence (Warm Persistent = Cold One-Shot) -/

def runWarmStream
    (evalFresh : ContractEvalKey → Bool)
    (st : WarmServerState) :
    List HostRpcRequest → List RpcFrameResponse × WarmServerState
  | [] => ([], st)
  | r :: rs =>
      let (resp, st1) := stepWarmServer evalFresh st r
      let (resps, stFinal) := runWarmStream evalFresh st1 rs
      (resp :: resps, stFinal)

def runColdStream
    (evalFresh : ContractEvalKey → Bool)
    (ws : PersistentWorkspaceState) :
    List HostRpcRequest → List RpcFrameResponse × PersistentWorkspaceState
  | [] => ([], ws)
  | r :: rs =>
      let (resp, ws1) := stepColdOneShot evalFresh ws r
      let (resps, wsFinal) := runColdStream evalFresh ws1 rs
      (resp :: resps, wsFinal)

theorem warm_persistent_stream_equivalent_to_cold_oneshot
    (evalFresh : ContractEvalKey → Bool)
    (reqs : List HostRpcRequest)
    (st : WarmServerState)
    (hSound : MemoSound evalFresh st.memo) :
    (runWarmStream evalFresh st reqs).1 = (runColdStream evalFresh st.ws reqs).1 ∧
    (runWarmStream evalFresh st reqs).2.ws = (runColdStream evalFresh st.ws reqs).2 := by
  induction reqs generalizing st with
  | nil =>
      exact ⟨rfl, rfl⟩
  | cons r rs ih =>
      unfold runWarmStream runColdStream
      rcases stepWarmServer_matches_cold_oneshot evalFresh st r hSound with ⟨hResp, hWs⟩
      have hSound1 : MemoSound evalFresh (stepWarmServer evalFresh st r).2.memo :=
        stepWarmServer_preserves_memo_soundness evalFresh st r hSound
      rcases ih (stepWarmServer evalFresh st r).2 hSound1 with ⟨hTailResp, hTailWs⟩
      dsimp only
      rw [hWs] at hTailResp hTailWs
      exact ⟨by rw [hResp, hTailResp], hTailWs⟩

end PersistentJsonlHostSessionIsolation
