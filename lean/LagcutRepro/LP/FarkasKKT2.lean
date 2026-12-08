import Mathlib
import LagcutRepro.LP.FarkasKKT

/-!
# Farkas infrastructure, part 3: KKT necessary conditions for linear programs

Ported verbatim (proofs unchanged) from
`F:\5-Projects\ProjectTrivials\Trivials\ubbc-reproduction\formal\UBBCCertificates\LP\FarkasKKT2.lean`
(namespace `AdmmProof` renamed to `LagcutRepro`, import paths adapted),
Lean/Mathlib v4.16.0.

For the LP `min ⟪d, z⟫ subject to ⟪a r, z⟫ = b r`, `⟪c s, z⟫ ≤ e s`,
`0 ≤ z ≤ U`, we prove the KKT necessary conditions at an optimal point `zs`:

stationarity `d = Aᵀπ − Cᵀμ + α − β` with nonnegative `μ, α, β` and the three
complementary-slackness conditions.

The proof is self-contained: a direct tangent-cone argument shows
`⟪d, Δ⟫ ≥ 0` on the tangent cone (`obj_nonneg_on_tangent`, with an explicit
positive step size), and the tangent cone is identified as the polar of a
finitely generated cone, so `farkas_iff` (part 2) places `d` in that cone.
-/

namespace LagcutRepro

open Finset ContinuousLinearMap

open scoped InnerProductSpace

noncomputable section

section KKT

/-- Data of a linear program in inequality form with two-sided bounds. -/
structure LPData (q p m : ℕ) where
  a : Fin q → EuclideanSpace ℝ (Fin m)
  bv : Fin q → ℝ
  c : Fin p → EuclideanSpace ℝ (Fin m)
  e : Fin p → ℝ
  U : Fin m → ℝ
  d : EuclideanSpace ℝ (Fin m)

namespace LPData

/-- Feasibility of a point for the LP. -/
def Feasible {q p m : ℕ} (L : LPData q p m) (z : EuclideanSpace ℝ (Fin m)) : Prop :=
  (∀ r, ⟪L.a r, z⟫_ℝ = L.bv r) ∧
  (∀ s, ⟪L.c s, z⟫_ℝ ≤ L.e s) ∧
  (∀ i, 0 ≤ z i) ∧
  (∀ i, z i ≤ L.U i)

/-- The LP objective. -/
def Obj {q p m : ℕ} (L : LPData q p m) (z : EuclideanSpace ℝ (Fin m)) : ℝ :=
  ⟪L.d, z⟫_ℝ

end LPData

/-- Inner product with a Euclidean basis vector picks out a scaled component. -/
theorem inner_euclidean_single {ι : Type*} [Fintype ι] [DecidableEq ι] (i : ι) (a : ℝ)
    {y : EuclideanSpace ℝ ι} :
    ⟪(EuclideanSpace.single i a : EuclideanSpace ℝ ι), y⟫_ℝ = a * y i := by
  rw [inner_eq_sum_mul,
    Finset.sum_eq_single_of_mem i (Finset.mem_univ i)
      (fun b _ hbj => by rw [euclidean_single_of_ne hbj a, zero_mul]),
    euclidean_single_same]

