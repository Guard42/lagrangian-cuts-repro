"""Suite-queue supervisor: advances the ten experiment suites in order.

One suite runs at a time (bounded by --workers-cap parallel workers inside
its runner), with resumable execution (runners skip existing JSON files) and
completion markers written under results/raw.

Liveness detection (two signals, added after the supervisor kept relaunching
runners whose workers were still alive):
    1) a runner python process exists (PowerShell CommandLine match);
    2) at least one lagcut worker executable is running (tasklist filtered
       on the lagcut executable names).
Either signal counts as "the suite is progressing"; no new suite is started
while the worker count is at or above the cap. Truncated JSON files left by
killed processes are purged before each launch (purge_broken_json logic).

Module usage:
    python -I analysis/suite_queue.py                       # run to completion
    python -I analysis/suite_queue.py --idle-wait 120       # polling interval
    python -I analysis/suite_queue.py --once                # single scan (status only)
    python -I analysis/suite_queue.py --workers-cap 16      # worker cap

Input:
    results/raw/<family>/*.json (existing run outputs) and the C++ executable
    plus instance directory passed to the runners.

Output:
    results/raw/_DONE_<suite> markers ("complete" or
    "complete_with_failures: N missing" plus results/raw/_FAILED_<suite>.txt),
    runner logs under scratch/suite_<suite>.log, progress lines on stdout.

Exit code: 0 when every suite marker exists; the supervisor blocks otherwise.
"""
import argparse
import json
import os
import subprocess
import time

REPO = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
RAW = os.path.join(REPO, "results", "raw")

SSLP_INSTANCES = [f"sslp{k}_{m}_{n}_{s}" for k in (1, 2, 3)
                  for (m, n) in ((20, 100), (30, 70), (40, 50), (50, 40))
                  for s in (50, 200)]
SNIP_INSTANCES = [f"instance{i}_{b}_3" for i in range(5) for b in (30, 50, 70, 90)]
SSLPV_INSTANCES = [n + "_var" for n in SSLP_INSTANCES]


def expected_files(suite):
    """Expected JSON files of a suite as (family, filename) pairs relative
    to the results/raw directory."""
    out = []

    def root_jobs(instances, family, combos):
        for inst in instances:
            for method, params in combos:
                out.append((family, f"{inst}_{method}_{params}.json"))

    def snip_jobs(combos):
        for inst in SNIP_INSTANCES:
            for method, params in combos:
                out.append(("snip", f"{inst}_{method}_{params}.json"))

    if suite == "fig1":
        for inst in ("sslp1_20_100_200", "sslp1_20_100_200_var"):
            fam = "sslpv" if inst.endswith("_var") else "sslp"
            for d in (0.001, 0.05, 0.5, 1.0):
                out.append((fam, f"{inst}_exact_d{d}.json"))
    elif suite == "fig2":
        root_jobs(SSLP_INSTANCES, "sslp",
                  [("exact", f"d{d}") for d in (0.001, 0.05, 0.5, 1.0)] +
                  [("rstr1", f"d{d}_K10") for d in (0.001, 0.05, 0.5, 1.0)])
    elif suite == "fig3":
        snip_jobs([("rstr1", f"d{d}_K10_pi00.1") for d in (0.001, 0.05, 0.5, 1.0)])
    elif suite == "fig4":
        root_jobs(SSLP_INSTANCES, "sslp",
                  [(m, f"d0.5_K{K}") for m in ("rstr1", "rstr2") for K in (5, 10, 20)] +
                  [("rstrmip", f"d0.5_K{K}") for K in (3, 5, 10, 20)])
    elif suite == "fig5":
        snip_jobs([(m, f"d0.5_K{K}_pi00.1") for m in ("rstr1", "rstr2") for K in (5, 10, 20)] +
                  [("rstrmip", f"d0.5_K{K}_pi00.1") for K in (3, 5, 10, 20)])
    elif suite == "fig6":
        root_jobs(SSLP_INSTANCES, "sslp",
                  [("strben", "d0.5"), ("bdd3", "d0.5"), ("exact", "d0.5")] +
                  [(m, "d0.5_K20") for m in ("rstr1", "rstr2", "rstrmip")])
        root_jobs(SSLPV_INSTANCES, "sslpv",
                  [("strben", "d0.5"), ("bdd3", "d0.5"), ("exact", "d0.5")] +
                  [(m, "d0.5_K20") for m in ("rstr1", "rstr2", "rstrmip")])
        snip_jobs([("strben", "d0.5_pi00.1"), ("bdd3", "d0.5_pi00.1"),
                   ("exact", "d0.5_pi00.1")] +
                  [(m, "d0.5_K20_pi00.1") for m in ("rstr1", "rstr2", "rstrmip")])
    elif suite in ("table2", "table3", "table4", "table5"):
        insts = {"table2": SSLP_INSTANCES, "table3": SSLPV_INSTANCES}.get(suite, SNIP_INSTANCES)
        suffix = "_basic" if suite == "table5" else ""
        for inst in insts:
            for meth in ("lbc", "bbc"):
                if suite in ("table2", "table3"):
                    fam = "sslp" if suite == "table2" else "sslpv"
                    out.append((fam, f"{inst}_{meth}{suffix}.json"))
                else:
                    core = inst.split("_")[0]
                    b = int(inst.split("_")[1])
                    out.append(("snip", f"{core}_{b}_3_{meth}{suffix}.json"))
    return out


