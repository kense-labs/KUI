#include <stdint.h>
typedef double k_f64;
#include "generated.h"

extern double nondet_double(void);
int main(void) {
    double space = nondet_double(), weight = nondet_double();
    // Every nonnegative fractional sum up to one, for signed grid free space.
    __CPROVER_assume(space >= -1.e12 && space <= 1.e12);
    __CPROVER_assume(weight >= 0. && weight <= 1.);
    double unit = fr_unit(space, weight);
    __CPROVER_assert(unit == (space > 0. && weight > 0. ? space : 0.), "partial share");
    __CPROVER_assert(fr_unit(space, 2.) == (space > 0. ? space * .5 : 0.), "two full shares");
}
