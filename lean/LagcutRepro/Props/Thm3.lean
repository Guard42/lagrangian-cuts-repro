import Mathlib
import LagcutRepro.Model.Recourse
import LagcutRepro.Model.ERealExtra
import LagcutRepro.Props.Prop2

/-!
# Theorem 3: z_LC = z_D (convolution form)

Paper p.6-7. Encoding:

* `Us`: `U^s = {(x, θ) : ∃ y, (x, y) ∈ K_s ∧ q_s ⬝ y ≤ θ}`, i.e. the
  projection onto the `(x, θ)`-plane of the epigraph of `(q_s)⬝y` over
  `K_s`.

  - `⊆`: `Us ⊆ E` followed by the validity of eq. (13) (`valid_Qbar`).
  - `⊇`: separation via `geometric_hahn_banach_point_closed` (the point
    lies below `U_s`): the theta-component of the separating functional is
    nonnegative (`U_s` contains a theta-ray) and `u ≤ Q̄*_s(π, π0)` for
    `π0 ≥ 0`, contradicting (13) at `(π, π0)`.
* `zLC`: the bound after adding all Lagrangian cuts; `zDconv`: the
  convolution form of `z_D` (with the equivalent form `zDconv_eq_inf_K`,
  i.e. `min{c ⬝ x + Σ p_s q_s ⬝ y_s : (x, y_s) ∈ K_s ∀s}`). The constraint
  sets agree scenario-wise (`Us = Pcut`) and hence so do the infima
  (`zLC_eq_zD`).
* `zLambda_le_zLC`: the one-sided `z(ℓ) ≤ z_LC` under dual feasibility
  `Σ p_s ℓ_s = 0`. Equivalence with the ℓ-max form (Carøe–Schultz,
  Theorem 1 of the paper) is an external result.
-/

namespace LagcutRepro.SIPData

open Set Filter

noncomputable section

variable {n m aR cR : ℕ} (D : SIPData n m aR cR)

/-- `U^s`: projection onto the `(x, θ)`-plane of the epigraph of `(q_s)⬝y`
over `K_s`. -/
def Us : Set ((Fin n → ℝ) × ℝ) :=
  {p | ∃ y : Fin m → ℝ, (⟨p.1, y⟩ : (Fin n → ℝ) × (Fin m → ℝ)) ∈ K D ∧
    dotV D.q y ≤ p.2}

theorem mem_Us {p : (Fin n → ℝ) × ℝ} {y : Fin m → ℝ}
    (hK : (⟨p.1, y⟩ : (Fin n → ℝ) × (Fin m → ℝ)) ∈ K D) (hq : dotV D.q y ≤ p.2) :
    p ∈ Us D :=
  ⟨y, hK, hq⟩

theorem Us_subset_E : Us D ⊆ E D := by
  intro p hp
  obtain ⟨y, hK, hθle⟩ := hp
  refine Set.mem_setOf.mpr (le_trans ?_ (EReal.coe_le_coe_iff.mpr hθle))
  exact sInf_le ⟨y, hK, rfl⟩

theorem convex_Us : Convex ℝ (Us D) := by
  intro x₁ hx₁ x₂ hx₂ t1 t2 ht1 ht2 hab
  obtain ⟨y₁, hK₁, hθ₁⟩ := hx₁
  obtain ⟨y₂, hK₂, hθ₂⟩ := hx₂
  refine ⟨t1 • y₁ + t2 • y₂, convex_K D hK₁ hK₂ ht1 ht2 hab, ?_⟩
  have hexp : dotV D.q (t1 • y₁ + t2 • y₂)
      = t1 * dotV D.q y₁ + t2 * dotV D.q y₂ := by
    rw [dotV_add_right, dotV_smul_right, dotV_smul_right]
  rw [hexp]
  have h1 : t1 * dotV D.q y₁ ≤ t1 * x₁.2 := mul_le_mul_of_nonneg_left hθ₁ ht1
  have h2 : t2 * dotV D.q y₂ ≤ t2 * x₂.2 := mul_le_mul_of_nonneg_left hθ₂ ht2
  show t1 * dotV D.q y₁ + t2 * dotV D.q y₂ ≤ t1 * x₁.2 + t2 * x₂.2
  linarith

