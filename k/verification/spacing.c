#include <stdint.h>
typedef float k_f32;
typedef int64_t k_i64;
#define K_UNREACHABLE(file,line) __CPROVER_assert(0,"valid alignment")
#define k_sub_i64(a,b,file,line) ((a)-(b))
#define k_add_i64(a,b,file,line) ((a)+(b))
#include "generated.h"

extern uint8_t nondet_byte(void);
int main(void) {
    Justify alignment = {nondet_byte()};
    int n = nondet_byte();
    int units = nondet_byte();
    __CPROVER_assume(alignment.tag <= 6 && n <= 3 && units <= 8);
    // With at most three tracks a multiple of 24 makes all shares exact.
    float extra = (units - 4) * 24;
    float gap;
    _Bool reverse = nondet_byte() != 0;
    float start = spacing(alignment, extra, n, reverse, &gap);
    if (n && extra < 0 && alignment.tag >= 3) {
        __CPROVER_assert(start == (reverse ? extra : 0) && gap == 0, "physical start on overflow");
    } else if (n == 0 || alignment.tag == 0 || alignment.tag == 6) {
        __CPROVER_assert(start == 0 && gap == 0, "start and empty tracks");
    } else if (alignment.tag == 1) {
        __CPROVER_assert(start * 2 == extra && gap == 0, "centered tracks");
    } else if (alignment.tag == 2) {
        __CPROVER_assert(start == extra && gap == 0, "end aligned tracks");
    } else if (alignment.tag == 3) {
        __CPROVER_assert(start == 0 && (n == 1 ? gap == 0 : gap * (n - 1) == extra), "inner gaps only");
    } else if (alignment.tag == 4) {
        __CPROVER_assert(start * 2 == gap && gap * n == extra, "half width margins");
    } else {
        __CPROVER_assert(start == gap && gap * (n + 1) == extra, "even margins");
    }
    if (n) {
        // Reconstruct the final cursor of the iterative layout pass using
        // three different item widths, including under negative free space.
        float occupied = n == 1 ? 50 : n == 2 ? 130 : 240;
        float cursor = start;
        for (int i = 0; i < n; ++i) {
            if (i) cursor += gap;
            cursor += 50 + 30 * i;
        }
        float expected = reverse ? occupied + extra - cursor : start;
        __CPROVER_assert(visual_lead(extra, start, gap, n, reverse) == expected, "first visual offset");
    }
}
