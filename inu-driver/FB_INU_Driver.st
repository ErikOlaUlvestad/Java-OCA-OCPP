(* ============================================================
   FB_INU_Driver.st
   INU serial protocol driver — singleton, one per RS-485 bus.

   Call once per scan cycle BEFORE any FB_INU_Device instances.

   Library dependencies (add to CODESYS project references):
     • SysComPort  (SysCom.library)
     • SysMemory   (SysMemory.library)
     • Standard    (standard IEC function blocks: TON)

   RS-485 wiring note:
     bTxEnable output must be wired to the DE/RE pin of the
     RS-485 transceiver (e.g. PCD7.F120 terminal pin 6).
     It is HIGH during transmission and LOW during reception.
   ============================================================ *)

FUNCTION_BLOCK FB_INU_Driver

VAR_INPUT
    bEnable         : BOOL;             (* FALSE = close port and stop       *)
    sComPort        : STRING := 'COM1'; (* port name, e.g. 'COM1'            *)
    dwBaudRate      : DWORD  := 9600;   (* baud rate                         *)
    byDataBits      : BYTE   := 8;      (* 7 or 8                            *)
    byStopBits      : BYTE   := 1;      (* 1 or 2                            *)
    byParity        : BYTE   := 0;      (* 0=none  1=odd  2=even             *)
    tRxTimeout      : TIME   := GVL_INU.INU_RX_TIMEOUT_DFL;
    tTurnaround     : TIME   := GVL_INU.INU_TURNAROUND_DFL;
    byMaxRetries    : BYTE   := GVL_INU.INU_MAX_RETRIES;
END_VAR

VAR_OUTPUT
    bReady          : BOOL;             (* TRUE when port open and polling   *)
    bError          : BOOL;             (* TRUE on fatal COM error           *)
    dwErrorCode     : DWORD;            (* SysComPort error code             *)
    bTxEnable       : BOOL;             (* RS-485 DE/RE — wire to DO pin     *)

    (* Diagnostics *)
    eState          : E_INU_DriverState;
    uiTxFrameCount  : UINT;
    uiRxFrameCount  : UINT;
    uiErrorCount    : UINT;
    iActiveSlot     : INT;              (* slot index currently being polled *)
    iNodeCount      : INT;              (* number of registered devices      *)
END_VAR

VAR
    (* SysComPort handle and settings (SysCom.library) *)
    hCom            : DWORD;            (* RTS_IEC_HANDLE                    *)
    ComSettings     : COM_Settings;
    eComResult      : UDINT;            (* RTS_IEC_RESULT                    *)
    bPortOpen       : BOOL;

    (* State machine housekeeping *)
    eStatePrev      : E_INU_DriverState;
    bStateEntry     : BOOL;
    tStateTimer     : TON;
    tRxTimer        : TON;
    dwTickCounter   : DWORD;            (* incremented every scan            *)

    (* TX *)
    abyTxBuf        : ARRAY[0..63] OF BYTE;
    byTxLen         : BYTE;
    dwTxWritten     : UDINT;            (* RTS_IEC_SIZE                      *)
    tTxCalc         : TIME;             (* computed TX-completion delay      *)
    dwTxTimeMs      : DWORD;

    (* RX *)
    abyRxBuf        : ARRAY[0..63] OF BYTE;
    byRxLen         : BYTE;
    byRxByte        : BYTE;
    dwRxRead        : UDINT;
    iRxLoop         : INT;
    bParseOk        : BOOL;

    (* Round-robin scheduler *)
    iSchedulerIdx   : INT;              (* next slot to evaluate             *)
    byCurrentAddr   : BYTE;            (* address of node being polled      *)
    iCurrentSlot    : INT;             (* slot index of node being polled   *)
    byRetryCount    : BYTE;

    (* Registered device table (written by RegisterDevice METHOD) *)
    abyNodeAddr     : ARRAY[0..15] OF BYTE;
    abNodeActive    : ARRAY[0..15] OF BOOL;
    iNodeCount_priv : INT;              (* internal counter (exposed via iNodeCount output) *)

    (* Result buffers — shared with FB_INU_Device via pointer *)
    aResults        : ARRAY[0..15] OF DUT_INU_NodeResult;

    (* Edge detection *)
    bEnablePrev     : BOOL;
END_VAR

(* ============================================================
   MAIN CYCLIC BODY
   ============================================================ *)

dwTickCounter := dwTickCounter + 1;
iNodeCount    := iNodeCount_priv;

(* State-entry flag: TRUE only on the first scan in a new state *)
bStateEntry := (eState <> eStatePrev);
eStatePrev  := eState;

(* Falling edge on bEnable → force DISABLED *)
IF bEnablePrev AND NOT bEnable THEN
    eState := E_INU_DriverState.DISABLED;
END_IF
bEnablePrev := bEnable;

