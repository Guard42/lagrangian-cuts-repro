import Mathlib
import LagcutRepro.Model.ERealExtra

/-!
# Data encoding: polyhedral feasible regions of the scenario subproblems

Following the encoding scheme in `docs/theory-encoding.md`, the feasible
region `K_s ⊆ ℝⁿ × ℝᵐ` of each scenario `s` (in the closed-convex-hull
sense) is given directly in H-representation by two finite row families:

* family one: `A r ⬝ x ≥ b r` (first-stage feasibility rows, corresponding
  to `Ax ≥ b` in the paper);
* family two: `T r ⬝ x + W r ⬝ y ≥ h r` (coupling rows, corresponding to
  `T x + W y ≥ h` in the paper).

Boundedness of `K_s` is kept as an explicit hypothesis (see the encoding
document: it simultaneously yields the direction condition needed by the
paper's Prop 2, which cites Rockafellar 7.1, and the Lipschitz condition
needed by Thm 5).
-/

namespace LagcutRepro

open Set

noncomputable section

/-- The standard dot product on real vectors. -/
def dotV {n : ℕ} (u v : Fin n → ℝ) : ℝ := ∑ i, u i * v i

@[simp]
theorem dotV_zero_left {n : ℕ} (v : Fin n → ℝ) : dotV 0 v = 0 := by
  simp [dotV, Finset.sum_const_zero]

@[simp]
theorem dotV_zero_right {n : ℕ} (u : Fin n → ℝ) : dotV u 0 = 0 := by
  simp [dotV, mul_zero, Finset.sum_const_zero]

theorem dotV_add_right {n : ℕ} (u v w : Fin n → ℝ) :
    dotV u (v + w) = dotV u v + dotV u w := by
  unfold dotV
  rw [← Finset.sum_add_distrib]
  exact Finset.sum_congr rfl fun i _ => by
    simp only [Pi.add_apply]; ring

theorem dotV_smul_right {n : ℕ} (u : Fin n → ℝ) (c : ℝ) (v : Fin n → ℝ) :
    dotV u (c • v) = c * dotV u v := by
  unfold dotV
  simp only [Pi.smul_apply, smul_eq_mul]
  rw [Finset.mul_sum]
  exact Finset.sum_congr rfl fun i _ => by ring

theorem dotV_smul_left {n : ℕ} (c : ℝ) (u v : Fin n → ℝ) :
    dotV (c • u) v = c * dotV u v := by
  unfold dotV
  simp only [Pi.smul_apply, smul_eq_mul]
  rw [Finset.mul_sum]
  exact Finset.sum_congr rfl fun i _ => by ring

theorem dotV_add_left {n : ℕ} (u v w : Fin n → ℝ) :
    dotV (u + v) w = dotV u w + dotV v w := by
  unfold dotV
  rw [← Finset.sum_add_distrib]
  exact Finset.sum_congr rfl fun i _ => by
    simp only [Pi.add_apply]
    rw [add_mul]

theorem dotV_congr_left {n : ℕ} {u v : Fin n → ℝ} (h : ∀ i, u i = v i) :
    dotV u = dotV v := by
  funext w
  unfold dotV
  exact Finset.sum_congr rfl fun i _ => by rw [h i]

theorem dotV_sum_congr {n : ℕ} {ι : Type*} [Fintype ι] {u v : ι → (Fin n → ℝ)}
    (h : ∀ i, u i = v i) : ∑ i, u i = ∑ i, v i :=
  Finset.sum_congr rfl fun i _ => h i

theorem dotV_congr_smul_sum {n : ℕ} {ι : Type*} [Fintype ι] {c : ι → ℝ}
    {u v : ι → (Fin n → ℝ)} (h : ∀ i, dotV (u i) = dotV (v i)) :
    dotV (∑ i, c i • u i) = dotV (∑ i, c i • v i) := by
  classical
  funext w
  have key : ∀ (s : Finset ι),
      dotV (∑ i ∈ s, c i • u i) w = dotV (∑ i ∈ s, c i • v i) w := by
    intro s
    induction s using Finset.induction with
    | empty => simp
    | insert hi ih =>
        rw [Finset.sum_insert hi, Finset.sum_insert hi, dotV_add_left,
          dotV_add_left, dotV_smul_left, dotV_smul_left, ih,
          congrFun (h _) w]
  exact key Finset.univ

/-- Continuity of the dot product in its second argument. -/
theorem continuous_dotV {n : ℕ} (u : Fin n → ℝ) :
    Continuous (fun x : Fin n → ℝ => dotV u x) :=
  continuous_finset_sum Finset.univ fun i _ => continuous_const.mul (continuous_apply i)

