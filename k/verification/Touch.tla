---------------------------- MODULE Touch -----------------------------
EXTENDS Naturals, FiniteSets
Fingers == 1..3
VARIABLES active, captured, pan, blocked, invalid
Init == /\ active = {} /\ captured = 0 /\ pan = FALSE
        /\ blocked = FALSE /\ invalid = FALSE
Begin(f) ==
    /\ f \notin active
    /\ active' = active \cup {f}
    /\ captured' = IF active = {} THEN f ELSE 0
    /\ pan' = (active # {})
    /\ blocked' = (active # {})
    /\ UNCHANGED invalid
MoveFar ==
    /\ active # {}
    /\ captured' = 0 /\ pan' = TRUE /\ blocked' = TRUE
    /\ UNCHANGED <<active, invalid>>
Release(f, cancel) ==
    /\ f \in active
    /\ active' = active \ {f}
    /\ LET fire == ~cancel /\ ~pan /\ captured = f
       IN invalid' = (invalid \/ (fire /\ (blocked \/ cancel \/ active # {f})))
    /\ captured' = 0 /\ pan' = (active' # {})
    /\ blocked' = (active' # {})
Blur == /\ active' = {} /\ pan' = FALSE /\ captured' = 0
        /\ blocked' = FALSE /\ UNCHANGED invalid
Next == MoveFar \/ Blur \/ (\E f \in Fingers : Begin(f) \/ Release(f, TRUE) \/ Release(f, FALSE))
SingleCapture == captured = 0 \/ (active = {captured} /\ ~blocked)
NoAccidentalTap == ~invalid
Idle == active # {} \/ (~pan /\ captured = 0)
==========================================================================
