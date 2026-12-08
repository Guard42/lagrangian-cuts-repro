# lagcut-repro

复现论文：Rui Chen, James Luedtke (2022/IJOC), *On Generating Lagrangian Cuts
for Two-Stage Stochastic Integer Programs*（arXiv:2106.04023v2）。

作者官方开源仓库（已克隆到 `scratch/SIP_LAG`，只读参考，不改动）：
https://github.com/rchen234/SIP_LAG —— 含论文全部实例（SSLP/SSLPV/SNIP，
SSLP 文件内嵌真实最优值）、论文原始运行输出 1648 份（`Results in the paper/`）
与参考实现（Python 3.6 + Gurobi 8.1.1/9.0.3）。复现协议以它为基线：
实例逐位沿用、C++ 重写实现与其输出对拍。

两个产线并行：

| 产线 | 目录 | 交付物 |
| --- | --- | --- |
| Lean 4 形式化 | `lean/` | 论文全部自有定理/引理的机器证明（Prop 2、Thm 3、Prop 4、Thm 5 + 支撑引理），公理审计干净 |
| C++ 计算 | `cpp/` + `data/` + `results/` | 全部模型/算法/实验的复现（6 种割实现、根节点套件、§5.3 求解到最优套件） |

求解速度敏感的代码全部用 C++（MSVC + Gurobi C API 动态加载）撰写；
画图与报告生成允许用 Python 脚本（非速度敏感）。

- 论文 PDF：`F:\5-Projects\ProjectsPaper\learning-based contextual DRO\references\Chen和Luedtke - 2022 - On generating lagrangian cuts for two-stage stochastic integer programs.pdf`
- 计划与验收清单：`docs/REPRODUCTION_PLAN.md`
- 形式化目标清单：`docs/THEOREM_INVENTORY.md`
- 实验矩阵：`docs/EXPERIMENT_MATRIX.md`
- 实例数据规格：`docs/DATA_SPEC.md`
- 偏差登记：`docs/DEVIATIONS.md`
- 产线进度：`docs/progress-lean.md`、`docs/progress-cpp.md`
- 本仓库工作规则：`AGENTS.md`
