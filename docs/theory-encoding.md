# Lean 形式化编码方案（theory-encoding）

产线：lagcut-repro Lean 4（目录 `lean/`，库名 `LagcutRepro`，命名空间 `LagcutRepro`）。
本文档记录论文（Chen & Luedtke 2022, IJOC）理论部分的形式化编码决定，
由 Lean 产线确定并对全部证明一致使用。

## 1. 总体选择

在 THEOREM_INVENTORY 给出的两个候选（Y 有限极点集编码 / 一般多面体编码）
中选择**一般多面体编码**，外加一个**有界性假设**。要点：

- `K_s` 直接编码为 `ℝⁿ × ℝᵐ` 中的 H-表示多面体（两族 Fin 索引的线性不等式），
  见 `LagcutRepro.Model.Data` 的 `SIPData`/`K`。
- 不引入独立的 `X`、`Y` 对象：论文中的 `x ∈ X`、`y ∈ Y`、`Ax ≥ b`、
  `T x + W y ≥ h` 全部折进 `K_s` 的两族行约束里。第一族对应 `Ax ≥ b`
  （只含 x 分量），第二族对应 `T x + W y ≥ h`。
- 论文的 `conv(K^s)` 在本编码下就是 `K_s` 本身（`K_s` 按定义是凸的），
  因而不需要"凸包是多面体"这类重型定理。
- `K_s` 的**有界性**（`Bornology.IsBounded (K D)`）作为显式假设贯穿全文。

## 2. 为什么必须有界（对论文的偏离说明）

论文 Prop 2 的 π0 = 0 情形引用 Rockafellar Thm 7.1 断言 `Q̄*_s` 下半连续。
我们构造过反例（`K_s = ℝⁿ₊ × ℝᵐ₊`，`q` 取负方向）：存在无界方向
`d ∈ rec(K_s)` 使 `q ⬝ d_y < 0` 且 `π ⬝ d_x = 0` 时
`Q̄*_s(π, π0) = −∞ (π0 > 0)` 而 `Q̄*_s(π, 0) = 0`，此时式 (13) 在
`(π, 0)` 处不可由 (10) 推出，Prop 2 的纯陈述**不成立**。修复需要方向条件
（如 `∀ d ∈ rec(K_s), q ⬝ d_y ≥ 0`）。取**有界性**这一更强的单一假设，
因为一个假设同时解决三件事，且每件的证明都退化为初等紧性论证：

