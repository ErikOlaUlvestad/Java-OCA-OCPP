(* ============================================================
   FB_INU_Driver.st
   INU serial protocol driver — singleton, one per RS-485 bus.

   Call once per scan cycle BEFORE any FB_INU_Device instances.

   Library dependencies:
     SysComPort  (SysCom.library)   — COM port open/read/write
     SysMemory   (SysMemory.library)— SysMemCpy / SysMemSet
     Standard                       — TON

   RS-485 wiring note:
     bTxEnable output MUST be wired to the DE/RE pin of the
     RS-485 transceiver (e.g. PCD7.F120 terminal pin 6).
     HIGH = transmit, LOW = receive.

   Protocol overview:
     • Every exchange is master-initiated (PCD = master).
     • TX frame: SOF(0A 02) + stuffed payload + EOF(0A 03)
       — payload bytes containing 0x0A are doubled before sending
     • RX frame: same structure; de-stuff before parsing
     • EOF detection: 0x0A 0x03 is unambiguous end-of-frame in raw
       stream because 0x0A in payload is always doubled to 0x0A 0x0A
   ============================================================ *)

FUNCTION_BLOCK FB_INU_Driver

VAR_INPUT
    bEnable         : BOOL;
    sComPort        : STRING  := 'COM1';
    dwBaudRate      : DWORD   := GVL_INU.INU_BAUD_RATE;   (* 19200 *)
    byDataBits      : BYTE    := GVL_INU.INU_DATA_BITS;   (* 8    *)
    byStopBits      : BYTE    := GVL_INU.INU_STOP_BITS;   (* 1    *)
    byParity        : BYTE    := GVL_INU.INU_PARITY;      (* None *)
    tRxTimeout      : TIME    := GVL_INU.INU_RX_TIMEOUT_DFL;
    tTurnaround     : TIME    := GVL_INU.INU_TURNAROUND_DFL;
    byMaxRetries    : BYTE    := GVL_INU.INU_MAX_RETRIES;
END_VAR

VAR_OUTPUT
    bReady          : BOOL;
    bError          : BOOL;
    dwErrorCode     : DWORD;
    bTxEnable       : BOOL;    (* RS-485 DE/RE — wire to digital output *)

    eState          : E_INU_DriverState;
    uiTxFrameCount  : UINT;
    uiRxFrameCount  : UINT;
    uiErrorCount    : UINT;
    iActiveSlot     : INT;
    iNodeCount      : INT;
END_VAR

VAR
    (* SysComPort *)
    hCom            : DWORD;   (* RTS_IEC_HANDLE *)
    ComSettings     : COM_Settings;
    eComResult      : UDINT;   (* RTS_IEC_RESULT *)
    bPortOpen       : BOOL;

    (* State machine *)
    eStatePrev      : E_INU_DriverState;
    bStateEntry     : BOOL;
    tStateTimer     : TON;
    tRxTimer        : TON;
    dwTickCounter   : DWORD;

    (* TX *)
    abyTxBuf        : ARRAY[0..63] OF BYTE;
    byTxLen         : BYTE;
    dwTxWritten     : UDINT;
    tTxCalc         : TIME;
    dwTxTimeMs      : DWORD;

    (* RX raw *)
    abyRxBuf        : ARRAY[0..63] OF BYTE;
    byRxLen         : BYTE;
    byRxByte        : BYTE;
    dwRxRead        : UDINT;
    iRxLoop         : INT;

    (* RX de-stuffed — written by DeStuffRxBuffer, read by ParseResponse *)
    abyRxDestuffed  : ARRAY[0..63] OF BYTE;
    byRxDestuffLen  : BYTE;

    bParseOk        : BOOL;

    (* Scheduler *)
    iSchedulerIdx   : INT;
    byCurrentAddr   : BYTE;
    iCurrentSlot    : INT;
    byRetryCount    : BYTE;

    (* Registered device table *)
    abyNodeAddr     : ARRAY[0..15] OF BYTE;
    aeCardType      : ARRAY[0..15] OF E_INU_CardType;
    abNodeActive    : ARRAY[0..15] OF BOOL;
    iNodeCount_priv : INT;

    (* Result + command buffers — shared with FB_INU_Device via pointer *)
    aResults        : ARRAY[0..15] OF DUT_INU_NodeResult;

    bEnablePrev     : BOOL;
END_VAR

(* ============================================================
   MAIN CYCLIC BODY
   ============================================================ *)

dwTickCounter := dwTickCounter + 1;
iNodeCount    := iNodeCount_priv;

bStateEntry := (eState <> eStatePrev);
eStatePrev  := eState;

IF bEnablePrev AND NOT bEnable THEN
    eState := E_INU_DriverState.DISABLED;
END_IF
bEnablePrev := bEnable;

