/** @file model.h
 * @brief Thin RAII wrapper around a Gurobi model with local variable/constraint
 *        index accounting and convenience mutators.
 *
 * Every mutating helper checks the Gurobi return code via grb_check() and
 * throws std::runtime_error on failure (fast-fail: errors are never
 * swallowed). Optimization status handling distinguishes the two helpers:
 * optimize() requires GRB_STATUS_OPTIMAL, try_optimize() returns the raw
 * status for callers that implement their own fallback logic.
 */
#pragma once

#include <cstdio>
#include <cstdlib>
#include <stdexcept>
#include <string>
#include <vector>

#include "grb_api.h"

namespace lagcut {

/// Gurobi model status codes (stable values across releases).
const int GRB_STATUS_OPTIMAL = 2;
/// SUBOPTIMAL: numerical/singularity early stop; an incumbent and a valid
/// dual bound may both be present.
const int GRB_STATUS_SUBOPTIMAL = 13;

/**
 * @brief RAII Gurobi model with index bookkeeping.
 *
 * Tracks the variable and constraint counts so that add/delete helpers
 * return global indices consistent with Gurobi's internal numbering.
 */
class GrbModel {
public:
    /**
     * @brief Create an empty model in the shared environment.
     * @param name Model name (also used in error messages and tracing).
     * @param max_sense When true, set ModelSense=-1 (maximization); the
     *        default is minimization.
     * @throws std::runtime_error on any Gurobi call failure.
     */
    explicit GrbModel(const std::string& name, bool max_sense = false) : name_(name) {
        grb_check(grb().GRBnewmodel(grb().env, ptr(), name.c_str(), 0, nullptr, nullptr, nullptr,
                                    nullptr, nullptr),
                  "GRBnewmodel");
        if (max_sense) {
            grb_check(grb().GRBsetintattr(model_, "ModelSense", -1), "ModelSense");
        }
    }
    /// Free the underlying Gurobi model.
    ~GrbModel() {
        if (model_ != nullptr) {
            grb().GRBfreemodel(model_);
        }
    }
    GrbModel(const GrbModel&) = delete;
    GrbModel& operator=(const GrbModel&) = delete;

    /// Address of the model handle for API calls that produce a model.
    GRBmodel** ptr() { return &model_; }
    /// The model handle.
    GRBmodel* get() { return model_; }

    /**
     * @brief Append a block of variables sharing lb/ub/vtype.
     * @param count Number of variables to add.
     * @param obj Objective coefficients; if its size differs from @p count
     *        the block gets zero objective coefficients.
     * @param lb Common lower bound (use 1e30-style values for infinities).
     * @param ub Common upper bound.
     * @param vtype Gurobi variable type ('B', 'C', 'I', ...).
     * @param name_prefix Name base; variable i is named "<prefix><i>".
     * @return Global index of the first added variable.
     * @throws std::runtime_error on GRBaddvars failure.
     */
    int add_vars(int count, const std::vector<double>& obj, double lb, double ub, char vtype,
                 const std::string& name_prefix) {
        std::vector<char> vtype_arr(count, vtype);
        std::vector<char*> names(count);
        std::vector<std::string> name_storage(count);
        for (int i = 0; i < count; ++i) {
            name_storage[i] = name_prefix + std::to_string(i);
            names[i] = &name_storage[i][0];
        }
        double lbv = lb, ubv = ub;
        std::vector<double> objv = obj;
        if (static_cast<int>(objv.size()) != count) {
            objv.assign(count, 0.0);
        }
        std::vector<double> lbv_arr(count, lbv), ubv_arr(count, ubv);
        grb_check(grb().GRBaddvars(model_, count, 0, nullptr, nullptr, nullptr, objv.data(),
                                   lbv_arr.data(), ubv_arr.data(), vtype_arr.data(), names.data()),
                  "GRBaddvars");
        int start = nvars_;
        nvars_ += count;
        return start;
    }

