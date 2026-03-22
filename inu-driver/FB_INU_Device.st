(* ============================================================
   FB_INU_Device.st
   Per-INU-node function block.

   One instance per physical INU device on the bus.
   Registers itself with FB_INU_Driver on first enable, then
   mirrors the driver's result buffer to its own outputs each scan.

   Call order in main program:
     1. FB_INU_Driver  (always first)
     2. All FB_INU_Device instances

   Write outputs (arAO_Set, wDO_Set):
     Set the value, then pulse bWriteAO / bWriteDO for one scan.
     The write request is queued to the driver.
     NOTE: write command framing is a TODO until the spec is known.
   ============================================================ *)

FUNCTION_BLOCK FB_INU_Device

VAR_INPUT
    bEnable         : BOOL;                     (* FALSE = unregister and go dark    *)
    pDriver         : POINTER TO FB_INU_Driver; (* ADR(driverInstance) from program  *)
    byNodeAddr      : BYTE;                     (* INU bus address (1 … 254)         *)
    tPollCycle      : TIME := T#2S;             (* desired poll interval (advisory)  *)

    (* Write requests — TODO: implement once spec is known *)
    arAO_Set        : ARRAY[0..7] OF REAL;      (* setpoint values to write          *)
    bWriteAO        : BOOL;                     (* rising edge triggers AO write     *)
    wDO_Set         : WORD;                     (* digital output bitmask to write   *)
    bWriteDO        : BOOL;                     (* rising edge triggers DO write     *)
END_VAR

VAR_OUTPUT
    bValid          : BOOL;                     (* TRUE = data is fresh and valid    *)
    bComError       : BOOL;                     (* TRUE = consecutive poll failures  *)
    eDevState       : E_INU_DeviceState;

    (* ---- Analogue inputs ---- *)
    (* TODO: add named signal aliases (rSupplyTemp, rReturnTemp, …)
             once the INU data model is confirmed from the spec.     *)
    arAI            : ARRAY[0..7] OF REAL;      (* engineering values                *)

    (* ---- Analogue outputs (last written setpoints) ---- *)
    arAO            : ARRAY[0..7] OF REAL;

    (* ---- Digital inputs ---- *)
    (* Use BIT(wDI, n) to extract individual channels                 *)
    wDI             : WORD;                     (* bitmask                           *)

    (* ---- Digital outputs ---- *)
    wDO             : WORD;                     (* bitmask                           *)

    (* ---- Diagnostics ---- *)
    dwPollCount     : DWORD;
    dwErrorCount    : DWORD;
END_VAR

VAR
    iSlot           : INT  := -1;
    pResult         : POINTER TO DUT_INU_NodeResult;
    bRegistered     : BOOL;
    byAddrPrev      : BYTE;
    bEnablePrev     : BOOL;
    bWriteAO_Prev   : BOOL;
    bWriteDO_Prev   : BOOL;
END_VAR

(* ============================================================
   MAIN CYCLIC BODY
   ============================================================ *)

(* --- Falling edge on bEnable → clean up --- *)
IF bEnablePrev AND NOT bEnable THEN
    bRegistered := FALSE;
    iSlot       := -1;
    pResult     := 0;
    bValid      := FALSE;
    bComError   := FALSE;
    eDevState   := E_INU_DeviceState.DISABLED;
END_IF
bEnablePrev := bEnable;

IF NOT bEnable THEN
    RETURN;
END_IF

(* --- Validate driver pointer --- *)
IF pDriver = 0 THEN
    eDevState := E_INU_DeviceState.UNREGISTERED;
    RETURN;
END_IF

(* --- Register (or re-register on address change) --- *)
IF NOT bRegistered OR byNodeAddr <> byAddrPrev THEN
    iSlot := pDriver^.RegisterDevice(byAddr := byNodeAddr);

    IF iSlot >= 0 THEN
        pResult     := pDriver^.GetResultPtr(iSlot := iSlot);
        bRegistered := (pResult <> 0);
        eDevState   := SEL(bRegistered,
                           E_INU_DeviceState.UNREGISTERED,
                           E_INU_DeviceState.REGISTERED);
    ELSE
        (* Driver table full — increase GVL_INU.INU_MAX_DEVICES *)
        bRegistered := FALSE;
        eDevState   := E_INU_DeviceState.UNREGISTERED;
    END_IF

    byAddrPrev := byNodeAddr;
    RETURN;   (* let registration complete before first read *)
END_IF

(* --- Mirror driver result buffer to outputs --- *)
IF pResult <> 0 THEN
    bValid       := pResult^.bDataValid;
    bComError    := pResult^.bComError;
    dwPollCount  := pResult^.dwPollCount;
    dwErrorCount := pResult^.dwErrorCount;

    IF bValid THEN
        arAI      := pResult^.arAI;
        arAO      := pResult^.arAO;
        wDI       := pResult^.wDI;
        wDO       := pResult^.wDO;
        eDevState := E_INU_DeviceState.DATA_VALID;
    END_IF

    IF bComError THEN
        eDevState := E_INU_DeviceState.COM_ERROR;
    END_IF
END_IF

(* ====================================================
   TODO – write request handling (AO + DO)

   When the spec is confirmed and FB_INU_Driver has a
   write-command path, replace the stubs below.

   Example for AO write (rising edge on bWriteAO):
     IF bWriteAO AND NOT bWriteAO_Prev THEN
         pDriver^.QueueWriteAO(
             byAddr := byNodeAddr,
             arData := arAO_Set);
     END_IF

   Example for DO write (rising edge on bWriteDO):
     IF bWriteDO AND NOT bWriteDO_Prev THEN
         pDriver^.QueueWriteDO(
             byAddr := byNodeAddr,
             wMask  := wDO_Set);
     END_IF
   ==================================================== *)

bWriteAO_Prev := bWriteAO;
bWriteDO_Prev := bWriteDO;
