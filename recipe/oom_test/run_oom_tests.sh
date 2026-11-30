#!/bin/bash
# Eigen allocation-failure reproducers. Usage: run_oom_tests.sh <eigen include dir>
# Passes (exit 0) when every run ends cleanly: with the DenseStorage patch.
# Fails on stock Eigen 5.0.1: the dense case aborts "free(): double free
# detected", and the SparseLU case crashes at the expand() growth steps
# (14 of 50 single-allocation failures on a 30^3 grid, x86-64 glibc).
#
# Every step says what it is before it starts and how long it took, and
# every run of a program is under `timeout`: a step that hangs fails the
# test with a line naming it, not a job that is silent until the CI's own
# limit (6 h on GitHub; seen 2026-11-30, when the allocation count hung).
set -u
INC=${1:?usage: run_oom_tests.sh <eigen include dir>}
CXX=${CXX:-c++}
# the toolchain's own flags too: on conda, LDFLAGS carries the rpath to the
# environment's libstdc++
FLAGS="${CXXFLAGS:-} ${LDFLAGS:-}"
LIMIT=${OOM_TEST_LIMIT:-120}  # seconds for one run of a program
T=$(mktemp -d); trap 'rm -rf "$T"' EXIT
here=$(cd "$(dirname "$0")" && pwd)

step() { echo "oom_test: $*"; t0=$(date +%s); }
took() { echo "oom_test:   ... $(( $(date +%s) - t0 )) s"; }

echo "oom_test: CXX=$CXX"
echo "oom_test: flags=$FLAGS"
step "compiling dense_resize.cpp"
$CXX $FLAGS -std=c++17 -O1 -I"$INC" "$here/dense_resize.cpp" -o "$T/dense" || exit 2
took
step "compiling sparselu_oom.cpp"
$CXX $FLAGS -std=c++17 -O1 -I"$INC" "$here/sparselu_oom.cpp" -o "$T/slu" || exit 2
took

bad=0
step "dense resize (timeout $LIMIT s)"
out=$(timeout $LIMIT "$T/dense" 2>&1); rc=$?
echo "dense resize: exit $rc: $(echo "$out" | tr '\n' ' ')"
[ $rc = 0 ] && echo "$out" | grep -q CLEAN || bad=1
took

# How many large allocations an unfailed factorization makes: the runs below
# fail each of them in turn. A FAIL_AT past the count arms the hook, which
# then never fires.
step "sparselu: an unfailed factorization, counting its large allocations (timeout $LIMIT s)"
out=$(FAIL_AT=1000000 timeout $LIMIT "$T/slu" 0 30 2>&1); rc=$?
echo "sparselu count: exit $rc: $(echo "$out" | tr '\n' ' ')"
took
if [ $rc != 0 ] || ! echo "$out" | grep -q CLEAN; then
    if [ $rc = 124 ]; then
        echo "sparselu count: did not finish in $LIMIT s"
        # slow, or never returns? The same unfailed factorization, 10^3
        # unknowns in place of 30^3: a second or less where it works at all.
        step "sparselu: the same count on a 10^3 grid (timeout $LIMIT s), to tell slow from stuck"
        out=$(FAIL_AT=1000000 timeout $LIMIT "$T/slu" 0 10 2>&1); rc=$?
        echo "sparselu count 10^3: exit $rc: $(echo "$out" | tr '\n' ' ')"
        took
    fi
    echo "oom_test: FAILED at the allocation count; the runs failing each allocation were not made"
    exit 1
fi
total=$(echo "$out" | grep -oE 'of [0-9]+' | head -1 | awk '{print $2}')
if [ -z "$total" ]; then
    echo "oom_test: FAILED: the count run printed no count"
    exit 1
fi

crashed=""
step "sparselu: failing each of its $total large allocations in turn (timeout $LIMIT s each)"
for k in $(seq 1 "$total"); do
    s=$(date +%s)
    out=$(FAIL_AT=$k timeout $LIMIT "$T/slu" 0 30 2>&1); rc=$?
    ok=no
    [ $rc = 0 ] && echo "$out" | grep -q CLEAN && ok=yes
    echo "sparselu $k/$total: exit $rc, $(( $(date +%s) - s )) s, clean $ok: $(echo "$out" | head -1)"
    [ $ok = yes ] || crashed="$crashed $k(exit $rc)"
done
took
echo "sparselu: failed each of $total large allocations in turn; crashed at:${crashed:- none}"
[ -z "$crashed" ] || bad=1
exit $bad
