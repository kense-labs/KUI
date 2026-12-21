--------------------------- MODULE Composer --------------------------
EXTENDS Naturals, Sequences
CONSTANT Limit
VARIABLES opened, menu, draft, project, tasks, order, saved, used
vars == <<opened,menu,draft,project,tasks,order,saved,used>>
Init == /\ opened=FALSE /\ menu=FALSE /\ draft=0 /\ project=1
        /\ tasks = <<>> /\ order = <<>> /\ saved = <<>> /\ used={}
Toggle == /\ opened'=~opened /\ menu'=FALSE
          /\ UNCHANGED <<draft,project,tasks,order,saved,used>>
Escape == /\ opened /\ opened'=menu /\ menu'=FALSE
          /\ UNCHANGED <<draft,project,tasks,order,saved,used>>
Menu == /\ opened /\ menu'=~menu
        /\ UNCHANGED <<opened,draft,project,tasks,order,saved,used>>
Choose == /\ menu /\ project' \in 1..2 /\ menu'=FALSE
          /\ UNCHANGED <<opened,draft,tasks,order,saved,used>>
Edit == /\ opened /\ draft' \in {0,Len(tasks)+1}
        /\ UNCHANGED <<opened,menu,project,tasks,order,saved,used>>
Submit == /\ opened /\ draft#0 /\ Len(tasks)<Limit
          /\ tasks'=Append(tasks,<<draft,project>>)
          /\ saved'=Append(saved,project)
          /\ order' = <<Len(tasks)+1>> \o order
          /\ used'=used \cup {draft}
          /\ draft'=0 /\ menu'=FALSE /\ UNCHANGED <<opened,project>>
Restore == /\ tasks'=[i \in 1..Len(saved) |-> <<i,saved[i]>>]
           /\ order'=[i \in 1..Len(saved) |-> Len(saved)+1-i]
           /\ UNCHANGED <<opened,menu,draft,project,saved,used>>
Next == Toggle \/ Escape \/ Menu \/ Choose \/ Edit \/ Submit \/ Restore
ProjectMenu == menu => opened
CreationOrder == order=[i \in 1..Len(tasks) |-> Len(tasks)+1-i]
NoReplay == draft \notin used
SameProject == tasks=[i \in 1..Len(saved) |-> <<i,saved[i]>>]
=====================================================================
