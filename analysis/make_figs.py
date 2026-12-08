"""Gamma-gap-closed profile computation (paper section 5.2) and Fig 1-6 /
Table 1 generation.

Module usage:
    python -I analysis/make_figs.py all        # figures + table1
    python -I analysis/make_figs.py figs       # Fig 1-6 only
    python -I analysis/make_figs.py appendix   # appendix Fig 7-11 only
    python -I analysis/make_figs.py table1     # Table 1 JSON only

Input:
    results/raw/<family>/<instance>_<method>_<params>.json and
    results/raw/paper_optima.json.

Output:
    results/figs/*.png (21 figures) and results/table1.json.

Exit code: 0 on success; raises on missing input JSON.
"""
import glob
import json
import math
import os
from collections import defaultdict

import matplotlib

matplotlib.use("Agg")
import matplotlib.pyplot as plt

REPO = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
RAW = os.path.join(REPO, "results", "raw")
FIGS = os.path.join(REPO, "results", "figs")


def load_json(path):
    with open(path, encoding="utf-8") as f:
        return json.load(f)


def load_optima():
    return load_json(os.path.join(RAW, "paper_optima.json"))


def bound_at(curve, t, lp_bound):
    """Step bound at time t: the last recorded point with time <= t; before
    the first point the initial LP bound applies."""
    lb = lp_bound if curve else None
    for pt in curve:
        if pt["t"] <= t:
            lb = pt["lb"]
        else:
            break
    return lb


def closed_fraction(curve, lp_bound, zip_val, t):
    """closed(t) = (LB(t) - LP) / (zIP - LP); requires zIP != LP."""
    denom = zip_val - lp_bound
    if abs(denom) < 1e-12:
        return 1.0
    lb = bound_at(curve, t, lp_bound)
    return (lb - lp_bound) / denom


def time_to_close(entry, zip_val, gamma, horizon):
    """Earliest time at which a gamma fraction of the gap is closed; None if
    never reached."""
    curve = entry.get("bound_curve", [])
    lp = entry.get("lp_bound")
    if lp is None or not curve:
        return None
    for pt in curve:
        if closed_fraction(curve, lp, zip_val, pt["t"]) >= gamma:
            return pt["t"]
    # Curve ended without reaching the threshold.
    if closed_fraction(curve, lp_bound, zip_val, horizon) >= gamma:
        return curve[-1]["t"]
    return None


def collect(family, pattern):
    """Load all raw records of a family matching a filename pattern."""
    out = {}
    for path in glob.glob(os.path.join(RAW, family, pattern)):
        name = os.path.basename(path)[:-5]
        out[name] = load_json(path)
    return out


def profile_curve(records, optima, gamma, horizon, instance_of, method_key):
    """Profile curve rho_m^gamma(tau): fraction of instances whose gap is
    closed by each tau on a fixed grid."""
    taus = [i * horizon / 300.0 for i in range(301)]
    times = []
    for name, rec in records.items():
        inst = instance_of(name)
        z = optima[inst]["bnc"]["objval"]
        t = time_to_close(rec, z, gamma, horizon)
        times.append(t)
    frac = []
    for tau in taus:
        c = sum(1 for t in times if t is not None and t <= tau)
        frac.append(c / len(times))
    return taus, frac, times