def suite_missing(suite):
    """Names of the suite's expected files that are not on disk yet."""
    missing = []
    for fam, fname in expected_files(suite):
        p = os.path.join(RAW, fam, fname)
        if not os.path.exists(p):
            missing.append(fname)
    return missing


def purge_truncated_json():
    """Delete truncated JSON files left by killed processes (unparsable means
    deleted; the next run regenerates them)."""
    removed = 0
    for path in json_glob():
        if os.path.basename(path).startswith("_DONE"):
            continue
        try:
            with open(path, encoding="utf-8") as f:
                json.load(f)
        except (json.JSONDecodeError, UnicodeDecodeError, OSError):
            try:
                os.remove(path)
                removed += 1
            except OSError:
                pass
    return removed


def json_glob():
    import glob
    return glob.glob(os.path.join(RAW, "*", "*.json"))


def runner_script_alive(script_name):
    """Check whether a runner python process is alive (PowerShell
    CommandLine match). Detection failure conservatively reports alive so a
    running suite is never double-started."""
    try:
        r = subprocess.run(
            ["powershell", "-NoProfile", "-Command",
             "Get-CimInstance Win32_Process -Filter \"Name='python.exe'\" | "
             "Select-Object -ExpandProperty CommandLine"],
            capture_output=True, text=True, encoding="utf-8", errors="replace", timeout=60)
        if r.returncode != 0:
            return True  # Treat detection failure as alive to avoid double launch.
        return script_name in (r.stdout or "")
    except Exception:
        return True  # Treat detection failure as alive to avoid double launch.


def lagcut_worker_count():
    """Count running lagcut worker processes (tasklist filtered by name).
    Returns -1 when detection fails, which callers treat as "busy"."""
    names = ("lagcut_fixed.exe", "lagcut_cpp.exe", "lagcut_tmp.exe", "lagcut_leak.exe")
    total = 0
    for name in names:
        try:
            r = subprocess.run(["tasklist", "/FI", f"IMAGENAME eq {name}"],
                               capture_output=True, text=True, encoding="utf-8",
                               errors="replace", timeout=60)
            total += sum(1 for line in (r.stdout or "").splitlines() if name in line)
        except Exception:
            return -1  # Treat detection failure as busy.
    return total


def suite_cmd(suite):
    """Build the runner command line (and its name) for a suite."""
    exe = os.path.join(REPO, "cpp", "build", "lagcut_fixed.exe")
    inst_dir = os.path.join(REPO, "scratch", "SIP_LAG", "Instances")
    if suite.startswith("table"):
        runner = os.path.join(REPO, "analysis", "run_bnc_suite.py")
        return ([sys_exec(), "-I", runner, "--suite", suite, "--limit", "7200",
                 "--cpp", exe, "--instances-dir", inst_dir, "--out", RAW], suite)
    runner = os.path.join(REPO, "analysis", "run_root_suite.py")
    return ([sys_exec(), "-I", runner, "--suite", suite, "--timelimit", "3600",
             "--cpp", exe, "--instances-dir", inst_dir, "--out", RAW], suite)


def sys_exec():
    import sys
    return sys.executable


