import Mathlib
import LagcutRepro.Model.Recourse

/-!
# Proposition 4: equality of the perfect-information bound with the
single-cut-constrained model

Paper p.8: `z_PI = min{c ⬝ x + Σ p_s θ_s : c ⬝ x + θ_s ≥ Q̄*_s(c, 1) ∀s}`.

Encoding: the scenario set is an arbitrary Fintype `ι` with probabilities
`p : ι → ℝ` that are pointwise nonnegative and sum to one; all scenarios
share dimensions `n m aR cR` (missing row families are padded with zero
rows). `z_PI` is defined as `Σ p_s · Q̄*_s(c,1)` and requires each
scenario's `Q̄*_s(c,1)` to be a real value (a finite subproblem optimum --
which is the setting of the paper's PI bound anyway); the infimum on the
constrained-model side is an EReal, and the equality is stated in EReal.
-/

namespace LagcutRepro.Prop4

open Set
open LagcutRepro.SIPData

noncomputable section

variable {ι n m aR cR : Type*} [Fintype ι]
variable {n : ℕ} {m aR cR : ℕ}

/-- The single-cut-constrained model of Prop 4: the infimum of
`c ⬝ x + Σ p_s θ_s` over `{(x, θ) : c ⬝ x + θ_s ≥ Q̄*_s(c,1) ∀s}`. -/
def zCutModel (S : ι → SIPData n m aR cR) (c : Fin n → ℝ) (p : ι → ℝ) : EReal :=
  sInf ((fun q : (Fin n → ℝ) × (ι → ℝ) =>
    ((dotV c q.1 + ∑ s, p s * q.2 s : ℝ) : EReal)) ''
    {q : (Fin n → ℝ) × (ι → ℝ) | ∀ s, Qbar (S s) c 1 ≤ ((dotV c q.1 + q.2 s : ℝ) : EReal)})

/-- **Proposition 4**: `z_PI = min{c ⬝ x + Σ p_s θ_s : c ⬝ x + θ_s ≥
Q̄*_s(c,1) ∀s}` with `z_PI := Σ p_s Q̄*_s(c,1)`, provided each scenario
subproblem has a finite optimum at `(c,1)`. -/
theorem zPI_eq_zCutModel (S : ι → SIPData n m aR cR) (c : Fin n → ℝ) (p : ι → ℝ)
    (hp : ∀ s, 0 ≤ p s) (hpsum : ∑ s, p s = 1)
    (hfin : ∀ s, Qbar (S s) c 1 ≠ (⊤ : EReal) ∧ Qbar (S s) c 1 ≠ (⊥ : EReal)) :
    ((∑ s, p s * (Qbar (S s) c 1).toReal : ℝ) : EReal) = zCutModel S c p := by
  classical
  apply le_antisymm
  · -- z_PI ≤ zCutModel: every feasible point has objective at least z_PI.
    rw [zCutModel]
    apply le_sInf
    intro w hw
    rw [mem_image] at hw
    obtain ⟨q, hq, rfl⟩ := hw
    -- Read each constraint as a real-valued inequality.
    have hcons : ∀ s, (Qbar (S s) c 1).toReal ≤ dotV c q.1 + q.2 s := by
      intro s
      have hle := hq s
      rw [← EReal.coe_toReal (hfin s).1 (hfin s).2] at hle
      exact EReal.coe_le_coe_iff.mp hle
    have hobj : dotV c q.1 + ∑ s, p s * q.2 s
        = ∑ s, p s * (dotV c q.1 + q.2 s) := by
      have hsplit : ∑ s, p s * (dotV c q.1 + q.2 s)
          = ∑ s, (p s * dotV c q.1 + p s * q.2 s) := by
        exact Finset.sum_congr rfl fun s _ => by ring
      rw [hsplit, Finset.sum_add_distrib, ← Finset.sum_mul, hpsum, one_mul]
    have hbound : ∑ s, p s * (dotV c q.1 + q.2 s)
        ≥ ∑ s, p s * (Qbar (S s) c 1).toReal := by
      apply Finset.sum_le_sum
      intro s _
      exact mul_le_mul_of_nonneg_left (hcons s) (hp s)
    have hchain : ∑ s, p s * (Qbar (S s) c 1).toReal
        ≤ dotV c q.1 + ∑ s, p s * q.2 s := by
      rw [hobj]
      exact hbound
    exact EReal.coe_le_coe_iff.mpr hchain
  · -- zCutModel ≤ z_PI: the feasible point x = 0, θ_s = the real value of
    -- Q̄*_s(c,1), has objective exactly z_PI.
    rw [zCutModel]
    have hx0 : dotV c (0 : Fin n → ℝ) = 0 := dotV_zero_right c
    have hmem : (⟨(0 : Fin n → ℝ), fun s => (Qbar (S s) c 1).toReal⟩ :
        (Fin n → ℝ) × (ι → ℝ)) ∈
        {q : (Fin n → ℝ) × (ι → ℝ) |
          ∀ s, Qbar (S s) c 1 ≤ ((dotV c q.1 + q.2 s : ℝ) : EReal)} := by
      intro s
      have hreal : Qbar (S s) c 1 = (((Qbar (S s) c 1).toReal : ℝ) : EReal) :=
        (EReal.coe_toReal (hfin s).1 (hfin s).2).symm
      rw [hreal, hx0]
      exact EReal.coe_le_coe_iff.mpr (le_of_eq (by rw [zero_add]))
    have hval : ((dotV c (0 : Fin n → ℝ) +
        ∑ s, p s * (fun s => (Qbar (S s) c 1).toReal) s : ℝ) : EReal)
        = ((∑ s, p s * (Qbar (S s) c 1).toReal : ℝ) : EReal) := by
      rw [hx0, zero_add]
    exact sInf_le ⟨⟨(0 : Fin n → ℝ), fun s => (Qbar (S s) c 1).toReal⟩, hmem, hval⟩

end

end LagcutRepro.Prop4
