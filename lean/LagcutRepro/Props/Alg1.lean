import Mathlib
import LagcutRepro.Model.Recourse
import LagcutRepro.Props.Thm5

/-!
# Convergence of Algorithm 1 (`alg1_convergence`)

Paper p.10-11. Encoding:

* The separation problem (17) is
  `max_{(π, π0) ∈ Π_s} [Q̄*_s(π, π0) - (π ⬝ x̄ + π0 θ̄)]`.
* The algorithm maintains a finite extreme-point subset `S_k ⊆ V` of `K_s`
  (where `V : Finset ((Fin n → ℝ) × (Fin m → ℝ))` is a finite extreme-point
  set of `K_s` over which every subproblem `(π, π0)` attains the `Q̄*_s`
  optimum), builds the cutting-plane upper approximation
  `QhatR D S hS w := min_{z ∈ S} (π ⬝ z.1 + π0 q ⬝ z.2)`; each step solves
  for the approximately optimal master cut `w_k ∈ Π_s`, evaluates
  `Q̄*_s(w_k)` to get an extreme-point optimum `z_k ∈ V`, and sets
  `S_{k+1} = insert (z_k) (S_k)`.
* `QhatR_antitone`: the cutting-plane approximation model is monotone
  nonincreasing as the point set grows.
* `exists_mem_iter_set`: pigeonhole lemma for a finite extreme-point set --
  `z_k ∈ S_k` must occur within at most `V.card` steps.
* `alg1_termination_guarantee`: at any step `k` satisfying the termination
  criterion `UB_k ≤ 0 ∨ UB_k - LB_k < δ · UB_k`, when (17) has a positively
  violated cut, `LB_k ∈ ((1 - δ) · UB_k, UB_k]` and the returned cut
  directly satisfies the `δ`-relative-tolerance separation condition of
  Theorem 5.
* `alg1_convergence`: some finite step `k ≤ V.card` has `z_k ∈ S_k` and
  `UB_k = LB_k`, satisfies the termination criterion, and when the optimal
  value of (17) is positive, the returned cut violation lies in
  `((1 - δ) · UB_k, UB_k]`.
-/

namespace LagcutRepro.Alg1

open Set
open LagcutRepro.SIPData

noncomputable section

variable {n m aR cR : ℕ}

/-- Cutting-plane upper approximation over a finite extreme-point subset
`S`: `Q̂*_s(w) = min_{z ∈ S} (w.1 ⬝ z.1 + w.2 q ⬝ z.2)`. -/
def QhatR (D : SIPData n m aR cR)
    (S : Finset ((Fin n → ℝ) × (Fin m → ℝ))) (hS : S.Nonempty)
    (w : (Fin n → ℝ) × ℝ) : ℝ :=
  S.inf' hS (fun z => dotV w.1 z.1 + w.2 * dotV D.q z.2)

/-- Objective of the approximate separation master problem at candidate
point `p` with cut coefficients `w`: `Q̂*_s(w) - (w.1 ⬝ p.1 + w.2 p.2)`. -/
def hatViol (D : SIPData n m aR cR)
    (S : Finset ((Fin n → ℝ) × (Fin m → ℝ))) (hS : S.Nonempty)
    (p w : (Fin n → ℝ) × ℝ) : ℝ :=
  QhatR D S hS w - (dotV w.1 p.1 + w.2 * p.2)

