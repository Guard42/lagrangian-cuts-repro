import Mathlib
import LagcutRepro.Model.Data
import LagcutRepro.Model.ERealExtra

/-!
# Value functions: Q_s, Q̄*_s (paper eq. (12)), the cut sets E_s and P_s(Π_s)

* `Qsec`: the second-stage cost `Q_s(x) = min{q ⬝ y : (x, y) ∈ K_s}`,
  realized as the infimum (in EReal) over the slice; when the slice is
  empty (infeasible resource level) the value is `⊤`.
* `Qbar`: eq. (12) of the paper, `Q̄*_s(π, π0) = min{π ⬝ x + π0 q ⬝ y :
  (x, y) ∈ K_s}`.
* `valid_Qbar`: validity of eq. (13) -- for any `(π, π0) ∈ ℝⁿ × ℝ₊` and
  `(x̄, θ) ∈ E_s`, `π ⬝ x̄ + π0 θ ≥ Q̄*_s(π, π0)`.
* `pos_hom_Qbar`: positive homogeneity of `Q̄*_s`.
* `Qbar_le_of_tendsto_at_zero`: lower semicontinuity control of the value
  function in the `π0 → 0+` direction (the step for which the paper's
  Prop 2 cites Rockafellar 7.1; here proved from compactness under the
  boundedness of `K_s`).
-/

namespace LagcutRepro.SIPData

open Set Filter

noncomputable section

variable {n m aR cR : ℕ} (D : SIPData n m aR cR)

/-- The second-stage cost `Q_s(x)`: the infimum of `q ⬝ y` over the slice
`{y | (x, y) ∈ K_s}`. -/
def Qsec (x : Fin n → ℝ) : EReal :=
  sInf ((fun y : Fin m → ℝ => ((dotV D.q y : ℝ) : EReal)) '' {y : Fin m → ℝ | (x, y) ∈ D.K})

/-- Eq. (12) of the paper: `Q̄*_s(π, π0) = min{π ⬝ x + π0 q ⬝ y :
(x, y) ∈ K_s}`. -/
def Qbar (π : Fin n → ℝ) (π0 : ℝ) : EReal :=
  sInf ((fun z : (Fin n → ℝ) × (Fin m → ℝ) =>
    ((dotV π z.1 + π0 * dotV D.q z.2 : ℝ) : EReal)) '' D.K)

/-- The graph `E_s` of the Benders model (polyhedral version of paper
eq. (5)). -/
def E : Set ((Fin n → ℝ) × ℝ) :=
  {p | Qsec D p.1 ≤ ((p.2 : ℝ) : EReal)}

/-- `P_s(Π_s)`: all Lagrangian cuts whose coefficients lie in `Π_s`
(notation preceding paper eq. (13)). -/
def Pcut (PiSet : Set ((Fin n → ℝ) × ℝ)) : Set ((Fin n → ℝ) × ℝ) :=
  {p | ∀ q ∈ PiSet, Qbar D q.1 q.2 ≤ ((dotV q.1 p.1 + q.2 * p.2 : ℝ) : EReal)}

/-- When the slice is empty, `Q_s = ⊤` (infeasible resource level). -/
theorem Qsec_eq_top_of_slice_empty {x : Fin n → ℝ}
    (hno : ∀ y, (x, y) ∉ K D) : Qsec D x = (⊤ : EReal) := by
  have hempty : {y : Fin m → ℝ | (x, y) ∈ K D} = (∅ : Set (Fin m → ℝ)) :=
    Set.eq_empty_iff_forall_not_mem.mpr hno
  rw [Qsec, hempty, image_empty, sInf_empty]

