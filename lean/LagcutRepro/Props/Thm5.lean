import Mathlib
import LagcutRepro.Model.Recourse
import LagcutRepro.Model.ERealExtra

/-!
# Theorem 5: cluster-point convergence under a statically compact `Π_s`
# and `δ`-relative-tolerance separation

Paper p.9-10. Encoding:

* `viol D p w`: violation of cut `w = (π, π0)` at point `p = (x, θ)`,
  `(Q̄*_s(π, π0)).toReal - (π ⬝ x + π0 θ)`.
* `Qbar_toReal_lipschitz`: when `K_s` is nonempty and bounded,
  `(Q̄*_s(·)).toReal` is globally Lipschitz (the constant `L ≥ 0` follows
  directly from boundedness of `K_s`; no piecewise-linear structure needed).
* `continuous_Qbar_toReal`, `tendsto_dotV`, `tendsto_viol`: continuity and
  convergence of the violations along convergent sequences, from the
  Lipschitz estimate.
* `thm5_accum`: given a statically compact `Π_s`, tolerance
  `δ ∈ [0, 1)`, a cutting-plane domination sequence and a sequence of
  `δ`-relative-tolerance approximate separations, the limit point of any
  strictly monotonically convergent subsequence lies in `P_s(Π_s)`.
* `thm5_accum_clusterPt`: equivalent wrapper stated directly with
  `MapClusterPt` (topological cluster points).
-/

namespace LagcutRepro.SIPData

open Set Filter

noncomputable section

variable {n m aR cR : ℕ} (D : SIPData n m aR cR)

/-- Violation of cut coefficients `w = (π, π0)` at the candidate point
`p = (x, θ)` (real-valued). -/
def viol (p w : (Fin n → ℝ) × ℝ) : ℝ :=
  (Qbar D w.1 w.2).toReal - (dotV w.1 p.1 + w.2 * p.2)

