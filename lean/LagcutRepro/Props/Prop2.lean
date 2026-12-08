import Mathlib
import LagcutRepro.Model.Recourse
import LagcutRepro.Model.ERealExtra

/-!
# Proposition 2: P_s(Π*_s) = P̄_s

Paper p.6. Encoding:

* Eq. (10) (Lagrangian optimality cuts for all ℓ) is encoded as
  `∀ ℓ, Q̄*_s(ℓ, 1) ≤ ℓ ⬝ x + θ` (the optimal solution in (10) enters only
  through its optimal value).
* Eq. (11) (Lagrangian feasibility cuts for all ℓ) is encoded as
  `∀ ℓ, v_feas(ℓ) ≤ ℓ ⬝ x`, where `v_feas(ℓ)` is the optimal value of the
  penalized relaxation LP stated just above eq. (11) in the paper (variables
  include nonnegative slacks u, v).
* `Pbar`: the set of points satisfying both (10) and (11).
* `Π*_s := Π_s ∩ (ℝⁿ × ℝ₊)`; the "neighborhood of the origin" property of
  `Π_s` is stated coordinatewise: there is ε > 0 such that every q with
  coordinatewise `|q.1 i| < ε` and `|q.2| < ε` belongs to Π_s (equivalent to
  a norm neighborhood, avoiding the norm API).

Proof: `P_s(Π*_s) ⊆ P̄_s` evaluates (13) at the scaled points
`(ℓ/ρ₁, 1/ρ₁)` and `(ℓ/ρ₂, 0)` (positive homogeneity plus ρ → ∞
neighborhood normalization); in `P̄_s ⊆ P_s(Π*_s)` the case π0 > 0 uses
positive-homogeneous scaling (ℓ = π/π0) and π0 = 0 uses the limit
`t → 0+` via `Qbar_le_of_tendsto_at_zero`.
-/

namespace LagcutRepro.SIPData

open Set Filter

noncomputable section

variable {n m aR cR : ℕ} (D : SIPData n m aR cR)

/-- Feasible set of the penalized LP above eq. (11): `(x, y, u, v)` with
nonnegative slacks u (first-stage rows) and v (coupling rows). -/
def Pfeas :
    Set (((Fin n → ℝ) × (Fin m → ℝ)) × (Fin aR → ℝ) × (Fin cR → ℝ)) :=
  {w | (∀ r, dotV (D.A r) w.1.1 + w.2.1 r ≥ D.b r) ∧
       (∀ r, dotV (D.T r) w.1.1 + dotV (D.W r) w.1.2 + w.2.2 r ≥ D.h r) ∧
       (∀ r, 0 ≤ w.2.1 r) ∧ (∀ r, 0 ≤ w.2.2 r)}

/-- Penalized LP value `v_feas(ℓ)` of eq. (11) (right-hand side of the
feasibility cuts over all ℓ). -/
noncomputable def vfeas (ℓ : Fin n → ℝ) : EReal :=
  sInf ((fun w : ((Fin n → ℝ) × (Fin m → ℝ)) × (Fin aR → ℝ) × (Fin cR → ℝ) =>
    ((dotV ℓ w.1.1 + ∑ r, w.2.1 r + ∑ r, w.2.2 r : ℝ) : EReal)) '' Pfeas D)

/-- `P̄_s`: the set of points where (10) and (11) hold for all ℓ. -/
def Pbar : Set ((Fin n → ℝ) × ℝ) :=
  {p | (∀ ℓ : Fin n → ℝ, Qbar D ℓ 1 ≤ ((dotV ℓ p.1 + p.2 : ℝ) : EReal)) ∧
       (∀ ℓ : Fin n → ℝ, vfeas D ℓ ≤ ((dotV ℓ p.1 : ℝ) : EReal))}

