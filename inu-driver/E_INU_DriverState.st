(* ============================================================
   E_INU_DriverState.st
   State enumeration for the FB_INU_Driver main state machine.

   Transition diagram:
     DISABLED → INIT → IDLE → BUILD_FRAME → TX_ENABLE → TX_SEND
       → TX_WAIT → TURNAROUND → RX_WAIT → RX_PARSE → DISPATCH → IDLE
       └─ (on error) → RETRY → BUILD_FRAME (retry) or IDLE (give up)
       └─ (fatal COM error) → COM_ERROR
   ============================================================ *)

TYPE E_INU_DriverState :
(
    DISABLED    := 0,   (* bEnable = FALSE; port closed              *)
    INIT        := 1,   (* opening and configuring COM port          *)
    IDLE        := 2,   (* ready; waiting for next device poll slot  *)
    BUILD_FRAME := 3,   (* assembling TX request bytes               *)
    TX_ENABLE   := 4,   (* asserting RS-485 DE/RE; pre-TX delay      *)
    TX_SEND     := 5,   (* writing frame bytes to SysComWrite        *)
    TX_WAIT     := 6,   (* waiting for UART to shift all bytes out   *)
    TURNAROUND  := 7,   (* deasserting DE/RE; bus-turnaround delay   *)
    RX_WAIT     := 8,   (* reading response; watching for frame end  *)
    RX_PARSE    := 9,   (* validating checksum; parsing payload      *)
    DISPATCH    := 10,  (* writing parsed data to result buffer      *)
    RETRY       := 11,  (* incrementing retry counter; deciding      *)
    COM_ERROR   := 12   (* fatal port error; requires bEnable cycle  *)
);
END_TYPE