/-- Validity of eq. (13): for `(π, π0) ∈ ℝⁿ × ℝ₊` the inequality
`π ⬝ x + π0 θ ≥ Q̄*_s(π, π0)` is valid over `E_s`. -/
theorem valid_Qbar (π : Fin n → ℝ) (π0 : ℝ) (hπ0 : 0 ≤ π0)
    {p : (Fin n → ℝ) × ℝ} (hp : p ∈ E D) :
    Qbar D π π0 ≤ ((dotV π p.1 + π0 * p.2 : ℝ) : EReal) := by
  classical
  -- Membership unfolds to Q_s(p.1) ≤ θ.
  have hpE : Qsec D p.1 ≤ ((p.2 : ℝ) : EReal) := hp
  -- Step one: feasibility of the resource level gives y₀ with (p.1, y₀) ∈ K.
  obtain ⟨y₀, hy₀⟩ : ∃ y₀, (p.1, y₀) ∈ K D := by
    by_contra hno
    push_neg at hno
    rw [Qsec_eq_top_of_slice_empty D hno] at hpE
    exact absurd hpE (not_le.mpr (EReal.coe_lt_top p.2))
  rcases lt_or_eq_of_le hπ0 with hpos | h0
  · -- Case π0 > 0: the slice infimum is controlled by a shift and scale.
    have hstep1 : sInf ((fun v => ((dotV π p.1 : ℝ) : EReal) + (π0 : EReal) * v) ''
        ((fun y : Fin m → ℝ => ((dotV D.q y : ℝ) : EReal)) '' {y : Fin m → ℝ | (p.1, y) ∈ K D}))
        ≤ ((dotV π p.1 + π0 * p.2 : ℝ) : EReal) := by
      rw [show ((dotV π p.1 + π0 * p.2 : ℝ) : EReal)
          = ((dotV π p.1 : ℝ) : EReal) + (π0 : EReal) * ((p.2 : ℝ) : EReal) from by
        rw [EReal.coe_add, EReal.coe_mul]]
      exact ERealExtra.sInf_image_shift_scale_le hpos
        ⟨EReal.coe_ne_top p.2, EReal.coe_ne_bot p.2⟩ hpE
    have hstep2 : Qbar D π π0
        ≤ sInf ((fun v => ((dotV π p.1 : ℝ) : EReal) + (π0 : EReal) * v) ''
          ((fun y : Fin m → ℝ => ((dotV D.q y : ℝ) : EReal)) '' {y | (p.1, y) ∈ K D})) := by
      apply le_sInf
      intro v hv
      rw [mem_image] at hv
      obtain ⟨y', hy', rfl⟩ := hv
      rw [mem_image] at hy'
      obtain ⟨y, hy, rfl⟩ := hy'
      have hmem : Qbar D π π0 ≤ ((dotV π p.1 + π0 * dotV D.q y : ℝ) : EReal) :=
        sInf_le ⟨(p.1, y), hy, rfl⟩
      rw [show ((dotV π p.1 + π0 * dotV D.q y : ℝ) : EReal)
          = ((dotV π p.1 : ℝ) : EReal) + (π0 : EReal) * ((dotV D.q y : ℝ) : EReal) from by
        rw [EReal.coe_add, EReal.coe_mul]] at hmem
      exact hmem
    exact le_trans hstep2 hstep1
  · -- Case π0 = 0: the objective is independent of y; use y₀ directly.
    subst h0
    have h1 : Qbar D π 0 ≤ ((dotV π p.1 + 0 * dotV D.q y₀ : ℝ) : EReal) :=
      sInf_le ⟨(p.1, y₀), hy₀, rfl⟩
    rw [show (dotV π p.1 + 0 * dotV D.q y₀ : ℝ) = dotV π p.1 from by ring] at h1
    rw [show (dotV π p.1 + 0 * p.2 : ℝ) = dotV π p.1 from by ring]
    exact h1

/-- Positive homogeneity: `Q̄*_s(ρπ, ρπ0) = ρ · Q̄*_s(π, π0)` for `ρ > 0`. -/
theorem pos_hom_Qbar (π : Fin n → ℝ) (π0 : ℝ) {ρ : ℝ} (hρ : 0 < ρ) :
    Qbar D (ρ • π) (ρ * π0) = ((ρ : ℝ) : EReal) * Qbar D π π0 := by
  rw [Qbar, Qbar, ← ERealExtra.sInf_image_mul_coe_pos
    (f := fun z : (Fin n → ℝ) × (Fin m → ℝ) =>
      ((dotV π z.1 + π0 * dotV D.q z.2 : ℝ) : EReal))
    (s := K D) (hc := hρ)]
  rw [Set.image_congr (f := fun z : (Fin n → ℝ) × (Fin m → ℝ) =>
        ((ρ : ℝ) : EReal) * ((dotV π z.1 + π0 * dotV D.q z.2 : ℝ) : EReal))
      (g := fun z : (Fin n → ℝ) × (Fin m → ℝ) =>
        ((dotV (ρ • π) z.1 + ρ * π0 * dotV D.q z.2 : ℝ) : EReal))
      (fun z _ => by
        show ((ρ : ℝ) : EReal) * ((dotV π z.1 + π0 * dotV D.q z.2 : ℝ) : EReal)
            = ((dotV (ρ • π) z.1 + ρ * π0 * dotV D.q z.2 : ℝ) : EReal)
        rw [← EReal.coe_mul, dotV_smul_left]
        congr 1
        ring)]

