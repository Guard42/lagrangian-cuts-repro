"""Aggregate the section 5.3 tables (Tables 2-5) from raw run JSONs.

Reads the LBC/BBC result files under ``results/raw/{sslp,sslpv,snip}`` and
produces per-table statistics (#solved, average solution time, average gap,
average B&C time, average node count), written to
``results/tables_53.json``.

Module usage:
    python -I analysis/make_tables.py

Input:
    results/raw/sslp/*_{lbc,bbc}.json (S50/S200 split by the instance name),
    results/raw/sslpv/*_{lbc,bbc}.json (``_var`` suffix stripped before the
    |S| parse), results/raw/snip/*_{lbc,bbc}.json and their ``_basic``
    variants (Table 5, presolve/cuts disabled).

Output:
    results/tables_53.json keyed ``table{2,3}_{S50,S200}_{lbc,bbc}``,
    ``table4_{lbc,bbc}``, ``table5_{lbc,bbc}``; the same content is printed.

Exit code: 0 on success; raises on unparsable input JSON.
"""
import glob
import json
import os
import statistics

REPO = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
RAW = os.path.join(REPO, "results", "raw")


def main():
    """Build all table aggregates and write results/tables_53.json."""
    result = {}
    # Tables 2/3 split by |S|: names are sslp{k}_{m}_{n}_{S} (SSLPV adds _var).
    for key in ("table2", "table3"):
        fam = "sslp" if key == "table2" else "sslpv"
        for S, tag in ((50, "S50"), (200, "S200")):
            for meth in ("lbc", "bbc"):
                recs = []
                for path in glob.glob(os.path.join(RAW, fam, f"*_{meth}.json")):
                    name = os.path.basename(path)[:-len(f"_{meth}.json")]
                    if name.endswith("_var"):
                        name = name[:-len("_var")]
                    parts = name.split("_")
                    if int(parts[-1]) == S:
                        recs.append(json.load(open(path, encoding="utf-8")))
                solved = [r for r in recs if r.get("solved")]
                result[f"{key}_{tag}_{meth}"] = {
                    "n": len(recs), "solved": len(solved),
                    "avg_soln_time": statistics.mean(
                        r["bnc_time"] + r["root_cut_time"] for r in solved) if solved else None,
                    "avg_gap_pct": statistics.mean(
                        r["gap_pct"] for r in recs if not r["solved"]) if any(
                        not r["solved"] for r in recs) else 0.0,
                    "avg_bnc_time": statistics.mean(r["bnc_time"] for r in solved)
                    if solved else None,
                    "avg_nodes": statistics.mean(r["nodes"] for r in solved) if solved else None,
                }
    # Table 4.
    for meth in ("lbc", "bbc"):
        recs = [json.load(open(p, encoding="utf-8"))
                for p in glob.glob(os.path.join(RAW, "snip", f"*_{meth}.json"))]
        solved = [r for r in recs if r.get("solved")]
        result[f"table4_{meth}"] = {
            "n": len(recs), "solved": len(solved),
            "avg_soln_time": statistics.mean(r["bnc_time"] + r["root_cut_time"] for r in solved)
            if solved else None,
            "avg_gap_pct": statistics.mean(r["gap_pct"] for r in recs if not r["solved"])
            if any(not r["solved"] for r in recs) else 0.0,
            "avg_bnc_time": statistics.mean(r["bnc_time"] for r in solved) if solved else None,
            "avg_nodes": statistics.mean(r["nodes"] for r in solved) if solved else None,
        }
    # Table 5 (presolve/cuts disabled).
    for meth in ("lbc", "bbc"):
        recs = [json.load(open(p, encoding="utf-8"))
                for p in glob.glob(os.path.join(RAW, "snip", f"*_{meth}_basic.json"))]
        solved = [r for r in recs if r.get("solved")]
        result[f"table5_{meth}"] = {
            "n": len(recs), "solved": len(solved),
            "avg_soln_time": statistics.mean(r["bnc_time"] + r["root_cut_time"] for r in solved)
            if solved else None,
            "avg_gap_pct": statistics.mean(r["gap_pct"] for r in recs if not r["solved"])
            if any(not r["solved"] for r in recs) else 0.0,
            "avg_bnc_time": statistics.mean(r["bnc_time"] for r in solved) if solved else None,
            "avg_nodes": statistics.mean(r["nodes"] for r in solved) if solved else None,
        }
    with open(os.path.join(REPO, "results", "tables_53.json"), "w") as f:
        json.dump(result, f, indent=1)
    print(json.dumps(result, indent=1))


if __name__ == "__main__":
    main()
