# SPDX-FileCopyrightText: 2026 tao3k team and Contributors
#
# SPDX-License-Identifier: Apache-2.0 AND LGPL-2.1-or-later
"""Tests for the <= 1000-line Gerbil Scheme (.ss) modularization contract gate."""

from __future__ import annotations

import importlib.util
from pathlib import Path
import sys
import tempfile
import unittest


ROOT = Path(__file__).resolve().parents[3]
SCRIPT = ROOT / "packages" / "automation" / "scheme_modularization.py"


def load_module():
    spec = importlib.util.spec_from_file_location("scheme_modularization", SCRIPT)
    assert spec is not None
    assert spec.loader is not None
    module = importlib.util.module_from_spec(spec)
    sys.modules[spec.name] = module
    spec.loader.exec_module(module)
    return module


class SchemeModularizationTests(unittest.TestCase):
    def test_rejects_oversized_scheme_file_and_ignores_gerbil_cache(self) -> None:
        mod = load_module()
        with tempfile.TemporaryDirectory() as tmpdir:
            tmp = Path(tmpdir)
            (tmp / "modules" / "demo").mkdir(parents=True)
            (tmp / "dev" / ".gerbil" / "lib").mkdir(parents=True)
            (tmp / "modules" / "demo" / "ok.ss").write_text(
                "\n".join(f";; line {i}" for i in range(1000)) + "\n",
                encoding="utf-8",
            )
            (tmp / "modules" / "demo" / "too-big.ss").write_text(
                "\n".join(f";; line {i}" for i in range(1001)) + "\n",
                encoding="utf-8",
            )
            # Generated cache inside .gerbil/ must be ignored
            (tmp / "dev" / ".gerbil" / "lib" / "generated.ss").write_text(
                "\n".join(f";; gen {i}" for i in range(5000)) + "\n",
                encoding="utf-8",
            )
            report = mod.scan_scheme_modularity(tmp, max_lines=1000)
            self.assertEqual(report.total_files, 2)
            self.assertEqual(len(report.oversized), 1)
            self.assertEqual(report.oversized[0].rel_path, "modules/demo/too-big.ss")
            self.assertEqual(report.oversized[0].line_count, 1001)
            self.assertEqual(
                mod.main(["scan", "--root", str(tmp), "--max-lines", "1000", "--fail-on-unmodularized"]),
                1,
            )

    def test_live_repository_has_zero_oversized_scheme_files(self) -> None:
        mod = load_module()
        rc = mod.main(
            ["scan", "--root", str(ROOT), "--max-lines", "1000", "--fail-on-unmodularized"]
        )
        self.assertEqual(rc, 0)


if __name__ == "__main__":
    unittest.main()
