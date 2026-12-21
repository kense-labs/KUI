---- MODULE Lifecycle ----
EXTENDS Naturals, FiniteSets
CONSTANTS Slots, MaxGeneration

VARIABLES live, gen, timers, work, ready
vars == <<live, gen, timers, work, ready>>
Handles == Slots \X (1..MaxGeneration)
Current == { <<s, gen[s]>> : s \in live }

Init == /\ live = {} /\ gen = [s \in Slots |-> 0]
        /\ timers = {} /\ work = {} /\ ready = {}

Open(s) ==
    /\ s \notin live /\ gen[s] < MaxGeneration
    /\ gen' = [gen EXCEPT ![s] = @ + 1]
    /\ live' = live \cup {s}
    /\ ready' = ready \cup {<<s,gen[s]+1>>}
    /\ UNCHANGED <<timers,work>>

Close(h) ==
    /\ live' = live \ {h[1]}
    /\ timers' = timers \ {h}
    /\ ready' = ready \ {h}
    /\ UNCHANGED <<gen,work>>

\* Timer multiplicity is immaterial for checking owner identity.
Schedule(h) ==
    /\ timers' = timers \cup {h}
    /\ UNCHANGED <<live,gen,work,ready>>

Fire(h) ==
    /\ timers' = timers \ {h}
    /\ ready' = ready \cup {h}
    /\ UNCHANGED <<live,gen,work>>

Spawn(h) ==
    /\ work' = work \cup {h}
    /\ UNCHANGED <<live,gen,timers,ready>>

\* A task can finish after its window has closed and the slot is reused.
Complete(h) ==
    /\ work' = work \ {h}
    /\ ready' = IF h \in Current THEN ready \cup {h} ELSE ready
    /\ UNCHANGED <<live,gen,timers>>

Paint(h) ==
    /\ ready' = ready \ {h}
    /\ UNCHANGED <<live,gen,timers,work>>

Next == \/ \E s \in Slots : Open(s)
        \/ \E h \in Current : Close(h) \/ Schedule(h) \/ Spawn(h)
        \/ \E h \in timers : Fire(h)
        \/ \E h \in work : Complete(h)
        \/ \E h \in ready : Paint(h)
        \/ UNCHANGED vars

ValidHandles == Current \subseteq Handles /\ work \subseteq Handles
NoOrphanTimers == timers \subseteq Current
NoStaleFrames == ready \subseteq Current
====
