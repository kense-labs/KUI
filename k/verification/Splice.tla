----------------------------- MODULE Splice -----------------------------
EXTENDS Integers, Sequences
\* Each pixel carries the old row identity and offset. Insertions have
\* negative identities. Sequences use one-based indexing, cuts are zero-based.
VARIABLES rows, top, cut, removed, added
Samples == UNION {[1..n -> {1,2}] : n \in 0..4}
RECURSIVE Pixels(_,_)
Pixels(s,i) == IF Len(s) = 0 THEN <<>>
    ELSE [k \in 1..Head(s) |-> <<i,k>>] \o Pixels(Tail(s),i+1)
Prefix(s,n) == Len(Pixels(SubSeq(s,1,n),1))
Before == Pixels(rows,1)
After == Pixels(SubSeq(rows,1,cut),1) \o Pixels(added,-2)
         \o Pixels(SubSeq(rows,cut+removed+1,Len(rows)),cut+removed+1)
Updated == SubSeq(rows,1,cut) \o added \o SubSeq(rows,cut+removed+1,Len(rows))
Init == /\ rows \in Samples
        /\ top \in 0..(Len(Before)-1)
        /\ cut \in 0..Len(rows)
        /\ removed \in 0..(Len(rows)-cut)
        /\ added \in {<<>>,<<1>>,<<2>>,<<1,2>>,<<2,1>>}
Next == UNCHANGED <<rows,top,cut,removed,added>>
Anchor == Before[top+1][1]-1
Target == IF Anchor >= cut+removed
          THEN Prefix(Updated,Anchor-removed+Len(added)) + top - Prefix(rows,Anchor)
          ELSE IF Anchor >= cut THEN Prefix(Updated,cut) ELSE top
Clamp(t) == IF Len(After) <= 2 THEN 0 ELSE IF t > Len(After)-2 THEN Len(After)-2 ELSE t
Matches == LET same == {i \in DOMAIN After : After[i] = Before[top+1]}
               expected == IF same = {} THEN Prefix(rows,cut) ELSE (CHOOSE i \in same : TRUE)-1
           IN /\ Target = expected /\ Clamp(Target) = Clamp(expected)
              /\ Clamp(Target) >= 0 /\ (Len(After) <= 2 \/ Clamp(Target)+2 <= Len(After))
==========================================================================
