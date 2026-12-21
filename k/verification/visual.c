#include <stdint.h>
#include <string.h>
#include <assert.h>
typedef int64_t k_i64;
typedef float k_f32;
#define K_MEMZERO(p,n) memset(p,0,n)
#define k_add_i64(a,b,file,line) ((a)+(b))
#define k_sub_i64(a,b,file,line) ((a)-(b))
#define k_div_i64(a,b,file,line) ((a)/(b))
static int64_t checked(int64_t i,int64_t n) {
    assert(i>=0 && i<n);
    return i;
}
#define K_IDX(i,n,file,line) checked(i,n)
#define k_mod_i64(tmp,a,b,file,line) ((a)%(b))
#include "generated.h"

extern _Bool nondet_direction(void);
extern uint8_t nondet_byte(void);
extern int64_t nondet_index(void);
int main(void) {
    int64_t prev=nondet_index(), index=nondet_index();
    int64_t level=nondet_byte(), next=nondet_byte();
    __CPROVER_assume(prev>=0 && prev<INT64_MAX && index>=0 && index<INT64_MAX);
    __CPROVER_assume(level<=126 && next<=126);
    _Bool joined=joins_run(prev,index,level,next);
    __CPROVER_assert(!joined || level==next,"same embedding level for every joined pair");
    if (level==next && (level&1))
        __CPROVER_assert(joined==(index+1==prev),"RTL joins only decreasing adjacent indices");
    if (level==next && !(level&1))
        __CPROVER_assert(joined==(index==prev+1),"LTR joins only increasing adjacent indices");

    // Three arbitrary directional clusters, widths 8, 12 and 6.
    // The second and third clusters are separated by a two-pixel gap.
    VisualCell cells[]={{0,0,8,0},{0,8,20,0},{0,22,28,0}};
    for (unsigned i=0;i<3;i++) {
        cells[i].index_g=nondet_byte();
        __CPROVER_assume(cells[i].index_g<3);
        cells[i].rtl_g=nondet_direction();
    }
    int x=(int)nondet_byte()-32;
    Caret result=visual_hit(cells,3,(float)x);
    int glyph=x<8 ? 0 : x<22 ? 1 : 2;
    int middle=glyph==0 ? 4 : glyph==1 ? 14 : 25;
    _Bool trailing=cells[glyph].rtl_g ? x<middle : x>=middle;
    __CPROVER_assert(result.index_g==cells[glyph].index_g+trailing &&
                     result.upstream_g==trailing,"visual nearest logical boundary");
}
