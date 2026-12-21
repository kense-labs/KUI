#include <stdint.h>
typedef int64_t k_i64;
#define k_add_i64(a,b,file,line) ((a)+(b))
#define k_mod_i64(tmp,a,b,file,line) ((a)%(b))
#include "generated.h"
extern uint8_t nondet_byte(void);
extern _Bool nondet_odd(void);
int main(void) {
    int64_t parent = nondet_byte(), kind = nondet_byte();
    _Bool odd = nondet_odd();
    __CPROVER_assume(parent <= 125);
    __CPROVER_assume(kind == 0 || kind == 1 || kind == 3 || kind == 4);
    int64_t next = embedding_level(parent, odd);
    __CPROVER_assert(next > parent && next <= parent+2 && (next&1) == odd,
                     "least greater embedding level of requested parity");
    __CPROVER_assert((next > 125) == (parent == 125 || (parent == 124 && !odd)),
                     "embedding overflow threshold");
    int64_t level = implicit_level(parent, kind);
    __CPROVER_assert(level >= parent && level <= 126 && (level&1) == (kind == 1),
                     "resolved parity and maximum");
    if (kind >= 3) {
        __CPROVER_assert(level == (parent/2+1)*2, "numbers use next even level");
    } else {
        __CPROVER_assert(level <= parent+1, "strong direction changes by at most one");
    }
}