/-- Closedness of `U^s`: under boundedness of `K_s`, close along a
convergent subsequence of points of `K`. -/
theorem isClosed_Us (hbK : Bornology.IsBounded (K D : Set ((Fin n → ℝ) × (Fin m → ℝ)))) :
    IsClosed (Us D) := by
  refine IsSeqClosed.isClosed ?_
  intro u pt huU hu
  choose y hK hθ using fun k => huU k
  obtain ⟨a, haK, φ, hφmono, hφtend⟩ :=
    (isCompact_K D hbK).tendsto_subseq
      (x := fun k => (⟨(u k).1, y k⟩ : (Fin n → ℝ) × (Fin m → ℝ))) hK
  obtain ⟨xlim, ylim⟩ := a
  have hxfst : Filter.Tendsto (fun k => (u k).1) Filter.atTop (nhds pt.1) :=
    continuous_fst.continuousAt.tendsto.comp hu
  have hxlim2 : Filter.Tendsto (fun k => (u (φ k)).1) Filter.atTop (nhds xlim) :=
    continuous_fst.continuousAt.tendsto.comp hφtend
  have hlim1 : Filter.Tendsto (fun k => (u (φ k)).1) Filter.atTop (nhds pt.1) :=
    hxfst.comp hφmono.tendsto_atTop
  have hxeq : xlim = pt.1 := tendsto_nhds_unique hxlim2 hlim1
  have hθlim : Filter.Tendsto (fun k => (u (φ k)).2) Filter.atTop (nhds pt.2) :=
    (continuous_snd.continuousAt.tendsto.comp hu).comp hφmono.tendsto_atTop
  have hysnd : Filter.Tendsto (fun k => y (φ k)) Filter.atTop (nhds ylim) :=
    continuous_snd.continuousAt.tendsto.comp hφtend
  have hylim : Filter.Tendsto (fun k => dotV D.q (y (φ k))) Filter.atTop
      (nhds (dotV D.q ylim)) :=
    (continuous_dotV D.q).continuousAt.tendsto.comp hysnd
  have hθle : dotV D.q ylim ≤ pt.2 :=
    le_of_tendsto_of_tendsto hylim hθlim (Filter.Eventually.of_forall fun k => hθ (φ k))
  rw [hxeq] at haK
  exact mem_Us D haK hθle

theorem Us_nonempty (hKne : (K D : Set ((Fin n → ℝ) × (Fin m → ℝ))).Nonempty) :
    (Us D).Nonempty := by
  obtain ⟨z, hz⟩ := hKne
  exact ⟨⟨z.1, dotV D.q z.2⟩, mem_Us D hz le_rfl⟩

/-- Standard coordinate decomposition of a continuous linear functional on
`(Fin n → ℝ) × ℝ`. -/
theorem clm_prod_eq_dotV (f : ((Fin n → ℝ) × ℝ) →L[ℝ] ℝ) (p : (Fin n → ℝ) × ℝ) :
    f p = dotV (fun i => f (Pi.single i (1 : ℝ), (0 : ℝ))) p.1 + f (0, 1) * p.2 := by
  have hp_eq : p =
      (∑ i : Fin n, p.1 i • ((Pi.single i (1 : ℝ), (0 : ℝ)) : (Fin n → ℝ) × ℝ)) +
      p.2 • ((0 : Fin n → ℝ), (1 : ℝ)) := by
    apply Prod.ext
    · ext j
      simp [Prod.fst_sum, Finset.sum_apply, Pi.single_apply]
    · simp [Prod.snd_sum]
  conv_lhs => rw [hp_eq]
  rw [map_add, map_sum, map_smul]
  unfold dotV
  congr 1
  · refine Finset.sum_congr rfl fun i _ => ?_
    rw [map_smul, smul_eq_mul, mul_comm]
  · rw [smul_eq_mul, mul_comm]