/-- The penalized LP value is at most `Q̄*_s(ℓ, 0)`: the penalized problem
relaxes `ℓ ⬝ x` over `K_s`. -/
theorem vfeas_le_Qbar_zero (ℓ : Fin n → ℝ) : vfeas D ℓ ≤ Qbar D ℓ 0 := by
  apply le_sInf
  intro b hb
  rw [mem_image] at hb
  obtain ⟨z, hz, rfl⟩ := hb
  -- Points of K correspond to feasible points (z.1, z.2, 0, 0) of the
  -- penalized relaxation.
  obtain ⟨x, y⟩ := z
  have hpfe : (⟨⟨x, y⟩, ⟨0, 0⟩⟩ :
      ((Fin n → ℝ) × (Fin m → ℝ)) × (Fin aR → ℝ) × (Fin cR → ℝ)) ∈ Pfeas D := by
    obtain ⟨hx, hy⟩ := (mem_K D).mp hz
    refine ⟨fun r => ?_, fun r => ?_, fun r => le_refl 0, fun r => le_refl 0⟩
    · have h := hx r
      show D.b r ≤ dotV (D.A r) x + 0
      rw [add_zero]
      exact h
    · have h := hy r
      show D.h r ≤ dotV (D.T r) x + dotV (D.W r) y + 0
      rw [add_zero]
      exact h
  have hval : vfeas D ℓ
      ≤ ((dotV ℓ (x, y).1 + 0 * dotV D.q (x, y).2 : ℝ) : EReal) := by
    rw [vfeas]
    refine sInf_le ⟨(((x, y), (0, 0)) :
      ((Fin n → ℝ) × (Fin m → ℝ)) × (Fin aR → ℝ) × (Fin cR → ℝ)), hpfe, ?_⟩
    simp
  exact hval

