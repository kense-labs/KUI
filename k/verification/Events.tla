------------------------------ MODULE Events ------------------------------
EXTENDS Naturals, Sequences
CONSTANT Limit
VARIABLES token, enabled, generation, target, inbox, serial, remaining, last, cutoff, checks
vars == <<token, enabled, generation, target, inbox, serial, remaining, last, cutoff, checks>>
Init == /\ token = 1 /\ enabled = TRUE /\ generation = 1 /\ target = 1
        /\ inbox = <<>> /\ serial = 0 /\ remaining = 0 /\ last = 0 /\ cutoff = 0
        /\ checks = <<TRUE, TRUE, TRUE, TRUE>>
Subscribe == /\ token < Limit /\ token' = token+1 /\ enabled' = TRUE
             /\ target' = generation
             /\ UNCHANGED <<generation,inbox,serial,remaining,last,cutoff,checks>>
Detach == /\ enabled /\ enabled' = FALSE
          /\ UNCHANGED <<token,generation,target,inbox,serial,remaining,last,cutoff,checks>>
Recycle == /\ generation < Limit /\ generation' = generation+1
           /\ UNCHANGED <<token,enabled,target,inbox,serial,remaining,last,cutoff,checks>>
Emit == /\ enabled /\ serial < Limit /\ serial' = serial+1
        /\ inbox' = Append(inbox,<<token,target,serial'>>)
        /\ UNCHANGED <<token,enabled,target,generation,remaining,last,cutoff,checks>>
Begin == /\ remaining = 0 /\ Len(inbox)>0 /\ remaining'=Len(inbox) /\ cutoff'=serial
         /\ UNCHANGED <<token,enabled,target,generation,inbox,serial,last,checks>>
Dispatch ==
    /\ Len(inbox)>0 /\ remaining>0
    /\ LET msg == Head(inbox)
           accept == enabled /\ msg[1]=token /\ target=generation
       IN /\ last' = IF accept THEN msg[3] ELSE last
          /\ checks' = IF accept THEN <<enabled /\ msg[1]=token, msg[2]=generation,
                                         msg[3]>last, msg[3]<=cutoff>> ELSE checks
    /\ inbox'=Tail(inbox) /\ remaining'=remaining-1
    /\ UNCHANGED <<token,enabled,target,generation,serial,cutoff>>
Next == Subscribe \/ Detach \/ Recycle \/ Emit \/ Begin \/ Dispatch \/ UNCHANGED vars
LiveSubscription == checks[1]
LiveEntity == checks[2]
Ordered == checks[3]
Deferred == checks[4]
============================================================================