/-- Scenario-level core equality: `U_s = P_s(ℝⁿ × ℝ₊)`. -/
theorem Us_eq_Pcut_pos
    (hKne : (K D : Set ((Fin n → ℝ) × (Fin m → ℝ))).Nonempty)
    (hbK : Bornology.IsBounded (K D : Set ((Fin n → ℝ) × (Fin m → ℝ)))) :
    Us D = Pcut D {q : (Fin n → ℝ) × ℝ | 0 ≤ q.2} := by
  apply subset_antisymm
  · -- U_s ⊆ P_s(ℝⁿ × ℝ₊): from U_s ⊆ E_s and validity of eq. (13).
    intro p hp q hq
    exact valid_Qbar D q.1 q.2 hq (Us_subset_E D hp)
  · -- P_s(ℝⁿ × ℝ₊) ⊆ U_s: separate an outside point from the closed convex
    -- set by Hahn-Banach.
    intro p hp
    by_contra hpnot
    obtain ⟨f, u, hfp, hfa⟩ :=
      geometric_hahn_banach_point_closed (convex_Us D) (isClosed_Us D hbK) hpnot
    set π : Fin n → ℝ := fun i => f (Pi.single i (1 : ℝ), (0 : ℝ)) with hπ_def
    set π0 : ℝ := f (0, 1) with hπ0_def
    have hf : ∀ a : (Fin n → ℝ) × ℝ, f a = dotV π a.1 + π0 * a.2 :=
      fun a => clm_prod_eq_dotV f a
    -- The theta-component of the separating functional must be nonnegative
    -- (U_s is unbounded in the positive theta direction).
    have hπ0 : 0 ≤ π0 := by
      by_contra hneg
      push_neg at hneg
      obtain ⟨z, hz⟩ := hKne
      set M0 : ℝ := max 0 ((u - dotV π z.1 - π0 * dotV D.q z.2) / π0) with hM0
      set t : ℝ := M0 + 1 with ht_def
      have ht0 : 0 ≤ t := by
        have h0 : (0 : ℝ) ≤ M0 := le_max_left _ _
        linarith
      have hmem : (⟨z.1, dotV D.q z.2 + t⟩ : (Fin n → ℝ) × ℝ) ∈ Us D :=
        mem_Us D hz (by dsimp only; linarith)
      have hgt : u < f (z.1, dotV D.q z.2 + t) := hfa _ hmem
      rw [hf] at hgt
      dsimp only at hgt
      have htle : (u - dotV π z.1 - π0 * dotV D.q z.2) / π0 < t := by
        have hm : (u - dotV π z.1 - π0 * dotV D.q z.2) / π0 ≤ M0 := le_max_right _ _
        linarith
      have hmul : π0 * t < π0 * ((u - dotV π z.1 - π0 * dotV D.q z.2) / π0) :=
        mul_lt_mul_of_neg_left htle hneg
      rw [mul_div_cancel₀ _ (ne_of_lt hneg)] at hmul
      linarith
    -- The separation constant u is at most Q̄*_s(π, π0).
    have huQ : ((u : ℝ) : EReal) ≤ Qbar D π π0 := by
      apply le_sInf
      intro w hw
      rw [mem_image] at hw
      obtain ⟨z, hz, rfl⟩ := hw
      have hlt : u < f (z.1, dotV D.q z.2) := hfa _ (mem_Us D hz le_rfl)
      rw [hf] at hlt
      exact EReal.coe_le_coe_iff.mpr (le_of_lt hlt)
    -- Contradiction with the cut inequality of p ∈ P_s(ℝⁿ × ℝ₊) at (π, π0).
    have hcut : Qbar D π π0 ≤ ((dotV π p.1 + π0 * p.2 : ℝ) : EReal) :=
      hp ⟨π, π0⟩ hπ0
    have hle : u ≤ dotV π p.1 + π0 * p.2 :=
      EReal.coe_le_coe_iff.mp (le_trans huQ hcut)
    rw [← hf p] at hle
    linarith

end

end LagcutRepro.SIPData

namespace LagcutRepro.Thm3

open Set
open LagcutRepro.SIPData

noncomputable section

variable {ι : Type*} [Fintype ι]
variable {n m aR cR : ℕ}

/-- `z_LC`: the bound after adding all Lagrangian cuts (each scenario
contributes `(x, θ_s) ∈ P_s(ℝⁿ × ℝ₊)`). -/
def zLC (S : ι → SIPData n m aR cR) (c : Fin n → ℝ) (p : ι → ℝ) : EReal :=
  sInf ((fun q : (Fin n → ℝ) × (ι → ℝ) =>
    ((dotV c q.1 + ∑ s, p s * q.2 s : ℝ) : EReal)) ''
    {q : (Fin n → ℝ) × (ι → ℝ) |
      ∀ s, (q.1, q.2 s) ∈ Pcut (S s) {w : (Fin n → ℝ) × ℝ | 0 ≤ w.2}})

