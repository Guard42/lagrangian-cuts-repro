import Mathlib
import LagcutRepro.Model.Recourse
import LagcutRepro.Model.ERealExtra
import LagcutRepro.Props.Thm3

/-!
# Theorem 1: Carøe–Schultz (1999) Lagrangian duality equivalence
# (`caroe_schultz`)

Paper p.4 (Theorem 1). Encoding:

* `zD_dual S c p`: the Lagrangian dual supremum of paper eqs. (4)/(9),
  `sup { z(ℓ) : ∑ s, p s • ℓ s = 0 }` (defined via `sSup` in EReal).
* `zDconvK S c p` (from `Thm3.lean`): the convolved primal problem
  `min { c ⬝ x + ∑ s, p s * (q_s ⬝ y_s) : ∀ s, (x, y_s) ∈ K_s }`
  (in this encoding `K_s` is a convex polyhedron, i.e. the paper's
  `conv(K^s)`).
* Proof route:
  - `zD_dual ≤ zDconvK` (weak duality): for any dual-feasible `ℓ`,
    `z(ℓ) ≤ zDconvK` follows directly from `Thm3.zLambda_le_zLC`,
    `Thm3.zLC_eq_zD` and `Thm3.zDconv_eq_zDconvK`.
  - `zDconvK ≤ zD_dual` (strong duality): build the perturbed epigraph
    `pertEpi ⊆ (ι → (Fin n → ℝ)) × ℝ` of the nonanticipativity constraints
    `x_s - x = d_s`, using compactness and convexity of each `K_s` to show
    `pertEpi` is closed and convex; for any real `α < zDconvK`,
    `(0, α) ∉ pertEpi`, and `geometric_hahn_banach_point_closed` gives a
    separating functional `(μ, τ)`. The freedom in `x` yields
    `∑ s, μ s = 0` and the positive `t`-ray yields `0 ≤ τ`. In the two
    cases `τ > 0` and `τ = 0` a dual-feasible multiplier `ℓ` is
    constructed with `(α : EReal) ≤ zLambda S c p ℓ ≤ zD_dual S c p`;
    `ERealExtra.le_of_forall_coe_lt_le` closes the full equality (also
    covering the infeasible-primal case).
* Corollary `zLC_eq_zD_dual`: combining Theorem 3 with Theorem 1 completes
  `z_LC = z_D(ℓ-max)`.
-/

namespace LagcutRepro.Thm1

open Set Filter
open LagcutRepro.SIPData
open LagcutRepro.Thm3

noncomputable section

variable {ι : Type*} [Fintype ι]
variable {n m aR cR : ℕ}

/-- The Lagrangian dual bound `z_D = sup { z(ℓ) : ∑ s, p s • ℓ s = 0 }`
of paper eqs. (4)/(9). -/
def zD_dual (S : ι → SIPData n m aR cR) (c : Fin n → ℝ) (p : ι → ℝ) : EReal :=
  sSup ((fun ℓ : ι → (Fin n → ℝ) => zLambda S c p ℓ) ''
    {ℓ : ι → (Fin n → ℝ) | ∑ s, p s • ℓ s = 0})

/-- Perturbed value-function epigraph `M ⊆ (ι → (Fin n → ℝ)) × ℝ`
corresponding to the nonanticipativity constraints `x_s - x = d_s`. -/
def pertEpi (S : ι → SIPData n m aR cR) (c : Fin n → ℝ) (p : ι → ℝ) :
    Set ((ι → (Fin n → ℝ)) × ℝ) :=
  {dt | ∃ (x : Fin n → ℝ) (z : ι → (Fin n → ℝ) × (Fin m → ℝ)),
    (∀ s, z s ∈ K (S s)) ∧
    (∀ s, dt.1 s = (z s).1 - x) ∧
    (∑ s, p s * (dotV c (z s).1 + dotV (S s).q (z s).2) ≤ dt.2)}

