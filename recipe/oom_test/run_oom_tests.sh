#!/bin/bash
# Eigen allocation-failure reproducers. Usage: run_oom_tests.sh <eigen include dir>
# Passes (exit 0) when every run ends cleanly: with the DenseStorage patch.
# Fails on stock Eigen 5.0.1: the dense case aborts "free(): double free
# detected", and the SparseLU case crashes at the expand() growth steps
# (14 of 50 single-allocation failures on a 30^3 grid, x86-64 glibc).
#
# Every step says what it is before it starts and how long it took, every
# run of a program is under `timeout -k`, the SparseLU walk is at most 60
# runs and the whole of it has a 10 min budget: a step that hangs, or a
# machine that makes the walk long, fails the test with a line naming where
# it was, not a job that is silent until the CI's own limit (6 h on
# GitHub; seen 2026-11-30, a full walk of 11016 runs).
set -u
INC=${1:?usage: run_oom_tests.sh <eigen include dir>}
CXX=${CXX:-c++}
# the toolchain's own flags too: on conda, LDFLAGS carries the rpath to the
# environment's libstdc++
FLAGS="${CXXFLAGS:-} ${LDFLAGS:-}"
LIMIT=${OOM_TEST_LIMIT:-120}  # seconds for one run of a program
BUDGET=${OOM_TEST_BUDGET:-600}  # seconds for all of it
MAXRUNS=60  # of the SparseLU walk, whatever its count
START=$(date +%s)
T=$(mktemp -d); trap 'rm -rf "$T"' EXIT
here=$(cd "$(dirname "$0")" && pwd)

step() { echo "oom_test: $*"; t0=$(date +%s); }
took() { echo "oom_test:   ... $(( $(date +%s) - t0 )) s"; }
left() { echo $(( BUDGET - ($(date +%s) - START) )); }
# The whole reproducer has a budget: past it, fail naming how far it got.
budget() {
    if [ "$(left)" -le 0 ]; then
        echo "oom_test: FAILED: the $BUDGET s budget is spent, at $*"
        exit 1
    fi
}
# One run of a program, capped: TERM at the limit (or at what is left of the
# budget, if less), KILL 10 s later. timeout alone sends TERM once and then
# waits for ever, so a child that ignores it (or inherited it ignored) is not
# capped at all.
run() {
    cap=$(left)
    [ "$cap" -gt "$LIMIT" ] && cap=$LIMIT
    [ "$cap" -lt 1 ] && cap=1
    timeout -k 10 "$cap" "$@"
}
# A run ended at its limit: the program's TERM handler printed "TERM: ..."
# and its stack as slu(+0xOFFSET) frames; name them.
frames() {
    echo "$1" | grep -q '^TERM:' || return 0
    a2l=${ADDR2LINE:-addr2line}
    offs=$(echo "$1" | grep -oE 'slu\(\+0x[0-9a-f]+\)' | grep -oE '0x[0-9a-f]+')
    if [ -n "$offs" ] && command -v "$a2l" >/dev/null; then
        "$a2l" -f -C -i -e "$2" $offs | sed 's/^/  frame: /'
    fi
}

# The runner, which is the one thing another box cannot imitate.
echo "oom_test: nproc $(nproc 2>/dev/null)"
echo "oom_test: $(grep -E '^(SigIgn|SigBlk)' /proc/self/status | tr '\n' ' ')(bit 15, 0x4000, is SIGTERM)"
for f in /sys/fs/cgroup/memory.max /sys/fs/cgroup/memory/memory.limit_in_bytes; do
    [ -r "$f" ] && echo "oom_test: $f = $(cat "$f")"
done
echo "oom_test: $(grep -E '^(MemTotal|MemAvailable)' /proc/meminfo | tr -s ' ' | tr '\n' ' ')"
echo "oom_test: ulimit -a:"
ulimit -a | sed 's/^/  /'

