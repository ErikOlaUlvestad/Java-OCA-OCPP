(* ============================================================
   PRG_INU_Example.st
   Three-node usage example: one i30 Analog, one 2000 Analog,
   one Digital card on a single RS-485 bus.

   Place in a cyclic task (e.g. 10 ms).
   Call fbDriver FIRST, then FB_INU_Device instances.

   Hardware mapping (Saia PCD3.M6893):
     Wire fbDriver.bTxEnable to the DE/RE digital output of the
     RS-485 transceiver (PCD7.F120 terminal pin 6).
     Example:
       GVL_IO.bRS485_TxEn := fbDriver.bTxEnable;
   ============================================================ *)

PROGRAM PRG_INU_Main
VAR
    (* One driver per RS-485 bus *)
    fbDriver        : FB_INU_Driver;

    (* i30 Analog card, node address 1 — 8 AO + 8 AI *)
    fbAHU_01        : FB_INU_Device;

    (* 2000 Analog card, node address 2 — 4 AO + 8 AI *)
    fbAHU_02        : FB_INU_Device;

    (* Digital card (i30 or 2000), node address 3 — 16 DO + 16 DI + pulse counters *)
    fbDIG_01        : FB_INU_Device;

    (* Example application variables *)
    rSupplyTemp_01  : REAL;   (* °C, AHU-01 supply air temperature   *)
    rValveCmd_01    : REAL;   (* %, valve setpoint for AHU-01        *)
    bFanRun_01      : BOOL;   (* run command to DIG-01 DO channel 1  *)
    bFrostAlarm_01  : BOOL;   (* frost alarm from DIG-01 DI channel 1 *)
END_VAR

(* ============================================================
   Driver — must be called first
   ============================================================ *)
fbDriver(
    bEnable      := TRUE,
    sComPort     := 'COM1',           (* confirm port for PCD3 hardware *)
    dwBaudRate   := 19200,            (* spec: 19200                    *)
    byDataBits   := 8,
    byStopBits   := 1,
    byParity     := 0,                (* None                           *)
    tRxTimeout   := T#500MS,
    tTurnaround  := T#5MS,
    byMaxRetries := 3);

(* Map RS-485 TX-enable to hardware *)
(* GVL_IO.bRS485_TxEn := fbDriver.bTxEnable; *)

(* ============================================================
   i30 Analog card — address 1
   AO: raw 0-1000 = 0-10 V / 0-20 mA
   AI: raw 0-4000; for NTC temp: °C = raw × 0.05 − 50
   ============================================================ *)
fbAHU_01(
    bEnable      := fbDriver.bReady,
    pDriver      := ADR(fbDriver),
    byNodeAddr   := 1,
    eCardType    := E_INU_CardType.I30_ANALOG,
    tPollCycle   := T#2S,
    (* Send valve command: 60 % = 600 raw *)
    aiAO_Set[0]  := 600);

(* Read supply air temperature (NTC sensor on AI channel 0) *)
IF fbAHU_01.bValid THEN
    rSupplyTemp_01 := INT_TO_REAL(fbAHU_01.aiAI_Raw[0])
                      * GVL_INU.INU_TEMP_SCALE
                      + GVL_INU.INU_TEMP_OFFSET;
END_IF

(* ============================================================
   2000 Analog card — address 2
   AO: 4 channels (raw 0-1000), channels [4..7] of aiAO_Set unused
   AI: 8 channels (raw 0-4000)
   ============================================================ *)
fbAHU_02(
    bEnable      := fbDriver.bReady,
    pDriver      := ADR(fbDriver),
    byNodeAddr   := 2,
    eCardType    := E_INU_CardType.C2000_ANALOG,
    tPollCycle   := T#2S,
    aiAO_Set[0]  := REAL_TO_INT(rValveCmd_01 * 10.0));   (* scale 0-100 % → 0-1000 *)

(* ============================================================
   Digital card — address 3
   DO: bitmask in wDO_Set; bit 0 = DO 1
   DI: bitmask in wDI;     bit 0 = DI 1
   Pulse counters: abyPulseCount[0..15], each wraps 0..255
   ============================================================ *)
fbDIG_01(
    bEnable    := fbDriver.bReady,
    pDriver    := ADR(fbDriver),
    byNodeAddr := 3,
    eCardType  := E_INU_CardType.DIGITAL,
    tPollCycle := T#1S,
    wDO_Set    := BOOL_TO_WORD(bFanRun_01));   (* bit 0 = DO 1 = fan run command *)

IF fbDIG_01.bValid THEN
    bFrostAlarm_01 := fbDIG_01.wDI.0;          (* DI channel 1 = bit 0 *)
END_IF

(* ============================================================
   Diagnostics — check per-device comm health
   ============================================================ *)
(* fbAHU_01.bComError  — TRUE if 3 consecutive poll failures *)
(* fbAHU_01.dwPollCount / dwErrorCount — trending            *)
(* fbDriver.uiErrorCount / uiTxFrameCount                    *)
(* fbDriver.eState — current driver state machine state      *)
