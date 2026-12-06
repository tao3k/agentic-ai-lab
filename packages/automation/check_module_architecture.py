#!/usr/bin/env python3
# SPDX-FileCopyrightText: 2026 tao3k team and Contributors
# SPDX-License-Identifier: Apache-2.0 AND LGPL-2.1-or-later

"""Gate 2 static architecture & RFC 169 source-role invariant checker.

Enforces full-repository (0 exemptions) Library-vs-Instance isolation,
canonical source-role purity (types / func / objects / config / interface),
E007 dependency direction, fail-closed error handling (Rule 4c), zero hardcoded
user paths (Rule 4a), and zero blueprint-tag namespace pollution (Rule 4e).

Usage:
    python3 packages/automation/check_module_architecture.py
"""

from __future__ import annotations

import os
import re
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
MODULES_DIR = ROOT / "modules"
UI_DIR = ROOT / "user-interface"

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
SELF_OBJECTS_REL_RE = re.compile(r'"(?:\./)?objects\.ss"')
EMPTY_FACADE_RE = re.compile(r"exports:\s*\(\s*\.o\s+library:\s*'[^\s\)]+\s*\)")
REQUIRED_README_SECTIONS = (
    "* Module Identity and Boundary",
    "* Options and Types",
    "* Public POO Interface and Functions",
    "* Hygienic Macros",
    "* Downstream Usage",
    "* Verification",
)


def primary_module_dirs() -> list[Path]:
    result: list[Path] = []
    for child in sorted(p for p in MODULES_DIR.iterdir() if p.is_dir() and not p.name.startswith(".")):
        if (child / "interface.ss").exists():
            result.append(child)
        else:
            for sub in sorted(child.rglob("interface.ss")):
                result.append(sub.parent)
    return result


def check_module_readme(mod_dir: Path) -> list[str]:
    violations: list[str] = []
    rel_mod = mod_dir.relative_to(ROOT).as_posix()
    readme = mod_dir / "README.org"
    if not readme.is_file():
        return [f"[Rule-5:missing-module-readme] {rel_mod}/README.org"]
    text = readme.read_text(encoding="utf-8", errors="replace")
    rel_readme = readme.relative_to(ROOT).as_posix()
    lines = text.splitlines()
    if not lines or lines[0].strip() != ":PROPERTIES:":
        violations.append(f"[Rule-5:readme-missing-root-drawer] {rel_readme}")
    for prop in (":OWNER_REPO: agentic-ai-lab", ":DOC_KIND: module-readme", ":STATUS:"):
        if prop not in text:
            violations.append(f"[Rule-5:readme-missing-property] {rel_readme} ({prop})")
    iface_text = (mod_dir / "interface.ss").read_text(encoding="utf-8", errors="replace")
    m_id = re.search(r"identity:\s*'([^\s\)]+)", iface_text)
    if m_id:
        expected_id = f":MODULE_IDENTITY: {m_id.group(1)}"
        if expected_id not in text:
            violations.append(f"[Rule-5:readme-identity-mismatch] {rel_readme} (expected {expected_id})")
    headings = {ln.strip() for ln in lines if ln.startswith("* ")}
    for sec in REQUIRED_README_SECTIONS:
        if sec not in headings:
            violations.append(f"[Rule-5:readme-missing-section] {rel_readme} ({sec})")
    return violations


def strip_comments(text: str) -> str:
    return re.sub(r";[^\n]*", "", text)


def extract_form_blocks(code: str, heads: tuple[str, ...]) -> str:
    """Extract balanced parenthesized forms starting with any head in `heads`."""
    blocks: list[str] = []
    pattern = re.compile(r"\(\s*(?:" + "|".join(re.escape(h) for h in heads) + r")(?:\s|\()")
    idx = 0
    n = len(code)
    while idx < n:
        match = pattern.search(code, idx)
        if not match:
            break
        start = match.start()
        depth = 0
        in_str = False
        esc = False
        pos = start
        while pos < n:
            ch = code[pos]
            if in_str:
                if esc:
                    esc = False
                elif ch == "\\":
                    esc = True
                elif ch == '"':
                    in_str = False
            else:
                if ch == '"':
                    in_str = True
                elif ch == "(":
                    depth += 1
                elif ch == ")":
                    depth -= 1
                    if depth == 0:
                        pos += 1
                        break
            pos += 1
        blocks.append(code[start:pos])
        idx = pos
    return "\n".join(blocks)


