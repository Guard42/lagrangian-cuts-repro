/** @file algorithms.cpp
 * @brief Root cut-generation algorithms, mirroring the author's master.py
 *        (addBenders / PureStrBenders / IterativeLag / IterRstrLag); BDD3 is
 *        reconstructed from the paper's section 5.1 description plus the
 *        author's poolplus snippet.
 */
#include "algorithms.h"

#include <algorithm>
#include <cmath>
#include <memory>

namespace lagcut {

namespace {

constexpr double INF = 1e308;

/// Debug switch (LAGCUT_TRACE=1 enables per-round stderr tracing).
const bool trace_dbg = [] {
    const char* v = std::getenv("LAGCUT_TRACE");
    return v != nullptr && v[0] == '1';
}();

/// Violation test: theta < value - tol*(|theta|+1).
bool violated(double theta, double value, double tol) {
    return theta < value - tol * (std::fabs(theta) + 1.0);
}

/// CutHistory solution-pool entry: (x..., second-stage cost), length Nfv+1.
using Pool = std::vector<std::vector<double>>;

/// Append one pool row "lpi <= sum_i coef_i*pi_i + coef[Nfv]*pi0" to the
/// separation model (mirrors the author's CutHistory constraints).
void add_pool_row(GrbModel& m, int lpii, int pii, int pi0i, const std::vector<double>& coef,
                  int Nfv) {
    std::vector<int> ci;
    std::vector<double> cv;
    ci.push_back(lpii);
    cv.push_back(1.0);
    for (int i = 0; i < Nfv; ++i) {
        if (coef[i] != 0.0) {
            ci.push_back(pii + i);
            cv.push_back(-coef[i]);
        }
    }
    if (coef[Nfv] != 0.0) {
        ci.push_back(pi0i);
        cv.push_back(-coef[Nfv]);
    }
    m.add_constr(ci, cv, 'L', 0.0, "pool");
}

/// Full-space separation model (Exact separation; also the unconstrained
/// separation of BDD3).
struct SepFull {
    std::unique_ptr<GrbModel> m;
    int pi0i = -1, lpii = -1, pii = -1;

    void build(SipProblem& prob, int s, const std::vector<double>& x, double theta_s,
               double pi0_coef) {
        int Nfv = prob.Nfv;
        m = std::make_unique<GrbModel>("sep_full_" + std::to_string(s), true);
        pi0i = m->add_vars(1, {-static_cast<double>(theta_s)}, 0.0, SipProblem::INF_UB, 'C',
                           "pi0");
        lpii = m->add_vars(1, {1.0}, -SipProblem::INF_UB, SipProblem::INF_UB, 'C', "lpi");
        std::vector<double> pio(Nfv);
        for (int i = 0; i < Nfv; ++i) pio[i] = -x[i];
        pii = m->add_vars(Nfv, pio, -SipProblem::INF_UB, SipProblem::INF_UB, 'C', "pi");
        m->add_vars(Nfv, std::vector<double>(Nfv, 0.0), 0.0, SipProblem::INF_UB, 'C', "abs");
        int absi = pii + Nfv;
        for (int i = 0; i < Nfv; ++i) {
            m->add_constr({pii + i, absi + i}, {1.0, -1.0}, 'L', 0.0, "abspos");
            m->add_constr({pii + i, absi + i}, {-1.0, -1.0}, 'L', 0.0, "absneg");
        }
        std::vector<int> ci;
        std::vector<double> cv;
        for (int i = 0; i < Nfv; ++i) {
            ci.push_back(absi + i);
            cv.push_back(1.0);
        }
        ci.push_back(pi0i);
        cv.push_back(pi0_coef);
        m->add_constr(ci, cv, 'L', 1.0, "norm");
        m->update();
    }
};

/// Restricted separation model (Rstr1/Rstr2): pi = sum_k beta_k * v^k over
/// the selected base vectors v^k.
struct SepRstr {
    std::unique_ptr<GrbModel> m;
    int pi0i = -1, lpii = -1, pii = -1;
    int base_size = 0;

