/** @file util.h
 * @brief Shared utilities: line-based file reading, numeric parsing,
 *        monotonic timing and a minimal JSON writer.
 */
#pragma once

#include <chrono>
#include <cstdio>
#include <fstream>
#include <sstream>
#include <stdexcept>
#include <string>
#include <vector>

namespace lagcut {

/**
 * @brief Round-trip a value through float32 storage precision.
 *
 * Mirrors the author's numpy float32 data pipeline: instance files are read
 * as float32, so all derived quantities must reproduce that rounding.
 */
inline double f32(double v) { return static_cast<double>(static_cast<float>(v)); }

/**
 * @brief Read all lines of a text file with trailing CR/space/tab stripped.
 * @param path File path.
 * @return Lines in order, terminators removed.
 * @throws std::runtime_error if the file cannot be opened.
 */
inline std::vector<std::string> read_lines(const std::string& path) {
    std::ifstream f(path);
    if (!f) {
        throw std::runtime_error("Cannot open file: " + path);
    }
    std::vector<std::string> lines;
    std::string line;
    while (std::getline(f, line)) {
        while (!line.empty() && (line.back() == '\r' || line.back() == ' ' || line.back() == '\t')) {
            line.pop_back();
        }
        lines.push_back(line);
    }
    return lines;
}

/**
 * @brief Parse a flat numeric list "[a, b, c]" or "[a b c]" (comma- or
 *        whitespace-separated, as written by the author's Python data tool).
 * @param line Input line containing the bracketed list.
 * @return Parsed numbers in order.
 * @throws std::runtime_error if brackets are missing.
 */
inline std::vector<double> parse_bracket_nums(const std::string& line) {
    size_t b = line.find('[');
    size_t e = line.rfind(']');
    if (b == std::string::npos || e == std::string::npos || e < b) {
        throw std::runtime_error("Numeric list line is missing brackets: " + line.substr(0, 60));
    }
    std::string inner = line.substr(b + 1, e - b - 1);
    for (char& ch : inner) {
        if (ch == ',') {
            ch = ' ';
        }
    }
    std::istringstream ss(inner);
    std::vector<double> out;
    double v;
    while (ss >> v) {
        out.push_back(v);
    }
    return out;
}

/**
 * @brief Parse a "[row; row; ...]" matrix line: whitespace within rows,
 *        semicolons between rows.
 * @param line Input line containing the bracketed matrix.
 * @param[out] rows Number of parsed rows.
 * @param[out] cols Column count of the first non-empty row.
 * @return Row-major matrix entries.
 * @throws std::runtime_error if brackets are missing or rows have unequal
 *         lengths.
 */
inline std::vector<double> parse_bracket_matrix(const std::string& line, int& rows, int& cols) {
    size_t b = line.find('[');
    size_t e = line.rfind(']');
    if (b == std::string::npos || e == std::string::npos || e < b) {
        throw std::runtime_error("Matrix line is missing brackets: " + line.substr(0, 60));
    }
    std::string inner = line.substr(b + 1, e - b - 1);
    std::vector<double> out;
    rows = 0;
    cols = -1;
    size_t pos = 0;
    while (pos <= inner.size()) {
        size_t semi = inner.find(';', pos);
        std::string rowstr = (semi == std::string::npos) ? inner.substr(pos)
                                                         : inner.substr(pos, semi - pos);
        std::istringstream ss(rowstr);
        double v;
        int c = 0;
        while (ss >> v) {
            out.push_back(v);
            ++c;
        }
        if (c > 0) {
            if (cols == -1) {
                cols = c;
            } else if (c != cols) {
                throw std::runtime_error("Matrix rows have unequal lengths");
            }
            ++rows;
        }
        if (semi == std::string::npos) {
            break;
        }
        pos = semi + 1;
    }
    return out;
}

/**
 * @brief Monotonic wall-clock seconds (steady_clock based, for elapsed-time
 *        accounting only).
 */
inline double now_sec() {
    using namespace std::chrono;
    return duration_cast<duration<double>>(steady_clock::now().time_since_epoch()).count();
}

/**
 * @brief Minimal streaming JSON object writer consumed by the analysis
 *        scripts in analysis/.
 *
 * Emits a single top-level object. Callers build nested structures with
 * begin_object/begin_array ... end_block and key/value pairs. All methods
 * fail silently only if the stream dies; construction fails hard.
 */
class JsonWriter {
public:
    /**
     * @brief Open the output file and start the root object.
     * @param path Destination file path.
     * @throws std::runtime_error if the file cannot be written.
     */
    explicit JsonWriter(const std::string& path) {
        f_.open(path);
        if (!f_) {
            throw std::runtime_error("Cannot write JSON to: " + path);
        }
        f_ << "{";  // root object
    }
    /// Close any open blocks and terminate the root object.
    ~JsonWriter() {
        if (f_.is_open()) {
            f_ << "\n}\n";
        }
    }
    /// Open a nested object under @p key.
    void begin_object(const std::string& key) { sep(); f_ << "\"" << key << "\": {"; first_ = true; open_.push_back('o'); }
    /// Open a nested array under @p key.
    void begin_array(const std::string& key) { sep(); f_ << "\"" << key << "\": ["; first_ = true; open_.push_back('a'); }
    /// Close the most recently opened object or array.
    void end_block() {
        char t = open_.back();
        open_.pop_back();
        f_ << (t == 'o' ? "}" : "]");
        first_ = false;
    }
    /// Write a raw string value; @p v must carry its own JSON quoting.
    void kv(const std::string& key, const std::string& v) {
        sep();
        f_ << "\"" << key << "\": " << v;
    }

    /// Write a floating-point value.
    void kv_num(const std::string& key, double v) {
        sep();
        f_ << "\"" << key << "\": " << v;
    }
    /// Write an integer value.
    void kv_int(const std::string& key, long long v) {
        sep();
        f_ << "\"" << key << "\": " << v;
    }
    /// Write a boolean value.
    void kv_bool(const std::string& key, bool v) {
        sep();
        f_ << "\"" << key << "\": " << (v ? "true" : "false");
    }
    /// Begin an array-element object (curve/status event points).
    void array_begin_object() { sep(); f_ << "{"; first_in_elem_ = true; open_.push_back('o'); }
    /// Write a floating-point field inside an array-element object.
    void elem_kv(const std::string& key, double v) {
        if (!first_in_elem_) f_ << ", ";
        first_in_elem_ = false;
        f_ << "\"" << key << "\": " << v;
    }
    /// Write an integer field inside an array-element object.
    void elem_kv_int(const std::string& key, long long v) {
        if (!first_in_elem_) f_ << ", ";
        first_in_elem_ = false;
        f_ << "\"" << key << "\": " << v;
    }
    /// Close an array-element object.
    void array_end_object() {
        f_ << "}";
        open_.pop_back();
        first_ = false;
    }

private:
    /// Emit a ", " separator unless this is the first field of the block.
    void sep() {
        if (first_) {
            first_ = false;
            return;
        }
        f_ << ", ";
    }
    std::ofstream f_;
    bool first_ = true;
    bool first_in_elem_ = true;
    std::vector<char> open_;
};

}  // namespace lagcut
