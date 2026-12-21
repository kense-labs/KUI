#include <stdint.h>
#include <math.h>
typedef float k_f32;
typedef struct k_loc k_loc;
#define K_UNREACHABLE(file,line) __CPROVER_assert(0, "reachable extremum")
#define is_finite_g(x,location) isfinite(x)
#include "generated.h"

extern uint8_t nondet_byte(void);
int main(void) {
    float preferred = nondet_byte(), low = nondet_byte(), high = nondet_byte();
    float opposite = nondet_byte();
    _Bool width = nondet_byte() != 0;
    // Integer sizes and a ratio of two keep independent half-pixel checks exact.
    __CPROVER_assume(!high || low <= high);
    float plain = grid_limit(preferred, low, high, opposite, 0, width);
    float clamped = preferred < low ? low : high && preferred > high ? high : preferred;
    __CPROVER_assert(plain == clamped, "independent constraints");
    float actual = grid_limit(preferred, low, high, opposite, 2, width);
    if (high || !opposite) {
        __CPROVER_assert(actual == clamped, "explicit maximum wins");
    } else {
        float bound = width ? opposite + opposite : opposite * .5f;
        float expected = preferred > bound ? bound : preferred;
        __CPROVER_assert(actual == (expected < low ? low : expected), "transfer opposite maximum");
    }
}
