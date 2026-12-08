/** @file problem.h
 * @brief Two-stage stochastic IP container: instance data plus per-scenario
 *        models (scenario MIP for Q-bar evaluation, recourse model, Benders
 *        LP) and the solve primitives built on top of them.
 *
 * Semantics mirror the author's Python code (master.py and the per-family
 * sslpMaster/sslpvMaster/snipMaster modules) one-to-one: model layouts,
 * objective rewiring and RHS-variable capacity constraints follow
 * Initialize/SolveScenSub/SolveBendersSub/SolveRecourse.
 */
#pragma once

#include <algorithm>
#include <cmath>
#include <cstdio>
#include <cstdlib>
#include <memory>
#include <vector>

#include "instance.h"
#include "model.h"

namespace lagcut {

/// Status-leak self-check switch: with LAGCUT_TRACE=1 the shared SNIP LP is
/// re-read after mutation to verify that restored attributes are back to zero.
inline const bool trace_dbg2 = [] {
    const char* v = std::getenv("LAGCUT_TRACE");
    return v != nullptr && v[0] == '1';
}();

/// Result of one scenario-subproblem evaluation (author's SolveScenSub).
struct ScenSubResult {
    double objv = 0.0;                         /// Author's ObjReturn (pi'x + pi0*second stage).
    std::vector<double> xhat;                  /// First-stage solution xHat.
    double yobjv = 0.0;                        /// Second-stage feasible cost at xHat (yObjV).
    std::vector<std::vector<double>> subopts;  /// Suboptimal solution pool; entries (x..., cost).
    double bestbound = 0.0;                    /// MIP dual bound (BestBound).
};

/**
 * @brief SIP problem container owning all per-scenario Gurobi models.
 *
 * Model inventory:
 * - scen_mip[s]: scenario MIP, variable layout [x(Nfv) | y(n*m) | y0(m)]
 *   (SNIP: [x(Nfv) | y(n)]), used for Q-bar evaluations and pool mining.
 * - scen_rc[s]: recourse model (SSLP keeps binary y; SSLPV/SNIP continuous),
 *   capacity RHS re-wired per evaluation.
 * - scen_lp[s] / snip_lp: Benders LPs (continuous relaxation of the recourse,
 *   equivalent to the author's scenrc.relax()); SNIP shares a single LP.
 */
class SipProblem {
public:
    static constexpr double INF_UB = 1e30;  /// Gurobi treats bounds >= 1e30 as infinite.

    enum class Family { SSLP, SSLPV, SNIP };

    Family family;
    SslpData sd;  /// SSLP/SSLPV instance data.
    SnipData nd;  /// SNIP instance data.
    int Nfv = 0;  /// First-stage variable count.
    int S = 0;    /// Scenario count.

    std::vector<std::unique_ptr<GrbModel>> scen_mip;  /// Scenario MIPs (one per scenario).
    int mip_y_start = 0;                              /// y block offset inside scen_mip.
    int mip_y0_start = -1;                            /// y0 block offset (-1 for SNIP).
    std::vector<std::unique_ptr<GrbModel>> scen_rc;   /// Recourse models (SSLP binary y).
    int rc_y0_start = -1;                             /// y0 offset inside scen_rc.
    std::vector<int> rc_capcon;  /// Flattened capacity rows: scenario s owns [s*m, (s+1)*m).
    std::vector<std::unique_ptr<GrbModel>> scen_lp;  /// Benders LPs, one per scenario.
    std::unique_ptr<GrbModel> snip_lp;               /// Shared SNIP recourse/Benders LP.
    int lp_y0_start = -1;                            /// y0 offset inside scen_lp.
    std::vector<int> lp_capcon;   /// Capacity rows, flattened as rc_capcon.
    std::vector<int> lp_subgcon;  /// Interdictable-arc rows of the shared SNIP LP.

    explicit SipProblem(Family fam) : family(fam) {}

