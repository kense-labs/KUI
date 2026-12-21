----------------------------- MODULE Priority -----------------------------
EXTENDS Naturals, FiniteSets
\* One outstanding request per lane. A dispatch is one serialized dequeue.
\* Each worker eventually reports completion even if its callback was skipped.
Lanes == {"user", "normal", "idle"}
VARIABLES stage, age, turn, cancelled, published
Where(s) == {j \in Lanes : stage[j] = s}
Queued == Where("queued")
Preferred == CASE turn = 6 -> "idle"
               [] turn \in {2,5} -> "normal"
               [] OTHER -> "user"
Pick == IF Preferred \in Queued THEN Preferred
        ELSE IF "user" \in Queued THEN "user"
        ELSE IF "normal" \in Queued THEN "normal" ELSE "idle"
Init == /\ stage = [j \in Lanes |-> "free"]
        /\ age = [j \in Lanes |-> 0]
        /\ turn = 0 /\ cancelled = {} /\ published = FALSE
Offer(j) == /\ stage[j] = "free"
            /\ stage' = [stage EXCEPT ![j] = "queued"]
            /\ UNCHANGED <<turn,age,cancelled,published>>
Take == /\ Queued # {} /\ Cardinality(Where("running")) < 2
        /\ stage' = [stage EXCEPT ![Pick] = "running"]
        /\ turn' = (turn+1) % 7
        /\ age' = [j \in Lanes |-> IF j \in Queued /\ j # Pick THEN age[j]+1 ELSE 0]
        /\ UNCHANGED <<cancelled,published>>
Cancel(j) == /\ stage[j] # "free" /\ j \notin cancelled
             /\ cancelled' = cancelled \cup {j}
             /\ UNCHANGED <<stage,age,turn,published>>
Finish(j) == /\ stage[j] = "running"
             /\ stage' = [stage EXCEPT ![j] = "ready"]
             /\ UNCHANGED <<age,turn,cancelled,published>>
Drain(j) == /\ stage[j] = "ready"
            /\ stage' = [stage EXCEPT ![j] = "free"]
            /\ LET accept == j \notin cancelled IN
               published' = (accept /\ j \in cancelled)
            /\ cancelled' = cancelled \ {j}
            /\ UNCHANGED <<turn,age>>
Next == Take \/ (\E j \in Lanes : Offer(j) \/ Cancel(j) \/ Finish(j) \/ Drain(j))
BoundedWait == \A j \in Lanes : age[j] < 7
NoCancelledPublication == ~published
OwnsToken == cancelled \cap Where("free") = {}
==========================================================================
