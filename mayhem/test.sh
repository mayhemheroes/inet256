#!/usr/bin/env bash
#
# mayhem/test.sh — RUN inet256's own Go unit tests for the packages the fuzz harnesses
# exercise (src/inet256 addr/prefix parsing + src/internal/bitstr), and report CTRF counts.
# These are real behavioral assertions (marshal/unmarshal round-trips, sign/verify,
# bit-buffer semantics), so a no-op/exit(0) patch of the fuzzed code FAILS here.
#
# `go test` compiles on demand; the commit-image build populated $GOMODCACHE just
# before this runs, so module resolution is satisfied from the in-image cache.
set -uo pipefail
[ -n "${SOURCE_DATE_EPOCH:-}" ] || unset SOURCE_DATE_EPOCH
: "${MAYHEM_JOBS:=$(nproc)}"
cd "$SRC"

export GOFLAGS="${GOFLAGS:--mod=mod}"
export GOPROXY="${GOPROXY:-file://$(go env GOMODCACHE)/cache/download,https://proxy.golang.org,direct}"

emit_ctrf() {
  local tool="$1" passed="$2" failed="$3" skipped="${4:-0}" pending="${5:-0}" other="${6:-0}"
  local tests=$(( passed + failed + skipped + pending + other ))
  cat > "${CTRF_REPORT:-$SRC/ctrf-report.json}" <<JSON
{
  "results": {
    "tool": { "name": "$tool" },
    "summary": {
      "tests": $tests,
      "passed": $passed,
      "failed": $failed,
      "pending": $pending,
      "skipped": $skipped,
      "other": $other
    }
  }
}
JSON
  printf 'CTRF {"results":{"tool":{"name":"%s"},"summary":{"tests":%d,"passed":%d,"failed":%d,"pending":%d,"skipped":%d,"other":%d}}}\n' \
    "$tool" "$tests" "$passed" "$failed" "$pending" "$skipped" "$other"
  [ "$failed" -eq 0 ]
}

PKGS="./src/inet256/... ./src/internal/bitstr/..."

echo "=== go test -v $PKGS ==="
OUT="$(go test -v -count=1 $PKGS 2>&1)" || true
echo "$OUT"

passed=$(printf '%s\n' "$OUT" | grep -cE '^(ok|=== RUN)?.*--- PASS: ' || true)
failed=$(printf '%s\n' "$OUT" | grep -cE '^--- FAIL: ' || true)
skipped=$(printf '%s\n' "$OUT" | grep -cE '^--- SKIP: ' || true)
# Fallback: count run markers as tests if PASS/FAIL lines absent (older go -v format).
if [ "$passed" -eq 0 ] && [ "$failed" -eq 0 ]; then
  # A hard build/compile failure -> record a failure so the oracle fails loudly.
  if printf '%s\n' "$OUT" | grep -qE 'build failed|cannot find package|no such|setup failed|FAIL\b'; then
    emit_ctrf "go-test" 0 1 0
    exit $?
  fi
fi

emit_ctrf "go-test" "$passed" "$failed" "$skipped"
