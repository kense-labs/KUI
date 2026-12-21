---------------------------- MODULE Transfer -----------------------------
EXTENDS Naturals
\* Two distinct window slots, two generations per slot. An enabled source
\* and topmost destination can disappear between hover and release.
VARIABLES src, dst, sender, receiver, enabled, top, hover, sent, stale
vars == <<src,dst,sender,receiver,enabled,top,hover,sent,stale>>
Init == /\ src = 1 /\ dst = 1 /\ sender = 0 /\ receiver = 0
        /\ enabled = TRUE /\ top = 1 /\ hover = 0 /\ sent = 0 /\ stale = FALSE
Begin == /\ sender = 0 /\ enabled
         /\ sender' = src /\ sent' = 0
         /\ UNCHANGED <<dst,src,receiver,enabled,top,hover,stale>>
Reopen == /\ (src < 2 \/ dst < 2)
          /\ \/ /\ src < 2 /\ src' = src+1 /\ UNCHANGED dst
             \/ /\ dst < 2 /\ dst' = dst+1 /\ UNCHANGED src
          /\ UNCHANGED <<sender,receiver,enabled,top,hover,sent,stale>>
Change == /\ enabled' \in BOOLEAN /\ top' \in 0..2
          /\ UNCHANGED <<src,dst,sender,receiver,hover,sent,stale>>
Move == /\ sender = src /\ enabled
        /\ receiver' = dst /\ hover' = top
        /\ UNCHANGED <<src,dst,sender,enabled,top,sent,stale>>
End(cancel) ==
    /\ LET deliver == ~cancel /\ sender = src /\ receiver = dst /\ enabled /\ top # 0 /\ hover = top
       IN /\ sent' = IF deliver THEN sent+1 ELSE sent
          /\ stale' = (stale \/ (deliver /\ (cancel \/ sender # src \/ receiver # dst \/ ~enabled \/ top = 0 \/ top # hover)))
    /\ sender' = 0 /\ receiver' = 0 /\ hover' = 0
    /\ UNCHANGED <<src,dst,enabled,top>>
Next == Begin \/ Reopen \/ Change \/ Move \/ End(TRUE) \/ End(FALSE)
OnlyLive == ~stale
Once == sent <= 1
Cleared == sender # 0 \/ (receiver = 0 /\ hover = 0)
==========================================================================
