----------------------------- MODULE Host -----------------------------
EXTENDS Naturals
\* One persistent runnable job and a timer that can be rearmed immediately.
\* Each Step consumes one unit of the host budget, even across frame boundaries.
VARIABLES job, timer, preferJob, jobWait, timerWait
Init == /\ job = FALSE /\ timer = "idle" /\ preferJob = FALSE
        /\ jobWait = 0 /\ timerWait = 0
Ready == timer = "due"
TakeTimer == Ready /\ (~job \/ ~preferJob)
Step == /\ job \/ Ready
        /\ preferJob' = TakeTimer
        /\ jobWait' = IF job /\ TakeTimer THEN jobWait+1 ELSE 0
        /\ timerWait' = IF Ready /\ ~TakeTimer THEN timerWait+1 ELSE 0
        /\ UNCHANGED <<job,timer>>
Toggle == /\ job' = ~job /\ jobWait' = 0
          /\ UNCHANGED <<timer,preferJob,timerWait>>
Change == /\ timer' \in {"idle","future","due"} \ {timer}
          /\ timerWait' = 0
          /\ UNCHANGED <<job,preferJob,jobWait>>
Next == Step \/ Toggle \/ Change
BoundedWait == jobWait <= 1 /\ timerWait <= 1
==========================================================================
