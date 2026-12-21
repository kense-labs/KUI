#include <stdint.h>
typedef int64_t k_i64;
typedef uint32_t k_u32;
#include "generated.h"

extern int64_t nondet_count(void);
extern uint8_t nondet_status(void);
extern _Bool nondet_flag(void);
int main(void) {
    uint32_t c = (uint32_t)nondet_count();
    _Bool space = 0;
    switch(c) {
        case 9: case 10: case 11: case 12: case 13: case 32:
        case 133: case 160: case 5760:
        case 8192: case 8193: case 8194: case 8195: case 8196: case 8197:
        case 8198: case 8199: case 8200: case 8201: case 8202:
        case 8232: case 8233: case 8239: case 8287: case 12288:
            space = 1;
    }
    __CPROVER_assert(task_whitespace(c)==space,"Unicode whitespace membership");
    Task task = {0};
    task.status_g.tag = nondet_status();
    task.pending_g = nondet_count();
    task.has_done_label_g = nondet_flag();
    __CPROVER_assume(task.status_g.tag <= 4 && task.pending_g >= 0);
    const _Bool done = task.status_g.tag >= 3 || task.has_done_label_g;
    const int group = done ? 3 : task.pending_g ? 1 : task.status_g.tag == 1 ? 0 : 2;
    __CPROVER_assert(task_done(task) == done, "terminal status or completion label");
    __CPROVER_assert(task_needs(task) == (done ? 0 : task.pending_g), "active questions only");
    __CPROVER_assert(status_group(task) == group, "waiting takes priority over queued");
}