    /**
     * @brief Build all SSLP/SSLPV models (mirrors Initialize of
     *        sslpMaster/sslpvMaster).
     *
     * SSLP keeps binary y; SSLPV uses continuous y and splits the first
     * stage into m binary x^b followed by m continuous x^n with linking
     * constraints x^n <= x^b.
     * @throws std::runtime_error on any Gurobi call failure (fast-fail).
     */
    void build_sslp(const SslpData& data) {
        sd = data;
        Nfv = sd.Nfv;
        S = sd.S;
        int n = sd.n, m = sd.m;
        bool int_y = (family == Family::SSLP);  // SSLP: binary y; SSLPV: continuous y.
        int ycount = n * m;
        for (int s = 0; s < S; ++s) {
            // Scenario MIP.
            auto mip = std::make_unique<GrbModel>("scen_mip_" + std::to_string(s));
            std::vector<double> xobj(Nfv);
            for (int j = 0; j < Nfv; ++j) xobj[j] = sd.c[j];
            if (family == Family::SSLPV) {
                // First m binary, next m continuous on [0,1] (author's sslpvMaster).
                mip->add_vars(m, std::vector<double>(xobj.begin(), xobj.begin() + m), 0.0, 1.0,
                              'B', "xb");
                mip->add_vars(m, std::vector<double>(xobj.begin() + m, xobj.end()), 0.0, 1.0, 'C',
                              "xn");
            } else {
                mip->add_vars(Nfv, xobj, 0.0, 1.0, 'B', "x");
            }
            int ys = mip->nvars();
            {
                std::vector<double> yobj(ycount);
                for (int i = 0; i < n; ++i) {
                    for (int j = 0; j < m; ++j) {
                        yobj[static_cast<size_t>(i) * m + j] =
                            -1.0 * sd.q[static_cast<size_t>(i) * m + j];
                    }
                }
                char yt = int_y ? 'B' : 'C';
                mip->add_vars(ycount, yobj, 0.0, 1.0, yt, "y");
            }
            int y0s = mip->nvars();
            {
                std::vector<double> y0obj(m);
                for (int j = 0; j < m; ++j) y0obj[j] = sd.q0[j];
                mip->add_vars(m, y0obj, 0.0, INF_UB, 'C', "y0");
            }
            std::vector<int> ci;
            std::vector<double> cv;
            for (int j = 0; j < m; ++j) {
                if (family == Family::SSLPV) {
                    ci = {j + m, j};
                    cv = {1.0, -1.0};
                    mip->add_constr(ci, cv, 'L', 0.0, "xlink");
                }
                // sum_i d_ij y_ij - y0_j <= u*x_j
                // (SSLPV: u(1-rho)*x_j + u*rho*x_{j+m}).
                ci.clear();
                cv.clear();
                for (int i = 0; i < n; ++i) {
                    ci.push_back(ys + static_cast<size_t>(i) * m + j);
                    cv.push_back(sd.d[static_cast<size_t>(i) * m + j]);
                }
                ci.push_back(y0s + j);
                cv.push_back(-1.0);
                if (family == Family::SSLPV) {
                    ci.push_back(j);
                    cv.push_back(-sd.u * (1.0 - sd.rho));
                    ci.push_back(j + m);
                    cv.push_back(-sd.u * sd.rho);
                } else {
                    ci.push_back(j);
                    cv.push_back(-sd.u);
                }
                mip->add_constr(ci, cv, 'L', 0.0, "cap");
            }
            for (int i = 0; i < n; ++i) {
                ci.clear();
                cv.clear();
                for (int j = 0; j < m; ++j) {
                    ci.push_back(ys + static_cast<size_t>(i) * m + j);
                    cv.push_back(1.0);
                }
                mip->add_constr(ci, cv, 'E', sd.h[static_cast<size_t>(i) * S + s], "hsum");
            }
            mip->update();
            mip_y_start = ys;
            mip_y0_start = y0s;
            scen_mip.push_back(std::move(mip));

            // Recourse model (capacity constraints with rewritable RHS).
            auto rc = std::make_unique<GrbModel>("scen_rc_" + std::to_string(s));
            {
                std::vector<double> yobj(ycount);
                for (int i = 0; i < n; ++i) {
                    for (int j = 0; j < m; ++j) {
                        yobj[static_cast<size_t>(i) * m + j] =
                            -sd.q[static_cast<size_t>(i) * m + j];
                    }
                }
                char yt = int_y ? 'B' : 'C';
                rc->add_vars(ycount, yobj, 0.0, 1.0, yt, "y");
                std::vector<double> y0obj(m);
                for (int j = 0; j < m; ++j) y0obj[j] = sd.q0[j];
                rc->add_vars(m, y0obj, 0.0, INF_UB, 'C', "y0");
            }
            int ry0 = n * m;
            for (int j = 0; j < m; ++j) {
                std::vector<int> ci;
                std::vector<double> cv;
                for (int i = 0; i < n; ++i) {
                    ci.push_back(static_cast<size_t>(i) * m + j);
                    cv.push_back(sd.d[static_cast<size_t>(i) * m + j]);
                }
                ci.push_back(ry0 + j);
                cv.push_back(-1.0);
                rc_capcon.push_back(rc->add_constr(ci, cv, 'L', 0.0, "xconstr"));
            }
            for (int i = 0; i < n; ++i) {
                std::vector<int> ci;
                std::vector<double> cv;
                for (int j = 0; j < m; ++j) {
                    ci.push_back(static_cast<size_t>(i) * m + j);
                    cv.push_back(1.0);
                }
                rc->add_constr(ci, cv, 'E', sd.h[static_cast<size_t>(i) * S + s], "hsum");
            }
            rc->update();
            rc_y0_start = ycount;
            scen_rc.push_back(std::move(rc));

            // Benders LP: continuous relaxation of the recourse, equivalent to
            // the author's scenrc.relax().
            auto lp = std::make_unique<GrbModel>("scen_lp_" + std::to_string(s));
            {
                std::vector<double> yobj(ycount);
                for (int i = 0; i < n; ++i) {
                    for (int j = 0; j < m; ++j) {
                        yobj[static_cast<size_t>(i) * m + j] =
                            -sd.q[static_cast<size_t>(i) * m + j];
                    }
                }
                lp->add_vars(ycount, yobj, 0.0, 1.0, 'C', "y");
                std::vector<double> y0obj(m);
                for (int j = 0; j < m; ++j) y0obj[j] = sd.q0[j];
                lp->add_vars(m, y0obj, 0.0, INF_UB, 'C', "y0");
                int ly0 = n * m;
                for (int j = 0; j < m; ++j) {
                    std::vector<int> ci;
                    std::vector<double> cv;
                    for (int i = 0; i < n; ++i) {
                        ci.push_back(static_cast<size_t>(i) * m + j);
                        cv.push_back(sd.d[static_cast<size_t>(i) * m + j]);
                    }
                    ci.push_back(ly0 + j);
                    cv.push_back(-1.0);
                    lp_capcon.push_back(lp->add_constr(ci, cv, 'L', 0.0, "xconstr"));
                }
                for (int i = 0; i < n; ++i) {
                    std::vector<int> ci;
                    std::vector<double> cv;
                    for (int j = 0; j < m; ++j) {
                        ci.push_back(static_cast<size_t>(i) * m + j);
                        cv.push_back(1.0);
                    }
                    lp->add_constr(ci, cv, 'E', sd.h[static_cast<size_t>(i) * S + s], "hsum");
                }
                lp->update();
            }
            lp_y0_start = ycount;
            scen_lp.push_back(std::move(lp));
        }
    }

