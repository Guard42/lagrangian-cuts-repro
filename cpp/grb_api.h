/**
 * @file grb_api.h
 * @brief Runtime loader for the Gurobi C API.
 *
 * Resolves the stable C entry points of gurobi130.dll at runtime via
 * LoadLibrary/GetProcAddress, avoiding any dependency on gurobi_c.h or an
 * import library. Function signatures follow the official Gurobi C API
 * documentation and are stable across releases.
 *
 * Error contract (fast-fail): every wrapper call checks the Gurobi return
 * code and throws std::runtime_error immediately on anything other than
 * zero (GRB_OK). Errors are never swallowed or defaulted.
 */
#pragma once

#ifndef NOMINMAX
#define NOMINMAX
#endif
#include <windows.h>

#include <cstdint>
#include <stdexcept>
#include <string>

namespace lagcut {

extern "C" {
typedef struct _GRBenv GRBenv;
typedef struct _GRBmodel GRBmodel;

// Callback context codes and MIPSOL payload selectors (stable values from
// gurobi_c.h; GRB_CB_MIPSOL_SOL = 4001 requires a preallocated array when
// passed to GRBcbget).
const int GRB_CB_POLLING = 0;
const int GRB_CB_PRESOLVE = 1;
const int GRB_CB_SIMPLEX = 2;
const int GRB_CB_MIP = 3;
const int GRB_CB_MIPSOL = 4;
const int GRB_CB_MIPNODE = 5;
const int GRB_CB_MESSAGE = 6;
const int GRB_CB_MIPSOL_SOL = 4001;
const int GRB_CB_MIPSOL_OBJ = 4002;
const int GRB_CB_MIPSOL_OBJBST = 4003;
const int GRB_CB_MIPSOL_OBJBND = 4004;
const int GRB_CB_MIPSOL_NODCNT = 4005;
const int GRB_CB_MIPSOL_SOLCNT = 4006;

typedef int (*FGRBloadenv)(GRBenv** env, const char* logfilename);
typedef void (*FGRBfreeenv)(GRBenv* env);
typedef int (*FGRBnewmodel)(GRBenv* env, GRBmodel** model, const char* name, int numvars,
                            double* obj, double* lb, double* ub, char* vtype, char** varnames);
typedef int (*FGRBfreemodel)(GRBmodel* model);
typedef int (*FGRBaddvars)(GRBmodel* model, int numvars, int numnz, int* vbeg, int* vind,
                           double* vval, double* obj, double* lb, double* ub, char* vtype,
                           char** varnames);
typedef int (*FGRBaddconstr)(GRBmodel* model, int numnz, int* cind, double* cval, char sense,
                             double rhs, const char* constrname);
typedef int (*FGRBaddconstrs)(GRBmodel* model, int numconstrs, int numnz, int* cbeg, int* cind,
                              double* cval, char* sense, double* rhs, char** constrnames);
typedef int (*FGRBchgcoeffs)(GRBmodel* model, int numcoefs, int* cind, int* vind, double* val);
typedef int (*FGRBdelconstrs)(GRBmodel* model, int num, const int* ind);
typedef int (*FGRBdelvars)(GRBmodel* model, int num, const int* ind);
typedef int (*FGRBsetdblattrlist)(GRBmodel* model, const char* attrname, int len, int* ind,
                                  double* values);
typedef int (*FGRBsetcharattrlist)(GRBmodel* model, const char* attrname, int len, int* ind,
                                   char* newvalues);
typedef int (*FGRBsetintattr)(GRBmodel* model, const char* attrname, int value);
typedef int (*FGRBsetdblattr)(GRBmodel* model, const char* attrname, double value);
typedef int (*FGRBsetintparam)(GRBenv* env, const char* paramname, int value);
typedef int (*FGRBsetdblparam)(GRBenv* env, const char* paramname, double value);
typedef int (*FGRBsetstrparam)(GRBenv* env, const char* paramname, const char* value);
typedef int (*FGRBgetdblparam)(GRBenv* env, const char* paramname, double* value);
typedef char* (*FGRBgeterrormsg)(GRBenv* env);
typedef int (*FGRBgetintparam)(GRBenv* env, const char* paramname, int* value);
typedef GRBenv* (*FGRBgetenv)(GRBmodel* model);
typedef int (*FGRBoptimize)(GRBmodel* model);
typedef int (*FGRBupdatemodel)(GRBmodel* model);
typedef int (*FGRBgetintattr)(GRBmodel* model, const char* attrname, int* value);
typedef int (*FGRBgetdblattr)(GRBmodel* model, const char* attrname, double* value);
typedef int (*FGRBgetdblattrarray)(GRBmodel* model, const char* attrname, int start, int len,
                                   double* values);
typedef int (*FGRBsetcallbackfunc)(GRBmodel* model,
                                   int (*cb)(GRBmodel* model, void* cbdata, int where,
                                             void* usrdata),
                                   void* usrdata);
typedef int (*FGRBcbget)(void* cbdata, int where, int what, void* resultP);
typedef int (*FGRBcblazy)(void* cbdata, int len, int* ind, double* val, char sense, double rhs);
typedef int (*FGRBaddqpterms)(GRBmodel* model, int numqnz, int* qrow, int* qcol, double* qval);
typedef int (*FGRBdelq)(GRBmodel* model);
typedef int (*FGRBterminate)(GRBmodel* model);
}  // extern "C"

struct GrbApi {
    FGRBloadenv GRBloadenv = nullptr;
    FGRBfreeenv GRBfreeenv = nullptr;
    FGRBnewmodel GRBnewmodel = nullptr;
    FGRBfreemodel GRBfreemodel = nullptr;
    FGRBaddvars GRBaddvars = nullptr;
    FGRBaddconstr GRBaddconstr = nullptr;
    FGRBaddconstrs GRBaddconstrs = nullptr;
    FGRBchgcoeffs GRBchgcoeffs = nullptr;
    FGRBdelconstrs GRBdelconstrs = nullptr;
    FGRBdelvars GRBdelvars = nullptr;
    FGRBsetdblattrlist GRBsetdblattrlist = nullptr;
    FGRBsetcharattrlist GRBsetcharattrlist = nullptr;
    FGRBsetintattr GRBsetintattr = nullptr;
    FGRBsetdblattr GRBsetdblattr = nullptr;
    FGRBsetintparam GRBsetintparam = nullptr;
    FGRBsetdblparam GRBsetdblparam = nullptr;
    FGRBsetstrparam GRBsetstrparam = nullptr;
    FGRBgetdblparam GRBgetdblparam = nullptr;
    FGRBgeterrormsg GRBgeterrormsg = nullptr;
    FGRBgetintparam GRBgetintparam = nullptr;
    FGRBgetenv GRBgetenv = nullptr;
    FGRBoptimize GRBoptimize = nullptr;
    FGRBupdatemodel GRBupdatemodel = nullptr;
    FGRBgetintattr GRBgetintattr = nullptr;
    FGRBgetdblattr GRBgetdblattr = nullptr;
    FGRBgetdblattrarray GRBgetdblattrarray = nullptr;
    FGRBsetcallbackfunc GRBsetcallbackfunc = nullptr;
    FGRBcbget GRBcbget = nullptr;
    FGRBcblazy GRBcblazy = nullptr;
    FGRBaddqpterms GRBaddqpterms = nullptr;
    FGRBdelq GRBdelq = nullptr;
    FGRBterminate GRBterminate = nullptr;

