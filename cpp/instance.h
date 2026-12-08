/** @file instance.h
 * @brief Instance data structures and readers for the three benchmark
 *        families: SSLP/SSLPV (the author's private 8-line txt format) and
 *        SNIP (arc-list format).
 *
 * Numerical fidelity note: SSLP matrices, q0, h and scenario probabilities
 * are rounded through float32 to reproduce the author's numpy float32
 * reading pipeline; the SNIP files are read as double throughout. All
 * parsers are fast-fail: any structural mismatch throws std::runtime_error.
 */
#pragma once

#include <algorithm>
#include <sstream>
#include <stdexcept>
#include <string>
#include <unordered_map>
#include <vector>

#include "util.h"

namespace lagcut {

/**
 * @brief SSLP/SSLPV instance data (Chen & Luedtke benchmark family).
 */
struct SslpData {
    int m = 0;             /// Number of sites (first-stage variables of plain SSLP).
    int n = 0;             /// Number of customers (second-stage dimension rows).
    int S = 0;             /// Number of scenarios.
    bool variant = false;  /// SSLPV flag: first stage splits into binary x^b and continuous x^n.
    double rho = 0.5;      /// SSLPV blending coefficient.
    int Nfv = 0;           /// First-stage dimension: m (SSLP) or 2m (SSLPV).
    std::vector<double> c;   /// First-stage costs, length Nfv.
    std::vector<double> q;   /// Second-stage costs qMtr, n x m row-major.
    std::vector<double> q0;  /// Fixed second-stage costs, length m.
    std::vector<double> d;   /// Technology matrix dMtr, n x m row-major.
    double u = 0.0;          /// Capacity Nu (scalar, line 6).
    std::vector<double> h;   /// Right-hand sides hMtr, n x S row-major.
    std::vector<double> p;   /// Scenario probabilities, length S.

