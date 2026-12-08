/** @file grb_api.cpp
 * @brief Implementation of the runtime Gurobi C API loader (see grb_api.h).
 */
#include "grb_api.h"

#include <cstdlib>

namespace lagcut {

namespace {
GrbApi g_api;
}  // namespace

GrbApi& grb() { return g_api; }

void GrbApi::load(const char* dll_path) {
    if (module != nullptr) {
        return;  // Idempotent: the first successful load wins.
    }
    module = LoadLibraryA(dll_path);
    if (module == nullptr) {
        throw std::runtime_error(std::string("Failed to load Gurobi DLL: ") + dll_path);
    }
    // Resolve one export by name; any missing entry point is a hard error
    // because every declaration in GrbApi is required by the algorithms.
    auto resolve = [&](const char* name) {
        void* fn = reinterpret_cast<void*>(GetProcAddress(module, name));
        if (fn == nullptr) {
            throw std::runtime_error(std::string("Missing DLL export: ") + name);
        }
        return fn;
    };
    GRBloadenv = reinterpret_cast<FGRBloadenv>(resolve("GRBloadenv"));
    GRBfreeenv = reinterpret_cast<FGRBfreeenv>(resolve("GRBfreeenv"));
    GRBnewmodel = reinterpret_cast<FGRBnewmodel>(resolve("GRBnewmodel"));
    GRBfreemodel = reinterpret_cast<FGRBfreemodel>(resolve("GRBfreemodel"));
    GRBaddvars = reinterpret_cast<FGRBaddvars>(resolve("GRBaddvars"));
    GRBaddconstr = reinterpret_cast<FGRBaddconstr>(resolve("GRBaddconstr"));
    GRBaddconstrs = reinterpret_cast<FGRBaddconstrs>(resolve("GRBaddconstrs"));
    GRBchgcoeffs = reinterpret_cast<FGRBchgcoeffs>(resolve("GRBchgcoeffs"));
    GRBdelconstrs = reinterpret_cast<FGRBdelconstrs>(resolve("GRBdelconstrs"));
    GRBdelvars = reinterpret_cast<FGRBdelvars>(resolve("GRBdelvars"));
    GRBsetdblattrlist = reinterpret_cast<FGRBsetdblattrlist>(resolve("GRBsetdblattrlist"));
    GRBsetcharattrlist = reinterpret_cast<FGRBsetcharattrlist>(resolve("GRBsetcharattrlist"));
    GRBsetintattr = reinterpret_cast<FGRBsetintattr>(resolve("GRBsetintattr"));
    GRBsetdblattr = reinterpret_cast<FGRBsetdblattr>(resolve("GRBsetdblattr"));
    GRBsetintparam = reinterpret_cast<FGRBsetintparam>(resolve("GRBsetintparam"));
    GRBsetdblparam = reinterpret_cast<FGRBsetdblparam>(resolve("GRBsetdblparam"));
    GRBsetstrparam = reinterpret_cast<FGRBsetstrparam>(resolve("GRBsetstrparam"));
    GRBgetdblparam = reinterpret_cast<FGRBgetdblparam>(resolve("GRBgetdblparam"));
    GRBgeterrormsg = reinterpret_cast<FGRBgeterrormsg>(resolve("GRBgeterrormsg"));
    GRBgetintparam = reinterpret_cast<FGRBgetintparam>(resolve("GRBgetintparam"));
    GRBgetenv = reinterpret_cast<FGRBgetenv>(resolve("GRBgetenv"));
    GRBoptimize = reinterpret_cast<FGRBoptimize>(resolve("GRBoptimize"));
    GRBupdatemodel = reinterpret_cast<FGRBupdatemodel>(resolve("GRBupdatemodel"));
    GRBgetintattr = reinterpret_cast<FGRBgetintattr>(resolve("GRBgetintattr"));
    GRBgetdblattr = reinterpret_cast<FGRBgetdblattr>(resolve("GRBgetdblattr"));
    GRBgetdblattrarray = reinterpret_cast<FGRBgetdblattrarray>(resolve("GRBgetdblattrarray"));
    GRBsetcallbackfunc = reinterpret_cast<FGRBsetcallbackfunc>(resolve("GRBsetcallbackfunc"));
    GRBcbget = reinterpret_cast<FGRBcbget>(resolve("GRBcbget"));
    GRBcblazy = reinterpret_cast<FGRBcblazy>(resolve("GRBcblazy"));
    GRBaddqpterms = reinterpret_cast<FGRBaddqpterms>(resolve("GRBaddqpterms"));
    GRBdelq = reinterpret_cast<FGRBdelq>(resolve("GRBdelq"));
    GRBterminate = reinterpret_cast<FGRBterminate>(resolve("GRBterminate"));

    grb_check(GRBloadenv(&env, nullptr), "GRBloadenv");
    // Debug switch: solver log goes to stdout when LAGCUT_OUTPUT=1 is set.
    const char* dbg = std::getenv("LAGCUT_OUTPUT");
    grb_check(GRBsetintparam(env, "OutputFlag", (dbg != nullptr && dbg[0] == '1') ? 1 : 0),
              "OutputFlag");
    grb_check(GRBsetintparam(env, "Threads", 1), "Threads");
    grb_check(GRBsetintparam(env, "Seed", 0), "Seed");
}

}  // namespace lagcut
