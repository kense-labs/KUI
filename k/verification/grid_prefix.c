#include <stdint.h>
typedef int64_t k_i64;
typedef void k_loc;
#define K_UNREACHABLE(file,line) __CPROVER_assert(0,"unreachable path")
#define k_sub_i64(a,b,file,line) ((a)-(b))
#define k_add_i64(a,b,file,line) ((a)+(b))
#define k_neg_i64(a,file,line) (-(a))
#include "generated.h"

extern int64_t nondet_line(void);
int main(void) {
    int64_t tracks=nondet_line(), first=nondet_line(), line=nondet_line();
    __CPROVER_assume(tracks>=0 && tracks<=65536);
    __CPROVER_assume(first>=-1000000 && first<=0);
    __CPROVER_assume(line>=first && line<=1000000 && line!=0);
    int64_t before=leading_tracks(first,tracks);
    int64_t index=grid_start(line,tracks,before);
    __CPROVER_assert(before>=0 && before<=1000000 && index>=0,
                     "negative lines fit in expanded grid");
    __CPROVER_assert(!before || (first<0 && grid_start(first,tracks,before)==0),
                     "minimal leading tracks");
    __CPROVER_assert(line<0 ? before+tracks-index==-line-1 : index-before==line-1,
                     "line counts from the correct explicit edge");
}
