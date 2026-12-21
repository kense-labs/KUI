#include <stdint.h>
typedef float k_f32;
typedef int64_t k_i64;
#define k_add_i64(a,b,file,line) ((a)+(b))
#define k_sub_i64(a,b,file,line) ((a)-(b))
#define k_shr_i64(x,b) ((x)>>(b))
#define k_mul_i64(x,y,file,line) ((x)*(y))
#include "generated.h"
extern int64_t nondet_index(void);
extern float nondet_width(void);
extern _Bool nondet_flag(void);
int main(void) {
    int64_t mask=nondet_index();
    __CPROVER_assume(mask>=0 && mask<=15);
    const int64_t expected_guide[16]={0,13,13,50,13,50,50,75,13,50,50,75,50,75,75,100};
    __CPROVER_assert(guide_percent(mask)==expected_guide[mask],"registry guide percentages");
    float width=nondet_width();
    _Bool enabled=nondet_flag(), available=nondet_flag();
    _Bool opened=nondet_flag(), collapsed=nondet_flag();
    __CPROVER_assume(width>=0 && width<=3.402823466e38f);
    _Bool left=inline_sidebar(width,collapsed);
    _Bool right=inline_panel(width,enabled,available,opened);
    __CPROVER_assert(left==!(width<680 || collapsed),"expanded sidebar breakpoint");
    __CPROVER_assert(right==!(width<860 || !available || !enabled || !opened),"bound panel breakpoint");
    int64_t count=nondet_index(), selected=nondet_index();
    _Bool backward=nondet_flag();
    __CPROVER_assume(count>=0 && selected>=0 && (count==0 ? selected==0 : selected<count));
    int64_t next=menu_step(selected,count,backward);
    int64_t expected=0;
    if(count>0) {
        expected=backward ? (selected==0 ? count-1 : selected-1)
                          : (selected==count-1 ? 0 : selected+1);
        __CPROVER_assert(menu_step(next,count,!backward)==selected,"selection reverses");
        int64_t after=after_close(selected,count-1);
        __CPROVER_assert(after==(count==1 ? 0 : selected==count-1 ? count-2 : selected),
                         "active tab after close");
    }
    __CPROVER_assert(next==expected,"cyclic menu step");
}