    /**
     * @brief Build all SNIP models (mirrors snipMaster.Initialize): one
     *        scenario MIP per scenario plus a shared recourse LP whose
     *        interdictable-arc rows carry rewritable RHS.
     * @throws std::runtime_error on any Gurobi call failure.
     */
    void build_snip(const SnipData& data) {
        nd = data;
        Nfv = nd.Nfv;
        S = nd.S;
        int n = nd.n;
        for (int s = 0; s < S; ++s) {
            auto mip = std::make_unique<GrbModel>("snip_mip_" + std::to_string(s));
            mip->add_vars(Nfv, std::vector<double>(Nfv, 0.0), 0.0, 1.0, 'B', "x");
            int ys = mip->nvars();
            mip->add_vars(n, std::vector<double>(n, 0.0), 0.0, 1.0, 'C', "y");
            std::vector<int> ci;
            std::vector<double> cv;
            for (int i = 0; i < Nfv; ++i) {
                ci.push_back(i);
                cv.push_back(1.0);
            }
            mip->add_constr(ci, cv, 'L', static_cast<double>(nd.R), "budget");
            for (int k = 0; k < nd.a; ++k) {
                const SnipArc& arc = nd.A[k];
                mip->add_constr({ys + nd.ind.at(arc.i), ys + nd.ind.at(arc.j)}, {1.0, -arc.r}, 'G',
                                0.0, "a");
            }
            for (int k = 0; k < nd.ad; ++k) {
                const SnipArc& arc = nd.AD[k];
                double psi = nd.psi[static_cast<size_t>(s) * nd.n + nd.ind.at(arc.j)];
                // y_i - r*y_j >= -(r-q)*psi*x_k (the x_k coefficient moves to
                // the left side with a positive sign).
                mip->add_constr({ys + nd.ind.at(arc.i), ys + nd.ind.at(arc.j), k},
                                {1.0, -arc.r, (arc.r - arc.q) * psi}, 'G', 0.0, "ad1");
                mip->add_constr({ys + nd.ind.at(arc.i), ys + nd.ind.at(arc.j)}, {1.0, -arc.q}, 'G',
                                0.0, "ad2");
            }
            mip->add_constr({ys + nd.ind.at(nd.scen[s].v)}, {1.0}, 'E', 1.0, "dest");
            mip->update();
            mip_y_start = ys;
            scen_mip.push_back(std::move(mip));
        }
        // Shared recourse LP (single copy across scenarios; RHS rewired per
        // scenario in benders_eval/recourse_eval).
        snip_lp = std::make_unique<GrbModel>("snip_rc");
        snip_lp->add_vars(n, std::vector<double>(n, 0.0), 0.0, 1.0, 'C', "y");
        for (int k = 0; k < nd.a; ++k) {
            const SnipArc& arc = nd.A[k];
            snip_lp->add_constr({nd.ind.at(arc.i), nd.ind.at(arc.j)}, {1.0, -arc.r}, 'G', 0.0, "a");
        }
        for (int k = 0; k < nd.ad; ++k) {
            const SnipArc& arc = nd.AD[k];
            lp_subgcon.push_back(snip_lp->add_constr({nd.ind.at(arc.i), nd.ind.at(arc.j)},
                                                     {1.0, -arc.r}, 'G', 0.0, "subgCon"));
            snip_lp->add_constr({nd.ind.at(arc.i), nd.ind.at(arc.j)}, {1.0, -arc.q}, 'G', 0.0,
                                "ad2");
        }
        snip_lp->update();
    }

