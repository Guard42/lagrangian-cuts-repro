# SIP_LAG 作者代码本机运行补丁记录

目的（D0）：作者官方代码（Python 3.6.5 + Gurobi 8.1.1/9.0.3）在本机
Python 3.12.8 + gurobipy/numpy（Gurobi 13.0.2）下复跑，取得作者实现基线数字。

## 结论

**算法代码零改动。** `master.py`、`sslpMaster.py`、`sslpvMaster.py`、
`snipMaster.py`、`runTest.py` 在 Python 3.12.8 + numpy 2.3.2 + gurobipy 13.0.2
下直接运行通过，无语法或 API 不兼容。

- 原仓库保持只读：`scratch/SIP_LAG/`（未改动任何文件）。
- 运行副本：`scratch/SIP_LAG_patched/`，五个 .py 文件与原仓库逐字节一致
  （`cp` 复制后未编辑）。
- 实例数据以目录联接（junction）`SIP_LAG_patched/Instances ->
  ../SIP_LAG/Instances` 共享，未复制数据。
- 结果目录 `SIP_LAG_patched/Results/` 由驱动脚本创建（作者代码以相对路径
  `Results/...` 写文件，原仓库工作目录只读，故在副本目录运行）。

## 新增文件（非算法代码）

- `scratch/SIP_LAG_patched/smoke_m0.py`：M0 冒烟驱动
  （sslp1_50_40_50 与 sslp1_20_100_200 的 SolveExtensive；sslp1_50_40_50 的
  IterRstrLag，配置 level / K=10 / tol=1e-6 / δ=0.5 / π0=1.0 / mip=True /
  newn=True，600 秒）。

## 冒烟对拍结果（2026-12-02）

作者代码本机运行 vs 论文原始输出
（`Results in the paper/sslp1_50_40_50_IterRstrLag_0.5_10_True_1.0_0.01_True.txt`）：

| 迭代 | 论文 LB（Gurobi 8.1.1） | 本机 LB（Gurobi 13.0.2） | 论文累计秒 | 本机累计秒 |
| --- | --- | --- | --- | --- |
| 1 | −446.606 | −445.125 | 49.7 | 21.8 |
| 2 | −381.297 | −382.736 | 68.9 | 33.1 |
| 3 | −365.208 | −364.618 | 89.7 | 45.2 |
| 4 | −350.065 | −349.616 | 122.6 | 59.0 |
| 5 | −340.318 | −336.770 | 171.2 | 83.7 |
| 7 | −325.745 | −329.774 | 248.1 | 125.1 |

下界轨迹形状与量级一致；差异来源为求解器版本导致的场景 MIP 解池
（SubOpt）不同，属判定协议允许的偏差。本机约为论文速度的 2 倍以上。