/-- On nonempty bounded `K_s`, `(Q̄*_s(w)).toReal` satisfies a global
Lipschitz estimate. -/
theorem Qbar_toReal_lipschitz
    (hKne : (K D : Set ((Fin n → ℝ) × (Fin m → ℝ))).Nonempty)
    (hbK : Bornology.IsBounded (K D : Set ((Fin n → ℝ) × (Fin m → ℝ)))) :
    ∃ L : ℝ, 0 ≤ L ∧ ∀ w₁ w₂ : (Fin n → ℝ) × ℝ,
      |(Qbar D w₁.1 w₁.2).toReal - (Qbar D w₂.1 w₂.2).toReal| ≤ L * dist w₁ w₂ := by
  obtain ⟨R₀, hR₀⟩ := (Metric.isBounded_iff_subset_closedBall
    (0 : (Fin n → ℝ) × (Fin m → ℝ))).mp hbK
  set R : ℝ := max R₀ 0 with hR_def
  have hR0 : 0 ≤ R := le_max_right _ _
  have hboundZ : ∀ z ∈ K D,
      (∀ i : Fin n, |z.1 i| ≤ R) ∧ (∀ j : Fin m, |z.2 j| ≤ R) := by
    intro z hz
    have hdist : dist z (0 : (Fin n → ℝ) × (Fin m → ℝ)) ≤ R :=
      le_trans (Metric.mem_closedBall.mp (hR₀ hz)) (le_max_left _ _)
    rw [Prod.dist_eq] at hdist
    have h1 : dist z.1 (0 : Fin n → ℝ) ≤ R := le_trans (le_max_left _ _) hdist
    have h2 : dist z.2 (0 : Fin m → ℝ) ≤ R := le_trans (le_max_right _ _) hdist
    refine ⟨fun i => ?_, fun j => ?_⟩
    · have hi : dist (z.1 i) (0 : ℝ) ≤ dist z.1 (0 : Fin n → ℝ) := dist_le_pi_dist z.1 0 i
      simpa [Real.dist_eq] using le_trans hi h1
    · have hj : dist (z.2 j) (0 : ℝ) ≤ dist z.2 (0 : Fin m → ℝ) := dist_le_pi_dist z.2 0 j
      simpa [Real.dist_eq] using le_trans hj h2
  set L : ℝ := (n : ℝ) * R + R * (∑ j : Fin m, |D.q j|) with hL_def
  have hqsum_nonneg : 0 ≤ ∑ j : Fin m, |D.q j| :=
    Finset.sum_nonneg fun j _ => abs_nonneg _
  have hL0 : 0 ≤ L := by positivity
  -- One-sided estimate first: (Qbar w₁).toReal ≤ (Qbar w₂).toReal +
  -- L * dist w₁ w₂.
  have hside : ∀ w₁ w₂ : (Fin n → ℝ) × ℝ,
      (Qbar D w₁.1 w₁.2).toReal ≤ (Qbar D w₂.1 w₂.2).toReal + L * dist w₁ w₂ := by
    intro w₁ w₂
    obtain ⟨z₂, hz₂, hEq₂⟩ := Qbar_exists_min D hKne hbK w₂.1 w₂.2
    have hQ₂ : (Qbar D w₂.1 w₂.2).toReal = dotV w₂.1 z₂.1 + w₂.2 * dotV D.q z₂.2 := by
      rw [hEq₂, EReal.toReal_coe]
    have hfin₁ := Qbar_ne_top_and_ne_bot D hKne hbK w₁.1 w₁.2
    have hQ₁_le : (Qbar D w₁.1 w₁.2).toReal ≤ dotV w₁.1 z₂.1 + w₁.2 * dotV D.q z₂.2 := by
      have hmem : Qbar D w₁.1 w₁.2 ≤ ((dotV w₁.1 z₂.1 + w₁.2 * dotV D.q z₂.2 : ℝ) : EReal) :=
        sInf_le ⟨z₂, hz₂, rfl⟩
      rw [← EReal.coe_toReal hfin₁.1 hfin₁.2] at hmem
      exact EReal.coe_le_coe_iff.mp hmem
    -- Coordinatewise estimate |dotV w₁.1 z₂.1 - dotV w₂.1 z₂.1| ≤
    -- (n * R) * dist w₁ w₂.
    have hdw1 : ∀ i : Fin n, |w₁.1 i - w₂.1 i| ≤ dist w₁ w₂ := by
      intro i
      have hi : dist (w₁.1 i) (w₂.1 i) ≤ dist w₁.1 w₂.1 := dist_le_pi_dist w₁.1 w₂.1 i
      have hp : dist w₁.1 w₂.1 ≤ dist w₁ w₂ := by
        rw [Prod.dist_eq]; exact le_max_left _ _
      simpa [Real.dist_eq] using le_trans hi hp
    have hdw2 : |w₁.2 - w₂.2| ≤ dist w₁ w₂ := by
      have hp : dist w₁.2 w₂.2 ≤ dist w₁ w₂ := by
        rw [Prod.dist_eq]; exact le_max_right _ _
      simpa [Real.dist_eq] using hp
    have hzbound := hboundZ z₂ hz₂
    have hdotx : dotV w₁.1 z₂.1 - dotV w₂.1 z₂.1 ≤ ((n : ℝ) * R) * dist w₁ w₂ := by
      have hdiff : dotV w₁.1 z₂.1 - dotV w₂.1 z₂.1 = ∑ i : Fin n, (w₁.1 i - w₂.1 i) * z₂.1 i := by
        unfold dotV
        rw [← Finset.sum_sub_distrib]
        exact Finset.sum_congr rfl fun i _ => by ring
      rw [hdiff]
      calc ∑ i : Fin n, (w₁.1 i - w₂.1 i) * z₂.1 i
          ≤ ∑ i : Fin n, |(w₁.1 i - w₂.1 i) * z₂.1 i| :=
              Finset.sum_le_sum fun i _ => le_abs_self _
        _ = ∑ i : Fin n, |w₁.1 i - w₂.1 i| * |z₂.1 i| :=
              Finset.sum_congr rfl fun i _ => abs_mul _ _
        _ ≤ ∑ _i : Fin n, dist w₁ w₂ * R :=
              Finset.sum_le_sum fun i _ =>
                mul_le_mul (hdw1 i) (hzbound.1 i) (abs_nonneg _) dist_nonneg
        _ = ((n : ℝ) * R) * dist w₁ w₂ := by
              simp [Finset.sum_const, Finset.card_univ, Fintype.card_fin, nsmul_eq_mul]
              ring
    have hdotq : |dotV D.q z₂.2| ≤ R * ∑ j : Fin m, |D.q j| := by
      unfold dotV
      calc |∑ j : Fin m, D.q j * z₂.2 j|
          ≤ ∑ j : Fin m, |D.q j * z₂.2 j| := Finset.abs_sum_le_sum_abs _ _
        _ = ∑ j : Fin m, |D.q j| * |z₂.2 j| :=
              Finset.sum_congr rfl fun j _ => abs_mul _ _
        _ ≤ ∑ j : Fin m, |D.q j| * R :=
              Finset.sum_le_sum fun j _ =>
                mul_le_mul_of_nonneg_left (hzbound.2 j) (abs_nonneg _)
        _ = R * ∑ j : Fin m, |D.q j| := by
              rw [← Finset.sum_mul, mul_comm]
    have hterm2 : (w₁.2 - w₂.2) * dotV D.q z₂.2
        ≤ (R * ∑ j : Fin m, |D.q j|) * dist w₁ w₂ := by
      calc (w₁.2 - w₂.2) * dotV D.q z₂.2
          ≤ |(w₁.2 - w₂.2) * dotV D.q z₂.2| := le_abs_self _
        _ = |w₁.2 - w₂.2| * |dotV D.q z₂.2| := abs_mul _ _
        _ ≤ dist w₁ w₂ * (R * ∑ j : Fin m, |D.q j|) :=
              mul_le_mul hdw2 hdotq (abs_nonneg _) dist_nonneg
        _ = (R * ∑ j : Fin m, |D.q j|) * dist w₁ w₂ := mul_comm _ _
    rw [hQ₂, hL_def]
    linarith
  refine ⟨L, hL0, fun w₁ w₂ => abs_sub_le_iff.mpr ⟨?_, ?_⟩⟩
  · linarith [hside w₁ w₂]
  · have hsym := hside w₂ w₁
    rw [dist_comm] at hsym
    linarith

