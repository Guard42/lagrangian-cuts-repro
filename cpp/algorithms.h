/** @file algorithms.h
 * @brief Root cut-generation algorithms: the Benders phase (level/cutpl),
 *        StrBen, Exact separation (IterativeLag), the restricted variants
 *        Rstr1/Rstr2/RstrMIP (IterRstrLag) and BDD3.
 *
 * Semantics mirror the author's master.py one-to-one, including the
 * projection handling of the level method and the CutHistory pool of the
 * restricted separations.
 */
#pragma once

#include <cstdio>
#include <cstdlib>
#include <memory>
#include <string>
#include <utility>
#include <vector>

#include "model.h"
#include "problem.h"

namespace lagcut {

/**
 * @brief Cut-log diagnostics: when LAGCUT_CUTLOG=<path> is set, every
 *        Benders cut is appended to that file ("s constant subg...").
 * @{
 */
inline bool cutlog_enabled() {
    static const bool on = [] {
        const char* p = std::getenv("LAGCUT_CUTLOG");
        return p != nullptr;
    }();
    return on;
}

inline void log_benders_cut(int s, double constant, const std::vector<double>& subg) {
    static FILE* f = [] {
        const char* p = std::getenv("LAGCUT_CUTLOG");
        return p != nullptr ? std::fopen(p, "w") : nullptr;
    }();
    if (f == nullptr) {
        return;
    }
    std::fprintf(f, "%d %.17g", s, constant);
    for (double v : subg) {
        std::fprintf(f, " %.17g", v);
    }
    std::fprintf(f, "\n");
}
/** @} */

/**
 * @brief Master problem model: free theta_s, x_j in [0,1] continuous; SSLPV
 *        adds the x linking constraints and SNIP the sensor budget.
 *
 * Owns the per-scenario Benders cut lists so that the restricted separations
 * (and BDD3 duals) can reuse them across rounds.
 */
struct Master {
    SipProblem& prob;
    GrbModel model;
    int theta0 = 0;  /// Global index of the theta block (S variables).
    int x0 = 0;      /// Global index of the x block (Nfv variables).
    int Nfv = 0;     /// First-stage dimension.
    int S = 0;       /// Scenario count.
    /// Per-scenario Benders cut pool: cutlist[s][k] = subgradient (length Nfv).
    std::vector<std::vector<std::vector<double>>> cutlist;
    /// Row indices of the Benders cuts (parallel to cutlist[s]; used by BDD3
    /// to read duals).
    std::vector<std::vector<int>> bender_rows;
    int ncuts_benders = 0;  /// Total Benders cuts added.
    int ncuts_lag = 0;      /// Total Lagrangian cuts added.

    /**
     * @brief Build the master: theta objective coefficients are the scenario
     *        probabilities (SNIP: nd.scen[s].prob; SSLP/SSLPV: sd.p[s]).
     * @throws std::runtime_error on any Gurobi call failure.
     */
    explicit Master(SipProblem& p)
        : prob(p), model("Master", false), Nfv(p.Nfv), S(p.S) {
        std::vector<double> theta_obj(S);
        for (int s = 0; s < S; ++s) {
            theta_obj[s] = p.family == SipProblem::Family::SNIP ? p.nd.scen[s].prob : p.sd.p[s];
        }
        theta0 = model.add_vars(S, theta_obj, -SipProblem::INF_UB, SipProblem::INF_UB, 'C',
                                "theta");
        x0 = model.add_vars(Nfv, p.family == SipProblem::Family::SNIP
                                    ? std::vector<double>(Nfv, 0.0)
                                    : p.sd.c,
                            0.0, 1.0, 'C', "x");
        // SSLPV: x_{j+m} <= x_j.
        if (p.family == SipProblem::Family::SSLPV) {
            for (int j = 0; j < p.sd.m; ++j) {
                model.add_constr({x0 + p.sd.m + j, x0 + j}, {1.0, -1.0}, 'L', 0.0, "xlink");
            }
        }
        // SNIP: sum_j x_j <= R.
        if (p.family == SipProblem::Family::SNIP) {
            std::vector<int> ci;
            std::vector<double> cv;
            for (int j = 0; j < Nfv; ++j) {
                ci.push_back(x0 + j);
                cv.push_back(1.0);
            }
            model.add_constr(ci, cv, 'L', static_cast<double>(p.nd.R), "budget");
        }
        model.update();
        cutlist.assign(S, {});
        bender_rows.assign(S, {});
    }

    /**
     * @brief Add a Benders cut theta_s >= constant + sum_j subg_j x_j and
     *        record it in the per-scenario pool.
     */
    void add_benders_cut(int s, const SipProblem::BendersEval& e) {
        if (cutlog_enabled()) {
            log_benders_cut(s, e.constant, e.subg);
        }
        std::vector<int> ci;
        std::vector<double> cv;
        ci.push_back(theta0 + s);
        cv.push_back(1.0);
        for (int j = 0; j < Nfv; ++j) {
            if (e.subg[j] != 0.0) {
                ci.push_back(x0 + j);
                cv.push_back(-e.subg[j]);
            }
        }
        bender_rows[s].push_back(model.add_constr(ci, cv, 'G', e.constant, "bcut"));
        cutlist[s].push_back(e.subg);
        ncuts_benders++;
    }

