"""Paper-layout figure generation (paper section 5.2 figures and appendix)
plus Table 1.

Every figure of the paper maps to exactly one PNG file whose panel grid,
panel titles, axes and legends follow the paper:

    fig1.png  Fig 1  (1x2)  Exact delta sweep, bound-over-time curves
    fig2.png  Fig 2  (2x2)  SSLP profiles: Exact (top), Rstr1 (bottom),
                            gamma 0.75 (left) / 0.95 (right)
    fig3.png  Fig 3  (1x2)  SNIP Rstr1(K=10) profiles
    fig4.png  Fig 4  (2x2)  SSLP K-tradeoff: Rstr1/Rstr2 (top), RstrMIP
                            (bottom), delta = 50%
    fig5.png  Fig 5  (2x2)  SNIP K-tradeoff, same layout
    fig6.png  Fig 6  (3x2)  six methods; rows SSLP/SSLPV/SNIP, columns
                            gamma 0.75/0.95
    fig7.png  Fig 7  (1x1)  SNIP instance0_50_3, Exact delta sweep
    fig8-11   Appendix   (2+1) Rstr1/Rstr1/Rstr2/RstrMIP single-instance
                            curves over SSLP (top-left), SSLPV (top-right),
                            SNIP (bottom-center)

Module usage:
    python -I analysis/make_figs.py all        # figures + table1
    python -I analysis/make_figs.py figs       # all 11 figures
    python -I analysis/make_figs.py appendix   # appendix Fig 7-11 only
    python -I analysis/make_figs.py table1     # Table 1 JSON only

Input:
    results/raw/<family>/<instance>_<method>_<params>.json and
    results/raw/paper_optima.json. No solver is launched.

Output:
    fig1.png ... fig11.png in results/figs/ and assets/figs/ (same names,
    overwritten), plus results/table1.json.

Exit code: 0 on success; raises on missing input JSON.
"""
import glob
import json
import os
import shutil

import matplotlib

matplotlib.use("Agg")
import matplotlib.pyplot as plt

REPO = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
RAW = os.path.join(REPO, "results", "raw")
FIGS = os.path.join(REPO, "results", "figs")
ASSETS = os.path.join(REPO, "assets", "figs")
H = 3600.0

SSLP_INSTANCES = [f"sslp{k}_{m}_{n}_{s}" for k in (1, 2, 3)
                  for (m, n) in ((20, 100), (30, 70), (40, 50), (50, 40))
                  for s in (50, 200)]
SNIP_INSTANCES = [f"instance{i}_{b}_3" for i in range(5) for b in (30, 50, 70, 90)]
SSLPV_INSTANCES = [n + "_var" for n in SSLP_INSTANCES]
DELTAS = (0.001, 0.05, 0.5, 1.0)


def load_json(path):
    with open(path, encoding="utf-8") as f:
        return json.load(f)


def load_optima():
    return load_json(os.path.join(RAW, "paper_optima.json"))


def save(fig, name):
    """Save a figure to results/figs/ and mirror it into assets/figs/."""
    p1 = os.path.join(FIGS, name)
    fig.savefig(p1, dpi=150)
    os.makedirs(ASSETS, exist_ok=True)
    shutil.copyfile(p1, os.path.join(ASSETS, name))
    plt.close(fig)
    print(name, "ok")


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


def time_to_close(entry, zip_val, gamma, horizon=H):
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
    if closed_fraction(curve, lp, zip_val, horizon) >= gamma:
        return curve[-1]["t"]
    return None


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


def snip_core(inst):
    """--instance value of a SNIP name instanceN_b_3 is just instanceN."""
    return inst.split("_")[0]


def profile_times(fam, insts, matcher, gamma, optima):
    """Collect gap-closing times over a set of instances for one curve."""
    times = []
    for inst in insts:
        rec = find_record(fam, inst, matcher)
        if rec is None:
            continue
        z = optima[inst]["bnc"]["objval"]
        times.append(time_to_close(rec, z, gamma, H))
    return times


def add_profile_curve(ax, times, label):
    """Add one gamma-gap-closed profile step curve to a panel (x axis in
    minutes, matching the paper)."""
    n = len(times)
    taus = [i * H / 300.0 / 60.0 for i in range(301)]
    fr = [sum(1 for t in times if t is not None and t <= tau * 60.0) / n for tau in taus]
    ax.step(taus, fr, where="post", label=label)


