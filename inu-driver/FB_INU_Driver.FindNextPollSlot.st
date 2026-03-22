(* ============================================================
   METHOD FB_INU_Driver.FindNextPollSlot  {attribute 'hide'}
   Round-robin scheduler: returns the index of the next active
   slot that is due for a poll, advances iSchedulerIdx.

   Returns : slot index >= 0 on success
             -1  if no devices registered or none due

   TODO – add per-device poll-interval enforcement here once the
          INU data model is understood and tPollCycle per device
          is stored in the driver table.  For now every active
          slot is always considered due.
   ============================================================ *)

METHOD PRIVATE FindNextPollSlot : INT
VAR
    iChecked : INT;
    iSlot    : INT;
END_VAR

IF iNodeCount_priv = 0 THEN
    FindNextPollSlot := -1;
    RETURN;
END_IF

FOR iChecked := 0 TO iNodeCount_priv - 1 DO
    iSlot := (iSchedulerIdx + iChecked) MOD iNodeCount_priv;

    IF abNodeActive[iSlot] THEN
        (* TODO: insert poll-interval check here.
           Example:
             IF dwTickCounter - aResults[iSlot].dwLastPollTick
                >= TIME_TO_DWORD(aPollCycle[iSlot]) / taskCycleMs THEN *)
        FindNextPollSlot := iSlot;
        (* Advance so next call picks the following slot *)
        iSchedulerIdx := (iSlot + 1) MOD iNodeCount_priv;
        RETURN;
    END_IF
END_FOR

FindNextPollSlot := -1;