    // ---------- Solve primitives ----------

    /// Dual evaluation output of the Benders LP at a first-stage point.
    struct BendersEval {
        double objv = 0.0;         /// LP optimal value.
        double constant = 0.0;     /// Cut constant objv - subg.x.
        std::vector<double> subg;  /// Cut subgradient (duals times rhs slope), length Nfv.
    };

    /**
     * @brief Benders LP dual evaluation at @p x (mirrors SolveBendersSub).
     *
     * Rewires the capacity RHS from @p x, solves, and assembles the
     * Benders cut objv + subg.x' (constant + subgradient).
     * @return BendersEval with the cut pieces.
     * @throws std::runtime_error if the LP does not solve to optimality.
     */
    BendersEval benders_eval(int s, const std::vector<double>& x) {
        BendersEval e;
        if (family == Family::SNIP) {
            GrbModel* lp = snip_lp.get();
            std::vector<double> rhs(nd.ad);
            for (int k = 0; k < nd.ad; ++k) {
                const SnipArc& arc = nd.AD[k];
                double psi = nd.psi[static_cast<size_t>(s) * nd.n + nd.ind.at(arc.j)];
                rhs[k] = -(arc.r - arc.q) * psi * x[k];
            }
            lp->set_rhs(lp_subgcon, rhs);
            lp->set_obj_coeffs({nd.ind.at(nd.scen[s].o)}, {1.0});
            lp->set_lb({nd.ind.at(nd.scen[s].v)}, {1.0});
            lp->update();
            lp->optimize("SNIP Benders LP");
            e.objv = lp->get_dbl_attr("ObjVal");
            auto cpi = lp->get_dbl_array("Pi", 0, lp->ncons());
            e.subg.assign(Nfv, 0.0);
            for (int k = 0; k < nd.ad; ++k) {
                const SnipArc& arc = nd.AD[k];
                double psi = nd.psi[static_cast<size_t>(s) * nd.n + nd.ind.at(arc.j)];
                e.subg[k] = -(arc.r - arc.q) * psi * cpi[lp_subgcon[k]];
            }
            double dot = 0.0;
            for (int i = 0; i < Nfv; ++i) dot += e.subg[i] * x[i];
            e.constant = e.objv - dot;
            lp->set_obj_coeffs({nd.ind.at(nd.scen[s].o)}, {0.0});
            lp->set_lb({nd.ind.at(nd.scen[s].v)}, {0.0});
            lp->update();
            if (trace_dbg2) {
                auto lb_chk = lp->get_dbl_array("LB", nd.ind.at(nd.scen[s].v), 1);
                auto ob_chk = lp->get_dbl_array("Obj", nd.ind.at(nd.scen[s].o), 1);
                if (std::fabs(lb_chk[0]) > 1e-12 || std::fabs(ob_chk[0]) > 1e-12) {
                    fprintf(stderr, "[leak] s=%d dest_lb=%.6e origin_obj=%.6e\n", s, lb_chk[0],
                            ob_chk[0]);
                }
            }
            return e;
        }
        int m = sd.m;
        GrbModel* lp = scen_lp[s].get();
        std::vector<double> rhs(m);
        for (int j = 0; j < m; ++j) {
            rhs[j] = (family == Family::SSLPV)
                         ? sd.u * ((1.0 - sd.rho) * x[j] + sd.rho * x[sd.m + j])
                         : sd.u * x[j];
        }
        std::vector<int> cind(lp_capcon.begin() + static_cast<size_t>(s) * m,
                              lp_capcon.begin() + static_cast<size_t>(s) * m + m);
        lp->set_rhs(cind, rhs);
        lp->update();
        lp->optimize("SSLP Benders LP");
        e.objv = lp->get_dbl_attr("ObjVal");
        auto cpi = lp->get_dbl_array("Pi", 0, lp->ncons());
        e.subg.assign(Nfv, 0.0);
        for (int j = 0; j < m; ++j) {
            double pij = cpi[cind[j]];
            if (family == Family::SSLPV) {
                e.subg[j] = sd.u * (1.0 - sd.rho) * pij;
                e.subg[sd.m + j] = sd.u * sd.rho * pij;
            } else {
                e.subg[j] = sd.u * pij;
            }
        }
        double dot = 0.0;
        for (int i = 0; i < Nfv; ++i) dot += e.subg[i] * x[i];
        e.constant = e.objv - dot;
        return e;
    }

