---- MODULE Attachment ----
EXTENDS Naturals, Sequences
CONSTANTS Windows, MaxRevision, Capacity
VARIABLES owner, revision, inbox, stale, previous
vars == <<owner, revision, inbox, stale, previous>>
Init == /\ owner = 0 /\ revision = 0 /\ inbox = <<>> /\ stale = FALSE /\ previous = 0
Attach(w) ==
    /\ revision < MaxRevision
    /\ owner' = w /\ revision' = revision+1
    /\ previous' = Len(inbox)
    /\ UNCHANGED <<inbox,stale>>
Post ==
    /\ owner # 0 /\ Len(inbox) < Capacity
    /\ inbox' = Append(inbox,<<owner,revision>>)
    /\ UNCHANGED <<owner,revision,stale,previous>>
Deliver ==
    /\ Len(inbox) > 0
    /\ LET msg == Head(inbox)
           accept == msg[1] = owner /\ msg[2] = revision
       IN stale' = (stale \/ (accept /\ previous > 0))
    /\ previous' = IF previous > 0 THEN previous - 1 ELSE 0
    /\ inbox' = Tail(inbox)
    /\ UNCHANGED <<owner,revision>>
Next == \/ \E w \in Windows \cup {0} : Attach(w)
        \/ Post \/ Deliver \/ UNCHANGED vars
NoStalePublication == ~stale
Bounded == Len(inbox) <= Capacity /\ previous <= Len(inbox)
====
