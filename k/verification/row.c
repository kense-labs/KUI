#include <stdint.h>
#include <assert.h>
typedef int64_t k_i64;
#define k_add_i64(a,b,file,line) ((a)+(b))
#define k_sub_i64(a,b,file,line) ((a)-(b))
#define k_div_i64(a,b,file,line) ((a)/(b))
static int64_t checked(int64_t i,int64_t n) {
    assert(i>=0 && i<n);
    return i;
}
#define K_IDX(i,n,file,line) checked(i,n)
#include "generated.h"
extern uint8_t nondet_size(void);
extern _Bool nondet_flag(void);
extern uint16_t nondet_offset(void);
int main(void) {
    TextLine lines[6]={0};
    unsigned count=nondet_size();
    __CPROVER_assume(count<=6);
    int64_t start=0, index=nondet_offset();
    _Bool upstream=nondet_flag();
    int expected=-1;
    for (int i=0;i<count;i++) {
        int64_t end=start+nondet_size();
        lines[i].start_g=start;
        lines[i].end_g=end;
        // A soft break shares an index. Hard breaks consume a grapheme,
        // including the terminator of an empty line.
        if (start<=index && index<=end && (expected<0 || !upstream)) expected=i;
        start=end+((end==start || nondet_flag())?1:0);
    }
    __CPROVER_assume(!count || expected>=0);
    __CPROVER_assert(caret_row(lines,count,index,upstream)==expected,
                     "caret follows hard and soft breaks");
}