/-- Lower semicontinuity control in the `π0 → 0+` direction (a replacement
for the Rockafellar Theorem 7.1 application, see TF-01):

The `π0 = 0` step of Proposition 2 (p.6) in the paper cites the external
Proposition 1 (Rockafellar Theorem 7.1, lower semicontinuity of proper
convex/concave functions) to connect the limit of `(π, π0)` as
`π0 → 0+`. Per TF-01 in `docs/THEORY_FINDINGS.md`, without an additional
direction assumption this step has a counterexample (with
`K_s = ℝⁿ₊ × ℝᵐ₊` and `q` in a negative direction, a recession direction
gives `Q̄*_s(π, π0) = -∞` for `π0 > 0` while `Q̄*_s(π, 0) = 0`, so `Q̄*_s`
is not lower semicontinuous at `π0 = 0`).

This formalization replaces that application of Rockafellar Theorem 7.1 by
the present theorem under the explicit hypotheses that `K_s` is nonempty
and bounded (`hKne`, `hbK`, hence compact): if `Q̄*_s(π, t k) ≤ coe (h k)`
with `t k → 0` (`t k > 0`) and `h k → L`, then `Q̄*_s(π, 0) ≤ coe L`. See
`docs/THEOREM_INVENTORY.md` for the deviation and scope discussion. -/
theorem Qbar_le_of_tendsto_at_zero
    (hKne : (K D : Set ((Fin n → ℝ) × (Fin m → ℝ))).Nonempty)
    (hbK : Bornology.IsBounded (K D : Set ((Fin n → ℝ) × (Fin m → ℝ))))
    (π : Fin n → ℝ) {t : ℕ → ℝ} (htpos : ∀ k, 0 < t k)
    (ht0 : Filter.Tendsto t Filter.atTop (nhds 0))
    (h : ℕ → ℝ) (L : ℝ)
    (hL : Filter.Tendsto h Filter.atTop (nhds L))
    (hdom : ∀ k, Qbar D π (t k) ≤ ((h k : ℝ) : EReal)) :
    Qbar D π 0 ≤ ((L : ℝ) : EReal) := by
  rcases ERealExtra.eq_bot_or_coe_or_eq_top (Qbar D π 0) with hb | ⟨s₀, hs⟩ | htop
  · rw [hb]
    exact bot_le
  · -- Q̄*(π, 0) = coe s₀; first extract a lower bound on the x part.
    have hge0 : ∀ z ∈ K D, s₀ ≤ dotV π z.1 := by
      intro z hz
      have hmem : Qbar D π 0 ≤ ((dotV π z.1 + 0 * dotV D.q z.2 : ℝ) : EReal) :=
        sInf_le ⟨z, hz, rfl⟩
      rw [hs] at hmem
      have hreal := EReal.coe_le_coe_iff.mp hmem
      rw [show (dotV π z.1 + 0 * dotV D.q z.2 : ℝ) = dotV π z.1 from by ring] at hreal
      exact hreal
    -- φ(z) = q ⬝ z.2 attains its minimum m on the compact set K.
    obtain ⟨zStar, hzStar, hmin⟩ :=
      (isCompact_K D hbK).exists_isMinOn hKne
        (((continuous_dotV D.q).comp continuous_snd).continuousOn)
    rw [isMinOn_iff] at hmin
    -- Lower bound: Q̄*(π, t k) ≥ coe(s₀ + t k * m).
    have hlow : ∀ k, ((s₀ + t k * dotV D.q zStar.2 : ℝ) : EReal) ≤ Qbar D π (t k) := by
      intro k
      have htp : 0 ≤ t k := le_of_lt (htpos k)
      apply le_sInf
      intro w hw
      rw [mem_image] at hw
      obtain ⟨z, hz, rfl⟩ := hw
      have h1 : s₀ ≤ dotV π z.1 := hge0 z hz
      have h2 : dotV D.q zStar.2 ≤ dotV D.q z.2 := hmin z hz
      have h3 : t k * dotV D.q zStar.2 ≤ t k * dotV D.q z.2 :=
        mul_le_mul_of_nonneg_left h2 htp
      exact EReal.coe_le_coe_iff.mpr (by linarith)
    -- Combine with the domination hypothesis.
    have hcomb : ∀ k, s₀ + t k * dotV D.q zStar.2 ≤ h k :=
      fun k => EReal.coe_le_coe_iff.mp (le_trans (hlow k) (hdom k))
    -- Finally: t k → 0, hence s₀ ≤ L (epsilon argument).
    rw [hs]
    refine EReal.coe_le_coe_iff.mpr (le_of_not_gt fun hgt => ?_)
    have hεpos : 0 < (s₀ - L) / 2 := by linarith
    have htm : Filter.Tendsto (fun k => t k * dotV D.q zStar.2) Filter.atTop
        (nhds 0) := by
      simpa using ht0.mul tendsto_const_nhds
    have hev1 : ∀ᶠ k in Filter.atTop, |t k * dotV D.q zStar.2| < (s₀ - L) / 2 := by
      obtain ⟨N, hN⟩ := Filter.eventually_atTop.mp
        (Metric.tendsto_nhds.mp htm ((s₀ - L) / 2) hεpos)
      refine Filter.eventually_atTop.mpr ⟨N, fun k hk => ?_⟩
      have hhk := hN k hk
      have h2 : |t k| * |dotV D.q zStar.2| < (s₀ - L) / 2 := by
        simpa [Real.dist_eq] using hhk
      rw [abs_mul]
      exact h2
    have hfinal : ∀ᶠ k in Filter.atTop, (s₀ + L) / 2 ≤ h k := by
      filter_upwards [hev1] with k hk
      have habs := abs_lt.mp hk
      have h1 := hcomb k
      linarith
    have hres := ge_of_tendsto hL hfinal
    linarith
  · -- Q̄*(π, 0) = ⊤ can only happen when K is empty, in which case every
    -- Q̄* is ⊤, contradicting the domination hypothesis.
    obtain ⟨z, hz⟩ := hKne
    have hmem : Qbar D π 0 ≤ ((dotV π z.1 + 0 * dotV D.q z.2 : ℝ) : EReal) :=
      sInf_le ⟨z, hz, rfl⟩
    rw [htop] at hmem
    exact absurd hmem (not_le.mpr (EReal.coe_lt_top _))

