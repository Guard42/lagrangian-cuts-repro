"""Aggregate our extensive-form verification runs into one JSON file.

Collects ``results/raw/<family>/*_extensive.json`` into
``results/raw/our_optima.json`` for per-instance comparison against the
author's reference optima in ``paper_optima.json``.

Module usage:
    python -I analysis/collect_our_optima.py

Input:
    ``*_extensive.json`` files under results/raw/{sslp,sslpv,snip} and
    (optionally) results/raw/paper_optima.json.

Output:
    results/raw/our_optima.json; a per-instance ours-vs-paper comparison
    printed to stdout with an OK/DIFF flag (relative tolerance 1e-3).

Exit code: 0 on success.
"""
import glob
import json
import os

REPO = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
RAW = os.path.join(REPO, "results", "raw")


def main():
    """Collect extensive-form results, write the aggregate and print diffs."""
    out = {}
    for fam in ("sslp", "sslpv", "snip"):
        for path in glob.glob(os.path.join(RAW, fam, "*_extensive.json")):
            name = os.path.basename(path)[:-len("_extensive.json")]
            with open(path, encoding="utf-8") as f:
                d = json.load(f)
            out[name] = {"family": d.get("family", fam), "objval": d.get("objval"),
                         "time": d.get("time")}
    with open(os.path.join(RAW, "our_optima.json"), "w") as f:
        json.dump(out, f, indent=1, sort_keys=True)
    print("our extensive optima:", len(out))
    paper_path = os.path.join(RAW, "paper_optima.json")
    if os.path.exists(paper_path):
        paper = json.load(open(paper_path, encoding="utf-8"))
        for name, rec in sorted(out.items()):
            p = paper.get(name, {}).get("bnc", {}).get("objval")
            flag = "OK" if (p is not None and rec["objval"] is not None and
                            abs(p - rec["objval"]) <= 1e-3 * max(1.0, abs(p))) else "DIFF"
            print(f"{name}: ours={rec['objval']:.6f} paper={p} [{flag}]")


if __name__ == "__main__":
    main()
