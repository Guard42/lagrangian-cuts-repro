/** @file bnc.h
 * @brief Extensive-form solver and the Benders B&C loop of Algorithm 3
 *        (shared by the BBC and LBC methods of paper section 5.3).
 *
 * Mirrors the author's SolveExtensive and BendersBnC in
 * sslpMaster/sslpvMaster/snipMaster. The B&C phase deliberately deviates
 * from the paper's callback formulation: in Gurobi 13, heuristically found
 * incumbents do not trigger MIPSOL, which let unverified incumbents poison
 * pruning. The implementation therefore uses a callback-free repair loop
 * (solve, verify the master optimum against every scenario, add cuts,
 * re-solve); see docs/DEVIATIONS.md.
 */
#pragma once

#include <string>
#include <vector>

#include "algorithms.h"

namespace lagcut {

/**
 * @brief Solve the deterministic equivalent (extensive form) to optimality.
 * @return The optimal objective value.
 * @throws std::runtime_error unless the solve ends OPTIMAL (fast-fail).
 */
double solve_extensive(SipProblem& prob);

/// Tunables of the B&C phase.
struct BncParams {
    double time_limit = 7200.0;  /// Wall-clock budget for the whole B&C phase (seconds).
    double tol = 1e-6;           /// Cut-violation tolerance: violation < tol*(|theta|+1) is accepted.
    bool presolve_off = false;   /// Table 5 protocol: disable presolve.
    bool cuts_off = false;       /// Table 5 protocol: disable Gurobi cuts.
};

/// One non-optimal master solve event (SUBOPTIMAL-style numerical early stop).
struct MasterStatusEvent {
    int round = 0;              /// Repair-loop round at which the event occurred.
    int status = 0;             /// Gurobi status code (13 = SUBOPTIMAL).
    bool has_incumbent = false; /// Whether an incumbent was available.
    double objval = 0.0;        /// Incumbent objective (0 when absent).
    double objbound = 0.0;      /// Dual bound.
    double bound_improvement = 0.0;  /// objbound minus the previous round's bound.
};

/// Outcome of one B&C run.
struct BncResult {
    int status = 0;  /// Final Gurobi status: 2 (optimal) or 9 (time limit).
    bool solved = false;        /// True only after feasibility verification passes.
    bool has_incumbent = false; /// Whether any incumbent exists at the end.
    double objval = 0.0;        /// Incumbent objective.
    double objbound = 0.0;      /// Dual bound.
    double gap_pct = 0.0;  /// (UB-LB)/max{|UB|,|LB|} * 100.
    double bnc_time = 0.0;      /// Wall-clock time of the whole B&C phase.
    long long nodes = 0;        /// Gurobi NodeCount.
    int mipsol_count = 0;       /// Number of verified master-optimal solutions.
    double benders_time = 0.0;  /// Reserved (cut-generation time accounting).
    double recourse_time = 0.0; /// Reserved (recourse evaluation accounting).
    int repair_rounds = 0;  /// Repair rounds executed before verification passed.
    double true_obj = 0.0;          /// Recomputed objective of the final solution.
    double max_theta_violation = 0.0;  /// max_s (Q_s(xhat) - theta_s) at the final solution.
    std::vector<double> xhat;       /// First-stage values of the final solution.
    std::vector<MasterStatusEvent> master_status_events;  /// All non-optimal master events.
};

/**
 * @brief Run Benders B&C on a master that already carries the root cuts.
 *
 * The first-stage variables are switched to integer; Heuristics=0 follows
 * the paper's section 5.3 setting. Optimality is claimed only when a master
 * solve ends OPTIMAL and its optimal solution satisfies every scenario
 * (verification loop); time-limit exits keep the incumbent/bound pair with
 * status 9.
 *
 * @param prob Problem (family decides SSLP integer L-shaped cuts vs. plain
 *        Benders cuts).
 * @param M Master model (mutated: integer switch, added repair cuts).
 * @param bp Parameters (time limit, tolerance, Table 5 switches).
 * @return BncResult with status/objectives/gap and diagnostics.
 * @throws std::runtime_error on unexpected Gurobi statuses or when
 *         SUBOPTIMAL rounds persist with no bound improvement.
 */
BncResult run_bnc(SipProblem& prob, Master& M, const BncParams& bp);

}  // namespace lagcut