    /**
     * @brief Add a Lagrangian cut pi0*theta_s + sum_j pi_j x_j >= l
     *        (paper equation (13) at the caller's normalized (pi, pi0)).
     */
    void add_lag_cut(int s, double pi0, const std::vector<double>& pi, double l) {
        std::vector<int> ci;
        std::vector<double> cv;
        ci.push_back(theta0 + s);
        cv.push_back(pi0);
        for (int j = 0; j < Nfv; ++j) {
            if (pi[j] != 0.0) {
                ci.push_back(x0 + j);
                cv.push_back(pi[j]);
            }
        }
        model.add_constr(ci, cv, 'G', l, "lcut");
        ncuts_lag++;
    }

    /// Restore the linear objective sum_s p_s theta_s + sum_j c_j x_j.
    void restore_obj() {
        std::vector<int> ti(S), xi(Nfv);
        std::vector<double> tp(S);
        for (int s = 0; s < S; ++s) {
            ti[s] = theta0 + s;
            tp[s] = prob.family == SipProblem::Family::SNIP ? prob.nd.scen[s].prob : prob.sd.p[s];
        }
        for (int j = 0; j < Nfv; ++j) xi[j] = x0 + j;
        model.set_obj_coeffs(ti, tp);
        model.set_obj_coeffs(xi, prob.family == SipProblem::Family::SNIP
                                     ? std::vector<double>(Nfv, 0.0)
                                     : prob.sd.c);
    }

    /// Zero the entire objective.
    void zero_obj() {
        std::vector<int> all(nvars_total());
        for (int i = 0; i < nvars_total(); ++i) all[i] = i;
        model.set_obj_coeffs(all, std::vector<double>(nvars_total(), 0.0));
    }

    int nvars_total() const { return S + Nfv; }
};

/// Configuration of one root cut-generation run.
struct RootParams {
    std::string method = "rstrmip";      /// benders|strben|exact|rstr1|rstr2|rstrmip|bdd3
    std::string benders_method = "level";  /// level|cutpl
    double tol = 1e-6;        /// Relative cut-violation threshold.
    double gap_tol = 0.5;     /// Separation subproblem relative termination tolerance (delta).
    double pi0_coef = 1.0;    /// Normalization weight alpha of pi0.
    double level_param = 0.01;  /// Level-method parameter (LevelParam).
    int K = 10;               /// Per-round cut budget maxNcuts.
    bool newn = true;         /// true: eq. (20) ||beta||_1 normalization; false: eq. (19) ||pi||_1.
    bool mip = true;          /// true: MIP base-selection approximation eq. (28).
    bool early_stop = false;  /// Section 5.3 rule: stop after 5 rounds of <1% improvement.
    double time_limit = 3600.0;  /// Wall-clock budget (seconds).
};

/// Statistics of one root cut-generation run.
struct RootResult {
    std::vector<std::pair<double, double>> curve;  /// (elapsed seconds, LB) after each master solve.
    int nsubs = 0;              /// Scenario subproblem solves.
    int ncuts_benders = 0;      /// Benders cuts added.
    int ncuts_lag = 0;          /// Lagrangian cuts added.
    double t_master = 0.0;      /// Accumulated master solve time.
    double t_cutlp = 0.0;       /// Accumulated separation LP time.
    double t_cutqp = 0.0;       /// Accumulated separation QP time (BDD3).
    double t_basemip = 0.0;     /// Accumulated base-selection MIP time.
    double t_sub = 0.0;         /// Accumulated scenario subproblem time.
    double elapsed = 0.0;       /// Total wall-clock time.
    bool early_stopped = false; /// Whether the early-stop rule ended the run.
    double lp_bound = 0.0;      /// Bound after the initial Benders phase (= LP relaxation bound).
};

/**
 * @brief Dispatch a root method by params.method.
 *
 * The caller owns the Master so that LBC can keep the root cuts on the same
 * model when entering the B&C phase.
 * @throws std::runtime_error on unknown methods or failed solves (all
 *         root methods are fast-fail).
 */
RootResult run_root_method(SipProblem& prob, Master& M, const RootParams& params);

/**
 * @brief Benders phase (the author's addBenders semantics).
 *
 * @param method "level" (SSLP/SSLPV) or "cutpl" (SNIP).
 * @param init_mode When true, run the one-shot initialization round only.
 * @param tol Cut-violation tolerance.
 * @param deadline Absolute wall-clock deadline (now_sec() scale).
 * @param out Statistics receiver; with @p record_curve each round's bound is
 *        appended to out.curve (t measured relative to @p t0_ref).
 * @return Accumulated time spent in the phase.
 */
double benders_phase(SipProblem& prob, Master& M, const std::string& method, bool init_mode,
                     double tol, double deadline, RootResult& out, bool record_curve = false,
                     double t0_ref = 0.0);

}  // namespace lagcut