/-- On nonempty bounded `K_s`, `Q̄*_s(π, π0)` is attained as a real value at
some feasible point. -/
theorem Qbar_exists_min
    (hKne : (K D : Set ((Fin n → ℝ) × (Fin m → ℝ))).Nonempty)
    (hbK : Bornology.IsBounded (K D : Set ((Fin n → ℝ) × (Fin m → ℝ))))
    (π : Fin n → ℝ) (π0 : ℝ) :
    ∃ zStar ∈ K D,
      Qbar D π π0 = ((dotV π zStar.1 + π0 * dotV D.q zStar.2 : ℝ) : EReal) := by
  have hcont : Continuous (fun z : (Fin n → ℝ) × (Fin m → ℝ) =>
      dotV π z.1 + π0 * dotV D.q z.2) :=
    ((continuous_dotV π).comp continuous_fst).add
      (continuous_const.mul ((continuous_dotV D.q).comp continuous_snd))
  obtain ⟨zStar, hzStar, hmin⟩ :=
    (isCompact_K D hbK).exists_isMinOn hKne hcont.continuousOn
  rw [isMinOn_iff] at hmin
  refine ⟨zStar, hzStar, le_antisymm ?_ ?_⟩
  · exact sInf_le ⟨zStar, hzStar, rfl⟩
  · apply le_sInf
    intro w hw
    rw [mem_image] at hw
    obtain ⟨z, hz, rfl⟩ := hw
    exact EReal.coe_le_coe_iff.mpr (hmin z hz)

/-- On nonempty bounded `K_s`, `Q̄*_s(π, π0)` is neither `⊤` nor `⊥`. -/
theorem Qbar_ne_top_and_ne_bot
    (hKne : (K D : Set ((Fin n → ℝ) × (Fin m → ℝ))).Nonempty)
    (hbK : Bornology.IsBounded (K D : Set ((Fin n → ℝ) × (Fin m → ℝ))))
    (π : Fin n → ℝ) (π0 : ℝ) :
    Qbar D π π0 ≠ (⊤ : EReal) ∧ Qbar D π π0 ≠ (⊥ : EReal) := by
  obtain ⟨zStar, _, hEq⟩ := Qbar_exists_min D hKne hbK π π0
  rw [hEq]
  exact ⟨EReal.coe_ne_top _, EReal.coe_ne_bot _⟩

end

end LagcutRepro.SIPData
