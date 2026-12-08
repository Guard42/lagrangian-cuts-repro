# 形式化目标清单（Lean 4）

论文：Chen & Luedtke, *On Generating Lagrangian Cuts for Two-Stage Stochastic
Integer Programs*。只形式化论文自有的定理/引理；论文引用的外部定理
（Theorem 1 = Carøe–Schultz、Proposition 1 = Rockafellar Thm 7.1）标记为
stretch：外部定理若工作量可行则以自包含方式补证，优先级最低。

## 建模决定（编码方案由 Lean 产线最终确定并写入 docs/theory-encoding.md）

- 场景子问题可行域 `K_s ⊆ ℝ^n × ℝ^m`：多面体（有限个线性不等式），
  索引用 `Fin`。为让逐段线性/有限极点论证可处理，允许将 `Y` 编码为有限
  极点集或一般多面体——两种编码二选一并全文一致。
- `Q_s : ℝ^n → ℝ ∪ {+∞}`：第二阶段成本函数，`Q_s(x) = min{(q_s)ᵀy : W_s y ≥ h_s − T_s x, y ∈ Y}`。
- `Q̄*_s(π, π0) = min{πᵀx + π0 Q_s(x) : Ax ≥ b, x ∈ X}`（论文 (12)）。
- `E_s`：Benders 模型的图（论文 (5)）；`P_s(Π_s)`：系数限制在 `Π_s` 的全部
  Lagrangian 割定义的集合（论文 (13) 前的记号）。

## 目标清单

| Lean 全名 | 论文对象 | 陈述要点 | 优先级 | 状态 |
| --- | --- | --- | --- | --- |
| `LagcutRepro.SIPData.valid_Qbar` | 式 (13)（p.5） | 对任意 (π, π0) ∈ ℝⁿ × ℝ₊，πᵀx + π0θ_s ≥ Q̄*_s(π, π0) 对 E_s 有效 | P0 | 已完成 |
| `LagcutRepro.SIPData.pos_hom_Qbar` | Prop 2 证明所用（p.6） | Q̄*_s 正齐次：Q̄*_s(ρπ, ρπ0) = ρ·Q̄*_s(π, π0)，ρ > 0 | P0 | 已完成 |
| `LagcutRepro.SIPData.Qbar_le_of_tendsto_at_zero` | Prop 2 证明所用（引 Rockafellar 7.1，p.6） | K_s 非空有界时 Q̄*_s 在 π0 → 0+ 方向的下半连续控制 | P0 | 已完成 |
| `LagcutRepro.Prop4.zPI_eq_zCutModel` | Proposition 4（p.8） | z_PI = min{cᵀx + Σ p_s θ_s : cᵀx + θ_s ≥ Q̄*_s(c,1) ∀s} | P0 | 已完成 |
| `LagcutRepro.SIPData.prop2` | Proposition 2（p.6） | Π_s 为原点邻域时 P_s(Π*_s) = P̄_s（(10)(11) 全体 ℓ 成立 ⟺ 邻域内 (13) 全部成立） | P0 | 已完成 |
| `LagcutRepro.SIPData.Us_eq_Pcut_pos` | Theorem 3 场景级核心（p.6-7） | K_s 非空有界时 U_s = P_s(ℝⁿ × ℝ₊) | P0 | 已完成 |
| `LagcutRepro.Thm3.zDconv_eq_zDconvK` | Theorem 3 卷积化表述等价（p.7） | 概率非负时 `zDconv` 与直接在 `∏ K_s` 上求下确界的 `zDconvK` 相等 | P0 | 已完成 |
| `LagcutRepro.Thm3.zLC_eq_zD` | Theorem 3（p.6-7） | z_LC = z_D（全部 Lagrangian 割闭包恰为卷积化 Lagrangian 对偶界） | P0 | 已完成 |
| `LagcutRepro.Thm3.zLambda_le_zLC` | Theorem 3 单边支配（p.6-7） | 对任意满足 Σ p_s ℓ_s = 0 的乘子 ℓ，z(ℓ) ≤ z_LC | P0 | 已完成 |
| `LagcutRepro.SIPData.Qbar_toReal_lipschitz` | Theorem 5 证明所用（p.9-10） | K_s 非空有界时 `(Q̄*_s(·)).toReal` 全局 Lipschitz 连续 | P0 | 已完成 |
| `LagcutRepro.SIPData.thm5_accum` | Theorem 5（p.9-10） | 静态紧 Π_s + δ ∈ [0,1) 相对容差分离下，严格单调收敛子列极限点 ∈ P_s(Π_s) | P0 | 已完成 |
| `LagcutRepro.SIPData.thm5_accum_clusterPt` | Theorem 5 拓扑聚点版（p.9-10） | 静态紧 Π_s + δ ∈ [0,1) 相对容差分离下，每个 `MapClusterPt` 聚点 ∈ P_s(Π_s) | P0 | 已完成 |
| `LagcutRepro.Alg1.QhatR_antitone` | Algorithm 1 单调性（p.10-11） | 切割平面模型 `Q̂*_s(S, w)` 随极点子集扩张单调非增 | P1 | 已完成 |
| `LagcutRepro.Alg1.alg1_termination_guarantee` | Algorithm 1 返回割保证（p.10-11） | 终止步在正违反割存在时满足 `LB ∈ ((1-δ)UB, UB]` 及 Theorem 5 的 `δ`-相对容差不等式 | P1 | 已完成 |
| `LagcutRepro.Alg1.alg1_convergence` | Algorithm 1 收敛性（p.10-11） | 有限极点集 `V` 上至多 `V.card` 步命中 `z_k ∈ S_k`（`UB = LB`），满足终止判据并保证返回割违反量界 | P1 | 已完成 |
| `LagcutRepro.Thm1.caroe_schultz` | Theorem 1（Carøe–Schultz 1999，p.4） | `z_D = sup{z(ℓ) : Σ p_s ℓ_s = 0} = min{cᵀx + Σ p_s (q_s)ᵀy_s : (x,y_s) ∈ K_s ∀s}` | P0 | 已完成 |
| `LagcutRepro.Thm1.zD_dual_eq_zDconv` | Theorem 1 与卷积化 `z_D` 等价（p.4, p.7） | `zD_dual S c p = zDconv S c p` | P0 | 已完成 |
| `LagcutRepro.Thm1.zLC_eq_zD_dual` | Theorem 3 + Theorem 1 闭环（p.4, p.6-7） | `z_LC = sup{z(ℓ) : Σ p_s ℓ_s = 0}` | P0 | 已完成 |

