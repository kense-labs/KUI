#include <stdint.h>
typedef int64_t k_i64;
#define k_sub_i64(a,b,file,line) ((a)-(b))
#include "generated.h"

extern int64_t nondet_time(void);
extern _Bool nondet_flag(void);
int main(void) {
    int64_t now=nondet_time(), deadline=nondet_time(), pending=nondet_time();
    _Bool scheduled=nondet_flag();
    __CPROVER_assume(pending>=0);
    int64_t delay=sleep_delay(now,deadline,scheduled,pending);
    __CPROVER_assert(delay>=-1 && delay<=INT32_MAX,"fits SDL timeout");
    __CPROVER_assert((delay==-1)==(now>=0 && !scheduled && !pending),"sleep only when idle");
    __CPROVER_assert(!pending || (delay>=0 && delay<=1000),"worker fallback");
    if (now<0 || (scheduled && deadline<=now)) {
        __CPROVER_assert(delay==0,"due work never waits");
    } else if (scheduled) {
        int64_t cap=pending ? 1000 : INT32_MAX;
        int64_t remaining=deadline-now;
        __CPROVER_assert(delay==(remaining<cap?remaining:cap),"earliest wake deadline");
    } else if (pending) {
        __CPROVER_assert(delay==1000,"idle worker deadline");
    }
}
