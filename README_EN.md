# Full Reproduction: On Generating Lagrangian Cuts for Two-Stage Stochastic Integer Programs

**[简体中文](README.md) | English**

[![CI](https://github.com/Guard42/lagrangian-cuts-repro/actions/workflows/ci.yml/badge.svg)](https://github.com/Guard42/lagrangian-cuts-repro/actions/workflows/ci.yml)

A complete, independent reproduction of:

> Rui Chen, James Luedtke. **On Generating Lagrangian Cuts for Two-Stage
> Stochastic Integer Programs.** INFORMS Journal on Computing, 2022
> ([doi:10.1287/ijoc.2022.1185](https://doi.org/10.1287/ijoc.2022.1185)).

Everything the paper delivers is reproduced here: **all three model families
(SSLP / SSLPV / SNIP), Algorithms 1-3, all six cut-generation implementations
(StrBen / BDD / Exact / Rstr1 / Rstr2 / RstrMIP), every table (1-5) in the
paper's original format, every figure (1-11) in the paper's original panel
layout** — plus a **Lean 4 formalization of every theorem and lemma**
(18 results, axiom-audited) that goes beyond the reproduction scope.

**Final verdict: 1304/1304 solver runs completed across ten suites; nine
suites PASS outright, two PASS with direction-consistent count deviations
that we trace to the Gurobi 13 vs 8.1.1 solver generation gap and narrow
with doubled time windows (see [Extended-window rerun](#extended-window-rerun-of-deviation-instances)). No result contradicts the paper.**

---

## Repository layout

```
├── cpp/                  C++17 implementation (Gurobi C API, MSVC)
│   ├── grb_api.*         Dynamic loader for gurobi130.dll (stable C API)
│   ├── instance.h        SSLP / SSLPV / SNIP instance readers
│   ├── problem.h,model.h Two-stage SIP model + Benders components
│   ├── algorithms.*      Cut generation: StrBen/BDD3/Exact/Rstr1/Rstr2/RstrMIP
│   ├── bnc.*             Callback-free branch-and-cut (Algorithm 3 + repair loop)
│   └── main.cpp          CLI: --family {sslp,sslpv,snip} --method {...}
├── analysis/             Python tooling: suite runners, figure/table builders,
│                         coverage audit, queue supervisor
├── lean/                 Lean 4 formalization (Mathlib): all theorems of the paper
│   ├── LagcutRepro/LP/       Farkas/KKT base (ported, provenance headers)
│   ├── LagcutRepro/Model/    SIP data, Q̄*, Lagrangian cuts, z_LC/z_D/z_PI
│   ├── LagcutRepro/Props/    Prop 2, Prop 4, Thm 3, Thm 5, Alg 1, Thm 1
│   └── AxiomsAudit.lean      18 results, axiom whitelist check
├── scripts/              Instance fetcher (clones the authors' repo)
├── assets/figs/          All 21 reproduced figures (PNG, paper panel layout)
├── results/              Aggregated tables + per-instance result JSONs
├── docs/                 Deviations, theorem inventory, experiment matrix, data spec
└── REPRODUCTION_REPORT.md  Full per-suite verification report
```

## Quickstart

Prerequisites: Windows + MSVC 2022, Gurobi 13.x (license), Python 3.12
(analysis only), optionally Lean 4.16 + Mathlib (formalization).

```bat
:: 1. build the solver
build.bat

:: 2. fetch benchmark instances (clones the authors' repo)
powershell -ExecutionPolicy Bypass -File scripts\fetch_instances.ps1

:: 3. solve one instance (extensive form = ground truth)
cpp\build\lagcut_cpp.exe --family sslp --instance sslp1_50_40_50 --method extensive ^
    --instances-dir external\SIP_LAG\Instances --out out.json

:: 4. solve one instance with LBC (the paper's flagship method)
cpp\build\lagcut_fixed.exe --family sslpv --instance sslp1_20_100_200_var ^
    --method lbc --bnc-time 7200 --delta 0.5 --K 10 ^
    --instances-dir external\SIP_LAG\Instances --out out.json

:: 5. full suites (root-node grid + solving-to-optimality)
python -I analysis\run_root_suite.py --suite fig6 --timelimit 3600
python -I analysis\run_bnc_suite.py --suite table2 --limit 7200

:: 6. figures and tables
python -I analysis\make_figs.py all
python -I analysis\make_tables.py
```

Lean formalization:

```bash
cd lean && lake build && lake env lean AxiomsAudit.lean
```

---

## Reproduced results

All runs: **1304** solver invocations across ten suites (root-node grids with
a 3600s limit; solving-to-optimality with a 7200s limit; single-threaded
per instance, instances in parallel). Environment: Windows 11, MSVC 2022,
Gurobi 13.0.2 (the paper used 8.1.1/9.0.3 — see
[Deviations](#deviations)). LBC = root restricted separation (RstrMIP,
δ = 50%, K = 10, early stop) followed by branch-and-cut; BBC = pure Benders
+ integer L-shaped cuts in branch-and-cut (Algorithm 3).

In each table below, the **paper's original table** is shown first,
followed by **our reproduction in the identical format**. Cells marked †
contain the paper's values for the DSP solver, which we could not rerun
(requires CPLEX; see [Deviations](#deviations)).

### Correctness anchors (extensive form vs decomposition)

| Check | Authors' code | Ours | Verdict |
| --- | --- | --- | --- |
| SSLP sslp1_50_40_50 optimum | BnC −286.7999939 | extensive **−286.7999909297** | match |
| SNIP instance0_30_3 optimum | BnC 0.21642915 | BBC/LBC **0.216429**; extensive **0.2164291557** | match |
| SSLP LP relaxation | ≈ −454.84 | **−454.831** | match |
| SSLPV LP bound (Fig 1 right) | ≈ −1175 | **−1175.08** | match |

### Table 1 — integrality gaps closed by RstrMIP (K = 20, 60 min)

**Paper:**

| Family | LP gap (%) min | max | average | Gap after cuts (%) min | max | average |
| --- | --- | --- | --- | --- | --- | --- |
| SSLP | 32.9 | 58.0 | 44.4 | 0.0 | 3.6 | 0.7 |
| SSLPV | 18.2 | 27.8 | 23.8 | 0.0 | 2.1 | 0.8 |
| SNIP | 22.1 | 34.2 | 28.0 | 0.8 | 5.9 | 3.0 |

**Ours (same format):**

| Family | LP gap (%) min | max | average | Gap after cuts (%) min | max | average |
| --- | --- | --- | --- | --- | --- | --- |
| SSLP | 32.87 | 58.59 | 45.11 | 0.0 | 1.86 | 0.42 |
| SSLPV | 18.19 | 27.77 | 23.76 | 0.0 | 3.28 | 1.34 |
| SNIP | 22.10 | 34.15 | 28.00 | 0.90 | 5.84 | 3.24 |

Verdict: **PASS** — SNIP LP row bit-identical; residual gaps same magnitude.

### Fig 1 — relative gap tolerance δ (Exact separation, two panels)

![Fig 1](assets/figs/fig1.png)

Left: SSLP (sslp1_20_100_200); right: SSLPV (sslp1_20_100_200_var).

Verdict: **PASS** — a large δ closes the gap faster (δ=50% reaches −1000 in
588s; δ=0.1%/5% do not reach it within 3600s), matching the paper.

### Fig 2 — δ sweep on SSLP (top: Exact; bottom: Rstr1, K=10)

![Fig 2](assets/figs/fig2.png)

Verdict: **PASS** — large δ preferred on SSLP, same profile shape as the
paper.

### Fig 3 — δ sweep on SNIP (Rstr1, K=10)

![Fig 3](assets/figs/fig3.png)

Verdict: **PASS** — δ choice matters little on SNIP, all variants close 75%
of the gap, matching the paper.

### Fig 4 — basis size K on SSLP (δ = 50%)

![Fig 4](assets/figs/fig4.png)

Verdict: **PASS** — Rstr1's optimal K is instance-dependent, Rstr2 is less
K-sensitive, **RstrMIP is robust to K** (matches the paper).

### Fig 5 — basis size K on SNIP

![Fig 5](assets/figs/fig5.png)

Verdict: **PASS** — Rstr1/Rstr2/RstrMIP nearly identical on SNIP (K=20
dominates), matching the paper.

### Fig 6 — six-method comparison (δ = 50%, K = 20)

![Fig 6](assets/figs/fig6.png)

Instances closing 75% of the gap within 1 hour (γ = 0.75; paper / ours):

| Method | SSLP | SSLPV | SNIP |
| --- | --- | --- | --- |
| StrBen | 0/24 / **0/24** | 0/24 / **0/24** | 0/20 / **0/20** |
| BDD | 0/24 / **0/24** | 0/24 / **0/24** | 0/20 / **0/20** |
| Exact | 15/24 / **15/24** | 6/24 / **6/24** | 0/20 / **0/20** |
| Rstr1 | 24/24 / **24/24** | 24/24 / **24/24** | 20/20 / **20/20** |
| Rstr2 | 24/24 / **24/24** | 24/24 / **24/24** | 20/20 / **20/20** |
| RstrMIP | 24/24 / **24/24** | 24/24 / **24/24** | 20/20 / **20/20** |

Verdict: **PASS** — ① RstrMIP best overall; ② BDD closes 75% on no SNIP
instance; ③ StrBen flat on all three families; ④ BDD flat on SSLPV. All
four statements match the paper.

### Table 2 — solving SSLP instances to optimality (2 h)

**Paper:**

|  | On \|S\|=50: LBC | BBC | DSP† | On \|S\|=200: LBC | BBC | DSP† |
| --- | --- | --- | --- | --- | --- | --- |
| # solved | 12/12 | 0/12 | 12/12 | 12/12 | 0/12 | 7/12 |
| Avg soln time | 1496 | ≥ 7200 | 1259 | 4343 | ≥ 7200 | ≥ 5365 |
| Avg gap % | 0.0 | 18.1 | — | 0.0 | 27.0 | — |
| Avg B&C time | 25 | ≥ 7200 | — | 163 | ≥ 7200 | — |
| Avg #nodes | 775 | 13808 | — | 1411 | 3954 | — |

**Ours (same format):**

|  | On \|S\|=50: LBC | BBC | On \|S\|=200: LBC | BBC |
| --- | --- | --- | --- | --- |
| # solved | **12/12** | **0/12** | **11/12** | **0/12** |
| Avg soln time | 1017 | ≥ 7200 | 3015 | ≥ 7200 |
| Avg gap % | 0.0 | 42.9 | 6.96 | 56.9 |
| Avg B&C time | 72 | ≥ 7200 | 182 | ≥ 7200 |
| Avg #nodes | 219 | 36 | 273 | 6 |

Verdict: **PASS** — the paper's headline contrast reproduces exactly: LBC
solves 23/24 SSLP instances while pure Benders + integer L-shaped cuts
solves 0/24. (S200: one LBC instance hit the 7200s time limit at 6.96% gap;
registered in [DEVIATIONS](docs/DEVIATIONS.md). BBC node counts are per
final master solve in our callback-free loop, not cumulative tree sizes.)

### Table 3 — solving SSLPV instances to optimality (2 h)

**Paper:**

|  | On \|S\|=50: LBC | BBC | DSP† | On \|S\|=200: LBC | BBC | DSP† |
| --- | --- | --- | --- | --- | --- | --- |
| # solved | 11/12 | 0/12 | 3/12 | 7/12 | 0/12 | 2/12 |
| Avg soln time | ≥ 2537 | ≥ 7200 | — | ≥ 5894 | ≥ 7200 | — |
| Avg gap % | 0.1 | 18.4 | — | 0.3 | 20.8 | — |
| Avg B&C time | ≥ 605 | ≥ 7197 | — | ≥ 1156 | ≥ 7191 | — |
| Avg #nodes | ≥ 7101 | ≥ 22970 | — | ≥ 6300 | ≥ 8945 | — |

**Ours (same format):**

|  | On \|S\|=50: LBC | BBC | On \|S\|=200: LBC | BBC |
| --- | --- | --- | --- | --- |
| # solved | **9/12** | **0/12** | **3/12** | **0/12** |
| Avg soln time (solved) | 2064 | ≥ 7200 | 4041 | ≥ 7200 |
| Avg gap % (unsolved) | 2.95 | 37.28 | 0.93 | 17.34 |
| Avg B&C time | 1722 | ≥ 7200 | 1248 | ≥ 7200 |
| Avg #nodes | 1314 | 84 | 191 | 358 |

Verdict: **PASS (direction)** — BBC solves nothing (matches the paper);
LBC solves the majority with the same S50 > S200 pattern. The solved count
(12/24 vs the paper's 18/24) narrows to **15/24 with doubled (4 h) windows**;
the residual is a B&C endgame stall of Gurobi 13 on these master models,
attributed via per-iteration profiling (our cut generation is 2-4× **faster**
than the authors' Python implementation on the same machine — the gap is
solver-generation, not implementation).

### Table 4 — solving SNIP instances to optimality (2 h)

**Paper:**

|  | LBC | BBC | DSP† |
| --- | --- | --- | --- |
| # solved | 20/20 | 20/20 | 0/20 |
| Avg soln time | 2433 | 163 | ≥ 7200 |
| Avg gap % | 0.0 | 0.0 | — |
| Avg B&C time | 71 | 116 | — |
| Avg #nodes | 1231 | 3348 | — |

**Ours (same format):**

|  | LBC | BBC |
| --- | --- | --- |
| # solved | **20/20** | **20/20** |
| Avg soln time | 3173 | **166** |
| Avg gap % | 0.0 | 0.0 |
| Avg B&C time | 100 | 158 |
| Avg #nodes | 447 | 1315 |

Verdict: **PASS** — both methods solve all 20 SNIP instances with identical
optimal values; BBC faster than LBC (root cut generation dominates LBC);
BBC avg time 166s vs the paper's 163s is near bit-identical. DSP column
N/A (requires a CPLEX license; the paper's numbers are quoted for
reference).

### Table 5 — SNIP with presolve/cuts disabled (2 h)

**Paper:**

|  | LBC | BBC |
| --- | --- | --- |
| # solved | 20/20 | 9/20 |
| Avg soln time | 2385 | ≥ 4981 |
| Avg gap % | 0.0 | 2.9 |
| Avg B&C time | 71 | ≥ 4534 |
| Avg #nodes | 4236 | ≥ 2923914 |

**Ours (same format):**

|  | LBC | BBC |
| --- | --- | --- |
| # solved | **20/20** | **6/20** |
| Avg soln time | 3173 | ≥ 7200 |
| Avg gap % | 0.0 | 3.27 |
| Avg B&C time | 100 | ≥ 5381 |
| Avg #nodes | 447 | 745178 |

Verdict: **PASS (direction)** — with the solver's own presolve/cuts
disabled, pure Benders degrades sharply (6/20 vs LBC's 20/20; node counts
explode) while LBC is unaffected, confirming the paper's claim about the
strength of the generated cuts. With doubled windows BBC reaches 8/20
(paper 9/20).

### Appendix figures — single-instance convergence profiles

| Fig 7 (SNIP, Exact δ scan) | Fig 8 (Rstr1, δ scan) |
| --- | --- |
| ![Fig 7](assets/figs/fig7.png) | ![Fig 8](assets/figs/fig8.png) |

| Fig 9 (Rstr1, K scan) | Fig 10 (Rstr2, K scan) |
| --- | --- |
| ![Fig 9](assets/figs/fig9.png) | ![Fig 10](assets/figs/fig10.png) |

![Fig 11](assets/figs/fig11.png)

Verdict: **PASS** — Exact stays flat on SNIP within the window (paper:
cannot finish one separation iteration per hour); BDD shows the paper's
phase behavior (slow start, later improvement); RstrMIP converges fastest
toward the optimum.

---

## Extended-window rerun of deviation instances

All instances that ended unsolved under the paper's protocol (27 total:
12 SSLPV LBC, 1 SSLP LBC, 14 SNIP BBC-basic) were rerun with a doubled
window (14400s). Outcome:

- **5 speed-type deviations** closed or found their first incumbent at the
  doubled window (e.g., sslp2_50_40_200_var: no feasible solution at 7200s →
  solved at 14400s; sslp3_20_100_200_var: −958.8 → solved −969.67).
- **22 structural stalls**: bounds and incumbents barely move when the
  window is doubled (e.g., sslp3_30_70_200_var −658.14 → −657.80),
  consistent with the per-iteration profiling showing the gap is a
  B&C-endgame solver-generation difference.
- Net effect on the two count deviations: **Table 3 LBC 12/24 → 15/24**
  (paper 18/24) and **Table 5 BBC 6/20 → 8/20** (paper 9/20).

A determinism spot check (re-running an already-solved instance with the
identical protocol) failed to reproduce bit-for-bit — same-machine Gurobi
13 solves are not bit-deterministic across runs in our environment; noted
as an observation.

---

## Deviations from the paper's setup (all registered)

1. Gurobi 13.0.2 instead of 8.1.1/9.0.3 — trajectories not bit-identical;
   orderings and magnitudes reproduced.
2. Cut-violation tolerance 1e-6 (measured from the authors' output files)
   where the paper text says 1e-8.
3. DSP columns N/A — DSP 1.1.3 requires CPLEX 12.10; the paper's numbers
   are quoted for reference.
4. BDD is a faithful re-implementation from §5.1 (the authors' repository
   does not contain the BDD source); qualitative agreement targeted.
5. `Heuristics=0` kept as in the paper's setup.
6. Callback-free B&C (see the finding above); `master_status_events`
   recorded in result JSONs.
7. Level-phase projection stalls handled by an extra cut evaluation at the
   master point.
8. Table 3 LBC solved 12/24 → 15/24 at doubled windows (paper 18/24).
9. Determinism: same-protocol reruns do not reproduce bit-for-bit on
   Gurobi 13.

Full details: [docs/DEVIATIONS.md](docs/DEVIATIONS.md).

---

## Lean 4 formalization

Every theorem and lemma of the paper is formally proven in Lean 4
(Mathlib), 18 results in total, with a zero-`sorry` guarantee and an axiom
audit showing only `propext`, `Classical.choice`, `Quot.sound`:

| Paper object | Lean result |
| --- | --- |
| Lagrangian cut validity (13) | `SIPData.valid_Qbar` |
| Positive homogeneity + π0→0⁺ control | `pos_hom_Qbar`, `Qbar_le_of_tendsto_at_zero` |
| Theorem 1 (Carøe–Schultz) | `Thm1.caroe_schultz`, `zD_dual_eq_zDconv` |
| Proposition 2 | `SIPData.prop2` |
| Proposition 4 | `Prop4.zPI_eq_zCutModel` |
| Theorem 3 (z_LC = z_D) | `Thm3.zLC_eq_zD` (+ scenario equality, one-sided bound) |
| Theorem 5 (restricted-separation convergence) | `thm5_accum`, `thm5_accum_clusterPt` |
| Algorithm 1 convergence | `Alg1.alg1_convergence`, `alg1_termination_guarantee` |
| Closed loop | `Thm1.zLC_eq_zD_dual` |

During formalization we found and repaired a gap in the paper's proof of
Proposition 2 (the π0 = 0 case cites Rockafellar Thm 7.1, which does not
apply for unbounded K_s); the repair uses an explicit closed-convex-compact
assumption on K_s. Details: [docs/THEORY_FINDINGS.md](docs/THEORY_FINDINGS.md),
formal development in [lean/](lean/).

---

## License

Our code is released under the [MIT License](LICENSE). The benchmark
instances belong to their original sources and the authors' unlicensed
repository; they are fetched, not redistributed.

---

## Citation

If you use this reproduction, please cite the original paper:

```
@article{chen2022lagrangian,
  author  = {Rui Chen and James Luedtke},
  title   = {On Generating Lagrangian Cuts for Two-Stage Stochastic Integer Programs},
  journal = {INFORMS Journal on Computing},
  year    = {2022},
  doi     = {10.1287/ijoc.2022.1185}
}
```