## 范围登记：Rockafellar Theorem 7.1 替代关系（TF-01）

- **论文原文陈述（Proposition 1 / Rockafellar Theorem 7.1，p.6）**：论文在 Proposition 2 的 `π0 = 0` 情形引用 Rockafellar Theorem 7.1，直接宣称凹值函数 `Q̄*_s(π, π0)` 下半连续，以推出 `liminf_{π0 → 0+} Q̄*_s(π, π0) ≥ Q̄*_s(π, 0)`。
- **反例与范围差异（见 `docs/THEORY_FINDINGS.md` TF-01）**：当 `K_s` 无界且存在衰退方向 `d = (d_x, d_y) ∈ rec(K_s)` 满足 `π ⬝ d_x = 0`、`q_s ⬝ d_y < 0`（如 `K_s = ℝⁿ₊ × ℝᵐ₊`、`q_s` 含负分量）时，`Q̄*_s(π, π0) = -∞ (π0 > 0)` 而 `Q̄*_s(π, 0) = 0`，此时 `Q̄*_s` 在 `(π, 0)` 处不下半连续，原陈述在无额外方向或有界性条件时不成立。
- **本形式化替代命题（`LagcutRepro.SIPData.Qbar_le_of_tendsto_at_zero`，`lean/LagcutRepro/Model/Recourse.lean`）**：增加显式假设 `K_s` 非空且有界（`hKne`、`hbK`，进而紧），在 `t k > 0`、`t k → 0`、`h k → L` 且 `∀ k, Q̄*_s(π, t k) ≤ ↑(h k)` 下直接自包含证出 `Q̄*_s(π, 0) ≤ ↑L`，并在 `LagcutRepro.SIPData.prop2` 中完成 `π0 = 0` 分支衔接。该有界性假设同时承担 Theorem 3 的 `U_s` 闭性与 Theorem 5 的全局 Lipschitz 估计。

## 证明依赖路线

Prop 4（只需 validity + 求和）→ Prop 2（正齐次 + 缩放 + π0=0 时 lsc）
→ Thm 3（超平面分离：U_s 与 P_s(Rⁿ×R₊) 相等；可复用移植的
`farkas_iff`/`isClosed_finCone` 链）→ Thm 5（Q̄*_s 逐段线性凹 ⇒ Lipschitz +
Π_s 有界 ⇒ 反证）。Farkas/KKT 底座从
`F:\5-Projects\ProjectTrivials\Trivials\ubbc-reproduction\formal\UBBCCertificates\LP\`
移植（farkas_iff、inner_eq_sum_mul、isClosed_finCone），来源头标注。

## 质量门

`lake build` 零 error；`grep` sorry/admit/native_decide 计 0；
`#print axioms` 全部只含 propext / Classical.choice / Quot.sound；
审计文件 `lean/AxiomsAudit.lean`。
