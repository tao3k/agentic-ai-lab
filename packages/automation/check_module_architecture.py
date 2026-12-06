#!/usr/bin/env python3
# SPDX-FileCopyrightText: 2026 tao3k team and Contributors
# SPDX-License-Identifier: Apache-2.0 AND LGPL-2.1-or-later

"""Gate 2 static architecture & RFC 169 source-role invariant checker.

Enforces Library-vs-Instance isolation, canonical source-role purity
(types / func / objects / config / interface), fail-closed error handling,
zero hardcoded user paths, and zero blueprint-tag namespace pollution.

Usage:
    python3 packages/automation/check_module_architecture.py
    python3 packages/automation/check_module_architecture.py --strict-all
"""

from __future__ import annotations

import argparse
import os
import re
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
MODULES_DIR = ROOT / "modules"
UI_DIR = ROOT / "user-interface"

# Modules already converged to strict RFC 169 role purity (0 exemptions allowed).
ENFORCED_MODULES = {
    "ai-agentic-context",
    "ai-agentic-context/features/document",
    "custom-task",
    "docker",
    "governance",
    "governor",
    "proof",
    "query",
    "standards",
    "text",
}

IO_PRIMITIVE_RE = re.compile(
    r"\b(?:open-process|run-process|call-with-input-file|call-with-output-file|"
    r"create-directory|delete-file|rename-file|file-exists\?|directory-files|"
    r"sqlite-open|open-input-file|open-output-file)\b"
)
UI_LEAK_RE = re.compile(r"user-interface/|scenarios/|/Users/|/home/")
BLUEPRINT_TAG_RE = re.compile(r"\b(?:AC\d{2}|Wave\d+|M[0-9]+[-_]|P[0-9]+[-_]|B[0-9]+[-_])")
SWALLOW_EXN_RE = re.compile(
    r"\(\s*with-catch\s+\(\s*lambda\s+\(\s*_[A-Za-z0-9_-]*\s*\)\s*(?:#f|#t|'\(\))\s*\)"
)
FUNC_IMPORTS_OBJECTS_RE = re.compile(r'(?:"(?:\./)?objects\.ss"|/objects\b)')


def strip_comments(text: str) -> str:
    return re.sub(r";[^\n]*", "", text)


def count_forms(code: str) -> dict[str, int]:
    return {
        "def_fn": len(re.findall(r"\(\s*def\s+\(", code)),
        "poo_def": len(re.findall(r"\(\s*\.def\b", code)),
        "deftype": len(re.findall(r"\(\s*define-type\b", code)),
        "macro": len(re.findall(r"\(\s*(?:defrules|defrule|defsyntax|defsyntax-call)\b", code)),
        "io": len(IO_PRIMITIVE_RE.findall(code)),
        "swallow": len(SWALLOW_EXN_RE.findall(code)),
    }


def check_file(path: Path, rel_mod: str, role: str, strict: bool) -> list[str]:
    violations: list[str] = []
    text = path.read_text(encoding="utf-8", errors="replace")
    code = strip_comments(text)
    rel = path.relative_to(ROOT).as_posix()
    stats = count_forms(code)

    # Rule 2 & 4a (global, 0 exemptions): zero UI/scenario/personal-path leaks in modules/
    for lineno, line in enumerate(text.splitlines(), 1):
        if line.lstrip().startswith(";"):
            continue
        if UI_LEAK_RE.search(line):
            violations.append(f"[Rule-2/4a:ui-or-user-path-leak] {rel}:{lineno}")

    if not strict:
        return violations

    # Rule 1a: config.ss must be pure declarative data
    if role == "config.ss":
        if stats["def_fn"] > 0:
            violations.append(f"[Rule-1a:config-has-functions] {rel} (def_fn={stats['def_fn']})")
        if stats["deftype"] > 0:
            violations.append(f"[Rule-1a:config-has-types] {rel}")
        if stats["macro"] > 0:
            violations.append(f"[Rule-1a:config-has-macros] {rel}")
        if stats["io"] > 0:
            violations.append(f"[Rule-1a:config-has-io] {rel}")

    # Rule 1b: objects.ss must hold prototypes/operations, not bare algorithm dumps
    elif role == "objects.ss":
        if stats["deftype"] > 0:
            violations.append(f"[Rule-1b:objects-has-types] {rel}")
        if stats["macro"] > 0:
            violations.append(f"[Rule-1b:objects-has-macros] {rel}")
        if stats["io"] > 0:
            violations.append(f"[Rule-1b:objects-has-io] {rel}")
        # Allow at most 1 thin specialization/refinement helper (e.g. EnableMemory / factory)
        if stats["def_fn"] > 1:
            violations.append(f"[Rule-1b:objects-has-bare-functions] {rel} (def_fn={stats['def_fn']})")

    # Rule 1c: func.ss must be pure functions (no .def, no I/O, no objects.ss import)
    elif role == "func.ss":
        if stats["poo_def"] > 0:
            violations.append(f"[Rule-1c:func-has-poo-def] {rel}")
        if stats["deftype"] > 0:
            violations.append(f"[Rule-1c:func-has-types] {rel}")
        if stats["macro"] > 0:
            violations.append(f"[Rule-1c:func-has-macros] {rel}")
        if stats["io"] > 0:
            violations.append(f"[Rule-1c:func-has-io] {rel}")
        import_block = "\n".join(re.findall(r"\(\s*import\b.*?\)", code, re.S))
        if FUNC_IMPORTS_OBJECTS_RE.search(import_block):
            violations.append(f"[Rule-1c:E007-func-imports-objects] {rel}")

    # Rule 1d: interface.ss must be a thin publication descriptor
    elif role == "interface.ss":
        if stats["def_fn"] > 0:
            violations.append(f"[Rule-1d:interface-has-functions] {rel}")
        if stats["io"] > 0:
            violations.append(f"[Rule-1d:interface-has-io] {rel}")

    # Rule 4c: zero silent exception swallowing in enforced role files
    if stats["swallow"] > 0:
        violations.append(f"[Rule-4c:silent-exception-swallow] {rel} (count={stats['swallow']})")

    # Rule 4e: zero blueprint/progress labels in export clauses of enforced modules
    for exp in re.findall(r"\(\s*export\b([^\)]*)\)", code):
        if BLUEPRINT_TAG_RE.search(exp):
            violations.append(f"[Rule-4e:blueprint-tag-in-export] {rel}")

    return violations