    /**
     * @brief Add one constraint sum_k coef[k]*x_{ind[k]} (sense) rhs.
     * @param ind Variable indices.
     * @param val Coefficients (parallel to @p ind).
     * @param sense 'L' (<=), 'G' (>=) or 'E' (==).
     * @param rhs Right-hand side.
     * @param name Optional constraint name.
     * @return Row index consistent with Gurobi's numbering.
     * @throws std::runtime_error on GRBaddconstr failure.
     */
    int add_constr(const std::vector<int>& ind, const std::vector<double>& val, char sense,
                   double rhs, const std::string& name = "") {
        grb_check(grb().GRBaddconstr(model_, static_cast<int>(ind.size()),
                                     const_cast<int*>(ind.data()),
                                     const_cast<double*>(val.data()), sense, rhs, name.c_str()),
                  "GRBaddconstr");
        return ncons_++;
    }

    /// Set objective coefficients for the given variable indices.
    void set_obj_coeffs(const std::vector<int>& ind, const std::vector<double>& val) {
        grb_check(grb().GRBsetdblattrlist(model_, "Obj", static_cast<int>(ind.size()),
                                          const_cast<int*>(ind.data()),
                                          const_cast<double*>(val.data())),
                  "set Obj");
    }

    /// Set variable lower bounds for the given variable indices.
    void set_lb(const std::vector<int>& ind, const std::vector<double>& val) {
        grb_check(grb().GRBsetdblattrlist(model_, "LB", static_cast<int>(ind.size()),
                                          const_cast<int*>(ind.data()),
                                          const_cast<double*>(val.data())),
                  "set LB");
    }

    /// Set right-hand sides for the given constraint indices.
    void set_rhs(const std::vector<int>& cind, const std::vector<double>& val) {
        grb_check(grb().GRBsetdblattrlist(model_, "RHS", static_cast<int>(cind.size()),
                                          const_cast<int*>(cind.data()),
                                          const_cast<double*>(val.data())),
                  "set RHS");
    }

    /// Set the variable type of the given variable indices (e.g. relax/integral
    /// switches between the root phase and B&C).
    void set_vtype(const std::vector<int>& ind, char vtype) {
        std::vector<char> vals(ind.size(), vtype);
        grb_check(grb().GRBsetcharattrlist(model_, "VType", static_cast<int>(ind.size()),
                                           const_cast<int*>(ind.data()), vals.data()),
                  "set VType");
    }

    /**
     * @brief Add diagonal quadratic objective terms sum_i diag_coeff[i]*x_i^2.
     *
     * Gurobi's C API objective is 1/2*x'Qx, so each diagonal entry is stored
     * as 2*diag_coeff[i] to make the visible objective match the sum.
     */
    void add_qp_diag(const std::vector<int>& ind, const std::vector<double>& diag_coeff) {
        int n = static_cast<int>(ind.size());
        std::vector<int> qrow(n), qcol(n);
        std::vector<double> qval(n);
        for (int k = 0; k < n; ++k) {
            qrow[k] = ind[k];
            qcol[k] = ind[k];
            qval[k] = 2.0 * diag_coeff[k];
        }
        grb_check(grb().GRBaddqpterms(model_, n, qrow.data(), qcol.data(), qval.data()),
                  "GRBaddqpterms");
    }

    /// Remove all quadratic objective terms.
    void clear_qp() { grb_check(grb().GRBdelq(model_), "GRBdelq"); }

    /// Flush pending model modifications.
    void update() { grb_check(grb().GRBupdatemodel(model_), "GRBupdatemodel"); }

    /// Switch between maximization (@p mx true) and minimization.
    void set_sense_max(bool mx) {
        grb_check(grb().GRBsetintattr(model_, "ModelSense", mx ? -1 : 1), "ModelSense");
    }