def fig1(args=None):
    """Fig 1: Exact delta-sweep bound-over-time curves (two instances)."""
    for inst, fam in (("sslp1_20_100_200", "sslp"), ("sslp1_20_100_200_var", "sslpv")):
        recs = {}
        for d in (0.001, 0.05, 0.5, 1.0):
            p = os.path.join(RAW, fam, f"{inst}_exact_d{d}.json")
            if os.path.exists(p):
                recs[d] = load_json(p)
        if not recs:
            continue
        optima = load_optima()[inst]["bnc"]["objval"]
        fig, ax = plt.subplots(figsize=(5, 4))
        for d, rec in sorted(recs.items()):
            curve = rec["bound_curve"]
            ax.step([p["t"] / 60 for p in curve], [p["lb"] for p in curve],
                    where="post", label=f"δ = {d*100:.3g}%")
        ax.axhline(recs[list(recs)[0]]["lp_bound"], ls="--", lw=0.8, label="LP Bound")
        ax.axhline(optima, ls=":", lw=0.8, color="red", label="Optimal Value")
        ax.set_xlabel("Solution Time [min]")
        ax.set_ylabel("Bound")
        ax.set_title(inst)
        ax.legend(fontsize=7)
        fig.tight_layout()
        fig.savefig(os.path.join(FIGS, f"fig1_{inst}.png"), dpi=150)
        plt.close(fig)
        print("fig1", inst, "ok")


def run_profiles(families, methods, gamma, horizon, tag):
    """methods: list of (display label, family-specific record matcher)."""
    optima = load_optima()
    series = {}
    for label, matcher in methods:
        taus_acc = None
        fracs_by_family = []
        all_frac = defaultdict(list)
        for fam, insts in families.items():
            for inst in insts:
                rec = find_record(fam, inst, matcher)
                if rec is None:
                    continue
                z = optima[inst]["bnc"]["objval"]
                t = time_to_close(rec, z, gamma, horizon)
                all_frac[label].append((inst, t))
        n_total = len(all_frac[label])
        if n_total == 0:
            continue
        taus = [i * horizon / 300.0 for i in range(301)]
        fr = [sum(1 for _, t in all_frac[label] if t is not None and t <= tau) / n_total
              for tau in taus]
        series[label] = (taus, fr, n_total)
    return series


def find_record(family, inst, matcher):
    """Find the record of an instance in results/raw/<family>/ matching the
    method/parameter matcher (last match wins)."""
    best = None
    for path in glob.glob(os.path.join(RAW, family, inst + "_*.json")):
        name = os.path.basename(path)[:-5]
        rest = name[len(inst) + 1:]
        if matcher(rest):
            best = load_json(path)
    return best