def main():
    """Run the supervisor loop until every suite marker exists."""
    ap = argparse.ArgumentParser()
    ap.add_argument("--idle-wait", type=int, default=180, help="polling interval (seconds)")
    ap.add_argument("--workers-cap", type=int, default=20, help="worker process cap")
    ap.add_argument("--max-attempts", type=int, default=3,
                    help="restarts without progress before writing a failure marker")
    ap.add_argument("--once", action="store_true",
                    help="single scan: report status only, never launch")
    args = ap.parse_args()

    queue = ["fig6", "table4", "fig2", "fig4", "fig5", "fig3", "fig1",
             "table2", "table3", "table5"]
    attempts = {}       # suite -> restarts without progress
    last_missing = {}   # suite -> previous missing list (progress detection)
    runner_procs = {}   # suite -> Popen (held non-blocking)
    next_retry = {}     # suite -> earliest relaunch time (retry cooldown)

    while True:
        # Reap exited runners, check progress and write markers.
        for suite, proc in list(runner_procs.items()):
            if proc.poll() is None:
                continue
            missing = suite_missing(suite)
            marker = os.path.join(RAW, f"_DONE_{suite}")
            if not missing:
                with open(marker, "w") as f:
                    f.write("complete\n")
                print(f"[queue] {suite}: runner exited with all files present; marker written",
                      flush=True)
                del runner_procs[suite]
                attempts[suite] = 0
            else:
                prev = last_missing.get(suite)
                if prev is not None and missing == prev:
                    attempts[suite] = attempts.get(suite, 0) + 1
                else:
                    attempts[suite] = 0
                last_missing[suite] = len(missing)
                budget = args.max_attempts
                if attempts[suite] >= budget:
                    with open(marker, "w") as f:
                        f.write(f"complete_with_failures: {len(missing)} missing\n")
                    fail_path = os.path.join(RAW, f"_FAILED_{suite}.txt")
                    with open(fail_path, "w", encoding="utf-8") as f:
                        f.write("\n".join(missing) + "\n")
                    print(f"[queue] {suite}: {attempts[suite]} restarts without progress; "
                          f"failure marker written ({len(missing)} missing), continuing",
                          flush=True)
                    del runner_procs[suite]
                else:
                    print(f"[queue] {suite}: runner exited with {len(missing)} files still "
                          f"missing (retry {attempts[suite]}/{budget}, relaunching after "
                          f"cooldown)", flush=True)
                    next_retry[suite] = time.time() + args.idle_wait

        launched_this_scan = False
        for suite in queue:
            marker = os.path.join(RAW, f"_DONE_{suite}")
            if os.path.exists(marker):
                continue
            # This suite's runner is still running (held non-blocking) -> wait.
            if suite in runner_procs and runner_procs[suite].poll() is None:
                continue
            # This suite's runner just exited and is in retry cooldown -> wait.
            if suite in next_retry and time.time() < next_retry[suite]:
                continue
            missing = suite_missing(suite)
            n_expected = len(expected_files(suite))
            if not missing:
                with open(marker, "w") as f:
                    f.write("complete\n")
                print(f"[queue] {suite}: all files present ({n_expected}); marker written",
                      flush=True)
                continue
            # Liveness: this suite's runner alive or any worker > 0 -> wait.
            script = "run_bnc_suite.py" if suite.startswith("table") else "run_root_suite.py"
            workers = lagcut_worker_count()
            if workers < 0 or workers > 0 or runner_script_alive(script):
                if args.once:
                    print(f"[queue] {suite}: {len(missing)}/{n_expected} files missing, "
                          f"suite still progressing (workers={workers})", flush=True)
                continue
            if args.once:
                print(f"[queue] {suite}: {len(missing)}/{n_expected} files missing, "
                      f"no activity (--once scans without launching)", flush=True)
                continue
            if launched_this_scan:
                # One suite launched this scan: wait for its workers to spin up
                # before considering another launch.
                continue
            removed = purge_truncated_json()
            if removed:
                print(f"[queue] purged {removed} truncated JSON files", flush=True)
            print(f"[queue] {suite}: {len(missing)}/{n_expected} files missing, no activity; "
                  f"launching (resumable)", flush=True)
            runner, _ = suite_cmd(suite)
            logf = open(os.path.join(REPO, "scratch", f"suite_{suite}.log"), "a")
            runner_procs[suite] = subprocess.Popen(runner, stdout=logf,
                                                   stderr=subprocess.STDOUT)
            launched_this_scan = True

        if args.once:
            break
        all_settled = all(os.path.exists(os.path.join(RAW, f"_DONE_{s}")) for s in queue)
        if all_settled and not runner_procs:
            print("[queue] all suites complete", flush=True)
            break
        # Short reap interval while runners are up; the polling interval when idle.
        time.sleep(30 if runner_procs else args.idle_wait)


if __name__ == "__main__":
    main()