    /**
     * @brief Delete a single constraint and update immediately.
     *
     * The immediate update mirrors the author's remove+setObjective sequence,
     * which requires the deletion to take effect before the next solve. The
     * local row counter is decremented so subsequent add_constr() returns
     * indices consistent with Gurobi.
     * @param cidx Row index to delete.
     * @throws std::runtime_error on GRBdelconstrs failure.
     */
    void del_constr(int cidx) {
        grb_check(grb().GRBdelconstrs(model_, 1, &cidx), "GRBdelconstrs");
        ncons_--;
        update();
    }

    /**
     * @brief Optimize and require optimality (fast-fail).
     * @param what Call-site description used in tracing and error text.
     * @throws std::runtime_error unless the final status is GRB_STATUS_OPTIMAL.
     */
    void optimize(const char* what) {
        trace(what);
        int status = try_optimize();
        if (status != GRB_STATUS_OPTIMAL) {
            throw std::runtime_error(std::string(what) + " not solved to optimality, Status=" +
                                     std::to_string(status) + " (model " + name_ + ")");
        }
    }

    /**
     * @brief Optimize and return the raw status code.
     *
     * Unlike optimize(), non-optimal statuses (time limit 9, SUBOPTIMAL 13,
     * ...) are returned to the caller for fallback handling instead of
     * raising.
     * @return The Gurobi "Status" attribute value.
     * @throws std::runtime_error on GRBoptimize failure.
     */
    int try_optimize() {
        grb_check(grb().GRBoptimize(model_), "GRBoptimize");
        return get_int_attr("Status");
    }

    /**
     * @brief Debug trace: print the call site and model size before each
     *        solve when LAGCUT_TRACE=1 is set in the environment.
     */
    void trace(const char* what) {
        static const bool on = [] {
            const char* v = std::getenv("LAGCUT_TRACE");
            return v != nullptr && v[0] == '1';
        }();
        if (on) {
            std::fprintf(stderr, "[trace] %s (model %s, rows=%d, cols=%d)\n", what, name_.c_str(),
                         ncons_, nvars_);
        }
    }

    /// Read an integer attribute (e.g. "Status", "SolCount").
    int get_int_attr(const char* attr) {
        int v = 0;
        grb_check(grb().GRBgetintattr(model_, attr, &v), attr);
        return v;
    }
    /// Read a double attribute (e.g. "ObjVal", "ObjBound").
    double get_dbl_attr(const char* attr) {
        double v = 0.0;
        grb_check(grb().GRBgetdblattr(model_, attr, &v), attr);
        return v;
    }
    /// Read a double attribute array slice [start, start+len).
    std::vector<double> get_dbl_array(const char* attr, int start, int len) {
        std::vector<double> v(len);
        grb_check(grb().GRBgetdblattrarray(model_, attr, start, len, v.data()), attr);
        return v;
    }

    int nvars() const { return nvars_; }
    int ncons() const { return ncons_; }
    const std::string& name() const { return name_; }

    /**
     * @brief Parameter setters targeting the model's own environment copy.
     *
     * In the Gurobi C API every model holds a snapshot of the environment
     * from its creation; writes to the global env do not affect already
     * built models. Parameters must therefore be set through GRBgetenv(model)
     * to take effect on subsequent solves of this model (this matters for
     * LazyConstraints, Threads, TimeLimit, Heuristics, ...).
     * @{
     */
    void set_param_int(const char* pname, int value) {
        GRBenv* menv = grb().GRBgetenv(model_);
        grb_check(grb().GRBsetintparam(menv, pname, value), pname);
    }
    void set_param_dbl(const char* pname, double value) {
        GRBenv* menv = grb().GRBgetenv(model_);
        grb_check(grb().GRBsetdblparam(menv, pname, value), pname);
    }
    /** @} */

private:
    std::string name_;
    GRBmodel* model_ = nullptr;
    int nvars_ = 0;
    int ncons_ = 0;
};

}  // namespace lagcut
