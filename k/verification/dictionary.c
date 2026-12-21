#include <stdint.h>
#include <assert.h>
typedef int64_t k_i64;
typedef uint32_t k_u32;
#define k_add_i64(a,b,file,line) ((a)+(b))
#define k_div_i64(a,b,file,line) ((a)/(b))
#define k_mod_i64(t,a,b,file,line) ((a)%(b))
static int64_t checked(int64_t i, int64_t n) {
    assert(i >= 0 && i < n);
    return i;
}
#define K_IDX(i,n,file,line) checked(i,n)
#include "generated.h"
extern uint32_t nondet_cp(void);
int main(void) {
    uint32_t cp = nondet_cp();
    __CPROVER_assert(dictionary_letter(cp) == in_intervals(cp),
                     "dictionary lookup matches half-open intervals");
}
