----------------------------- MODULE Pool -----------------------------
EXTENDS Naturals
CONSTANTS Capacity, Workers
VARIABLES queued, running, replies, pending, stopped
Init == /\ queued = 0 /\ running = 0 /\ replies = 0 /\ pending = 0
        /\ stopped = FALSE
Offer == /\ ~stopped /\ pending < Capacity
         /\ queued' = queued+1 /\ pending' = pending+1
         /\ UNCHANGED <<running,replies,stopped>>
Take == /\ queued > 0 /\ running < Workers
        /\ queued' = queued-1 /\ running' = running+1
        /\ UNCHANGED <<replies,pending,stopped>>
Finish == /\ running > 0
          /\ running' = running-1 /\ replies' = replies+1
          /\ UNCHANGED <<queued,pending,stopped>>
Drain == /\ replies > 0
         /\ replies' = replies-1 /\ pending' = pending-1
         /\ UNCHANGED <<queued,running,stopped>>
Stop == /\ stopped' = TRUE
        /\ UNCHANGED <<queued,running,replies,pending>>
Next == Offer \/ Take \/ Finish \/ Drain \/ Stop
Accounting == /\ pending = queued+running+replies
              /\ running \in 0..Workers
RepliesFit == queued+running+replies <= Capacity
=======================================================================
