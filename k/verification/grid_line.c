#include <stdint.h>
typedef int64_t k_i64;
#define k_sub_i64(a,b,file,line) ((a)-(b))
#define k_add_i64(a,b,file,line) ((a)+(b))
#include "generated.h"

extern int64_t nondet_line(void);
extern _Bool nondet_side(void);
int main(void) {
    int64_t first=nondet_line(), last=nondet_line(), span=nondet_line();
    int64_t tracks=nondet_line(), count=nondet_line(), before=nondet_line();
    _Bool end=nondet_side();
    __CPROVER_assume(first>=-1000000 && first<=1000000);
    __CPROVER_assume(last>=-1000000 && last<=1000000);
    __CPROVER_assume(span>=1 && span<=1000000);
    __CPROVER_assume(before>=0 && before<=1000000);
    __CPROVER_assume(tracks>=0 && tracks<=65536 && count>=tracks+before);
    // Reference works in one-based grid line numbers. Auto stays
    // distinct from negative numbers until the final range check.
    int64_t a=first<0?tracks+2+first:first;
    int64_t b=last<0?tracks+2+last:last;
    int64_t expected=end?(last?b:0):(first?a:0);
    if (first && last) {
        expected=end?(a>b?a:b):(a<b?a:b);
        if (a==b && end) expected++;
    } else if (span!=1) {
        if (end && !last && first) expected=a+span;
        if (!end && !first && last) expected=b-span;
    }
    // Translate a definite edge into the expanded grid after ordering.
    if ((end?last:first) || (span!=1 && (first || last))) expected+=before;
    expected=(expected>0 && expected-1<=count)?expected-1:-1;
    int64_t line=absolute_grid_line(first,last,span,tracks,count,before,end);
    __CPROVER_assert(line==expected,"absolute edge matches one-based grid");
}