def fig_profiles():
    optima = load_optima()

    def sslp_insts():
        # Placeholder kept for API symmetry; the instance lists below are
        # built directly.
        return []

    sslp = [f"sslp{k}_{m}_{n}_{s}" for k in (1, 2, 3)
            for (m, n) in ((20, 100), (30, 70), (40, 50), (50, 40)) for s in (50, 200)]
    snip_full = [f"instance{i}_{b}_3" for i in range(5) for b in (30, 50, 70, 90)]
    sslpv = [n + "_var" for n in sslp]

    def snip_core(inst):
        return inst.split("_")[0]

    H = 3600.0

    def m_exact(rest):
        return rest.startswith("exact_d")

    def m_rstr1_k10(rest):
        return rest.startswith("rstr1_d") and "_K10" in rest

    def make_delta_matcher(d):
        def m(rest):
            return f"d{d}_" in rest + "_" or rest.endswith(f"d{d}")
        return m

    # Fig 2: SSLP, Exact and Rstr1(K=10), delta sweep.
    for gamma in (0.75, 0.95):
        out = {}
        for d in (0.001, 0.05, 0.5, 1.0):
            for label, matcher in ((f"Exact δ={d*100:.3g}%", m_exact),
                                   (f"Rstr1 δ={d*100:.3g}% K=10", m_rstr1_k10)):
                times = []
                for inst in sslp:
                    rec = find_record("sslp", inst, matcher)
                    if rec is None:
                        continue
                    z = optima[inst]["bnc"]["objval"]
                    times.append(time_to_close(rec, z, gamma, H))
                if times:
                    n = len(times)
                    taus = [i * H / 300.0 for i in range(301)]
                    fr = [sum(1 for t in times if t is not None and t <= tau) / n
                          for tau in taus]
                    out[label] = (taus, fr)
        if out:
            fig, ax = plt.subplots(figsize=(5, 4))
            for label, (taus, fr) in out.items():
                ax.step(taus, fr, where="post", label=label)
            ax.set_xlabel("Solution Time [min]"); ax.set_ylabel("Fraction")
            ax.set_title(f">= {gamma*100:.0f}% Gap Closed (SSLP)")
            ax.legend(fontsize=6)
            fig.tight_layout()
            fig.savefig(os.path.join(FIGS, f"fig2_sslp_gamma{gamma}.png"), dpi=150)
            plt.close(fig)
            print("fig2", gamma, "ok")

    # Fig 3: SNIP, Rstr1(K=10), delta sweep.
    for gamma in (0.75, 0.95):
        out = {}
        for d in (0.001, 0.05, 0.5, 1.0):
            times = []
            for inst in snip_full:
                core = snip_core(inst)
                rec = find_record("snip", inst,
                                  lambda rest, dd=d: rest.startswith(f"rstr1_d{dd}") and "_K10" in rest)
                if rec is None:
                    continue
                z = optima[inst]["bnc"]["objval"]
                times.append(time_to_close(rec, z, gamma, H))
            if times:
                n = len(times)
                taus = [i * H / 300.0 for i in range(301)]
                fr = [sum(1 for t in times if t is not None and t <= tau) / n for tau in taus]
                out[f"δ={d*100:.3g}%"] = (taus, fr)
        if out:
            fig, ax = plt.subplots(figsize=(5, 4))
            for label, (taus, fr) in out.items():
                ax.step(taus, fr, where="post", label=label)
            ax.set_xlabel("Solution Time [min]"); ax.set_ylabel("Fraction")
            ax.set_title(f">= {gamma*100:.0f}% Gap Closed (SNIP)")
            ax.legend(fontsize=6)
            fig.tight_layout()
            fig.savefig(os.path.join(FIGS, f"fig3_snip_gamma{gamma}.png"), dpi=150)
            plt.close(fig)
            print("fig3", gamma, "ok")

    # Fig 4: SSLP, Rstr1/Rstr2(K) and RstrMIP(K), delta = 50%.
    for gamma in (0.75, 0.95):
        panels = {}
        for K in (5, 10, 20):
            times1, times2 = [], []
            for inst in sslp:
                z = optima[inst]["bnc"]["objval"]
                r1 = find_record("sslp", inst, lambda rest, KK=K: rest.startswith(f"rstr1_d0.5_K{KK}"))
                r2 = find_record("sslp", inst, lambda rest, KK=K: rest.startswith(f"rstr2_d0.5_K{KK}"))
                if r1:
                    times1.append(time_to_close(r1, z, gamma, H))
                if r2:
                    times2.append(time_to_close(r2, z, gamma, H))
            if times1:
                panels[f"Rstr1 K={K}"] = times1
            if times2:
                panels[f"Rstr2 K={K}"] = times2
        for K in (3, 5, 10, 20):
            times = []
            for inst in sslp:
                rec = find_record("sslp", inst,
                                  lambda rest, KK=K: rest.startswith(f"rstrmip_d0.5_K{KK}"))
                if rec:
                    times.append(time_to_close(rec, optima[inst]["bnc"]["objval"], gamma, H))
            if times:
                panels[f"RstrMIP K={K}"] = times
        if panels:
            fig, ax = plt.subplots(figsize=(5.5, 4))
            for label, times in panels.items():
                n = len(times)
                taus = [i * H / 300.0 for i in range(301)]
                fr = [sum(1 for t in times if t is not None and t <= tau) / n for tau in taus]
                ax.step(taus, fr, where="post", label=label)
            ax.set_xlabel("Solution Time [min]"); ax.set_ylabel("Fraction")
            ax.set_title(f">= {gamma*100:.0f}% Gap Closed (SSLP, δ=50%)")
            ax.legend(fontsize=6)
            fig.tight_layout()
            fig.savefig(os.path.join(FIGS, f"fig4_sslp_gamma{gamma}.png"), dpi=150)
            plt.close(fig)
            print("fig4", gamma, "ok")

    # Fig 5: SNIP, same as above with pi0 = 0.1.
    for gamma in (0.75, 0.95):
        panels = {}
        for K in (5, 10, 20):
            times1, times2 = [], []
            for inst in snip_full:
                z = optima[inst]["bnc"]["objval"]
                r1 = find_record("snip", inst, lambda rest, KK=K: rest.startswith(f"rstr1_d0.5_K{KK}") and "pi00.1" in rest)
                r2 = find_record("snip", inst, lambda rest, KK=K: rest.startswith(f"rstr2_d0.5_K{KK}") and "pi00.1" in rest)
                if r1:
                    times1.append(time_to_close(r1, z, gamma, H))
                if r2:
                    times2.append(time_to_close(r2, z, gamma, H))
            if times1:
                panels[f"Rstr1 K={K}"] = times1
            if times2:
                panels[f"Rstr2 K={K}"] = times2
        for K in (3, 5, 10, 20):
            times = []
            for inst in snip_full:
                rec = find_record("snip", inst,
                                  lambda rest, KK=K: rest.startswith(f"rstrmip_d0.5_K{KK}") and "pi00.1" in rest)
                if rec:
                    times.append(time_to_close(rec, optima[inst]["bnc"]["objval"], gamma, H))
            if times:
                panels[f"RstrMIP K={K}"] = times
        if panels:
            fig, ax = plt.subplots(figsize=(5.5, 4))
            for label, times in panels.items():
                n = len(times)
                taus = [i * H / 300.0 for i in range(301)]
                fr = [sum(1 for t in times if t is not None and t <= tau) / n for tau in taus]
                ax.step(taus, fr, where="post", label=label)
            ax.set_xlabel("Solution Time [min]"); ax.set_ylabel("Fraction")
            ax.set_title(f">= {gamma*100:.0f}% Gap Closed (SNIP, δ=50%)")
            ax.legend(fontsize=6)
            fig.tight_layout()
            fig.savefig(os.path.join(FIGS, f"fig5_snip_gamma{gamma}.png"), dpi=150)
            plt.close(fig)
            print("fig5", gamma, "ok")

    # Fig 6: three families x six methods, delta = 50%, K = 20.
    for fam_name, fam, insts in (("sslp", "sslp", sslp), ("sslpv", "sslpv", sslpv),
                                 ("snip", "snip", snip_full)):
        for gamma in (0.75, 0.95):
            panels = {}
            for label, pref in (("StrBen", "strben_d0.5"), ("BDD", "bdd3_d0.5"),
                                ("Exact", "exact_d0.5"), ("Rstr1", "rstr1_d0.5_K20"),
                                ("Rstr2", "rstr2_d0.5_K20"), ("RstrMIP", "rstrmip_d0.5_K20")):
                times = []
                for inst in insts:
                    core = snip_core(inst) if fam == "snip" else inst
                    rec = find_record(fam, inst,
                                      lambda rest, pf=pref: rest.startswith(pf)
                                      and (("pi00.1" in rest) if fam == "snip" else ("pi00.1" not in rest)))
                    if rec:
                        times.append(time_to_close(rec, optima[inst]["bnc"]["objval"], gamma, H))
                if times:
                    panels[label] = times
            if panels:
                fig, ax = plt.subplots(figsize=(5.5, 4))
                for label, times in panels.items():
                    n = len(times)
                    taus = [i * H / 300.0 for i in range(301)]
                    fr = [sum(1 for t in times if t is not None and t <= tau) / n for tau in taus]
                    ax.step(taus, fr, where="post", label=label)
                ax.set_xlabel("Solution Time [min]"); ax.set_ylabel("Fraction")
                ax.set_title(f">= {gamma*100:.0f}% Gap Closed ({fam_name.upper()}, δ=50%)")
                ax.legend(fontsize=6)
                fig.tight_layout()
                fig.savefig(os.path.join(FIGS, f"fig6_{fam_name}_gamma{gamma}.png"), dpi=150)
                plt.close(fig)
                print("fig6", fam_name, gamma, "ok")