set_option maxHeartbeats 1500000 in
/-- **Proposition 2**: when `Π_s` is a neighborhood of the origin (stated
coordinatewise), `P_s(Π*_s) = P̄_s` with `Π*_s = Π_s ∩ (ℝⁿ × ℝ₊)`.
Requires `K_s` nonempty and bounded (for the lower-semicontinuity control
of the value function in the π0 = 0 direction). -/
theorem prop2 (hKne : (K D : Set ((Fin n → ℝ) × (Fin m → ℝ))).Nonempty)
    (hbK : Bornology.IsBounded (K D : Set ((Fin n → ℝ) × (Fin m → ℝ))))
    (PiSet : Set ((Fin n → ℝ) × ℝ))
    (hPi : ∃ ε : ℝ, 0 < ε ∧ ∀ q : (Fin n → ℝ) × ℝ,
      (∀ i, |q.1 i| < ε) → |q.2| < ε → q ∈ PiSet) :
    Pcut D (PiSet ∩ {q | 0 ≤ q.2}) = Pbar D := by
  classical
  apply subset_antisymm
  · -- (i) P_s(Π*_s) ⊆ P̄_s: ρ → ∞ neighborhood normalization.
    intro p hp
    obtain ⟨ε, hε, hPiε⟩ := hPi
    have hP : ∀ q ∈ PiSet ∩ {q | 0 ≤ q.2},
        Qbar D q.1 q.2 ≤ ((dotV q.1 p.1 + q.2 * p.2 : ℝ) : EReal) := hp
    -- (10): via the scaled point (ℓ/ρ₁, 1/ρ₁).
    have hc10 : ∀ ℓ : Fin n → ℝ,
        Qbar D ℓ 1 ≤ ((dotV ℓ p.1 + p.2 : ℝ) : EReal) := by
      intro ℓ
      set S : ℝ := ∑ j, |ℓ j| with hS
      set M : ℝ := S + 2 with hM
      set ρ₁ : ℝ := M / ε with hρ₁
      have hS0 : 0 ≤ S := Finset.sum_nonneg fun i _ => abs_nonneg _
      have hMpos : 0 < M := by linarith
      have hρ₁pos : 0 < ρ₁ := div_pos hMpos hε
      have h1ρ : 1 / ρ₁ = ε / M := by
        rw [hρ₁, one_div_div]
      have h1ρpos : 0 ≤ 1 / ρ₁ := by
        rw [h1ρ]
        exact le_of_lt (div_pos hε hMpos)
      have hMem : (⟨(1 / ρ₁) • ℓ, 1 / ρ₁⟩ : (Fin n → ℝ) × ℝ)
          ∈ PiSet ∩ {q | 0 ≤ q.2} := by
        refine ⟨hPiε ⟨(1 / ρ₁) • ℓ, 1 / ρ₁⟩ ?_ ?_, h1ρpos⟩
        · intro i
          show |((1 / ρ₁) • ℓ) i| < ε
          have hsingle : |ℓ i| ≤ S :=
            Finset.single_le_sum (f := fun j => |ℓ j|) (fun j _ => abs_nonneg _)
              (Finset.mem_univ i)
          have hlt : |ℓ i| < M := by linarith [hM]
          have hprod : ε * |ℓ i| < ε * M := by
            rw [mul_comm ε (|ℓ i|)]
            exact (mul_lt_mul_of_pos_right hlt hε).trans_eq (mul_comm M ε)
          rw [Pi.smul_apply, smul_eq_mul, abs_mul, h1ρ,
            abs_of_pos (div_pos hε hMpos), div_mul_eq_mul_div, div_lt_iff₀ hMpos]
          exact hprod
        · rw [h1ρ, abs_of_pos (div_pos hε hMpos)]
          exact div_lt_self hε (by linarith [hM])
      have hpv : Qbar D ((1 / ρ₁) • ℓ) (1 / ρ₁)
          ≤ ((dotV ((1 / ρ₁) • ℓ) p.1 + (1 / ρ₁) * p.2 : ℝ) : EReal) := hP _ hMem
      have hph : Qbar D ((1 / ρ₁) • ℓ) (1 / ρ₁) =
          ((1 / ρ₁ : ℝ) : EReal) * Qbar D ℓ 1 := by
        have h₀ := pos_hom_Qbar D ℓ 1 (ρ := 1 / ρ₁)
          (by rw [one_div]; exact inv_pos.mpr hρ₁pos)
        rw [mul_one] at h₀
        exact h₀
      rw [hph] at hpv
      rw [dotV_smul_left, ← mul_add, EReal.coe_mul] at hpv
      by_contra hcon
      push_neg at hcon
      exact absurd
        (ERealExtra.mul_coe_lt_mul_coe (c := (1 / ρ₁ : ℝ))
          (by rw [h1ρ]; exact div_pos hε hMpos) hcon)
        (not_lt.mpr hpv)
    -- (11): via the scaled point (ℓ/ρ₂, 0).
    have hc11 : ∀ ℓ : Fin n → ℝ,
        vfeas D ℓ ≤ ((dotV ℓ p.1 : ℝ) : EReal) := by
      intro ℓ
      set S : ℝ := ∑ j, |ℓ j| with hS
      set M : ℝ := S + 2 with hM
      set ρ₂ : ℝ := M / ε with hρ₂
      have hS0 : 0 ≤ S := Finset.sum_nonneg fun i _ => abs_nonneg _
      have hMpos : 0 < M := by linarith
      have hρ₂pos : 0 < ρ₂ := div_pos hMpos hε
      have h1ρ : 1 / ρ₂ = ε / M := by
        rw [hρ₂, one_div_div]
      have h1ρpos : 0 ≤ 1 / ρ₂ := by
        rw [h1ρ]
        exact le_of_lt (div_pos hε hMpos)
      have hMem : (⟨(1 / ρ₂) • ℓ, 0⟩ : (Fin n → ℝ) × ℝ)
          ∈ PiSet ∩ {q | 0 ≤ q.2} := by
        refine Set.mem_inter (hPiε ⟨(1 / ρ₂) • ℓ, 0⟩ ?_ ?_)
          (Set.mem_setOf.mpr (le_refl 0))
        · intro i
          show |((1 / ρ₂) • ℓ) i| < ε
          have hsingle : |ℓ i| ≤ S :=
            Finset.single_le_sum (f := fun j => |ℓ j|) (fun j _ => abs_nonneg _)
              (Finset.mem_univ i)
          have hlt : |ℓ i| < M := by linarith [hM]
          have hprod : ε * |ℓ i| < ε * M := by
            rw [mul_comm ε (|ℓ i|)]
            exact (mul_lt_mul_of_pos_right hlt hε).trans_eq (mul_comm M ε)
          rw [Pi.smul_apply, smul_eq_mul, abs_mul, h1ρ,
            abs_of_pos (div_pos hε hMpos), div_mul_eq_mul_div, div_lt_iff₀ hMpos]
          exact hprod
        · rw [abs_zero]
          exact hε
      have hpv : Qbar D ((1 / ρ₂) • ℓ) 0
          ≤ ((dotV ((1 / ρ₂) • ℓ) p.1 + 0 * p.2 : ℝ) : EReal) := hP _ hMem
      have hph : Qbar D ((1 / ρ₂) • ℓ) 0 =
          ((1 / ρ₂ : ℝ) : EReal) * Qbar D ℓ 0 := by
        have h₀ := pos_hom_Qbar D ℓ 0 (ρ := 1 / ρ₂)
          (by rw [h1ρ]; exact div_pos hε hMpos)
        rw [mul_zero] at h₀
        exact h₀
      rw [hph] at hpv
      rw [dotV_smul_left, zero_mul, add_zero, EReal.coe_mul] at hpv
      have hval : Qbar D ℓ 0 ≤ ((dotV ℓ p.1 : ℝ) : EReal) := by
        by_contra hcon
        push_neg at hcon
        have hlt2 : ((1 / ρ₂ : ℝ) : EReal) * ((dotV ℓ p.1 : ℝ) : EReal) <
            ((1 / ρ₂ : ℝ) : EReal) * Qbar D ℓ 0 :=
          ERealExtra.mul_coe_lt_mul_coe (c := (1 / ρ₂ : ℝ))
            (by rw [h1ρ]; exact div_pos hε hMpos) hcon
        exact absurd hlt2 (not_lt.mpr hpv)
      exact le_trans (vfeas_le_Qbar_zero D ℓ) hval
    exact ⟨hc10, hc11⟩
  · -- (ii) P̄_s ⊆ P_s(Π*_s): π0 > 0 by positive-homogeneous scaling;
    -- π0 = 0 by the lower limit.
    intro p hp
    intro q hq
    have hmem : q ∈ PiSet := hq.1
    have hq2 : 0 ≤ q.2 := hq.2
    have h10 := hp.1
    -- First establish (13) for π0 > 0 (using only (10) and homogeneity).
    have hcase_pos : ∀ (π : Fin n → ℝ) (π0 : ℝ), 0 < π0 →
        Qbar D π π0 ≤ ((dotV π p.1 + π0 * p.2 : ℝ) : EReal) := by
      intro π π0 hπ0
      have hπ0ne : π0 ≠ 0 := ne_of_gt hπ0
      have h10' := h10 ((1 / π0) • π)
      rw [dotV_smul_left] at h10'
      rw [show ((1 / π0) * dotV π p.1 + p.2 : ℝ)
          = (1 / π0) * (dotV π p.1 + π0 * p.2) from by field_simp; ring] at h10'
      have hstep := ERealExtra.mul_coe_le_mul_coe hπ0 h10'
      rw [← EReal.coe_mul,
        show (π0 * ((1 / π0) * (dotV π p.1 + π0 * p.2)) : ℝ)
          = dotV π p.1 + π0 * p.2 from by field_simp] at hstep
      have hinv : π0 * (1 / π0) = 1 := by
        rw [← inv_eq_one_div]
        exact mul_inv_cancel₀ hπ0ne
      have hpi : π0 • ((1 / π0) • π) = π := by
        rw [smul_smul, hinv, one_smul]
      have hpair : Qbar D π π0 = ((π0 : ℝ) : EReal) * Qbar D ((1 / π0) • π) 1 := by
        conv_lhs =>
          rw [show π0 = π0 * 1 from (mul_one π0).symm, ← hpi,
            pos_hom_Qbar D ((1 / π0) • π) 1 hπ0]
      rw [hpair]
      exact hstep
    rcases lt_or_eq_of_le hq2 with hπ0pos | h0
    · exact hcase_pos q.1 q.2 hπ0pos
    · -- π0 = 0: the lower limit with t k := 1/(k+1) → 0+.
      have htpos : ∀ k : ℕ, 0 < ((k : ℕ) + 1 : ℝ)⁻¹ := fun k =>
        inv_pos.mpr (by positivity)
      have ht0 : Filter.Tendsto (fun k : ℕ => ((k : ℕ) + 1 : ℝ)⁻¹)
          (Filter.atTop : Filter ℕ) (nhds (0 : ℝ)) :=
        Filter.Tendsto.inv_tendsto_atTop
          (tendsto_atTop_mono (fun k => le_add_of_nonneg_right zero_le_one)
            (Nat.mono_cast.tendsto_atTop_atTop (fun b => exists_nat_ge b)))
      have hcst : Filter.Tendsto (fun _ : ℕ => dotV q.1 p.1)
          (Filter.atTop : Filter ℕ) (nhds (dotV q.1 p.1)) := tendsto_const_nhds
      have hcst2 : Filter.Tendsto (fun _ : ℕ => (p.2 : ℝ))
          (Filter.atTop : Filter ℕ) (nhds p.2) := tendsto_const_nhds
      have hL : Filter.Tendsto (fun k => dotV q.1 p.1 + ((k : ℕ) + 1 : ℝ)⁻¹ * p.2)
          Filter.atTop (nhds (dotV q.1 p.1)) := by
        have h1 : Filter.Tendsto (fun k => ((k : ℕ) + 1 : ℝ)⁻¹ * p.2) Filter.atTop
            (nhds (0 * p.2)) := Filter.Tendsto.mul ht0 hcst2
        simpa using Filter.Tendsto.add hcst h1
      rw [← h0, zero_mul, add_zero]
      exact Qbar_le_of_tendsto_at_zero D hKne hbK q.1 htpos ht0
        (fun k => dotV q.1 p.1 + ((k : ℕ) + 1 : ℝ)⁻¹ * p.2) (dotV q.1 p.1) hL
        (fun k => hcase_pos q.1 ((k : ℕ) + 1 : ℝ)⁻¹ (htpos k))

end

end LagcutRepro.SIPData
