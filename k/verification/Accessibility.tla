--------------------------- MODULE Accessibility --------------------------
EXTENDS Naturals
CONSTANT Limit
VARIABLES node, enabled, version, press, edit, actionOK, enabledOK, editOK
vars == <<node,enabled,version,press,edit,actionOK,enabledOK,editOK>>
Init == /\ node=1 /\ enabled=TRUE /\ version=1
        /\ press=0 /\ edit=0 /\ actionOK=TRUE /\ enabledOK=TRUE /\ editOK=TRUE
Replace == /\ node<Limit /\ node'=node+1 /\ enabled'=TRUE /\ version'=1
           /\ edit'=0 /\ UNCHANGED <<press,actionOK,enabledOK,editOK>>
Toggle == /\ enabled'=~enabled
          /\ UNCHANGED <<node,version,press,edit,actionOK,enabledOK,editOK>>
Change == /\ version<Limit /\ version'=version+1
          /\ UNCHANGED <<node,enabled,press,edit,actionOK,enabledOK,editOK>>
Press == /\ enabled /\ press=0 /\ press'=node
         /\ UNCHANGED <<node,enabled,version,edit,actionOK,enabledOK,editOK>>
Edit == /\ edit'=version
        /\ UNCHANGED <<node,enabled,version,press,actionOK,enabledOK,editOK>>
Poll ==
    /\ LET deliver == press # 0 /\ node=press /\ enabled
           apply == edit # 0 /\ version=edit
       IN /\ actionOK'= (~deliver \/ press=node)
          /\ enabledOK'= (~deliver \/ enabled)
          /\ editOK'= (~apply \/ edit=version)
    /\ press'=0 /\ edit'=0
    /\ UNCHANGED <<node,enabled,version>>
Next == Replace \/ Toggle \/ Change \/ Press \/ Edit \/ Poll
CurrentAction == actionOK
EnabledAction == enabledOK
CurrentEdit == editOK
============================================================================
