#!/bin/bash
# Eigen allocation-failure reproducers. Usage: run_oom_tests.sh <eigen include dir>
# Passes (exit 0) when every run ends cleanly: with the DenseStorage patch.
# Fails on stock Eigen 5.0.1: the dense case aborts "free(): double free
# detected", and the SparseLU case crashes at the expand() growth steps
# (14 of 50 single-allocation failures on a 30^3 grid, x86-64 glibc).
set -u
INC=${1:?usage: run_oom_tests.sh <eigen include dir>}
CXX=${CXX:-c++}
# the toolchain's own flags too: on conda, LDFLAGS carries the rpath to the
# environment's libstdc++
FLAGS="${CXXFLAGS:-} ${LDFLAGS:-}"
T=$(mktemp -d); trap 'rm -rf "$T"' EXIT
here=$(cd "$(dirname "$0")" && pwd)
$CXX $FLAGS -std=c++17 -O1 -I"$INC" "$here/dense_resize.cpp" -o "$T/dense" || exit 2
$CXX $FLAGS -std=c++17 -O1 -I"$INC" "$here/sparselu_oom.cpp" -o "$T/slu" || exit 2
bad=0
out=$("$T/dense" 2>&1); rc=$?
echo "dense resize: exit $rc: $(echo "$out" | tr '\n' ' ')"
[ $rc = 0 ] && echo "$out" | grep -q CLEAN || bad=1
total=$(FAIL_AT=1000000 "$T/slu" 0 30 2>&1 | grep -oE 'of [0-9]+' | head -1 | awk '{print $2}')
crashed=""
for k in $(seq 1 "${total:-50}"); do
    out=$(FAIL_AT=$k timeout 120 "$T/slu" 0 30 2>&1); rc=$?
    { [ $rc = 0 ] && echo "$out" | grep -q CLEAN; } || crashed="$crashed $k(exit $rc)"
done
echo "sparselu: failed each of $total large allocations in turn; crashed at:${crashed:- none}"
[ -z "$crashed" ] || bad=1
exit $bad
