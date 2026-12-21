----------------------------- MODULE Reveal -----------------------------
EXTENDS Naturals
CONSTANT Runs
VARIABLES run, status, source, target, error, terminal, producer
\* Callbacks can arrive in any order, including duplicates. Host job IDs
\* must not be reused while a callback for the old job can still arrive.
Init == /\ run = 1 /\ status = "queued"
        /\ source = 0 /\ target = 0 /\ error = 0
        /\ terminal = <<>> /\ producer = 0
Begin == /\ run < Runs /\ run' = run+1 /\ status' = "queued"
         /\ source' = 0 /\ target' = 0 /\ error' = 0
         /\ terminal' = <<>> /\ producer' = 0
Active == status \in {"queued", "generating"}
Callback(id,kind) ==
    LET accept == id = run /\ Active
    IN /\ UNCHANGED run
       /\ producer' = IF accept THEN id ELSE producer
       /\ status' = IF accept /\ kind # "preview" THEN kind ELSE status
       /\ source' = IF accept /\ kind \in {"preview","done"} THEN id ELSE source
       /\ error' = IF accept /\ kind = "error" THEN id ELSE error
       /\ target' = IF accept /\ kind = "generating" THEN 1
                     ELSE IF accept /\ kind = "done" THEN 2 ELSE target
       /\ terminal' = IF terminal = <<>> /\ status' \in {"error","done"}
                       THEN <<status',source',target',error'>> ELSE terminal
Next == Begin \/ (\E id \in 1..run, kind \in {"preview","generating","done","error"} : Callback(id,kind))
OnlyCurrent == producer = 0 \/ producer = run
Frozen == terminal = <<>> \/ terminal = <<status,source,target,error>>
CleanStart == producer = 0 => (source = 0 /\ target = 0 /\ error = 0 /\ status = "queued")
Ready == status = "done" => (source = run /\ target = 2 /\ error = 0)
=========================================================================