CASE eState OF

    (* -------------------------------------------------------- *)
    E_INU_DriverState.DISABLED:
        bReady     := FALSE;
        bTxEnable  := FALSE;
        IF bPortOpen THEN
            SysComClose(hCom := hCom, pResult := ADR(eComResult));
            bPortOpen := FALSE;
        END_IF
        IF bEnable THEN
            eState := E_INU_DriverState.INIT;
        END_IF

    (* -------------------------------------------------------- *)
    E_INU_DriverState.INIT:
        IF bStateEntry THEN
            (* Configure COM port parameters *)
            ComSettings.ulBaudrate := dwBaudRate;
            ComSettings.byDataBits := byDataBits;
            ComSettings.byStopBits := byStopBits;
            ComSettings.byParity   := byParity;
            ComSettings.ulTimeout  := 0;   (* non-blocking reads *)

            hCom := SysComOpen(szPort := sComPort, pResult := ADR(eComResult));

            IF eComResult = UDINT#0 THEN   (* ERR_OK *)
                eComResult := SysComSetSettings(
                    hCom     := hCom,
                    pSettings := ADR(ComSettings),
                    pResult   := ADR(eComResult));
                bPortOpen      := TRUE;
                bError         := FALSE;
                dwErrorCode    := 0;
                iSchedulerIdx  := 0;
                byRetryCount   := 0;
                eState         := E_INU_DriverState.IDLE;
            ELSE
                dwErrorCode := UDINT_TO_DWORD(eComResult);
                bError      := TRUE;
                eState      := E_INU_DriverState.COM_ERROR;
            END_IF
        END_IF

    (* -------------------------------------------------------- *)
    E_INU_DriverState.IDLE:
        bReady := TRUE;
        IF NOT bEnable THEN
            eState := E_INU_DriverState.DISABLED;
            RETURN;
        END_IF

        (* Round-robin: find next registered device due for polling *)
        iCurrentSlot := FindNextPollSlot();
        IF iCurrentSlot >= 0 THEN
            byCurrentAddr := abyNodeAddr[iCurrentSlot];
            iActiveSlot   := iCurrentSlot;
            byRetryCount  := 0;
            eState        := E_INU_DriverState.BUILD_FRAME;
        END_IF
        (* If no devices registered, stay IDLE *)

    (* -------------------------------------------------------- *)
    E_INU_DriverState.BUILD_FRAME:
        SysMemSet(pDest := ADR(abyTxBuf), uiValue := 0, uiCount := 64);
        byTxLen := 0;

        (* Call frame-builder METHOD *)
        bParseOk := BuildPollFrame(
            byAddr  := byCurrentAddr,
            pBuf    := ADR(abyTxBuf),
            pLen    := ADR(byTxLen));

        IF bParseOk THEN
            eState := E_INU_DriverState.TX_ENABLE;
        ELSE
            (* BuildPollFrame returned FALSE — spec not yet implemented *)
            (* Remove this branch once BuildPollFrame is filled in      *)
            eState := E_INU_DriverState.RETRY;
        END_IF

    (* -------------------------------------------------------- *)
    E_INU_DriverState.TX_ENABLE:
        (* Assert RS-485 DE/RE and wait for driver to stabilise *)
        IF bStateEntry THEN
            bTxEnable := TRUE;
            tStateTimer(IN := FALSE);
            tStateTimer(IN := TRUE, PT := tTurnaround);
        END_IF
        tStateTimer(IN := TRUE);
        IF tStateTimer.Q THEN
            tStateTimer(IN := FALSE);
            eState := E_INU_DriverState.TX_SEND;
        END_IF

    (* -------------------------------------------------------- *)
    E_INU_DriverState.TX_SEND:
        IF bStateEntry THEN
            dwTxWritten := SysComWrite(
                hCom      := hCom,
                pbyBuffer := ADR(abyTxBuf),
                ulSize    := BYTE_TO_UDINT(byTxLen),
                ulTimeout := 0,
                pResult   := ADR(eComResult));

            IF eComResult <> UDINT#0 THEN
                uiErrorCount := uiErrorCount + 1;
                eState := E_INU_DriverState.RETRY;
            ELSE
                uiTxFrameCount := uiTxFrameCount + 1;
                (* Compute time for UART to shift all bytes out:
                   bits_per_byte=10 (8N1), result in ms, +5 ms guard *)
                dwTxTimeMs := UDINT_TO_DWORD(
                    BYTE_TO_UDINT(byTxLen) * 10_000
                    / DWORD_TO_UDINT(dwBaudRate)) + 5;
                tTxCalc := DWORD_TO_TIME(dwTxTimeMs);
                tStateTimer(IN := FALSE);
                tStateTimer(IN := TRUE, PT := tTxCalc);
                eState := E_INU_DriverState.TX_WAIT;
            END_IF
        END_IF

    (* -------------------------------------------------------- *)
    E_INU_DriverState.TX_WAIT:
        (* Wait for UART shift register to empty *)
        tStateTimer(IN := TRUE);
        IF tStateTimer.Q THEN
            tStateTimer(IN := FALSE);
            eState := E_INU_DriverState.TURNAROUND;
        END_IF

    (* -------------------------------------------------------- *)
    E_INU_DriverState.TURNAROUND:
        (* Release RS-485 bus and let it settle before receiving *)
        IF bStateEntry THEN
            bTxEnable := FALSE;
            SysMemSet(pDest := ADR(abyRxBuf), uiValue := 0, uiCount := 64);
            byRxLen := 0;
            tStateTimer(IN := FALSE);
            tStateTimer(IN := TRUE, PT := tTurnaround);
        END_IF
        tStateTimer(IN := TRUE);
        IF tStateTimer.Q THEN
            tStateTimer(IN := FALSE);
            tRxTimer(IN := FALSE);
            tRxTimer(IN := TRUE, PT := tRxTimeout);
            eState := E_INU_DriverState.RX_WAIT;
        END_IF

    (* -------------------------------------------------------- *)
    E_INU_DriverState.RX_WAIT:
        tRxTimer(IN := TRUE);

        (* Non-blocking byte-by-byte read; limit iterations per scan *)
        FOR iRxLoop := 0 TO GVL_INU.INU_MAX_FRAME_LEN - 1 DO
            dwRxRead := SysComRead(
                hCom      := hCom,
                pbyBuffer := ADR(byRxByte),
                ulSize    := 1,
                ulTimeout := 0,
                pResult   := ADR(eComResult));

            IF dwRxRead > 0 THEN
                IF INT_TO_BYTE(byRxLen) < 64 THEN
                    abyRxBuf[byRxLen] := byRxByte;
                    byRxLen := byRxLen + 1;
                END_IF
            ELSE
                EXIT;
            END_IF
        END_FOR

        (* ====================================================
           TODO – replace the frame-end detection below with
           the correct termination condition from the INU spec.

           Option A  (fixed-length response):
             IF byRxLen >= ExpectedLen THEN → RX_PARSE

           Option B  (EOT-terminated):
             IF byRxLen > 0 AND abyRxBuf[byRxLen-1] = GVL_INU.INU_EOT THEN → RX_PARSE

           Option C  (length field inside frame):
             Decode length from header bytes once INU_HDR_LEN
             bytes have been received, then wait for full frame.
           ==================================================== *)

        (* Placeholder: treat EOT byte as frame end *)
        IF byRxLen > 0 AND abyRxBuf[byRxLen - 1] = GVL_INU.INU_EOT THEN
            tRxTimer(IN := FALSE);
            eState := E_INU_DriverState.RX_PARSE;
        ELSIF tRxTimer.Q THEN
            tRxTimer(IN := FALSE);
            eState := E_INU_DriverState.RETRY;
        END_IF

    (* -------------------------------------------------------- *)
    E_INU_DriverState.RX_PARSE:
        (* Save raw frame for diagnostics *)
        aResults[iCurrentSlot].byRawFrameLen := byRxLen;
        SysMemCpy(
            pDest  := ADR(aResults[iCurrentSlot].abyRawFrame),
            pSrc   := ADR(abyRxBuf),
            uiCount := BYTE_TO_UDINT(byRxLen));

        (* Call response-parser METHOD *)
        bParseOk := ParseResponse(
            pBuf   := ADR(abyRxBuf),
            byLen  := byRxLen,
            iSlot  := iCurrentSlot);

        IF bParseOk THEN
            eState := E_INU_DriverState.DISPATCH;
        ELSE
            eState := E_INU_DriverState.RETRY;
        END_IF

    (* -------------------------------------------------------- *)
    E_INU_DriverState.DISPATCH:
        aResults[iCurrentSlot].bDataValid    := TRUE;
        aResults[iCurrentSlot].bComError     := FALSE;
        aResults[iCurrentSlot].byRetryCount  := 0;
        aResults[iCurrentSlot].dwPollCount   := aResults[iCurrentSlot].dwPollCount + 1;
        aResults[iCurrentSlot].dwLastPollTick := dwTickCounter;
        uiRxFrameCount := uiRxFrameCount + 1;

        (* Advance scheduler to next slot *)
        IF iNodeCount_priv > 0 THEN
            iSchedulerIdx := (iSchedulerIdx + 1) MOD iNodeCount_priv;
        END_IF
        eState := E_INU_DriverState.IDLE;

    (* -------------------------------------------------------- *)
    E_INU_DriverState.RETRY:
        byRetryCount := byRetryCount + 1;
        aResults[iCurrentSlot].dwErrorCount :=
            aResults[iCurrentSlot].dwErrorCount + 1;
        uiErrorCount := uiErrorCount + 1;

        IF byRetryCount < byMaxRetries THEN
            eState := E_INU_DriverState.BUILD_FRAME;
        ELSE
            aResults[iCurrentSlot].bComError    := TRUE;
            aResults[iCurrentSlot].byRetryCount := byRetryCount;
            IF iNodeCount_priv > 0 THEN
                iSchedulerIdx := (iSchedulerIdx + 1) MOD iNodeCount_priv;
            END_IF
            eState := E_INU_DriverState.IDLE;
        END_IF

    (* -------------------------------------------------------- *)
    E_INU_DriverState.COM_ERROR:
        bReady    := FALSE;
        bError    := TRUE;
        bTxEnable := FALSE;
        (* Stay here until operator cycles bEnable *)
        (* bEnablePrev edge check at top of body will move to DISABLED *)

    ELSE
        eState := E_INU_DriverState.DISABLED;

END_CASE
