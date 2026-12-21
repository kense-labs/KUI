#include <stdint.h>
typedef int64_t k_i64;
#include "generated.h"

extern int64_t nondet_coordinate(void);
extern _Bool nondet_choose(void);
static _Bool intersects(int64_t a, int64_t b, int64_t c, int64_t d) {
    return (a>c?a:c) < (b<d?b:d);
}
int main(void) {
    int64_t x=nondet_coordinate(), y=nondet_coordinate(), r=nondet_coordinate(), b=nondet_coordinate();
    int64_t left=nondet_coordinate(), top=nondet_coordinate(), right=nondet_coordinate(), bottom=nondet_coordinate();
    __CPROVER_assume(x>=0 && y>=0 && r>x && b>y);
    __CPROVER_assume(left>=0 && top>=0 && right>left && bottom>top);
    _Bool vertical=nondet_choose();
    int64_t jump=grid_jump(x,y,r,b,left,top,right,bottom,vertical);
    _Bool hit=intersects(x,r,left,right) && intersects(y,b,top,bottom);
    __CPROVER_assert((jump>0)==hit,"exact half-open collision");
    if (hit) {
        int64_t start=vertical?y:x, end=vertical?b:r;
        int64_t near=vertical?top:left, far=vertical?bottom:right;
        __CPROVER_assert(jump>start && jump>=far,"advance past occupied track");
        int64_t trial=nondet_coordinate();
        __CPROVER_assume(trial>=start && trial<jump);
        // Compare lengths instead of adding an offset to a possible INT64_MAX.
        __CPROVER_assert(trial<far && (trial>=near || end-start>near-trial),
                         "all skipped placements conflict");
    }
}