    HMODULE module = nullptr;
    GRBenv* env = nullptr;

    /**
     * @brief Load the Gurobi DLL and create the shared environment.
     *
     * Resolves every function pointer from @p dll_path and creates a shared
     * GRBenv configured with OutputFlag=0, Threads=1 and Seed=0.
     * Model-specific parameters (e.g. TimeLimit) are set per solve on the
     * per-model environment copies.
     *
     * @param dll_path Absolute or relative path of gurobi130.dll.
     * @throws std::runtime_error if the DLL or any entry point is missing,
     *         or if GRBloadenv reports a nonzero code.
     */
    void load(const char* dll_path);
};

/**
 * @brief Process-wide singleton accessor for the loaded Gurobi API.
 * @return Reference to the API table; call GrbApi::load() before first use.
 */
GrbApi& grb();

/**
 * @brief Check a Gurobi C API return code (fast-fail).
 * @param code Return code from a GRB* call; zero (GRB_OK) means success.
 * @param what Human-readable call site description embedded in the error.
 * @throws std::runtime_error when @p code is nonzero; never swallows errors.
 */
inline void grb_check(int code, const char* what) {
    if (code != 0) {
        throw std::runtime_error(std::string("Gurobi C API call failed (") + what +
                                 "): code " + std::to_string(code));
    }
}

}  // namespace lagcut
