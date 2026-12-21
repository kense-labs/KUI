#include <stdint.h>
#define K_UNREACHABLE(file,line) __CPROVER_assert(0,"valid signal")
#include "generated.h"

extern _Bool nondet_flag(void);
extern uint8_t nondet_kind(void);
extern int64_t nondet_id(void);

int main(void) {
    Window w = {0};
    w.minimized_g=nondet_flag();
    w.occluded_g=nondet_flag();
    w.repaint_g=nondet_flag();
    w.input_g.capture_g=nondet_id();
    w.input_g.hover_g=nondet_id();
    w.input_g.focus_g=nondet_id();
    WindowChange signal = {nondet_kind()};
    __CPROVER_assume(signal.tag < 4);
    Window next = changed_visibility(w, signal);
    _Bool minimized = signal.tag < 2 ? signal.tag == 0 : w.minimized_g;
    _Bool occluded = signal.tag >= 2 ? signal.tag == 2 : w.occluded_g;
    __CPROVER_assert(next.minimized_g==minimized && next.occluded_g==occluded, "independent signals");
    __CPROVER_assert(drawable(next)==(!minimized && !occluded), "both flags cleared");
    __CPROVER_assert(next.repaint_g, "repaint retained");
    __CPROVER_assert(next.input_g.focus_g==w.input_g.focus_g, "logical focus preserved");
    if (minimized || occluded) {
        __CPROVER_assert(!next.input_g.capture_g && !next.input_g.hover_g, "pointer released");
    }
}
