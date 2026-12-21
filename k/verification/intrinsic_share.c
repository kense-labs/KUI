#include <stdint.h>
typedef float k_f32;
typedef double k_f64;
typedef int64_t k_i64;
#define k_sub_i64(a,b,file,line) ((a)-(b))
#define K_IDX(i,n,file,line) checked_index(i,n)
static int64_t checked_index(int64_t i, int64_t n) {
    __CPROVER_assert(0 <= i && i < n, "within sorted ranges");
    return i;
}
#include "generated.h"

extern uint8_t nondet_byte(void);
int main(void) {
    unsigned n = nondet_byte(), units = nondet_byte();
    unsigned a = nondet_byte(), b = nondet_byte(), c = nondet_byte();
    __CPROVER_assume(n >= 1 && n <= 3);
    __CPROVER_assume(a >= 1 && a <= b && b <= c && c <= 6);
    unsigned total = a + (n >= 2 ? b : 0) + (n >= 3 ? c : 0);
    __CPROVER_assume(units > 0 && units < total);
    // Multiples of six keep every 1-, 2- and 3-way split exact.
    float ranges[] = {6*a, 6*b, 6*c};
    double free = 6*units;
    double share = intrinsic_share(ranges,n,free);
    __CPROVER_assert(share > 0 && share <= free, "positive capped share");
    double used = 0;
    for (unsigned i = 0; i < n; i++) used += share < ranges[i] ? share : ranges[i];
    __CPROVER_assert(used == free, "conserve shared space");
}