    /**
     * @brief Parse an SSLP instance file (8 non-empty lines: dimensions, c,
     *        q, q0, d, u, h, p).
     * @param path Instance file path.
     * @param variant True for the SSLPV variant (c split into (1-rho)c and
     *        rho*c blocks; matrices unchanged).
     * @return Parsed instance.
     * @throws std::runtime_error on wrong line count, unparsable header or
     *         any dimension mismatch.
     */
    static SslpData load(const std::string& path, bool variant) {
        auto lines = read_lines(path);
        std::vector<std::string> nz;
        for (auto& l : lines) {
            if (!l.empty()) nz.push_back(l);
        }
        if (nz.size() != 8) {
            throw std::runtime_error("SSLP file does not contain 8 lines: " + path);
        }
        SslpData D;
        D.variant = variant;
        auto fline = parse_bracket_nums(nz[0]);
        if (fline.size() != 3) {
            throw std::runtime_error("Failed to parse the dimension header: " + path);
        }
        D.m = static_cast<int>(fline[0]);
        D.n = static_cast<int>(fline[1]);
        D.S = static_cast<int>(fline[2]);
        D.Nfv = variant ? 2 * D.m : D.m;

        auto cvec = parse_bracket_nums(nz[1]);
        int qr, qc, dr, dc, hr, hc;
        auto qm = parse_bracket_matrix(nz[2], qr, qc);
        auto q0v = parse_bracket_nums(nz[3]);
        auto dm = parse_bracket_matrix(nz[4], dr, dc);
        D.u = std::stod(nz[5]);
        auto hm = parse_bracket_matrix(nz[6], hr, hc);
        auto pv = parse_bracket_nums(nz[7]);

        if (static_cast<int>(cvec.size()) != D.m || qr != D.n || qc != D.m ||
            static_cast<int>(q0v.size()) != D.m || dr != D.n || dc != D.m || hr != D.n ||
            hc != D.S || static_cast<int>(pv.size()) != D.S) {
            throw std::runtime_error("SSLP dimension mismatch: " + path);
        }

        // SSLPV: split c into (1-rho)*c and rho*c blocks; all other matrices
        // are stored as read.
        D.c.resize(D.Nfv);
        for (int j = 0; j < D.m; ++j) {
            double cj = f32(cvec[j]);
            D.c[j] = variant ? (1.0 - D.rho) * cj : cj;
            if (variant) {
                D.c[D.m + j] = D.rho * cj;
            }
        }
        D.q.resize(static_cast<size_t>(D.n) * D.m);
        D.d.resize(static_cast<size_t>(D.n) * D.m);
        for (size_t k = 0; k < D.q.size(); ++k) {
            D.q[k] = f32(qm[k]);
            D.d[k] = f32(dm[k]);
        }
        D.q0.resize(D.m);
        for (int j = 0; j < D.m; ++j) {
            D.q0[j] = f32(q0v[j]);
        }
        D.h.resize(static_cast<size_t>(D.n) * D.S);
        for (size_t k = 0; k < D.h.size(); ++k) {
            D.h[k] = f32(hm[k]);
        }
        D.p.resize(D.S);
        for (int s = 0; s < D.S; ++s) {
            D.p[s] = f32(pv[s]);
        }
        return D;
    }
};

/// One SNIP arc: tail @p i, head @p j, reliability @p r, post-interdiction
/// reliability @p q.
struct SnipArc {
    int i = 0;
    int j = 0;
    double r = 0.0;
    double q = 0.0;
};

/**
 * @brief SNIP instance data (sensor interdiction family).
 */
struct SnipData {
    int R = 0;                /// Sensor budget b.
    int snip_no = 0;          /// Scenario class 1..4 (controls interdiction effectiveness).
    std::vector<SnipArc> A;   /// Non-interdictable arcs.
    std::vector<SnipArc> AD;  /// Interdictable arcs; Nfv = |AD| first-stage decisions.
    std::vector<int> nodes;   /// Sorted, de-duplicated node ids.
    std::unordered_map<int, int> ind;  /// node id -> compact index.
    int a = 0, ad = 0, Nfv = 0, n = 0, S = 0;
    std::vector<double> c;    /// First-stage costs, all zero (no first-stage cost).
    /// One scenario: origin @p o, destination @p v, probability @p prob.
    struct Scen {
        int o = 0;
        int v = 0;
        double prob = 0.0;
    };
    std::vector<Scen> scen;
    std::vector<double> psi;  /// Disruption matrix PSI, S x n row-major.

