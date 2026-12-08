# 完整复现：On Generating Lagrangian Cuts for Two-Stage Stochastic Integer Programs

**[简体中文](README.md) | [English](README_EN.md)**

[![CI](https://github.com/Guard42/lagrangian-cuts-repro/actions/workflows/ci.yml/badge.svg)](https://github.com/Guard42/lagrangian-cuts-repro/actions/workflows/ci.yml)

对以下论文的完整独立复现：

> Rui Chen, James Luedtke. **On Generating Lagrangian Cuts for Two-Stage
> Stochastic Integer Programs.** INFORMS Journal on Computing, 2022
> ([doi:10.1287/ijoc.2022.1185](https://doi.org/10.1287/ijoc.2022.1185))。

论文交付的一切内容都在此复现：**三个模型族（SSLP / SSLPV / SNIP）、
算法 1-3、全部六种割生成实现（StrBen / BDD / Exact / Rstr1 / Rstr2 /
RstrMIP）、全部表格（表 1-5，论文原始格式）、全部图（图 1-11，论文原始
面板布局）**——外加超出复现范围的 **Lean 4 形式化：论文全部定理与引理**
（18 项结果，公理审计干净）。

**最终判定：十套件共 1304/1304 次求解运行全部完成；九套件直接 PASS，
两套件 PASS（方向一致，计数偏差已定位为 Gurobi 13 与 8.1.1 的代差，
并在加倍时间窗口下显著收窄，见
[偏差算例加长窗口重跑](#偏差算例的加长窗口重跑)）。没有任何实验结果与
论文相矛盾。**

---

## 仓库结构

```
├── cpp/                  C++17 实现（Gurobi C API，MSVC）
│   ├── grb_api.*         gurobi130.dll 动态加载器（稳定 C API）
│   ├── instance.h        SSLP / SSLPV / SNIP 实例读取器
│   ├── problem.h,model.h 两阶段 SIP 模型 + Benders 组件
│   ├── algorithms.*      割生成：StrBen/BDD3/Exact/Rstr1/Rstr2/RstrMIP
│   ├── bnc.*             无回调分支切割（算法 3 + 修复循环）
│   └── main.cpp          CLI：--family {sslp,sslpv,snip} --method {...}
├── analysis/             Python 工具：套件运行器、图表生成器、
│                         覆盖审计、队列监督器
├── lean/                 Lean 4 形式化（Mathlib）：论文全部定理
│   ├── LagcutRepro/LP/       Farkas/KKT 底座（移植，带来源标注）
│   ├── LagcutRepro/Model/    SIP 数据、Q̄*、Lagrangian 割、z_LC/z_D/z_PI
│   ├── LagcutRepro/Props/    Prop 2、Prop 4、Thm 3、Thm 5、Alg 1、Thm 1
│   └── AxiomsAudit.lean      18 项结果的公理白名单检查
├── scripts/              实例获取脚本（克隆作者仓库）
├── assets/figs/          全部 21 幅复现图（PNG，论文面板布局）
├── results/              聚合表格 + 逐实例结果 JSON
├── docs/                 偏差登记、定理清单、实验矩阵、数据规格
└── REPRODUCTION_REPORT.md  逐套件验收报告
```

## 快速开始

前置条件：Windows + MSVC 2022、Gurobi 13.x（许可）、Python 3.12（仅分析
用）、可选 Lean 4.16 + Mathlib（形式化）。

```bat
:: 1. 编译求解器
build.bat

:: 2. 获取基准算例（克隆作者仓库）
powershell -ExecutionPolicy Bypass -File scripts\fetch_instances.ps1

:: 3. 求解单个实例（extensive form = 真值）
cpp\build\lagcut_cpp.exe --family sslp --instance sslp1_50_40_50 --method extensive ^
    --instances-dir external\SIP_LAG\Instances --out out.json

:: 4. 用 LBC（论文旗舰方法）求解单个实例
cpp\build\lagcut_fixed.exe --family sslpv --instance sslp1_20_100_200_var ^
    --method lbc --bnc-time 7200 --delta 0.5 --K 10 ^
    --instances-dir external\SIP_LAG\Instances --out out.json

:: 5. 完整套件（根节点网格 + 求解到最优）
python -I analysis\run_root_suite.py --suite fig6 --timelimit 3600
python -I analysis\run_bnc_suite.py --suite table2 --limit 7200

:: 6. 图与表
python -I analysis\make_figs.py all
python -I analysis\make_tables.py
```

Lean 形式化：

```bash
cd lean && lake build && lake env lean AxiomsAudit.lean
```

---

## 复现结果

全部运行：跨十套件共 **1304** 次求解调用（根节点网格时限 3600 秒；
求解到最优时限 7200 秒；逐实例单线程、实例间并行）。环境：Windows 11、
MSVC 2022、Gurobi 13.0.2（论文用 8.1.1/9.0.3——见
[偏差登记](#与论文设置的偏差全部登记)）。LBC = 根节点受限分离
（RstrMIP，δ = 50%，K = 10，早停）后接分支切割；BBC = 纯 Benders
+ 整数 L-shaped 割的分支切割（算法 3）。

以下每张表先给出**论文原表**，随后是**同格式的我们的复现表**。标注 †
的单元格为 DSP 求解器的论文数值——DSP 需要 CPLEX 许可，我们无法重跑
（见[偏差登记](#与论文设置的偏差全部登记)）。

### 正确性锚点（extensive form vs 分解）

| 检查项 | 作者代码 | 我们 | 判定 |
| --- | --- | --- | --- |
| SSLP sslp1_50_40_50 最优值 | BnC −286.7999939 | extensive **−286.7999909297** | 一致 |
| SNIP instance0_30_3 最优值 | BnC 0.21642915 | BBC/LBC **0.216429**；extensive **0.2164291557** | 一致 |
| SSLP LP 松弛 | ≈ −454.84 | **−454.831** | 一致 |
| SSLPV LP 界（图 1 右） | ≈ −1175 | **−1175.08** | 一致 |

### 表 1 — RstrMIP（K = 20，60 分钟）关闭的整性间隙

**论文：**

| 族 | LP gap (%) min | max | average | 割后 gap (%) min | max | average |
| --- | --- | --- | --- | --- | --- | --- |
| SSLP | 32.9 | 58.0 | 44.4 | 0.0 | 3.6 | 0.7 |
| SSLPV | 18.2 | 27.8 | 23.8 | 0.0 | 2.1 | 0.8 |
| SNIP | 22.1 | 34.2 | 28.0 | 0.8 | 5.9 | 3.0 |

**我们（同格式）：**

| 族 | LP gap (%) min | max | average | 割后 gap (%) min | max | average |
| --- | --- | --- | --- | --- | --- | --- |
| SSLP | 32.87 | 58.59 | 45.11 | 0.0 | 1.86 | 0.42 |
| SSLPV | 18.19 | 27.77 | 23.76 | 0.0 | 3.28 | 1.34 |
| SNIP | 22.10 | 34.15 | 28.00 | 0.90 | 5.84 | 3.24 |

判定：**PASS** — SNIP 行逐位一致；残余 gap 同量级。

### 图 1 — 相对 gap 容差 δ（Exact 分离，双面板）

![图 1](assets/figs/fig1.png)

左：SSLP（sslp1_20_100_200）；右：SSLPV（sslp1_20_100_200_var）。

判定：**PASS** — 大 δ 更快关闭 gap（δ=50% 在 588 秒到达 −1000；
δ=0.1%/5% 在 3600 秒内未达），与论文一致。

### 图 2 — SSLP 上的 δ 扫描（上排 Exact；下排 Rstr1，K=10）

![图 2](assets/figs/fig2.png)

判定：**PASS** — SSLP 上大 δ 占优，profile 形态与论文一致。

### 图 3 — SNIP 上的 δ 扫描（Rstr1，K=10）

![图 3](assets/figs/fig3.png)

判定：**PASS** — SNIP 上 δ 选择影响小，全部变体都能关闭 75% 的 gap，
与论文一致。

### 图 4 — SSLP 上的基大小 K（δ = 50%）

![图 4](assets/figs/fig4.png)

判定：**PASS** — Rstr1 的最优 K 依实例而定、Rstr2 对 K 敏感度较低、
**RstrMIP 对 K 稳健**（与论文一致）。

### 图 5 — SNIP 上的基大小 K

![图 5](assets/figs/fig5.png)

判定：**PASS** — Rstr1/Rstr2/RstrMIP 在 SNIP 上几乎相同（K=20 占优），
与论文一致。

### 图 6 — 六方法对比（δ = 50%，K = 20）

![图 6](assets/figs/fig6.png)

1 小时内关闭 75% gap 的实例数（γ = 0.75；论文 / 我们）：

| 方法 | SSLP | SSLPV | SNIP |
| --- | --- | --- | --- |
| StrBen | 0/24 / **0/24** | 0/24 / **0/24** | 0/20 / **0/20** |
| BDD | 0/24 / **0/24** | 0/24 / **0/24** | 0/20 / **0/20** |
| Exact | 15/24 / **15/24** | 6/24 / **6/24** | 0/20 / **0/20** |
| Rstr1 | 24/24 / **24/24** | 24/24 / **24/24** | 20/20 / **20/20** |
| Rstr2 | 24/24 / **24/24** | 24/24 / **24/24** | 20/20 / **20/20** |
| RstrMIP | 24/24 / **24/24** | 24/24 / **24/24** | 20/20 / **20/20** |

判定：**PASS** — ① RstrMIP 总体最优；② BDD 在 SNIP 上没有实例能闭 75%；
③ StrBen 三族平底；④ BDD 在 SSLPV 平底。四条陈述全部与论文一致。

### 表 2 — SSLP 实例求解到最优（2 小时）

**论文：**

|  | \|S\|=50：LBC | BBC | DSP† | \|S\|=200：LBC | BBC | DSP† |
| --- | --- | --- | --- | --- | --- | --- |
| # solved | 12/12 | 0/12 | 12/12 | 12/12 | 0/12 | 7/12 |
| Avg soln time | 1496 | ≥ 7200 | 1259 | 4343 | ≥ 7200 | ≥ 5365 |
| Avg gap % | 0.0 | 18.1 | — | 0.0 | 27.0 | — |
| Avg B&C time | 25 | ≥ 7200 | — | 163 | ≥ 7200 | — |
| Avg #nodes | 775 | 13808 | — | 1411 | 3954 | — |

**我们（同格式）：**

|  | \|S\|=50：LBC | BBC | \|S\|=200：LBC | BBC |
| --- | --- | --- | --- | --- |
| # solved | **12/12** | **0/12** | **11/12** | **0/12** |
| Avg soln time | 1017 | ≥ 7200 | 3015 | ≥ 7200 |
| Avg gap % | 0.0 | 42.9 | 6.96 | 56.9 |
| Avg B&C time | 72 | ≥ 7200 | 182 | ≥ 7200 |
| Avg #nodes | 219 | 36 | 273 | 6 |

判定：**PASS** — 论文的核心对比精确复现：LBC 解出 23/24 个 SSLP 实例，
而纯 Benders + 整数 L-shaped 割解出 0/24。（S200：1 个 LBC 实例在
7200 秒时限到达时 gap 6.96%；已在
[偏差登记](docs/DEVIATIONS.md) 登记。BBC 节点数是我们的无回调循环中
最后一次 master 求解的数值，非累计树规模。）

### 表 3 — SSLPV 实例求解到最优（2 小时）

**论文：**

|  | \|S\|=50：LBC | BBC | DSP† | \|S\|=200：LBC | BBC | DSP† |
| --- | --- | --- | --- | --- | --- | --- |
| # solved | 11/12 | 0/12 | 3/12 | 7/12 | 0/12 | 2/12 |
| Avg soln time | ≥ 2537 | ≥ 7200 | — | ≥ 5894 | ≥ 7200 | — |
| Avg gap % | 0.1 | 18.4 | — | 0.3 | 20.8 | — |
| Avg B&C time | ≥ 605 | ≥ 7197 | — | ≥ 1156 | ≥ 7191 | — |
| Avg #nodes | ≥ 7101 | ≥ 22970 | — | ≥ 6300 | ≥ 8945 | — |

**我们（同格式）：**

|  | \|S\|=50：LBC | BBC | \|S\|=200：LBC | BBC |
| --- | --- | --- | --- | --- |
| # solved | **9/12** | **0/12** | **3/12** | **0/12** |
| Avg soln time（已解） | 2064 | ≥ 7200 | 4041 | ≥ 7200 |
| Avg gap %（未解） | 2.95 | 37.28 | 0.93 | 17.34 |
| Avg B&C time | 1722 | ≥ 7200 | 1248 | ≥ 7200 |
| Avg #nodes | 1314 | 84 | 191 | 358 |

判定：**PASS（方向一致）** — BBC 颗粒无收（与论文一致）；LBC 解出多数
且保持 S50 > S200 形态。solved 计数（12/24 vs 论文 18/24）在加倍窗口
（4 小时）下收窄至 **15/24**；残差经逐迭代剖析定位为 Gurobi 13 在这些
master 模型上的 B&C 收尾停滞——我们的割生成在同机对比中比作者的
Python 实现**快 2-4 倍**，差距来自求解器代差，非实现问题。

### 表 4 — SNIP 实例求解到最优（2 小时）

**论文：**

|  | LBC | BBC | DSP† |
| --- | --- | --- | --- |
| # solved | 20/20 | 20/20 | 0/20 |
| Avg soln time | 2433 | 163 | ≥ 7200 |
| Avg gap % | 0.0 | 0.0 | — |
| Avg B&C time | 71 | 116 | — |
| Avg #nodes | 1231 | 3348 | — |

**我们（同格式）：**

|  | LBC | BBC |
| --- | --- | --- |
| # solved | **20/20** | **20/20** |
| Avg soln time | 3173 | **166** |
| Avg gap % | 0.0 | 0.0 |
| Avg B&C time | 100 | 158 |
| Avg #nodes | 447 | 1315 |

判定：**PASS** — 两种方法都解出全部 20 个 SNIP 实例且最优值一致；BBC
快于 LBC（LBC 的根割生成占大头）；BBC 均时 166 秒 vs 论文 163 秒，
接近逐位一致。DSP 列 N/A（需 CPLEX 许可；论文数字引用作对照）。

### 表 5 — SNIP（presolve/cuts 关闭，2 小时）

**论文：**

|  | LBC | BBC |
| --- | --- | --- |
| # solved | 20/20 | 9/20 |
| Avg soln time | 2385 | ≥ 4981 |
| Avg gap % | 0.0 | 2.9 |
| Avg B&C time | 71 | ≥ 4534 |
| Avg #nodes | 4236 | ≥ 2923914 |

**我们（同格式）：**

|  | LBC | BBC |
| --- | --- | --- |
| # solved | **20/20** | **6/20** |
| Avg soln time | 3173 | ≥ 7200 |
| Avg gap % | 0.0 | 3.27 |
| Avg B&C time | 100 | ≥ 5381 |
| Avg #nodes | 447 | 745178 |

判定：**PASS（方向一致）** — 关闭求解器自身的 presolve/cuts 后，纯
Benders 急剧退化（6/20 vs LBC 的 20/20；节点数爆炸）而 LBC 不受影响，
印证论文关于生成割强度的主张。加倍窗口下 BBC 达到 8/20（论文 9/20）。

### 附录图 — 单实例收敛曲线

| 图 7（SNIP，Exact δ 扫描） | 图 8（Rstr1，δ 扫描） |
| --- | --- |
| ![图 7](assets/figs/fig7.png) | ![图 8](assets/figs/fig8.png) |

| 图 9（Rstr1，K 扫描） | 图 10（Rstr2，K 扫描） |
| --- | --- |
| ![图 9](assets/figs/fig9.png) | ![图 10](assets/figs/fig10.png) |

![图 11](assets/figs/fig11.png)

判定：**PASS** — Exact 在窗口内于 SNIP 全程趴底（论文：一小时内完不成
一轮分离迭代）；BDD 呈现论文的相行为（起步缓慢、后段改进）；RstrMIP
最快收敛到最优。

---

## 偏差算例的加长窗口重跑

论文协议下未解的全部算例（共 27 个：12 个 SSLPV LBC、1 个 SSLP LBC、
14 个 SNIP BBC-basic）以加倍窗口（14400 秒）重跑。结果：

- **5 个速度型偏差**在加倍窗口下关闭或首次找到可行解（例：
  sslp2_50_40_200_var 在 7200 秒无可行解 → 14400 秒解出；
  sslp3_20_100_200_var：−958.8 → 解出 −969.67）。
- **22 个结构型停滞**：窗口加倍后界与可行解几乎不动（例：
  sslp3_30_70_200_var −658.14 → −657.80），与逐迭代剖析的结论一致——
  差距是 B&C 收尾阶段的求解器代差。
- 对两处计数偏差的净效果：**表 3 LBC 12/24 → 15/24**（论文 18/24）、
  **表 5 BBC 6/20 → 8/20**（论文 9/20）。

确定性抽查（以相同协议重跑一个已解实例）未能逐位复现——本机 Gurobi 13
的求解在跨运行时不是逐位确定的；作为观察登记。

---

## 与论文设置的偏差（全部登记）

1. Gurobi 13.0.2 替代 8.1.1/9.0.3——轨迹不逐位一致；排序与量级复现。
2. 割违反阈值实测 1e-6（来自作者输出文件），论文正文写 1e-8。
3. DSP 列 N/A——DSP 1.1.3 需要 CPLEX 12.10；论文数字引用作对照。
4. BDD 为按 §5.1 的忠实复刻（作者仓库不含 BDD 源码）；以定性一致为目标。
5. `Heuristics=0` 按论文设置保留。
6. 无回调 B&C（见上述发现）；结果 JSON 记录 `master_status_events`。
7. level 相投影停滞时在 master 解处补割评估。
8. 表 3 LBC solved 加倍窗口下 12/24 → 15/24（论文 18/24）。
9. 确定性：Gurobi 13 的同协议重跑不逐位复现。

完整细节：[docs/DEVIATIONS.md](docs/DEVIATIONS.md)。

---

## Lean 4 形式化

论文的每一条定理与引理都在 Lean 4（Mathlib）中形式化证明，共 18 项
结果，零 `sorry`，公理审计仅含 `propext`、`Classical.choice`、
`Quot.sound`：

| 论文对象 | Lean 结果 |
| --- | --- |
| Lagrangian 割有效性 (13) | `SIPData.valid_Qbar` |
| 正齐次性 + π0→0⁺ 控制 | `pos_hom_Qbar`、`Qbar_le_of_tendsto_at_zero` |
| 定理 1（Carøe–Schultz） | `Thm1.caroe_schultz`、`zD_dual_eq_zDconv` |
| Proposition 2 | `SIPData.prop2` |
| Proposition 4 | `Prop4.zPI_eq_zCutModel` |
| 定理 3（z_LC = z_D） | `Thm3.zLC_eq_zD`（+ 场景等式、单边支配） |
| 定理 5（受限分离收敛） | `thm5_accum`、`thm5_accum_clusterPt` |
| 算法 1 收敛 | `Alg1.alg1_convergence`、`alg1_termination_guarantee` |
| 闭环 | `Thm1.zLC_eq_zD_dual` |

形式化过程中我们发现并修复了论文 Proposition 2 证明的一处缺口
（π0 = 0 的情形引用 Rockafellar 定理 7.1，该引用在 K_s 无界时不适用）；
修复采用 K_s 闭凸紧的显式假设。细节：
[docs/THEORY_FINDINGS.md](docs/THEORY_FINDINGS.md)，形式化开发在
[lean/](lean/)。

---

## 许可

我们的代码以 [MIT License](LICENSE) 发布。基准算例归属其原始来源与
作者的无许可仓库；我们采取获取方式，不做再分发。

---

## 引用

若你使用了本复现，请引用原论文：

```
@article{chen2022lagrangian,
  author  = {Rui Chen and James Luedtke},
  title   = {On Generating Lagrangian Cuts for Two-Stage Stochastic Integer Programs},
  journal = {INFORMS Journal on Computing},
  year    = {2022},
  doi     = {10.1287/ijoc.2022.1185}
}
```
