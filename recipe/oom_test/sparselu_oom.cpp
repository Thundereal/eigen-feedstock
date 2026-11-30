// An Eigen SparseLU factorization that runs out of memory part way.
// FAIL_AT=k makes the k-th malloc of at least 64 kB during the factorization
// fail (the deterministic way; run_oom_tests.sh walks k over all of them).
// Without FAIL_AT, argv[1] is an address-space margin in kB above what the
// process uses when the factorization starts. argv[2] is the 3D grid's side.
// Stock Eigen 5.0.1 corrupts the heap at expand()'s growth steps (a failed
// resize keeps a freed block and its old size; expand() takes the size for
// success and copies into the block): the process crashes there or at a later
// free. With DenseStorage patched: the factorization recovers (expand()
// retries smaller, as written; the same residual as an unfailed run), or
// reports failure (info() != Success), or throws bad_alloc -- and the program
// frees everything and ends cleanly.
#include <Eigen/Sparse>
#include <Eigen/SparseLU>
#include <cstdio>
#include <cstdlib>
#include <csignal>
#include <execinfo.h>
#include <new>
#include <sys/resource.h>
#include <unistd.h>

// The allocation hook, the deterministic way to fail one allocation: the
// FAIL_AT-th malloc of at least 64 kB while armed returns null (Eigen's
// aligned_malloc then throws std::bad_alloc). glibc's own allocator does the
// rest (__libc_malloc), and free() is glibc's untouched.
extern "C" void* __libc_malloc(size_t);
static long failAt = 0;
static long bigCount = 0;
static bool armed = false;
extern "C" void* malloc(size_t n)
{
    if (armed && n >= (64u << 10) && ++bigCount == failAt) {
        return nullptr;
    }
    return __libc_malloc(n);
}
#include <vector>

// Ended by timeout's SIGTERM: say how far the factorization got and where it
// was, so a run that sits past its limit on a CI runner names the place (a
// hang dell's box could not reproduce, 2026-11-30). Only async-signal-safe
// calls; the frames print as slu(+0xOFFSET), and addr2line -f -C -i -e slu
// names them. Installed as main's first act, which also undoes a SIGTERM
// ignore inherited from the job's process chain.
static void onTerm(int)
{
    char msg[128];
    const int len = std::snprintf(msg, sizeof msg,
                                  "TERM: armed %d, large allocations so far %ld; stack:\n",
                                  armed ? 1 : 0, bigCount);
    if (len > 0) {
        (void)!write(2, msg, static_cast<size_t>(len));
    }
    void* frames[64];
    backtrace_symbols_fd(frames, backtrace(frames, 64), 2);
    _exit(124);
}

static long vmSize()
{
    long kb = 0;
    if (FILE* f = std::fopen("/proc/self/status", "r")) {
        char line[256];
        while (std::fgets(line, sizeof line, f)) {
            if (std::sscanf(line, "VmSize: %ld", &kb) == 1) {
                break;
            }
        }
        std::fclose(f);
    }
    return kb * 1024;
}

int main(int argc, char** argv)
{
    std::signal(SIGTERM, onTerm);
    // The runner's caches as Eigen reads them (CPUID): GEMM's blocking, where
    // the factorization spends its time, comes from them.
    std::fprintf(stderr, "caches: l1 %ld, l2 %ld, l3 %ld\n",
                 static_cast<long>(Eigen::l1CacheSize()), static_cast<long>(Eigen::l2CacheSize()),
                 static_cast<long>(Eigen::l3CacheSize()));
    const long margin = (argc > 1 ? std::atol(argv[1]) : 8192) << 10;  // in kB
    const int n = argc > 2 ? std::atoi(argv[2]) : 40;  // a 3D grid of n^3 unknowns: its
    // fill-in outgrows SparseLU's first estimate, so its arrays expand()
    const int N = n * n * n;
    std::vector<Eigen::Triplet<double>> t;
    for (int i = 0; i < n; ++i) {
        for (int j = 0; j < n; ++j) {
            for (int l = 0; l < n; ++l) {
                const int k = (i * n + j) * n + l;
                t.emplace_back(k, k, 6.0);
                if (i > 0) t.emplace_back(k, k - n * n, -1.0);
                if (i + 1 < n) t.emplace_back(k, k + n * n, -1.0);
                if (j > 0) t.emplace_back(k, k - n, -1.0);
                if (j + 1 < n) t.emplace_back(k, k + n, -1.0);
                if (l > 0) t.emplace_back(k, k - 1, -1.0);
                if (l + 1 < n) t.emplace_back(k, k + 1, -1.0);
            }
        }
    }
    Eigen::SparseMatrix<double> A(N, N);
    A.setFromTriplets(t.begin(), t.end());
    A.makeCompressed();
    const char* outcome = "?";
    {
        Eigen::SparseLU<Eigen::SparseMatrix<double>, Eigen::COLAMDOrdering<int>> lu;
        lu.analyzePattern(A);
        struct rlimit lim;
        getrlimit(RLIMIT_AS, &lim);
        const rlim_t hard = lim.rlim_max;
        if (const char* k = std::getenv("FAIL_AT")) {
            failAt = std::atol(k);  // the hook, instead of a limit
        }
        else {
            lim.rlim_cur = static_cast<rlim_t>(vmSize() + margin);
            setrlimit(RLIMIT_AS, &lim);
        }
        armed = true;
        try {
            lu.factorize(A);
            outcome = lu.info() == Eigen::Success ? "factorized" : "failed (info)";
            if (lu.info() == Eigen::Success) {
                armed = false;
                const Eigen::VectorXd b = Eigen::VectorXd::Ones(A.rows());
                const Eigen::VectorXd x = lu.solve(b);
                std::printf("residual %.3e; ", (A * x - b).norm() / b.norm());
            }
        }
        catch (const std::bad_alloc&) {
            outcome = "bad_alloc";
        }
        armed = false;
        lim.rlim_cur = hard;
        setrlimit(RLIMIT_AS, &lim);
        if (failAt) {
            std::printf("failing large allocation %ld of %ld: ", failAt, bigCount);
        }
        std::printf("margin %ld kB, %d unknowns: %s\n", margin >> 10, N, outcome);
        std::fflush(stdout);
    }  // lu destroyed here
    // more allocation and freeing, where a damaged heap is noticed
    for (int r = 0; r < 50; ++r) {
        std::vector<double> scratch(1 << 16, 1.0);
        Eigen::VectorXd v = Eigen::VectorXd::Ones(4096);
        (void)scratch;
        (void)v;
    }
    std::printf("CLEAN\n");
    return 0;
}