def finish_panel(ax, gamma):
    """Apply the paper's panel title and axes to a profile panel."""
    ax.set_title(f">={gamma*100:.1f}% Gap Closed", fontsize=9)
    ax.set_xlabel("Solution Time [min]")
    ax.set_ylabel("Fraction")
    ax.set_ylim(-0.05, 1.05)
    ax.legend(fontsize=6)


def fig1(optima):
    """Fig 1: Exact delta sweep, bound-over-time curves, SSLP (left) and
    SSLPV (right)."""
    fig, axes = plt.subplots(1, 2, figsize=(10.5, 4.2))
    for ax, (inst, fam) in zip(axes, (("sslp1_20_100_200", "sslp"),
                                      ("sslp1_20_100_200_var", "sslpv"))):
        recs = {}
        for d in DELTAS:
            p = os.path.join(RAW, fam, f"{inst}_exact_d{d}.json")
            if os.path.exists(p):
                recs[d] = load_json(p)
        for d, rec in sorted(recs.items()):
            curve = rec["bound_curve"]
            ax.step([pt["t"] / 60 for pt in curve], [pt["lb"] for pt in curve],
                    where="post", label=f"δ = {d*100:.3g}%")
        if recs:
            ax.axhline(recs[list(recs)[0]]["lp_bound"], ls="--", lw=0.8, label="LP Bound")
        z = optima[inst]["bnc"]["objval"]
        ax.axhline(z, ls=":", lw=0.8, color="red", label="Optimal Value")
        ax.set_xlabel("Solution Time [min]")
        ax.set_ylabel("Bound")
        ax.set_title(inst, fontsize=9)
        ax.legend(fontsize=6)
    fig.tight_layout()
    save(fig, "fig1.png")


def fig2(optima):
    """Fig 2: SSLP gamma-gap-closed profiles, Exact (top) and Rstr1(K=10)
    (bottom), gamma 0.75 (left) / 0.95 (right)."""
    fig, axes = plt.subplots(2, 2, figsize=(10.5, 8))
    for col, gamma in ((0, 0.75), (1, 0.95)):
        ax = axes[0][col]
        for d in DELTAS:
            times = profile_times("sslp", SSLP_INSTANCES,
                                  lambda rest, dd=d: rest.startswith(f"exact_d{dd}"),
                                  gamma, optima)
            if times:
                add_profile_curve(ax, times, f"δ = {d*100:.3g}%")
        finish_panel(ax, gamma)
        ax = axes[1][col]
        for d in DELTAS:
            times = profile_times(
                "sslp", SSLP_INSTANCES,
                lambda rest, dd=d: rest.startswith(f"rstr1_d{dd}") and "_K10" in rest,
                gamma, optima)
            if times:
                add_profile_curve(ax, times, f"δ = {d*100:.3g}%")
        finish_panel(ax, gamma)
    fig.tight_layout()
    save(fig, "fig2.png")


def fig3(optima):
    """Fig 3: SNIP Rstr1(K=10) profiles, gamma 0.75 (left) / 0.95 (right)."""
    fig, axes = plt.subplots(1, 2, figsize=(10.5, 4.2))
    for ax, gamma in zip(axes, (0.75, 0.95)):
        for d in DELTAS:
            times = profile_times(
                "snip", SNIP_INSTANCES,
                lambda rest, dd=d: rest.startswith(f"rstr1_d{dd}") and "_K10" in rest
                and "pi00.1" in rest,
                gamma, optima)
            if times:
                add_profile_curve(ax, times, f"δ = {d*100:.3g}%")
        finish_panel(ax, gamma)
    fig.tight_layout()
    save(fig, "fig3.png")


def _k_tradeoff_panels(fam, insts, gamma, optima):
    """Shared builder of Fig 4/5 panels: (top curves, bottom curves)."""
    top = []
    for m in ("rstr1", "rstr2"):
        for K in (5, 10, 20):
            times = profile_times(
                fam, insts,
                lambda rest, mm=m, KK=K: rest.startswith(f"{mm}_d0.5_K{KK}")
                and (("pi00.1" in rest) if fam == "snip" else ("pi00.1" not in rest)),
                gamma, optima)
            if times:
                top.append((f"{m} K={K}", times))
    bottom = []
    for K in (3, 5, 10, 20):
        times = profile_times(
            fam, insts,
            lambda rest, KK=K: rest.startswith(f"rstrmip_d0.5_K{KK}")
            and (("pi00.1" in rest) if fam == "snip" else ("pi00.1" not in rest)),
            gamma, optima)
        if times:
            bottom.append((f"K = {K}", times))
    return top, bottom