/-- On nonempty bounded `K_s`, `(Q̄*_s(·)).toReal` is continuous. -/
theorem continuous_Qbar_toReal
    (hKne : (K D : Set ((Fin n → ℝ) × (Fin m → ℝ))).Nonempty)
    (hbK : Bornology.IsBounded (K D : Set ((Fin n → ℝ) × (Fin m → ℝ)))) :
    Continuous (fun w : (Fin n → ℝ) × ℝ => (Qbar D w.1 w.2).toReal) := by
  obtain ⟨L, hL0, hLip⟩ := Qbar_toReal_lipschitz D hKne hbK
  rw [Metric.continuous_iff]
  intro w₀ ε hε
  refine ⟨ε / (L + 1), div_pos hε (by linarith), fun w hw => ?_⟩
  rw [Real.dist_eq]
  have h1 := hLip w w₀
  have h2 : L * dist w w₀ ≤ (L + 1) * dist w w₀ :=
    mul_le_mul_of_nonneg_right (by linarith) dist_nonneg
  have h3 : (L + 1) * dist w w₀ < ε := by
    have hL1 : (0 : ℝ) < L + 1 := by linarith
    have := (lt_div_iff₀ hL1).mp hw
    linarith
  linarith

/-- Pointwise convergence is preserved by the dot product in both
sequence arguments. -/
theorem tendsto_dotV {u v : ℕ → (Fin n → ℝ)} {u₀ v₀ : Fin n → ℝ}
    (hu : Filter.Tendsto u Filter.atTop (nhds u₀))
    (hv : Filter.Tendsto v Filter.atTop (nhds v₀)) :
    Filter.Tendsto (fun k => dotV (u k) (v k)) Filter.atTop (nhds (dotV u₀ v₀)) := by
  unfold dotV
  refine tendsto_finset_sum Finset.univ fun i _ => ?_
  have hui : Filter.Tendsto (fun k => u k i) Filter.atTop (nhds (u₀ i)) :=
    (continuous_apply i).continuousAt.tendsto.comp hu
  have hvi : Filter.Tendsto (fun k => v k i) Filter.atTop (nhds (v₀ i)) :=
    (continuous_apply i).continuousAt.tendsto.comp hv
  exact hui.mul hvi