/-- Standard coordinate decomposition of a continuous linear functional
on `((ι → (Fin n → ℝ)) × ℝ)`. -/
theorem clm_pi_prod_eq_dotV [DecidableEq ι]
    (f : ((ι → (Fin n → ℝ)) × ℝ) →L[ℝ] ℝ) (u : (ι → (Fin n → ℝ)) × ℝ) :
    f u = (∑ s : ι, dotV (fun i => f (Pi.single s (Pi.single i (1 : ℝ)), (0 : ℝ))) (u.1 s))
          + f (0, 1) * u.2 := by
  have hu_eq : u =
      (∑ s : ι, ∑ i : Fin n, u.1 s i •
        ((Pi.single s (Pi.single i (1 : ℝ)), (0 : ℝ)) : (ι → (Fin n → ℝ)) × ℝ)) +
      u.2 • ((0 : ι → (Fin n → ℝ)), (1 : ℝ)) := by
    apply Prod.ext
    · ext s j
      simp only [Prod.fst_add, Prod.fst_sum, Prod.smul_fst, Pi.add_apply, Pi.smul_apply,
        Pi.zero_apply, smul_eq_mul, mul_zero, add_zero, Finset.sum_apply]
      rw [Finset.sum_eq_single s]
      · rw [Finset.sum_eq_single j]
        · simp [Pi.single_eq_same]
        · intro i _ hij
          simp [Pi.single_eq_same, Pi.single_eq_of_ne (Ne.symm hij)]
        · intro hj; exact absurd (Finset.mem_univ j) hj
      · intro s' _ hs'
        refine Finset.sum_eq_zero fun i _ => ?_
        simp [Pi.single_eq_of_ne (Ne.symm hs')]
      · intro hs; exact absurd (Finset.mem_univ s) hs
    · simp [Prod.snd_sum]
  conv_lhs => rw [hu_eq]
  rw [map_add, map_sum, map_smul]
  congr 1
  · refine Finset.sum_congr rfl fun s _ => ?_
    rw [map_sum]
    unfold dotV
    refine Finset.sum_congr rfl fun i _ => ?_
    rw [map_smul, smul_eq_mul, mul_comm]
  · rw [smul_eq_mul, mul_comm]

/-- The perturbed epigraph `pertEpi` is convex. -/
theorem convex_pertEpi (S : ι → SIPData n m aR cR) (c : Fin n → ℝ) (p : ι → ℝ) :
    Convex ℝ (pertEpi S c p) := by
  intro dt₁ hdt₁ dt₂ hdt₂ a b ha hb hab
  obtain ⟨x₁, z₁, hz₁, hd₁, ht₁⟩ := hdt₁
  obtain ⟨x₂, z₂, hz₂, hd₂, ht₂⟩ := hdt₂
  refine ⟨a • x₁ + b • x₂, fun s => a • z₁ s + b • z₂ s,
    fun s => convex_K (S s) (hz₁ s) (hz₂ s) ha hb hab, fun s => ?_, ?_⟩
  · show a • dt₁.1 s + b • dt₂.1 s = (a • (z₁ s).1 + b • (z₂ s).1) - (a • x₁ + b • x₂)
    rw [hd₁ s, hd₂ s]
    ext i
    simp only [Pi.add_apply, Pi.sub_apply, Pi.smul_apply, smul_eq_mul]
    ring
  · have hsum_lin :
        ∑ s, p s * (dotV c (a • (z₁ s).1 + b • (z₂ s).1) +
          dotV (S s).q (a • (z₁ s).2 + b • (z₂ s).2)) =
        a * (∑ s, p s * (dotV c (z₁ s).1 + dotV (S s).q (z₁ s).2)) +
        b * (∑ s, p s * (dotV c (z₂ s).1 + dotV (S s).q (z₂ s).2)) := by
      rw [Finset.mul_sum, Finset.mul_sum, ← Finset.sum_add_distrib]
      refine Finset.sum_congr rfl fun s _ => ?_
      rw [dotV_add_right, dotV_add_right, dotV_smul_right, dotV_smul_right,
        dotV_smul_right, dotV_smul_right]
      ring
    show ∑ s, p s * (dotV c (a • (z₁ s).1 + b • (z₂ s).1) +
        dotV (S s).q (a • (z₁ s).2 + b • (z₂ s).2)) ≤ a * dt₁.2 + b * dt₂.2
    rw [hsum_lin]
    have h1 := mul_le_mul_of_nonneg_left ht₁ ha
    have h2 := mul_le_mul_of_nonneg_left ht₂ hb
    linarith

/-- When each `K_s` is bounded and the probabilities sum to one (so the
scenario set is nonempty), the perturbed epigraph `pertEpi` is closed. -/
theorem isClosed_pertEpi (S : ι → SIPData n m aR cR) (c : Fin n → ℝ) (p : ι → ℝ)
    (hpsum : ∑ s, p s = 1)
    (hbK : ∀ s, Bornology.IsBounded (K (S s) : Set ((Fin n → ℝ) × (Fin m → ℝ)))) :
    IsClosed (pertEpi S c p) := by
  have hne : Nonempty ι := by
    rcases isEmpty_or_nonempty ι with hemp | hne
    · exfalso
      have h0 : ∑ s : ι, p s = 0 := Finset.sum_eq_zero fun s _ => (hemp.false s).elim
      linarith
    · exact hne
  obtain ⟨s₀⟩ := hne
  refine IsSeqClosed.isClosed ?_
  intro u pt huM hu
  choose x z hzK hd ht using fun k => huM k
  have hpiCompact : IsCompact (Set.univ.pi fun s : ι =>
      (K (S s) : Set ((Fin n → ℝ) × (Fin m → ℝ)))) :=
    isCompact_univ_pi fun s => isCompact_K (S s) (hbK s)
  have hzPi : ∀ k, z k ∈ Set.univ.pi (fun s : ι =>
      (K (S s) : Set ((Fin n → ℝ) × (Fin m → ℝ)))) :=
    fun k s _ => hzK k s
  obtain ⟨zLim, hzLimPi, φ, hφmono, hφtend⟩ := hpiCompact.tendsto_subseq hzPi
  have hzLimK : ∀ s, zLim s ∈ K (S s) := fun s => hzLimPi s (Set.mem_univ s)
  have huφ : Filter.Tendsto (fun k => u (φ k)) Filter.atTop (nhds pt) :=
    hu.comp hφmono.tendsto_atTop
  have hd_tend : ∀ s, Filter.Tendsto (fun k => (u (φ k)).1 s) Filter.atTop (nhds (pt.1 s)) :=
    fun s => (continuous_apply s).continuousAt.tendsto.comp
      (continuous_fst.continuousAt.tendsto.comp huφ)
  have hz_tend : ∀ s, Filter.Tendsto (fun k => z (φ k) s) Filter.atTop (nhds (zLim s)) :=
    fun s => (continuous_apply s).continuousAt.tendsto.comp hφtend
  have hz1_tend : ∀ s, Filter.Tendsto (fun k => (z (φ k) s).1) Filter.atTop (nhds (zLim s).1) :=
    fun s => continuous_fst.continuousAt.tendsto.comp (hz_tend s)
  have hz2_tend : ∀ s, Filter.Tendsto (fun k => (z (φ k) s).2) Filter.atTop (nhds (zLim s).2) :=
    fun s => continuous_snd.continuousAt.tendsto.comp (hz_tend s)
  -- Recover the limit of x (φ k) using a fixed scenario s₀.
  set xLim : Fin n → ℝ := (zLim s₀).1 - pt.1 s₀ with hxLim_def
  have hx_tend : Filter.Tendsto (fun k => x (φ k)) Filter.atTop (nhds xLim) := by
    have hxeq : ∀ k, x (φ k) = (z (φ k) s₀).1 - (u (φ k)).1 s₀ := by
      intro k
      have h := hd (φ k) s₀
      ext i
      have hi := congrFun h i
      simp only [Pi.sub_apply] at hi ⊢
      linarith
    have hdiff : Filter.Tendsto (fun k => (z (φ k) s₀).1 - (u (φ k)).1 s₀)
        Filter.atTop (nhds ((zLim s₀).1 - pt.1 s₀)) :=
      (hz1_tend s₀).sub (hd_tend s₀)
    simpa [hxeq] using hdiff
  have hd_lim : ∀ s, pt.1 s = (zLim s).1 - xLim := by
    intro s
    have hdiff : Filter.Tendsto (fun k => (z (φ k) s).1 - x (φ k))
        Filter.atTop (nhds ((zLim s).1 - xLim)) :=
      (hz1_tend s).sub hx_tend
    have heq : (fun k => (u (φ k)).1 s) = (fun k => (z (φ k) s).1 - x (φ k)) :=
      funext fun k => hd (φ k) s
    have hds := hd_tend s
    rw [heq] at hds
    exact tendsto_nhds_unique hds hdiff
  -- Pass to the limit in the objective.
  have hobj_tend : Filter.Tendsto
      (fun k => ∑ s, p s * (dotV c (z (φ k) s).1 + dotV (S s).q (z (φ k) s).2))
      Filter.atTop
      (nhds (∑ s, p s * (dotV c (zLim s).1 + dotV (S s).q (zLim s).2))) := by
    refine tendsto_finset_sum Finset.univ fun s _ => ?_
    have h1 : Filter.Tendsto (fun k => dotV c (z (φ k) s).1) Filter.atTop
        (nhds (dotV c (zLim s).1)) :=
      (continuous_dotV c).continuousAt.tendsto.comp (hz1_tend s)
    have h2 : Filter.Tendsto (fun k => dotV (S s).q (z (φ k) s).2) Filter.atTop
        (nhds (dotV (S s).q (zLim s).2)) :=
      (continuous_dotV (S s).q).continuousAt.tendsto.comp (hz2_tend s)
    have hp_cst : Filter.Tendsto (fun _ : ℕ => p s) Filter.atTop (nhds (p s)) :=
      tendsto_const_nhds
    exact Filter.Tendsto.mul hp_cst (h1.add h2)
  have ht_tend : Filter.Tendsto (fun k => (u (φ k)).2) Filter.atTop (nhds pt.2) :=
    continuous_snd.continuousAt.tendsto.comp huφ
  have hle_lim : ∑ s, p s * (dotV c (zLim s).1 + dotV (S s).q (zLim s).2) ≤ pt.2 :=
    le_of_tendsto_of_tendsto hobj_tend ht_tend
      (Filter.Eventually.of_forall fun k => ht (φ k))
  exact ⟨xLim, zLim, hzLimK, hd_lim, hle_lim⟩

/-- **Theorem 1 (Carøe–Schultz 1999)**: when the scenario probabilities
are strictly positive and sum to one and each `K_s` is nonempty and
bounded, the Lagrangian dual bound
`z_D = sup { z(ℓ) : ∑ s, p s • ℓ s = 0 }` equals exactly the optimal value
of the convolved primal problem
`min { c ⬝ x + ∑ s, p s * (q_s ⬝ y_s) : ∀ s, (x, y_s) ∈ K_s }`. -/
theorem caroe_schultz (S : ι → SIPData n m aR cR) (c : Fin n → ℝ) (p : ι → ℝ)
    (hp : ∀ s, 0 < p s) (hpsum : ∑ s, p s = 1)
    (hKne : ∀ s, (K (S s) : Set ((Fin n → ℝ) × (Fin m → ℝ))).Nonempty)
    (hbK : ∀ s, Bornology.IsBounded (K (S s) : Set ((Fin n → ℝ) × (Fin m → ℝ)))) :
    zD_dual S c p = zDconvK S c p := by
  classical
  have hp0 : ∀ s, 0 ≤ p s := fun s => le_of_lt (hp s)
  apply le_antisymm
  · -- (i) Weak duality: zD_dual ≤ zDconvK (via zLambda_le_zLC +
    -- zLC_eq_zD + zDconv_eq_zDconvK).
    rw [zD_dual]
    apply sSup_le
    intro v hv
    rw [mem_image] at hv
    obtain ⟨ℓ, hℓ, rfl⟩ := hv
    have h1 := zLambda_le_zLC S c p hp0 hpsum hKne hbK ℓ hℓ
    rw [zLC_eq_zD S c p hKne hbK, zDconv_eq_zDconvK S c p hp0] at h1
    exact h1
  · -- (ii) Strong duality: zDconvK ≤ zD_dual (perturbed epigraph +
    -- Hahn-Banach separation).
    apply ERealExtra.le_of_forall_coe_lt_le
    intro α hα
    -- (0, α) ∉ pertEpi S c p.
    have hnot : ((0 : ι → (Fin n → ℝ)), α) ∉ pertEpi S c p := by
      intro hmem
      obtain ⟨x, z, hzK, hd, ht⟩ := hmem
      have hzx : ∀ s, (z s).1 = x := by
        intro s
        have h := hd s
        ext i
        have hi := congrFun h i
        simp only [Pi.zero_apply, Pi.sub_apply] at hi
        linarith
      have hwK : ∀ s, (x, (z s).2) ∈ K (S s) := fun s => by
        rw [← hzx s]; exact hzK s
      have hobj : dotV c x + ∑ s, p s * dotV (S s).q (z s).2 ≤ α := by
        have hrew : ∑ s, p s * (dotV c (z s).1 + dotV (S s).q (z s).2)
            = dotV c x + ∑ s, p s * dotV (S s).q (z s).2 := by
          have h1 : ∑ s, p s * (dotV c (z s).1 + dotV (S s).q (z s).2)
              = (∑ s, p s * dotV c x) + ∑ s, p s * dotV (S s).q (z s).2 := by
            rw [← Finset.sum_add_distrib]
            refine Finset.sum_congr rfl fun s _ => ?_
            rw [hzx s]; ring
          rw [h1, ← Finset.sum_mul, hpsum, one_mul]
        linarith
      have hle : zDconvK S c p ≤ ((α : ℝ) : EReal) :=
        le_trans (sInf_le ⟨⟨x, fun s => (z s).2⟩, hwK, rfl⟩)
          (EReal.coe_le_coe_iff.mpr hobj)
      exact absurd hle (not_le.mpr hα)
    -- Hahn-Banach separates the closed convex pertEpi from the outside
    -- point (0, α).
    obtain ⟨f, u, hfp, hfa⟩ := geometric_hahn_banach_point_closed
      (convex_pertEpi S c p) (isClosed_pertEpi S c p hpsum hbK) hnot
    set μ : ι → (Fin n → ℝ) :=
      fun s i => f (Pi.single s (Pi.single i (1 : ℝ)), (0 : ℝ)) with hμ_def
    set τ : ℝ := f (0, 1) with hτ_def
    have hf : ∀ v : (ι → (Fin n → ℝ)) × ℝ,
        f v = (∑ s : ι, dotV (μ s) (v.1 s)) + τ * v.2 :=
      fun v => clm_pi_prod_eq_dotV f v
    -- Fix a feasible point z₀ ∈ ∏ K_s and build the base point
    -- (d₀, t₀) ∈ pertEpi.
    choose z₀ hz₀ using fun s => hKne s
    set t₀ : ℝ := ∑ s, p s * (dotV c (z₀ s).1 + dotV (S s).q (z₀ s).2) with ht₀_def
    -- Property (a): ∑ s, μ s = 0 (any shift along x stays in pertEpi).
    have hμ_sum : ∑ s : ι, μ s = 0 := by
      ext i
      rw [Finset.sum_apply, Pi.zero_apply]
      by_contra hne0
      set Sμ : ℝ := ∑ s : ι, μ s i with hSμ_def
      set C0 : ℝ := (∑ s : ι, dotV (μ s) (z₀ s).1) + τ * t₀ with hC0_def
      set r : ℝ := (u - C0 - 1) / Sμ with hr_def
      -- With x = -(r • Pi.single i 1), d s = (z₀ s).1 + r • Pi.single i 1.
      set e_i : Fin n → ℝ := Pi.single i (1 : ℝ) with hei_def
      set d_r : ι → (Fin n → ℝ) := fun s => (z₀ s).1 + r • e_i
      have hmem_r : (d_r, t₀) ∈ pertEpi S c p := by
        refine ⟨-(r • e_i), z₀, hz₀, fun s => ?_, le_rfl⟩
        ext j
        simp [d_r, sub_neg_eq_add]
      have hgt : u < f (d_r, t₀) := hfa _ hmem_r
      rw [hf] at hgt
      have hval : (∑ s : ι, dotV (μ s) (d_r s)) + τ * t₀ = C0 + r * Sμ := by
        have hdot : ∀ s, dotV (μ s) (d_r s) = dotV (μ s) (z₀ s).1 + r * μ s i := by
          intro s
          show dotV (μ s) ((z₀ s).1 + r • e_i)
              = dotV (μ s) (z₀ s).1 + r * μ s i
          rw [dotV_add_right, dotV_smul_right]
          congr 1
          unfold dotV
          rw [Finset.sum_eq_single i]
          · simp [e_i, Pi.single_eq_same]
          · intro j _ hji
            simp [e_i, Pi.single_eq_of_ne hji]
          · intro hi; exact absurd (Finset.mem_univ i) hi
        have hsum_d : ∑ s : ι, dotV (μ s) (d_r s)
            = (∑ s : ι, dotV (μ s) (z₀ s).1) + r * Sμ := by
          calc ∑ s : ι, dotV (μ s) (d_r s)
              = ∑ s : ι, (dotV (μ s) (z₀ s).1 + r * μ s i) :=
                  Finset.sum_congr rfl fun s _ => hdot s
            _ = (∑ s : ι, dotV (μ s) (z₀ s).1) + ∑ s : ι, r * μ s i :=
                  Finset.sum_add_distrib
            _ = (∑ s : ι, dotV (μ s) (z₀ s).1) + r * Sμ := by
                  rw [← Finset.mul_sum]
        rw [hsum_d, hC0_def]
        ring
      rw [hval, hr_def, div_mul_cancel₀ _ hne0] at hgt
      linarith
    -- Property (b): 0 ≤ τ (moving in the positive t direction stays in
    -- pertEpi).
    have hτ0 : 0 ≤ τ := by
      by_contra hneg
      push_neg at hneg
      set C0 : ℝ := (∑ s : ι, dotV (μ s) (z₀ s).1) + τ * t₀ with hC0_def
      set M0 : ℝ := max 0 ((u - C0) / τ) with hM0_def
      set r : ℝ := M0 + 1 with hr_def
      have hr0 : 0 ≤ r := by
        have h0 : (0 : ℝ) ≤ M0 := le_max_left _ _
        linarith
      have hmem_r : ((fun s => (z₀ s).1), t₀ + r) ∈ pertEpi S c p :=
        ⟨0, z₀, hz₀, fun s => by simp, by dsimp only; linarith [ht₀_def]⟩
      have hgt : u < f ((fun s => (z₀ s).1), t₀ + r) := hfa _ hmem_r
      rw [hf] at hgt
      dsimp only at hgt
      have hrgt : (u - C0) / τ < r := by
        have hm : (u - C0) / τ ≤ M0 := le_max_right _ _
        linarith
      have hmul : τ * r < τ * ((u - C0) / τ) := mul_lt_mul_of_neg_left hrgt hneg
      rw [mul_div_cancel₀ _ (ne_of_lt hneg)] at hmul
      linarith [hC0_def]
    -- Any z ∈ ∏ K_s yields a pertEpi member with x = 0, giving
    -- u < ∑ μ_s ⬝ z_s.1 + τ ∑ p_s (c ⬝ z_s.1 + q_s ⬝ z_s.2).
    have hsep_K : ∀ z : ι → (Fin n → ℝ) × (Fin m → ℝ), (∀ s, z s ∈ K (S s)) →
        u < (∑ s, dotV (μ s) (z s).1) +
          τ * (∑ s, p s * (dotV c (z s).1 + dotV (S s).q (z s).2)) := by
      intro z hzK
      have hmem : ((fun s => (z s).1),
          ∑ s, p s * (dotV c (z s).1 + dotV (S s).q (z s).2)) ∈ pertEpi S c p :=
        ⟨0, z, hzK, fun s => by simp, le_rfl⟩
      have hgt := hfa _ hmem
      rw [hf] at hgt
      exact hgt
    -- At the outside point, f (0, α) = τ * α < u.
    have hfp' : τ * α < u := by
      rw [hf] at hfp
      simpa using hfp
    -- Case split on τ > 0 vs. τ = 0.
    rcases lt_or_eq_of_le hτ0 with hτpos | hτzero
    · -- Case 1: τ > 0; take ℓ s := (1 / (τ * p s)) • μ s.
      set ℓ : ι → (Fin n → ℝ) := fun s => (1 / (τ * p s)) • μ s with hℓ_def
      have hdual : ∑ s, p s • ℓ s = 0 := by
        have h1 : ∀ s, p s • ℓ s = (1 / τ) • μ s := by
          intro s
          rw [hℓ_def, smul_smul]
          have hpsne : p s ≠ 0 := ne_of_gt (hp s)
          have hτne : τ ≠ 0 := ne_of_gt hτpos
          have hcoef : p s * (1 / (τ * p s)) = 1 / τ := by field_simp; ring
          rw [hcoef]
        calc ∑ s, p s • ℓ s
            = ∑ s, (1 / τ) • μ s := Finset.sum_congr rfl fun s _ => h1 s
          _ = (1 / τ) • ∑ s, μ s := (Finset.smul_sum).symm
          _ = 0 := by rw [hμ_sum, smul_zero]
      -- Take an optimizer zStar s of Qbar (S s) (c + ℓ s) 1 per scenario.
      have hmin : ∀ s, ∃ zStar ∈ K (S s),
          Qbar (S s) (c + ℓ s) 1 =
            ((dotV (c + ℓ s) zStar.1 + 1 * dotV (S s).q zStar.2 : ℝ) : EReal) :=
        fun s => Qbar_exists_min (S s) (hKne s) (hbK s) (c + ℓ s) 1
      choose zStar hzStarK hzStarEq using hmin
      have hgt_z := hsep_K zStar hzStarK
      have hrewrite :
          (∑ s, dotV (μ s) (zStar s).1) +
            τ * (∑ s, p s * (dotV c (zStar s).1 + dotV (S s).q (zStar s).2)) =
          τ * (∑ s, p s * (Qbar (S s) (c + ℓ s) 1).toReal) := by
        rw [Finset.mul_sum, Finset.mul_sum, ← Finset.sum_add_distrib]
        refine Finset.sum_congr rfl fun s _ => ?_
        rw [hzStarEq s, EReal.toReal_coe, dotV_add_left, one_mul, hℓ_def, dotV_smul_left]
        have hpsne : p s ≠ 0 := ne_of_gt (hp s)
        have hτne : τ ≠ 0 := ne_of_gt hτpos
        field_simp
        ring
      rw [hrewrite] at hgt_z
      have hα_lt : α < ∑ s, p s * (Qbar (S s) (c + ℓ s) 1).toReal := by
        have hlt : τ * α < τ * (∑ s, p s * (Qbar (S s) (c + ℓ s) 1).toReal) :=
          lt_trans hfp' hgt_z
        exact (mul_lt_mul_left hτpos).mp hlt
      have hle_zL : ((α : ℝ) : EReal) ≤ zLambda S c p ℓ := by
        rw [zLambda]
        exact EReal.coe_le_coe_iff.mpr (le_of_lt hα_lt)
      exact le_trans hle_zL (le_sSup ⟨ℓ, hdual, rfl⟩)
    · -- Case 2: τ = 0, so 0 < u; along the ray ℓ_ρ s := (ρ / p s) • μ s
      -- z(ℓ_ρ) exceeds any α.
      have hupos : 0 < u := by
        rw [← hτzero, zero_mul] at hfp'
        exact hfp'
      set m₀ : ℝ := ∑ s, p s * (Qbar (S s) c 1).toReal with hm₀_def
      set M1 : ℝ := max 0 ((α - m₀) / u) with hM1_def
      set ρ : ℝ := M1 + 1 with hρ_def
      have hρpos : 0 < ρ := by
        have h0 : (0 : ℝ) ≤ M1 := le_max_left _ _
        linarith
      set ℓ : ι → (Fin n → ℝ) := fun s => (ρ / p s) • μ s with hℓ_def
      have hdual : ∑ s, p s • ℓ s = 0 := by
        have h1 : ∀ s, p s • ℓ s = ρ • μ s := by
          intro s
          rw [hℓ_def, smul_smul]
          have hpsne : p s ≠ 0 := ne_of_gt (hp s)
          rw [mul_div_cancel₀ _ hpsne]
        calc ∑ s, p s • ℓ s
            = ∑ s, ρ • μ s := Finset.sum_congr rfl fun s _ => h1 s
          _ = ρ • ∑ s, μ s := (Finset.smul_sum).symm
          _ = 0 := by rw [hμ_sum, smul_zero]
      have hmin : ∀ s, ∃ zStar ∈ K (S s),
          Qbar (S s) (c + ℓ s) 1 =
            ((dotV (c + ℓ s) zStar.1 + 1 * dotV (S s).q zStar.2 : ℝ) : EReal) :=
        fun s => Qbar_exists_min (S s) (hKne s) (hbK s) (c + ℓ s) 1
      choose zStar hzStarK hzStarEq using hmin
      have hgt_z := hsep_K zStar hzStarK
      rw [← hτzero, zero_mul, add_zero] at hgt_z
      -- Lower bound: per scenario, (c ⬝ zStar.1 + q ⬝ zStar.2) ≥
      -- (Qbar (S s) c 1).toReal.
      have hbase : m₀ ≤ ∑ s, p s * (dotV c (zStar s).1 + dotV (S s).q (zStar s).2) := by
        rw [hm₀_def]
        refine Finset.sum_le_sum fun s _ => mul_le_mul_of_nonneg_left ?_ (hp0 s)
        have hfin := Qbar_ne_top_and_ne_bot (S s) (hKne s) (hbK s) c 1
        have hle : Qbar (S s) c 1
            ≤ ((dotV c (zStar s).1 + 1 * dotV (S s).q (zStar s).2 : ℝ) : EReal) :=
          sInf_le ⟨zStar s, hzStarK s, rfl⟩
        rw [← EReal.coe_toReal hfin.1 hfin.2, one_mul] at hle
        exact EReal.coe_le_coe_iff.mp hle
      have hsplit : ∑ s, p s * (Qbar (S s) (c + ℓ s) 1).toReal =
          (∑ s, p s * (dotV c (zStar s).1 + dotV (S s).q (zStar s).2)) +
          ρ * (∑ s, dotV (μ s) (zStar s).1) := by
        rw [Finset.mul_sum, ← Finset.sum_add_distrib]
        refine Finset.sum_congr rfl fun s _ => ?_
        rw [hzStarEq s, EReal.toReal_coe, dotV_add_left, one_mul, hℓ_def, dotV_smul_left]
        have hpsne : p s ≠ 0 := ne_of_gt (hp s)
        field_simp
        ring
      have hρ_gt : (α - m₀) / u < ρ := by
        have hm : (α - m₀) / u ≤ M1 := le_max_right _ _
        linarith
      have hmul_gt : α - m₀ < ρ * u := by
        have h := (div_lt_iff₀ hupos).mp hρ_gt
        linarith
      have hρ_sum : ρ * u < ρ * (∑ s, dotV (μ s) (zStar s).1) :=
        mul_lt_mul_of_pos_left hgt_z hρpos
      have hα_lt : α < ∑ s, p s * (Qbar (S s) (c + ℓ s) 1).toReal := by
        rw [hsplit]
        linarith
      have hle_zL : ((α : ℝ) : EReal) ≤ zLambda S c p ℓ := by
        rw [zLambda]
        exact EReal.coe_le_coe_iff.mpr (le_of_lt hα_lt)
      exact le_trans hle_zL (le_sSup ⟨ℓ, hdual, rfl⟩)

/-- The convolved `zDconv` equals the Lagrangian dual bound `zD_dual`. -/
theorem zD_dual_eq_zDconv (S : ι → SIPData n m aR cR) (c : Fin n → ℝ) (p : ι → ℝ)
    (hp : ∀ s, 0 < p s) (hpsum : ∑ s, p s = 1)
    (hKne : ∀ s, (K (S s) : Set ((Fin n → ℝ) × (Fin m → ℝ))).Nonempty)
    (hbK : ∀ s, Bornology.IsBounded (K (S s) : Set ((Fin n → ℝ) × (Fin m → ℝ)))) :
    zD_dual S c p = zDconv S c p := by
  rw [caroe_schultz S c p hp hpsum hKne hbK,
    ← zDconv_eq_zDconvK S c p (fun s => le_of_lt (hp s))]

/-- Joint closure of Theorem 3 with Theorem 1: the all-Lagrangian-cuts
bound `z_LC` equals exactly the Lagrangian dual supremum
`z_D = sup { z(ℓ) : ∑ s, p s • ℓ s = 0 }`. -/
theorem zLC_eq_zD_dual (S : ι → SIPData n m aR cR) (c : Fin n → ℝ) (p : ι → ℝ)
    (hp : ∀ s, 0 < p s) (hpsum : ∑ s, p s = 1)
    (hKne : ∀ s, (K (S s) : Set ((Fin n → ℝ) × (Fin m → ℝ))).Nonempty)
    (hbK : ∀ s, Bornology.IsBounded (K (S s) : Set ((Fin n → ℝ) × (Fin m → ℝ)))) :
    zLC S c p = zD_dual S c p := by
  rw [zLC_eq_zD S c p hKne hbK, ← zD_dual_eq_zDconv S c p hp hpsum hKne hbK]

end

end LagcutRepro.Thm1