def _draw_profile_lists(ax, series, gamma):
    for label, times in series:
        add_profile_curve(ax, times, label)
    finish_panel(ax, gamma)


def fig4(optima):
    """Fig 4: SSLP K tradeoff at delta=50%, Rstr1/Rstr2 (top) and RstrMIP
    (bottom), gamma 0.75 (left) / 0.95 (right)."""
    fig, axes = plt.subplots(2, 2, figsize=(10.5, 8))
    for col, gamma in ((0, 0.75), (1, 0.95)):
        top, bottom = _k_tradeoff_panels("sslp", SSLP_INSTANCES, gamma, optima)
        _draw_profile_lists(axes[0][col], top, gamma)
        _draw_profile_lists(axes[1][col], bottom, gamma)
    fig.tight_layout()
    save(fig, "fig4.png")


def fig5(optima):
    """Fig 5: SNIP K tradeoff at delta=50%, Rstr1/Rstr2 (top) and RstrMIP
    (bottom), gamma 0.75 (left) / 0.95 (right)."""
    fig, axes = plt.subplots(2, 2, figsize=(10.5, 8))
    for col, gamma in ((0, 0.75), (1, 0.95)):
        top, bottom = _k_tradeoff_panels("snip", SNIP_INSTANCES, gamma, optima)
        _draw_profile_lists(axes[0][col], top, gamma)
        _draw_profile_lists(axes[1][col], bottom, gamma)
    fig.tight_layout()
    save(fig, "fig5.png")


SIX_METHODS = (("StrBen", "strben_d0.5"), ("BDD", "bdd3_d0.5"),
               ("Exact", "exact_d0.5"), ("Rstr1", "rstr1_d0.5_K20"),
               ("Rstr2", "rstr2_d0.5_K20"), ("RstrMIP", "rstrmip_d0.5_K20"))


def fig6(optima):
    """Fig 6: six methods, delta=50% K=20; rows SSLP/SSLPV/SNIP, columns
    gamma 0.75/0.95 (matching the paper's 3x2 panel layout)."""
    fams = (("SSLP", "sslp", SSLP_INSTANCES), ("SSLPV", "sslpv", SSLPV_INSTANCES),
            ("SNIP", "snip", SNIP_INSTANCES))
    fig, axes = plt.subplots(3, 2, figsize=(10.5, 11.8))
    for row, (_, fam, insts) in enumerate(fams):
        for col, gamma in ((0, 0.75), (1, 0.95)):
            ax = axes[row][col]
            for label, pref in SIX_METHODS:
                times = []
                for inst in insts:
                    rec = find_record(
                        fam, inst,
                        lambda rest, pf=pref: rest.startswith(pf)
                        and (("pi00.1" in rest) if fam == "snip" else ("pi00.1" not in rest)))
                    if rec:
                        times.append(time_to_close(rec, optima[inst]["bnc"]["objval"], gamma, H))
                if times:
                    add_profile_curve(ax, times, label)
            finish_panel(ax, gamma)
    fig.tight_layout()
    save(fig, "fig6.png")


