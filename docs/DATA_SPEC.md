# 实例数据规格

**实例来源（2026-12-02 更新）：全部直接使用作者官方仓库 SIP_LAG 的实例文件
（`scratch/SIP_LAG/Instances/`），逐位沿用，不再自行生成。**

## SSLP/SSLPV 文件格式（作者私有 txt，共 8 行，实测勘误版）

1. `[m, n, |S|]`（站点数 m = 第一阶段变量数、客户数 n、场景数）
2. c 向量 `[v1, ..., vm]`（逗号分隔）
3. q 矩阵 `[行1; 行2; ...; 行n]`（行内空格分隔，n×m）
4. q0 向量（长度 m，全部 1000）
5. d 矩阵（同 q 矩阵格式，n×m；实例中 d 与 q 数值相同）
6. 容量 u（单标量，如 sslp1_50_40_50 的 736.11；注意：此行不是最优值）
7. h 矩阵（n×S，0/1）
8. p 向量（长度 S，全部 1/S）

数值精度：作者以 numpy float32 读入第 2-5、7、8 行，第 6 行 u 为 double；
C++ 读取器按同样精度模拟。文件无内嵌最优值；"真实最优值"以作者
`Results in the paper/<name>_BnC.txt` 的 ObjVal（作者全部解到最优）为基准，
并与我们 extensive form 求得的最优值双向核对（如 sslp1_50_40_50：双方一致
≈ −286.8）。SSLPV 实例复用同名 SSLP 文件，ρ=0.5 配对变换在读取端派生
（c 拆为 (1−ρ)c 与 ρc 两段，变量数翻倍为 2m，约束 x^+_j ≤ x_j）。

## SNIP 文件格式

- `nonint_instanceN.txt`：普通弧表 `i j r`（制表符分隔），每行一条；
- `int_instanceN.txt`：可拦截弧表 `i j r q`，每行一条；作者按 snipNo 重算
  q（1:原值 2:0.5r 3:0.1r 4:0；论文全部用 snipNo=3）；
- `Scenarios.txt`：`u^s v^s p^s`（共 456 场景）；
- `psi_reformat.txt`：S×n 矩阵（每行 783 个节点数值，与去重节点集合对应）。
- 弧文件行尾为 `\r\r\n`，作者 readlines 会产生空行隔行，其读取器取偶数
  下标行；等价语义为"跳过空行读全部数据行"，C++ 读取器按后者实现。
- 预算 b ∈ {30,50,70,90}，实例名 `instanceN_b_3`，共 4×5=20 个。

这是作者私有格式，无第三方库可解析，允许编写简单的自有读取代码（不属于
成熟文件格式）。

C++ 端可直接读取 SIP_LAG 原格式（推荐，免去转换层）；如需自有 JSON
中间格式（`data/<family>/<name>.json`），由转换脚本一次性生成并存档。

## 论文数据规则（存档备查，与官方实例核对用）

SSLP：(m,n) ∈ {(20,100),(30,70),(40,50),(50,40)}，|S| ∈ {50,200}，
k ∈ {1,2,3}，共 24；p_s=1/|S|；c_j~U{40..80}；d_ij=q_ij~U{0..25}；
q0_j=1000；u=ΣΣd/m；h_i^s~Bernoulli(1/2)。SSLPV：ρ=0.5 配对变换
（u^b/u^n、c^b/c^n 拆分，x+ ∈ [0,1] 且 ≤ x_j，y 连续）。

extensive form：见论文附录（SSLP 分配+短缺模型；SNIP 网络拦截
max-reliability path 内层）。

## 通用约束

全部实例满足论文假设：{x : Ax ≤ b} 整值且 relatively complete recourse
⇒ 不需要 feasibility cuts；只加 π0 ≥ 1e-6 的 Lagrangian cuts。
