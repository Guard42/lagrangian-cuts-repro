"""Batch runner for the section 5.3 solve-to-optimality suites.

Covers Table 2/3/4 (LBC/BBC with a 2-hour budget) and Table 5 (SNIP with
presolve/cuts disabled), launching the lagcut C++ executable per instance in
a thread pool. Existing output files are NOT skipped here by default: the
suite queue supervisor handles resume logic.

Module usage:
    python -I analysis/run_bnc_suite.py --suite table2 [--limit 7200]
        [--workers 16]

Input:
    The compiled executable (default cpp/build/lagcut_cpp.exe) and the
    author's instance directory (default scratch/SIP_LAG/Instances).

Output:
    One JSON per (instance, method) run in results/raw/<family>/, named
    ``<instance>_<method>[_basic].json``; a summary line on stdout.

Exit code: 0 when every run returned 0; 1 when at least one run failed.
"""
import argparse
import os
import subprocess
import sys
from concurrent.futures import ThreadPoolExecutor

REPO = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))

SSLP_INSTANCES = [f"sslp{k}_{m}_{n}_{s}" for k in (1, 2, 3)
                  for (m, n) in ((20, 100), (30, 70), (40, 50), (50, 40))
                  for s in (50, 200)]
SSLPV_INSTANCES = [n + "_var" for n in SSLP_INSTANCES]
SNIP = [(f"instance{i}", b, 3) for i in range(5) for b in (30, 50, 70, 90)]


def run_one(cmd):
    """Run one job; a failing job never aborts the runner (long-lived parent
    semantics: the runner waits for all workers before finishing)."""
    print("[run]", " ".join(cmd), flush=True)
    try:
        r = subprocess.run(cmd, capture_output=True, text=True, encoding="utf-8",
                           errors="replace")
        tail = (r.stdout or "").strip().splitlines()[-1:] + \
               (r.stderr or "").strip().splitlines()[-1:]
        print("   ->", " | ".join(tail), flush=True)
        return r.returncode
    except Exception as exc:
        print(f"   -> job exception: {exc}", flush=True)
        return 1


def main():
    """Parse arguments, build the suite job list and run it."""
    ap = argparse.ArgumentParser()
    ap.add_argument("--cpp", default=os.path.join(REPO, "cpp", "build", "lagcut_cpp.exe"))
    ap.add_argument("--instances-dir",
                    default=os.path.join(REPO, "scratch", "SIP_LAG", "Instances"))
    ap.add_argument("--out", default=os.path.join(REPO, "results", "raw"))
    ap.add_argument("--suite", required=True, choices=("table2", "table3", "table4", "table5"))
    ap.add_argument("--limit", type=float, default=7200.0)
    ap.add_argument("--workers", type=int, default=16)
    args = ap.parse_args()

    exe = os.path.abspath(args.cpp)
    inst_dir = os.path.abspath(args.instances_dir)
    outdir = os.path.abspath(args.out)
    jobs = []

    def add_bnc(family, inst, method, out, budget=None, snipno=3, presolve_off=False,
                cuts_off=False):
        cmd = [exe, "--family", family, "--instance", inst, "--method", method,
               "--bnc-time", str(args.limit), "--delta", "0.5", "--K", "10",
               "--instances-dir", inst_dir, "--out", out]
        if budget is not None:
            cmd += ["--budget", str(budget), "--snipno", str(snipno)]
        if presolve_off:
            cmd += ["--presolve-off", "1"]
        if cuts_off:
            cmd += ["--cuts-off", "1"]
        jobs.append(cmd)

    if args.suite == "table2":
        for inst in SSLP_INSTANCES:
            add_bnc("sslp", inst, "lbc", os.path.join(outdir, "sslp", f"{inst}_lbc.json"))
            add_bnc("sslp", inst, "bbc", os.path.join(outdir, "sslp", f"{inst}_bbc.json"))
    elif args.suite == "table3":
        for inst in SSLPV_INSTANCES:
            add_bnc("sslpv", inst, "lbc", os.path.join(outdir, "sslpv", f"{inst}_lbc.json"))
            add_bnc("sslpv", inst, "bbc", os.path.join(outdir, "sslpv", f"{inst}_bbc.json"))
    elif args.suite == "table4":
        for inst, b, sn in SNIP:
            name = f"{inst}_{b}_{sn}"
            add_bnc("snip", inst, "lbc", os.path.join(outdir, "snip", f"{name}_lbc.json"),
                    budget=b, snipno=sn)
            add_bnc("snip", inst, "bbc", os.path.join(outdir, "snip", f"{name}_bbc.json"),
                    budget=b, snipno=sn)
    elif args.suite == "table5":
        for inst, b, sn in SNIP:
            name = f"{inst}_{b}_{sn}"
            add_bnc("snip", inst, "lbc", os.path.join(outdir, "snip", f"{name}_lbc_basic.json"),
                    budget=b, snipno=sn, presolve_off=True, cuts_off=True)
            add_bnc("snip", inst, "bbc", os.path.join(outdir, "snip", f"{name}_bbc_basic.json"),
                    budget=b, snipno=sn, presolve_off=True, cuts_off=True)

    print(f"{len(jobs)} runs, {args.workers} parallel workers")
    with ThreadPoolExecutor(max_workers=args.workers) as ex:
        codes = list(ex.map(run_one, jobs))
    bad = sum(1 for c in codes if c != 0)
    print(f"done, {bad}/{len(jobs)} failed")
    sys.exit(1 if bad else 0)


if __name__ == "__main__":
    main()
