(* ============================================================
   PRG_INU_Example.st
   Usage example — INU driver for one RS-485 bus with three nodes.

   Place in a cyclic task (e.g. 10 ms).
   Call fbDriver FIRST, then all FB_INU_Device instances.

   Hardware wiring note (Saia PCD3.M6893):
     Wire fbDriver.bTxEnable to the DE/RE digital output that
     drives the RS-485 transceiver half-duplex enable pin.
     Example (PCD7.F120 on slot 0, output channel 0):
       GVL_IO.bRS485_TxEn := fbDriver.bTxEnable;
   ============================================================ *)

PROGRAM PRG_INU_Main
VAR
    (* ---- One driver per RS-485 bus ---- *)
    fbDriver        : FB_INU_Driver;

    (* ---- One instance per INU node ---- *)
    fbINU_AHU01     : FB_INU_Device;    (* Air-handling unit 01, address 1   *)
    fbINU_AHU02     : FB_INU_Device;    (* Air-handling unit 02, address 2   *)
    fbINU_FCU01     : FB_INU_Device;    (* Fan-coil unit 01,     address 3   *)
END_VAR

(* ============================================================
   Driver — call every scan, before device instances
   ============================================================ *)
fbDriver(
    bEnable     := TRUE,
    sComPort    := 'COM1',      (* TODO: confirm port name on PCD3 *)
    dwBaudRate  := 9600,        (* TODO: confirm baud rate from spec *)
    byDataBits  := 8,
    byStopBits  := 1,
    byParity    := 0,           (* 0=None  1=Odd  2=Even *)
    tRxTimeout  := T#500MS,
    tTurnaround := T#5MS,
    byMaxRetries := 3);

(* Wire RS-485 TX-enable to hardware digital output *)
(* GVL_IO.bRS485_TxEn := fbDriver.bTxEnable; *)

(* ============================================================
   Device instances
   ============================================================ *)
fbINU_AHU01(
    bEnable     := fbDriver.bReady,
    pDriver     := ADR(fbDriver),
    byNodeAddr  := 1,
    tPollCycle  := T#2S);

fbINU_AHU02(
    bEnable     := fbDriver.bReady,
    pDriver     := ADR(fbDriver),
    byNodeAddr  := 2,
    tPollCycle  := T#2S);

fbINU_FCU01(
    bEnable     := fbDriver.bReady,
    pDriver     := ADR(fbDriver),
    byNodeAddr  := 3,
    tPollCycle  := T#5S);

(* ============================================================
   Application access examples (read)

   fbINU_AHU01.bValid          -- TRUE when data is fresh
   fbINU_AHU01.bComError       -- TRUE when bus fault
   fbINU_AHU01.arAI[0]         -- TODO: e.g. supply air temperature (°C)
   fbINU_AHU01.arAI[1]         -- TODO: e.g. return air temperature (°C)
   fbINU_AHU01.wDI             -- TODO: alarm / status bitmask
   fbINU_AHU01.arAO[0]         -- TODO: last known valve position (%)
   fbINU_AHU01.dwPollCount     -- diagnostic: number of successful polls
   fbINU_AHU01.dwErrorCount    -- diagnostic: number of failed polls

   Application access examples (write — TODO: enable after spec)

   fbINU_AHU01.arAO_Set[0] := 75.0;  (* valve setpoint 75 % *)
   fbINU_AHU01.bWriteAO    := TRUE;   (* pulse to trigger write *)
   ============================================================ *)
