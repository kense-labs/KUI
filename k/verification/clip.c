#include <stdint.h>
typedef uint32_t k_u32;
#include "generated.h"
extern uint32_t nondet_mask(void);
int main(void) {
    uint32_t parent=nondet_mask(),shape=nondet_mask(),other=nondet_mask();
    uint32_t bits=clip_samples(parent,shape);
    uint32_t sample=nondet_mask();
    __CPROVER_assume(sample<32);
    __CPROVER_assert(((bits>>sample)&1)==(((parent>>sample)&1)&&((shape>>sample)&1)),
                     "clip retains exactly common samples");
    __CPROVER_assert(clip_samples(parent,bits)==bits,"repeated clips preserve coverage");
    __CPROVER_assert(clip_samples(parent,shape|other)==(bits|clip_samples(parent,other)),
                     "clipping distributes over sibling union");
}