/-- **Tangent optimality**: at an optimal point, the objective is nonnegative on
the tangent cone. The proof constructs an explicit positive feasible step. -/
theorem obj_nonneg_on_tangent {q p m : ℕ} [Nonempty (Fin m)] (L : LPData q p m)
    {zs : EuclideanSpace ℝ (Fin m)} (hfeas : L.Feasible zs)
    (hopt : ∀ z, L.Feasible z → L.Obj zs ≤ L.Obj z)
    {Δ : EuclideanSpace ℝ (Fin m)}
    (hΔeq : ∀ r, ⟪L.a r, Δ⟫_ℝ = 0)
    (hΔin : ∀ s, ⟪L.c s, zs⟫_ℝ = L.e s → ⟪L.c s, Δ⟫_ℝ ≤ 0)
    (hΔlo : ∀ i, zs i = 0 → 0 ≤ Δ i)
    (hΔhi : ∀ i, zs i = L.U i → Δ i ≤ 0) :
    0 ≤ ⟪L.d, Δ⟫_ℝ := by
  classical
  by_contra hneg
  push_neg at hneg
  -- An explicit positive step size from the restrictive constraints.
  set r : (Fin m ⊕ Fin p) → ℝ := fun x =>
    match x with
    | Sum.inl i =>
        if Δ i < 0 then zs i / (-Δ i)
        else if 0 < Δ i then (L.U i - zs i) / Δ i
        else 1
    | Sum.inr s =>
        if 0 < ⟪L.c s, Δ⟫_ℝ ∧ ⟪L.c s, zs⟫_ℝ < L.e s
        then (L.e s - ⟪L.c s, zs⟫_ℝ) / ⟪L.c s, Δ⟫_ℝ
        else 1
  have hr_pos : ∀ x, 0 < r x := by
    intro x
    cases x with
    | inl i =>
        by_cases h1 : Δ i < 0
        · have hzpos : 0 < zs i := by
            have hz0 := hfeas.2.2.1 i
            by_contra hz
            push_neg at hz
            have hzle : zs i = 0 := le_antisymm hz hz0
            exact (not_le.mpr h1) (hΔlo i hzle)
          show 0 < (if Δ i < 0 then zs i / (-Δ i) else if 0 < Δ i then (L.U i - zs i) / Δ i else 1)
          rw [if_pos h1]
          exact div_pos hzpos (neg_pos.mpr h1)
        · by_cases h2 : 0 < Δ i
          · have hU : 0 < L.U i - zs i := by
              have hle := hfeas.2.2.2 i
              by_contra hz
              push_neg at hz
              have hziU : zs i = L.U i := le_antisymm hle (sub_nonpos.mp hz)
              exact (not_le.mpr h2) (hΔhi i hziU)
            show 0 < (if Δ i < 0 then zs i / (-Δ i) else if 0 < Δ i then (L.U i - zs i) / Δ i else 1)
            rw [if_neg h1, if_pos h2]
            exact div_pos hU h2
          · show 0 < (if Δ i < 0 then zs i / (-Δ i) else if 0 < Δ i then (L.U i - zs i) / Δ i else 1)
            rw [if_neg h1, if_neg h2]
            exact zero_lt_one
    | inr s =>
        by_cases hs : 0 < ⟪L.c s, Δ⟫_ℝ ∧ ⟪L.c s, zs⟫_ℝ < L.e s
        · show 0 < (if 0 < ⟪L.c s, Δ⟫_ℝ ∧ ⟪L.c s, zs⟫_ℝ < L.e s
              then (L.e s - ⟪L.c s, zs⟫_ℝ) / ⟪L.c s, Δ⟫_ℝ else 1)
          rw [if_pos hs]
          exact div_pos (sub_pos.mpr hs.2) hs.1
        · show 0 < (if 0 < ⟪L.c s, Δ⟫_ℝ ∧ ⟪L.c s, zs⟫_ℝ < L.e s
              then (L.e s - ⟪L.c s, zs⟫_ℝ) / ⟪L.c s, Δ⟫_ℝ else 1)
          rw [if_neg hs]
          exact zero_lt_one
  set T : Finset ℝ := Finset.univ.image r with hT
  have hTne : T.Nonempty := by
    obtain ⟨i₀⟩ := inferInstanceAs (Nonempty (Fin m))
    exact ⟨r (Sum.inl i₀), by
      rw [hT]
      exact Finset.mem_image.mpr ⟨Sum.inl i₀, Finset.mem_univ _, rfl⟩⟩
  set t₀ := T.min' hTne with ht₀
  have ht₀pos : 0 < t₀ := by
    have hmem : t₀ ∈ T := Finset.min'_mem T hTne
    rw [hT, Finset.mem_image] at hmem
    obtain ⟨x, _, hx⟩ := hmem
    rw [← hx]
    exact hr_pos x
  have ht₀le : ∀ x ∈ T, t₀ ≤ x := fun x hx => Finset.min'_le T x hx
  -- The step preserves feasibility.
  have hfeas' : L.Feasible (zs + t₀ • Δ) := by
    refine ⟨?_, ?_, ?_, ?_⟩
    · intro r'
      have h1 : ⟪L.a r', zs + t₀ • Δ⟫_ℝ
          = ⟪L.a r', zs⟫_ℝ + t₀ * ⟪L.a r', Δ⟫_ℝ := by
        rw [inner_add_right, inner_smul_right]
      rw [h1, hΔeq r', mul_zero, add_zero, hfeas.1 r']
    · intro s
      have h1 : ⟪L.c s, zs + t₀ • Δ⟫_ℝ
          = ⟪L.c s, zs⟫_ℝ + t₀ * ⟪L.c s, Δ⟫_ℝ := by
        rw [inner_add_right, inner_smul_right]
      rw [h1]
      by_cases hs : 0 < ⟪L.c s, Δ⟫_ℝ
      · have hslack : ⟪L.c s, zs⟫_ℝ < L.e s := by
          have hle := hfeas.2.1 s
          by_contra hnot
          push_neg at hnot
          have heq : ⟪L.c s, zs⟫_ℝ = L.e s := le_antisymm hle hnot
          exact (not_le.mpr hs) (hΔin s heq)
        have hle : t₀ ≤ (L.e s - ⟪L.c s, zs⟫_ℝ) / ⟪L.c s, Δ⟫_ℝ := by
          have hmem : r (Sum.inr s) ∈ T := by
            rw [hT]
            exact Finset.mem_image.mpr ⟨Sum.inr s, Finset.mem_univ _, rfl⟩
          have hmin := ht₀le _ hmem
          rw [show r (Sum.inr s) = (L.e s - ⟪L.c s, zs⟫_ℝ) / ⟪L.c s, Δ⟫_ℝ from
            if_pos ⟨hs, hslack⟩] at hmin
          exact hmin
        have hmul : t₀ * ⟪L.c s, Δ⟫_ℝ
            ≤ ((L.e s - ⟪L.c s, zs⟫_ℝ) / ⟪L.c s, Δ⟫_ℝ) * ⟪L.c s, Δ⟫_ℝ :=
          mul_le_mul_of_nonneg_right hle (le_of_lt hs)
        have hcancel : ((L.e s - ⟪L.c s, zs⟫_ℝ) / ⟪L.c s, Δ⟫_ℝ) * ⟪L.c s, Δ⟫_ℝ
            = L.e s - ⟪L.c s, zs⟫_ℝ :=
          div_mul_cancel₀ _ (ne_of_gt hs)
        linarith
      · have hmul : t₀ * ⟪L.c s, Δ⟫_ℝ ≤ 0 :=
          mul_nonpos_of_nonneg_of_nonpos (le_of_lt ht₀pos) (not_lt.mp hs)
        linarith [hfeas.2.1 s]
    · intro i
      rw [Pi.add_apply, Pi.smul_apply, smul_eq_mul]
      by_cases h1 : Δ i < 0
      · have hle : t₀ ≤ zs i / (-Δ i) := by
          have hmem : r (Sum.inl i) ∈ T := by
            rw [hT]
            exact Finset.mem_image.mpr ⟨Sum.inl i, Finset.mem_univ _, rfl⟩
          have hmin := ht₀le _ hmem
          rw [show r (Sum.inl i) = zs i / (-Δ i) from if_pos h1] at hmin
          exact hmin
        have hmul : t₀ * (-Δ i) ≤ zs i := by
          have h2 := (le_div_iff₀ (neg_pos.mpr h1)).mp hle
          linarith
        nlinarith
      · have hnn : 0 ≤ Δ i := not_lt.mp h1
        nlinarith [hfeas.2.2.1 i, ht₀pos, hnn]
    · intro i
      rw [Pi.add_apply, Pi.smul_apply, smul_eq_mul]
      by_cases h2 : 0 < Δ i
      · have hle : t₀ ≤ (L.U i - zs i) / Δ i := by
          have hmem : r (Sum.inl i) ∈ T := by
            rw [hT]
            exact Finset.mem_image.mpr ⟨Sum.inl i, Finset.mem_univ _, rfl⟩
          have hmin := ht₀le _ hmem
          have hreq : r (Sum.inl i) = (L.U i - zs i) / Δ i := by
            show (if Δ i < 0 then zs i / (-Δ i) else if 0 < Δ i then (L.U i - zs i) / Δ i else 1) = _
            rw [if_neg (not_lt.mpr (le_of_lt h2)), if_pos h2]
          rw [hreq] at hmin
          exact hmin
        have hmul : t₀ * Δ i ≤ L.U i - zs i := (le_div_iff₀ h2).mp hle
        linarith
      · have hnp : Δ i ≤ 0 := not_lt.mp h2
        have hmul : t₀ * Δ i ≤ 0 :=
          mul_nonpos_of_nonneg_of_nonpos (le_of_lt ht₀pos) hnp
        linarith [hfeas.2.2.2 i]
  -- And strictly improves the objective: contradiction.
  have hcost : L.Obj (zs + t₀ • Δ) < L.Obj zs := by
    have h1 : ⟪L.d, zs + t₀ • Δ⟫_ℝ
        = ⟪L.d, zs⟫_ℝ + t₀ * ⟪L.d, Δ⟫_ℝ := by
      rw [inner_add_right, inner_smul_right]
    have hmul : t₀ * ⟪L.d, Δ⟫_ℝ < 0 := mul_neg_of_pos_of_neg ht₀pos hneg
    rw [LPData.Obj, LPData.Obj, h1]
    linarith
  exact (not_le.mpr hcost) (hopt _ hfeas')

/-- Generators of the polar of the tangent cone at `zs`: equality rows with both
signs, active inequality rows, and active one-sided box generators. Inactive
constraints contribute the zero generator, which imposes no polar condition. -/
def tangentGens {q p m : ℕ} (L : LPData q p m) (zs : EuclideanSpace ℝ (Fin m)) :
    ((Fin q ⊕ Fin q) ⊕ (Fin p ⊕ (Fin m ⊕ Fin m))) → EuclideanSpace ℝ (Fin m)
  | Sum.inl (Sum.inl r) => L.a r
  | Sum.inl (Sum.inr r) => -L.a r
  | Sum.inr (Sum.inl s) => if ⟪L.c s, zs⟫_ℝ = L.e s then -L.c s else 0
  | Sum.inr (Sum.inr (Sum.inl i)) => if zs i = 0 then EuclideanSpace.single i 1 else 0
  | Sum.inr (Sum.inr (Sum.inr i)) => if zs i = L.U i then -EuclideanSpace.single i 1 else 0

/-- The polar of `tangentGens` is exactly the tangent cone. -/
theorem mem_polar_tangentGens {q p m : ℕ} (L : LPData q p m) {zs : EuclideanSpace ℝ (Fin m)}
    {Δ : EuclideanSpace ℝ (Fin m)} :
    (∀ g, 0 ≤ ⟪tangentGens L zs g, Δ⟫_ℝ) ↔
      (∀ r, ⟪L.a r, Δ⟫_ℝ = 0) ∧
      (∀ s, ⟪L.c s, zs⟫_ℝ = L.e s → ⟪L.c s, Δ⟫_ℝ ≤ 0) ∧
      (∀ i, zs i = 0 → 0 ≤ Δ i) ∧ (∀ i, zs i = L.U i → Δ i ≤ 0) := by
  constructor
  · intro hg
    refine ⟨?_, ?_, ?_, ?_⟩
    · intro r
      have h1 : 0 ≤ ⟪L.a r, Δ⟫_ℝ := hg (Sum.inl (Sum.inl r))
      have h2 : 0 ≤ ⟪-L.a r, Δ⟫_ℝ := hg (Sum.inl (Sum.inr r))
      rw [inner_neg_left] at h2
      linarith
    · intro s hs
      have h1 : 0 ≤ ⟪if ⟪L.c s, zs⟫_ℝ = L.e s then -L.c s else 0, Δ⟫_ℝ :=
        hg (Sum.inr (Sum.inl s))
      rw [if_pos hs, inner_neg_left] at h1
      exact neg_nonneg.mp h1
    · intro i hi
      have h1 : 0 ≤ ⟪if zs i = 0 then EuclideanSpace.single i 1 else 0, Δ⟫_ℝ :=
        hg (Sum.inr (Sum.inr (Sum.inl i)))
      rw [if_pos hi, inner_euclidean_single, one_mul] at h1
      exact h1
    · intro i hi
      have h1 : 0 ≤ ⟪if zs i = L.U i then -EuclideanSpace.single i 1 else 0, Δ⟫_ℝ :=
        hg (Sum.inr (Sum.inr (Sum.inr i)))
      rw [if_pos hi, inner_neg_left, inner_euclidean_single, one_mul] at h1
      linarith
  · intro ⟨h1, h2, h3, h4⟩ g
    cases g with
    | inl g =>
        cases g with
        | inl r =>
            show 0 ≤ ⟪L.a r, Δ⟫_ℝ
            rw [h1 r]
        | inr r =>
            show 0 ≤ ⟪-L.a r, Δ⟫_ℝ
            rw [inner_neg_left, h1 r, neg_zero]
    | inr g =>
        cases g with
        | inl s =>
            show 0 ≤ ⟪if ⟪L.c s, zs⟫_ℝ = L.e s then -L.c s else 0, Δ⟫_ℝ
            by_cases hs : ⟪L.c s, zs⟫_ℝ = L.e s
            · rw [if_pos hs, inner_neg_left]
              exact neg_nonneg.mpr (h2 s hs)
            · rw [if_neg hs, inner_zero_left]
        | inr g =>
            cases g with
            | inl i =>
                show 0 ≤ ⟪if zs i = 0 then EuclideanSpace.single i 1 else 0, Δ⟫_ℝ
                by_cases hi : zs i = 0
                · rw [if_pos hi, inner_euclidean_single, one_mul]
                  exact h3 i hi
                · rw [if_neg hi, inner_zero_left]
            | inr i =>
                show 0 ≤ ⟪if zs i = L.U i then -EuclideanSpace.single i 1 else 0, Δ⟫_ℝ
                by_cases hi : zs i = L.U i
                · rw [if_pos hi, inner_neg_left, inner_euclidean_single, one_mul]
                  exact neg_nonneg.mpr (h4 i hi)
                · rw [if_neg hi, inner_zero_left]

/-- The generator sum splits into the five named parts, componentwise. -/
theorem gen_sum_split {q p m : ℕ} (L : LPData q p m) (zs : EuclideanSpace ℝ (Fin m))
    (μ₀ : ((Fin q ⊕ Fin q) ⊕ (Fin p ⊕ (Fin m ⊕ Fin m))) → ℝ) (j : Fin m) :
    (∑ g, μ₀ g • tangentGens L zs g) j
      = (∑ r, (μ₀ (Sum.inl (Sum.inl r)) - μ₀ (Sum.inl (Sum.inr r))) * (L.a r) j)
        - (∑ s, (if ⟪L.c s, zs⟫_ℝ = L.e s then μ₀ (Sum.inr (Sum.inl s)) else 0)
            * (L.c s) j)
        + (if zs j = 0 then μ₀ (Sum.inr (Sum.inr (Sum.inl j))) else 0)
        + (if zs j = L.U j then -μ₀ (Sum.inr (Sum.inr (Sum.inr j))) else 0) := by
  rw [Finset.sum_apply]
  simp only [Fintype.sum_sum_type]
  have hpart1 : (∑ r : Fin q,
      (μ₀ (Sum.inl (Sum.inl r)) • tangentGens L zs (Sum.inl (Sum.inl r))) j)
      = ∑ r, μ₀ (Sum.inl (Sum.inl r)) * (L.a r) j := by
    apply Finset.sum_congr rfl
    intro r _
    show (μ₀ (Sum.inl (Sum.inl r)) • L.a r) j = μ₀ (Sum.inl (Sum.inl r)) * (L.a r) j
    rw [Pi.smul_apply, smul_eq_mul]
  have hpart2 : (∑ r : Fin q,
      (μ₀ (Sum.inl (Sum.inr r)) • tangentGens L zs (Sum.inl (Sum.inr r))) j)
      = ∑ r, -(μ₀ (Sum.inl (Sum.inr r)) * (L.a r) j) := by
    apply Finset.sum_congr rfl
    intro r _
    show (μ₀ (Sum.inl (Sum.inr r)) • (-L.a r)) j
      = -(μ₀ (Sum.inl (Sum.inr r)) * (L.a r) j)
    rw [Pi.smul_apply, Pi.neg_apply, smul_eq_mul, mul_neg]
  have hpart3 : (∑ s : Fin p,
      (μ₀ (Sum.inr (Sum.inl s)) • tangentGens L zs (Sum.inr (Sum.inl s))) j)
      = -∑ s, (if ⟪L.c s, zs⟫_ℝ = L.e s then μ₀ (Sum.inr (Sum.inl s)) else 0)
          * (L.c s) j := by
    rw [← Finset.sum_neg_distrib]
    apply Finset.sum_congr rfl
    intro s _
    show (μ₀ (Sum.inr (Sum.inl s)) •
        (if ⟪L.c s, zs⟫_ℝ = L.e s then -L.c s else 0)) j
      = -((if ⟪L.c s, zs⟫_ℝ = L.e s then μ₀ (Sum.inr (Sum.inl s)) else 0) * (L.c s) j)
    rw [Pi.smul_apply, smul_eq_mul]
    by_cases hcond : ⟪L.c s, zs⟫_ℝ = L.e s
    · simp [hcond, Pi.neg_apply, mul_neg]
    · rw [if_neg hcond, if_neg hcond, Pi.zero_apply, mul_zero, zero_mul, neg_zero]
  have hpart4 : (∑ i : Fin m,
      (μ₀ (Sum.inr (Sum.inr (Sum.inl i))) •
        tangentGens L zs (Sum.inr (Sum.inr (Sum.inl i)))) j)
      = if zs j = 0 then μ₀ (Sum.inr (Sum.inr (Sum.inl j))) else 0 := by
    have hsingle : (∑ i : Fin m,
        (μ₀ (Sum.inr (Sum.inr (Sum.inl i))) •
          tangentGens L zs (Sum.inr (Sum.inr (Sum.inl i)))) j)
        = (μ₀ (Sum.inr (Sum.inr (Sum.inl j))) •
          tangentGens L zs (Sum.inr (Sum.inr (Sum.inl j)))) j := by
      apply Finset.sum_eq_single_of_mem j (Finset.mem_univ j)
      intro i _ hij
      by_cases hi : zs i = 0
      · show (μ₀ (Sum.inr (Sum.inr (Sum.inl i))) •
            (if zs i = 0 then EuclideanSpace.single i (1 : ℝ)
            else (0 : EuclideanSpace ℝ (Fin m)))) j = 0
        rw [if_pos hi, Pi.smul_apply, euclidean_single_of_ne (Ne.symm hij) 1,
          smul_eq_mul, mul_zero]
      · show (μ₀ (Sum.inr (Sum.inr (Sum.inl i))) •
            (if zs i = 0 then EuclideanSpace.single i (1 : ℝ)
            else (0 : EuclideanSpace ℝ (Fin m)))) j = 0
        rw [if_neg hi, Pi.smul_apply, Pi.zero_apply, smul_zero]
    rw [hsingle]
    by_cases hj : zs j = 0
    · show (μ₀ (Sum.inr (Sum.inr (Sum.inl j))) •
          (if zs j = 0 then EuclideanSpace.single j (1 : ℝ)
          else (0 : EuclideanSpace ℝ (Fin m)))) j
        = (if zs j = 0 then μ₀ (Sum.inr (Sum.inr (Sum.inl j))) else 0)
      simp [hj, Pi.smul_apply, euclidean_single_same, smul_eq_mul, mul_one]
    · show (μ₀ (Sum.inr (Sum.inr (Sum.inl j))) •
          (if zs j = 0 then EuclideanSpace.single j (1 : ℝ)
          else (0 : EuclideanSpace ℝ (Fin m)))) j
        = (if zs j = 0 then μ₀ (Sum.inr (Sum.inr (Sum.inl j))) else 0)
      simp [hj, Pi.smul_apply, Pi.zero_apply, smul_zero]
  have hpart5 : (∑ i : Fin m,
      (μ₀ (Sum.inr (Sum.inr (Sum.inr i))) •
        tangentGens L zs (Sum.inr (Sum.inr (Sum.inr i)))) j)
      = if zs j = L.U j then -μ₀ (Sum.inr (Sum.inr (Sum.inr j))) else 0 := by
    have hsingle : (∑ i : Fin m,
        (μ₀ (Sum.inr (Sum.inr (Sum.inr i))) •
          tangentGens L zs (Sum.inr (Sum.inr (Sum.inr i)))) j)
        = (μ₀ (Sum.inr (Sum.inr (Sum.inr j))) •
          tangentGens L zs (Sum.inr (Sum.inr (Sum.inr j)))) j := by
      apply Finset.sum_eq_single_of_mem j (Finset.mem_univ j)
      intro i _ hij
      by_cases hi : zs i = L.U i
      · show (μ₀ (Sum.inr (Sum.inr (Sum.inr i))) •
            (if zs i = L.U i then -EuclideanSpace.single i (1 : ℝ)
            else (0 : EuclideanSpace ℝ (Fin m)))) j = 0
        rw [if_pos hi, Pi.smul_apply, Pi.neg_apply,
          euclidean_single_of_ne (Ne.symm hij) 1, neg_zero, smul_zero]
      · show (μ₀ (Sum.inr (Sum.inr (Sum.inr i))) •
            (if zs i = L.U i then -EuclideanSpace.single i (1 : ℝ)
            else (0 : EuclideanSpace ℝ (Fin m)))) j = 0
        rw [if_neg hi, Pi.smul_apply, Pi.zero_apply, smul_zero]
    rw [hsingle]
    by_cases hj : zs j = L.U j
    · show (μ₀ (Sum.inr (Sum.inr (Sum.inr j))) •
          (if zs j = L.U j then -EuclideanSpace.single j (1 : ℝ)
          else (0 : EuclideanSpace ℝ (Fin m)))) j
        = (if zs j = L.U j then -μ₀ (Sum.inr (Sum.inr (Sum.inr j))) else 0)
      simp [hj, Pi.smul_apply, Pi.neg_apply, euclidean_single_same, smul_eq_mul,
        mul_neg, mul_one]
    · show (μ₀ (Sum.inr (Sum.inr (Sum.inr j))) •
          (if zs j = L.U j then -EuclideanSpace.single j (1 : ℝ)
          else (0 : EuclideanSpace ℝ (Fin m)))) j
        = (if zs j = L.U j then -μ₀ (Sum.inr (Sum.inr (Sum.inr j))) else 0)
      rw [if_neg hj, if_neg hj, Pi.smul_apply, Pi.zero_apply, smul_zero]
  have hpart12 : (∑ r, μ₀ (Sum.inl (Sum.inl r)) * (L.a r) j)
      + (∑ r, -(μ₀ (Sum.inl (Sum.inr r)) * (L.a r) j))
      = ∑ r, (μ₀ (Sum.inl (Sum.inl r)) - μ₀ (Sum.inl (Sum.inr r))) * (L.a r) j := by
    rw [Finset.sum_neg_distrib, ← sub_eq_add_neg, ← Finset.sum_sub_distrib]
    apply Finset.sum_congr rfl
    intro r _
    rw [sub_mul]
  rw [hpart1, hpart2, hpart3, hpart4, hpart5, hpart12]
  ring

/-- **KKT necessary conditions** for the linear program `L` at an optimal
point `zs`. -/
theorem kkt_LP {q p m : ℕ} [Nonempty (Fin m)] (L : LPData q p m)
    {zs : EuclideanSpace ℝ (Fin m)} (hfeas : L.Feasible zs)
    (hopt : ∀ z, L.Feasible z → L.Obj zs ≤ L.Obj z) :
    ∃ π : Fin q → ℝ, ∃ μ : Fin p → ℝ, ∃ α β : Fin m → ℝ,
      (∀ s, 0 ≤ μ s) ∧ (∀ i, 0 ≤ α i) ∧ (∀ i, 0 ≤ β i) ∧
      (∀ s, μ s ≠ 0 → ⟪L.c s, zs⟫_ℝ = L.e s) ∧
      (∀ i, α i ≠ 0 → zs i = 0) ∧
      (∀ i, β i ≠ 0 → zs i = L.U i) ∧
      ∀ j, L.d j = (∑ r, π r * (L.a r) j) - (∑ s, μ s * (L.c s) j) + α j - β j := by
  classical
  have hd : L.d ∈ finCone (tangentGens L zs) := by
    rw [farkas_iff (tangentGens L zs) L.d]
    intro y hy
    obtain ⟨h1, h2, h3, h4⟩ := (mem_polar_tangentGens L).mp hy
    exact obj_nonneg_on_tangent L hfeas hopt h1 h2 h3 h4
  obtain ⟨μ₀, hμ₀, hdμ₀⟩ := hd
  refine ⟨fun r => μ₀ (Sum.inl (Sum.inl r)) - μ₀ (Sum.inl (Sum.inr r)),
    fun s => if ⟪L.c s, zs⟫_ℝ = L.e s then μ₀ (Sum.inr (Sum.inl s)) else 0,
    fun i => if zs i = 0 then μ₀ (Sum.inr (Sum.inr (Sum.inl i))) else 0,
    fun i => if zs i = L.U i then μ₀ (Sum.inr (Sum.inr (Sum.inr i))) else 0,
    ?_, ?_, ?_, ?_, ?_, ?_, ?_⟩
  · intro s
    by_cases hs : ⟪L.c s, zs⟫_ℝ = L.e s
    · show 0 ≤ if ⟪L.c s, zs⟫_ℝ = L.e s then μ₀ (Sum.inr (Sum.inl s)) else 0
      rw [if_pos hs]
      exact hμ₀ _
    · show 0 ≤ if ⟪L.c s, zs⟫_ℝ = L.e s then μ₀ (Sum.inr (Sum.inl s)) else 0
      rw [if_neg hs]
  · intro i
    by_cases hi : zs i = 0
    · show 0 ≤ if zs i = 0 then μ₀ (Sum.inr (Sum.inr (Sum.inl i))) else 0
      rw [if_pos hi]
      exact hμ₀ _
    · show 0 ≤ if zs i = 0 then μ₀ (Sum.inr (Sum.inr (Sum.inl i))) else 0
      rw [if_neg hi]
  · intro i
    by_cases hi : zs i = L.U i
    · show 0 ≤ if zs i = L.U i then μ₀ (Sum.inr (Sum.inr (Sum.inr i))) else 0
      rw [if_pos hi]
      exact hμ₀ _
    · show 0 ≤ if zs i = L.U i then μ₀ (Sum.inr (Sum.inr (Sum.inr i))) else 0
      rw [if_neg hi]
  · intro s hs
    by_contra hnot
    exact hs (if_neg hnot)
  · intro i hi
    by_contra hnot
    exact hi (if_neg hnot)
  · intro i hi
    by_contra hnot
    exact hi (if_neg hnot)
  · intro j
    calc L.d j = (∑ g, μ₀ g • tangentGens L zs g) j := by rw [hdμ₀]
      _ = (∑ r, (μ₀ (Sum.inl (Sum.inl r)) - μ₀ (Sum.inl (Sum.inr r))) * (L.a r) j)
          - (∑ s, (if ⟪L.c s, zs⟫_ℝ = L.e s then μ₀ (Sum.inr (Sum.inl s)) else 0)
              * (L.c s) j)
          + (if zs j = 0 then μ₀ (Sum.inr (Sum.inr (Sum.inl j))) else 0)
          + (if zs j = L.U j then -μ₀ (Sum.inr (Sum.inr (Sum.inr j))) else 0) :=
        gen_sum_split L zs μ₀ j
      _ = (∑ r, (μ₀ (Sum.inl (Sum.inl r)) - μ₀ (Sum.inl (Sum.inr r))) * (L.a r) j)
          - (∑ s, (if ⟪L.c s, zs⟫_ℝ = L.e s then μ₀ (Sum.inr (Sum.inl s)) else 0)
              * (L.c s) j)
          + (if zs j = 0 then μ₀ (Sum.inr (Sum.inr (Sum.inl j))) else 0)
          - (if zs j = L.U j then μ₀ (Sum.inr (Sum.inr (Sum.inr j))) else 0) := by
        by_cases hU : zs j = L.U j
        · rw [if_pos hU, if_pos hU]
          simp only [sub_eq_add_neg]
        · rw [if_neg hU, if_neg hU, add_zero, sub_zero]
end KKT

end

end LagcutRepro