    /**
     * @brief Recourse evaluation Q_s(x) (mirrors SolveRecourse; the SSLP
     *        recourse keeps binary y, i.e. it is a MIP).
     * @return Q_s(x).
     * @throws std::runtime_error if the recourse model does not solve to
     *         optimality.
     */
    double recourse_eval(int s, const std::vector<double>& x) {
        if (family == Family::SNIP) {
            GrbModel* lp = snip_lp.get();
            std::vector<double> rhs(nd.ad);
            for (int k = 0; k < nd.ad; ++k) {
                const SnipArc& arc = nd.AD[k];
                double psi = nd.psi[static_cast<size_t>(s) * nd.n + nd.ind.at(arc.j)];
                rhs[k] = -(arc.r - arc.q) * psi * x[k];
            }
            lp->set_rhs(lp_subgcon, rhs);
            lp->set_obj_coeffs({nd.ind.at(nd.scen[s].o)}, {1.0});
            lp->set_lb({nd.ind.at(nd.scen[s].v)}, {1.0});
            lp->update();
            lp->optimize("SNIP recourse LP");
            double val = lp->get_dbl_attr("ObjVal");
            lp->set_obj_coeffs({nd.ind.at(nd.scen[s].o)}, {0.0});
            lp->set_lb({nd.ind.at(nd.scen[s].v)}, {0.0});
            lp->update();
            return val;
        }
        int m = sd.m;
        GrbModel* rc = scen_rc[s].get();
        std::vector<double> rhs(m);
        for (int j = 0; j < m; ++j) {
            rhs[j] = (family == Family::SSLPV)
                         ? sd.u * ((1.0 - sd.rho) * x[j] + sd.rho * x[sd.m + j])
                         : sd.u * x[j];
        }
        std::vector<int> cind(rc_capcon.begin() + static_cast<size_t>(s) * m,
                              rc_capcon.begin() + static_cast<size_t>(s) * m + m);
        rc->set_rhs(cind, rhs);
        rc->update();
        rc->optimize("SSLP recourse MIP");
        return rc->get_dbl_attr("ObjVal");
    }