def count_forms(code: str) -> dict[str, int]:
    return {
        "def_fn": len(re.findall(r"\(\s*def\s+\(", code)),
        "poo_def": len(re.findall(r"\(\s*\.def\b", code)),
        "deftype": len(re.findall(r"\(\s*define-type\b", code)),
        "macro": len(re.findall(r"\(\s*(?:defrules|defrule|defsyntax|defsyntax-call)\b", code)),
        "io": len(IO_PRIMITIVE_RE.findall(code)),
        "swallow": len(SWALLOW_EXN_RE.findall(code)),
    }


def check_file(path: Path, role: str) -> list[str]:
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

    if role not in ("config.ss", "objects.ss", "func.ss", "interface.ss"):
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
        import_block = extract_form_blocks(code, ("import",))
        mod_rel = path.parent.relative_to(MODULES_DIR).as_posix()
        self_abs_re = re.compile(
            r":tao3k/agentic-ai-lab/modules/" + re.escape(mod_rel) + r"/objects(?:\s|\)|$)"
        )
        if SELF_OBJECTS_REL_RE.search(import_block) or self_abs_re.search(import_block):
            violations.append(f"[Rule-1c:E007-func-imports-objects] {rel}")

    # Rule 1d: interface.ss must be a thin publication descriptor with real POO exports
    elif role == "interface.ss":
        if stats["def_fn"] > 0:
            violations.append(f"[Rule-1d:interface-has-functions] {rel}")
        if stats["io"] > 0:
            violations.append(f"[Rule-1d:interface-has-io] {rel}")
        if EMPTY_FACADE_RE.search(code):
            violations.append(f"[Rule-1d:empty-interface-facade] {rel}")

    # Rule 4c: zero silent exception swallowing in canonical role files
    if stats["swallow"] > 0:
        violations.append(f"[Rule-4c:silent-exception-swallow] {rel} (count={stats['swallow']})")

    # Rule 4e: zero blueprint/progress labels in export clauses
    for exp in re.findall(r"\(\s*export\b([^\)]*)\)", code):
        if BLUEPRINT_TAG_RE.search(exp):
            violations.append(f"[Rule-4e:blueprint-tag-in-export] {rel}")

    return violations


def main() -> int:
    scanned_files = 0
    total_procs = 0
    violations: list[str] = []
    module_dirs: set[str] = set()

    for dirpath, dirnames, filenames in os.walk(MODULES_DIR):
        dirnames[:] = sorted(d for d in dirnames if d not in (".git", ".gerbil"))
        dp = Path(dirpath)
        rel_mod = dp.relative_to(MODULES_DIR).as_posix()
        if "interface.ss" in filenames:
            module_dirs.add(rel_mod)

        for fn in sorted(filenames):
            if not fn.endswith(".ss"):
                continue
            p = dp / fn
            scanned_files += 1
            code = strip_comments(p.read_text(encoding="utf-8", errors="replace"))
            total_procs += len(re.findall(r"\(\s*def\s+\(", code))
            violations.extend(check_file(p, fn))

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
                        violations.append(
                            f"[Rule-4a:hardcoded-user-path] {p.relative_to(ROOT).as_posix()}:{lineno}"
                        )

    primary_mods = primary_module_dirs()
    for mod_dir in primary_mods:
        violations.extend(check_module_readme(mod_dir))

    print(
        f"GATE-2-MODULE-ARCHITECTURE: scanned_files={scanned_files} procedures={total_procs} "
        f"modules={len(module_dirs)} primary_readmes={len(primary_mods)} exemptions=0 enforced_violations={len(violations)}"
    )
    if violations:
        print("VIOLATIONS:")
        for v in violations:
            print(f"  - {v}")
        return 1
    print("GATE-2-MODULE-ARCHITECTURE-OK violations=0")
    return 0


if __name__ == "__main__":
    sys.exit(main())
