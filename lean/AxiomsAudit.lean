import LagcutRepro

/-!
# Axiom audit (AxiomsAudit)

Runs `#print axioms` on every P0 target theorem and its core supporting
results, verifying that all proofs depend only on the standard Lean 4 axioms
(`propext`, `Classical.choice`, `Quot.sound`) and contain no `sorryAx`,
`Lean.ofReduceBool`, `Lean.trustCompiler`, or any custom axiom.

Usage: `cd lean && lake env lean AxiomsAudit.lean`
-/

-- Eq. (13) validity, positive homogeneity, and the pi0 -> 0+ lower
-- semicontinuity control.
#print axioms LagcutRepro.SIPData.valid_Qbar
#print axioms LagcutRepro.SIPData.pos_hom_Qbar
#print axioms LagcutRepro.SIPData.Qbar_le_of_tendsto_at_zero

-- Proposition 4 (p.8)
#print axioms LagcutRepro.Prop4.zPI_eq_zCutModel

-- Proposition 2 (p.6)
#print axioms LagcutRepro.SIPData.prop2

-- Theorem 3 (p.6-7): U_s = P_s(R^n x R_+), z_LC = z_D, and the one-sided
-- z(l) <= z_LC.
#print axioms LagcutRepro.SIPData.Us_eq_Pcut_pos
#print axioms LagcutRepro.Thm3.zDconv_eq_zDconvK
#print axioms LagcutRepro.Thm3.zLC_eq_zD
#print axioms LagcutRepro.Thm3.zLambda_le_zLC

-- Theorem 5 (p.9-10): Lipschitz estimate and cluster-point convergence
-- (subsequence and MapClusterPt versions).
#print axioms LagcutRepro.SIPData.Qbar_toReal_lipschitz
#print axioms LagcutRepro.SIPData.thm5_accum
#print axioms LagcutRepro.SIPData.thm5_accum_clusterPt

-- Algorithm 1 (p.10-11): cutting-plane monotonicity, terminating cut
-- quality, and finite convergence.
#print axioms LagcutRepro.Alg1.QhatR_antitone
#print axioms LagcutRepro.Alg1.alg1_termination_guarantee
#print axioms LagcutRepro.Alg1.alg1_convergence

-- Theorem 1 (Caroe-Schultz 1999, p.4) and the joint closure with
-- Theorem 3, z_LC = z_D(max over balanced l).
#print axioms LagcutRepro.Thm1.caroe_schultz
#print axioms LagcutRepro.Thm1.zD_dual_eq_zDconv
#print axioms LagcutRepro.Thm1.zLC_eq_zD_dual
