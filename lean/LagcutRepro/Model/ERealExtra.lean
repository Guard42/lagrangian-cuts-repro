import Mathlib

/-!
# Auxiliary lemmas about `EReal`

The paper's value function `Q̄*_s` takes values in `EReal = ℝ ∪ {±∞}`
(+∞ when the second stage is infeasible, −∞ when the objective is unbounded
below). Mathlib's `EReal` already provides the order structure, the real
embedding, and computation rules such as `coe_mul_bot_of_pos`; this file
supplies the facts needed by the derivations:

* trichotomy for `EReal` (⊥, real embedding, ⊤);
* weak/strict monotonicity and injectivity of left multiplication by a
  positive real coefficient;
* commuting infima with left multiplication by a positive real (used for
  positive homogeneity);
* commuting infima with real shifts (used for domination inequalities).
-/

namespace LagcutRepro.ERealExtra

open Set

noncomputable section

/-- Trichotomy for `EReal`: every element is ⊥, a real embedding, or ⊤. -/
theorem eq_bot_or_coe_or_eq_top (x : EReal) :
    x = (⊥ : EReal) ∨ (∃ r : ℝ, x = ((r : ℝ) : EReal)) ∨ x = (⊤ : EReal) := by
  induction x using EReal.rec with
  | h_bot => exact Or.inl rfl
  | h_real r => exact Or.inr (Or.inl ⟨r, rfl⟩)
  | h_top => exact Or.inr (Or.inr rfl)

/-- ⊥ is strictly below ⊤ (used by the case analyses). -/
theorem bot_lt_top_EReal : (⊥ : EReal) < (⊤ : EReal) :=
  lt_trans (EReal.bot_lt_coe 0) (EReal.coe_lt_top 0)

/-- Left multiplication by a positive real embedding preserves the weak order. -/
theorem mul_coe_le_mul_coe {c : ℝ} (hc : 0 < c) {x y : EReal} (h : x ≤ y) :
    (c : EReal) * x ≤ (c : EReal) * y := by
  rcases eq_bot_or_coe_or_eq_top y with hy | ⟨r, hr⟩ | hyt
  · -- y = ⊥: from x ≤ ⊥ we get x = ⊥.
    rw [hy] at h ⊢
    rcases eq_bot_or_coe_or_eq_top x with hx | ⟨s, hs⟩ | hx
    · rw [hx, EReal.coe_mul_bot_of_pos hc]
    · exfalso
      rw [hs] at h
      exact absurd h (not_le.mpr (EReal.bot_lt_coe s))
    · exfalso
      rw [hx] at h
      exact absurd h (not_le.mpr bot_lt_top_EReal)
  · -- y = a real embedding
    rcases eq_bot_or_coe_or_eq_top x with hx | ⟨s, hs⟩ | hx
    · rw [hx, EReal.coe_mul_bot_of_pos hc, hr, ← EReal.coe_mul]
      exact le_of_lt (EReal.bot_lt_coe _)
    · rw [hs, hr] at h ⊢
      exact EReal.coe_le_coe_iff.mpr
        (mul_le_mul_of_nonneg_left (EReal.coe_le_coe_iff.mp h) hc.le)
    · exfalso
      rw [hx, hr] at h
      exact absurd h (not_le.mpr (EReal.coe_lt_top r))
  · -- y = ⊤
    rw [hyt, EReal.coe_mul_top_of_pos hc]
    exact le_top

