#!/usr/bin/env bash
# Stage 6 (Maintain) skeleton: sigma levels for the latest value of each metric. No model.
# Input CSV, no header: metric,timestamp,value   (append one row per metric per sample; synthetic in dev)
# Baseline = the previous WINDOW values of that metric (the latest is excluded); at least 5 needed.
#   |z| < 1 ok · 1 ≤ |z| < 2 log · 2 ≤ |z| < 3 diagnose · |z| ≥ 3 act (fix PR or pre-approved rollback)
# What each level does is in docs/runbooks/telemetry.md; this script only classifies.
# Usage: .review/telemetry.sh <history.csv> [window=30]
# Writes .review/tmp/telemetry.json. Exit 0 = ok/log only, 1 = diagnose or act, 2 = could not run.
# Status: tested on synthetic CSV only; not yet wired to a production metrics source.
source "$(dirname "$0")/lib.sh"
csv="${1:?usage: telemetry.sh <history.csv> [window]}"; window="${2:-30}"
[[ -f "$csv" ]] || die "not found: $csv"
need jq
out="$TMP_DIR/telemetry.json"
W="$window" awk -F, '
  NF >= 3 && $1 !~ /^#/ { n[$1]++; v[$1, n[$1]] = $3 + 0 }
  END {
    for (m in n) {
      last = v[m, n[m]]; lo = n[m] - ENVIRON["W"]; if (lo < 1) lo = 1
      k = 0; s = 0; for (i = lo; i < n[m]; i++) { k++; s += v[m, i] }
      if (k < 5) { printf "%s\t%s\t\t\t\tinsufficient\n", m, last; continue }
      mean = s / k; ss = 0; for (i = lo; i < n[m]; i++) ss += (v[m, i] - mean) ^ 2
      sd = sqrt(ss / (k - 1))
      if (sd == 0) z = (last == mean) ? 0 : 99; else z = (last - mean) / sd
      a = z < 0 ? -z : z
      lvl = a >= 3 ? "act" : a >= 2 ? "diagnose" : a >= 1 ? "log" : "ok"
      printf "%s\t%s\t%.4g\t%.4g\t%.2f\t%s\n", m, last, mean, sd, z, lvl
    }
  }' "$csv" | sort >"$TMP_DIR/telemetry.tsv"
[[ -s "$TMP_DIR/telemetry.tsv" ]] || die "no rows in $csv"
jq -R -s 'split("\n") | map(select(length > 0) | split("\t")
  | {metric: .[0], value: (.[1]|tonumber), mean: (.[2]|tonumber? // null), sd: (.[3]|tonumber? // null),
     z: (.[4]|tonumber? // null), level: .[5]})' "$TMP_DIR/telemetry.tsv" >"$out"
echo "| Metric | Latest | Mean | SD | z | Level |"; echo "|---|---|---|---|---|---|"
jq -r '.[] | "| \(.metric) | \(.value) | \(.mean // "-") | \(.sd // "-") | \(.z // "-") | \(.level) |"' "$out"
jq -e 'any(.[]; .level == "diagnose" or .level == "act")' "$out" >/dev/null && exit 1
exit 0