1. Prop 2 的 `Q̄*_s` 下半连续（`Qbar_le_of_tendsto_at_zero`，序列 + 紧子列）；
2. Theorem 3 中 `U_s` 的闭性（投影沿紧集，同一路线）；
3. Theorem 5 所需的 `Q̄*_s` Lipschitz（|Q̄*(c) − Q̄*(c')| ≤ diam(K_s)·‖c − c'‖，
   直接估计，无需逐段线性结构）。

实践上 SIP 的 `K^s` 由变量界封顶，该假设不损害应用价值。

## 3. 基本对象与记号（LagcutRepro.Model.*）

| Lean 对象 | 论文对象 | 说明 |
| --- | --- | --- |
| `dotV u v` | `u ⬝ v` | 普通点积（`Fin n → ℝ` 上的 ∑ 乘积，非内积空间实例） |
| `SIPData n m aR cR` | 场景数据 | `A b T W h q` 六个字段 |
| `K D` | `K_s`（= conv(K^s)） | `{z | (∀ r, A r ⬝ z.1 ≥ b r) ∧ (∀ r, T r ⬝ z.1 + W r ⬝ z.2 ≥ h r)}` |
| `Qsec D x` | `Q_s(x)` | 切片上 `q ⬝ y` 的下确界（EReal；切片空时 `⊤`） |
| `Qbar D π π0` | 式 (12) `Q̄*_s` | `sInf ((fun z => ↑(π ⬝ z.1 + π0 q ⬝ z.2)) '' K D)` |
| `E D` | 式 (5) `E_s` | `{p | Q_s(p.1) ≤ ↑p.2}` |
| `Pcut D PiSet` | `P_s(Π_s)` | `{p | ∀ q ∈ PiSet, Q̄*_s(q) ≤ ↑(q ⬝ p)}` |

## 4. 扩展实数

值函数取值 `EReal = WithBot (WithTop ℝ)`：不可行 → `⊤`，无下界 → `⊥`。
依赖的辅助引理全部收在 `LagcutRepro.Model.ERealExtra`：

- 三分律 `eq_bot_or_coe_or_eq_top`；
- 正实数左乘的（弱/严格）单调与单射；
- `iInf_mul_coe_pos`：下确界与正系数乘法交换（正齐次性）；
- `iInf_add_coe`：下确界与实数平移交换（支配不等式）；
- `sInf_image_mul_coe_pos`：集合像版本（pos_hom 用）；
- `sInf_image_shift_scale_le`：平移加正缩放的下确界控制（valid_Qbar 用）。

注意：本环境词法上 4 字节 UTF-8 字符（如 `𝓝`）不可用，nhds 一律写 `nhds`；
`★` 不是合法 identifier 字符，`z★` 写作 `zStar`。

## 5. 关键引理与假设清单

- `valid_Qbar`（式 (13)）：无条件（仅需 `E_s` 成员与 `π0 ≥ 0`）。
- `pos_hom_Qbar`：无条件。
- `Qbar_le_of_tendsto_at_zero`（Prop 2 的 π0 = 0 步）：假设
  `K D` 非空 + 有界 + `t k → 0`（t k > 0）+ `h k → L` + 支配序列。
- Theorem 3（`U_s = P_s(ℝⁿ × ℝ₊)` 与 `z_LC = z_D`）：假设 `K D` 非空 + 有界。
  `U_s := {p | ∃ y, (p.1, y) ∈ K_s ∧ q ⬝ y ≤ p.2}`，闭凸由紧性；
  分离用 `geometric_hahn_banach_point_closed`。
  `z_D` 卷积化定义为 `min{c ⬝ x + Σ p_s θ_s : (x, θ_s) ∈ U_s ∀s}`（与
  `min{c ⬝ x + Σ p_s q_s ⬝ y_s : (x, y_s) ∈ K_s ∀s}` 由 `zDconv_eq_zDconvK` 等价）；
  单边 `z(ℓ) ≤ z_LC` 由 `zLambda_le_zLC` 直接证出。
- Theorem 1（Carøe–Schultz 1999，`LagcutRepro.Thm1.caroe_schultz`）：
  在各场景概率 `p s > 0`、`∑ p s = 1` 且各 `K_s` 非空有界下，自包含证出
  `zD_dual = zDconvK`（其中 `zD_dual := sup{z(ℓ) : ∑ p s • ℓ s = 0}`），
  进而联立 Theorem 3 得 `zLC_eq_zD_dual : zLC = zD_dual`。强对偶方向构造
  非预期性约束 `x_s - x = d_s` 的扰动上图 `pertEpi ⊆ (ι → (Fin n → ℝ)) × ℝ`，
  由紧性得 `pertEpi` 闭凸，再用 `geometric_hahn_banach_point_closed` 分离
  `(0, α) ∉ pertEpi`（同时涵盖原问题不可行情形）。
- Proposition 4：假设每个场景 `Q̄*_s(c, 1)` 为实数（子问题有有限最优）。
- Theorem 5：假设 `Π_s` 紧（论文已有）、`K_s` 有界、割支配序列
  （后加入的割被后续主问题解满足）与 δ 相对容差。
- Algorithm 1（`LagcutRepro.Alg1.alg1_convergence`）：与一般多面体编码一致，
  显式传入 `K_s` 的有限极点集 `V : Finset ((Fin n → ℝ) × (Fin m → ℝ))`
  （满足 `V ⊆ K_s` 且每次 `Q̄*_s` 评估的最优解取自 `V`）；切割平面模型
  `QhatR D S hS w := S.inf' hS (fun z => w.1 ⬝ z.1 + w.2 q ⬝ z.2)` 单调非增，
  鸽巢引理在至多 `V.card` 步内命中 `z k ∈ S k`（`UB k = LB k`），满足终止判据并在
  (17) 存在正违反割时给出 `LB k ∈ ((1 - δ) UB k, UB k]` 及 Theorem 5 所需的
  `δ`-相对容差分离不等式。

## 6. 未编码 / 放弃的部分

- Y 的整数性：由 `K_s` 为一般多面体吸收（论文 Thm 1 的 conv(K^s) 在
  混合整数下仍是多面体 = Meyer 定理，外部结果，通过直接编码 K_s 为
  多面体绕开）。
- LP 强对偶：本产线的三处核心（lsc、U_s 闭、Lipschitz）均不需要；
  移植的 Farkas/KKT 三文件保留作为底座备件。