/-- On nonempty bounded `K_s`, the violation `viol D (p k) (w k)` converges
along convergent sequences to `viol D p₀ w₀`. -/
theorem tendsto_viol
    (hKne : (K D : Set ((Fin n → ℝ) × (Fin m → ℝ))).Nonempty)
    (hbK : Bornology.IsBounded (K D : Set ((Fin n → ℝ) × (Fin m → ℝ))))
    {ps ws : ℕ → (Fin n → ℝ) × ℝ} {p₀ w₀ : (Fin n → ℝ) × ℝ}
    (hp : Filter.Tendsto ps Filter.atTop (nhds p₀))
    (hw : Filter.Tendsto ws Filter.atTop (nhds w₀)) :
    Filter.Tendsto (fun k => viol D (ps k) (ws k)) Filter.atTop (nhds (viol D p₀ w₀)) := by
  unfold viol
  have hQ : Filter.Tendsto (fun k => (Qbar D (ws k).1 (ws k).2).toReal)
      Filter.atTop (nhds (Qbar D w₀.1 w₀.2).toReal) :=
    (continuous_Qbar_toReal D hKne hbK).continuousAt.tendsto.comp hw
  have hp1 : Filter.Tendsto (fun k => (ps k).1) Filter.atTop (nhds p₀.1) :=
    continuous_fst.continuousAt.tendsto.comp hp
  have hp2 : Filter.Tendsto (fun k => (ps k).2) Filter.atTop (nhds p₀.2) :=
    continuous_snd.continuousAt.tendsto.comp hp
  have hw1 : Filter.Tendsto (fun k => (ws k).1) Filter.atTop (nhds w₀.1) :=
    continuous_fst.continuousAt.tendsto.comp hw
  have hw2 : Filter.Tendsto (fun k => (ws k).2) Filter.atTop (nhds w₀.2) :=
    continuous_snd.continuousAt.tendsto.comp hw
  exact hQ.sub ((tendsto_dotV hw1 hp1).add (hw2.mul hp2))