/-- `z_D` (convolution form): `min{c ⬝ x + Σ p_s θ_s : (x, θ_s) ∈ U_s ∀s}`.
Equivalence with the ℓ-max form of Theorem 1 in the paper (Carøe–Schultz)
is an external result. -/
def zDconv (S : ι → SIPData n m aR cR) (c : Fin n → ℝ) (p : ι → ℝ) : EReal :=
  sInf ((fun q : (Fin n → ℝ) × (ι → ℝ) =>
    ((dotV c q.1 + ∑ s, p s * q.2 s : ℝ) : EReal)) ''
    {q : (Fin n → ℝ) × (ι → ℝ) | ∀ s, (q.1, q.2 s) ∈ Us (S s)})

/-- Direct `K_s` formulation of the convolution form of `z_D`:
`min{c ⬝ x + Σ p_s q_s ⬝ y_s : (x, y_s) ∈ K_s ∀s}`. -/
def zDconvK (S : ι → SIPData n m aR cR) (c : Fin n → ℝ) (p : ι → ℝ) : EReal :=
  sInf ((fun w : (Fin n → ℝ) × (ι → (Fin m → ℝ)) =>
    ((dotV c w.1 + ∑ s, p s * dotV (S s).q (w.2 s) : ℝ) : EReal)) ''
    {w : (Fin n → ℝ) × (ι → (Fin m → ℝ)) | ∀ s, (w.1, w.2 s) ∈ K (S s)})

/-- With nonnegative probabilities, `zDconv` equals `zDconvK`, the infimum
taken directly over `∏ K_s`. -/
theorem zDconv_eq_zDconvK (S : ι → SIPData n m aR cR) (c : Fin n → ℝ) (p : ι → ℝ)
    (hp : ∀ s, 0 ≤ p s) :
    zDconv S c p = zDconvK S c p := by
  apply le_antisymm
  · rw [zDconvK]
    apply le_sInf
    intro v hv
    rw [mem_image] at hv
    obtain ⟨w, hw, rfl⟩ := hv
    exact sInf_le ⟨⟨w.1, fun s => dotV (S s).q (w.2 s)⟩,
      fun s => mem_Us (S s) (hw s) le_rfl, rfl⟩
  · rw [zDconv]
    apply le_sInf
    intro v hv
    rw [mem_image] at hv
    obtain ⟨q, hq, rfl⟩ := hv
    choose y hK hθ using fun s => hq s
    have hle : zDconvK S c p
        ≤ ((dotV c q.1 + ∑ s, p s * dotV (S s).q (y s) : ℝ) : EReal) :=
      sInf_le ⟨⟨q.1, y⟩, hK, rfl⟩
    have hsum : ∑ s, p s * dotV (S s).q (y s) ≤ ∑ s, p s * q.2 s :=
      Finset.sum_le_sum fun s _ => mul_le_mul_of_nonneg_left (hθ s) (hp s)
    exact le_trans hle (EReal.coe_le_coe_iff.mpr (by linarith))

/-- **Theorem 3**: with each scenario's `K_s` nonempty and bounded,
`z_LC = z_D` (convolution form). -/
theorem zLC_eq_zD (S : ι → SIPData n m aR cR) (c : Fin n → ℝ) (p : ι → ℝ)
    (hKne : ∀ s, (K (S s) : Set ((Fin n → ℝ) × (Fin m → ℝ))).Nonempty)
    (hbK : ∀ s, Bornology.IsBounded (K (S s) : Set ((Fin n → ℝ) × (Fin m → ℝ)))) :
    zLC S c p = zDconv S c p := by
  have hset :
      {q : (Fin n → ℝ) × (ι → ℝ) |
        ∀ s, (q.1, q.2 s) ∈ Pcut (S s) {w : (Fin n → ℝ) × ℝ | 0 ≤ w.2}} =
      {q : (Fin n → ℝ) × (ι → ℝ) | ∀ s, (q.1, q.2 s) ∈ Us (S s)} := by
    ext q
    simp only [mem_setOf_eq]
    constructor
    · intro h s
      rw [Us_eq_Pcut_pos (S s) (hKne s) (hbK s)]
      exact h s
    · intro h s
      rw [← Us_eq_Pcut_pos (S s) (hKne s) (hbK s)]
      exact h s
  rw [zLC, zDconv, hset]

/-- The Lagrangian dual function `z(ℓ) = Σ p_s Q̄*_s(c + ℓ_s, 1)` of
paper eqs. (4)/(9) (each `Q̄*_s` is a finite real value when `K_s` is
nonempty and bounded). -/
def zLambda (S : ι → SIPData n m aR cR) (c : Fin n → ℝ) (p : ι → ℝ)
    (ℓ : ι → (Fin n → ℝ)) : EReal :=
  ((∑ s, p s * (Qbar (S s) (c + ℓ s) 1).toReal : ℝ) : EReal)

