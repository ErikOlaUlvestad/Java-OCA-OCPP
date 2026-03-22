(* ============================================================
   METHOD FB_INU_Driver.GetResultPtr
   Return a pointer to the result record for a registered slot.
   FB_INU_Device stores this pointer and reads it every scan.

   Returns : valid pointer on success, 0 (NULL) on bad slot index.
   ============================================================ *)

METHOD GetResultPtr : POINTER TO DUT_INU_NodeResult
VAR_INPUT
    iSlot : INT;
END_VAR

IF iSlot >= 0 AND iSlot < iNodeCount_priv THEN
    GetResultPtr := ADR(aResults[iSlot]);
ELSE
    GetResultPtr := 0;   (* NULL — caller must check before dereferencing *)
END_IF