/-- Scenario data: the two row families and the second-stage cost vector. -/
structure SIPData (n m aR cR : ℕ) where
  /-- First-stage feasibility rows -/
  A : Fin aR → (Fin n → ℝ)
  /-- Right-hand sides of the first-stage rows -/
  b : Fin aR → ℝ
  /-- x part of the coupling rows -/
  T : Fin cR → (Fin n → ℝ)
  /-- y part of the coupling rows -/
  W : Fin cR → (Fin m → ℝ)
  /-- Right-hand sides of the coupling rows -/
  h : Fin cR → ℝ
  /-- Second-stage cost vector -/
  q : Fin m → ℝ

namespace SIPData

variable {n m aR cR : ℕ} (D : SIPData n m aR cR)

/-- The scenario feasible region `K_s` (encoded as the solution set of
the two linear inequality families). -/
def K : Set ((Fin n → ℝ) × (Fin m → ℝ)) :=
  {z | (∀ r, dotV (D.A r) z.1 ≥ D.b r) ∧
       (∀ r, dotV (D.T r) z.1 + dotV (D.W r) z.2 ≥ D.h r)}

theorem mem_K {z : (Fin n → ℝ) × (Fin m → ℝ)} :
    z ∈ D.K ↔ (∀ r, dotV (D.A r) z.1 ≥ D.b r) ∧
      (∀ r, dotV (D.T r) z.1 + dotV (D.W r) z.2 ≥ D.h r) :=
  Iff.rfl

/-- `K_s` is a finite intersection of closed half-spaces, hence closed. -/
theorem isClosed_K : IsClosed (D.K : Set ((Fin n → ℝ) × (Fin m → ℝ))) := by
  have hK : (D.K : Set ((Fin n → ℝ) × (Fin m → ℝ))) =
      (⋂ r : Fin aR, {z : (Fin n → ℝ) × (Fin m → ℝ) | D.b r ≤ dotV (D.A r) z.1}) ∩
      (⋂ r : Fin cR, {z : (Fin n → ℝ) × (Fin m → ℝ) |
        D.h r ≤ dotV (D.T r) z.1 + dotV (D.W r) z.2}) := by
    ext z
    simp [mem_K]
  rw [hK]
  exact IsClosed.inter
    (isClosed_iInter fun r =>
      isClosed_le continuous_const ((continuous_dotV _).comp continuous_fst))
    (isClosed_iInter fun r =>
      isClosed_le continuous_const
        (((continuous_dotV (D.T r)).comp continuous_fst).add
          ((continuous_dotV (D.W r)).comp continuous_snd)))

/-- `K_s` is convex (intersection of finitely many closed half-spaces). -/
theorem convex_K : Convex ℝ (D.K : Set ((Fin n → ℝ) × (Fin m → ℝ))) := by
  have hlin1 : ∀ r : Fin aR, IsLinearMap ℝ
      (fun z : (Fin n → ℝ) × (Fin m → ℝ) => dotV (D.A r) z.1) :=
    fun r =>
      ⟨by intro z w; simp [dotV_add_right], by intro c z; simp [dotV_smul_right]⟩
  have hlin2 : ∀ r : Fin cR, IsLinearMap ℝ
      (fun z : (Fin n → ℝ) × (Fin m → ℝ) => dotV (D.T r) z.1 + dotV (D.W r) z.2) := by
    intro r
    refine ⟨?_, ?_⟩
    · intro z w
      show dotV (D.T r) (z.1 + w.1) + dotV (D.W r) (z.2 + w.2)
          = dotV (D.T r) z.1 + dotV (D.W r) z.2 +
            (dotV (D.T r) w.1 + dotV (D.W r) w.2)
      rw [dotV_add_right, dotV_add_right]
      ring
    · intro c z
      simp only [Prod.smul_fst, Prod.smul_snd, dotV_smul_right, dotV_smul_left, smul_eq_mul]
      ring
  have hK' : (D.K : Set ((Fin n → ℝ) × (Fin m → ℝ))) =
      (⋂ r : Fin aR, {z : (Fin n → ℝ) × (Fin m → ℝ) | D.b r ≤ dotV (D.A r) z.1}) ∩
      (⋂ r : Fin cR, {z : (Fin n → ℝ) × (Fin m → ℝ) |
        D.h r ≤ dotV (D.T r) z.1 + dotV (D.W r) z.2}) := by
    ext z
    simp [mem_K]
  rw [hK']
  exact Convex.inter (convex_iInter fun r => convex_halfSpace_ge (hlin1 r) (D.b r))
    (convex_iInter fun r => convex_halfSpace_ge (hlin2 r) (D.h r))

/-- Under the boundedness hypothesis `K_s` is compact (closed plus
bounded is compact in finite dimensions). -/
theorem isCompact_K
    (hbK : Bornology.IsBounded (D.K : Set ((Fin n → ℝ) × (Fin m → ℝ)))) :
    IsCompact (D.K : Set ((Fin n → ℝ) × (Fin m → ℝ))) :=
  Metric.isCompact_of_isClosed_isBounded D.isClosed_K hbK

end SIPData

end

end LagcutRepro
