---- MODULE Dispatch ----
EXTENDS Naturals, FiniteSets

CONSTANT Size
Ids == 1..Size
VARIABLES enabled, focusable, focus, capture, origin, action, cause
vars == <<enabled, focusable, focus, capture, origin, action, cause>>

Init == /\ enabled = Ids /\ focusable = Ids
        /\ focus = 0 /\ capture = 0 /\ origin = 0
        /\ action = 0 /\ cause = "none"

\* The observed hit already accounts for z-order and clipping.
Press(id) ==
    /\ capture' = IF id \in enabled THEN id ELSE 0
    /\ focus' = IF id \in focusable THEN id ELSE 0
    /\ origin' = id
    /\ action' = 0 /\ cause' = "press"
    /\ UNCHANGED <<enabled, focusable>>

Release(id) ==
    /\ action' = IF id = capture /\ id \in enabled THEN id ELSE 0
    /\ capture' = 0 /\ cause' = "release"
    /\ UNCHANGED <<enabled, focusable, focus, origin>>

Cancel ==
    /\ focus' = 0 /\ capture' = 0 /\ origin' = 0
    /\ action' = 0 /\ cause' = "cancel"
    /\ UNCHANGED <<enabled, focusable>>

Rebuild(e,f) ==
    /\ enabled' = e /\ focusable' = f
    /\ focus' = IF focus \in f THEN focus ELSE 0
    /\ capture' = IF capture \in e THEN capture ELSE 0
    /\ origin' = IF origin \in e THEN origin ELSE 0
    /\ action' = 0 /\ cause' = "rebuild"

\* Abstract away Tab ordering; any focusable destination is permitted.
Tab(id) ==
    /\ focus' = id /\ action' = 0 /\ cause' = "tab"
    /\ UNCHANGED <<enabled, focusable, capture, origin>>

Activate ==
    /\ action' = IF focus \in enabled THEN focus ELSE 0
    /\ cause' = "key"
    /\ UNCHANGED <<enabled, focusable, focus, capture, origin>>

Next == \/ \E id \in 0..Size : Press(id) \/ Release(id)
        \/ \E id \in focusable : Tab(id)
        \/ \E e,f \in SUBSET Ids : Rebuild(e,f)
        \/ Cancel \/ Activate

ValidFocus == focus = 0 \/ focus \in focusable
ValidCapture == capture = 0 \/ (capture \in enabled /\ capture = origin)
ValidAction == action = 0 \/
    (action \in enabled /\ ((cause = "release" /\ action = origin) \/
                            (cause = "key" /\ action = focus)))
Released == cause \in {"cancel","release"} => capture = 0
====
