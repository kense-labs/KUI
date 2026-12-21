// Runtime operations used by the generated functions. All integer arithmetic
// and indexing stay checked in CBMC, including loop unwinding.
#include <stdint.h>
#include <string.h>
#include <assert.h>
typedef int64_t k_i64;
typedef float k_f32;
#define K_MEMZERO(p,n) memset(p,0,n)
#define k_add_i64(x,y,file,line) ((x)+(y))
#define k_sub_i64(x,y,file,line) ((x)-(y))
#define k_mod_i64(tmp,x,y,file,line) ((x)%(y))
static int64_t checked(int64_t i, int64_t len) {
    assert(i >= 0 && i < len);
    return i;
}
#define K_IDX(i,n,file,line) checked(i,n)
#include "generated.h"

extern _Bool nondet_choice(void);
extern int64_t nondet_any_id(void);
extern float nondet_coord(void);
extern unsigned nondet_length(void);
int main(void) {
    unsigned n = nondet_length();
    __CPROVER_assume(n <= 3);
    Target t[3];
    int64_t order[3];
    _Bool reverse = nondet_choice();
    Input e = {nondet_coord(),nondet_coord(),nondet_choice(),nondet_choice(),nondet_choice(),nondet_choice(),nondet_choice(),nondet_choice()};
    State s = {nondet_any_id(),nondet_any_id(),nondet_any_id(),nondet_choice()};
    int64_t before = s.capture_g;
    int64_t hit = 0;
    for (int i=0;i<n;i++) {
        t[i] = (Target){i+1,{10*i,0,15,20},nondet_choice(),nondet_choice()};
        t[i].tab_stop_g = nondet_choice();
        int slot = reverse ? n-1-i : i;
        order[slot] = i;
        t[i].tab_rank_g = slot;
        // Decorations may share a prior enabled control. Raw targets keep
        // zero ownership, and disabled controls cannot receive activation.
        if (t[i].enabled_g && nondet_choice()) {
            unsigned owner = nondet_length();
            __CPROVER_assume(owner <= i);
            if (t[owner].enabled_g) {
                t[i].control_g = owner+1;
                if (t[owner].focusable_g) t[i].focus_owner_g = owner+1;
            }
        }
        if (e.x_g >= 10*i && e.x_g < 10*i+15 && e.y_g >= 0 && e.y_g < 20)
            hit = t[i].enabled_g ? i+1 : 0;
    }
    int64_t shared = 0;
    if (hit && before>0 && before<=n && t[before-1].enabled_g &&
        t[before-1].control_g == t[hit-1].control_g)
        shared = t[hit-1].control_g;
    int64_t action = dispatch(&s,t,n,e,order,nondet_choice() ? n : 0);
    if (e.cancel_g) {
        __CPROVER_assert(!s.focus_g && !s.capture_g && !s.hover_g && !action,"cancel clears state");
        return 0;
    }
    __CPROVER_assert(s.hover_g == hit,"top layer owns hover");
    __CPROVER_assert(!s.focus_g || (s.focus_g>0 && s.focus_g<=n && t[s.focus_g-1].focusable_g),"focus is valid");
    __CPROVER_assert(!s.capture_g || (s.capture_g>0 && s.capture_g<=n && t[s.capture_g-1].enabled_g),"capture is valid");
    if (e.up_g) __CPROVER_assert(!s.capture_g,"release ends capture");
    if (action) {
        __CPROVER_assert(action>0 && action<=n && t[action-1].enabled_g,"only enabled targets activate");
        __CPROVER_assert((e.up_g && action==hit && (e.down_g || before==hit)) ||
                         (e.up_g && !e.down_g && shared && action==shared) ||
                         (e.activate_g && action==s.focus_g),"activation has a cause");
    }
    if (e.up_g && !e.down_g && shared && before!=hit)
        __CPROVER_assert(action==shared,"release within a control activates its owner");
    if (e.up_g && hit && (e.down_g || before==hit))
        __CPROVER_assert(action==hit,"valid release activates");
}