    /**
     * @brief Scenario MIP evaluation with Lagrangian objective
     *        (author's SolveScenSub), including suboptimal-pool collection.
     *
     * Sets the objective to obj_coef'x + reg_coefy*(second-stage cost),
     * solves with @p tlimit, and mines the solution pool (Xn entries) the
     * same way the author's SubOpt list is built. When reg_coefy < 1e-4 the
     * second-stage cost is recomputed exactly via recourse_eval at the
     * incumbent (mirrors the author's yObjV re-solve branch).
     *
     * Acceptance contract: OPTIMAL (2) is accepted; TIME_LIMIT (9) is
     * accepted only with an incumbent (SolCount > 0), matching the author's
     * read of objval/X/ObjBound; any other status throws.
     *
     * @param s Scenario index.
     * @param obj_coef Lagrangian first-stage objective coefficients (pi).
     * @param reg_coefy Regularization coefficient on the second-stage cost
     *        (pi0).
     * @param tlimit Per-solve time limit in seconds.
     * @return ScenSubResult with the cut payload and pool entries.
     * @throws std::runtime_error on an unacceptable status or any Gurobi
     *         call failure.
     */
    ScenSubResult scen_sub_eval(int s, const std::vector<double>& obj_coef, double reg_coefy,
                                double tlimit) {
        GrbModel* mip = scen_mip[s].get();
        int m = sd.m, n = sd.n;
        std::vector<int> oind;
        std::vector<double> oval;
        for (int j = 0; j < Nfv; ++j) {
            oind.push_back(j);
            oval.push_back(obj_coef[j]);
        }
        if (family == Family::SNIP) {
            oind.push_back(mip_y_start + nd.ind.at(nd.scen[s].o));
            oval.push_back(reg_coefy);
        } else {
            for (int i = 0; i < n; ++i) {
                for (int j = 0; j < m; ++j) {
                    oind.push_back(mip_y_start + static_cast<size_t>(i) * m + j);
                    oval.push_back(-reg_coefy * sd.q[static_cast<size_t>(i) * m + j]);
                }
            }
            for (int j = 0; j < m; ++j) {
                oind.push_back(mip_y0_start + j);
                oval.push_back(reg_coefy * sd.q0[j]);
            }
        }
        mip->set_obj_coeffs(oind, oval);
        mip->set_param_dbl("TimeLimit", tlimit);
        mip->update();
        {
            int st = mip->try_optimize();
            // Author semantics: TIME_LIMIT (9) with an incumbent continues with
            // that incumbent (master.py reads objval/X/ObjBound; only a run
            // without any solution raises).
            if (st != GRB_STATUS_OPTIMAL && !(st == 9 && mip->get_int_attr("SolCount") > 0)) {
                throw std::runtime_error("Scenario MIP Q-bar evaluation has no usable solution, Status=" +
                                         std::to_string(st) + " (model " + mip->name() + ")");
            }
        }
        ScenSubResult r;
        r.objv = mip->get_dbl_attr("ObjVal");
        r.bestbound = mip->get_dbl_attr("ObjBound");
        int nvars = mip->nvars();
        auto sol = mip->get_dbl_array("X", 0, nvars);
        r.xhat.assign(sol.begin(), sol.begin() + Nfv);
        r.yobjv = second_stage_cost(s, sol);
        int solcount = mip->get_int_attr("SolCount");
        for (int k = 1; k < solcount; ++k) {
            mip->set_param_int("SolutionNumber", k);
            auto s2 = mip->get_dbl_array("Xn", 0, nvars);
            std::vector<double> entry(Nfv + 1);
            for (int j = 0; j < Nfv; ++j) entry[j] = s2[j];
            entry[Nfv] = second_stage_cost(s, s2);
            r.subopts.push_back(std::move(entry));
        }
        mip->set_param_int("SolutionNumber", 0);
        if (reg_coefy < 1e-4) {
            r.yobjv = recourse_eval(s, r.xhat);
            double dot = 0.0;
            for (int j = 0; j < Nfv; ++j) dot += obj_coef[j] * r.xhat[j];
            r.objv = dot + reg_coefy * r.yobjv;
        }
        return r;
    }

