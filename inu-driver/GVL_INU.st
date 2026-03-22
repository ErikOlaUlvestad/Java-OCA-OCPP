(* ============================================================
   GVL_INU.st
   Global constants for the INU serial protocol driver.

   Target:  Saia PCD3.M6893 / CODESYS 3.5
   Bus:     RS-485 half-duplex (master = PCD, slaves = INU nodes)

   IMPORTANT – every constant marked TODO must be verified
   against the INU protocol specification before commissioning.
   ============================================================ *)

{attribute 'qualified_only'}
VAR_GLOBAL CONSTANT

    (* --------------------------------------------------------
       Driver sizing
       Adjust before first build if more than 16 nodes are needed.
       -------------------------------------------------------- *)
    INU_MAX_DEVICES     : INT  := 16;     (* max INU nodes per RS-485 bus  *)
    INU_MAX_FRAME_LEN   : INT  := 64;     (* max raw bytes in one frame    *)

    (* --------------------------------------------------------
       RS-485 timing defaults
       Override via FB_INU_Driver inputs at runtime if needed.
       -------------------------------------------------------- *)
    INU_TURNAROUND_DFL  : TIME := T#5MS;  (* DE assert→TX, and TX→RX gate *)
    INU_RX_TIMEOUT_DFL  : TIME := T#500MS;(* max wait for a complete frame *)
    INU_TX_HOLD_DFL     : TIME := T#2MS;  (* pre-TX DE hold time           *)

    (* --------------------------------------------------------
       Retry
       -------------------------------------------------------- *)
    INU_MAX_RETRIES     : BYTE := 3;      (* attempts before marking error *)

    (* ========================================================
       TODO – fill every value below from the INU spec
       ======================================================== *)

    (* Frame delimiter bytes -- TODO: confirm from spec *)
    INU_SOH             : BYTE := 16#01;  (* Start Of Header                *)
    INU_STX             : BYTE := 16#02;  (* Start Of Text (payload start)  *)
    INU_ETX             : BYTE := 16#03;  (* End Of Text                    *)
    INU_EOT             : BYTE := 16#04;  (* End Of Transmission            *)
    INU_ACK             : BYTE := 16#06;  (* Acknowledge                    *)
    INU_NAK             : BYTE := 16#15;  (* Negative Acknowledge           *)

    (* Frame field offsets -- TODO: update from spec *)
    INU_IDX_SOH         : INT  := 0;      (* byte offset of SOH             *)
    INU_IDX_ADDR        : INT  := 1;      (* byte offset of node address    *)
    INU_IDX_CMD         : INT  := 2;      (* byte offset of command         *)
    INU_IDX_DATA        : INT  := 3;      (* byte offset of first data byte *)
    INU_HDR_LEN         : INT  := 3;      (* bytes before data payload      *)
    INU_CHKSUM_SZ       : INT  := 1;      (* checksum field size in bytes   *)
    INU_TAIL_LEN        : INT  := 2;      (* checksum + EOT                 *)

    (* Command codes -- TODO: fill from spec *)
    INU_CMD_READ_ALL    : BYTE := 16#41;  (* 'A' read all process data      *)
    INU_CMD_READ_AI     : BYTE := 16#52;  (* 'R' read analogue inputs       *)
    INU_CMD_WRITE_AO    : BYTE := 16#57;  (* 'W' write analogue setpoints   *)
    INU_CMD_READ_DI     : BYTE := 16#44;  (* 'D' read digital inputs        *)
    INU_CMD_WRITE_DO    : BYTE := 16#4F;  (* 'O' write digital outputs      *)

    (* Broadcast address -- TODO: confirm (0xFF is a common convention) *)
    INU_ADDR_BROADCAST  : BYTE := 16#FF;

    (* Data scaling -- TODO: confirm unit and factor from spec *)
    INU_AI_SCALE        : REAL := 0.1;    (* raw integer * factor → phys.  *)

    (* Checksum type selector (see FB_INU_Driver.CalcChecksum) -- TODO *)
    (* 0 = XOR, 1 = LRC (two's complement sum), 2 = CRC-16 Modbus      *)
    INU_CHKSUM_TYPE     : BYTE := 0;

END_VAR