def fig_appendix():
    # Appendix Fig 7-11: single-instance bound-over-time curves (paper
    # appendix layout). Fig 7 is a single panel (SNIP instance0_50_3);
    # Fig 8-11 have three panels each (SSLP top-left / SSLPV top-right /
    # SNIP bottom-left). SNIP files carry the pi00.1 suffix.
    # Data gaps (the sweeps are not defined in the suite grid and no new
    # long runs are started): SNIP exact exists only at delta=50%; the SSLPV
    # rstr1/rstr2/rstrmip files exist only at delta=50% K=20. Panels are
    # drawn from the available data and the legends reflect that.
    optima = load_optima()
    deltas = ((0.001, "0.1%"), (0.05, "5%"), (0.5, "50%"), (1.0, "100%"))
    snip_suf = "pi00.1"

    def fpath(fam, inst, tail):
        name = f"{inst}_{tail}_{snip_suf}.json" if fam == "snip" else f"{inst}_{tail}.json"
        p = os.path.join(RAW, fam, name)
        return p if os.path.exists(p) else None

    def draw_panel(ax, fam, inst, entries):
        z = optima[inst]["bnc"]["objval"]
        drew_lp = False
        t_max = 60.0
        for label, tail in entries:
            p = fpath(fam, inst, tail)
            if p is None:
                continue
            rec = load_json(p)
            curve = rec["bound_curve"]
            ts = [pt["t"] / 60 for pt in curve]
            ys = [pt["lb"] for pt in curve]
            if len(ts) == 1:
                # Single-point curve (only the init phase finished within
                # the limit): draw a flat line from t=0.
                ax.plot([0, ts[0]], [ys[0], ys[0]], label=label)
                ax.plot([ts[0]], [ys[0]], marker=".", ms=4)
            else:
                ax.step(ts, ys, where="post", label=label)
            t_max = max(t_max, ts[-1])
            if not drew_lp:
                ax.axhline(rec["lp_bound"], ls="--", lw=0.8, color="red", label="LP Bound")
                drew_lp = True
        ax.axhline(z, ls=":", lw=0.8, color="goldenrod", label="Optimal Value")
        ax.set_xlim(0, t_max * 1.03)
        ax.set_xlabel("Solution Time [min]")
        ax.set_ylabel("Bound")
        ax.set_title(inst)
        ax.legend(fontsize=6)

    def fig_grid(num, entries_fam):
        fig, axes = plt.subplots(2, 2, figsize=(10, 8))
        draw_panel(axes[0][0], "sslp", "sslp1_20_100_200", entries_fam("sslp"))
        draw_panel(axes[0][1], "sslpv", "sslp1_20_100_200_var", entries_fam("sslpv"))
        draw_panel(axes[1][0], "snip", "instance0_50_3", entries_fam("snip"))
        axes[1][1].axis("off")
        fig.tight_layout()
        fig.savefig(os.path.join(FIGS, f"fig{num}.png"), dpi=150)
        plt.close(fig)
        print("fig", num, "ok")

    # Fig 7: SNIP instance0_50_3, Exact delta sweep (data only at delta=50%).
    fig, ax = plt.subplots(figsize=(5, 4))
    draw_panel(ax, "snip", "instance0_50_3",
               [(f"δ = {dl}", f"exact_d{d}") for d, dl in deltas])
    fig.tight_layout()
    fig.savefig(os.path.join(FIGS, "fig7.png"), dpi=150)
    plt.close(fig)
    print("fig 7 ok")

    # Fig 8: Rstr1 K=10 (SSLPV data is K=20), delta sweep.
    fig_grid(8, lambda fam: (
        [(f"δ = {dl}", f"rstr1_d{d}_K10") for d, dl in deltas] if fam == "sslp"
        else ([("δ = 50% (K=20)", "rstr1_d0.5_K20")] if fam == "sslpv"
              else [(f"δ = {dl}", f"rstr1_d{d}_K10") for d, dl in deltas])))

    # Fig 9: Rstr1 delta=50% with varying K.
    fig_grid(9, lambda fam: (
        [(f"K = {K}", f"rstr1_d0.5_K{K}") for K in (5, 10, 20)] if fam == "sslp"
        else ([("K = 20", "rstr1_d0.5_K20")] if fam == "sslpv"
              else [(f"K = {K}", f"rstr1_d0.5_K{K}") for K in (5, 10, 20)])))

    # Fig 10: Rstr2 delta=50% with varying K.
    fig_grid(10, lambda fam: (
        [(f"K = {K}", f"rstr2_d0.5_K{K}") for K in (5, 10, 20)] if fam == "sslp"
        else ([("K = 20", "rstr2_d0.5_K20")] if fam == "sslpv"
              else [(f"K = {K}", f"rstr2_d0.5_K{K}") for K in (5, 10, 20)])))

    # Fig 11: RstrMIP delta=50% with varying K, compared with BDD.
    fig_grid(11, lambda fam: (
        ([(f"K = {K}", f"rstrmip_d0.5_K{K}") for K in (3, 5, 10, 20)]
         + [("BDD", "bdd3_d0.5")]) if fam == "sslp"
        else ([("K = 20", "rstrmip_d0.5_K20"), ("BDD", "bdd3_d0.5")] if fam == "sslpv"
              else ([(f"K = {K}", f"rstrmip_d0.5_K{K}") for K in (3, 5, 10, 20)]
                    + [("BDD", "bdd3_d0.5")]))))


