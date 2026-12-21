#include <stdint.h>
typedef int64_t k_i64;
#define k_sub_i64(a,b,file,line) ((a)-(b))
#define k_add_i64(a,b,file,line) ((a)+(b))
#define k_mod_i64(tmp,x,y,file,line) ((x)%(y))
#include "generated.h"

extern int64_t nondet_wheel(void);
extern _Bool nondet_direction(void);
int main(void) {
    int64_t previous=nondet_wheel(), digit=nondet_wheel();
    _Bool up=nondet_direction();
    __CPROVER_assume(previous>=-10000 && previous<=10000 && digit>=0 && digit<=9);
    int64_t next=wheel_target(previous,digit,up);
    int64_t step=up ? next-previous : previous-next;
    __CPROVER_assert(step>=0 && step<=9,"wheel follows direction within one turn");
    __CPROVER_assert((next%10+10)%10==digit,"wheel reaches requested digit");
}
