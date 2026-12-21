#include <stdint.h>
#include <assert.h>
typedef int64_t k_i64;
typedef uint32_t k_u32;
#define k_mul_i64(a,b,file,line) ((a)*(b))
#define k_sub_u32(a,b) ((uint32_t)((a)-(b)))
#define K_UNREACHABLE(file,line) assert(0)
static uint32_t k_shl_u32(uint32_t bits, int64_t amount) {
    assert(amount >= 0 && amount < 32);
    return bits << amount;
}
#include "generated.h"

extern unsigned nondet_uint(void);
int main(void) {
    unsigned left = nondet_uint(), right = nondet_uint(), row = nondet_uint();
    __CPROVER_assume(left <= right && right <= 4 && row < 4);
    uint32_t bits = sample_span(left, right, row);
    unsigned sample = nondet_uint();
    __CPROVER_assume(sample < 32);
    __CPROVER_assert(((bits >> sample) & 1) ==
        (sample/4 == row && left <= sample%4 && sample%4 < right),
        "exact sample interval");
}
