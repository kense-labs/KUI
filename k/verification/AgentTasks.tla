------------------------- MODULE AgentTasks -------------------------
EXTENDS Naturals, FiniteSets, Sequences
VARIABLES status, checked, completed, pending, decided
vars == <<status, checked, completed, pending, decided>>
Steps == 1..3
Questions == <<1,2>>
Init == /\ status = "running" /\ checked = {} /\ completed = 0
        /\ pending = Questions /\ decided = <<>>
Active == status \in {"running","paused"}
Pause == /\ Active
         /\ status' = IF status = "paused" THEN "running" ELSE "paused"
         /\ UNCHANGED <<checked,completed,pending,decided>>
Cancel == /\ Active /\ status' = "cancelled" /\ pending' = <<>>
          /\ UNCHANGED <<checked,completed,decided>>
Toggle(i) ==
    /\ checked' = IF i \in checked THEN checked \ {i} ELSE checked \cup {i}
    /\ completed' = IF i \in checked THEN completed-1 ELSE completed+1
    /\ UNCHANGED <<status,pending,decided>>
Approve ==
    /\ Len(pending)>0
    /\ decided' = Append(decided,Head(pending))
    /\ pending' = Tail(pending)
    /\ LET rest == Steps \ checked
           first == CHOOSE i \in rest : \A j \in rest : i<=j
       IN /\ checked' = IF rest={} THEN checked ELSE checked \cup {first}
          /\ completed' = IF rest={} THEN completed ELSE completed+1
    /\ status' = IF completed'=3 THEN "done" ELSE status
Next == Pause \/ Cancel \/ Approve \/ (\E i \in Steps : Toggle(i))
ConsistentSteps == completed = Cardinality(checked)
NoCancelledAsk == status="cancelled" => pending = <<>>
OrderedApproval ==
    /\ decided = SubSeq(Questions,1,Len(decided))
    /\ status#"cancelled" => decided \o pending = Questions
=====================================================================