    void build(SipProblem& prob, int s, const std::vector<double>& x, double theta_s,
               double pi0_coef, bool newn, const std::vector<std::vector<double>>& base) {
        int Nfv = prob.Nfv;
        base_size = static_cast<int>(base.size());
        m = std::make_unique<GrbModel>("sep_rstr_" + std::to_string(s), true);
        pi0i = m->add_vars(1, {-static_cast<double>(theta_s)}, 0.0, SipProblem::INF_UB, 'C',
                           "pi0");
        lpii = m->add_vars(1, {1.0}, -SipProblem::INF_UB, SipProblem::INF_UB, 'C', "lpi");
        int lami = m->add_vars(base_size, std::vector<double>(base_size, 0.0),
                               -SipProblem::INF_UB, SipProblem::INF_UB, 'C', "lam");
        std::vector<double> pio(Nfv);
        for (int i = 0; i < Nfv; ++i) pio[i] = -x[i];
        pii = m->add_vars(Nfv, pio, -SipProblem::INF_UB, SipProblem::INF_UB, 'C', "pi");
        for (int i = 0; i < Nfv; ++i) {
            std::vector<int> ci;
            std::vector<double> cv;
            ci.push_back(pii + i);
            cv.push_back(1.0);
            for (int k = 0; k < base_size; ++k) {
                if (base[k][i] != 0.0) {
                    ci.push_back(lami + k);
                    cv.push_back(-base[k][i]);
                }
            }
            m->add_constr(ci, cv, 'E', 0.0, "pidef");
        }
        if (newn) {
            // Equation (20): ||beta||_1 + alpha*pi0 <= 1.
            m->add_vars(base_size, std::vector<double>(base_size, 0.0), 0.0, SipProblem::INF_UB,
                        'C', "abslam");
            int absi = m->nvars() - base_size;
            for (int k = 0; k < base_size; ++k) {
                m->add_constr({lami + k, absi + k}, {1.0, -1.0}, 'L', 0.0, "abspos");
                m->add_constr({lami + k, absi + k}, {-1.0, -1.0}, 'L', 0.0, "absneg");
            }
            std::vector<int> ci;
            std::vector<double> cv;
            for (int k = 0; k < base_size; ++k) {
                ci.push_back(absi + k);
                cv.push_back(1.0);
            }
            ci.push_back(pi0i);
            cv.push_back(pi0_coef);
            m->add_constr(ci, cv, 'L', 1.0, "norm");
        } else {
            // Equation (19): ||pi||_1 + alpha*pi0 <= 1.
            m->add_vars(Nfv, std::vector<double>(Nfv, 0.0), 0.0, SipProblem::INF_UB, 'C',
                        "abspi");
            int absi = m->nvars() - Nfv;
            for (int i = 0; i < Nfv; ++i) {
                m->add_constr({pii + i, absi + i}, {1.0, -1.0}, 'L', 0.0, "abspos");
                m->add_constr({pii + i, absi + i}, {-1.0, -1.0}, 'L', 0.0, "absneg");
            }
            std::vector<int> ci;
            std::vector<double> cv;
            for (int i = 0; i < Nfv; ++i) {
                ci.push_back(absi + i);
                cv.push_back(1.0);
            }
            ci.push_back(pi0i);
            cv.push_back(pi0_coef);
            m->add_constr(ci, cv, 'L', 1.0, "norm");
        }
        m->update();
    }
};

/**
 * @brief MIP base-selection approximation of equation (28)
 *        (the author's scenmaxhat).
 *
 * Maximizes the predicted violation over multipliers expressed as a
 * combination of at most K stored cut vectors, subject to the CutHistory
 * pool rows. Mirrors the author's scenmaxhat construction one-to-one.
 * @param[in] allcuts Stored cut vectors (cutlist[s]).
 * @param[in] cut_hist_s Solution pool of scenario s (CutHistory[s]).
 * @param[out] base_out Selected base vectors (z indicators = 1).
 * @param[out] t_basemip Accumulated solve time.
 * @return The predicted violation (objective value).
 * @throws std::runtime_error on a failed solve (via optimize()).
 */
double solve_base_mip(SipProblem& prob, int s, const std::vector<double>& x, double theta_s,
                      double pi0_coef, const std::vector<std::vector<double>>& allcuts, int K,
                      const std::vector<std::vector<double>>& cut_hist_s,
                      std::vector<std::vector<double>>& base_out, double& t_basemip) {
    int Nfv = prob.Nfv;
    int L = static_cast<int>(allcuts.size());
    int Keff = std::min(K, L);
    GrbModel mip("base_mip_" + std::to_string(s), true);
    int pi0i = mip.add_vars(1, {-static_cast<double>(theta_s)}, 0.0, SipProblem::INF_UB, 'C',
                            "pi0");
    int lpii = mip.add_vars(1, {1.0}, -SipProblem::INF_UB, SipProblem::INF_UB, 'C', "lpi");
    int lami = mip.add_vars(L, std::vector<double>(L, 0.0), -SipProblem::INF_UB,
                            SipProblem::INF_UB, 'C', "lam");
    mip.add_vars(L, std::vector<double>(L, 0.0), 0.0, SipProblem::INF_UB, 'C', "abs");
    int absi = mip.nvars() - L;
    mip.add_vars(L, std::vector<double>(L, 0.0), 0.0, 1.0, 'B', "z");
    int zi = mip.nvars() - L;
    for (int k = 0; k < L; ++k) {
        mip.add_constr({lami + k, absi + k}, {1.0, -1.0}, 'L', 0.0, "abspos");
        mip.add_constr({lami + k, absi + k}, {-1.0, -1.0}, 'L', 0.0, "absneg");
        mip.add_constr({absi + k, zi + k}, {1.0, -1.0}, 'L', 0.0, "zlink");
    }
    std::vector<double> pio(Nfv);
    for (int i = 0; i < Nfv; ++i) pio[i] = -x[i];
    int pii = mip.add_vars(Nfv, pio, -SipProblem::INF_UB, SipProblem::INF_UB, 'C', "pi");
    for (int i = 0; i < Nfv; ++i) {
        std::vector<int> ci;
        std::vector<double> cv;
        ci.push_back(pii + i);
        cv.push_back(1.0);
        for (int k = 0; k < L; ++k) {
            if (allcuts[k][i] != 0.0) {
                ci.push_back(lami + k);
                cv.push_back(-allcuts[k][i]);
            }
        }
        mip.add_constr(ci, cv, 'E', 0.0, "pidef");
    }
    {
        std::vector<int> ci;
        std::vector<double> cv;
        for (int k = 0; k < L; ++k) {
            ci.push_back(zi + k);
            cv.push_back(1.0);
        }
        mip.add_constr(ci, cv, 'L', static_cast<double>(Keff), "kmax");
    }
    {
        std::vector<int> ci;
        std::vector<double> cv;
        for (int k = 0; k < L; ++k) {
            ci.push_back(absi + k);
            cv.push_back(1.0);
        }
        ci.push_back(pi0i);
        cv.push_back(pi0_coef);
        mip.add_constr(ci, cv, 'L', 1.0, "norm");
    }
    // CutHistory rows: lpi <= sum_i coef_i*pi_i + coef_N*pi0 (author's
    // scenmaxhat style).
    for (auto& coef : cut_hist_s) {
        add_pool_row(mip, lpii, pii, pi0i, coef, Nfv);
    }
    mip.update();
    double t0 = now_sec();
    mip.optimize("RstrMIP base-selection MIP");
    t_basemip += now_sec() - t0;
    double pred = mip.get_dbl_attr("ObjVal");
    auto zval = mip.get_dbl_array("X", zi, L);
    base_out.clear();
    for (int k = 0; k < L; ++k) {
        if (zval[k] > 0.5) {
            base_out.push_back(allcuts[k]);
        }
    }
    return pred;
}

/// Perfect-information initialization: evaluates Q-bar*(c, 1) per scenario
/// and stores the optimal plus pooled suboptimal solutions into each pool.
void perfect_info_init(SipProblem& prob, Pool* cut_hist, double t0, double time_limit,
                       RootResult& out) {
    for (int s = 0; s < prob.S; ++s) {
        double tlimit = std::max(time_limit - (now_sec() - t0), 0.0);
        double ts = now_sec();
        // First-stage costs are family-specific (SNIP: nd.c, all zeros;
        // SSLP/SSLPV: sd.c).
        std::vector<double> c0 = prob.family == SipProblem::Family::SNIP ? prob.nd.c : prob.sd.c;
        ScenSubResult r = prob.scen_sub_eval(s, c0, 1.0, tlimit);
        out.t_sub += now_sec() - ts;
        out.nsubs++;
        std::vector<double> entry(prob.Nfv + 1);
        for (int j = 0; j < prob.Nfv; ++j) entry[j] = r.xhat[j];
        entry[prob.Nfv] = r.yobjv;
        cut_hist[s].push_back(entry);
        for (auto& so : r.subopts) {
            cut_hist[s].push_back(so);
        }
    }
}

/// Append a scenario-subproblem result (incumbent + pool) to a pool.
void append_pool(SipProblem& prob, Pool& pool, const ScenSubResult& r) {
    for (auto& so : r.subopts) {
        pool.push_back(so);
    }
    std::vector<double> entry(prob.Nfv + 1);
    for (int j = 0; j < prob.Nfv; ++j) entry[j] = r.xhat[j];
    entry[prob.Nfv] = r.yobjv;
    pool.push_back(entry);
}

/**
 * @brief Solve a separation LP with a Method fallback chain (-1, 1, 0).
 *
 * Base-vector coefficients can reach the 1e5 scale, which occasionally
 * triggers Gurobi Status=12 (NUMERIC) on the default method; the fallback
 * chain recovers those cases.
 * @return true on OPTIMAL; on failure the caller skips cut generation for
 *         the current round ("no cut this round" is a documented outcome).
 */
bool solve_sep_lp(GrbModel& m, const char* what) {
    int methods[3] = {-1, 1, 0};
    int st = -1;
    for (int mi = 0; mi < 3; ++mi) {
        m.set_param_int("Method", methods[mi]);
        m.update();
        st = m.try_optimize();
        if (st == GRB_STATUS_OPTIMAL) {
            m.set_param_int("Method", -1);
            return true;
        }
    }
    m.set_param_int("Method", -1);
    if (trace_dbg) {
        std::fprintf(stderr, "[sep] %s failed, Status=%d\n", what, st);
    }
    return false;
}

/// Scenario probability.
inline double scen_prob(SipProblem& prob, int s) {
    return prob.family == SipProblem::Family::SNIP ? prob.nd.scen[s].prob : prob.sd.p[s];
}
inline double scen_cost(SipProblem& prob, int j) {
    return prob.family == SipProblem::Family::SNIP ? 0.0 : prob.sd.c[j];
}

}  // namespace

// -----------------------------------------------------------------------
// Benders phase (mirrors addBenders; with init_mode=false the full
// level/cutpl convergence loop runs)
// -----------------------------------------------------------------------
double benders_phase(SipProblem& prob, Master& M, const std::string& method, bool init_mode,
                     double tol, double deadline, RootResult& out, bool record_curve,
                     double t0_ref) {
    const int Nfv = M.Nfv;
    const int S = M.S;
    std::vector<double> x(Nfv, 0.0), theta(S, 0.0);

    if (init_mode) {
        M.zero_obj();
        M.model.update();
        double ts = now_sec();
        M.model.optimize("Master init (zero objective)");
        out.t_master += now_sec() - ts;
        auto sol = M.model.get_dbl_array("X", 0, M.model.nvars());
        for (int j = 0; j < Nfv; ++j) x[j] = sol[M.x0 + j];
        for (int s = 0; s < S; ++s) theta[s] = -INF;
        M.restore_obj();
        M.model.update();
    } else {
        M.model.update();
        double ts = now_sec();
        M.model.optimize("Master LP");
        out.t_master += now_sec() - ts;
        auto sol = M.model.get_dbl_array("X", 0, M.model.nvars());
        for (int j = 0; j < Nfv; ++j) x[j] = sol[M.x0 + j];
        for (int s = 0; s < S; ++s) theta[s] = sol[M.theta0 + s];
    }

    double benders_ub = INF;
    double lb = -INF;
    bool cont = true;
    bool have_x_old = false;
    std::vector<double> x_old;
    int iter = 0;

    while (cont && now_sec() < deadline) {
        iter++;
        cont = false;
        int cuts_this_iter = 0;
        double cur_obj = 0.0;
        for (int j = 0; j < Nfv; ++j) cur_obj += scen_cost(prob, j) * x[j];
        for (int s = 0; s < S; ++s) {
            SipProblem::BendersEval e = prob.benders_eval(s, x);
            bool add = init_mode || violated(theta[s], e.objv, tol);
            if (add) {
                M.add_benders_cut(s, e);
                cuts_this_iter++;
                if (method == "cutpl") {
                    cont = true;
                }
            }
            cur_obj += scen_prob(prob, s) * e.objv;
        }
        M.model.update();
        double ts = now_sec();
        M.model.optimize("Master LP (Benders phase)");
        out.t_master += now_sec() - ts;
        lb = M.model.get_dbl_attr("ObjVal");
        if (record_curve) {
            out.curve.emplace_back(now_sec() - t0_ref, lb);
        }
        auto sol = M.model.get_dbl_array("X", 0, M.model.nvars());
        for (int s = 0; s < S; ++s) theta[s] = sol[M.theta0 + s];

        if (cur_obj < benders_ub) {
            benders_ub = cur_obj;
        }
        if (trace_dbg) {
            fprintf(stderr,
                    "[bph] iter=%d lb=%.6f ub=%.6f cur_obj=%.6f method=%s init=%d\n", iter, lb,
                    benders_ub, cur_obj, method.c_str(), init_mode ? 1 : 0);
        }

        if (method == "level" && benders_ub > lb + tol * (std::fabs(lb) + 1.0)) {
            double dx = 0.0;
            if (have_x_old) {
                for (int j = 0; j < Nfv; ++j) dx += std::fabs(x[j] - x_old[j]);
            }
            if (iter == 1 || !have_x_old || dx > 1e-5) {
                cont = true;
            } else {
                // Projection stall: re-evaluate cuts at the master solution and
                // only allow exit when that solution satisfies every cut (i.e.
                // the master bound has reached the Benders LP relaxation).
                cuts_this_iter = 0;
                double cur2 = 0.0;
                for (int j = 0; j < Nfv; ++j) cur2 += scen_cost(prob, j) * sol[M.x0 + j];
                for (int s = 0; s < S; ++s) {
                    SipProblem::BendersEval e = prob.benders_eval(s, std::vector<double>(
                                                                     sol.begin() + M.x0,
                                                                     sol.begin() + M.x0 + Nfv));
                    if (violated(theta[s], e.objv, tol)) {
                        M.add_benders_cut(s, e);
                        cuts_this_iter++;
                    }
                    cur2 += scen_prob(prob, s) * e.objv;
                }
                if (cuts_this_iter > 0) {
                    cont = true;
                    for (int j = 0; j < Nfv; ++j) x[j] = sol[M.x0 + j];
                }
                if (cur2 < benders_ub) {
                    benders_ub = cur2;
                }
            }
        }

        if (method == "cutpl" && cont) {
            for (int j = 0; j < Nfv; ++j) x[j] = sol[M.x0 + j];
        }

        if (method == "level" && cont) {
            double lt = lb + 0.3 * (benders_ub - lb);
            std::vector<int> ci;
            std::vector<double> cv;
            for (int s = 0; s < S; ++s) {
                ci.push_back(M.theta0 + s);
                cv.push_back(scen_prob(prob, s));
            }
            for (int j = 0; j < Nfv; ++j) {
                ci.push_back(M.x0 + j);
                cv.push_back(scen_cost(prob, j));
            }
            int row = M.model.add_constr(ci, cv, 'L', lt, "level");
            // Projection center = this round's master LP solution (author:
            // quicksum((self.x - x_value)**2)).
            std::vector<int> xi(Nfv);
            std::vector<double> lin(Nfv), diag(Nfv, 1.0);
            for (int j = 0; j < Nfv; ++j) {
                xi[j] = M.x0 + j;
                lin[j] = -2.0 * sol[M.x0 + j];
            }
            M.model.set_obj_coeffs(xi, lin);
            M.model.add_qp_diag(xi, diag);
            M.model.update();
            double tq = now_sec();
            int qst = -1;
            {
                // Method 2 -> 1 -> 0 fallback (the QP can report INF_OR_UNBD
                // on large-S instances).
                int methods[3] = {2, 1, 0};
                for (int mi = 0; mi < 3 && qst != GRB_STATUS_OPTIMAL; ++mi) {
                    M.model.set_param_int("Method", methods[mi]);
                    M.model.update();
                    qst = M.model.try_optimize();
                }
                M.model.set_param_int("Method", -1);
            }
            out.t_master += now_sec() - tq;
            if (qst == GRB_STATUS_OPTIMAL) {
                auto qsol = M.model.get_dbl_array("X", 0, M.model.nvars());
                x_old = x;
                have_x_old = true;
                for (int j = 0; j < Nfv; ++j) x[j] = qsol[M.x0 + j];
            } else {
                // Unsolvable QP: fall back to a cutpl-style update (same path
                // as a projection stall).
                x_old = x;
                have_x_old = true;
                for (int j = 0; j < Nfv; ++j) x[j] = sol[M.x0 + j];
            }
            M.model.del_constr(row);
            M.model.clear_qp();
            M.restore_obj();
            M.model.update();
        }

        if (init_mode && iter >= 1) {
            cont = false;
        }
    }
    return lb;
}

// -----------------------------------------------------------------------
// StrBen loop (mirrors the author's PureStrBenders main loop; runs on the
// caller's Master)
// -----------------------------------------------------------------------
static void str_ben_loop(SipProblem& prob, Master& M, double deadline, double t0,
                         RootResult& out) {
    const int Nfv = M.Nfv, S = M.S;
    const double tol = 1e-4;  // Author's PureStrBenders default tol = 1e-4.
    bool cont = true;
    while (cont && now_sec() < deadline) {
        cont = false;
        M.model.update();
        double ts = now_sec();
        M.model.optimize("Master LP (StrBen)");
        out.t_master += now_sec() - ts;
        auto sol = M.model.get_dbl_array("X", 0, M.model.nvars());
        std::vector<double> x(Nfv), theta(S);
        for (int j = 0; j < Nfv; ++j) x[j] = sol[M.x0 + j];
        for (int s = 0; s < S; ++s) theta[s] = sol[M.theta0 + s];
        for (int s = 0; s < S; ++s) {
            SipProblem::BendersEval e = prob.benders_eval(s, x);
            std::vector<double> nsubg(Nfv);
            for (int j = 0; j < Nfv; ++j) nsubg[j] = -e.subg[j];
            double tlimit = std::max(deadline - now_sec(), 0.0);
            double tsub = now_sec();
            ScenSubResult r = prob.scen_sub_eval(s, nsubg, 1.0, tlimit);
            out.t_sub += now_sec() - tsub;
            out.nsubs++;
            // StrBen cut: theta_s >= sum_j subg_j x_j + ObjV.
            double sub_dot = 0.0;
            for (int j = 0; j < Nfv; ++j) sub_dot += e.subg[j] * x[j];
            std::vector<int> ci = {M.theta0 + s};
            std::vector<double> cv = {1.0};
            for (int j = 0; j < Nfv; ++j) {
                if (e.subg[j] != 0.0) {
                    ci.push_back(M.x0 + j);
                    cv.push_back(-e.subg[j]);
                }
            }
            if (violated(theta[s], sub_dot + r.objv, tol)) {
                M.model.add_constr(ci, cv, 'G', r.objv, "scut");
                M.ncuts_lag++;
                cont = true;
            }
        }
        M.model.update();
        double te = now_sec();
        M.model.optimize("Master LP (StrBen end)");
        out.t_master += now_sec() - te;
        double lbe = M.model.get_dbl_attr("ObjVal");
        out.curve.emplace_back(now_sec() - t0, lbe);
    }
}

RootResult run_str_benders(SipProblem& prob, Master& M, const RootParams& params) {
    RootResult out;
    double t0 = now_sec();
    double deadline = t0 + params.time_limit;
    benders_phase(prob, M, params.benders_method, true, 1e-4, deadline, out, false, t0);
    benders_phase(prob, M, params.benders_method, false, 1e-4, deadline, out, false, t0);
    out.lp_bound = M.model.get_dbl_attr("ObjVal");
    str_ben_loop(prob, M, deadline, t0, out);
    out.ncuts_benders = M.ncuts_benders;
    out.ncuts_lag = M.ncuts_lag;
    out.elapsed = now_sec() - t0;
    return out;
}

// -----------------------------------------------------------------------
// Exact separation (mirrors IterativeLag)
// -----------------------------------------------------------------------
RootResult run_exact(SipProblem& prob, Master& M, const RootParams& params) {
    RootResult out;
    double t0 = now_sec();
    double deadline = t0 + params.time_limit;
    benders_phase(prob, M, params.benders_method, true, 1e-4, deadline, out, false, t0);
    benders_phase(prob, M, params.benders_method, false, 1e-4, deadline, out, false, t0);
    out.lp_bound = M.model.get_dbl_attr("ObjVal");

    const int Nfv = M.Nfv, S = M.S;
    const double tol = params.tol;
    std::vector<Pool> cut_hist(S);
    perfect_info_init(prob, cut_hist.data(), t0, params.time_limit, out);

    bool find_cut = true;
    while (find_cut && now_sec() < deadline) {
        M.model.update();
        double ts = now_sec();
        M.model.optimize("Master LP (Exact)");
        out.t_master += now_sec() - ts;
        find_cut = false;
        auto sol = M.model.get_dbl_array("X", 0, M.model.nvars());
        std::vector<double> x(Nfv), theta(S);
        for (int j = 0; j < Nfv; ++j) x[j] = sol[M.x0 + j];
        for (int s = 0; s < S; ++s) theta[s] = sol[M.theta0 + s];

        for (int s = 0; s < S; ++s) {
            if (now_sec() > deadline) {
                break;
            }
            SepFull sep;
            sep.build(prob, s, x, theta[s], params.pi0_coef);
            for (auto& coef : cut_hist[s]) {
                add_pool_row(*sep.m, sep.lpii, sep.pii, sep.pi0i, coef, Nfv);
            }
            sep.m->update();
            double tc = now_sec();
            bool ok0 = solve_sep_lp(*sep.m, "Exact separation LP");
            out.t_cutlp += now_sec() - tc;
            if (!ok0) {
                continue;
            }
            double ub = sep.m->get_dbl_attr("ObjVal");
            auto sv = sep.m->get_dbl_array("X", 0, sep.m->nvars());
            std::vector<double> pi_hat(Nfv);
            for (int i = 0; i < Nfv; ++i) pi_hat[i] = sv[sep.pii + i];
            // Numerical clamp: within LP tolerance pi0 can come out slightly
            // negative, and a negative regCoefy makes the scenario MIP
            // unbounded.
            double pi0_hat = std::max(sv[sep.pi0i], 0.0);

            bool cont = true;
            int lag_iter = 0;
            double lpi_old = INF;
            double lb_best = -INF, pi0_best = 0.0, l_best = 0.0;
            std::vector<double> pi_best;
            while (cont && now_sec() < deadline) {
                lag_iter++;
                if (ub < tol * (std::fabs(theta[s]) + 1.0)) {
                    break;
                }
                double tlimit = std::max(deadline - now_sec(), 0.0);
                double tsub = now_sec();
                {
                    static const bool dbg = [] {
                        const char* v = std::getenv("LAGCUT_TRACE");
                        return v != nullptr && v[0] == '1';
                    }();
                    if (dbg) {
                        double pmin = 1e300, pmax = -1e300;
                        for (double v : pi_hat) {
                            pmin = std::min(pmin, v);
                            pmax = std::max(pmax, v);
                        }
                        std::fprintf(stderr, "[dbg] scen %d pi0hat=%.6e pi=[%.3e,%.3e]\n", s,
                                     pi0_hat, pmin, pmax);
                    }
                }
                ScenSubResult r = prob.scen_sub_eval(s, pi_hat, pi0_hat, tlimit);
                out.t_sub += now_sec() - tsub;
                out.nsubs++;
                for (auto& so : r.subopts) {
                    add_pool_row(*sep.m, sep.lpii, sep.pii, sep.pi0i, so, Nfv);
                }
                {
                    std::vector<double> entry(Nfv + 1);
                    for (int j = 0; j < Nfv; ++j) entry[j] = r.xhat[j];
                    entry[Nfv] = r.yobjv;
                    add_pool_row(*sep.m, sep.lpii, sep.pii, sep.pi0i, entry, Nfv);
                }
                append_pool(prob, cut_hist[s], r);

                double gap = r.objv - pi0_hat * theta[s];
                for (int j = 0; j < Nfv; ++j) gap -= pi_hat[j] * x[j];
                if (gap > lb_best) {
                    lb_best = gap;
                    pi_best = pi_hat;
                    pi0_best = pi0_hat;
                    l_best = r.objv;
                }
                sep.m->update();
                double tc2 = now_sec();
                bool okL = solve_sep_lp(*sep.m, "Exact separation LP (loop)");
                out.t_cutlp += now_sec() - tc2;
                if (!okL) {
                    cont = false;
                    break;
                }
                ub = sep.m->get_dbl_attr("ObjVal");

                if (ub - lb_best < params.gap_tol * ub || ub - lb_best < 1e-6 ||
                    lag_iter > 1000) {
                    cont = false;
                    if (pi0_best > 1e-6 &&
                        lb_best / pi0_best >= tol * (std::fabs(theta[s]) + 1.0)) {
                        M.add_lag_cut(s, pi0_best, pi_best, l_best);
                        find_cut = true;
                    }
                } else {
                    // Level step (Method 2 -> 1 -> 0 fallback).
                    bool qp_solved = true;
                    double lt = ub - 0.3 * (ub - lb_best);
                    std::vector<int> ci = {sep.lpii, sep.pi0i};
                    std::vector<double> cv = {1.0, -static_cast<double>(theta[s])};
                    for (int j = 0; j < Nfv; ++j) {
                        if (x[j] != 0.0) {
                            ci.push_back(sep.pii + j);
                            cv.push_back(-x[j]);
                        }
                    }
                    int ltrow = sep.m->add_constr(ci, cv, 'G', lt, "levelset");
                    sep.m->set_sense_max(false);
                    std::vector<int> qi(Nfv + 1);
                    std::vector<double> qlin(Nfv + 1), qdiag(Nfv + 1, 1.0);
                    for (int j = 0; j < Nfv; ++j) {
                        qi[j] = sep.pii + j;
                        qlin[j] = -2.0 * pi_hat[j];
                    }
                    qi[Nfv] = sep.pi0i;
                    qlin[Nfv] = -2.0 * pi0_hat;
                    sep.m->set_obj_coeffs(qi, qlin);
                    sep.m->add_qp_diag(qi, qdiag);
                    sep.m->set_param_int("Method", 2);
                    sep.m->update();
                    double tq = now_sec();
                    int st = sep.m->try_optimize();
                    out.t_cutqp += now_sec() - tq;
                    if (st != GRB_STATUS_OPTIMAL) {
                        sep.m->set_param_int("Method", 1);
                        sep.m->update();
                        st = sep.m->try_optimize();
                        if (st != GRB_STATUS_OPTIMAL) {
                            sep.m->set_param_int("Method", 0);
                            sep.m->update();
                            st = sep.m->try_optimize();
                            if (st != GRB_STATUS_OPTIMAL) {
                                qp_solved = false;
                            }
                        }
                    }
                    std::vector<double> pi_old = pi_hat;
                    double pi0_old = pi0_hat;
                    double lpi_new = lpi_old;
                    if (qp_solved) {
                        auto qv = sep.m->get_dbl_array("X", 0, sep.m->nvars());
                        for (int j = 0; j < Nfv; ++j) pi_hat[j] = qv[sep.pii + j];
                        pi0_hat = std::max(qv[sep.pi0i], 0.0);
                        lpi_new = qv[sep.lpii];
                    }
                    double dmax = 0.0;
                    for (int j = 0; j < Nfv; ++j) {
                        dmax = std::max(dmax, std::fabs(pi_hat[j] - pi_old[j]));
                    }
                    bool same =
                        !qp_solved || (dmax < 1e-10 && std::fabs(pi0_hat - pi0_old) < 1e-10 &&
                                       std::fabs(lpi_new - lpi_old) < 1e-10);
                    if (same) {
                        cont = false;
                        // Author's behavior: LB is not divided by pi0 here
                        // (master.py line 403).
                        if (pi0_best > 1e-6 && lb_best >= tol * (std::fabs(theta[s]) + 1.0)) {
                            M.add_lag_cut(s, pi0_best, pi_best, l_best);
                            find_cut = true;
                        }
                    }
                    lpi_old = lpi_new;
                    // Restore the separation model.
                    sep.m->del_constr(ltrow);
                    sep.m->clear_qp();
                    sep.m->set_sense_max(true);
                    sep.m->set_param_int("Method", -1);
                    {
                        std::vector<int> oi;
                        std::vector<double> ov;
                        oi.push_back(sep.pi0i);
                        ov.push_back(-theta[s]);
                        oi.push_back(sep.lpii);
                        ov.push_back(1.0);
                        for (int j = 0; j < Nfv; ++j) {
                            oi.push_back(sep.pii + j);
                            ov.push_back(-x[j]);
                        }
                        sep.m->set_obj_coeffs(oi, ov);
                    }
                    sep.m->update();
                }
            }
        }

        if (now_sec() < deadline) {
            benders_phase(prob, M, params.benders_method, false, 1e-4, deadline, out, false, t0);
        }
        M.model.update();
        double te = now_sec();
        M.model.optimize("Master LP (Exact end)");
        out.t_master += now_sec() - te;
        double primal_lb = M.model.get_dbl_attr("ObjVal");
        out.curve.emplace_back(now_sec() - t0, primal_lb);
    }
    out.ncuts_benders = M.ncuts_benders;
    out.ncuts_lag = M.ncuts_lag;
    out.elapsed = now_sec() - t0;
    return out;
}

// -----------------------------------------------------------------------
// Rstr1/Rstr2/RstrMIP (mirrors IterRstrLag)
// -----------------------------------------------------------------------
RootResult run_rstr_lag(SipProblem& prob, Master& M, const RootParams& params) {
    RootResult out;
    double t0 = now_sec();
    double deadline = t0 + params.time_limit;
    if (trace_dbg) fprintf(stderr, "[rstr] begin benders init\n");
    benders_phase(prob, M, params.benders_method, true, 1e-4, deadline, out, false, t0);
    if (trace_dbg) fprintf(stderr, "[rstr] benders init done, full phase\n");
    benders_phase(prob, M, params.benders_method, false, 1e-4, deadline, out, false, t0);
    if (trace_dbg) fprintf(stderr, "[rstr] benders full done\n");
    double lp_bnd = M.model.get_dbl_attr("ObjVal");
    out.lp_bound = lp_bnd;
    out.curve.emplace_back(now_sec() - t0, lp_bnd);

    const int Nfv = M.Nfv, S = M.S;
    const double tol = params.tol;
    std::vector<Pool> cut_hist(S);
    perfect_info_init(prob, cut_hist.data(), t0, params.time_limit, out);

    bool find_cut = true;
    bool stop_condt = false;
    int iter_now = 0;
    while (find_cut && now_sec() < deadline && !stop_condt) {
        iter_now++;
        // Round start: solve the master and record the bound.
        M.model.update();
        double ts = now_sec();
        M.model.optimize("Master LP (Rstr)");
        out.t_master += now_sec() - ts;
        out.curve.emplace_back(now_sec() - t0, M.model.get_dbl_attr("ObjVal"));
        find_cut = false;
        auto sol = M.model.get_dbl_array("X", 0, M.model.nvars());
        std::vector<double> x(Nfv), theta(S);
        for (int j = 0; j < Nfv; ++j) x[j] = sol[M.x0 + j];
        for (int s = 0; s < S; ++s) theta[s] = sol[M.theta0 + s];

        // Base selection.
        std::vector<int> scen_set;
        std::vector<std::vector<std::vector<double>>> coef_base(S);
        if (params.mip) {
            for (int s = 0; s < S; ++s) {
                double pred = solve_base_mip(prob, s, x, theta[s], params.pi0_coef,
                                             M.cutlist[s], params.K, cut_hist[s], coef_base[s],
                                             out.t_basemip);
                if (trace_dbg && iter_now == 1) {
                    double cmin = 1e300, cmax = -1e300;
                    for (auto& e : cut_hist[s]) {
                        cmin = std::min(cmin, e[Nfv]);
                        cmax = std::max(cmax, e[Nfv]);
                    }
                    std::fprintf(stderr,
                                 "[dbg0] s=%d pool=%d coefN=[%.4f,%.4f] pred=%.4f base=%d "
                                 "theta=%.3f\n",
                                 s, static_cast<int>(cut_hist[s].size()), cmin, cmax, pred,
                                 static_cast<int>(coef_base[s].size()), theta[s]);
                }
                if (pred <= tol * (std::fabs(theta[s]) + 1.0)) {
                    continue;
                }
                scen_set.push_back(s);
            }
        } else {
            for (int s = 0; s < S; ++s) {
                int L = static_cast<int>(M.cutlist[s].size());
                int Keff = std::min(params.K, L);
                coef_base[s].assign(M.cutlist[s].end() - Keff, M.cutlist[s].end());
                scen_set.push_back(s);
            }
        }

        for (int s : scen_set) {
            if (now_sec() > deadline) {
                break;
            }
            SepRstr sep;
            sep.build(prob, s, x, theta[s], params.pi0_coef, params.newn, coef_base[s]);
            for (auto& coef : cut_hist[s]) {
                add_pool_row(*sep.m, sep.lpii, sep.pii, sep.pi0i, coef, Nfv);
            }
            sep.m->update();
            double tc = now_sec();
            bool ok0 = solve_sep_lp(*sep.m, "Rstr separation LP");
            out.t_cutlp += now_sec() - tc;
            if (!ok0) {
                continue;
            }
            double ub = sep.m->get_dbl_attr("ObjVal");
            auto sv = sep.m->get_dbl_array("X", 0, sep.m->nvars());
            std::vector<double> pi_hat(Nfv);
            for (int i = 0; i < Nfv; ++i) pi_hat[i] = sv[sep.pii + i];
            // Numerical clamp: same reason as above (a negative regCoefy
            // would make the scenario MIP unbounded).
            double pi0_hat = std::max(sv[sep.pi0i], 0.0);

            bool cont = true;
            int r_iter = 0;
            double lpi_old = INF;
            double lb_best = -INF, pi0_best = pi0_hat, l_best = 0.0;
            std::vector<double> pi_best = pi_hat;
            while (cont && now_sec() < deadline) {
                r_iter++;
                if (ub < tol * (std::fabs(theta[s]) + 1.0)) {
                    break;
                }
                double tlimit = std::max(deadline - now_sec(), 0.0);
                double tsub = now_sec();
                {
                    static const bool dbg = [] {
                        const char* v = std::getenv("LAGCUT_TRACE");
                        return v != nullptr && v[0] == '1';
                    }();
                    if (dbg) {
                        double pmin = 1e300, pmax = -1e300;
                        for (double v : pi_hat) {
                            pmin = std::min(pmin, v);
                            pmax = std::max(pmax, v);
                        }
                        std::fprintf(stderr, "[dbg] scen %d pi0hat=%.6e pi=[%.3e,%.3e]\n", s,
                                     pi0_hat, pmin, pmax);
                    }
                }
                ScenSubResult r = prob.scen_sub_eval(s, pi_hat, pi0_hat, tlimit);
                out.t_sub += now_sec() - tsub;
                out.nsubs++;
                for (auto& so : r.subopts) {
                    add_pool_row(*sep.m, sep.lpii, sep.pii, sep.pi0i, so, Nfv);
                }
                {
                    std::vector<double> entry(Nfv + 1);
                    for (int j = 0; j < Nfv; ++j) entry[j] = r.xhat[j];
                    entry[Nfv] = r.yobjv;
                    add_pool_row(*sep.m, sep.lpii, sep.pii, sep.pi0i, entry, Nfv);
                }
                append_pool(prob, cut_hist[s], r);

                double gap = r.bestbound - pi0_hat * theta[s];
                for (int j = 0; j < Nfv; ++j) gap -= pi_hat[j] * x[j];
                if (gap > lb_best) {
                    lb_best = gap;
                    pi_best = pi_hat;
                    pi0_best = pi0_hat;
                    l_best = r.bestbound;
                }
                sep.m->update();
                double tc2 = now_sec();
                bool okL = solve_sep_lp(*sep.m, "Rstr separation LP (loop)");
                out.t_cutlp += now_sec() - tc2;
                if (!okL) {
                    cont = false;
                    break;
                }
                ub = sep.m->get_dbl_attr("ObjVal");

                if (ub - lb_best < params.gap_tol * ub || ub - lb_best < 1e-6 ||
                    r_iter > 1000) {
                    cont = false;
                    bool added = pi0_best > 1e-6 &&
                                 lb_best / pi0_best >= tol * (std::fabs(theta[s]) + 1.0);
                    if (added) {
                        M.add_lag_cut(s, pi0_best, pi_best, l_best);
                        find_cut = true;
                    }
                    if (trace_dbg) {
                        std::fprintf(stderr,
                                     "[dbg2] s=%d ub=%.4f lb_best=%.4f pi0=%.2e lbest=%.4f "
                                     "added=%d\n",
                                     s, ub, lb_best, pi0_best, l_best, added ? 1 : 0);
                    }
                } else {
                    // The author has no level step here: re-read the current
                    // solution and check the same-solution termination.
                    std::vector<double> pi_old = pi_hat;
                    double pi0_old = pi0_hat;
                    auto rv = sep.m->get_dbl_array("X", 0, sep.m->nvars());
                    for (int j = 0; j < Nfv; ++j) pi_hat[j] = rv[sep.pii + j];
                    pi0_hat = std::max(rv[sep.pi0i], 0.0);
                    double lpi_new = rv[sep.lpii];
                    double dmax = 0.0;
                    for (int j = 0; j < Nfv; ++j) {
                        dmax = std::max(dmax, std::fabs(pi_hat[j] - pi_old[j]));
                    }
                    if (dmax < 1e-10 && std::fabs(pi0_hat - pi0_old) < 1e-10 &&
                        std::fabs(lpi_new - lpi_old) < 1e-10) {
                        cont = false;
                        // Author's behavior: LB is not divided by pi0 here
                        // (master.py line 746).
                        if (pi0_best > 1e-6 && lb_best >= tol * (std::fabs(theta[s]) + 1.0)) {
                            M.add_lag_cut(s, pi0_best, pi_best, l_best);
                            find_cut = true;
                        }
                    }
                    lpi_old = lpi_new;
                }
            }
        }

        if (now_sec() < deadline) {
            benders_phase(prob, M, params.benders_method, false, 1e-4, deadline, out, false, t0);
        }
        M.model.update();
        double te = now_sec();
        M.model.optimize("Master LP (Rstr end)");
        out.t_master += now_sec() - te;
        out.curve.emplace_back(now_sec() - t0, M.model.get_dbl_attr("ObjVal"));

        // Section 5.3 early stop: the last 5 recorded rounds closed less than
        // 1% of the already-closed gap.
        if (params.early_stop && out.curve.size() >= 6) {
            size_t n = out.curve.size();
            double a = out.curve[n - 1].second;
            double b = out.curve[n - 6].second;
            double c0 = out.curve[0].second;
            if (a - b < 0.01 * (a - c0)) {
                stop_condt = true;
                out.early_stopped = true;
            }
        }
    }
    out.ncuts_benders = M.ncuts_benders;
    out.ncuts_lag = M.ncuts_lag;
    out.elapsed = now_sec() - t0;
    return out;
}

// -----------------------------------------------------------------------
// BDD3 (Rahmaniani-style multi-phase: StrBen phase + regularized
// Lagrangian phase).
//
// Regularization follows the author's poolplus snippet: choose the
// multiplier closest to the dual-weighted aggregate of the master's
// Benders cut duals while keeping at least a delta0 fraction of the
// violation upper bound; with delta0 > 1 (SNIP) the floor degenerates to
// no violation requirement.
// -----------------------------------------------------------------------
RootResult run_bdd3(SipProblem& prob, Master& M, const RootParams& params) {
    RootResult out;
    double t0 = now_sec();
    double deadline = t0 + params.time_limit;
    benders_phase(prob, M, params.benders_method, true, 1e-4, deadline, out, false, t0);
    benders_phase(prob, M, params.benders_method, false, 1e-4, deadline, out, false, t0);
    out.lp_bound = M.model.get_dbl_attr("ObjVal");

    // Phase A: StrBen (per the paper, BDD first generates strengthened
    // Benders cuts).
    str_ben_loop(prob, M, deadline, t0, out);

    const int Nfv = M.Nfv, S = M.S;
    const double tol = params.tol;
    std::vector<Pool> cut_hist(S);
    perfect_info_init(prob, cut_hist.data(), t0, params.time_limit, out);
    const double floor_frac = params.level_param <= 1.0 ? params.level_param : 0.0;

    bool find_cut = true;
    while (now_sec() < deadline) {
        // BDD semantics: loop until the time limit (the author's
        // implementation runs the full 3600 s; cuts appear as the pool
        // matures).
        find_cut = false;
        M.model.update();
        double ts = now_sec();
        M.model.optimize("Master LP (BDD)");
        out.t_master += now_sec() - ts;
        auto sol = M.model.get_dbl_array("X", 0, M.model.nvars());
        std::vector<double> x(Nfv), theta(S);
        for (int j = 0; j < Nfv; ++j) x[j] = sol[M.x0 + j];
        for (int s = 0; s < S; ++s) theta[s] = sol[M.theta0 + s];
        auto pi_all = M.model.get_dbl_array("Pi", 0, M.model.ncons());

        for (int s = 0; s < S; ++s) {
            if (now_sec() > deadline) break;
            if (M.bender_rows[s].empty()) continue;
            // Aggregate the Benders cut duals (author's poolplus snippet).
            std::vector<double> subg(Nfv, 0.0);
            for (size_t k = 0; k < M.bender_rows[s].size(); ++k) {
                double pk = pi_all[M.bender_rows[s][k]];
                for (int i = 0; i < Nfv; ++i) {
                    subg[i] += pk * M.cutlist[s][k][i];
                }
            }
            double ps = scen_prob(prob, s);
            for (int i = 0; i < Nfv; ++i) subg[i] /= ps;
            double normsum = 1.0;
            for (int i = 0; i < Nfv; ++i) normsum += std::fabs(subg[i]);
            std::vector<double> pibar(Nfv);
            for (int i = 0; i < Nfv; ++i) pibar[i] = subg[i] / normsum;
            double pi0bar = 1.0 / normsum;

            // Unconstrained separation upper bound.
            SepFull sep;
            sep.build(prob, s, x, theta[s], params.pi0_coef);
            for (auto& coef : cut_hist[s]) {
                add_pool_row(*sep.m, sep.lpii, sep.pii, sep.pi0i, coef, Nfv);
            }
            sep.m->update();
            double tc = now_sec();
            bool okB = solve_sep_lp(*sep.m, "BDD unconstrained separation LP");
            out.t_cutlp += now_sec() - tc;
            if (!okB) {
                continue;
            }
            double obj_ub = sep.m->get_dbl_attr("ObjVal");
            if (obj_ub <= tol * (std::fabs(theta[s]) + 1.0)) {
                continue;
            }
            // Keep the unconstrained separation solution as fallback multipliers.
            auto sv0 = sep.m->get_dbl_array("X", 0, sep.m->nvars());
            std::vector<double> pi_star(Nfv);
            for (int j = 0; j < Nfv; ++j) pi_star[j] = sv0[sep.pii + j];
            double pi0_star = std::max(sv0[sep.pi0i], 0.0);
            // delta0-regularized QP: closest point with violation >=
            // floor * objUB.
            std::vector<int> ci = {sep.lpii, sep.pi0i};
            std::vector<double> cv = {1.0, -static_cast<double>(theta[s])};
            for (int j = 0; j < Nfv; ++j) {
                if (x[j] != 0.0) {
                    ci.push_back(sep.pii + j);
                    cv.push_back(-x[j]);
                }
            }
            int ltrow = sep.m->add_constr(ci, cv, 'G', floor_frac * obj_ub, "floor");
            sep.m->set_sense_max(false);
            std::vector<int> qi(Nfv + 1);
            std::vector<double> qlin(Nfv + 1), qdiag(Nfv + 1, 1.0);
            for (int j = 0; j < Nfv; ++j) {
                qi[j] = sep.pii + j;
                qlin[j] = -2.0 * pibar[j];
            }
            qi[Nfv] = sep.pi0i;
            qlin[Nfv] = -2.0 * pi0bar;
            sep.m->set_obj_coeffs(qi, qlin);
            sep.m->add_qp_diag(qi, qdiag);
            sep.m->set_param_int("Method", 0);
            sep.m->set_param_dbl("TimeLimit", 10.0);
            sep.m->update();
            double tq = now_sec();
            int st = sep.m->try_optimize();
            out.t_cutqp += now_sec() - tq;
            sep.m->set_param_dbl("TimeLimit", std::max(deadline - now_sec(), 0.0));
            std::vector<double> pi_hat;
            double pi0_hat = 0.0;
            if (st == GRB_STATUS_OPTIMAL) {
                auto qv = sep.m->get_dbl_array("X", 0, sep.m->nvars());
                for (int j = 0; j < Nfv; ++j) pi_hat.push_back(qv[sep.pii + j]);
                pi0_hat = std::max(qv[sep.pi0i], 0.0);
            }
            // Fall back to the unconstrained multipliers when the QP fails or
            // pi0 degenerates.
            if (st != GRB_STATUS_OPTIMAL || pi0_hat < 1e-6) {
                pi_hat = pi_star;
                pi0_hat = pi0_star;
            }
            if (pi0_hat >= 1e-6) {
                double tlimit = std::max(deadline - now_sec(), 0.0);
                double tsub = now_sec();
                ScenSubResult r = prob.scen_sub_eval(s, pi_hat, pi0_hat, tlimit);
                out.t_sub += now_sec() - tsub;
                out.nsubs++;
                append_pool(prob, cut_hist[s], r);
                double gap = r.bestbound - pi0_hat * theta[s];
                for (int j = 0; j < Nfv; ++j) gap -= pi_hat[j] * x[j];
                if (trace_dbg) {
                    fprintf(stderr,
                            "[bdd] s=%d objub=%.4f st=%d pi0=%.2e gap=%.4f thr=%.4f "
                            "qpfallback=%d\n",
                            s, obj_ub, st, pi0_hat, gap,
                            tol * (std::fabs(theta[s]) + 1.0),
                            (st != GRB_STATUS_OPTIMAL || pi0_hat < 1e-6 ||
                             pi_hat.data() == pi_star.data())
                                ? 1
                                : 0);
                }
                if (gap / pi0_hat >= tol * (std::fabs(theta[s]) + 1.0)) {
                    M.add_lag_cut(s, pi0_hat, pi_hat, r.bestbound);
                    find_cut = true;
                }
            } else if (trace_dbg) {
                fprintf(stderr, "[bdd] s=%d skip pi0=%.2e objub=%.4f st=%d\n", s, pi0_hat,
                        obj_ub, st);
            }
            // Restore.
            sep.m->del_constr(ltrow);
            sep.m->clear_qp();
            sep.m->set_sense_max(true);
            sep.m->set_param_int("Method", -1);
            {
                std::vector<int> oi;
                std::vector<double> ov;
                oi.push_back(sep.pi0i);
                ov.push_back(-theta[s]);
                oi.push_back(sep.lpii);
                ov.push_back(1.0);
                for (int j = 0; j < Nfv; ++j) {
                    oi.push_back(sep.pii + j);
                    ov.push_back(-x[j]);
                }
                sep.m->set_obj_coeffs(oi, ov);
            }
            sep.m->update();
        }

        if (now_sec() < deadline) {
            benders_phase(prob, M, params.benders_method, false, 1e-4, deadline, out, false, t0);
        }
        M.model.update();
        double te = now_sec();
        M.model.optimize("Master LP (BDD end)");
        out.t_master += now_sec() - te;
        out.curve.emplace_back(now_sec() - t0, M.model.get_dbl_attr("ObjVal"));
    }
    out.ncuts_benders = M.ncuts_benders;
    out.ncuts_lag = M.ncuts_lag;
    out.elapsed = now_sec() - t0;
    return out;
}

// -----------------------------------------------------------------------
// Dispatcher (the caller owns the Master so LBC can carry the root cuts
// into the B&C phase)
// -----------------------------------------------------------------------
RootResult run_root_method(SipProblem& prob, Master& M, const RootParams& params) {
    if (params.method == "benders") {
        RootResult out;
        double t0 = now_sec();
        double deadline = t0 + params.time_limit;
        benders_phase(prob, M, params.benders_method, true, 1e-4, deadline, out, false, t0);
        benders_phase(prob, M, params.benders_method, false, 1e-4, deadline, out, true, t0);
        out.lp_bound = out.curve.empty() ? 0.0 : out.curve.front().second;
        out.ncuts_benders = M.ncuts_benders;
        out.elapsed = now_sec() - t0;
        return out;
    }
    if (params.method == "strben") {
        return run_str_benders(prob, M, params);
    }
    if (params.method == "exact") {
        return run_exact(prob, M, params);
    }
    if (params.method == "rstr1" || params.method == "rstr2" || params.method == "rstrmip") {
        RootParams p2 = params;
        if (params.method == "rstr1") {
            p2.newn = false;
            p2.mip = false;
        } else if (params.method == "rstr2") {
            p2.newn = true;
            p2.mip = false;
        } else {
            p2.newn = true;
            p2.mip = true;
        }
        return run_rstr_lag(prob, M, p2);
    }
    if (params.method == "bdd3") {
        return run_bdd3(prob, M, params);
    }
    throw std::runtime_error("Unknown root method: " + params.method);
}

}  // namespace lagcut
