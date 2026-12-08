"""Authoritative coverage audit for all ten experiment suites.

Imports ``expected_files`` from ``suite_queue.py`` as the single source of
truth and reports, per suite, the expected/present/missing file counts plus
the completion-marker status.

Module usage:
    python -I analysis/coverage_audit.py              # summary table
    python -I analysis/coverage_audit.py --list       # with missing files
    python -I analysis/coverage_audit.py --validate   # + JSON parse check

Input:
    results/raw/<family>/<file>.json as enumerated by suite_queue, and the
    results/raw/_DONE_<suite> markers.

Output:
    A per-suite table on stdout; with --validate, a list of unparsable JSON
    files. No files are modified.

Exit code: 0 on success (missing files are reported, not fatal).
"""
import argparse
import importlib.util
import json
import os

REPO = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
RAW = os.path.join(REPO, "results", "raw")

spec = importlib.util.spec_from_file_location(
    "suite_queue", os.path.join(REPO, "analysis", "suite_queue.py"))
sq = importlib.util.module_from_spec(spec)
spec.loader.exec_module(sq)

SUITES = ["fig6", "table4", "fig2", "fig4", "fig5", "fig3", "fig1",
          "table2", "table3", "table5"]


def main():
    """Run the audit over all suites and print the report."""
    ap = argparse.ArgumentParser()
    ap.add_argument("--list", action="store_true", help="list missing files")
    ap.add_argument("--validate", action="store_true", help="check JSON parseability")
    args = ap.parse_args()

    total_expected = total_actual = total_missing = 0
    invalid = []
    print("suite     exp   got   miss  marker")
    for suite in SUITES:
        files = sq.expected_files(suite)
        present = []
        missing = []
        for fam, fname in files:
            p = os.path.join(RAW, fam, fname)
            (present if os.path.exists(p) else missing).append((fam, fname))
        marker = "_DONE_" + suite
        marker_txt = "yes" if os.path.exists(os.path.join(RAW, marker)) else "no"
        print(f"{suite:8s} {len(files):5d} {len(present):5d} {len(missing):5d}  {marker_txt}")
        total_expected += len(files)
        total_actual += len(present)
        total_missing += len(missing)
        if args.list:
            for fam, fname in missing:
                print(f"    missing {fam}/{fname}")
        if args.validate:
            for fam, fname in present:
                p = os.path.join(RAW, fam, fname)
                try:
                    with open(p, encoding="utf-8") as f:
                        json.load(f)
                except Exception as exc:
                    invalid.append((fam + "/" + fname, str(exc)[:60]))

    print(f"total   {total_expected:5d} {total_actual:5d} {total_missing:5d}")
    if args.validate:
        print(f"invalid JSON: {len(invalid)}")
        for name, err in invalid:
            print(f"    {name}: {err}")


if __name__ == "__main__":
    main()