/-- One-sided inequality `z(ℓ) ≤ z_LC`: for every multiplier `ℓ` with the
dual-feasibility property `Σ p_s ℓ_s = 0`, the all-Lagrangian-cuts bound
`z_LC` dominates the Lagrangian dual function value `z(ℓ)`. -/
theorem zLambda_le_zLC (S : ι → SIPData n m aR cR) (c : Fin n → ℝ) (p : ι → ℝ)
    (hp : ∀ s, 0 ≤ p s) (hpsum : ∑ s, p s = 1)
    (hKne : ∀ s, (K (S s) : Set ((Fin n → ℝ) × (Fin m → ℝ))).Nonempty)
    (hbK : ∀ s, Bornology.IsBounded (K (S s) : Set ((Fin n → ℝ) × (Fin m → ℝ))))
    (ℓ : ι → (Fin n → ℝ)) (hdual : ∑ s, p s • ℓ s = 0) :
    zLambda S c p ℓ ≤ zLC S c p := by
  rw [zLC]
  apply le_sInf
  intro v hv
  rw [mem_image] at hv
  obtain ⟨q, hq, rfl⟩ := hv
  have hcons : ∀ s, (Qbar (S s) (c + ℓ s) 1).toReal ≤ dotV c q.1 + dotV (ℓ s) q.1 + q.2 s := by
    intro s
    have hcut := hq s ⟨c + ℓ s, 1⟩ (by norm_num : (0 : ℝ) ≤ 1)
    have hfin := Qbar_ne_top_and_ne_bot (S s) (hKne s) (hbK s) (c + ℓ s) 1
    rw [← EReal.coe_toReal hfin.1 hfin.2] at hcut
    have hreal := EReal.coe_le_coe_iff.mp hcut
    rw [dotV_add_left, one_mul] at hreal
    exact hreal
  have hsum_ell : ∑ s, p s * dotV (ℓ s) q.1 = 0 := by
    have h1 : ∑ s, p s * dotV (ℓ s) q.1 = dotV (∑ s, p s • ℓ s) q.1 := by
      unfold dotV
      calc ∑ s, p s * ∑ i, ℓ s i * q.1 i
          = ∑ s, ∑ i, p s * (ℓ s i * q.1 i) :=
              Finset.sum_congr rfl fun s _ => Finset.mul_sum _ _ _
        _ = ∑ i, ∑ s, p s * (ℓ s i * q.1 i) := Finset.sum_comm
        _ = ∑ i, (∑ s, p s * ℓ s i) * q.1 i := by
              refine Finset.sum_congr rfl fun i _ => ?_
              rw [Finset.sum_mul]
              exact Finset.sum_congr rfl fun s _ => by ring
        _ = ∑ i, (∑ s, p s • ℓ s) i * q.1 i := by
              refine Finset.sum_congr rfl fun i _ => ?_
              simp [Finset.sum_apply, Pi.smul_apply, smul_eq_mul]
    rw [h1, hdual, dotV_zero_left]
  have hbound : ∑ s, p s * (Qbar (S s) (c + ℓ s) 1).toReal
      ≤ ∑ s, p s * (dotV c q.1 + dotV (ℓ s) q.1 + q.2 s) :=
    Finset.sum_le_sum fun s _ => mul_le_mul_of_nonneg_left (hcons s) (hp s)
  have hsplit : ∑ s, p s * (dotV c q.1 + dotV (ℓ s) q.1 + q.2 s)
      = dotV c q.1 + ∑ s, p s * q.2 s := by
    have heq : ∑ s, p s * (dotV c q.1 + dotV (ℓ s) q.1 + q.2 s)
        = (∑ s, p s * dotV c q.1) + (∑ s, p s * dotV (ℓ s) q.1) + (∑ s, p s * q.2 s) := by
      rw [← Finset.sum_add_distrib, ← Finset.sum_add_distrib]
      exact Finset.sum_congr rfl fun s _ => by ring
    rw [heq, ← Finset.sum_mul, hpsum, one_mul, hsum_ell, add_zero]
  rw [zLambda]
  exact EReal.coe_le_coe_iff.mpr (hbound.trans_eq hsplit)

end

end LagcutRepro.Thm3
