#!/usr/bin/env bash
#
# mayhem/build.sh — build inet256's go-fuzz harnesses as sanitized libFuzzer
# binaries (OSS-Fuzz Go path: go-fuzz-build -libfuzzer + clang link).
#
# Runs inside the commit image (GO mayhem/Dockerfile) as `mayhem` in /mayhem.
# GOROOT/GOPATH/GOMODCACHE are pinned by the Dockerfile ENV (under /opt/toolchains —
# absolute, $HOME-independent).
#
# AIR-GAPPED CONTRACT (SPEC §6.5): the PATCH tier re-runs THIS script OFFLINE.
#   - This FIRST build (in CI, online) populates the module cache under $GOMODCACHE.
#   - GOPROXY points at the in-image file proxy FIRST, network LAST: the offline
#     re-run resolves entirely from the cache; the network entries only fill
#     cache-misses on the first online build. -mod=mod lets go-fuzz-build's
#     `go get` of go-fuzz-dep update go.mod from the cache.
set -euo pipefail

[ -n "${SOURCE_DATE_EPOCH:-}" ] || unset SOURCE_DATE_EPOCH

: "${CC:=clang}" ; : "${CXX:=clang++}" ; : "${LIB_FUZZING_ENGINE:=-fsanitize=fuzzer}"
# OSS-Fuzz Go path is ASan-only for the libFuzzer link.
: "${SANITIZER_FLAGS=-fsanitize=address}"
: "${MAYHEM_JOBS:=$(nproc)}"
# DWARF < 4 for Mayhem triage (§6.2 item 10) — clang-19 plain -g emits DWARF-5.
: "${GO_DEBUG_FLAGS:=-gdwarf-3}"
export CC CXX LIB_FUZZING_ENGINE SANITIZER_FLAGS MAYHEM_JOBS GO_DEBUG_FLAGS
# cgo compiles C shims (_cgo_export.c, gcc_*.c) with clang, which defaults to DWARF-5.
# Force DWARF < 4 there too (Go's own objects are already DWARF-4 under Go 1.24).
export CGO_CFLAGS="${CGO_CFLAGS:-} $GO_DEBUG_FLAGS"

# Resolve modules offline-first from the in-image cache; network only as a fallback.
export GOFLAGS="${GOFLAGS:--mod=mod}"
export GOPROXY="${GOPROXY:-file://$(go env GOMODCACHE)/cache/download,https://proxy.golang.org,direct}"

cd "$SRC"
go version

# go-fuzz-build needs go-fuzz-dep on the module graph, and the harnesses use
# go-fuzz-headers. With -mod=mod + the file-proxy GOPROXY these resolve from the
# cache offline (no-op if already present).
go get github.com/dvyukov/go-fuzz/go-fuzz-dep
go get github.com/AdaLogics/go-fuzz-headers

mkdir -p "$SRC/mayhem-build"

# target-name -> harness package dir (target name preserved for corpus continuity).
build_target() {
  local target="$1" dir="$2"
  echo "=== building $target (go-fuzz-build -libfuzzer) from $dir ==="
  (
    cd "$SRC/$dir"
    go-fuzz-build -libfuzzer -o "$SRC/mayhem-build/$target.a"
  )
  $CXX $SANITIZER_FLAGS $GO_DEBUG_FLAGS $LIB_FUZZING_ENGINE "$SRC/mayhem-build/$target.a" -o "/mayhem/$target"
  echo "built /mayhem/$target"
}

build_target fuzzInet256_client  mayhem/Inet256_client
build_target fuzzInet256_inet256 mayhem/Inet256_inet256

echo "build.sh complete"