    /**
     * @brief Read a SNIP instance directory (nonint_/int_ arc lists,
     *        Scenarios.txt, psi_reformat.txt).
     * @param dir Directory containing the SNIP instance files.
     * @param instance_name Instance base name (e.g. "instance0").
     * @param budget Sensor budget b.
     * @param snip_no Interdiction class 1..4; the interdicted reliability q
     *        is recomputed from r per the author's rule (1: q, 2: 0.5r,
     *        3: 0.1r, 4: 0) regardless of any q column in the file.
     * @return Parsed instance.
     * @throws std::runtime_error on any unparsable line or structural
     *         mismatch (arc tokens, scenario rows, PSI shape, bad snip_no).
     */
    static SnipData load(const std::string& dir, const std::string& instance_name, int budget,
                         int snip_no) {
        SnipData D;
        D.R = budget;
        D.snip_no = snip_no;

        auto read_arcs = [&](const std::string& path, bool interdictable) {
            auto lines = read_lines(path);
            std::vector<std::string> nz;
            for (auto& l : lines) {
                if (!l.empty()) nz.push_back(l);
            }
            std::vector<SnipArc>& out = interdictable ? D.AD : D.A;
            for (auto& l : nz) {
                std::istringstream ss(l);
                std::vector<std::string> tok;
                std::string t;
                while (ss >> t) tok.push_back(t);
                if (tok.size() != 3 && tok.size() != 4) {
                    throw std::runtime_error("Failed to parse arc line: " + l);
                }
                SnipArc arc;
                arc.i = std::stoi(tok[0]);
                arc.j = std::stoi(tok[1]);
                arc.r = std::stod(tok[2]);
                arc.q = tok.size() == 4 ? std::stod(tok[3]) : arc.r;
                // Non-interdictable arcs keep q = r; interdictable arcs are
                // rescaled by snip_no below (author's rule overrides the file).
                if (!interdictable) {
                    arc.q = arc.r;
                }
                out.push_back(arc);
            }
        };
        // The int_ file lists (i, j, r[, q]); the authoritative q follows the
        // author's snipNo-dependent recomputation applied below.
        read_arcs(dir + "/nonint_" + instance_name + ".txt", false);
        read_arcs(dir + "/int_" + instance_name + ".txt", true);
        for (auto& arc : D.AD) {
            switch (snip_no) {
                case 1: arc.q = arc.q; break;
                case 2: arc.q = 0.5 * arc.r; break;
                case 3: arc.q = 0.1 * arc.r; break;
                case 4: arc.q = 0.0; break;
                default: throw std::runtime_error("Invalid snip_no");
            }
        }

        D.a = static_cast<int>(D.A.size());
        D.ad = static_cast<int>(D.AD.size());
        D.Nfv = D.ad;
        D.c.assign(D.Nfv, 0.0);

        // Node set: union of arc endpoints, sorted and de-duplicated.
        std::vector<int> all_nodes;
        for (auto& arc : D.A) {
            all_nodes.push_back(arc.i);
            all_nodes.push_back(arc.j);
        }
        for (auto& arc : D.AD) {
            all_nodes.push_back(arc.i);
            all_nodes.push_back(arc.j);
        }
        std::sort(all_nodes.begin(), all_nodes.end());
        all_nodes.erase(std::unique(all_nodes.begin(), all_nodes.end()), all_nodes.end());
        D.nodes = all_nodes;
        D.n = static_cast<int>(D.nodes.size());
        for (int k = 0; k < D.n; ++k) {
            D.ind[D.nodes[k]] = k;
        }

        // Scenarios.
        auto slines = read_lines(dir + "/Scenarios.txt");
        for (auto& l : slines) {
            if (l.empty()) continue;
            std::istringstream ss(l);
            long long o, v;
            double prob;
            if (!(ss >> o >> v >> prob)) {
                throw std::runtime_error("Failed to parse scenario line: " + l);
            }
            SnipData::Scen sc;
            sc.o = static_cast<int>(o);
            sc.v = static_cast<int>(v);
            sc.prob = prob;
            D.scen.push_back(sc);
        }
        D.S = static_cast<int>(D.scen.size());

        // PSI matrix: exactly one row per scenario, n columns each.
        auto plines = read_lines(dir + "/psi_reformat.txt");
        std::vector<std::string> pnz;
        for (auto& l : plines) {
            if (!l.empty()) pnz.push_back(l);
        }
        if (static_cast<int>(pnz.size()) != D.S) {
            throw std::runtime_error("PSI row count does not match the scenario count");
        }
        D.psi.assign(static_cast<size_t>(D.S) * D.n, 0.0);
        for (int s = 0; s < D.S; ++s) {
            std::istringstream ss(pnz[s]);
            for (int k = 0; k < D.n; ++k) {
                if (!(ss >> D.psi[static_cast<size_t>(s) * D.n + k])) {
                    throw std::runtime_error("PSI row has too few columns");
                }
            }
        }
        return D;
    }

    /**
     * @brief PSI entry for scenario @p s at original node id @p node_id.
     * @throws std::runtime_error if the node id is unknown.
     */
    double psi_at(int s, int node_id) const {
        auto it = ind.find(node_id);
        if (it == ind.end()) {
            throw std::runtime_error("PSI has no entry for node: " + std::to_string(node_id));
        }
        return psi[static_cast<size_t>(s) * n + it->second];
    }
};

}  // namespace lagcut
