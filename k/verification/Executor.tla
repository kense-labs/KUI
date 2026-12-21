---------------------------- MODULE Executor -----------------------------
EXTENDS Naturals, Sequences, FiniteSets
CONSTANT Jobs
VARIABLES ready, age
Live == {ready[i] : i \in 1..Len(ready)}
Init == /\ ready = <<>>
        /\ age = [j \in Jobs |-> 0]
Submit(j) == /\ j \notin Live
             /\ ready' = Append(ready,j)
             /\ UNCHANGED age
Cancel(j) == /\ j \in Live
             /\ ready' = SelectSeq(ready,LAMBDA x : x # j)
             /\ age' = [age EXCEPT ![j] = 0]
Step == /\ Len(ready) > 0
        /\ ready' = Append(Tail(ready),Head(ready))
        /\ age' = [j \in Jobs |-> IF j \in Live /\ j # Head(ready)
                                   THEN age[j]+1 ELSE 0]
Next == Step \/ (\E j \in Jobs : Submit(j) \/ Cancel(j))
Unique == Len(ready) = Cardinality(Live) /\ Live \subseteq Jobs
BoundedWait == \A j \in Jobs : age[j] < Cardinality(Jobs)
==========================================================================
