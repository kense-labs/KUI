------------------------------ MODULE Visibility ------------------------------
EXTENDS Naturals
CONSTANT Windows
VARIABLES minimized, occluded, pending, capture, drawn, owed
Vars == <<minimized, occluded, pending, capture, drawn, owed>>
Ready == Windows \ (minimized \cup occluded)
Init == /\ minimized = {} /\ occluded = {} /\ capture = {}
        /\ pending = Windows /\ drawn = {} /\ owed = Windows
\* Both host signals are independent, including restore while still occluded.
Signal(w,m,o) ==
    /\ minimized' = m /\ occluded' = o
    /\ pending' = pending \cup {w} /\ owed' = owed \cup {w}
    /\ capture' = capture \ (m \cup o) /\ drawn' = {}
Change(w) ==
    \/ Signal(w,minimized \cup {w},occluded)
    \/ Signal(w,minimized \ {w},occluded)
    \/ Signal(w,minimized,occluded \cup {w})
    \/ Signal(w,minimized,occluded \ {w})
Invalidate(w) ==
    /\ pending' = pending \cup {w} /\ owed' = owed \cup {w}
    /\ UNCHANGED <<minimized,occluded,capture,drawn>>
Press(w) ==
    /\ w \in Ready /\ capture' = capture \cup {w}
    /\ UNCHANGED <<minimized,occluded,pending,drawn,owed>>
Take(w) ==
    /\ drawn' = IF w \in Ready \cap pending THEN {w} ELSE {}
    /\ pending' = pending \ drawn'
    /\ owed' = owed \ drawn'
    /\ UNCHANGED <<minimized,occluded,capture>>
Next == \E w \in Windows : Change(w) \/ Invalidate(w) \/ Press(w) \/ Take(w)
Drawable == drawn \cap (minimized \cup occluded) = {}
NoCapture == capture \cap (minimized \cup occluded) = {}
Retained == pending = owed
=============================================================================