echo "oom_test: CXX=$CXX"
echo "oom_test: flags=$FLAGS"
step "compiling dense_resize.cpp"
$CXX $FLAGS -std=c++17 -O1 -g -I"$INC" "$here/dense_resize.cpp" -o "$T/dense" || exit 2
took
step "compiling sparselu_oom.cpp"
$CXX $FLAGS -std=c++17 -O1 -g -I"$INC" "$here/sparselu_oom.cpp" -o "$T/slu" || exit 2
took

bad=0
budget "the dense resize"
step "dense resize (timeout $LIMIT s, then KILL)"
out=$(run "$T/dense" 2>&1); rc=$?
echo "dense resize: exit $rc: $(echo "$out" | tr '\n' ' ')"
[ $rc = 0 ] && echo "$out" | grep -q CLEAN || bad=1
took

# How many large allocations an unfailed factorization makes: the runs below
# fail each of them in turn. A FAIL_AT past the count arms the hook, which
# then never fires.
budget "the allocation count"
step "sparselu: an unfailed factorization, counting its large allocations (timeout $LIMIT s, then KILL)"
out=$(FAIL_AT=1000000 run "$T/slu" 0 30 2>&1); rc=$?
echo "sparselu count: exit $rc: $(echo "$out" | tr '\n' ' ')"
frames "$out" "$T/slu"
took
if [ $rc != 0 ] || ! echo "$out" | grep -q CLEAN; then
    if [ $rc = 124 ] || [ $rc = 137 ]; then
        echo "sparselu count: did not finish in $LIMIT s"
        [ $rc = 137 ] && echo "sparselu count: KILLED 10 s after TERM: TERM did not end it"
        # slow, or never returns? The same unfailed factorization, 10^3
        # unknowns in place of 30^3: a second or less where it works at all.
        budget "the 10^3 count"
        step "sparselu: the same count on a 10^3 grid (timeout $LIMIT s, then KILL), to tell slow from stuck"
        out=$(FAIL_AT=1000000 run "$T/slu" 0 10 2>&1); rc=$?
        echo "sparselu count 10^3: exit $rc: $(echo "$out" | tr '\n' ' ')"
        frames "$out" "$T/slu"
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

# Which of them to fail, one run each. The count follows the machine: GEMM's
# blocking comes from the CPU's caches, and a workspace over Eigen's stack
# limit is a heap allocation the hook counts -- 50 on one x86-64 box, 11016
# on a GitHub runner (2026-11-30), where failing each in turn took hours.
# What is tested is "no double free wherever an allocation fails", which a
# spread says as well as a full walk: every k up to 30 (the first growth
# steps), then 30 more evenly spaced to the last.
if [ "$total" -le "$MAXRUNS" ]; then
    ks=$(seq 1 "$total")
else
    half=$(( MAXRUNS / 2 ))
    ks="$(seq 1 $half) $(for j in $(seq 1 $half); do
        echo $(( half + (j * (total - half) + half - 1) / half ))
    done)"
fi
nks=$(echo $ks | wc -w)

crashed=""
step "sparselu: failing $nks of its $total large allocations, one a run (timeout $LIMIT s each, then KILL; $(left) s of the budget left)"
echo "sparselu: the allocations failed: $(echo $ks)"
for k in $ks; do
    budget "sparselu allocation $k of $total"
    s=$(date +%s)
    out=$(FAIL_AT=$k run "$T/slu" 0 30 2>&1); rc=$?
    ok=no
    [ $rc = 0 ] && echo "$out" | grep -q CLEAN && ok=yes
    echo "sparselu $k/$total: exit $rc, $(( $(date +%s) - s )) s, clean $ok: $(echo "$out" | grep -v "^caches:" | head -1)"
    [ $rc = 124 ] && { echo "$out" | grep -v '^caches:'; frames "$out" "$T/slu"; }
    [ $rc = 137 ] && echo "sparselu $k/$total: KILLED 10 s after TERM: TERM did not end it"
    [ $ok = yes ] || crashed="$crashed $k(exit $rc)"
done
took
echo "sparselu: failed $nks of its $total large allocations, one a run; crashed at:${crashed:- none}"
[ -z "$crashed" ] || bad=1
exit $bad
