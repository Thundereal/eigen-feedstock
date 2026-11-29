// A dynamic Eigen vector whose resize fails its allocation, then destroyed.
// Stock Eigen 5.0.1: DenseStorage's resize freed the old block before the
// failed allocation and kept the stale pointer and size, so the destructor
// frees the block a second time (glibc: "free(): double free detected").
// Patched: the resize leaves the vector empty, the bad_alloc is caught, the
// destructor frees nothing, the program ends cleanly.
#include <Eigen/Dense>
#include <cstdio>
#include <new>
#include <sys/resource.h>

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

int main()
{
    bool caught = false;
    {
        Eigen::VectorXd v(1000);  // 8 kB: a heap block, not an mmap
        v.setOnes();
        struct rlimit lim;
        getrlimit(RLIMIT_AS, &lim);
        const rlim_t hard = lim.rlim_max;
        lim.rlim_cur = static_cast<rlim_t>(vmSize()) + (16 << 20);
        setrlimit(RLIMIT_AS, &lim);
        try {
            v.resize(Eigen::Index(1) << 31);  // 16 GB: fails
        }
        catch (const std::bad_alloc&) {
            caught = true;
        }
        lim.rlim_cur = hard;
        setrlimit(RLIMIT_AS, &lim);
        std::printf("bad_alloc caught: %d; the vector says size %ld, data %p\n", caught ? 1 : 0,
                    static_cast<long>(v.size()), static_cast<void*>(v.data()));
        std::fflush(stdout);
    }  // v destroyed here
    std::printf("CLEAN: the vector was destroyed without a double free\n");
    return caught ? 0 : 2;
}
