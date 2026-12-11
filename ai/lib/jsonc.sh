# shellcheck shell=bash
# Sourced helper (bash 3.2+, plain awk, no gems). No side effects on source: only a function definition.

# jsonc_strip: reads JSONC on stdin, prints plain JSON: drops // and /* */ comments and trailing commas outside
# strings, so jq can parse it. Strings (URLs, escaped quotes) pass through unchanged.
jsonc_strip() {
  awk '
    { buf = buf $0 "\n" }
    END {
      n = length(buf); out = ""; ws = ""; comma = 0; instr = 0; i = 1
      while (i <= n) {
        c = substr(buf, i, 1); d = substr(buf, i + 1, 1)
        if (instr) {
          out = out c
          if (c == "\\") { out = out d; i += 2; continue }
          if (c == "\"") instr = 0
          i++; continue
        }
        if (c == "/" && d == "/") {
          k = index(substr(buf, i), "\n")
          i = (k == 0) ? n + 1 : i + k - 1
          continue
        }
        if (c == "/" && d == "*") {
          k = index(substr(buf, i + 2), "*/")
          i = (k == 0) ? n + 1 : i + 2 + k + 1
          continue
        }
        if (comma && (c == " " || c == "\t" || c == "\n" || c == "\r")) { ws = ws c; i++; continue }
        if (comma && (c == "}" || c == "]")) { out = out ws; comma = 0; ws = "" }
        if (comma) { out = out "," ws; comma = 0; ws = "" }
        if (c == ",") { comma = 1; i++; continue }
        if (c == "\"") instr = 1
        out = out c
        i++
      }
      if (comma) out = out "," ws
      printf "%s", out
    }
  '
}
