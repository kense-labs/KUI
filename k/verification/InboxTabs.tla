------------------------------- MODULE InboxTabs -------------------------------
EXTENDS Naturals, Sequences
CONSTANTS Capacity, Tools
VARIABLES tabs, active, panel, requested, finalClose
vars == <<tabs, active, panel, requested, finalClose>>
Init == /\ tabs = <<1,2,3>> /\ active = 1 /\ panel = TRUE
        /\ requested = 0 /\ finalClose = FALSE
NewTab == /\ Len(tabs)<Capacity
          /\ tabs'=Append(tabs,0) /\ active'=Len(tabs)+1
          /\ panel'=TRUE /\ requested'=0 /\ finalClose'=FALSE
Choose(tool) ==
    LET seen == { i \in 1..Len(tabs) : tabs[i]=tool }
        replace == tabs[active]=0
    IN /\ seen # {} \/ replace \/ Len(tabs)<Capacity
       /\ IF seen # {} THEN /\ tabs'=tabs /\ active' \in seen
          ELSE IF replace THEN /\ tabs'=[tabs EXCEPT ![active]=tool] /\ active'=active
               ELSE /\ tabs'=Append(tabs,tool) /\ active'=Len(tabs)+1
       /\ panel'=TRUE /\ requested'=tool /\ finalClose'=FALSE
Select(i) == /\ active'=i /\ requested'=0 /\ finalClose'=FALSE
             /\ UNCHANGED <<tabs,panel>>
Close(i) ==
    LET n == Len(tabs)-1
    IN /\ tabs'=IF n=0 THEN <<1>> ELSE SubSeq(tabs,1,i-1) \o SubSeq(tabs,i+1,n+1)
       /\ active'=IF n=0 THEN 1 ELSE IF active>n THEN n ELSE active
       /\ panel'=IF n=0 THEN FALSE ELSE panel
       /\ finalClose'=(n=0) /\ requested'=0
Toggle == /\ panel'=~panel /\ requested'=0 /\ finalClose'=FALSE
          /\ UNCHANGED <<tabs,active>>
Task ==
    LET found == {i \in 1..Len(tabs) : tabs[i]=1}
    IN /\ found # {} \/ Len(tabs)<Capacity
       /\ tabs'=IF found={} THEN <<1>> \o tabs ELSE tabs
       /\ active'=1 /\ panel'=TRUE /\ requested'=1 /\ finalClose'=FALSE
Next == Task \/ NewTab \/ Toggle \/ (\E t \in Tools : Choose(t))
        \/ (\E i \in 1..Len(tabs) : Close(i) \/ Select(i))
Valid == /\ Len(tabs) \in 1..Capacity /\ active \in 1..Len(tabs)
Unique == \A i,j \in 1..Len(tabs) : i # j /\ tabs[i] # 0 => tabs[i] # tabs[j]
Focused == requested # 0 => (panel /\ tabs[active]=requested)
Closed == finalClose => (~panel /\ tabs = <<1>> /\ active=1)
===========================================================================