def fig_appendix():
    """Appendix Fig 7-11: single-instance bound-over-time curves.

    Fig 7 is a single panel (SNIP instance0_50_3); Fig 8-11 are one row of
    three panels (SSLP / SSLPV / SNIP). SNIP files carry the pi00.1 suffix.
    Data gaps (the sweeps are not defined in the suite grid and no new long
    runs are started): SNIP exact exists only at delta=50%; the SSLPV
    rstr1/rstr2/rstrmip files exist only at delta=50% K=20. Panels are drawn
    from the available data and the legends reflect that.
    """
    optima = load_optima()
    deltas = ((0.001, "0.1%"), (0.05, "5%"), (0.5, "50%"), (1.0, "100%"))
    snip_suf = "pi00.1"

    def fpath(fam, inst, tail):
        name = f"{inst}_{tail}_{snip_suf}.json" if fam == "snip" else f"{inst}_{tail}.json"
        p = os.path.join(RAW, fam, name)
        return p if os.path.exists(p) else None

    def draw_panel(ax, fam, inst, entries):
        z = optima[inst]["bnc"]["objval"]
        lp_val = None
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
            if lp_val is None:
                lp_val = rec["lp_bound"]
        if lp_val is not None:
            ax.axhline(lp_val, ls="--", lw=0.8, color="red", label="LP Bound")
        ax.axhline(z, ls=":", lw=0.8, color="goldenrod", label="Optimal Value")
        ax.set_xlim(0, t_max * 1.03)
        ax.set_xlabel("Solution Time [min]")
        ax.set_ylabel("Bound")
        ax.set_title(inst, fontsize=9)
        ax.legend(fontsize=6)

    def fig_row(num, entries_fam):
        fig = plt.figure(figsize=(10.5, 7.8))
        gs = fig.add_gridspec(2, 4)
        ax0 = fig.add_subplot(gs[0, 0:2])
        ax1 = fig.add_subplot(gs[0, 2:4])
        ax2 = fig.add_subplot(gs[1, 1:3])
        draw_panel(ax0, "sslp", "sslp1_20_100_200", entries_fam("sslp"))
        draw_panel(ax1, "sslpv", "sslp1_20_100_200_var", entries_fam("sslpv"))
        draw_panel(ax2, "snip", "instance0_50_3", entries_fam("snip"))
        fig.tight_layout()
        save(fig, f"fig{num}.png")

    # Fig 7: SNIP instance0_50_3, Exact delta sweep (data only at delta=50%).
    fig, ax = plt.subplots(figsize=(5, 4))
    draw_panel(ax, "snip", "instance0_50_3",
               [(f"δ = {dl}", f"exact_d{d}") for d, dl in deltas])
    fig.tight_layout()
    save(fig, "fig7.png")

    # Fig 8: Rstr1 K=10 (SSLPV data is K=20), delta sweep.
    fig_row(8, lambda fam: (
        [(f"δ = {dl}", f"rstr1_d{d}_K10") for d, dl in deltas] if fam == "sslp"
        else ([("δ = 50% (K=20)", "rstr1_d0.5_K20")] if fam == "sslpv"
              else [(f"δ = {dl}", f"rstr1_d{d}_K10") for d, dl in deltas])))

    # Fig 9: Rstr1 delta=50% with varying K.
    fig_row(9, lambda fam: (
        [(f"K = {K}", f"rstr1_d0.5_K{K}") for K in (5, 10, 20)] if fam == "sslp"
        else ([("K = 20", "rstr1_d0.5_K20")] if fam == "sslpv"
              else [(f"K = {K}", f"rstr1_d0.5_K{K}") for K in (5, 10, 20)])))

    # Fig 10: Rstr2 delta=50% with varying K.
    fig_row(10, lambda fam: (
        [(f"K = {K}", f"rstr2_d0.5_K{K}") for K in (5, 10, 20)] if fam == "sslp"
        else ([("K = 20", "rstr2_d0.5_K20")] if fam == "sslpv"
              else [(f"K = {K}", f"rstr2_d0.5_K{K}") for K in (5, 10, 20)])))

    # Fig 11: RstrMIP delta=50% with varying K, compared with BDD.
    fig_row(11, lambda fam: (
        ([(f"K = {K}", f"rstrmip_d0.5_K{K}") for K in (3, 5, 10, 20)]
         + [("BDD", "bdd3_d0.5")]) if fam == "sslp"
        else ([("K = 20", "rstrmip_d0.5_K20"), ("BDD", "bdd3_d0.5")] if fam == "sslpv"
              else ([(f"K = {K}", f"rstrmip_d0.5_K{K}") for K in (3, 5, 10, 20)]
                    + [("BDD", "bdd3_d0.5")]))))


def table1():
    """Table 1: integrality-gap statistics after 60 minutes of
    RstrMIP(K=20) (LP bound before vs. after)."""
    optima = load_optima()
    rows = {}
    for fam, insts in (("SSLP", SSLP_INSTANCES), ("SSLPV", SSLPV_INSTANCES),
                       ("SNIP", SNIP_INSTANCES)):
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
    optima = load_optima()
    if what in ("all", "figs"):
        fig1(optima)
        fig2(optima)
        fig3(optima)
        fig4(optima)
        fig5(optima)
        fig6(optima)
    if what in ("all", "figs", "appendix"):
        fig_appendix()
    if what in ("all", "table1"):
        table1()
