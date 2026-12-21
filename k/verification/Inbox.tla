------------------------------- MODULE Inbox ---------------------------
EXTENDS Naturals, Sequences
CONSTANT N
VARIABLES order, done, selected, moved, front
All == 1..N
Init == /\ order=[i \in All |-> i] /\ done={} /\ selected=1
        /\ moved=0 /\ front=FALSE
Open == SelectSeq(order,LAMBDA i : i \notin done)
Without(i) == SelectSeq(order,LAMBDA j : i#j)
First(s) == IF Len(s)=0 THEN 0 ELSE Head(s)
Select == /\ selected' \in All \ done
          /\ UNCHANGED <<order,done,moved,front>>
Submit == /\ selected#0
          /\ done'=done \cup {selected}
          /\ LET pos == CHOOSE i \in 1..Len(Open) : Open[i]=selected
                 rest == SelectSeq(Open,LAMBDA i : i#selected)
             IN selected'=IF Len(rest)=0 THEN 0 ELSE rest[IF pos<=Len(rest) THEN pos ELSE Len(rest)]
          /\ UNCHANGED <<order,moved,front>>
Later == /\ selected#0
         /\ order'=Append(Without(selected),selected)
         /\ moved'=selected /\ front'=FALSE
         /\ selected'=First(SelectSeq(order',LAMBDA i : i \notin done))
         /\ UNCHANGED done
Reopen == /\ moved' \in done
          /\ order' = <<moved'>> \o Without(moved')
          /\ selected'=moved' /\ done'=done \ {moved'} /\ front'=TRUE
Next == Select \/ Submit \/ Later \/ Reopen
Permutation == Len(order)=N /\ {order[i]:i \in All}=All
Selection == IF done=All THEN selected=0 ELSE selected \in All \ done
Placement == moved=0 \/ moved=order[IF front THEN 1 ELSE N]
========================================================================
