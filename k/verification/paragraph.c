#include <stdint.h>
typedef int64_t k_i64;
typedef float k_f32;
#define k_add_i64(a,b,file,line) ((a)+(b))
#include "generated.h"

extern uint32_t nondet_position(void);
extern _Bool nondet_flag(void);
extern float nondet_float(void);
int main(void) {
    int64_t start = nondet_position(), end = nondet_position();
    int64_t fit = nondet_position(), legal = nondet_position();
    __CPROVER_assume(start + 1 < end && start <= legal && legal <= fit && fit < end);
    int64_t cut = shorter_end(start, end, fit, legal);
    __CPROVER_assert(start < cut && cut < end, "strictly shorten overflowing row");
    if (legal > start)
        __CPROVER_assert(cut == legal, "prefer last legal break");
    else if (fit > start)
        __CPROVER_assert(cut == fit, "fit maximal emergency prefix");
    else
        __CPROVER_assert(cut == start + 1, "keep one grapheme");
    RowCursor c = {nondet_position(), nondet_position(), nondet_position(), nondet_float()};
    ClusterMetric m = {nondet_float(), nondet_flag(), nondet_flag()};
    float wrap = nondet_float();
    __CPROVER_assume(c.start_g <= c.split_g && c.split_g <= c.index_g);
    __CPROVER_assume(c.x_g >= 0 && c.x_g <= 1.e12f);
    __CPROVER_assume(m.width_g >= 0 && m.width_g <= 1.e12f);
    __CPROVER_assume(wrap >= -1 && wrap <= 1.e12f);
    RowCursor old = c;
    int64_t result = advance_row(&c,m,wrap);
    __CPROVER_assert(c.start_g > old.start_g ||
        (c.start_g == old.start_g && c.index_g > old.index_g), "lexicographic progress");
    __CPROVER_assert(c.start_g <= c.split_g && c.split_g <= c.index_g &&
        c.index_g <= old.index_g + 1, "ordered cursor");
    if (m.hard_g) {
        __CPROVER_assert(result == old.index_g && c.start_g == result + 1 && c.x_g == 0,
                         "consume line terminator");
    } else if (wrap >= 0 && old.index_g > old.start_g && old.x_g + m.width_g > wrap) {
        int64_t split = old.split_g > old.start_g ? old.split_g : old.index_g;
        __CPROVER_assert(result == split && c.index_g == result && c.start_g == result &&
                         c.x_g == 0, "replay after separator");
    } else {
        __CPROVER_assert(result == -1 && c.start_g == old.start_g && c.index_g == old.index_g + 1 &&
            c.x_g == old.x_g + m.width_g &&
            c.split_g == (m.soft_g ? c.index_g : old.split_g), "retain break opportunity");
    }
}
