#include <stdint.h>
#include <assert.h>
typedef int64_t k_i64;
typedef uint32_t k_u32;
typedef struct { uint8_t *data; int64_t len; } sl_u8;
#define k_shl_u32(x,y) ((x) << (y))
#define k_add_i64(x,y,file,line) ((x)+(y))
#define K_UNREACHABLE(file,line) assert(0)
static int64_t checked(int64_t i,int64_t n) {
    assert(i>=0 && i<n);
    return i;
}
#define K_IDX(i,n,file,line) checked(i,n)
#include "generated.h"
extern uint8_t nondet_byte(void);

int main(void) {
    uint8_t s[4] = {nondet_byte(),nondet_byte(),nondet_byte(),nondet_byte()};
    int64_t n = nondet_byte(), start = nondet_byte(), advance = 0;
    __CPROVER_assume(start < n && n <= 4);
    uint32_t scalar = decode(s,n,start,&advance);
    __CPROVER_assert(advance >= 1 && advance <= n-start, "bounded progress");
    __CPROVER_assert(scalar <= 0x10ffff && (scalar < 0xd800 || scalar > 0xdfff), "valid scalar");

    // Independently decode prefix bits, then reject non-shortest encodings.
    uint8_t lead = s[start];
    int width = lead < 128 ? 1 : (lead & 224) == 192 ? 2 :
                (lead & 240) == 224 ? 3 : (lead & 248) == 240 ? 4 : 0;
    uint32_t expected = lead & (width==1 ? 127 : width==2 ? 31 : width==3 ? 15 : 7);
    _Bool valid = width && start+width <= n;
    for (int i=1; valid && i<width; i++) {
        uint8_t next = s[start+i];
        valid = (next & 192) == 128;
        expected = (expected << 6) | (next & 63);
    }
    uint32_t minimum = width==1 ? 0 : width==2 ? 128 : width==3 ? 2048 : 65536;
    valid = valid && expected >= minimum && expected <= 0x10ffff &&
            (expected < 0xd800 || expected > 0xdfff);
    __CPROVER_assert(valid ? (expected==scalar && advance==width) :
                      (scalar==0xfffd && advance==1), "decode and recovery");
}
