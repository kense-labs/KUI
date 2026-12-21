----------------------------- MODULE Wake -----------------------------
EXTENDS Naturals
CONSTANTS Capacity, Workers
\* jobs includes queued and running work. A worker is occupied from
\* Take until Signal, even if the UI has already consumed the reply.
VARIABLES jobs, running, replies, posting, event, host
Init == /\ jobs = 0 /\ running = 0 /\ replies = 0 /\ posting = 0
        /\ event = FALSE /\ host = "awake"
Submit == /\ host = "awake" /\ jobs+replies < Capacity
          /\ jobs' = jobs+1 /\ UNCHANGED <<running,replies,posting,event,host>>
Take == /\ running < jobs /\ running+posting < Workers
        /\ running' = running+1
        /\ UNCHANGED <<jobs,replies,posting,event,host>>
Publish == /\ running > 0 /\ running' = running-1
           /\ jobs' = jobs-1 /\ replies' = replies+1 /\ posting' = posting+1
           /\ UNCHANGED <<event,host>>
\* A single bit models delayed, coalesced or dropped SDL notifications.
Signal == /\ posting > 0 /\ posting' = posting-1
          /\ event' \in {event, TRUE}
          /\ UNCHANGED <<jobs,running,replies,host>>
Sleep == /\ host = "awake"
         /\ host' = IF jobs+replies > 0 THEN "timed" ELSE "indefinite"
         /\ UNCHANGED <<jobs,running,replies,posting,event>>
Resume == /\ host # "awake" /\ (event \/ host = "timed")
          /\ host' = "awake" /\ event' = FALSE
          /\ UNCHANGED <<jobs,running,replies,posting>>
Drain == /\ host = "awake" /\ replies > 0
         /\ replies' = replies-1
         /\ UNCHANGED <<jobs,running,posting,event,host>>
External == /\ host # "awake" /\ host' = "awake"
            /\ UNCHANGED <<jobs,running,replies,posting,event>>
Next == Submit \/ Take \/ Publish \/ Signal \/ Sleep \/ Resume \/ Drain \/ External
NoStrandedReply == replies > 0 => (host # "indefinite" \/ event \/ posting > 0)
Credits == jobs+replies <= Capacity
WorkerLimit == running <= jobs /\ running+posting <= Workers
=======================================================================
