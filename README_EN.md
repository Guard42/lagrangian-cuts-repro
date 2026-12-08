# lagrangian-cuts-repro

**[简体中文](README.md) | English**

[![CI](https://github.com/Guard42/lagrangian-cuts-repro/actions/workflows/ci.yml/badge.svg)](https://github.com/Guard42/lagrangian-cuts-repro/actions/workflows/ci.yml)

Independent C++17 reproduction and Lean 4 formalization of Rui Chen and James Luedtke, *On Generating Lagrangian Cuts for Two-Stage Stochastic Integer Programs* (INFORMS Journal on Computing, 2022, [doi:10.1287/ijoc.2022.1185](https://doi.org/10.1287/ijoc.2022.1185)).

This repository contains:
- **Solver and benchmarks**: C++17 implementation using the Gurobi C API for the three problem families (SSLP / SSLPV / SNIP), Algorithms 1–3, and six cut-generation methods (StrBen / BDD / Exact / Rstr1 / Rstr2 / RstrMIP), reproducing Tables 1–5 and Figures 1–11.
- **Raw data and figures**: 1304 per-instance JSON outputs across 10 suites, aggregated table JSONs, and reproduced figures side by side with the paper originals.
- **Lean 4 formalization**: Formal proofs in Lean 4 / Mathlib for all theorems and lemmas of the paper (18 results), verified in CI with a zero-`sorry` check and an axiom whitelist.

Key differences from the paper's experimental setup:
- Experiments run on Windows 11 with Gurobi 13.0.2 (the paper used Gurobi 8.1.1 / 9.0.3).
- The DSP 1.1.3 baseline requires CPLEX and could not be run; paper values are quoted with † for reference.
- The authors' repository omits the BDD implementation; our BDD is re-implemented from §5.1 of the paper.
- On Gurobi 13.0.2, heuristic solutions can bypass the `MIPSOL` callback and corrupt pruning, so branch-and-cut uses a callback-free iterative repair loop (see [Deviations](#deviations-from-the-paper-setup)).

---

## Repository Layout

```
├── cpp/                     C++17 implementation (MSVC, dynamic Gurobi C API)
│   ├── build.bat            MSVC build script producing cpp/build/lagcut_cpp.exe
│   ├── grb_api.*            Dynamic loader for gurobi130.dll
│   ├── instance.h           SSLP / SSLPV / SNIP instance readers
│   ├── problem.h, model.h   Two-stage SIP formulation and Benders components
│   ├── algorithms.*         StrBen / BDD3 / Exact / Rstr1 / Rstr2 / RstrMIP
│   ├── bnc.*                Branch-and-cut (Algorithm 3 and callback-free repair loop)
│   └── main.cpp             CLI entry point
├── analysis/                Python scripts: suite runners, plotting, tables, coverage audit
├── lean/                    Lean 4 + Mathlib formalization
│   ├── LagcutRepro/LP/      Farkas / KKT base (ported, with provenance headers)
│   ├── LagcutRepro/Model/   SIP data, Q̄*, Lagrangian cuts, z_LC / z_D / z_PI
│   ├── LagcutRepro/Props/   Prop 2, Prop 4, Thm 1, Thm 3, Thm 5, Alg 1
│   └── AxiomsAudit.lean     Axiom whitelist check for all 18 results
├── scripts/                 Instance fetch scripts (clones the authors' repository)
├── assets/
│   ├── paper_figs/          11 figures cropped from the paper PDF (fig1_paper.png – fig11_paper.png)
│   └── figs/                11 reproduced figures in paper panel layouts (fig1.png – fig11.png)
├── results/                 Aggregated tables (table1.json, tables_53.json) and raw run JSONs
├── docs/                    Deviations, theorem inventory, experiment matrix, theory notes
└── REPRODUCTION_REPORT.md   Per-suite verification report
```

## Quickstart

Prerequisites: Windows with MSVC 2022 Build Tools, Gurobi 13.x (licensed), Python 3.12 (for analysis and plotting), and optionally Lean 4.16 + Mathlib (for checking the proofs).

```bat
:: 1. Build the C++ solver from the repository root (produces cpp\build\lagcut_cpp.exe)
cpp\build.bat

:: 2. Fetch benchmark instances (clones the authors' SIP_LAG repository)
powershell -ExecutionPolicy Bypass -File scripts\fetch_instances.ps1

:: 3. Solve one instance via extensive form (ground-truth check)
cpp\build\lagcut_cpp.exe --family sslp --instance sslp1_50_40_50 --method extensive ^
    --instances-dir external\SIP_LAG\Instances --out out.json

:: 4. Solve one SSLPV instance with LBC
cpp\build\lagcut_cpp.exe --family sslpv --instance sslp1_20_100_200_var ^
    --method lbc --bnc-time 7200 --delta 0.5 --K 10 ^
    --instances-dir external\SIP_LAG\Instances --out out.json

:: 5. Run a root-node suite or branch-and-cut suite
python -I analysis\run_root_suite.py --suite fig6 --timelimit 3600
python -I analysis\run_bnc_suite.py --suite table2 --limit 7200

:: 6. Regenerate figures and tables from raw JSONs
python -I analysis\make_figs.py all
python -I analysis\make_tables.py
```

Check the Lean 4 formalization and axiom whitelist:

```bash
cd lean && lake build && lake env lean AxiomsAudit.lean
```

---

## Experimental Results

All runs follow the paper's limits: 3600 s for root-node cut generation and 7200 s for solving to optimality, single-threaded per instance, parallelized across instances (1304 runs across 10 suites).

Notation:
- **LBC**: root-node restricted separation (RstrMIP, δ = 50%, K = 10, early stopping) followed by branch-and-cut.
- **BBC**: branch-and-cut with Benders and integer L-shaped cuts only (Algorithm 3).
- Cells marked † quote DSP values from the paper.

### Correctness Checks (Extensive Form vs. Decomposition)

| Check | Authors' output | Ours |
| --- | --- | --- |
| SSLP `sslp1_50_40_50` optimum | BnC −286.7999939 | extensive −286.7999909297 |
| SNIP `instance0_30_3` optimum | BnC 0.21642915 | BBC / LBC 0.216429; extensive 0.2164291557 |
| SSLP `sslp1_50_40_50` LP relaxation | ≈ −454.84 | −454.831 |
| SSLPV `sslp1_20_100_200_var` LP bound | ≈ −1175 | −1175.08 |

### Table 1 — Integrality Gaps Closed by RstrMIP (K = 20, 60 min)

**Paper:**

| Family | LP gap (%) min | max | average | Gap after cuts (%) min | max | average |
| --- | --- | --- | --- | --- | --- | --- |
| SSLP | 32.9 | 58.0 | 44.4 | 0.0 | 3.6 | 0.7 |
| SSLPV | 18.2 | 27.8 | 23.8 | 0.0 | 2.1 | 0.8 |
| SNIP | 22.1 | 34.2 | 28.0 | 0.8 | 5.9 | 3.0 |

**Ours (from `results/table1.json`):**

| Family | LP gap (%) min | max | average | Gap after cuts (%) min | max | average |
| --- | --- | --- | --- | --- | --- | --- |
| SSLP | 32.87 | 58.59 | 45.11 | 0.00 | 1.86 | 0.42 |
| SSLPV | 18.19 | 27.77 | 23.76 | 0.00 | 3.28 | 1.34 |
| SNIP | 22.10 | 34.15 | 28.00 | 0.90 | 5.84 | 3.24 |

Initial LP gaps and post-cut residual gaps are comparable in magnitude across all three families, with SNIP LP gaps matching digit for digit.

### Fig 1 — Relative Gap Tolerance δ (Exact Separation, Single Instances)

| Paper original | Our reproduction |
| :---: | :---: |
| ![Paper Fig 1](assets/paper_figs/fig1_paper.png) | ![Reproduced Fig 1](assets/figs/fig1.png) |

Left: `sslp1_20_100_200` (SSLP); right: `sslp1_20_100_200_var` (SSLPV). Larger δ values raise the lower bound faster: on `sslp1_20_100_200`, δ = 50% reaches −1000 in 588 s and δ = 100% in 669 s, while δ = 0.1% and 5% stay below −1000 throughout the 3600 s limit.

### Fig 2 — δ Sweep on SSLP (Top: Exact; Bottom: Rstr1, K = 10)

| Paper original | Our reproduction |
| :---: | :---: |
| ![Paper Fig 2](assets/paper_figs/fig2_paper.png) | ![Reproduced Fig 2](assets/figs/fig2.png) |

On SSLP, δ = 50% and 100% outperform smaller δ at both γ = 0.75 and γ = 0.95, and Rstr1 (K = 10) closes gaps faster than Exact. Under Gurobi 13, the 60-minute fractions at γ = 0.95 are lower than in the paper, while the relative ordering across δ matches.

### Fig 3 — δ Sweep on SNIP (Rstr1, K = 10)

| Paper original | Our reproduction |
| :---: | :---: |
| ![Paper Fig 3](assets/paper_figs/fig3_paper.png) | ![Reproduced Fig 3](assets/figs/fig3.png) |

All four δ values cluster closely on SNIP at γ = 0.75 (11/20–13/20 within 60 min vs. 16/20–19/20 in the paper), matching the paper's observation that SNIP is insensitive to δ; at γ = 0.95, our runs reach 0/20 within 60 min (vs. 5/20–9/20 in the paper).

### Fig 4 — Basis Size K on SSLP (δ = 50%)

| Paper original | Our reproduction |
| :---: | :---: |
| ![Paper Fig 4](assets/paper_figs/fig4_paper.png) | ![Reproduced Fig 4](assets/figs/fig4.png) |

Top: Rstr1 and Rstr2; bottom: RstrMIP. Rstr1 is sensitive to K (K = 5 lags at γ = 0.95), Rstr2 improves monotonically with K, and RstrMIP behaves similarly across K ∈ {5, 10, 20} while reaching 100% quickly at γ = 0.75.

### Fig 5 — Basis Size K on SNIP (δ = 50%)

| Paper original | Our reproduction |
| :---: | :---: |
| ![Paper Fig 5](assets/paper_figs/fig5_paper.png) | ![Reproduced Fig 5](assets/figs/fig5.png) |

Top: Rstr1 and Rstr2; bottom: RstrMIP. Rstr1 and Rstr2 track each other closely on SNIP with K = 20 ahead of K = 5 and K = 10. RstrMIP reaches 20/20 for every K at γ = 0.75, while its 60-minute γ = 0.95 fractions are lower than in the paper.

### Fig 6 — Six-Method Comparison (δ = 50%, K = 20)

| Paper original | Our reproduction |
| :---: | :---: |
| ![Paper Fig 6](assets/paper_figs/fig6_paper.png) | ![Reproduced Fig 6](assets/figs/fig6.png) |

Rows from top to bottom: SSLP (24 instances), SSLPV (24 instances), SNIP (20 instances); left column γ = 0.75, right column γ = 0.95. Exact 60-minute counts from our raw JSONs (γ = 0.75 / γ = 0.95):

| Method | SSLP (N=24) | SSLPV (N=24) | SNIP (N=20) |
| --- | --- | --- | --- |
| StrBen | 0/24 / 0/24 | 0/24 / 0/24 | 0/20 / 0/20 |
| BDD | 0/24 / 0/24 | 0/24 / 0/24 | 0/20 / 0/20 |
| Exact | 15/24 / 5/24 | 6/24 / 0/24 | 0/20 / 0/20 |
| Rstr1 | 24/24 / 20/24 | 21/24\* / 5/24 | 20/20 / 1/20 |
| Rstr2 | 24/24 / 21/24 | 24/24 / 8/24 | 20/20 / 1/20 |
| RstrMIP | 24/24 / 24/24 | 24/24 / 13/24 | 20/20 / 1/20 |

\* On SSLPV, three Rstr1 runs logged their final bound at wall-clock 3600.20–3600.23 s when the 3600 s limit triggered, so the plotted curve at `t ≤ 60.0 min` shows 21/24 and including those final records gives 24/24.

The method ranking matches the paper: RstrMIP is fastest overall, followed by Rstr2 and Rstr1; StrBen does not close 75% of the gap on any instance in any family; Exact does not close 75% on any SNIP instance within one hour. Two quantitative differences appear in the plots: our §5.1 re-implementation of BDD is slower on SSLP/SSLPV than in the paper (0/24 reaching 75% within 60 min), and the SNIP γ = 0.95 counts are lower than in the paper.

### Table 2 — Solving SSLP Instances to Optimality (2 h)

**Paper:**

| Metric | \|S\|=50 LBC | BBC | DSP† | \|S\|=200 LBC | BBC | DSP† |
| --- | --- | --- | --- | --- | --- | --- |
| # solved | 12/12 | 0/12 | 12/12 | 12/12 | 0/12 | 7/12 |
| Avg soln time | 1496 | ≥ 7200 | 1259 | 4343 | ≥ 7200 | ≥ 5365 |
| Avg gap % | 0.0 | 18.1 | — | 0.0 | 27.0 | — |
| Avg B&C time | 25 | ≥ 7200 | — | 163 | ≥ 7200 | — |
| Avg #nodes | 775 | 13808 | — | 1411 | 3954 | — |

**Ours (from `results/tables_53.json`; times and nodes averaged over solved instances, gap over unsolved instances):**

| Metric | \|S\|=50 LBC | BBC | \|S\|=200 LBC | BBC |
| --- | --- | --- | --- | --- |
| # solved | 12/12 | 0/12 | 11/12 | 0/12 |
| Avg soln time | 1017 | ≥ 7200 | 3015 | ≥ 7200 |
| Avg gap % | 0.0 | 42.9 | 6.96 | 56.9 |
| Avg B&C time | 72 | ≥ 7200 | 182 | ≥ 7200 |
| Avg #nodes | 219 | — | 296 | — |

LBC solves 23/24 instances (one |S|=200 instance reaches the 7200 s limit at 6.96% gap), while BBC solves 0/24.

### Table 3 — Solving SSLPV Instances to Optimality (2 h)

**Paper:**

| Metric | \|S\|=50 LBC | BBC | DSP† | \|S\|=200 LBC | BBC | DSP† |
| --- | --- | --- | --- | --- | --- | --- |
| # solved | 11/12 | 0/12 | 3/12 | 7/12 | 0/12 | 2/12 |
| Avg soln time | ≥ 2537 | ≥ 7200 | — | ≥ 5894 | ≥ 7200 | — |
| Avg gap % | 0.1 | 18.4 | — | 0.3 | 20.8 | — |
| Avg B&C time | ≥ 605 | ≥ 7197 | — | ≥ 1156 | ≥ 7191 | — |
| Avg #nodes | ≥ 7101 | ≥ 22970 | — | ≥ 6300 | ≥ 8945 | — |

**Ours (from `results/tables_53.json`; times and nodes averaged over solved instances, gap over unsolved instances):**

| Metric | \|S\|=50 LBC | BBC | \|S\|=200 LBC | BBC |
| --- | --- | --- | --- | --- |
| # solved | 9/12 | 0/12 | 3/12 | 0/12 |
| Avg soln time | 2064 | ≥ 7200 | 4041 | ≥ 7200 |
| Avg gap % | 2.95 | 37.28 | 0.93 | 17.34 |
| Avg B&C time | 497 | ≥ 7200 | 431 | ≥ 7200 |
| Avg #nodes | 1359 | — | 374 | — |

BBC solves 0/24 instances and LBC solves more instances for |S|=50 than for |S|=200. The total solved count is lower than reported in the paper (12/24 vs. 18/24). Same-machine profiling shows our C++ root cut generation takes 0.27–0.48× the per-iteration time of the authors' Python code and leads by 10–61 in lower bound at equal wall time; the difference arises in the post-root branch-and-cut phase under Gurobi 13 vs. 8.1.1. In addition, the authors' archived output files support 5/12 solved for |S|=200. Doubling the limit to 4 hours increases LBC solved instances to 15/24.

### Table 4 — Solving SNIP Instances to Optimality (2 h)

**Paper:**

| Metric | LBC | BBC | DSP† |
| --- | --- | --- | --- |
| # solved | 20/20 | 20/20 | 0/20 |
| Avg soln time | 2433 | 163 | ≥ 7200 |
| Avg gap % | 0.0 | 0.0 | — |
| Avg B&C time | 71 | 116 | — |
| Avg #nodes | 1231 | 3348 | — |

**Ours (from `results/tables_53.json`):**

| Metric | LBC | BBC |
| --- | --- | --- |
| # solved | 20/20 | 20/20 |
| Avg soln time | 3173 | 166 |
| Avg gap % | 0.0 | 0.0 |
| Avg B&C time | 100 | 158 |
| Avg #nodes | 447 | 1315 |

Both methods solve all 20 SNIP instances to matching optimal values; BBC averages 166 s compared with 163 s in the paper.

### Table 5 — SNIP with Presolve and Cuts Disabled (2 h)

**Paper:**

| Metric | LBC | BBC |
| --- | --- | --- |
| # solved | 20/20 | 9/20 |
| Avg soln time | 2385 | ≥ 4981 |
| Avg gap % | 0.0 | 2.9 |
| Avg B&C time | 71 | ≥ 4534 |
| Avg #nodes | 4236 | ≥ 2923914 |

**Ours (from `results/tables_53.json`; BBC times and nodes averaged over the 6 solved instances, gap over the 14 unsolved instances):**

| Metric | LBC | BBC |
| --- | --- | --- |
| # solved | 20/20 | 6/20 |
| Avg soln time | 2091 | 1152 |
| Avg gap % | 0.0 | 3.27 |
| Avg B&C time | 149 | 1148 |
| Avg #nodes | 1171 | 234043 |

With solver presolve and cuts disabled, BBC drops to 6/20 solved (8/20 under a 4-hour window) with large search trees, while LBC still solves all 20/20 instances.

### Appendix Figures 7–11 — Single-Instance Convergence Profiles

Each three-panel figure covers `sslp1_20_100_200` (top-left, SSLP), `sslp1_20_100_200_var` (top-right, SSLPV), and `instance0_50_3` (bottom-center, SNIP). Because the SSLPV grid only runs δ = 50% with K = 20, the top-right panels in Figs 8–11 plot that configuration (plus BDD in Fig 11).

#### Fig 7 — Exact δ Sweep on SNIP (`instance0_50_3`)

| Paper original | Our reproduction |
| :---: | :---: |
| ![Paper Fig 7](assets/paper_figs/fig7_paper.png) | ![Reproduced Fig 7](assets/figs/fig7.png) |

Exact makes almost no progress above the LP relaxation on SNIP within one hour (our grid only includes δ = 50%), consistent with the paper.

#### Fig 8 — Rstr1 δ Sweep

| Paper original | Our reproduction |
| :---: | :---: |
| ![Paper Fig 8](assets/paper_figs/fig8_paper.png) | ![Reproduced Fig 8](assets/figs/fig8.png) |

#### Fig 9 — Rstr1 K Sweep (δ = 50%)

| Paper original | Our reproduction |
| :---: | :---: |
| ![Paper Fig 9](assets/paper_figs/fig9_paper.png) | ![Reproduced Fig 9](assets/figs/fig9.png) |

#### Fig 10 — Rstr2 K Sweep (δ = 50%)

| Paper original | Our reproduction |
| :---: | :---: |
| ![Paper Fig 10](assets/paper_figs/fig10_paper.png) | ![Reproduced Fig 10](assets/figs/fig10.png) |

#### Fig 11 — RstrMIP K Sweep (δ = 50%) vs. BDD

| Paper original | Our reproduction |
| :---: | :---: |
| ![Paper Fig 11](assets/paper_figs/fig11_paper.png) | ![Reproduced Fig 11](assets/figs/fig11.png) |

RstrMIP converges faster than BDD on all three representative instances; our §5.1 BDD re-implementation advances more slowly than the curves in the paper.

---

## Extended-Window Rerun of Unsolved Instances

All 27 instances that did not finish under the standard 7200 s limit (12 SSLPV LBC, 1 SSLP LBC, 14 SNIP BBC-basic) were rerun with a 14400 s (4 h) window:
- **5 instances closed or found their first feasible solution**: for example, `sslp2_50_40_200_var` had no feasible solution at 7200 s and solved to optimality within 14400 s; `sslp3_20_100_200_var` moved from −958.8 to optimal −969.67.
- **22 instances stalled**: bounds and incumbents barely moved across the doubled window (e.g., `sslp3_30_70_200_var` moved from −658.14 to −657.80), matching the post-root B&C endgame stall seen in profiling.

Under the 4-hour window, Table 3 LBC rises from 12/24 to 15/24 (paper 18/24), and Table 5 BBC rises from 6/20 to 8/20 (paper 9/20). Spot-check reruns of an already-solved instance under the same parameters show that Gurobi 13 runs on this machine are not bit-for-bit deterministic across invocations.

---

## Deviations from the Paper Setup

1. **Solver version**: We use Gurobi 13.0.2 (the paper used 8.1.1 / 9.0.3); solver trajectories and node counts differ across versions.
2. **Cut-violation tolerance**: Set to 1e-6 to match the authors' archived run headers (`tol=1e-06`), whereas the paper text states 1e-8.
3. **DSP baseline**: DSP 1.1.3 requires CPLEX 12.10 and could not be run locally.
4. **BDD implementation**: Omitted from the authors' repository and re-implemented from §5.1.
5. **Heuristics**: `Heuristics=0` is kept to match the paper's setup.
6. **Callback-free branch-and-cut and `SUBOPTIMAL(13)` handling**: On Gurobi 13, heuristic solutions can bypass the `MIPSOL` callback and become incumbents without verification (causing a false optimum of 0.194139 on SNIP `instance1_50_3` whose true optimum is 0.175512). Branch-and-cut therefore uses a callback-free iterative repair loop and marks `solved` only after recourse verification passes. When large SSLPV master problems occasionally terminate with `SUBOPTIMAL(13)`, the loop verifies the returned incumbent, adds cuts, and stops only after 5 consecutive rounds with no bound improvement; these events are logged under `master_status_events`.
7. **Benders level-phase stall check**: When projection steps stall below the true LP relaxation, the solver performs one extra cut evaluation at the current master solution before exiting.
8. **Run-to-run determinism**: Same-machine Gurobi 13 runs under identical parameters do not reproduce bit for bit.

Full entries are recorded in [docs/DEVIATIONS.md](docs/DEVIATIONS.md) and per-suite checks in [REPRODUCTION_REPORT.md](REPRODUCTION_REPORT.md).

---

## Lean 4 Formalization

`lean/` formalizes every theorem and lemma of the paper in Lean 4.16 with Mathlib (18 results). CI runs `lake build`, a source check (rejecting `sorry`, `admit`, `native_decide`, and custom `axiom` declarations), and `AxiomsAudit.lean` checking that all proofs depend only on `propext`, `Classical.choice`, and `Quot.sound`.

| Paper item | Lean declaration |
| --- | --- |
| Lagrangian cut validity (13) | `SIPData.valid_Qbar` |
| Positive homogeneity and π0 → 0⁺ control | `pos_hom_Qbar`, `Qbar_le_of_tendsto_at_zero` |
| Theorem 1 (Carøe–Schultz duality) | `Thm1.caroe_schultz`, `zD_dual_eq_zDconv` |
| Proposition 2 | `SIPData.prop2` |
| Theorem 3 (z_LC = z_D) | `Thm3.zLC_eq_zD` |
| Proposition 4 | `Prop4.zPI_eq_zCutModel` |
| Theorem 5 (restricted-separation convergence) | `thm5_accum`, `thm5_accum_clusterPt` |
| Algorithm 1 convergence and termination | `Alg1.alg1_convergence`, `alg1_termination_guarantee` |
| Duality equivalence chain | `Thm1.zLC_eq_zD_dual` |

During formalization, we identified a gap in the paper's proof of Proposition 2: the π0 = 0 case cites Rockafellar Theorem 7.1, which does not apply when K_s is unbounded. Our formal proof closes this with an explicit assumption that K_s is closed, convex, and compact. Details are in [docs/THEORY_FINDINGS.md](docs/THEORY_FINDINGS.md).

---

## License

Code in this repository is licensed under the [MIT License](LICENSE). Benchmark instances belong to their original sources and the authors' unlicensed repository; they are fetched by script and are not redistributed.

## Citation

If you use this repository or its data, please cite the original paper:

```bibtex
@article{chen2022lagrangian,
  author  = {Rui Chen and James Luedtke},
  title   = {On Generating Lagrangian Cuts for Two-Stage Stochastic Integer Programs},
  journal = {INFORMS Journal on Computing},
  year    = {2022},
  doi     = {10.1287/ijoc.2022.1185}
}
```
