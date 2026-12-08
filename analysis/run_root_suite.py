"""Batch runner for the root-node experiment suites (paper section 5.2).

Launches the lagcut C++ executable over the method/parameter grid of each
figure suite, one process per instance, in a thread pool, writing one JSON
per run under ``results/raw/``. Existing output files are skipped unless
``--overwrite`` is given, so interrupted suites resume in place.

Module usage:
    python -I analysis/run_root_suite.py --suite fig6 [--timelimit 3600]
        [--workers 16] [--overwrite]

Input:
    The compiled executable (default cpp/build/lagcut_cpp.exe) and the
    author's instance directory (default scratch/SIP_LAG/Instances).

Output:
    One JSON per (instance, method, parameter) run in results/raw/<family>/;
    a summary line "N runs, M failures" on stdout.

Exit code: 0 when every run returned 0; 1 when at least one run failed.
"""
import argparse
import json
import os
import subprocess
import sys
from concurrent.futures import ThreadPoolExecutor

REPO = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))

SSLP_INSTANCES = [f"sslp{k}_{m}_{n}_{s}" for k in (1, 2, 3)
                  for (m, n) in ((20, 100), (30, 70), (40, 50), (50, 40))
                  for s in (50, 200)]
SNIP_INSTANCES = [f"instance{i}_{b}_3" for i in range(5) for b in (30, 50, 70, 90)]


def sslpv_instances():
    """SSLPV instance names: the SSLP names with a ``_var`` suffix."""
    out = []
    for name in SSLP_INSTANCES:
        base = name.rsplit("_", 1)[0]  # drop the scenario-count segment
        # SSLPV names look like sslp1_50_40_50_var: base name + _var.
        out.append(name + "_var")
    return out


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


