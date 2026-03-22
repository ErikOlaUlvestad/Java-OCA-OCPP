(* ============================================================
   METHOD FB_INU_Driver.RegisterDevice
   Register an INU node address in the driver poll table.

   Returns : slot index (0 .. INU_MAX_DEVICES-1) on success
             -1  if table is full
   Called  : from FB_INU_Device on first enable, or on address change.
   ============================================================ *)

METHOD RegisterDevice : INT
VAR_INPUT
    byAddr : BYTE;    (* INU bus address of the node to register *)
END_VAR
VAR
    i : INT;
END_VAR

(* Check for duplicate — return existing slot *)
FOR i := 0 TO iNodeCount_priv - 1 DO
    IF abNodeActive[i] AND abyNodeAddr[i] = byAddr THEN
        RegisterDevice := i;
        RETURN;
    END_IF
END_FOR

(* Append new slot *)
IF iNodeCount_priv < GVL_INU.INU_MAX_DEVICES THEN
    abyNodeAddr[iNodeCount_priv]  := byAddr;
    abNodeActive[iNodeCount_priv] := TRUE;

    (* Initialise result record *)
    aResults[iNodeCount_priv].bDataValid    := FALSE;
    aResults[iNodeCount_priv].bComError     := FALSE;
    aResults[iNodeCount_priv].byRetryCount  := 0;
    aResults[iNodeCount_priv].dwPollCount   := 0;
    aResults[iNodeCount_priv].dwErrorCount  := 0;
    aResults[iNodeCount_priv].dwLastPollTick := 0;

    RegisterDevice   := iNodeCount_priv;
    iNodeCount_priv  := iNodeCount_priv + 1;
ELSE
    RegisterDevice := -1;   (* table full — increase INU_MAX_DEVICES *)
END_IF
