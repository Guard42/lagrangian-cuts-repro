"""Extract per-instance reference optima from the author's result files.

Reads the ``scratch/SIP_LAG/Results in the paper`` directory (BnC /
BendersBnC outputs shipped with the author's repository) and aggregates the
final ``ObjVal``/``ObjBnd``/timing records into ``results/raw/paper_optima.json``.

Module usage:
    python -I analysis/extract_paper_optima.py

Input:
    scratch/SIP_LAG/Results in the paper/<instance>_BnC.txt and
    <instance>_BendersBnC.txt files (tab-separated summary records; the last
    ``ObjVal`` line of each file is the final run).

Output:
    results/raw/paper_optima.json keyed by instance name with ``bnc`` and
    ``benders_bnc`` entries (objval, objbnd, bnc_time, total_time).

Exit code: 0 on success; raises on unwritable output.
"""
import json
import os

PAPER_DIR = os.path.join(os.path.dirname(__file__), "..", "scratch", "SIP_LAG",
                         "Results in the paper")
OUT = os.path.join(os.path.dirname(__file__), "..", "results", "raw", "paper_optima.json")


def parse_line(line):
    """Parse one author summary line into a dict of float fields.

    Lines look like ``"ObjVal: x\\tObjBnd: y\\tBnCTime: z\\t..."``; records of
    double runs carry a leading ``*`` prefix which is stripped.
    """
    fields = dict(kv.split(":", 1) for kv in line.strip().split("\t") if ":" in kv)
    return {k.strip().lstrip("*"): float(v) for k, v in fields.items()}


def main():
    """Collect the reference optima of every instance file and write the JSON."""
    out = {}
    for fn in sorted(os.listdir(PAPER_DIR)):
        path = os.path.join(PAPER_DIR, fn)
        if not os.path.isfile(path):
            continue
        stem = fn[:-4] if fn.endswith(".txt") else None
        if stem is None:
            continue
        # Keep the last ObjVal record: the author appends across reruns, so
        # the final line corresponds to the final run.
        try:
            with open(path, "r", errors="replace") as f:
                lines = [l for l in f.read().splitlines() if l.startswith(("*", "")) ]
        except OSError:
            continue
        last = None
        for l in lines:
            if "ObjVal:" in l:
                last = l
        if last is None:
            continue
        try:
            rec = parse_line(last)
        except (ValueError, IndexError):
            continue
        is_bnc = stem.endswith("_BnC")
        is_benders_bnc = stem.endswith("_BendersBnC")
        if not (is_bnc or is_benders_bnc):
            continue
        base = stem[: -len("_BnC")] if is_bnc else stem[: -len("_BendersBnC")]
        entry = out.setdefault(base, {})
        key = "bnc" if is_bnc else "benders_bnc"
        entry[key] = {"objval": rec.get("ObjVal"), "objbnd": rec.get("ObjBnd"),
                      "bnc_time": rec.get("BnCTime"), "total_time": rec.get("TotalTime")}
    with open(OUT, "w") as f:
        json.dump(out, f, indent=1, sort_keys=True)
    print("instances:", len(out))


if __name__ == "__main__":
    main()
