/** @file main.cpp
 * @brief Command-line entry point: argument parsing, Gurobi loading,
 *        instance construction, algorithm dispatch and JSON result writing.
 *
 * Typical usage (from the repository root):
 *   lagcut_cpp.exe --family sslpv --instance sslp2_30_70_50_var \
 *       --method rstrmip --delta 0.5 --K 10 --timelimit 3600 \
 *       --instances-dir scratch/SIP_LAG/Instances --out result.json
 *
 * Exit code: 0 on success, 1 on any fatal error (message on stderr).
 */
#include <cmath>
#include <cstdio>
#include <cstring>
#include <string>
#include <vector>

#include "algorithms.h"
#include "bnc.h"
#include "grb_api.h"
#include "instance.h"
#include "problem.h"
#include "util.h"

using namespace lagcut;

namespace {

/// Parsed command-line options (all flags mirror the author's parameters).
struct Args {
    std::string dll =
        "F:/4-Programmes/Python3.12.8/Lib/site-packages/gurobipy/gurobi130.dll";
    std::string family = "";     /// sslp | sslpv | snip
    std::string instance = "";   /// SSLP name, or SNIP instanceN (with --budget/--snipno).
    int budget = 30;             /// SNIP sensor budget b.
    int snipno = 3;              /// SNIP interdiction class 1..4.
    std::string method = "";     /// extensive|benders|strben|exact|rstr1|rstr2|rstrmip|bdd3|bbc|lbc
    double delta = 0.5;          /// Separation tolerance delta.
    int K = 10;                  /// Per-round cut budget maxNcuts.
    double pi0 = -1.0;           /// Regularization coefficient; <0 selects the family default.
    std::string benders_method = "";  /// Benders phase method; empty selects the family default.
    double tol = 1e-6;           /// Cut-violation tolerance.
    double levelparam = 0.01;    /// Level-method parameter of the Benders phase.
    bool newn = true;            /// Normalization choice newn (author flag).
    bool mip = true;             /// Base-selection by MIP (author flag mip).
    bool earlystop = false;      /// Root-phase early stop after 5 rounds of <1% improvement.
    double timelimit = 3600.0;   /// Root-method wall-clock budget (seconds).
    double bnctimelimit = 7200.0;/// Total bbc/lbc budget (root + B&C), seconds.
    bool presolve_off = false;   /// Table 5 protocol switch.
    bool cuts_off = false;       /// Table 5 protocol switch.
    std::string instances_dir = "../scratch/SIP_LAG/Instances";
    std::string out = "";        /// JSON output path (empty: no file written).
};

double arg_num(const std::string& v) { return std::stod(v); }

/**
 * @brief Parse CLI arguments.
 * @throws std::runtime_error on unknown flags, missing values or missing
 *         required --family/--instance/--method.
 */
Args parse_args(int argc, char** argv) {
    Args a;
    for (int i = 1; i < argc; ++i) {
        std::string k = argv[i];
        auto need = [&](const char* name) {
            if (i + 1 >= argc) {
                throw std::runtime_error(std::string("Missing value for argument: ") + name);
            }
            return std::string(argv[++i]);
        };
        if (k == "--dll") a.dll = need(k.c_str());
        else if (k == "--family") a.family = need(k.c_str());
        else if (k == "--instance") a.instance = need(k.c_str());
        else if (k == "--budget") a.budget = std::stoi(need(k.c_str()));
        else if (k == "--snipno") a.snipno = std::stoi(need(k.c_str()));
        else if (k == "--method") a.method = need(k.c_str());
        else if (k == "--delta") a.delta = arg_num(need(k.c_str()));
        else if (k == "--K") a.K = std::stoi(need(k.c_str()));
        else if (k == "--pi0") a.pi0 = arg_num(need(k.c_str()));
        else if (k == "--benders") a.benders_method = need(k.c_str());
        else if (k == "--tol") a.tol = arg_num(need(k.c_str()));
        else if (k == "--levelparam") a.levelparam = arg_num(need(k.c_str()));
        else if (k == "--newn") a.newn = need(k.c_str()) != "0";
        else if (k == "--mip") a.mip = need(k.c_str()) != "0";
        else if (k == "--earlystop") a.earlystop = need(k.c_str()) != "0";
        else if (k == "--timelimit") a.timelimit = arg_num(need(k.c_str()));
        else if (k == "--bnc-time") a.bnctimelimit = arg_num(need(k.c_str()));
        else if (k == "--presolve-off") a.presolve_off = need(k.c_str()) != "0";
        else if (k == "--cuts-off") a.cuts_off = need(k.c_str()) != "0";
        else if (k == "--instances-dir") a.instances_dir = need(k.c_str());
        else if (k == "--out") a.out = need(k.c_str());
        else {
            throw std::runtime_error("Unknown argument: " + k);
        }
    }
    if (a.family.empty() || a.instance.empty() || a.method.empty()) {
        throw std::runtime_error("--family/--instance/--method are required");
    }
    return a;
}

}  // namespace