def table1():
    # Table 1: integrality-gap statistics after 60 minutes of
    # RstrMIP(K=20) (LP bound before vs. after).
    optima = load_optima()
    rows = {}
    for fam, insts in (("SSLP", [f"sslp{k}_{m}_{n}_{s}" for k in (1, 2, 3)
                                for (m, n) in ((20, 100), (30, 70), (40, 50), (50, 40))
                                for s in (50, 200)]),
                       ("SSLPV", [f"sslp{k}_{m}_{n}_{s}_var" for k in (1, 2, 3)
                                  for (m, n) in ((20, 100), (30, 70), (40, 50), (50, 40))
                                  for s in (50, 200)]),
                       ("SNIP", [f"instance{i}_{b}_3" for i in range(5)
                                 for b in (30, 50, 70, 90)])):
        lp_gaps, after_gaps = [], []
        for inst in insts:
            rec = find_record(fam.lower(), inst, lambda rest: rest.startswith("rstrmip_d0.5_K20"))
            if rec is None:
                continue
            z = optima[inst]["bnc"]["objval"]
            lp = rec["lp_bound"]
            final = rec["bound_curve"][-1]["lb"]
            lp_gaps.append(abs((z - lp) / z) * 100.0)
            after_gaps.append(abs((z - final) / z) * 100.0)
        if lp_gaps:
            rows[fam] = {
                "n": len(lp_gaps),
                "lp_min": min(lp_gaps), "lp_max": max(lp_gaps),
                "lp_avg": sum(lp_gaps) / len(lp_gaps),
                "after_min": min(after_gaps), "after_max": max(after_gaps),
                "after_avg": sum(after_gaps) / len(after_gaps),
            }
    print(json.dumps(rows, indent=1))
    with open(os.path.join(REPO, "results", "table1.json"), "w") as f:
        json.dump(rows, f, indent=1)


if __name__ == "__main__":
    os.makedirs(FIGS, exist_ok=True)
    import sys
    what = sys.argv[1] if len(sys.argv) > 1 else "all"
    if what in ("all", "figs"):
        fig1()
        fig_profiles()
    if what in ("all", "figs", "appendix"):
        fig_appendix()
    if what in ("all", "table1"):
        table1()
