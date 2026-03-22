(* ============================================================
   METHOD FB_INU_Driver.RegisterDevice
   Register an INU node in the driver poll table.

   Returns : slot index 0..INU_MAX_DEVICES-1 on success
             -1  if table is full
   Duplicate registration (same address) returns the existing slot.
   ============================================================ *)

METHOD RegisterDevice : INT
VAR_INPUT
    byAddr    : BYTE;             (* INU bus address 1..16            *)
    eCardType : E_INU_CardType;   (* card type (determines framing)   *)
END_VAR
VAR
    i : INT;
END_VAR

(* Check for duplicate — return existing slot *)
FOR i := 0 TO iNodeCount_priv - 1 DO
    IF abNodeActive[i] AND abyNodeAddr[i] = byAddr THEN
        (* Update card type if it changed *)
        aeCardType[i]  := eCardType;
        RegisterDevice := i;
        RETURN;
    END_IF
END_FOR

(* Append new slot *)
IF iNodeCount_priv < GVL_INU.INU_MAX_DEVICES THEN
    abyNodeAddr[iNodeCount_priv]  := byAddr;
    aeCardType[iNodeCount_priv]   := eCardType;
    abNodeActive[iNodeCount_priv] := TRUE;

    aResults[iNodeCount_priv].bDataValid    := FALSE;
    aResults[iNodeCount_priv].bComError     := FALSE;
    aResults[iNodeCount_priv].byRetryCount  := 0;
    aResults[iNodeCount_priv].dwPollCount   := 0;
    aResults[iNodeCount_priv].dwErrorCount  := 0;
    aResults[iNodeCount_priv].dwLastPollTick := 0;

    RegisterDevice  := iNodeCount_priv;
    iNodeCount_priv := iNodeCount_priv + 1;
ELSE
    RegisterDevice := -1;   (* full — increase GVL_INU.INU_MAX_DEVICES *)
END_IF
