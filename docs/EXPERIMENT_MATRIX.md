# 实验矩阵（C++ 产线）

每个论文产物 → 我们的配置 → 输出产物 → 判定标准。

## 实例集（全部来自作者官方仓库 SIP_LAG，逐位沿用）

| 族 | 数量 | 来源 | 说明 |
| --- | --- | --- | --- |
| SSLP | 24 | `SIP_LAG/Instances/sslp/` | 文件内嵌真实最优值，直接断言 |
| SSLPV | 同源 | `SIP_LAG/Instances/sslp/`（`_var` 后缀） | 混合二元第一阶段 + 连续 recourse |
| SNIP | 20 | `SIP_LAG/Instances/SNIP/`（int_instance0-4 × 预算 b） | 网络拦截，456 OD 场景 |

对拍基准：`SIP_LAG/Results in the paper/`（1648 份作者原始输出，
命名如 `instance0_30_3_IterLag_0.5_0.1.txt`、`*_BendersBnC.txt`、
`*_BnC.txt`）——每个配置先跑作者代码（Python+Gurobi，M0 基线复跑），
再跑我们的 C++ 实现，双向对拍（作者代码 vs 论文表格、C++ vs 作者代码）。

## 基线复跑（M0）

作者代码 Python 3.6.5 语法在 Python 3.12 下可能有不兼容处（gurobipy 老接口、
print 语法等），允许最小修补使其在 Gurobi 13.0.2 下运行（补丁记录在
DEVIATIONS.md），目的：取得本机环境下的作者实现基线数字。

## 根节点套件（每方法每实例 1 小时上限；LBC 用 5 轮 <1% 早停规则）

| 论文产物 | 配置 | 输出 | 判定 |
| --- | --- | --- | --- |
| Fig 1 | Exact，δ∈{0.1%,5%,50%,100%}，sslp1_20_100_200 与 _var | bounds-over-time 曲线 | 大 δ 在 SSLP/SSLPV 更快 |
| Fig 2 | SSLP×24，Exact 与 Rstr1(K=10)，δ 扫描，γ∈{0.75,0.95} | gap-closed profile | 曲线形状与论文一致（大 δ 占优） |
| Fig 3 | SNIP×20，Rstr1(K=10)，δ 扫描 | gap-closed profile | 小 δ 略优 |
| Fig 4 | SSLP×24，Rstr1/Rstr2（K∈{5,10,20}）与 RstrMIP（K∈{3,5,10,20}），δ=50% | gap-closed profile | Rstr1 最优 K 依实例、RstrMIP 稳健 |
| Fig 5 | SNIP×20，同上 | gap-closed profile | Rstr1/Rstr2/MIP 近似相同 |
| Fig 6 | 三族 × 24/24/20 实例，六方法（δ=50%，K=20） | gap-closed profile ×6 | RstrMIP 总体最优；BDD 在 SNIP 闭不了 75% |
| Fig 7-11 | 附录单实例收敛曲线 | 曲线 | 定性一致 |
| Table 1 | RstrMIP(K=20) 60 分钟后整性间隙（min/max/avg）× 三族 | 表格 | LP gap 平均 44.4/23.8/28.0 → 0.7/0.8/3.0 量级 |

## §5.3 求解到最优套件（2 小时上限；Gurobi heuristics 关闭以复现论文规避 8.1.1 callback bug 的设置，偏差登记）

| 论文产物 | 配置 | 判定 |
| --- | --- | --- |
| Table 2 | SSLP×24，LBC(RstrMIP,δ=50%,K=10) / BBC / DSP，|S|=50 与 200 分列 | LBC 24/24、BBC 0/24 方向；DSP 视可得性 |
| Table 3 | SSLPV×24，同上 | LBC 大比例解决、BBC 0/24 |
| Table 4 | SNIP×20，同上 | LBC 与 BBC 均 20/20、BBC 更快、DSP 0/20 |
| Table 5 | SNIP×20，presolve/cuts 关闭，LBC vs BBC | LBC 20/20 vs BBC 9/20 方向，节点数差距巨大 |

## 输出格式

`results/raw/<family>/<instance>_<method>_<params>.json`：目标值、界随时间
采样曲线（用于 gap-closed profile）、割计数、节点数、时间分解（割生成 vs
B&C）、状态。`results/figs/`：论文同名图。汇总分析脚本 `analysis/`（Python，
非速度敏感）。

## 偏差登记入口

任何与论文设置的偏离（seed、Gurobi 版本、DSP 缺席、SNIP 实例来源、
heuristics 设置）写入 docs/DEVIATIONS.md，格式：对象 | 偏离 | 原因 | 影响。