CASE eState OF

    (* -------------------------------------------------------- *)
    E_INU_DriverState.DISABLED:
        bReady    := FALSE;
        bTxEnable := FALSE;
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
            ComSettings.ulBaudrate := dwBaudRate;
            ComSettings.byDataBits := byDataBits;
            ComSettings.byStopBits := byStopBits;
            ComSettings.byParity   := byParity;
            ComSettings.ulTimeout  := 0;  (* non-blocking reads *)

            hCom := SysComOpen(szPort := sComPort, pResult := ADR(eComResult));
            IF eComResult = UDINT#0 THEN   (* ERR_OK *)
                eComResult := SysComSetSettings(
                    hCom      := hCom,
                    pSettings := ADR(ComSettings),
                    pResult   := ADR(eComResult));
                bPortOpen     := TRUE;
                bError        := FALSE;
                dwErrorCode   := 0;
                iSchedulerIdx := 0;
                byRetryCount  := 0;
                eState        := E_INU_DriverState.IDLE;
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
            eState := E_INU_DriverState.DISABLED; RETURN;
        END_IF
        iCurrentSlot := FindNextPollSlot();
        IF iCurrentSlot >= 0 THEN
            byCurrentAddr := abyNodeAddr[iCurrentSlot];
            iActiveSlot   := iCurrentSlot;
            byRetryCount  := 0;
            eState        := E_INU_DriverState.BUILD_FRAME;
        END_IF

    (* -------------------------------------------------------- *)
    E_INU_DriverState.BUILD_FRAME:
        SysMemSet(pDest := ADR(abyTxBuf), uiValue := 0, uiCount := 64);
        byTxLen := 0;

        bParseOk := BuildPollFrame(
            byAddr    := byCurrentAddr,
            eCardType := aeCardType[iCurrentSlot],
            pBuf      := ADR(abyTxBuf),
            pLen      := ADR(byTxLen));

        eState := SEL(bParseOk,
                      E_INU_DriverState.RETRY,
                      E_INU_DriverState.TX_ENABLE);

    (* -------------------------------------------------------- *)
    E_INU_DriverState.TX_ENABLE:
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
                (* Time for UART to shift all bytes out: 10 bits/byte at baud rate *)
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
        tStateTimer(IN := TRUE);
        IF tStateTimer.Q THEN
            tStateTimer(IN := FALSE);
            eState := E_INU_DriverState.TURNAROUND;
        END_IF

    (* -------------------------------------------------------- *)
    E_INU_DriverState.TURNAROUND:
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

        (* Non-blocking byte accumulation — limit per scan to avoid
           blocking; at 19200 baud max ~19 bytes/ms arrive            *)
        FOR iRxLoop := 0 TO GVL_INU.INU_MAX_FRAME_LEN - 1 DO
            dwRxRead := SysComRead(
                hCom      := hCom,
                pbyBuffer := ADR(byRxByte),
                ulSize    := 1,
                ulTimeout := 0,
                pResult   := ADR(eComResult));
            IF dwRxRead > 0 THEN
                IF INT(byRxLen) < GVL_INU.INU_MAX_FRAME_LEN - 1 THEN
                    abyRxBuf[byRxLen] := byRxByte;
                    byRxLen := byRxLen + 1;
                END_IF
            ELSE
                EXIT;
            END_IF
        END_FOR

        (* Frame end detection: 0x0A 0x03 is unambiguous EOF marker
           (0x0A in payload is always doubled, so 0x0A 0x03 only
           occurs as the genuine footer)                              *)
        IF     byRxLen >= 4
           AND abyRxBuf[byRxLen - 2] = 16#0A
           AND abyRxBuf[byRxLen - 1] = 16#03 THEN
            tRxTimer(IN := FALSE);
            eState := E_INU_DriverState.RX_PARSE;
        ELSIF tRxTimer.Q THEN
            tRxTimer(IN := FALSE);
            eState := E_INU_DriverState.RETRY;
        END_IF

    (* -------------------------------------------------------- *)
    E_INU_DriverState.RX_PARSE:
        (* Store raw bytes for diagnostics *)
        aResults[iCurrentSlot].byRawFrameLen := byRxLen;
        SysMemCpy(
            pDest   := ADR(aResults[iCurrentSlot].abyRawFrame),
            pSrc    := ADR(abyRxBuf),
            uiCount := BYTE_TO_UDINT(byRxLen));

        (* Remove stuffing, then validate and decode *)
        SysMemSet(pDest := ADR(abyRxDestuffed), uiValue := 0, uiCount := 64);
        byRxDestuffLen := 0;
        DeStuffRxBuffer();

        bParseOk := ParseResponse(
            pBuf  := ADR(abyRxDestuffed),
            byLen := byRxDestuffLen,
            iSlot := iCurrentSlot);

        eState := SEL(bParseOk,
                      E_INU_DriverState.RETRY,
                      E_INU_DriverState.DISPATCH);

    (* -------------------------------------------------------- *)
    E_INU_DriverState.DISPATCH:
        aResults[iCurrentSlot].bDataValid    := TRUE;
        aResults[iCurrentSlot].bComError     := FALSE;
        aResults[iCurrentSlot].byRetryCount  := 0;
        aResults[iCurrentSlot].dwPollCount   := aResults[iCurrentSlot].dwPollCount + 1;
        aResults[iCurrentSlot].dwLastPollTick := dwTickCounter;
        uiRxFrameCount := uiRxFrameCount + 1;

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
        (* Stay here; bEnablePrev edge detection at top transitions to DISABLED *)

    ELSE
        eState := E_INU_DriverState.DISABLED;

END_CASE