int main(int argc, char** argv) {
    try {
        Args a = parse_args(argc, argv);
        grb().load(a.dll.c_str());

        SipProblem prob(a.family == "sslp"    ? SipProblem::Family::SSLP
                        : a.family == "sslpv" ? SipProblem::Family::SSLPV
                                              : SipProblem::Family::SNIP);
        if (a.family == "sslp" || a.family == "sslpv") {
            // SSLPV instances reuse the base SSLP file of the same name
            // (exactly like the author's readData).
            std::string base = a.instance;
            const std::string suf = "_var";
            if (a.family == "sslpv" && base.size() > suf.size() &&
                base.compare(base.size() - suf.size(), suf.size(), suf) == 0) {
                base.resize(base.size() - suf.size());
            }
            std::string path = a.instances_dir + "/sslp/" + base + ".txt";
            SslpData d = SslpData::load(path, a.family == "sslpv");
            prob.build_sslp(d);
        } else {
            SnipData d = SnipData::load(a.instances_dir + "/SNIP", a.instance, a.budget, a.snipno);
            prob.build_snip(d);
        }

        // Family-default parameters (paper section 5.1): pi0 coefficient 1.0
        // for SSLP/SSLPV and 0.1 for SNIP; Benders phase "level" for
        // SSLP/SSLPV and "cutpl" for SNIP.
        bool is_snip = a.family == "snip";
        double pi0 = a.pi0 >= 0 ? a.pi0 : (is_snip ? 0.1 : 1.0);
        std::string benders_method =
            a.benders_method.empty() ? std::string(is_snip ? "cutpl" : "level")
                                     : a.benders_method;

        std::printf("[lagcut] family=%s instance=%s method=%s\n", a.family.c_str(),
                    a.instance.c_str(), a.method.c_str());

        if (a.method == "extensive") {
            double t0 = now_sec();
            double val = solve_extensive(prob);
            double wall = now_sec() - t0;
            std::printf("Extensive Optimal Obj. Value: %.10f, time: %.3f s\n", val, wall);
            if (!a.out.empty()) {
                JsonWriter jw(a.out);
                jw.kv("instance", "\"" + a.instance + "\"");
                jw.kv("family", "\"" + a.family + "\"");
                jw.kv("method", "\"extensive\"");
                jw.kv_num("objval", val);
                jw.kv_num("time", wall);
            }
            return 0;
        }

        if (a.method == "bbc" || a.method == "lbc") {
            // Section 5.3 (solve to optimality): root cuts + B&C.
            Master M(prob);
            RootParams rp;
            rp.benders_method = benders_method;
            rp.time_limit = a.bnctimelimit;
            double root_time = 0.0;
            RootResult rr;
            if (a.method == "bbc") {
                // BBC: Benders-only root phase (BuildPrimal + full addBenders).
                rp.method = "benders";
                rr = run_root_method(prob, M, rp);
            } else {
                // LBC: RstrMIP with delta=50%, K=10 and 5-round <1% early stop.
                rp.method = "rstrmip";
                rp.gap_tol = a.delta;
                rp.K = a.K;
                rp.pi0_coef = pi0;
                rp.tol = a.tol;
                rp.early_stop = true;
                rr = run_root_method(prob, M, rp);
            }
            root_time = rr.elapsed;
            double root_final = rr.curve.empty() ? rr.lp_bound : rr.curve.back().second;
            std::printf("Root phase done: final LB=%.6f, elapsed=%.1f s, ncuts=%d/%d\n",
                        root_final, root_time, rr.ncuts_benders, rr.ncuts_lag);
            BncParams bp;
            bp.time_limit = std::max(a.bnctimelimit - root_time, 0.0);
            bp.tol = 1e-6;
            bp.presolve_off = a.presolve_off;
            bp.cuts_off = a.cuts_off;
            BncResult br = run_bnc(prob, M, bp);
            std::printf("BnC: status=%d objval=%.6f objbound=%.6f nodes=%lld time=%.1f s\n",
                        br.status, br.objval, br.objbound, br.nodes, br.bnc_time);
            if (!a.out.empty()) {
                JsonWriter jw(a.out);
                jw.kv("instance", "\"" + a.instance + "_" + std::to_string(a.budget) + "_" +
                                          std::to_string(a.snipno) + "\"");
                jw.kv("family", "\"" + a.family + "\"");
                jw.kv("method", "\"" + a.method + "\"");
                jw.begin_object("params");
                jw.kv_num("delta", a.delta);
                jw.kv_int("K", a.K);
                jw.kv_num("pi0", pi0);
                jw.kv("benders_method", "\"" + benders_method + "\"");
                jw.kv_num("total_limit", a.bnctimelimit);
                jw.kv_bool("presolve_off", a.presolve_off);
                jw.kv_bool("cuts_off", a.cuts_off);
                jw.end_block();
                jw.kv_int("status", br.status);
                jw.kv_bool("solved", br.solved);
                jw.kv_bool("has_incumbent", br.has_incumbent);
                jw.kv_num("objval", br.has_incumbent ? br.objval : 0.0);
                jw.kv_num("objbound", br.objbound);
                jw.kv_num("gap_pct", br.has_incumbent ? br.gap_pct : -1.0);
                jw.kv_num("root_cut_time", root_time);
                jw.kv_num("bnc_time", br.bnc_time);
                jw.kv_int("nodes", br.nodes);
                jw.kv_int("mipsol_count", br.mipsol_count);
                jw.kv_num("benders_time", br.benders_time);
                jw.kv_num("recourse_time", br.recourse_time);
                jw.kv_int("repair_rounds", br.repair_rounds);
                jw.begin_array("master_status_events");
                for (const auto& ev : br.master_status_events) {
                    jw.array_begin_object();
                    jw.elem_kv("round", ev.round);
                    jw.elem_kv_int("status", ev.status);
                    jw.elem_kv("has_incumbent", ev.has_incumbent ? 1 : 0);
                    jw.elem_kv("objval", ev.objval);
                    jw.elem_kv("objbound", ev.objbound);
                    jw.elem_kv("bound_improvement", ev.bound_improvement);
                    jw.array_end_object();
                }
                jw.end_block();
                jw.kv_num("true_obj", br.has_incumbent ? br.true_obj : 0.0);
                jw.kv_num("max_theta_violation",
                          br.has_incumbent ? br.max_theta_violation : 0.0);
                if (br.has_incumbent && !br.xhat.empty()) {
                    jw.begin_array("xhat");
                    for (double v : br.xhat) {
                        jw.array_begin_object();
                        jw.elem_kv("v", v);
                        jw.array_end_object();
                    }
                    jw.end_block();
                }
                jw.kv_num("root_lp_bound", rr.lp_bound);
                jw.kv_int("root_ncuts_benders", rr.ncuts_benders);
                jw.kv_int("root_ncuts_lag", rr.ncuts_lag);
                jw.begin_array("root_curve");
                for (auto& pt : rr.curve) {
                    jw.array_begin_object();
                    jw.elem_kv("t", pt.first);
                    jw.elem_kv("lb", pt.second);
                    jw.array_end_object();
                }
                jw.end_block();
            }
            return 0;
        }

        // Root cut-generation methods (section 5.2).
        Master M(prob);
        RootParams rp;
        rp.method = a.method;
        rp.benders_method = benders_method;
        rp.tol = a.tol;
        rp.gap_tol = a.delta;
        rp.pi0_coef = pi0;
        rp.level_param = a.levelparam;
        rp.K = a.K;
        rp.newn = a.newn;
        rp.mip = a.mip;
        rp.early_stop = a.earlystop;
        rp.time_limit = a.timelimit;
        RootResult rr = run_root_method(prob, M, rp);
        std::printf("Root done: elapsed=%.1f s, ncuts=%d/%d, nsubs=%d, curve pts=%d\n",
                    rr.elapsed, rr.ncuts_benders, rr.ncuts_lag, rr.nsubs,
                    static_cast<int>(rr.curve.size()));
        if (!a.out.empty()) {
            JsonWriter jw(a.out);
            jw.kv("instance", "\"" + a.instance + (a.family == "snip"
                                                      ? "_" + std::to_string(a.budget) + "_" +
                                                            std::to_string(a.snipno)
                                                      : "") +
                             "\"");
            jw.kv("family", "\"" + a.family + "\"");
            jw.kv("method", "\"" + a.method + "\"");
            jw.begin_object("params");
            jw.kv_num("delta", a.delta);
            jw.kv_int("K", a.K);
            jw.kv_num("pi0", pi0);
            jw.kv("benders_method", "\"" + benders_method + "\"");
            jw.kv_num("tol", a.tol);
            jw.kv_num("levelparam", a.levelparam);
            jw.kv_num("gap_tol", a.delta);
            jw.kv_int("max_ncuts", a.K);
            jw.kv_bool("newn", a.newn);
            jw.kv_bool("mip", a.mip);
            jw.kv_bool("early_stop", a.earlystop);
            jw.kv_num("time_limit", a.timelimit);
            jw.end_block();
            jw.kv_bool("early_stopped", rr.early_stopped);
            jw.kv_num("lp_bound", rr.lp_bound);
            jw.kv_num("elapsed", rr.elapsed);
            jw.kv_int("ncuts_benders", rr.ncuts_benders);
            jw.kv_int("ncuts_lag", rr.ncuts_lag);
            jw.kv_int("nsubs", rr.nsubs);
            jw.begin_object("times");
            jw.kv_num("master", rr.t_master);
            jw.kv_num("cut_lp", rr.t_cutlp);
            jw.kv_num("cut_qp", rr.t_cutqp);
            jw.kv_num("base_mip", rr.t_basemip);
            jw.kv_num("sub_mip", rr.t_sub);
            jw.end_block();
            jw.begin_array("bound_curve");
            for (auto& pt : rr.curve) {
                jw.array_begin_object();
                jw.elem_kv("t", pt.first);
                jw.elem_kv("lb", pt.second);
                jw.array_end_object();
            }
            jw.end_block();
        }
        return 0;
    } catch (const std::exception& e) {
        std::fprintf(stderr, "[lagcut] error: %s\n", e.what());
        return 1;
    }
}
