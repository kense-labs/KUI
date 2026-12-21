#include <stdint.h>
typedef uint64_t k_u64;
#include "generated.h"

extern uint64_t nondet_job(void);
extern uint8_t nondet_status(void);
int main(void) {
    uint64_t current=nondet_job(), incoming=nondet_job();
    Status state={nondet_status()};
    __CPROVER_assume(state.tag<=3);
    _Bool expected=current==incoming && state.tag<2;
    __CPROVER_assert(accepts(current,incoming,state)==expected,
                     "only active run accepts results");
}