def build_jobs(args):
    """Materialize the command list for the requested suite."""
    exe = os.path.abspath(args.cpp)
    inst_dir = os.path.abspath(args.instances_dir)
    outdir = os.path.abspath(args.out)
    jobs = []

    def add(family, inst, method, params, budget=None, snipno=3):
        out = os.path.join(outdir, family,
                           f"{inst}_{method}_{params}.json".replace(" ", ""))
        if os.path.exists(out) and not args.overwrite:
            return
        cmd = [exe, "--family", family, "--instance", inst_core(family, inst),
               "--method", method, "--timelimit", str(args.timelimit),
               "--instances-dir", inst_dir, "--out", out]
        if budget is not None:
            cmd += ["--budget", str(budget), "--snipno", str(snipno)]
        for flag, val in parse_params(params):
            cmd += [flag, str(val)]
        jobs.append(cmd)

    def inst_core(family, inst):
        # The --instance value of SNIP names instanceN_b_3 is just instanceN.
        return inst.split("_")[0] if family == "snip" else inst

    def parse_params(params):
        # params looks like "d0.5_K10_pi00.1".
        out = []
        for tok in params.split("_"):
            if tok.startswith("d"):
                out += [("--delta", tok[1:])]
            elif tok.startswith("K"):
                out += [("--K", tok[1:])]
            elif tok.startswith("pi0"):
                out += [("--pi0", tok[3:])]
        return out

    if args.suite in ("fig1", "all"):
        # Fig 1: Exact, delta in {0.1%, 5%, 50%, 100%}, sslp1_20_100_200 and _var.
        for inst in ("sslp1_20_100_200", "sslp1_20_100_200_var"):
            fam = "sslpv" if inst.endswith("_var") else "sslp"
            for d in (0.001, 0.05, 0.5, 1.0):
                add(fam, inst, "exact", f"d{d}")
    if args.suite in ("fig2", "all"):
        # Fig 2: SSLP x 24, Exact and Rstr1(K=10), delta sweep.
        for inst in SSLP_INSTANCES:
            for d in (0.001, 0.05, 0.5, 1.0):
                add("sslp", inst, "exact", f"d{d}")
                add("sslp", inst, "rstr1", f"d{d}_K10")
    if args.suite in ("fig3", "all"):
        # Fig 3: SNIP x 20, Rstr1(K=10), delta sweep.
        for inst in SNIP_INSTANCES:
            b = int(inst.split("_")[1])
            for d in (0.001, 0.05, 0.5, 1.0):
                add("snip", inst, "rstr1", f"d{d}_K10_pi00.1", budget=b)
    if args.suite in ("fig4", "all"):
        # Fig 4: SSLP x 24, Rstr1/Rstr2 (K in {5,10,20}) + RstrMIP
        # (K in {3,5,10,20}), delta = 50%.
        for inst in SSLP_INSTANCES:
            for K in (5, 10, 20):
                add("sslp", inst, "rstr1", f"d0.5_K{K}")
                add("sslp", inst, "rstr2", f"d0.5_K{K}")
            for K in (3, 5, 10, 20):
                add("sslp", inst, "rstrmip", f"d0.5_K{K}")
    if args.suite in ("fig5", "all"):
        # Fig 5: SNIP x 20, same as Fig 4 with pi0 = 0.1.
        for inst in SNIP_INSTANCES:
            b = int(inst.split("_")[1])
            for K in (5, 10, 20):
                add("snip", inst, "rstr1", f"d0.5_K{K}_pi00.1", budget=b)
                add("snip", inst, "rstr2", f"d0.5_K{K}_pi00.1", budget=b)
            for K in (3, 5, 10, 20):
                add("snip", inst, "rstrmip", f"d0.5_K{K}_pi00.1", budget=b)
    if args.suite in ("fig6", "all"):
        # Fig 6: three families x six methods (delta = 50%, K = 20; Exact and
        # BDD have no K).
        for inst in SSLP_INSTANCES:
            add("sslp", inst, "strben", "d0.5")
            add("sslp", inst, "bdd3", "d0.5")
            add("sslp", inst, "exact", "d0.5")
            for m in ("rstr1", "rstr2", "rstrmip"):
                add("sslp", inst, m, "d0.5_K20")
        for inst in sslpv_instances():
            add("sslpv", inst, "strben", "d0.5")
            add("sslpv", inst, "bdd3", "d0.5")
            add("sslpv", inst, "exact", "d0.5")
            for m in ("rstr1", "rstr2", "rstrmip"):
                add("sslpv", inst, m, "d0.5_K20")
        for inst in SNIP_INSTANCES:
            b = int(inst.split("_")[1])
            add("snip", inst, "strben", "d0.5_pi00.1", budget=b)
            add("snip", inst, "bdd3", "d0.5_pi00.1", budget=b)
            add("snip", inst, "exact", "d0.5_pi00.1", budget=b)
            for m in ("rstr1", "rstr2", "rstrmip"):
                add("snip", inst, m, "d0.5_K20_pi00.1", budget=b)
    if args.suite in ("table1", "all"):
        # Table 1: RstrMIP(K=20) for 60 minutes -- identical files to the
        # fig6 rstrmip d0.5_K20 runs, so nothing new is launched here.
        pass
    return jobs


def main():
    """Parse arguments, build the job list and run it in a thread pool."""
    ap = argparse.ArgumentParser()
    ap.add_argument("--cpp", default=os.path.join(REPO, "cpp", "build", "lagcut_cpp.exe"))
    ap.add_argument("--instances-dir",
                    default=os.path.join(REPO, "scratch", "SIP_LAG", "Instances"))
    ap.add_argument("--out", default=os.path.join(REPO, "results", "raw"))
    ap.add_argument("--suite", required=True,
                    choices=("fig1", "fig2", "fig3", "fig4", "fig5", "fig6", "all"))
    ap.add_argument("--timelimit", type=float, default=3600.0)
    ap.add_argument("--workers", type=int, default=16)
    ap.add_argument("--overwrite", action="store_true")
    args = ap.parse_args()

    jobs = build_jobs(args)
    print(f"{len(jobs)} runs, {args.workers} parallel workers")
    with ThreadPoolExecutor(max_workers=args.workers) as ex:
        codes = list(ex.map(run_one, jobs))
    bad = sum(1 for c in codes if c != 0)
    print(f"done, {bad}/{len(codes)} failed")
    sys.exit(1 if bad else 0)


if __name__ == "__main__":
    main()
