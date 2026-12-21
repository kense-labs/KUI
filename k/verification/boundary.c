#include <stdint.h>
#include <assert.h>
typedef int64_t k_i64;
typedef struct { k_i64 *data; int64_t len; } sl_i64;
#define k_add_i64(x,y,file,line) ((x)+(y))
#define k_sub_i64(x,y,file,line) ((x)-(y))
#define k_div_i64(x,y,file,line) ((x)/(y))
static int64_t checked(int64_t index, int64_t len) {
    assert(index >= 0 && index < len);
    return index;
}
#define K_IDX(i,n,file,line) checked(i,n)
#include "generated.h"

extern int64_t nondet_offset(void);
extern unsigned nondet_len(void);
int main(void) {
    int64_t values[8] = {0};
    unsigned n = nondet_len();
    __CPROVER_assume(n <= 8);
    for (unsigned i = 1; i < n; ++i) {
        values[i] = nondet_offset();
        __CPROVER_assume(values[i-1] < values[i]);
    }
    int64_t key = nondet_offset();
    int64_t pos = boundary(values, n, key);
    if (n == 0) {
        assert(pos == 0);
        return 0;
    }
    assert(pos >= 0 && pos < n);
    __CPROVER_assert((pos == 0 || values[pos-1] < key)
                    && (pos == n-1 || values[pos] >= key), "first boundary or last");
}
