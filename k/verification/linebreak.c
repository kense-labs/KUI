#include <stdint.h>
#include <assert.h>
typedef int64_t k_i64;
typedef struct { k_i64 *data; int64_t len; } sl_i64;
#define k_add_i64(a,b,file,line) ((a)+(b))
#define k_sub_i64(a,b,file,line) ((a)-(b))
static int64_t checked(int64_t i, int64_t n) {
    assert(i >= 0 && i < n);
    return i;
}
#define K_IDX(i,n,file,line) checked(i,n)
#include "generated.h"
extern uint64_t nondet_word(void);
extern _Bool nondet_flag(void);
static _Bool hard(unsigned c) {
    return c == LB_BK || c == LB_CR || c == LB_LF || c == LB_NL;
}
int main(void) {
    // All high bits are unconstrained, including quote and ZWJ flags.
    int64_t u[7] = {nondet_word(), nondet_word(), nondet_word(), nondet_word(),
                    nondet_word(), nondet_word(), nondet_word()};
    unsigned a = u[3] & 63, b = u[4] & 63;
    unsigned s = a == LB_SP ? 1 + (nondet_word() & 1) : 3;
    _Bool odd = a == LB_RI && nondet_flag();
    _Bool split = line_allowed(u, 7, 4, s, nondet_flag(), odd);
    if (hard(a)) {
        __CPROVER_assert(split == !(a == LB_CR && b == LB_LF), "consume mandatory breaks and join CRLF");
    } else {
        if (hard(b) || b == LB_ZW || b == LB_SP)
            __CPROVER_assert(!split, "no break before separator");
        else if ((u[s] & 63) == LB_ZW)
            __CPROVER_assert(split, "zero width break through spaces");
        else if ((u[3] & 2048) || a == LB_WJ || b == LB_WJ || a == LB_GL)
            __CPROVER_assert(!split, "protect joiners and glue");
        if (odd && b == LB_RI)
            __CPROVER_assert(!split, "retain regional indicator pair");
    }
}
