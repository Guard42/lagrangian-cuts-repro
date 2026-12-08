# lagrangian-cuts-repro

**简体中文 | [English](README_EN.md)**

[![CI](https://github.com/Guard42/lagrangian-cuts-repro/actions/workflows/ci.yml/badge.svg)](https://github.com/Guard42/lagrangian-cuts-repro/actions/workflows/ci.yml)

本仓库使用 C++17 独立复现了 Rui Chen 与 James Luedtke 的论文 *On Generating Lagrangian Cuts for Two-Stage Stochastic Integer Programs*（INFORMS Journal on Computing, 2022, [doi:10.1287/ijoc.2022.1185](https://doi.org/10.1287/ijoc.2022.1185)），并给出论文理论结果的 Lean 4 形式化证明。

仓库包含：
- **求解器与实验复现**：使用 C++17 与 Gurobi C API 实现三个问题族（SSLP / SSLPV / SNIP）、算法 1–3 与六种割生成方法（StrBen / BDD / Exact / Rstr1 / Rstr2 / RstrMIP），复现论文的表 1–5 与图 1–11。
- **实验数据与图表**：10 个套件共 1304 次单实例求解的原始 JSON 输出、聚合表格，以及与论文原图并排对照的复现图。
- **Lean 4 形式化**：基于 Mathlib 形式化证明论文的全部定理与引理（共 18 项结果），在 CI 中通过无 `sorry` 检查与公理白名单审计。

与原论文实验设置的主要差异：
- 求解器为 Windows 11 上的 Gurobi 13.0.2（论文使用 Gurobi 8.1.1 / 9.0.3）。
- 论文中用于对比的 DSP 1.1.3 需要 CPLEX 许可，本机无法运行，表格中仅保留论文数值作对照（以 † 标注）。
- 作者公开仓库不含 BDD 源码，本仓库中的 BDD 按论文 §5.1 独立实现。
- Gurobi 13.0.2 上启发式解可能绕过 `MIPSOL` 回调导致剪枝错误，分支切割改为无回调的迭代修复循环（详见[与论文设置的差异](#与论文设置的差异)）。

---

## 目录结构

```
├── cpp/                     C++17 实现（MSVC，动态加载 Gurobi C API）
│   ├── build.bat            MSVC 编译脚本，输出 cpp/build/lagcut_cpp.exe
│   ├── grb_api.*            gurobi130.dll 动态加载封装
│   ├── instance.h           SSLP / SSLPV / SNIP 实例读取器
│   ├── problem.h, model.h   两阶段 SIP 模型与 Benders 组件
│   ├── algorithms.*         StrBen / BDD3 / Exact / Rstr1 / Rstr2 / RstrMIP
│   ├── bnc.*                分支切割（算法 3 与无回调修复循环）
│   └── main.cpp             命令行入口
├── analysis/                Python 脚本：套件运行、图表生成、覆盖审计与队列调度
├── lean/                    Lean 4 + Mathlib 形式化工程
│   ├── LagcutRepro/LP/      Farkas / KKT 基础模块（移植并注明来源）
│   ├── LagcutRepro/Model/   SIP 数据结构、Q̄*、Lagrangian 割与对偶值定义
│   ├── LagcutRepro/Props/   Prop 2、Prop 4、Thm 1、Thm 3、Thm 5、Alg 1
│   └── AxiomsAudit.lean     18 项定理的公理白名单检查
├── scripts/                 基准算例获取脚本（克隆作者仓库）
├── assets/
│   ├── paper_figs/          论文 PDF 裁剪的 11 幅原图（fig1_paper.png – fig11_paper.png）
│   └── figs/                按论文面板布局重绘的 11 幅复现图（fig1.png – fig11.png）
├── results/                 聚合表 JSON（table1.json、tables_53.json）与逐实例 JSON
├── docs/                    差异登记、定理清单、实验矩阵、理论修补记录与数据格式
└── REPRODUCTION_REPORT.md   逐套件验收记录
```

## 快速开始

环境要求：Windows + MSVC 2022 Build Tools、Gurobi 13.x（需有效许可）、Python 3.12（运行分析与绘图脚本）、Lean 4.16 + Mathlib（仅校验形式化证明时需要）。

```bat
:: 1. 在仓库根目录编译 C++ 求解器（生成 cpp\build\lagcut_cpp.exe）
cpp\build.bat

:: 2. 拉取基准算例（克隆作者官方仓库 SIP_LAG）
powershell -ExecutionPolicy Bypass -File scripts\fetch_instances.ps1

:: 3. 求解单个实例（extensive form 作为真值校验）
cpp\build\lagcut_cpp.exe --family sslp --instance sslp1_50_40_50 --method extensive ^
    --instances-dir external\SIP_LAG\Instances --out out.json

:: 4. 使用 LBC 求解单个 SSLPV 实例
cpp\build\lagcut_cpp.exe --family sslpv --instance sslp1_20_100_200_var ^
    --method lbc --bnc-time 7200 --delta 0.5 --K 10 ^
    --instances-dir external\SIP_LAG\Instances --out out.json

:: 5. 运行根节点套件或分支切割套件
python -I analysis\run_root_suite.py --suite fig6 --timelimit 3600
python -I analysis\run_bnc_suite.py --suite table2 --limit 7200

:: 6. 由原始 JSON 重新生成全部图与表
python -I analysis\make_figs.py all
python -I analysis\make_tables.py
```

校验 Lean 4 证明与公理白名单：

```bash
cd lean && lake build && lake env lean AxiomsAudit.lean
```

---

## 实验结果对照

实验设置与论文一致：根节点割生成时限 3600 秒，分支切割求解最优解时限 7200 秒，单个实例单线程运行，实例之间并行。10 个套件共 1304 次运行全部完成。

符号与术语：
- **LBC**：根节点使用受限分离（RstrMIP，δ = 50%，K = 10，启用早停）生成 Lagrangian 割，随后进入分支切割。
- **BBC**：仅使用 Benders 割与整数 L-shaped 割的分支切割（算法 3）。
- 表格中标注 † 的 DSP 数值引自原论文。

### 正确性核对（extensive form 与分解法）

| 核对项 | 作者输出 | 本仓库结果 |
| --- | --- | --- |
| SSLP `sslp1_50_40_50` 最优值 | BnC −286.7999939 | extensive −286.7999909297 |
| SNIP `instance0_30_3` 最优值 | BnC 0.21642915 | BBC / LBC 0.216429；extensive 0.2164291557 |
| SSLP `sslp1_50_40_50` LP 松弛 | ≈ −454.84 | −454.831 |
| SSLPV `sslp1_20_100_200_var` LP 界 | ≈ −1175 | −1175.08 |

### 表 1 — RstrMIP（K = 20，60 分钟）关闭的整性间隙

**论文原表：**

| 族 | LP gap (%) min | max | average | 割后 gap (%) min | max | average |
| --- | --- | --- | --- | --- | --- | --- |
| SSLP | 32.9 | 58.0 | 44.4 | 0.0 | 3.6 | 0.7 |
| SSLPV | 18.2 | 27.8 | 23.8 | 0.0 | 2.1 | 0.8 |
| SNIP | 22.1 | 34.2 | 28.0 | 0.8 | 5.9 | 3.0 |

**本仓库复现（来自 `results/table1.json`）：**

| 族 | LP gap (%) min | max | average | 割后 gap (%) min | max | average |
| --- | --- | --- | --- | --- | --- | --- |
| SSLP | 32.87 | 58.59 | 45.11 | 0.00 | 1.86 | 0.42 |
| SSLPV | 18.19 | 27.77 | 23.76 | 0.00 | 3.28 | 1.34 |
| SNIP | 22.10 | 34.15 | 28.00 | 0.90 | 5.84 | 3.24 |

三个问题族的初始 LP 间隙与加割后残余间隙均与原表同量级，其中 SNIP 的 LP 间隙与原表逐位一致。

### 图 1 — 相对容差 δ（Exact 分离，单实例下界曲线）

| 论文原图 | 我们的复现 |
| :---: | :---: |
| ![论文图 1](assets/paper_figs/fig1_paper.png) | ![复现图 1](assets/figs/fig1.png) |

左图：`sslp1_20_100_200`（SSLP）；右图：`sslp1_20_100_200_var`（SSLPV）。较大的 δ 在相同时间内下界提升更快：`sslp1_20_100_200` 上，δ = 50% 与 100% 分别在 588 秒和 669 秒达到 −1000；δ = 0.1% 与 5% 在 3600 秒内均未达到 −1000，趋势与论文一致。

### 图 2 — SSLP 上的 δ 扫描（上排：Exact；下排：Rstr1，K = 10）

| 论文原图 | 我们的复现 |
| :---: | :---: |
| ![论文图 2](assets/paper_figs/fig2_paper.png) | ![复现图 2](assets/figs/fig2.png) |

SSLP 上 δ = 50% 与 100% 在 γ = 0.75 和 γ = 0.95 处均领先较小的 δ；Rstr1（K = 10）关闭间隙的速度快于 Exact。使用 Gurobi 13 时，Exact 与 Rstr1 在 γ = 0.95 处的 60 分钟达标比例低于论文曲线，但不同 δ 的相对排序与论文一致。

### 图 3 — SNIP 上的 δ 扫描（Rstr1，K = 10）

| 论文原图 | 我们的复现 |
| :---: | :---: |
| ![论文图 3](assets/paper_figs/fig3_paper.png) | ![复现图 3](assets/figs/fig3.png) |

SNIP 上四种 δ 的曲线在 γ = 0.75 处紧密重合（60 分钟达标 11/20–13/20，论文为 16/20–19/20），与论文中“SNIP 对 δ 取值不敏感”的现象一致；γ = 0.95 处本机 60 分钟内均为 0/20（论文为 5/20–9/20）。

### 图 4 — SSLP 上的基大小 K（δ = 50%）

| 论文原图 | 我们的复现 |
| :---: | :---: |
| ![论文图 4](assets/paper_figs/fig4_paper.png) | ![复现图 4](assets/figs/fig4.png) |

上排为 Rstr1 / Rstr2，下排为 RstrMIP。Rstr1 对 K 敏感（K = 5 在 γ = 0.95 处进展明显更慢），Rstr2 随 K 增大单调改善，RstrMIP 在 K ∈ {5, 10, 20} 上表现接近且在 γ = 0.75 处均很快达到 100%，与论文结论一致。

### 图 5 — SNIP 上的基大小 K（δ = 50%）

| 论文原图 | 我们的复现 |
| :---: | :---: |
| ![论文图 5](assets/paper_figs/fig5_paper.png) | ![复现图 5](assets/figs/fig5.png) |

上排为 Rstr1 / Rstr2，下排为 RstrMIP。SNIP 上 Rstr1 与 Rstr2 曲线走势接近，K = 20 领先于 K = 5 与 K = 10；RstrMIP 在 γ = 0.75 处所有 K 均达到 20/20，在 γ = 0.95 处本机 60 分钟内达标比例低于论文原图。

### 图 6 — 六种割生成方法对比（δ = 50%，K = 20）

| 论文原图 | 我们的复现 |
| :---: | :---: |
| ![论文图 6](assets/paper_figs/fig6_paper.png) | ![复现图 6](assets/figs/fig6.png) |

从上到下依次为 SSLP（24 个实例）、SSLPV（24 个实例）、SNIP（20 个实例），左列 γ = 0.75，右列 γ = 0.95。下表列出原始 JSON 中 60 分钟截止时的达标实例数（γ = 0.75 / γ = 0.95）：

| 方法 | SSLP (N=24) | SSLPV (N=24) | SNIP (N=20) |
| --- | --- | --- | --- |
| StrBen | 0/24 / 0/24 | 0/24 / 0/24 | 0/20 / 0/20 |
| BDD | 0/24 / 0/24 | 0/24 / 0/24 | 0/20 / 0/20 |
| Exact | 15/24 / 5/24 | 6/24 / 0/24 | 0/20 / 0/20 |
| Rstr1 | 24/24 / 20/24 | 21/24\* / 5/24 | 20/20 / 1/20 |
| Rstr2 | 24/24 / 21/24 | 24/24 / 8/24 | 20/20 / 1/20 |
| RstrMIP | 24/24 / 24/24 | 24/24 / 13/24 | 20/20 / 1/20 |

\* SSLPV 上 Rstr1 有 3 个实例在 3600s 截止时的最后输出时间戳为 3600.20s–3600.23s，图上 `t ≤ 60.0 min` 处计为 21/24，计入这些最终记录则为 24/24。

方法排序与论文一致：RstrMIP 总体最快，其次为 Rstr2 与 Rstr1；StrBen 在三个问题族上均无实例关闭 75% 间隙；Exact 在 SNIP 上一小时内也无实例关闭 75% 间隙。两处数值差异：一是按 §5.1 独立实现的 BDD 在 SSLP/SSLPV 上慢于论文原图，60 分钟内未达到 75%；二是 SNIP 的 γ = 0.95 面板中本机达标数低于论文原图。

### 表 2 — SSLP 实例求解到最优（时限 2 小时）

**论文原表：**

| 指标 | \|S\|=50 LBC | BBC | DSP† | \|S\|=200 LBC | BBC | DSP† |
| --- | --- | --- | --- | --- | --- | --- |
| # solved | 12/12 | 0/12 | 12/12 | 12/12 | 0/12 | 7/12 |
| Avg soln time | 1496 | ≥ 7200 | 1259 | 4343 | ≥ 7200 | ≥ 5365 |
| Avg gap % | 0.0 | 18.1 | — | 0.0 | 27.0 | — |
| Avg B&C time | 25 | ≥ 7200 | — | 163 | ≥ 7200 | — |
| Avg #nodes | 775 | 13808 | — | 1411 | 3954 | — |

**本仓库复现（来自 `results/tables_53.json`；时间与节点数为已解实例均值，gap 为未解实例均值）：**

| 指标 | \|S\|=50 LBC | BBC | \|S\|=200 LBC | BBC |
| --- | --- | --- | --- | --- |
| # solved | 12/12 | 0/12 | 11/12 | 0/12 |
| Avg soln time | 1017 | ≥ 7200 | 3015 | ≥ 7200 |
| Avg gap % | 0.0 | 42.9 | 6.96 | 56.9 |
| Avg B&C time | 72 | ≥ 7200 | 182 | ≥ 7200 |
| Avg #nodes | 219 | — | 296 | — |

LBC 解出 23/24 个实例（|S|=200 组有 1 个实例在 7200 秒时残余 gap 为 6.96%），BBC 未解出任何实例（0/24）。

### 表 3 — SSLPV 实例求解到最优（时限 2 小时）

**论文原表：**

| 指标 | \|S\|=50 LBC | BBC | DSP† | \|S\|=200 LBC | BBC | DSP† |
| --- | --- | --- | --- | --- | --- | --- |
| # solved | 11/12 | 0/12 | 3/12 | 7/12 | 0/12 | 2/12 |
| Avg soln time | ≥ 2537 | ≥ 7200 | — | ≥ 5894 | ≥ 7200 | — |
| Avg gap % | 0.1 | 18.4 | — | 0.3 | 20.8 | — |
| Avg B&C time | ≥ 605 | ≥ 7197 | — | ≥ 1156 | ≥ 7191 | — |
| Avg #nodes | ≥ 7101 | ≥ 22970 | — | ≥ 6300 | ≥ 8945 | — |

**本仓库复现（来自 `results/tables_53.json`；时间与节点数为已解实例均值，gap 为未解实例均值）：**

| 指标 | \|S\|=50 LBC | BBC | \|S\|=200 LBC | BBC |
| --- | --- | --- | --- | --- |
| # solved | 9/12 | 0/12 | 3/12 | 0/12 |
| Avg soln time | 2064 | ≥ 7200 | 4041 | ≥ 7200 |
| Avg gap % | 2.95 | 37.28 | 0.93 | 17.34 |
| Avg B&C time | 497 | ≥ 7200 | 431 | ≥ 7200 |
| Avg #nodes | 1359 | — | 374 | — |

BBC 在两组上均未解出实例（0/24），LBC 在 |S|=50 组解出的实例多于 |S|=200 组。总已解实例数低于论文（12/24 vs 18/24）；同机逐轮对比显示，本仓库 C++ 实现的根节点割生成每轮耗时为作者 Python 代码的 0.27–0.48 倍，同一时刻下界领先 10–61，差距集中在根节点之后的 B&C 收尾阶段（Gurobi 13 与 8.1.1 的求解器版本差异）。另外，作者仓库附带的原始输出在 |S|=200 组仅能证实 5/12 个实例已解。将时间窗口加倍至 4 小时后，LBC 已解实例数升至 15/24。

### 表 4 — SNIP 实例求解到最优（时限 2 小时）

**论文原表：**

| 指标 | LBC | BBC | DSP† |
| --- | --- | --- | --- |
| # solved | 20/20 | 20/20 | 0/20 |
| Avg soln time | 2433 | 163 | ≥ 7200 |
| Avg gap % | 0.0 | 0.0 | — |
| Avg B&C time | 71 | 116 | — |
| Avg #nodes | 1231 | 3348 | — |

**本仓库复现（来自 `results/tables_53.json`）：**

| 指标 | LBC | BBC |
| --- | --- | --- |
| # solved | 20/20 | 20/20 |
| Avg soln time | 3173 | 166 |
| Avg gap % | 0.0 | 0.0 |
| Avg B&C time | 100 | 158 |
| Avg #nodes | 447 | 1315 |

两种方法均解出全部 20 个 SNIP 实例且最优值一致；BBC 平均求解时间 166 秒，与论文的 163 秒接近。

### 表 5 — SNIP 关闭求解器 presolve 与 cuts（时限 2 小时）

**论文原表：**

| 指标 | LBC | BBC |
| --- | --- | --- |
| # solved | 20/20 | 9/20 |
| Avg soln time | 2385 | ≥ 4981 |
| Avg gap % | 0.0 | 2.9 |
| Avg B&C time | 71 | ≥ 4534 |
| Avg #nodes | 4236 | ≥ 2923914 |

**本仓库复现（来自 `results/tables_53.json`；BBC 时间与节点数为已解 6 个实例的均值，gap 为未解 14 个实例的均值）：**

| 指标 | LBC | BBC |
| --- | --- | --- |
| # solved | 20/20 | 6/20 |
| Avg soln time | 2091 | 1152 |
| Avg gap % | 0.0 | 3.27 |
| Avg B&C time | 149 | 1148 |
| Avg #nodes | 1171 | 234043 |

关闭 Gurobi 自身预处理与割平面后，BBC 已解实例数降至 6/20（将时间窗口加倍至 4 小时后升至 8/20），节点数大幅上升，LBC 仍解出 20/20，趋势与论文一致。

### 附录图 7–11 — 单实例收敛曲线

每幅三面板图对应三个代表实例：左上为 `sslp1_20_100_200`（SSLP），右上为 `sslp1_20_100_200_var`（SSLPV），下方居中为 `instance0_50_3`（SNIP）。由于 SSLPV 套件参数网格仅包含 δ = 50%、K = 20 这一组配置，因此图 8–11 的右上子图只绘制该配置（图 11 另含 BDD 曲线）。

#### 图 7 — SNIP（`instance0_50_3`）Exact 的 δ 扫描

| 论文原图 | 我们的复现 |
| :---: | :---: |
| ![论文图 7](assets/paper_figs/fig7_paper.png) | ![复现图 7](assets/figs/fig7.png) |

Exact 在 SNIP 上一小时内下界几乎未超过 LP 松弛值（该套件仅含 δ = 50%），与论文原图一致。

#### 图 8 — Rstr1 的 δ 扫描

| 论文原图 | 我们的复现 |
| :---: | :---: |
| ![论文图 8](assets/paper_figs/fig8_paper.png) | ![复现图 8](assets/figs/fig8.png) |

#### 图 9 — Rstr1 的 K 扫描（δ = 50%）

| 论文原图 | 我们的复现 |
| :---: | :---: |
| ![论文图 9](assets/paper_figs/fig9_paper.png) | ![复现图 9](assets/figs/fig9.png) |

#### 图 10 — Rstr2 的 K 扫描（δ = 50%）

| 论文原图 | 我们的复现 |
| :---: | :---: |
| ![论文图 10](assets/paper_figs/fig10_paper.png) | ![复现图 10](assets/figs/fig10.png) |

#### 图 11 — RstrMIP 的 K 扫描（δ = 50%）与 BDD 对比

| 论文原图 | 我们的复现 |
| :---: | :---: |
| ![论文图 11](assets/paper_figs/fig11_paper.png) | ![复现图 11](assets/figs/fig11.png) |

三个代表实例上 RstrMIP 均快于 BDD；本仓库独立实现的 BDD 在 SSLP/SSLPV 与 SNIP 上的推进速度低于论文原图曲线。

---

## 未解实例的加长窗口重跑

将标准 7200 秒窗口内未解出的 27 个实例（12 个 SSLPV LBC、1 个 SSLP LBC、14 个 SNIP BBC-basic）的时限延长至 14400 秒（4 小时）重新求解：
- **5 个实例收敛或首次求得可行解**：例如 `sslp2_50_40_200_var` 在 7200 秒时无可行解，14400 秒内求得最优解；`sslp3_20_100_200_var` 从 −958.8 推进至最优 −969.67。
- **22 个实例的界值与可行解几乎没有推进**：例如 `sslp3_30_70_200_var` 从 −658.14 变化至 −657.80，对应 Gurobi 13 在主问题 B&C 收尾阶段的停滞。

经 4 小时重跑后，表 3 与表 5 的计数差距随之收窄：表 3 LBC 由 12/24 升至 15/24（论文 18/24），表 5 BBC 由 6/20 升至 8/20（论文 9/20）。另外，对已解实例使用相同参数抽查重跑的结果显示，本机 Gurobi 13 跨次运行的求解轨迹不保证逐位一致。

---

## 与论文设置的差异

1. **求解器版本**：使用 Gurobi 13.0.2（论文使用 8.1.1 / 9.0.3），求解轨迹、耗时与节点数不逐位相同。
2. **割违反容差**：采用 1e-6（作者仓库原始输出文件头记录为 `tol=1e-06`），论文正文写作 1e-8。
3. **DSP 基线**：DSP 1.1.3 依赖 CPLEX 12.10，本机无许可，未重跑。
4. **BDD 实现**：作者仓库不含 BDD 源码，本仓库按论文 §5.1 独立实现。
5. **启发式开关**：按论文设置保留 `Heuristics=0`。
6. **无回调分支切割与 `SUBOPTIMAL(13)` 处理**：Gurobi 13 上启发式解可能不经过 `MIPSOL` 回调直接成为当前最优解，曾导致 SNIP `instance1_50_3` 误报最优解（0.194139，真实最优值 0.175512）；因此分支切割改用无回调迭代修复循环，仅在可行性核验通过后标记 `solved`。对于大型 SSLPV 主问题偶发的 `SUBOPTIMAL(13)`，按现有 incumbent 核验并补充割平面，仅在连续 5 轮界值没有改进后终止，相关记录写入 JSON 的 `master_status_events` 字段。
7. **Benders level 阶段投影停滞**：当投影步长停滞但尚未达到真实 LP 松弛时，在当前主问题解处补做一轮割平面评估，确认所有割平面满足后再退出。
8. **跨运行确定性**：同机同参数的 Gurobi 13 重跑不保证逐位一致。

完整登记见 [docs/DEVIATIONS.md](docs/DEVIATIONS.md)，逐套件细节见 [REPRODUCTION_REPORT.md](REPRODUCTION_REPORT.md)。

---

## Lean 4 形式化

`lean/` 目录基于 Lean 4.16 与 Mathlib 形式化了论文的 18 项定理与引理。每次提交由 CI 执行 `lake build`、源码检查（禁止 `sorry`、`admit`、`native_decide` 和自定义 `axiom`）及 `AxiomsAudit.lean` 审计，允许依赖的公理限定为 `propext`、`Classical.choice` 与 `Quot.sound`。

| 论文内容 | Lean 定理 / 引理 |
| --- | --- |
| Lagrangian 割有效性 (13) | `SIPData.valid_Qbar` |
| 正齐次性与 π0 → 0⁺ 控制 | `pos_hom_Qbar`、`Qbar_le_of_tendsto_at_zero` |
| Theorem 1（Carøe–Schultz 对偶） | `Thm1.caroe_schultz`、`zD_dual_eq_zDconv` |
| Proposition 2 | `SIPData.prop2` |
| Theorem 3（z_LC = z_D） | `Thm3.zLC_eq_zD` |
| Proposition 4 | `Prop4.zPI_eq_zCutModel` |
| Theorem 5（受限分离收敛） | `thm5_accum`、`thm5_accum_clusterPt` |
| Algorithm 1 收敛与终止 | `Alg1.alg1_convergence`、`alg1_termination_guarantee` |
| 对偶等价链 | `Thm1.zLC_eq_zD_dual` |

形式化过程中发现论文 Proposition 2 证明在 π0 = 0 情形引用 Rockafellar Theorem 7.1 时存在缺口（K_s 无界时该引用不成立）；形式化证明补充了 K_s 为闭凸紧集的显式假设以修补该缺口。详细说明见 [docs/THEORY_FINDINGS.md](docs/THEORY_FINDINGS.md)。

---

## 许可

本仓库代码按 [MIT License](LICENSE) 开源。基准算例归属原论文作者仓库及原始数据来源，本仓库通过脚本获取，不再分发。

## 引用

使用本仓库或对照数据时请引用原论文：

```bibtex
@article{chen2022lagrangian,
  author  = {Rui Chen and James Luedtke},
  title   = {On Generating Lagrangian Cuts for Two-Stage Stochastic Integer Programs},
  journal = {INFORMS Journal on Computing},
  year    = {2022},
  doi     = {10.1287/ijoc.2022.1185}
}
```