/-- Left multiplication by a positive real embedding is strictly order
preserving. -/
theorem mul_coe_lt_mul_coe {c : ℝ} (hc : 0 < c) {x y : EReal} (h : x < y) :
    (c : EReal) * x < (c : EReal) * y := by
  have hle := mul_coe_le_mul_coe hc (le_of_lt h)
  refine lt_of_le_of_ne hle ?_
  intro hcon
  rcases eq_bot_or_coe_or_eq_top y with hy | ⟨r, hr⟩ | hyt
  · -- y = ⊥: x ≤ ⊥ rules out the real and ⊥ cases.
    rw [hy] at h
    rcases eq_bot_or_coe_or_eq_top x with hx | ⟨s, hs⟩ | hx
    · rw [hx] at h
      exact absurd h (lt_irrefl _)
    · rw [hs] at h
      exact absurd h (not_lt.mpr (le_of_lt (EReal.bot_lt_coe s)))
    · rw [hx] at h
      exact absurd h (not_lt.mpr (le_of_lt bot_lt_top_EReal))
  · -- y = a real embedding
    rcases eq_bot_or_coe_or_eq_top x with hx | ⟨s, hs⟩ | hx
    · rw [hx, EReal.coe_mul_bot_of_pos hc, hr, ← EReal.coe_mul] at hcon
      exact absurd hcon (EReal.bot_ne_coe _)
    · rw [hs, hr, ← EReal.coe_mul, ← EReal.coe_mul] at hcon
      have hsr : s = r := mul_left_cancel₀ hc.ne' (EReal.coe_injective hcon)
      rw [hs, hsr, hr] at h
      exact absurd h (lt_irrefl _)
    · rw [hx, hr] at h
      exact absurd h (not_lt.mpr le_top)
  · -- y = ⊤: x is ⊥ or a real embedding, so the product is ⊥ or real,
    -- strictly below ⊤.
    rcases eq_bot_or_coe_or_eq_top x with hx | ⟨s, hs⟩ | hx
    · rw [hx, hyt, EReal.coe_mul_bot_of_pos hc, EReal.coe_mul_top_of_pos hc] at hcon
      exact absurd hcon (ne_of_lt bot_lt_top_EReal)
    · rw [hs, hyt, ← EReal.coe_mul, EReal.coe_mul_top_of_pos hc] at hcon
      exact absurd hcon (EReal.coe_ne_top _)
    · rw [hx, hyt] at h
      exact absurd h (lt_irrefl _)

/-- Left multiplication by a positive real embedding is injective. -/
theorem mul_coe_injective {c : ℝ} (hc : 0 < c) :
    Function.Injective fun x : EReal => (c : EReal) * x := by
  intro x y hcon
  have hcon' : ((c : ℝ) : EReal) * x = ((c : ℝ) : EReal) * y := hcon
  rcases lt_trichotomy x y with hlt | heq | hgt
  · exact absurd hcon' (mul_coe_lt_mul_coe hc hlt).ne
  · exact heq
  · exact absurd hcon'.symm (mul_coe_lt_mul_coe hc hgt).ne

