------------------------------ MODULE Reflow ------------------------------
EXTENDS Naturals, FiniteSets
CONSTANT N, Hard
VARIABLES cuts, prior, boundary, done
vars == <<cuts, prior, boundary, done>>
Positions == 0..N
Init == /\ cuts \in SUBSET Positions
        /\ Hard \subseteq cuts
        /\ prior = cuts /\ boundary = 0 /\ done = FALSE

\* Adjacent cuts select the first overflowing row. Allow any new suffix
\* partition within its paragraph, irrespective of future glyph metrics.
Repack(a,b,c,h) ==
    /\ a \in cuts /\ b \in cuts /\ a < c /\ c < b
    /\ cuts \cap ((a+1)..(b-1)) = {}
    /\ h \in Hard /\ h >= b /\ Hard \cap (b..(h-1)) = {}
    /\ prior' = cuts /\ boundary' = c
    /\ \E suffix \in SUBSET ((c+1)..(h-1)) :
          cuts' = (cuts \cap (0..a)) \cup {c} \cup suffix \cup (cuts \cap (h..N))
    /\ done' = FALSE
Next == /\ ~done
        /\ \/ /\ done' = TRUE /\ UNCHANGED <<cuts, prior, boundary>>
           \/ \E a,b,c \in Positions, h \in Hard : Repack(a,b,c,h)
Spec == Init /\ [][Next]_vars /\ WF_vars(Next)
\* A strictly earlier first changed cut increases the finite bit-vector
\* of chosen positions in lexical order, even if later cuts disappear.
Progress == boundary = 0 \/ (boundary \in cuts /\ boundary \notin prior /\
             cuts \cap (0..(boundary-1)) = prior \cap (0..(boundary-1)))
Coverage == Hard \subseteq cuts /\ cuts \subseteq Positions
Stable == <>done
=============================================================================
