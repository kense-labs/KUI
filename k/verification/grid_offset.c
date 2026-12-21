#include <stdint.h>
typedef float k_f32;
typedef int64_t k_i64;
#include "generated.h"

extern float nondet_float(void);
extern uint8_t nondet_byte(void);
int main(void) {
    Align align = {nondet_byte()};
    _Bool before = nondet_byte() != 0, after = nondet_byte() != 0;
    _Bool rtl = nondet_byte() != 0;
    float spare = nondet_float();
    __CPROVER_assume(spare >= -1.e12f && spare <= 1.e12f);
    __CPROVER_assume(align.tag <= 5 && align.tag != 4);
    float result = grid_offset(spare, before + after, before, align, rtl);
    if (spare > 0 && (before || after)) {
        float expected = after ? (before ? spare * .5f : 0.f) : spare;
        __CPROVER_assert(result == expected, "physical auto margins");
    } else if (align.tag == 2) {
        __CPROVER_assert(result == spare * .5f, "center on overflow");
    } else {
        _Bool right = (align.tag == 3) != rtl;
        __CPROVER_assert(result == (right ? spare : 0.f), "logical edge alignment");
    }
}