/-- Multiplication by a positive coefficient commutes with the infimum. -/
theorem iInf_mul_coe_pos {ι : Type*} {f : ι → EReal} (c : ℝ) (hc : 0 < c) :
    (⨅ i, (c : EReal) * f i) = (c : EReal) * (⨅ i, f i) := by
  have hge : (c : EReal) * (⨅ i, f i) ≤ (⨅ i, (c : EReal) * f i) :=
    le_iInf fun i => mul_coe_le_mul_coe hc (iInf_le f i)
  have hle : (⨅ i, (c : EReal) * f i) ≤ (c : EReal) * (⨅ i, f i) := by
    rcases eq_bot_or_coe_or_eq_top (⨅ i, f i) with hb | ⟨s₀, hs⟩ | ht
    · rw [hb, EReal.coe_mul_bot_of_pos hc]
      -- Show iInf (c·f) = ⊥: for every real y some f value lies below y/c.
      refine le_bot_iff.mpr
        ((EReal.eq_bot_iff_forall_lt (⨅ i, (c : EReal) * f i)).mpr fun y => ?_)
      obtain ⟨j, hj⟩ : ∃ j, f j < ((y / c : ℝ) : EReal) := by
        by_contra hcon
        push_neg at hcon
        exact absurd (le_iInf hcon : ((y / c : ℝ) : EReal) ≤ (⨅ i, f i))
          (by rw [hb]; exact not_le.mpr (EReal.bot_lt_coe _))
      have hcf : (c : EReal) * f j < ((c : EReal) * ((y / c : ℝ) : EReal)) :=
        mul_coe_lt_mul_coe hc hj
      have hprod : ((c : EReal) * ((y / c : ℝ) : EReal)) = ((y : ℝ) : EReal) := by
        rw [← EReal.coe_mul]
        exact congrArg Real.toEReal (by field_simp)
      rw [hprod] at hcf
      exact lt_of_le_of_lt (iInf_le (fun i => (c : EReal) * f i) j) hcf
    · rw [hs]
      have hcs : ((c : ℝ) : EReal) * ((s₀ : ℝ) : EReal) = ((c * s₀ : ℝ) : EReal) :=
        (EReal.coe_mul c s₀).symm
      rw [hcs]
      -- By contradiction: if iInf (c·f) > c·s₀, a larger lower bound than s₀
      -- can be sandwiched in.
      by_contra hcon
      push_neg at hcon
      obtain ⟨w, hw1, hw2⟩ := EReal.exists_between_coe_real hcon
      have hwlt : ∀ j, ((w : ℝ) : EReal) < (c : EReal) * f j := fun j =>
        lt_of_lt_of_le hw2 (iInf_le (fun i => (c : EReal) * f i) j)
      have hwdb : ∀ j, ((w / c : ℝ) : EReal) ≤ f j := by
        intro j
        have hwj := hwlt j
        rcases eq_bot_or_coe_or_eq_top (f j) with hb' | ⟨u, hu⟩ | ht'
        · exfalso
          rw [hb', EReal.coe_mul_bot_of_pos hc] at hwj
          exact absurd hwj (by simp)
        · rw [hu, ← EReal.coe_mul] at hwj
          rw [hu]
          have hwreal : w < c * u := EReal.coe_lt_coe_iff.mp hwj
          exact EReal.coe_le_coe_iff.mpr
            (le_of_lt ((div_lt_iff₀ hc).mpr (by rw [mul_comm]; exact hwreal)))
        · rw [ht'] at hwj ⊢
          rw [EReal.coe_mul_top_of_pos hc] at hwj
          exact le_top
      have hwile : ((w / c : ℝ) : EReal) ≤ (⨅ i, f i) := le_iInf hwdb
      rw [hs] at hwile
      have hwle2 : w / c ≤ s₀ := EReal.coe_le_coe_iff.mp hwile
      refine absurd hw1 (not_lt.mpr ?_)
      have hwform : w = w / c * c := by field_simp
      rw [hwform]
      have hwless : w / c * c ≤ c * s₀ := by
        rw [mul_comm c s₀]
        exact mul_le_mul_of_nonneg_right hwle2 (le_of_lt hc)
      exact EReal.coe_le_coe_iff.mpr hwless
    · rw [ht, EReal.coe_mul_top_of_pos hc]
      exact le_top
  exact le_antisymm hle hge

/-- Right addition of a real embedding is strictly order preserving (EReal
has no strictly covariant instance registered, so this is proved by hand). -/
theorem add_coe_lt_add_coe {a b : EReal} (h : a < b) (r : ℝ) :
    a + ((r : ℝ) : EReal) < b + ((r : ℝ) : EReal) := by
  rcases eq_bot_or_coe_or_eq_top b with hb | ⟨t, ht⟩ | hb
  · -- b = ⊥: contradicts a < b.
    rw [hb] at h
    rcases eq_bot_or_coe_or_eq_top a with ha | ⟨s, hs⟩ | ha
    · rw [ha] at h
      exact absurd h (lt_irrefl _)
    · rw [hs] at h
      exact absurd h (not_lt.mpr (le_of_lt (EReal.bot_lt_coe s)))
    · rw [ha] at h
      exact absurd h (not_lt.mpr (le_of_lt bot_lt_top_EReal))
  · -- b = a real embedding
    rcases eq_bot_or_coe_or_eq_top a with ha | ⟨s, hs⟩ | ha
    · rw [ha, ht, ← EReal.coe_add]
      exact EReal.bot_lt_coe _
    · rw [hs, ht] at h ⊢
      rw [← EReal.coe_add, ← EReal.coe_add]
      exact EReal.coe_lt_coe_iff.mpr (by linarith [EReal.coe_lt_coe_iff.mp h])
    · rw [ha, ht] at h
      exact absurd h (not_lt.mpr le_top)
  · -- b = ⊤
    rcases eq_bot_or_coe_or_eq_top a with ha | ⟨s, hs⟩ | ha
    · rw [ha, hb]
      exact bot_lt_top_EReal
    · rw [hs, hb, ← EReal.coe_add]
      exact EReal.coe_lt_top _
    · rw [ha, hb] at h
      exact absurd h (lt_irrefl _)

/-- Shifting commutes with the infimum. -/
theorem iInf_add_coe {ι : Type*} {f : ι → EReal} (r : ℝ) :
    (⨅ i, f i + ((r : ℝ) : EReal)) = (⨅ i, f i) + ((r : ℝ) : EReal) := by
  have hge : (⨅ i, f i) + ((r : ℝ) : EReal)
      ≤ (⨅ i, f i + ((r : ℝ) : EReal)) :=
    le_iInf fun i => add_le_add_right (iInf_le f i) _
  have hle : (⨅ i, f i + ((r : ℝ) : EReal)) ≤ (⨅ i, f i) + ((r : ℝ) : EReal) := by
    rcases eq_bot_or_coe_or_eq_top (⨅ i, f i) with hb | ⟨s₀, hs⟩ | ht
    · rw [hb]
      -- ⊥ + r = ⊥, and iInf (f + r) = ⊥.
      have hbotr : ((⊥ : EReal)) + ((r : ℝ) : EReal) = (⊥ : EReal) := rfl
      rw [hbotr]
      refine le_bot_iff.mpr
        ((EReal.eq_bot_iff_forall_lt (⨅ i, f i + ((r : ℝ) : EReal))).mpr fun y => ?_)
      obtain ⟨j, hj⟩ : ∃ j, f j < ((y - r : ℝ) : EReal) := by
        by_contra hcon
        push_neg at hcon
        exact absurd (le_iInf hcon : ((y - r : ℝ) : EReal) ≤ (⨅ i, f i))
          (by rw [hb]; exact not_le.mpr (EReal.bot_lt_coe _))
      have hsum : f j + ((r : ℝ) : EReal)
          < (((y - r : ℝ) : EReal)) + ((r : ℝ) : EReal) :=
        add_coe_lt_add_coe hj r
      have hcoe : (((y - r : ℝ) : EReal)) + ((r : ℝ) : EReal) = ((y : ℝ) : EReal) := by
        rw [← EReal.coe_add]
        exact congrArg Real.toEReal (by ring)
      rw [hcoe] at hsum
      exact lt_of_le_of_lt (iInf_le (fun i => f i + ((r : ℝ) : EReal)) j) hsum
    · rw [hs]
      have hsr : ((s₀ : ℝ) : EReal) + ((r : ℝ) : EReal) = (((s₀ + r : ℝ)) : EReal) :=
        (EReal.coe_add s₀ r).symm
      rw [hsr]
      by_contra hcon
      push_neg at hcon
      obtain ⟨w, hw1, hw2⟩ := EReal.exists_between_coe_real hcon
      have hwlt : ∀ j, ((w : ℝ) : EReal) < f j + ((r : ℝ) : EReal) := fun j =>
        lt_of_lt_of_le hw2 (iInf_le (fun i => f i + ((r : ℝ) : EReal)) j)
      have hwdb : ∀ j, ((w - r : ℝ) : EReal) ≤ f j := by
        intro j
        have hwj := hwlt j
        rcases eq_bot_or_coe_or_eq_top (f j) with hb' | ⟨u, hu⟩ | ht'
        · exfalso
          rw [hb'] at hwj
          have hbotadd : ((⊥ : EReal)) + ((r : ℝ) : EReal) = (⊥ : EReal) := rfl
          rw [hbotadd] at hwj
          exact absurd hwj (by simp)
        · rw [hu] at hwj ⊢
          rw [← EReal.coe_add] at hwj
          have hwreal : w < u + r := EReal.coe_lt_coe_iff.mp hwj
          exact EReal.coe_le_coe_iff.mpr (by linarith)
        · rw [ht'] at hwj ⊢
          exact le_top
      have hwile : ((w - r : ℝ) : EReal) ≤ (⨅ i, f i) := le_iInf hwdb
      rw [hs] at hwile
      refine absurd hw1 (not_lt.mpr ?_)
      have hwform : w = (w - r) + r := by linarith
      rw [hwform, EReal.coe_add]
      exact add_le_add_right hwile _
    · rw [ht]
      exact le_top
  exact le_antisymm hle hge

/-- Multiplication by a positive coefficient commutes with the infimum of a
set image. -/
theorem sInf_image_mul_coe_pos {α : Type*} {f : α → EReal} (s : Set α) {c : ℝ} (hc : 0 < c) :
    sInf ((fun x => (c : EReal) * f x) '' s) = (c : EReal) * sInf (f '' s) := by
  rw [sInf_image', sInf_image']
  exact iInf_mul_coe_pos c hc

/-- Left cancellation for multiplication by a positive real embedding
(by contradiction with the strict form). -/
theorem mul_coe_le_mul_coe_cancel {c : ℝ} (hc : 0 < c) {x y : EReal}
    (h : (c : EReal) * x ≤ (c : EReal) * y) : x ≤ y := by
  by_contra hcon
  push_neg at hcon
  exact absurd (mul_coe_lt_mul_coe hc hcon) (not_lt.mpr h)

/-- Associativity of chained multiplication by positive real embeddings
(both a and b are positive in the applications). -/
theorem coe_mul_coe_mul_pos {a b : ℝ} (ha : 0 < a) (hb : 0 < b) (x : EReal) :
    ((a : ℝ) : EReal) * (((b : ℝ) : EReal) * x)
      = (((a * b : ℝ) : EReal)) * x := by
  rcases eq_bot_or_coe_or_eq_top x with hx | ⟨s, hs⟩ | hx
  · rw [hx, EReal.mul_bot_of_pos (EReal.coe_pos.mpr hb),
      EReal.mul_bot_of_pos (EReal.coe_pos.mpr ha),
      EReal.mul_bot_of_pos (EReal.coe_pos.mpr (by positivity))]
  · rw [hs, ← EReal.coe_mul, ← EReal.coe_mul]
    exact congrArg Real.toEReal (by ring)
  · rw [hx, EReal.mul_top_of_pos (EReal.coe_pos.mpr hb),
      EReal.mul_top_of_pos (EReal.coe_pos.mpr ha),
      EReal.mul_top_of_pos (EReal.coe_pos.mpr (by positivity))]

/-- When a shift plus positive scaling acts on a value set, the infimum is
controlled by the scaled infimum. This is the core step of `valid_Qbar`
(paper eq. (13)): it separates the infimum over the `x = x̄` slice from the
infimum over all of `K_s`. -/
theorem sInf_image_shift_scale_le {V : Set EReal} {c π0 : ℝ} (hπ0 : 0 < π0) {t : EReal}
    (htreal : t ≠ (⊤ : EReal) ∧ t ≠ (⊥ : EReal)) (ht : sInf V ≤ t) :
    sInf ((fun v => ((c : ℝ) : EReal) + (π0 : EReal) * v) '' V)
      ≤ ((c : ℝ) : EReal) + (π0 : EReal) * t := by
  -- t is a real embedding: extract t₀ via htreal and trichotomy.
  obtain ⟨t₀, ht₀⟩ : ∃ t₀ : ℝ, t = ((t₀ : ℝ) : EReal) := by
    rcases eq_bot_or_coe_or_eq_top t with hb | ⟨t₀, ht₀⟩ | hb
    · exact absurd hb htreal.2
    · exact ⟨t₀, ht₀⟩
    · exact absurd hb htreal.1
  rw [ht₀] at ht
  by_contra hcon
  push_neg at hcon
  rw [ht₀, ← EReal.coe_mul, ← EReal.coe_add] at hcon
  -- By contradiction: some real u lies strictly between g(t₀) and sInf (g '' V).
  obtain ⟨u, hu1, hu2⟩ := EReal.exists_between_coe_real hcon
  -- Hence every v ∈ V satisfies v ≥ (u − c)/π0.
  have hbound : ∀ v ∈ V, ((u - c) / π0 : ℝ) ≤ v := by
    intro v hv
    have hum : ((u : ℝ) : EReal) ≤ ((c : ℝ) : EReal) + (π0 : EReal) * v := by
      exact le_trans (le_of_lt hu2) (sInf_le (Set.mem_image_of_mem _ hv))
    rcases eq_bot_or_coe_or_eq_top v with hvb | ⟨v', hv'⟩ | hvt
    · exfalso
      rw [hvb, EReal.mul_bot_of_pos (EReal.coe_pos.mpr hπ0)] at hum
      have hadd : ((c : ℝ) : EReal) + (⊥ : EReal) = (⊥ : EReal) := rfl
      rw [hadd] at hum
      exact absurd hum (by simp)
    · rw [hv', ← EReal.coe_mul, ← EReal.coe_add] at hum
      rw [hv']
      have hreal : u ≤ c + π0 * v' := EReal.coe_le_coe_iff.mp hum
      exact EReal.coe_le_coe_iff.mpr ((div_le_iff₀ hπ0).mpr (by linarith))
    · rw [hvt]
      exact le_top
  have hsInf : ((u - c) / π0 : ℝ) ≤ sInf V := le_sInf hbound
  -- (u − c)/π0 > t₀: contradicts sInf V ≤ t₀.
  have hgt : t₀ < (u - c) / π0 := by
    have hc2 : c + π0 * t₀ < u := EReal.coe_lt_coe_iff.mp hu1
    rw [lt_div_iff₀ hπ0]
    linarith
  exact absurd (le_trans hsInf ht) (not_le.mpr ((EReal.coe_lt_coe_iff).mpr hgt))

/-- If every real embedding strictly below `a` is at most `b`, then `a ≤ b`. -/
theorem le_of_forall_coe_lt_le {a b : EReal}
    (h : ∀ α : ℝ, ((α : ℝ) : EReal) < a → ((α : ℝ) : EReal) ≤ b) :
    a ≤ b := by
  by_contra hlt
  push_neg at hlt
  obtain ⟨α, hα1, hα2⟩ := EReal.exists_between_coe_real hlt
  exact absurd (h α hα2) (not_le.mpr hα1)

end

end LagcutRepro.ERealExtra
