#include <stdint.h>
#include <assert.h>
typedef int64_t k_i64;
#define k_add_i64(a,b,file,line) ((a)+(b))
#define k_sub_i64(a,b,file,line) ((a)-(b))
#define k_mul_i64(a,b,file,line) ((a)*(b))
static int64_t magnitude(int64_t x) { return x<0 ? -x : x; }
#define abs_g(a,loc) magnitude(a)
#include "generated.h"

extern uint8_t nondet_byte(void);
int main(void) {
    int a = nondet_byte(), b = nondet_byte(), c = nondet_byte();
    int estimate = a + b - c, best = a;
    if (magnitude(estimate-b) < magnitude(estimate-best)) best=b;
    if (magnitude(estimate-c) < magnitude(estimate-best)) best=c;
    __CPROVER_assert(paeth(a,b,c)==best, "Paeth nearest byte and tie order");
}
