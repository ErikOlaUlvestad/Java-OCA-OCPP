(* ============================================================
   GVL_INU.st
   Global constants for the INU serial protocol driver.
   All values confirmed from the INU Kommunikation kort specification.

   Target:  Saia PCD3.M6893 / CODESYS 3.5
   Bus:     RS-485 half-duplex, 19200 8N1
   ============================================================ *)

{attribute 'qualified_only'}
VAR_GLOBAL CONSTANT

    (* --------------------------------------------------------
       Driver sizing
       -------------------------------------------------------- *)
    INU_MAX_DEVICES     : INT  := 16;     (* max nodes per RS-485 bus (spec: 1-16) *)
    INU_MAX_FRAME_LEN   : INT  := 64;     (* raw buffer size; worst-case stuffed i30A
                                             TX = 23 base + 19 extra = 42 bytes max  *)

    (* --------------------------------------------------------
       RS-485 physical layer — confirmed from spec
       -------------------------------------------------------- *)
    INU_BAUD_RATE       : DWORD := 19200;
    INU_DATA_BITS       : BYTE  := 8;
    INU_STOP_BITS       : BYTE  := 1;
    INU_PARITY          : BYTE  := 0;     (* None *)

    (* --------------------------------------------------------
       Timing
       -------------------------------------------------------- *)
    INU_RX_TIMEOUT_DFL  : TIME  := T#500MS;  (* per spec: 500 ms *)
    INU_TURNAROUND_DFL  : TIME  := T#5MS;    (* RS-485 DE assert → TX start *)
    INU_MAX_RETRIES     : BYTE  := 3;

    (* --------------------------------------------------------
       Frame framing bytes — confirmed from spec
       -------------------------------------------------------- *)
    INU_SOF1            : BYTE  := 16#0A;   (* Start Of Frame byte 1            *)
    INU_SOF2            : BYTE  := 16#02;   (* Start Of Frame byte 2            *)
    INU_EOF1            : BYTE  := 16#0A;   (* End Of Frame byte 1              *)
    INU_EOF2            : BYTE  := 16#03;   (* End Of Frame byte 2              *)
    INU_STUFF_BYTE      : BYTE  := 16#0A;   (* this byte is doubled in payload  *)

    (* --------------------------------------------------------
       TX byte-3 address offsets per card type — confirmed from spec
         byte3 = OFFSET + (NodeAddr - 1)   NodeAddr 1..16 → byte3 offset..offset+15
       -------------------------------------------------------- *)
    INU_ADDR_OFS_I30_ANA  : BYTE  := 16#50;  (* i30  Analog:    0x50..0x5F *)
    INU_ADDR_OFS_2000_ANA : BYTE  := 16#30;  (* 2000 Analog:    0x30..0x3F *)
    INU_ADDR_OFS_DIGITAL  : BYTE  := 16#10;  (* i30/2000 Digital: 0x10..0x1F *)

    (* --------------------------------------------------------
       TX byte-4 command / data-count byte — confirmed from spec
       -------------------------------------------------------- *)
    INU_CMD_I30_ANA     : BYTE  := 16#10;   (* 0x10 = 16  → 8 × INT16 AO bytes   *)
    INU_CMD_2000_ANA    : BYTE  := 16#08;   (* 0x08 =  8  → 4 × INT16 AO bytes   *)
    INU_CMD_DIGITAL     : BYTE  := 16#02;   (* 0x02 =  2  → 2 DO bitmask bytes    *)

    (* --------------------------------------------------------
       TX raw payload sizes (bytes 3..checksum, before stuffing)
         = addr(1) + cmd(1) + data + chksum(1)
       -------------------------------------------------------- *)
    INU_TX_RAWPAYLOAD_I30_ANA  : BYTE := 19; (* 1+1+16+1 *)
    INU_TX_RAWPAYLOAD_2000_ANA : BYTE := 11; (* 1+1+8+1  *)
    INU_TX_RAWPAYLOAD_DIGITAL  : BYTE := 5;  (* 1+1+2+1  *)

    (* --------------------------------------------------------
       Expected RX frame lengths AFTER de-stuffing
       -------------------------------------------------------- *)
    INU_RX_LEN_ANALOG   : BYTE  := 23;   (* i30 Analog and 2000 Analog *)
    INU_RX_LEN_DIGITAL  : BYTE  := 27;

    (* --------------------------------------------------------
       Checksum coverage byte counts (0-indexed in de-stuffed frame,
       starting at byte[2] = first byte after SOF1/SOF2)
         checksum = XOR(covered bytes) XOR 0xFF
       -------------------------------------------------------- *)
    INU_CHKSUM_COV_ANALOG  : BYTE := 18;   (* bytes [2..19] in 23-byte RX frame  *)
    INU_CHKSUM_COV_DIGITAL : BYTE := 22;   (* bytes [2..23] in 27-byte RX frame  *)

    (* --------------------------------------------------------
       AO raw value limits (spec: 0-1000 = 0-10 V / 0-20 mA)
       -------------------------------------------------------- *)
    INU_AO_RAW_MIN      : INT   := 0;
    INU_AO_RAW_MAX      : INT   := 1000;

    (* --------------------------------------------------------
       AI raw value range (spec: 0-4000)
       Temperature sensor conversion: raw 0-4000 → -50..+150 °C
         °C = raw × 0.05 − 50.0
       Voltage / current sensors: scale from 0-4000 in application.
       -------------------------------------------------------- *)
    INU_AI_RAW_MAX      : INT   := 4000;
    INU_TEMP_SCALE      : REAL  := 0.05;    (* °C per count                      *)
    INU_TEMP_OFFSET     : REAL  := -50.0;   (* °C at raw = 0                     *)

END_VAR
