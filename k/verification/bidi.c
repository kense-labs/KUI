#include <assert.h>
#include <stdint.h>
#include <string.h>
typedef int64_t k_i64;
#define K_MEMZERO(p,n) memset(p,0,n)
#define k_add_i64(a,b,file,line) ((a)+(b))
#define k_sub_i64(a,b,file,line) ((a)-(b))
#include "generated.h"
extern uint32_t nondet_depth(void);
extern uint8_t nondet_class(void);
int main(void) {
    BaseDirection s = {nondet_depth(),nondet_class()};
    uint8_t cls = nondet_class();
    __CPROVER_assume(s.strong_g <= 2 && cls <= 5);
    BaseDirection old = s;
    accept_class(&s,cls);
    if (cls == 5) {
        __CPROVER_assert(s.depth_g == 0 && s.strong_g == 0, "reset at paragraph separator");
    } else if (old.strong_g) {
        __CPROVER_assert(s.strong_g == old.strong_g, "retain first strong direction");
    } else {
        int64_t depth = old.depth_g + (cls == 3) - (cls == 4 && old.depth_g > 0);
        __CPROVER_assert(s.depth_g == depth, "balanced isolate depth");
        __CPROVER_assert(s.strong_g == ((cls==1 || cls==2) && old.depth_g==0 ? cls : 0),
                         "ignore isolated strong characters");
    }
}
