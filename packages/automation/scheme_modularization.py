#!/usr/bin/env python3
# SPDX-FileCopyrightText: 2026 tao3k team and Contributors
# SPDX-License-Identifier: Apache-2.0 AND LGPL-2.1-or-later
"""Automated Scheme (`.ss`) <= 1000-line modularization contract scanner.

Mirrors `org_modularization.py` for project Gerbil Scheme source and test files
under `modules/`, `dev/`, and `t/`, excluding build/cache directories
(`.gerbil/`, `.lake/`, `.git/`, `__pycache__/`) and nested submodules.
"""

from __future__ import annotations

import argparse
from dataclasses import dataclass
from pathlib import Path
import sys
from typing import Sequence

DEFAULT_ROOTS: tuple[str, ...] = ("modules", "dev", "t")
SKIP_DIRS: frozenset[str] = frozenset({".gerbil", ".lake", ".git", "__pycache__", "node_modules"})


@dataclass(frozen=True)
class SchemeFileMetric:
    rel_path: str
    line_count: int


@dataclass(frozen=True)
class SchemeModularityScanReport:
    repo_root: Path
    threshold: int
    total_files: int
    oversized: tuple[SchemeFileMetric, ...]


def iter_project_scheme_files(
    repo_root: Path,
    roots: Sequence[str] = DEFAULT_ROOTS,
) -> list[Path]:
    found: list[Path] = []
    for root_name in roots:
        base = repo_root / root_name
        if not base.exists():
            continue
        stack = [base]
        while stack:
            cur = stack.pop()
            for child in sorted(cur.iterdir(), key=lambda p: p.name):
                if child.is_dir():
                    if child.name in SKIP_DIRS or child.is_symlink():
                        continue
                    stack.append(child)
                elif child.is_file() and child.suffix == ".ss":
                    found.append(child)
    found.sort(key=lambda p: p.relative_to(repo_root).as_posix())
    return found


def scan_scheme_modularity(
    repo_root: Path,
    *,
    max_lines: int = 1000,
    roots: Sequence[str] = DEFAULT_ROOTS,
) -> SchemeModularityScanReport:
    if max_lines <= 0:
        raise ValueError(f"max_lines must be > 0, got {max_lines}")
    files = iter_project_scheme_files(repo_root, roots=roots)
    oversized: list[SchemeFileMetric] = []
    for path in files:
        text = path.read_text(encoding="utf-8")
        line_count = len(text.splitlines())
        if line_count > max_lines:
            oversized.append(
                SchemeFileMetric(
                    rel_path=path.relative_to(repo_root).as_posix(),
                    line_count=line_count,
                )
            )
    oversized.sort(key=lambda m: (-m.line_count, m.rel_path))
    return SchemeModularityScanReport(
        repo_root=repo_root,
        threshold=max_lines,
        total_files=len(files),
        oversized=tuple(oversized),
    )


def main(argv: Sequence[str] | None = None) -> int:
    parser = argparse.ArgumentParser(
        description="Scan project Gerbil Scheme (.ss) files for <= max-lines modularity."
    )
    sub = parser.add_subparsers(dest="command", required=True)
    scan_cmd = sub.add_parser("scan", help="Scan project .ss files")
    scan_cmd.add_argument(
        "--root",
        type=Path,
        default=Path(__file__).resolve().parents[2],
        help="Repository root directory",
    )
    scan_cmd.add_argument(
        "--max-lines",
        type=int,
        default=1000,
        help="Maximum allowed lines per .ss file (default: 1000)",
    )
    scan_cmd.add_argument(
        "--fail-on-unmodularized",
        action="store_true",
        help="Exit with code 1 if any project .ss file exceeds --max-lines",
    )
    args = parser.parse_args(argv)

    if args.command == "scan":
        report = scan_scheme_modularity(args.root.resolve(), max_lines=args.max_lines)
        print(
            f"SCHEME-MODULARITY-SCAN files={report.total_files} "
            f"threshold={report.threshold} oversized={len(report.oversized)}"
        )
        for item in report.oversized:
            print(f"  OVERSIZED {item.line_count:5d} {item.rel_path}")
        if args.fail_on_unmodularized and report.oversized:
            return 1
        return 0
    return 2


if __name__ == "__main__":
    sys.exit(main())
