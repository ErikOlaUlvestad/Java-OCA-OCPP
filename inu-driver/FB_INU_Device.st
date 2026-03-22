(* ============================================================
   FB_INU_Device.st
   Per-INU-node function block.  One instance per physical node.

   Registers itself with FB_INU_Driver on first enable, then
   mirrors the shared result buffer to its outputs each scan, and
   copies AO/DO commands from its inputs back into the shared
   buffer so the driver picks them up on the next TX frame.

   Call order in main program:
     1. FB_INU_Driver  (must run first)
     2. All FB_INU_Device instances

   Temperature conversion for AI channels with NTC sensors:
     temp_C := INT_TO_REAL(aiAI_Raw[ch]) * GVL_INU.INU_TEMP_SCALE
               + GVL_INU.INU_TEMP_OFFSET
   For 0-10 V / 0-20 mA sensors, scale aiAI_Raw[ch] (0..4000)
   in the application to engineering units.
   ============================================================ *)

FUNCTION_BLOCK FB_INU_Device

VAR_INPUT
    bEnable         : BOOL;
    pDriver         : POINTER TO FB_INU_Driver;  (* ADR(driverFBinstance)  *)
    byNodeAddr      : BYTE;                      (* INU address 1..16      *)
    eCardType       : E_INU_CardType;            (* I30_ANALOG / C2000_ANALOG / DIGITAL *)
    tPollCycle      : TIME := T#2S;              (* advisory poll interval *)

    (* AO setpoint commands (ANALOG cards only)
       Raw range 0..1000  (0 = 0 V / 0 mA,  1000 = 10 V / 20 mA)
       Written into shared buffer every scan; driver uses on next TX. *)
    aiAO_Set        : ARRAY[0..7] OF INT;

    (* DO command bitmask (DIGITAL cards only)
       Bit 0 = DO 1, …, bit 15 = DO 16.
       Written into shared buffer every scan; driver uses on next TX. *)
    wDO_Set         : WORD;
END_VAR

VAR_OUTPUT
    bValid          : BOOL;       (* TRUE = at least one successful poll  *)
    bComError       : BOOL;       (* TRUE = consecutive retries exhausted *)
    eDevState       : E_INU_DeviceState;

    (* AI raw values (ANALOG cards): 0..4000 *)
    aiAI_Raw        : ARRAY[0..7] OF INT;

    (* DI bitmask (DIGITAL cards): bit 0 = DI 1 *)
    wDI             : WORD;

    (* Pulse counters (DIGITAL cards): index 0 = DI channel 1, wraps 0..255 *)
    abyPulseCount   : ARRAY[0..15] OF BYTE;

    (* Diagnostics *)
    dwPollCount     : DWORD;
    dwErrorCount    : DWORD;
END_VAR

VAR
    iSlot           : INT  := -1;
    pResult         : POINTER TO DUT_INU_NodeResult;
    bRegistered     : BOOL;
    byAddrPrev      : BYTE;
    eCardTypePrev   : E_INU_CardType;
    bEnablePrev     : BOOL;
END_VAR

(* ============================================================
   MAIN CYCLIC BODY
   ============================================================ *)

(* Falling edge on bEnable → unregister *)
IF bEnablePrev AND NOT bEnable THEN
    bRegistered := FALSE;
    iSlot       := -1;
    pResult     := 0;
    bValid      := FALSE;
    bComError   := FALSE;
    eDevState   := E_INU_DeviceState.DISABLED;
END_IF
bEnablePrev := bEnable;

IF NOT bEnable THEN RETURN; END_IF

IF pDriver = 0 THEN
    eDevState := E_INU_DeviceState.UNREGISTERED;
    RETURN;
END_IF

(* Register (or re-register on address / card-type change) *)
IF NOT bRegistered
   OR byNodeAddr  <> byAddrPrev
   OR eCardType   <> eCardTypePrev THEN

    iSlot := pDriver^.RegisterDevice(
                 byAddr    := byNodeAddr,
                 eCardType := eCardType);

    IF iSlot >= 0 THEN
        pResult     := pDriver^.GetResultPtr(iSlot := iSlot);
        bRegistered := (pResult <> 0);
        eDevState   := SEL(bRegistered,
                           E_INU_DeviceState.UNREGISTERED,
                           E_INU_DeviceState.REGISTERED);
    ELSE
        bRegistered := FALSE;
        eDevState   := E_INU_DeviceState.UNREGISTERED;
        (* Driver table full — increase GVL_INU.INU_MAX_DEVICES *)
    END_IF

    byAddrPrev    := byNodeAddr;
    eCardTypePrev := eCardType;
    RETURN;
END_IF

IF pResult = 0 THEN RETURN; END_IF

(* ---- Write AO/DO commands into shared buffer (every scan) ---- *)
(* The driver reads these when it next builds the TX frame.       *)
pResult^.aiAO_Cmd := aiAO_Set;
pResult^.wDO_Cmd  := wDO_Set;

(* ---- Read back process data from shared buffer ---- *)
bValid       := pResult^.bDataValid;
bComError    := pResult^.bComError;
dwPollCount  := pResult^.dwPollCount;
dwErrorCount := pResult^.dwErrorCount;

IF bValid THEN
    aiAI_Raw      := pResult^.aiAI_Raw;
    wDI           := pResult^.wDI;
    abyPulseCount := pResult^.abyPulseCount;
    eDevState     := E_INU_DeviceState.DATA_VALID;
END_IF

IF bComError THEN
    eDevState := E_INU_DeviceState.COM_ERROR;
END_IF
