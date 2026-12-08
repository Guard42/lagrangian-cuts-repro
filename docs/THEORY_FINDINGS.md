# 论文理论发现（Lean 形式化过程产出）

格式：编号 | 论文对象 | 发现 | 处理 | 状态

- TF-01 | Proposition 2 证明中 π0 = 0 的情形（引 Rockafellar Thm 7.1） |
  论文用下半连续性从 π0 > 0 推 π0 = 0，但 K_s 无界时 Q̄*_s 可取 −∞：
  反例 K_s = ℝⁿ₊ × ℝᵐ₊、q 含负分量时 Q̄*(π, π0 > 0) = −∞ 而
  Q̄*(π, 0) = 0，式 (13) 在 π0 = 0 处不成立。论文正文未假设 K_s 有界
  （仅在 Lagrangian dual 一节说 "assume K_s nonempty"）。 |
  Lean 编码引入 K_s 闭凸紧（有界）假设，同时闭合 lsc、U_s 闭性、
  Theorem 5 的 Lipschitz 三处论证；实数计算实验不受影响（实例全部
  有界盒约束）。 | 已在 lean/Model/Data.lean 落地为显式假设（2026-12-02）