/-- For `S ⊆ K_s`, `Q̂*_s(w)` is an upper approximation of
`(Q̄*_s(w)).toReal`. -/
theorem Qbar_toReal_le_QhatR (D : SIPData n m aR cR)
    (hKne : (K D : Set ((Fin n → ℝ) × (Fin m → ℝ))).Nonempty)
    (hbK : Bornology.IsBounded (K D : Set ((Fin n → ℝ) × (Fin m → ℝ))))
    (S : Finset ((Fin n → ℝ) × (Fin m → ℝ))) (hS : S.Nonempty)
    (hSK : ∀ z ∈ S, z ∈ K D) (w : (Fin n → ℝ) × ℝ) :
    (Qbar D w.1 w.2).toReal ≤ QhatR D S hS w := by
  unfold QhatR
  rw [Finset.le_inf'_iff]
  intro z hz
  have hfin := Qbar_ne_top_and_ne_bot D hKne hbK w.1 w.2
  have hle : Qbar D w.1 w.2 ≤ ((dotV w.1 z.1 + w.2 * dotV D.q z.2 : ℝ) : EReal) :=
    sInf_le ⟨z, hSK z hz, rfl⟩
  rw [← EReal.coe_toReal hfin.1 hfin.2] at hle
  exact EReal.coe_le_coe_iff.mp hle

/-- For `S ⊆ K_s`, the true violation is at most the approximate master
objective. -/
theorem viol_le_hatViol (D : SIPData n m aR cR)
    (hKne : (K D : Set ((Fin n → ℝ) × (Fin m → ℝ))).Nonempty)
    (hbK : Bornology.IsBounded (K D : Set ((Fin n → ℝ) × (Fin m → ℝ))))
    (S : Finset ((Fin n → ℝ) × (Fin m → ℝ))) (hS : S.Nonempty)
    (hSK : ∀ z ∈ S, z ∈ K D) (p w : (Fin n → ℝ) × ℝ) :
    viol D p w ≤ hatViol D S hS p w := by
  unfold viol hatViol
  have h := Qbar_toReal_le_QhatR D hKne hbK S hS hSK w
  linarith

/-- If `S` already contains an optimizer `zStar` of `Q̄*_s(w)`, the upper
approximation equals the true value. -/
theorem QhatR_eq_Qbar_toReal_of_mem (D : SIPData n m aR cR)
    (hKne : (K D : Set ((Fin n → ℝ) × (Fin m → ℝ))).Nonempty)
    (hbK : Bornology.IsBounded (K D : Set ((Fin n → ℝ) × (Fin m → ℝ))))
    (S : Finset ((Fin n → ℝ) × (Fin m → ℝ))) (hS : S.Nonempty)
    (hSK : ∀ z ∈ S, z ∈ K D) (w : (Fin n → ℝ) × ℝ)
    {zStar : (Fin n → ℝ) × (Fin m → ℝ)} (hzMem : zStar ∈ S)
    (hzOpt : Qbar D w.1 w.2 = ((dotV w.1 zStar.1 + w.2 * dotV D.q zStar.2 : ℝ) : EReal)) :
    QhatR D S hS w = (Qbar D w.1 w.2).toReal := by
  apply le_antisymm
  · rw [hzOpt, EReal.toReal_coe]
    unfold QhatR
    rw [Finset.inf'_le_iff]
    exact ⟨zStar, hzMem, le_rfl⟩
  · exact Qbar_toReal_le_QhatR D hKne hbK S hS hSK w

/-- The cutting-plane approximation is monotone nonincreasing as the point
set grows: `S₁ ⊆ S₂ → Q̂*_s(S₂, w) ≤ Q̂*_s(S₁, w)`. -/
theorem QhatR_antitone (D : SIPData n m aR cR)
    {S₁ S₂ : Finset ((Fin n → ℝ) × (Fin m → ℝ))}
    (hS₁ : S₁.Nonempty) (hS₂ : S₂.Nonempty) (hsub : S₁ ⊆ S₂)
    (w : (Fin n → ℝ) × ℝ) :
    QhatR D S₂ hS₂ w ≤ QhatR D S₁ hS₁ w := by
  unfold QhatR
  rw [Finset.le_inf'_iff]
  intro z hz
  rw [Finset.inf'_le_iff]
  exact ⟨z, hsub hz, le_rfl⟩

/-- Pigeonhole lemma for a finite extreme-point set: when `z k` is inserted
into a monotonically growing subset `S k ⊆ V`, a repeat (`z k ∈ S k`) must
occur within at most `V.card` steps. -/
theorem exists_mem_iter_set {α : Type*} [DecidableEq α]
    (V : Finset α) (S : ℕ → Finset α) (z : ℕ → α)
    (hS0ne : (S 0).Nonempty)
    (hSV : ∀ k, S k ⊆ V)
    (hSstep : ∀ k, S (k + 1) = insert (z k) (S k)) :
    ∃ k ≤ V.card, z k ∈ S k := by
  by_contra hno
  push_neg at hno
  have hcard : ∀ k ≤ V.card, (S k).card = (S 0).card + k := by
    intro k
    induction k with
    | zero =>
        intro _
        simp
    | succ k ih =>
        intro hk
        have hlt : k ≤ V.card := Nat.le_of_succ_le hk
        have hnotmem : z k ∉ S k := hno k hlt
        rw [hSstep k, Finset.card_insert_of_not_mem hnotmem, ih hlt]
        omega
  have hbound : (S V.card).card ≤ V.card := Finset.card_le_card (hSV V.card)
  have hpos : 1 ≤ (S 0).card := Finset.one_le_card.mpr hS0ne
  have heq := hcard V.card le_rfl
  omega

/-- Cut quality guarantee at any step `k` meeting the Algorithm 1
termination criterion: when `δ ≤ 1` and (17) has a positively violated
cut, `0 < UB_k` and `LB_k ∈ ((1 - δ) · UB_k, UB_k]`, and `w_k` satisfies
the `δ`-relative-tolerance separation inequality required by Theorem 5. -/
theorem alg1_termination_guarantee (D : SIPData n m aR cR)
    (hKne : (K D : Set ((Fin n → ℝ) × (Fin m → ℝ))).Nonempty)
    (hbK : Bornology.IsBounded (K D : Set ((Fin n → ℝ) × (Fin m → ℝ))))
    (PiSet : Set ((Fin n → ℝ) × ℝ))
    (pBar : (Fin n → ℝ) × ℝ)
    {δ : ℝ} (hδ1 : δ ≤ 1)
    (S : Finset ((Fin n → ℝ) × (Fin m → ℝ))) (hS : S.Nonempty)
    (hSK : ∀ z ∈ S, z ∈ K D)
    (w : (Fin n → ℝ) × ℝ)
    (hwOpt : ∀ u ∈ PiSet, hatViol D S hS pBar u ≤ hatViol D S hS pBar w)
    (hterm : hatViol D S hS pBar w ≤ 0 ∨
      hatViol D S hS pBar w - viol D pBar w < δ * hatViol D S hS pBar w)
    (hpos : ∃ u ∈ PiSet, 0 < viol D pBar u) :
    0 < hatViol D S hS pBar w ∧
    viol D pBar w ∈ Set.Ioc ((1 - δ) * hatViol D S hS pBar w) (hatViol D S hS pBar w) ∧
    (∀ u ∈ PiSet, (1 - δ) * viol D pBar u ≤ viol D pBar w) := by
  set UB : ℝ := hatViol D S hS pBar w with hUB_def
  set LB : ℝ := viol D pBar w with hLB_def
  have hLB_le_UB : LB ≤ UB := viol_le_hatViol D hKne hbK S hS hSK pBar w
  have hu_le_UB : ∀ u ∈ PiSet, viol D pBar u ≤ UB := by
    intro u hu
    exact le_trans (viol_le_hatViol D hKne hbK S hS hSK pBar u) (hwOpt u hu)
  obtain ⟨u₀, hu₀, hvu₀⟩ := hpos
  have hUB_pos : 0 < UB := lt_of_lt_of_le hvu₀ (hu_le_UB u₀ hu₀)
  have hstrict : UB - LB < δ * UB := by
    rcases hterm with hle0 | hlt
    · linarith
    · exact hlt
  have hgt_rel : (1 - δ) * UB < LB := by linarith
  refine ⟨hUB_pos, ⟨hgt_rel, hLB_le_UB⟩, fun u hu => ?_⟩
  have h1δ : 0 ≤ 1 - δ := by linarith
  have h1 : (1 - δ) * viol D pBar u ≤ (1 - δ) * UB :=
    mul_le_mul_of_nonneg_left (hu_le_UB u hu) h1δ
  linarith

/-- **Convergence theorem for Algorithm 1** (paper p.10-11): iterating on
a finite extreme-point set `V ⊆ K_s`, inserting the optimal extreme point
`z k` returned by each `Q̄*_s` evaluation, with relative tolerance
`δ ∈ (0, 1)`:
1. some finite step `k ≤ V.card` has `z k ∈ S k`, hence `UB k = LB k`;
2. that step satisfies the Algorithm 1 termination criterion
   `UB k ≤ 0 ∨ UB k - LB k < δ · UB k`;
3. if the separation problem (17) has a positively violated cut, then at
   that step (and at any earlier terminating step)
   `LB k ∈ ((1 - δ) · UB k, UB k]`, and the returned cut `w k` satisfies
   the `δ`-relative-tolerance separation condition of Theorem 5. -/
theorem alg1_convergence (D : SIPData n m aR cR)
    (hKne : (K D : Set ((Fin n → ℝ) × (Fin m → ℝ))).Nonempty)
    (hbK : Bornology.IsBounded (K D : Set ((Fin n → ℝ) × (Fin m → ℝ))))
    (V : Finset ((Fin n → ℝ) × (Fin m → ℝ)))
    (hVK : ∀ z ∈ V, z ∈ K D)
    (PiSet : Set ((Fin n → ℝ) × ℝ))
    (pBar : (Fin n → ℝ) × ℝ)
    {δ : ℝ} (hδ0 : 0 < δ) (hδ1 : δ < 1)
    (S : ℕ → Finset ((Fin n → ℝ) × (Fin m → ℝ)))
    (w : ℕ → (Fin n → ℝ) × ℝ)
    (z : ℕ → (Fin n → ℝ) × (Fin m → ℝ))
    (hSne : ∀ k, (S k).Nonempty)
    (hSV : ∀ k, S k ⊆ V)
    (hzOpt : ∀ k, Qbar D (w k).1 (w k).2 =
      ((dotV (w k).1 (z k).1 + (w k).2 * dotV D.q (z k).2 : ℝ) : EReal))
    (hSstep : ∀ k, S (k + 1) = insert (z k) (S k))
    (hwOpt : ∀ k, ∀ u ∈ PiSet,
      hatViol D (S k) (hSne k) pBar u ≤ hatViol D (S k) (hSne k) pBar (w k)) :
    ∃ k ≤ V.card,
      z k ∈ S k ∧
      hatViol D (S k) (hSne k) pBar (w k) = viol D pBar (w k) ∧
      (hatViol D (S k) (hSne k) pBar (w k) ≤ 0 ∨
        hatViol D (S k) (hSne k) pBar (w k) - viol D pBar (w k) <
          δ * hatViol D (S k) (hSne k) pBar (w k)) ∧
      ((∃ u ∈ PiSet, 0 < viol D pBar u) →
        viol D pBar (w k) ∈
          Set.Ioc ((1 - δ) * hatViol D (S k) (hSne k) pBar (w k))
            (hatViol D (S k) (hSne k) pBar (w k)) ∧
        (∀ u ∈ PiSet, (1 - δ) * viol D pBar u ≤ viol D pBar (w k))) := by
  classical
  obtain ⟨k, hk_le, hzk⟩ := exists_mem_iter_set V S z (hSne 0) hSV hSstep
  have hSK : ∀ x ∈ S k, x ∈ K D := fun x hx => hVK x (hSV k hx)
  have hQeq : QhatR D (S k) (hSne k) (w k) = (Qbar D (w k).1 (w k).2).toReal :=
    QhatR_eq_Qbar_toReal_of_mem D hKne hbK (S k) (hSne k) hSK (w k) hzk (hzOpt k)
  have hUB_eq_LB : hatViol D (S k) (hSne k) pBar (w k) = viol D pBar (w k) := by
    unfold hatViol viol
    rw [hQeq]
  have hterm : hatViol D (S k) (hSne k) pBar (w k) ≤ 0 ∨
      hatViol D (S k) (hSne k) pBar (w k) - viol D pBar (w k) <
        δ * hatViol D (S k) (hSne k) pBar (w k) := by
    by_cases hle0 : hatViol D (S k) (hSne k) pBar (w k) ≤ 0
    · exact Or.inl hle0
    · push_neg at hle0
      right
      rw [hUB_eq_LB, sub_self, ← hUB_eq_LB]
      exact mul_pos hδ0 hle0
  refine ⟨k, hk_le, hzk, hUB_eq_LB, hterm, fun hpos => ?_⟩
  obtain ⟨_, hIoc, hrel⟩ := alg1_termination_guarantee D hKne hbK PiSet pBar (le_of_lt hδ1)
    (S k) (hSne k) hSK (w k) (hwOpt k) hterm hpos
  exact ⟨hIoc, hrel⟩

end

end LagcutRepro.Alg1
