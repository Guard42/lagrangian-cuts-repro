/** @file bnc.cpp
 * @brief Extensive-form solver and the callback-free Benders B&C loop
 *        (Algorithm 3 / BBC and the B&C phase of LBC).
 *
 * The B&C design note: in Gurobi 13, incumbents found by heuristics do not
 * trigger the MIPSOL callback (the section 5.3 bug of the paper persists in
 * a different form and Heuristics=0 does not suppress it). Unverified
 * incumbents poison pruning: for SNIP instance1_50_3 the callback-based
 * BBC once reported 0.194139 while the true optimum is 0.175512 (confirmed
 * by LBC, by the author's code, by offline validity checks of all 4265
 * cuts, and by an offline master LP replay of 0.1254). The loop below
 * therefore re-solves the master, verifies its optimal solution against
 * every scenario, and adds cuts until the solution is feasible -- at which
 * point master optimality implies SIP optimality.
 */
#include "bnc.h"

#include <algorithm>
#include <cmath>

#include "algorithms.h"
#include "grb_api.h"

namespace lagcut {

// -----------------------------------------------------------------------
// Extensive form (mirrors the author's SolveExtensive)
// -----------------------------------------------------------------------
double solve_extensive(SipProblem& prob) {
    if (prob.family == SipProblem::Family::SNIP) {
        SnipData& nd = prob.nd;
        int Nfv = prob.Nfv, n = nd.n, S = prob.S;
        GrbModel ef("Extensive", false);
        int x0 = ef.add_vars(Nfv, std::vector<double>(Nfv, 0.0), 0.0, 1.0, 'B', "x");
        int ys = ef.nvars();
        ef.add_vars(static_cast<int>(static_cast<size_t>(S) * n),
                    std::vector<double>(static_cast<size_t>(S) * n, 0.0), 0.0, 1.0, 'C', "ypi");
        std::vector<int> ci;
        std::vector<double> cv;
        for (int i = 0; i < Nfv; ++i) {
            ci.push_back(x0 + i);
            cv.push_back(1.0);
        }
        ef.add_constr(ci, cv, 'L', static_cast<double>(nd.R), "budget");
        std::vector<int> oind;
        std::vector<double> oval;
        for (int s = 0; s < S; ++s) {
            int yo = ys + static_cast<size_t>(s) * n;
            for (int k = 0; k < nd.a; ++k) {
                const SnipArc& arc = nd.A[k];
                ef.add_constr({yo + nd.ind.at(arc.i), yo + nd.ind.at(arc.j)}, {1.0, -arc.r}, 'G',
                              0.0, "a");
            }
            for (int k = 0; k < nd.ad; ++k) {
                const SnipArc& arc = nd.AD[k];
                double psi = nd.psi[static_cast<size_t>(s) * nd.n + nd.ind.at(arc.j)];
                ef.add_constr({yo + nd.ind.at(arc.i), yo + nd.ind.at(arc.j), x0 + k},
                              {1.0, -arc.r, (arc.r - arc.q) * psi}, 'G', 0.0, "ad1");
                ef.add_constr({yo + nd.ind.at(arc.i), yo + nd.ind.at(arc.j)}, {1.0, -arc.q}, 'G',
                              0.0, "ad2");
            }
            ef.add_constr({yo + nd.ind.at(nd.scen[s].v)}, {1.0}, 'E', 1.0, "dest");
            oind.push_back(yo + nd.ind.at(nd.scen[s].o));
            oval.push_back(nd.scen[s].prob);
        }
        ef.set_obj_coeffs(oind, oval);
        ef.update();
        ef.optimize("SNIP extensive form");
        return ef.get_dbl_attr("ObjVal");
    }
    SslpData& sd = prob.sd;
    int m = sd.m, n = sd.n, S = prob.S, Nfv = prob.Nfv;
    bool int_y = prob.family == SipProblem::Family::SSLP;
    GrbModel ef("Extensive", false);
    int x0 = ef.nvars();
    {
        std::vector<double> xobj(Nfv);
        for (int j = 0; j < Nfv; ++j) xobj[j] = sd.c[j];
        if (prob.family == SipProblem::Family::SSLPV) {
            ef.add_vars(m, std::vector<double>(xobj.begin(), xobj.begin() + m), 0.0, 1.0, 'B',
                        "xb");
            ef.add_vars(m, std::vector<double>(xobj.begin() + m, xobj.end()), 0.0, 1.0, 'C',
                        "xn");
        } else {
            ef.add_vars(Nfv, xobj, 0.0, 1.0, 'B', "x");
        }
    }
    int ys = ef.nvars();
    int ycount = S * n * m;
    {
        std::vector<double> yobj(static_cast<size_t>(ycount), 0.0);
        char yt = int_y ? 'B' : 'C';
        ef.add_vars(ycount, yobj, 0.0, 1.0, yt, "y");
    }
    int y0s = ef.nvars();
    {
        std::vector<double> y0obj(static_cast<size_t>(S) * m);
        for (int s = 0; s < S; ++s)
            for (int j = 0; j < m; ++j) y0obj[static_cast<size_t>(s) * m + j] = sd.p[s] * sd.q0[j];
        ef.add_vars(static_cast<int>(static_cast<size_t>(S) * m), y0obj, 0.0, SipProblem::INF_UB,
                    'C', "y0");
    }
    {
        std::vector<int> oind;
        std::vector<double> oval;
        for (int s = 0; s < S; ++s) {
            for (int i = 0; i < n; ++i) {
                for (int j = 0; j < m; ++j) {
                    oind.push_back(ys + (static_cast<size_t>(s) * n + i) * m + j);
                    oval.push_back(-sd.p[s] * sd.q[static_cast<size_t>(i) * m + j]);
                }
            }
        }
        ef.set_obj_coeffs(oind, oval);
    }
    // SSLPV linking constraints x^n <= x^b (added once, like the author's).
    if (prob.family == SipProblem::Family::SSLPV) {
        for (int j = 0; j < m; ++j) {
            ef.add_constr({x0 + m + j, x0 + j}, {1.0, -1.0}, 'L', 0.0, "xlink");
        }
    }
    for (int s = 0; s < S; ++s) {
        int yo = ys + static_cast<size_t>(s) * n * m;
        int y0o = y0s + static_cast<size_t>(s) * m;
        for (int j = 0; j < m; ++j) {
            std::vector<int> ci;
            std::vector<double> cv;
            for (int i = 0; i < n; ++i) {
                ci.push_back(yo + static_cast<size_t>(i) * m + j);
                cv.push_back(sd.d[static_cast<size_t>(i) * m + j]);
            }
            ci.push_back(y0o + j);
            cv.push_back(-1.0);
            if (prob.family == SipProblem::Family::SSLPV) {
                ci.push_back(x0 + j);
                cv.push_back(-sd.u * (1.0 - sd.rho));
                ci.push_back(x0 + m + j);
                cv.push_back(-sd.u * sd.rho);
            } else {
                ci.push_back(x0 + j);
                cv.push_back(-sd.u);
            }
            ef.add_constr(ci, cv, 'L', 0.0, "cap");
        }
        for (int i = 0; i < n; ++i) {
            std::vector<int> ci;
            std::vector<double> cv;
            for (int j = 0; j < m; ++j) {
                ci.push_back(yo + static_cast<size_t>(i) * m + j);
                cv.push_back(1.0);
            }
            ef.add_constr(ci, cv, 'E', sd.h[static_cast<size_t>(i) * S + s], "hsum");
        }
    }
    ef.update();
    ef.optimize("SSLP extensive form");
    return ef.get_dbl_attr("ObjVal");
}

// -----------------------------------------------------------------------
// Benders B&C (callback-free repair loop)
//
// See the file header: Gurobi 13 heuristic solutions skip MIPSOL, so the
// callback design of the paper is replaced by solve-verify-repair
// iterations. When the master optimum is feasible for every scenario the
// master bound proves SIP optimality without any callback.
// -----------------------------------------------------------------------
BncResult run_bnc(SipProblem& prob, Master& M, const BncParams& bp) {
    BncResult res;
    // First-stage variables become integer (author's BendersBnC sets
    // x.vtype = BINARY inside the callback variant).
    int nbin = prob.family == SipProblem::Family::SSLPV ? M.prob.sd.m : M.Nfv;
    {
        std::vector<int> bi(nbin);
        for (int j = 0; j < nbin; ++j) bi[j] = M.x0 + j;
        M.model.set_vtype(bi, 'B');
    }
    M.model.update();

    std::vector<double> scen_lb;
    if (prob.family == SipProblem::Family::SSLP) {
        scen_lb = prob.sslp_scen_lb();
    }
    double heur_old = 0.05;
    grb_check(grb().GRBgetdblparam(grb().env, "Heuristics", &heur_old), "GRBgetdblparam");
    M.model.set_param_dbl("Heuristics", 0.0);  // Paper section 5.3 setting.
    if (bp.presolve_off) {
        M.model.set_param_int("Presolve", 0);
    }
    if (bp.cuts_off) {
        M.model.set_param_int("Cuts", 0);
    }

    double t0 = now_sec();
    int status = 0;
    int repair_rounds = 0;
    bool verified = false;
    int subopt_streak = 0;       // Consecutive SUBOPTIMAL rounds without bound progress.
    double last_bound = -1e300;  // Previous round's bound (improvement baseline).
    for (;;) {
        M.model.set_param_dbl("TimeLimit", std::max(bp.time_limit - (now_sec() - t0), 1.0));
        status = M.model.try_optimize();
        if (status != GRB_STATUS_OPTIMAL && status != 9 && status != GRB_STATUS_SUBOPTIMAL) {
            throw std::runtime_error("Unexpected B&C status: " + std::to_string(status));
        }
        // SUBOPTIMAL (13): numerical/singularity early stop. Following the
        // LBC semantics, an available incumbent still drives cut generation --
        // verify and add cuts as usual; without an incumbent, continue only
        // while the bound keeps improving (a persisting stall escalates to
        // failure). Every event is recorded for the result JSON.
        if (status == GRB_STATUS_SUBOPTIMAL) {
            double ob = M.model.get_dbl_attr("ObjBound");
            bool has_sol = M.model.get_int_attr("SolCount") > 0;
            double ov = has_sol ? M.model.get_dbl_attr("ObjVal") : 0.0;
            double improv = ob - last_bound;
            res.master_status_events.push_back(
                {repair_rounds, 13, has_sol, ov, ob, improv});
            if (improv > 1e-9) {
                subopt_streak = 0;
            } else {
                subopt_streak++;
            }
            if (ob > last_bound) {
                last_bound = ob;
            }
            if (subopt_streak >= 5) {
                throw std::runtime_error(
                    "B&C stopped after " + std::to_string(subopt_streak) +
                    " consecutive SUBOPTIMAL rounds without bound progress: objbound=" +
                    std::to_string(ob));
            }
            if (!has_sol) {
                // Nothing to verify; keep re-solving while the bound improves
                // and time remains.
                if (now_sec() - t0 >= bp.time_limit) {
                    status = 9;
                    break;
                }
                continue;
            }
        }
        if (M.model.get_int_attr("SolCount") == 0) {
            break;
        }
        auto sol = M.model.get_dbl_array("X", 0, M.model.nvars());
        std::vector<double> xf(M.Nfv), tf(prob.S);
        for (int j = 0; j < M.Nfv; ++j) xf[j] = sol[M.x0 + j];
        for (int s = 0; s < prob.S; ++s) tf[s] = sol[M.theta0 + s];
        // SSLP: round x to a binary point (same as the author's callback).
        if (prob.family == SipProblem::Family::SSLP) {
            for (int j = 0; j < M.Nfv; ++j) xf[j] = xf[j] > 0.5 ? 1.0 : 0.0;
        }
        int added = 0;
        for (int s = 0; s < prob.S; ++s) {
            // SSLP: integer L-shaped cut.
            if (prob.family == SipProblem::Family::SSLP) {
                double objv = prob.recourse_eval(s, xf);
                if (tf[s] < objv - bp.tol * (std::fabs(tf[s]) + 1.0)) {
                    // theta_s >= ObjV - (ObjV-ScenLB)(sum_{J1}(1-x_j) + sum_{J0} x_j)
                    double coef = objv - scen_lb[s];
                    std::vector<int> ci;
                    std::vector<double> cv;
                    ci.push_back(M.theta0 + s);
                    cv.push_back(1.0);
                    long long j1 = 0;
                    for (int j = 0; j < M.Nfv; ++j) {
                        ci.push_back(M.x0 + j);
                        cv.push_back(xf[j] > 0.5 ? -coef : coef);
                        if (xf[j] > 0.5) j1++;
                    }
                    double rhs = objv - coef * static_cast<double>(j1);
                    M.model.add_constr(ci, cv, 'G', rhs, "lshaped");
                    added++;
                }
            }
            SipProblem::BendersEval e = prob.benders_eval(s, xf);
            if (tf[s] < e.objv - bp.tol * (std::fabs(tf[s]) + 1.0)) {
                if (cutlog_enabled()) {
                    log_benders_cut(s, e.constant, e.subg);
                }
                std::vector<int> ci;
                std::vector<double> cv;
                ci.push_back(M.theta0 + s);
                cv.push_back(1.0);
                for (int j = 0; j < M.Nfv; ++j) {
                    if (e.subg[j] != 0.0) {
                        ci.push_back(M.x0 + j);
                        cv.push_back(-e.subg[j]);
                    }
                }
                M.model.add_constr(ci, cv, 'G', e.constant, "benders");
                added++;
            }
        }
        if (added == 0) {
            verified = true;  // The master optimum is scenario-feasible: optimality holds.
            break;
        }
        repair_rounds++;
        if (now_sec() - t0 >= bp.time_limit) {
            status = 9;
            break;
        }
    }
    double wall = now_sec() - t0;
    res.status = status;
    res.bnc_time = wall;
    res.benders_time = 0.0;
    res.recourse_time = 0.0;
    res.repair_rounds = repair_rounds;
    int solcount = M.model.get_int_attr("SolCount");
    res.has_incumbent = solcount > 0;
    if (status == GRB_STATUS_OPTIMAL && res.has_incumbent && verified) {
        res.solved = true;
        res.objval = M.model.get_dbl_attr("ObjVal");
        res.objbound = M.model.get_dbl_attr("ObjBound");
        res.gap_pct = 0.0;
    } else if (status == 9 || (status == GRB_STATUS_OPTIMAL && !verified)) {
        // Time exhausted (or verification impossible): report the timeout
        // semantics and never claim solved.
        res.solved = false;
        status = 9;
        res.status = 9;
        if (res.has_incumbent) {
            res.objval = M.model.get_dbl_attr("ObjVal");
            res.objbound = M.model.get_dbl_attr("ObjBound");
            double denom = std::max(std::fabs(res.objval), std::fabs(res.objbound));
            res.gap_pct = denom > 0 ? (res.objval - res.objbound) / denom * 100.0 : 0.0;
        } else {
            res.objbound = M.model.get_dbl_attr("ObjBound");
            res.gap_pct = 1e30;
        }
    } else {
        throw std::runtime_error("Unexpected B&C status: " + std::to_string(status));
    }
    res.nodes = static_cast<long long>(M.model.get_dbl_attr("NodeCount"));

    // Independent recheck of the final solution: recompute the true objective
    // through recourse evaluations.
    if (res.has_incumbent) {
        auto sol = M.model.get_dbl_array("X", 0, M.model.nvars());
        std::vector<double> xf(M.Nfv);
        for (int j = 0; j < M.Nfv; ++j) xf[j] = sol[M.x0 + j];
        double true_obj = 0.0;
        for (int j = 0; j < M.Nfv; ++j) {
            true_obj += (prob.family == SipProblem::Family::SNIP ? 0.0 : prob.sd.c[j]) * xf[j];
        }
        double max_gap_s = 0.0;
        for (int s = 0; s < prob.S; ++s) {
            double q = prob.recourse_eval(s, xf);
            true_obj += (prob.family == SipProblem::Family::SNIP ? prob.nd.scen[s].prob
                                                                 : prob.sd.p[s]) *
                        q;
            max_gap_s = std::max(max_gap_s, q - sol[M.theta0 + s]);
        }
        res.true_obj = true_obj;
        res.max_theta_violation = max_gap_s;
        res.xhat = xf;
        if (res.solved && std::fabs(true_obj - res.objval) > 1e-6) {
            fprintf(stderr,
                    "[bnc][WARN] final-solution recheck mismatch: master objval=%.8f true=%.8f "
                    "maxviol=%.2e\n",
                    res.objval, true_obj, max_gap_s);
        }
    }
    // Restore parameters.
    M.model.set_param_dbl("Heuristics", heur_old);
    if (bp.presolve_off) {
        M.model.set_param_int("Presolve", -1);
    }
    if (bp.cuts_off) {
        M.model.set_param_int("Cuts", -1);
    }
    return res;
}

}  // namespace lagcut