def main() -> int:
    parser = argparse.ArgumentParser(description="Gate 2 static module architecture invariant checker")
    parser.add_argument("--strict-all", action="store_true", help="Enforce strict role rules on ALL modules (0 legacy backlog)")
    args = parser.parse_args()

    scanned_files = 0
    total_procs = 0
    enforced_violations: list[str] = []
    backlog_violations: list[str] = []
    module_dirs: set[str] = set()

    for dirpath, dirnames, filenames in os.walk(MODULES_DIR):
        dirnames[:] = sorted(d for d in dirnames if d not in (".git", ".gerbil"))
        dp = Path(dirpath)
        rel_mod = dp.relative_to(MODULES_DIR).as_posix()
        if "interface.ss" in filenames:
            module_dirs.add(rel_mod)
        is_enforced = args.strict_all or (rel_mod in ENFORCED_MODULES)

        for fn in sorted(filenames):
            if not fn.endswith(".ss"):
                continue
            p = dp / fn
            scanned_files += 1
            code = strip_comments(p.read_text(encoding="utf-8", errors="replace"))
            total_procs += len(re.findall(r"\(\s*def\s+\(", code))

            # Global checks always enforced (Rule 2/4a)
            global_vs = check_file(p, rel_mod, fn, strict=False)
            enforced_violations.extend(global_vs)

            if fn in ("config.ss", "objects.ss", "func.ss", "interface.ss"):
                strict_vs = [v for v in check_file(p, rel_mod, fn, strict=True) if v not in global_vs]
                if is_enforced:
                    enforced_violations.extend(strict_vs)
                else:
                    backlog_violations.extend(strict_vs)

    # Also check user-interface/ for hardcoded /Users/ or /home/ paths (Rule 4a)
    if UI_DIR.is_dir():
        for dirpath, dirnames, filenames in os.walk(UI_DIR):
            dirnames[:] = sorted(dirnames)
            for fn in sorted(filenames):
                if not fn.endswith((".ss", ".json")):
                    continue
                p = Path(dirpath) / fn
                scanned_files += 1
                text = p.read_text(encoding="utf-8", errors="replace")
                for lineno, line in enumerate(text.splitlines(), 1):
                    if line.lstrip().startswith(";"):
                        continue
                    if re.search(r"/Users/|/home/", line):
                        enforced_violations.append(
                            f"[Rule-4a:hardcoded-user-path] {p.relative_to(ROOT).as_posix()}:{lineno}"
                        )

    print(
        f"GATE-2-MODULE-ARCHITECTURE: scanned_files={scanned_files} procedures={total_procs} "
        f"modules={len(module_dirs)} enforced_modules={len(ENFORCED_MODULES)} "
        f"enforced_violations={len(enforced_violations)} wave2_3_backlog={len(backlog_violations)}"
    )
    if enforced_violations:
        print("ENFORCED VIOLATIONS:")
        for v in enforced_violations:
            print(f"  - {v}")
        return 1
    if args.strict_all and backlog_violations:
        print("STRICT-ALL VIOLATIONS:")
        for v in backlog_violations:
            print(f"  - {v}")
        return 1
    print("GATE-2-MODULE-ARCHITECTURE-OK violations=0")
    return 0


if __name__ == "__main__":
    sys.exit(main())