/-- **Theorem 5** (subsequence cluster-point form): under a statically
compact `Π_s`, relative tolerance `δ ∈ [0, 1)`, accumulated cutting-plane
domination (`hcut`) and `δ`-approximate separation (`hsep`), every cluster
point `pStar` of the iterate sequence `pt` (witnessed by a strictly
monotone convergent subsequence `φ`) belongs to `P_s(Π_s)`. -/
theorem thm5_accum
    (hKne : (K D : Set ((Fin n → ℝ) × (Fin m → ℝ))).Nonempty)
    (hbK : Bornology.IsBounded (K D : Set ((Fin n → ℝ) × (Fin m → ℝ))))
    (PiSet : Set ((Fin n → ℝ) × ℝ)) (hPiCompact : IsCompact PiSet)
    {δ : ℝ} (_hδ0 : 0 ≤ δ) (hδ1 : δ < 1)
    (pt q : ℕ → (Fin n → ℝ) × ℝ)
    (hqMem : ∀ t, q t ∈ PiSet)
    (hcut : ∀ t k, t < k →
      Qbar D (q t).1 (q t).2 ≤ ((dotV (q t).1 (pt k).1 + (q t).2 * (pt k).2 : ℝ) : EReal))
    (hsep : ∀ t, ∀ w ∈ PiSet, (1 - δ) * viol D (pt t) w ≤ viol D (pt t) (q t))
    (pStar : (Fin n → ℝ) × ℝ)
    (φ : ℕ → ℕ) (hφ : StrictMono φ)
    (hpt : Filter.Tendsto (pt ∘ φ) Filter.atTop (nhds pStar)) :
    pStar ∈ Pcut D PiSet := by
  -- Proof by contradiction following the structure of paper p.10.
  by_contra hnot
  simp only [Pcut, Set.mem_setOf_eq, not_forall] at hnot
  obtain ⟨wStar, hwStar, hgtE⟩ := hnot
  push_neg at hgtE
  have hfinW := Qbar_ne_top_and_ne_bot D hKne hbK wStar.1 wStar.2
  have hε : 0 < viol D pStar wStar := by
    unfold viol
    rw [← EReal.coe_toReal hfinW.1 hfinW.2] at hgtE
    have hgtR := EReal.coe_lt_coe_iff.mp hgtE
    linarith
  -- By compactness of Π_s, extract a convergent subsequence of q ∘ φ.
  obtain ⟨qLim, _hqLim, ψ, hψ, hqLimTend⟩ :=
    hPiCompact.tendsto_subseq (x := fun k => q (φ k)) (fun k => hqMem (φ k))
  set σ : ℕ → ℕ := φ ∘ ψ with hσ_def
  have hσ : StrictMono σ := hφ.comp hψ
  have hptσ : Filter.Tendsto (fun k => pt (σ k)) Filter.atTop (nhds pStar) :=
    hpt.comp hψ.tendsto_atTop
  have hptσ1 : Filter.Tendsto (fun k => pt (σ (k + 1))) Filter.atTop (nhds pStar) :=
    hptσ.comp (tendsto_add_atTop_nat 1)
  have hqσ : Filter.Tendsto (fun k => q (σ k)) Filter.atTop (nhds qLim) := hqLimTend
  -- 1. Cutting-plane domination: σ k < σ (k + 1) gives
  -- viol D (pt (σ (k + 1))) (q (σ k)) ≤ 0; passing to the limit gives
  -- viol D pStar qLim ≤ 0.
  have hviol_le0 : ∀ k, viol D (pt (σ (k + 1))) (q (σ k)) ≤ 0 := by
    intro k
    have hlt : σ k < σ (k + 1) := hσ (Nat.lt_succ_self k)
    have hc := hcut (σ k) (σ (k + 1)) hlt
    have hfin := Qbar_ne_top_and_ne_bot D hKne hbK (q (σ k)).1 (q (σ k)).2
    rw [← EReal.coe_toReal hfin.1 hfin.2] at hc
    have hR := EReal.coe_le_coe_iff.mp hc
    unfold viol
    linarith
  have hlim_next : Filter.Tendsto (fun k => viol D (pt (σ (k + 1))) (q (σ k)))
      Filter.atTop (nhds (viol D pStar qLim)) :=
    tendsto_viol D hKne hbK hptσ1 hqσ
  have hqLim_le0 : viol D pStar qLim ≤ 0 :=
    le_of_tendsto hlim_next (Filter.Eventually.of_forall hviol_le0)
  -- 2. δ-relative-tolerance approximate separation: (1 - δ) * viol D
  -- (pt (σ k)) wStar ≤ viol D (pt (σ k)) (q (σ k)); pass to the limit.
  have hlim_cur : Filter.Tendsto (fun k => viol D (pt (σ k)) (q (σ k)))
      Filter.atTop (nhds (viol D pStar qLim)) :=
    tendsto_viol D hKne hbK hptσ hqσ
  have hwConst : Filter.Tendsto (fun _ : ℕ => wStar) Filter.atTop (nhds wStar) :=
    tendsto_const_nhds
  have hlim_w : Filter.Tendsto (fun k => viol D (pt (σ k)) wStar)
      Filter.atTop (nhds (viol D pStar wStar)) :=
    tendsto_viol D hKne hbK hptσ hwConst
  have hcstδ : Filter.Tendsto (fun _ : ℕ => (1 - δ : ℝ)) Filter.atTop (nhds (1 - δ)) :=
    tendsto_const_nhds
  have hlim_lhs : Filter.Tendsto (fun k => (1 - δ) * viol D (pt (σ k)) wStar)
      Filter.atTop (nhds ((1 - δ) * viol D pStar wStar)) :=
    Filter.Tendsto.mul hcstδ hlim_w
  have hle_lim : (1 - δ) * viol D pStar wStar ≤ viol D pStar qLim :=
    le_of_tendsto_of_tendsto hlim_lhs hlim_cur
      (Filter.Eventually.of_forall fun k => hsep (σ k) wStar hwStar)
  have hpos_prod : 0 < (1 - δ) * viol D pStar wStar :=
    mul_pos (by linarith) hε
  linarith