    /**
     * @brief Second-stage feasible cost at a full scenario-MIP solution
     *        (author's yObjV): -q'y + q0'y0 (SNIP: the origin-flow variable).
     */
    double second_stage_cost(int s, const std::vector<double>& fullsol) const {
        if (family == Family::SNIP) {
            return fullsol[mip_y_start + nd.ind.at(nd.scen[s].o)];
        }
        int m = sd.m, n = sd.n;
        double v = 0.0;
        for (int i = 0; i < n; ++i) {
            for (int j = 0; j < m; ++j) {
                v -= sd.q[static_cast<size_t>(i) * m + j] *
                     fullsol[mip_y_start + static_cast<size_t>(i) * m + j];
            }
        }
        for (int j = 0; j < m; ++j) {
            v += sd.q0[j] * fullsol[mip_y0_start + j];
        }
        return v;
    }

    /**
     * @brief Valid per-scenario lower bounds for SSLP:
     *        ScenLB_s = -sum_i max_j q_ij * h_is (used by the integer
     *        L-shaped cuts of the B&C phase).
     */
    std::vector<double> sslp_scen_lb() const {
        std::vector<double> lb(S, 0.0);
        int m = sd.m, n = sd.n;
        for (int s = 0; s < S; ++s) {
            double v = 0.0;
            for (int i = 0; i < n; ++i) {
                double mx = -1e300;
                for (int j = 0; j < m; ++j) {
                    mx = std::max(mx, sd.q[static_cast<size_t>(i) * m + j]);
                }
                v += mx * sd.h[static_cast<size_t>(i) * S + s];
            }
            lb[s] = -v;
        }
        return lb;
    }
};

}  // namespace lagcut
