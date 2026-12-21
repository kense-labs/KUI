#include <stdint.h>
typedef int64_t k_i64;
#define k_sub_i64(a,b,file,line) ((a)-(b))
#include "generated.h"

extern int64_t nondet_index(void);
int main(void) {
    int64_t width = nondet_index();
    __CPROVER_assume(width >= 0);
    int64_t list = list_width(width);
    __CPROVER_assert(list == (width < 620 ? 0 : width < 740 ? 268 : 320), "responsive columns");
    __CPROVER_assert(list == 0 || width - list >= 352, "reading pane has space");
    int64_t pos = nondet_index(), remaining = nondet_index();
    __CPROVER_assume(remaining >= 0 && remaining < INT64_MAX && pos >= 0 && pos <= remaining);
    int64_t active = after_close(pos, remaining);
    __CPROVER_assert(active == (remaining == 0 ? 0 : pos < remaining ? pos : remaining - 1),
                     "active inspector tab");
    int64_t next = inbox_next(pos, remaining);
    if (!remaining) {
        __CPROVER_assert(next == -1, "empty selection");
    } else {
        __CPROVER_assert(next >= 0 && next < remaining, "remaining selection in bounds");
        __CPROVER_assert(next == pos || (pos == remaining && next == pos - 1), "successor or last open item");
    }
}