/-- Bridge lemma between `MapClusterPt` in a metric space and a strictly
monotone convergent subsequence. -/
theorem exists_strictMono_tendsto_of_mapClusterPt {α : Type*} [PseudoMetricSpace α]
    {u : ℕ → α} {a : α} (h : MapClusterPt a Filter.atTop u) :
    ∃ φ : ℕ → ℕ, StrictMono φ ∧ Filter.Tendsto (u ∘ φ) Filter.atTop (nhds a) := by
  have hfreq : ∀ (k N : ℕ), ∃ n ≥ N, dist (u n) a < (1 : ℝ) / ((k : ℝ) + 1) := by
    intro k N
    have hball : Metric.ball a ((1 : ℝ) / ((k : ℝ) + 1)) ∈ nhds a :=
      Metric.ball_mem_nhds a (by positivity)
    have hf : ∃ᶠ n in Filter.atTop, u n ∈ Metric.ball a ((1 : ℝ) / ((k : ℝ) + 1)) :=
      (mapClusterPt_iff.mp h) (Metric.ball a ((1 : ℝ) / ((k : ℝ) + 1))) hball
    obtain ⟨n, hnN, hnb⟩ := Filter.frequently_atTop.mp hf N
    exact ⟨n, hnN, Metric.mem_ball.mp hnb⟩
  -- Recursively construct a strictly monotone subsequence.
  let build : ℕ → ℕ := Nat.rec
    (Classical.choose (hfreq 0 0))
    (fun k prev => Classical.choose (hfreq (k + 1) (prev + 1)))
  have hbuild_spec : ∀ k, dist (u (build k)) a < (1 : ℝ) / ((k : ℝ) + 1) := by
    intro k
    cases k with
    | zero => exact (Classical.choose_spec (hfreq 0 0)).2
    | succ k => exact (Classical.choose_spec (hfreq (k + 1) (build k + 1))).2
  have hbuild_step : ∀ k, build k < build (k + 1) := by
    intro k
    have hge : build k + 1 ≤ build (k + 1) :=
      (Classical.choose_spec (hfreq (k + 1) (build k + 1))).1
    omega
  refine ⟨build, strictMono_nat_of_lt_succ hbuild_step, ?_⟩
  rw [Metric.tendsto_atTop]
  intro ε hε
  obtain ⟨N, hN⟩ := exists_nat_gt (1 / ε)
  refine ⟨N, fun k hk => ?_⟩
  have h1 : (1 : ℝ) / ((k : ℝ) + 1) < ε := by
    have hpos : (0 : ℝ) < (k : ℝ) + 1 := by positivity
    rw [div_lt_iff₀ hpos]
    have hkR : (N : ℝ) ≤ (k : ℝ) := Nat.cast_le.mpr hk
    have hlt : 1 / ε < (k : ℝ) + 1 := by linarith
    have := (div_lt_iff₀ hε).mp hlt
    linarith
  exact lt_trans (hbuild_spec k) h1

/-- **Theorem 5** (topological `MapClusterPt` version): under a statically
compact `Π_s` and `δ ∈ [0, 1)` relative-tolerance separation, every
cluster point of `pt` belongs to `P_s(Π_s)`. -/
theorem thm5_accum_clusterPt
    (hKne : (K D : Set ((Fin n → ℝ) × (Fin m → ℝ))).Nonempty)
    (hbK : Bornology.IsBounded (K D : Set ((Fin n → ℝ) × (Fin m → ℝ))))
    (PiSet : Set ((Fin n → ℝ) × ℝ)) (hPiCompact : IsCompact PiSet)
    {δ : ℝ} (hδ0 : 0 ≤ δ) (hδ1 : δ < 1)
    (pt q : ℕ → (Fin n → ℝ) × ℝ)
    (hqMem : ∀ t, q t ∈ PiSet)
    (hcut : ∀ t k, t < k →
      Qbar D (q t).1 (q t).2 ≤ ((dotV (q t).1 (pt k).1 + (q t).2 * (pt k).2 : ℝ) : EReal))
    (hsep : ∀ t, ∀ w ∈ PiSet, (1 - δ) * viol D (pt t) w ≤ viol D (pt t) (q t))
    (pStar : (Fin n → ℝ) × ℝ)
    (hcluster : MapClusterPt pStar Filter.atTop pt) :
    pStar ∈ Pcut D PiSet := by
  obtain ⟨φ, hφ, hpt⟩ := exists_strictMono_tendsto_of_mapClusterPt hcluster
  exact thm5_accum D hKne hbK PiSet hPiCompact hδ0 hδ1 pt q hqMem hcut hsep pStar φ hφ hpt

end

end LagcutRepro.SIPData
