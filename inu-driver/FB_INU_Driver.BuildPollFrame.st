(* ============================================================
   METHOD FB_INU_Driver.BuildPollFrame
   Assemble the TX wire frame for one poll/write cycle.

   Protocol overview (all card types):
     Wire frame = SOF(0A 02) + STUFFED_PAYLOAD + EOF(0A 03)
     Stuffing:  every 0x0A byte in the payload is doubled.
     Payload   = [addr_byte] [cmd_byte] [data...] [checksum]
     Checksum  = XOR(all payload bytes before checksum) XOR 0xFF

   AO/DO command values are read from aResults[iCurrentSlot]
   which FB_INU_Device updates every scan.

   Returns TRUE on success, FALSE on UNKNOWN card type.
   ============================================================ *)

METHOD BuildPollFrame : BOOL
VAR_INPUT
    byAddr    : BYTE;               (* node address 1..16                *)
    eCardType : E_INU_CardType;     (* determines frame structure        *)
    pBuf      : POINTER TO BYTE;    (* destination: caller TX buffer     *)
    pLen      : POINTER TO BYTE;    (* destination: caller length var    *)
END_VAR
VAR
    abyRaw    : ARRAY[0..31] OF BYTE;  (* raw payload, before stuffing   *)
    byRawLen  : BYTE;                  (* raw payload length incl. chksum*)
    ch        : INT;
    i         : INT;
    byOut     : BYTE;                  (* running index into pBuf        *)
    wTemp     : WORD;
    iClamped  : INT;
END_VAR

IF pBuf = 0 OR pLen = 0 THEN
    BuildPollFrame := FALSE;
    RETURN;
END_IF

(* ============================================================
   Build raw payload (byte3..checksum, no stuffing yet)
   ============================================================ *)
CASE eCardType OF

    (* ---- i30 Analog ----------------------------------------
       TX: 8 AO channels × INT16 little-endian, raw 0-1000
       byte3 = 0x50 + (addr-1),  byte4 = 0x10,  data = 16 bytes
       checksum covers bytes [0..17] in abyRaw (= spec bytes 3..20)
       -------------------------------------------------------- *)
    E_INU_CardType.I30_ANALOG:
        abyRaw[0] := GVL_INU.INU_ADDR_OFS_I30_ANA + byAddr - 1;
        abyRaw[1] := GVL_INU.INU_CMD_I30_ANA;
        FOR ch := 0 TO 7 DO
            iClamped := MAX(GVL_INU.INU_AO_RAW_MIN,
                            MIN(GVL_INU.INU_AO_RAW_MAX,
                                aResults[iCurrentSlot].aiAO_Cmd[ch]));
            wTemp := INT_TO_WORD(iClamped);
            abyRaw[2 + ch * 2]     := WORD_TO_BYTE(wTemp AND 16#00FF);   (* LSB *)
            abyRaw[2 + ch * 2 + 1] := WORD_TO_BYTE(SHR(wTemp, 8));       (* MSB *)
        END_FOR
        abyRaw[18] := CalcChecksum(pBuf := ADR(abyRaw[0]), byLen := 18);
        byRawLen   := GVL_INU.INU_TX_RAWPAYLOAD_I30_ANA;   (* 19 *)

    (* ---- 2000 Analog ---------------------------------------
       TX: 4 AO channels × INT16 little-endian, raw 0-1000
       byte3 = 0x30 + (addr-1),  byte4 = 0x08,  data = 8 bytes
       checksum covers bytes [0..9] in abyRaw (= spec bytes 3..12)
       -------------------------------------------------------- *)
    E_INU_CardType.C2000_ANALOG:
        abyRaw[0] := GVL_INU.INU_ADDR_OFS_2000_ANA + byAddr - 1;
        abyRaw[1] := GVL_INU.INU_CMD_2000_ANA;
        FOR ch := 0 TO 3 DO
            iClamped := MAX(GVL_INU.INU_AO_RAW_MIN,
                            MIN(GVL_INU.INU_AO_RAW_MAX,
                                aResults[iCurrentSlot].aiAO_Cmd[ch]));
            wTemp := INT_TO_WORD(iClamped);
            abyRaw[2 + ch * 2]     := WORD_TO_BYTE(wTemp AND 16#00FF);
            abyRaw[2 + ch * 2 + 1] := WORD_TO_BYTE(SHR(wTemp, 8));
        END_FOR
        abyRaw[10] := CalcChecksum(pBuf := ADR(abyRaw[0]), byLen := 10);
        byRawLen   := GVL_INU.INU_TX_RAWPAYLOAD_2000_ANA;  (* 11 *)

    (* ---- Digital (i30 and 2000 share identical framing) ----
       TX: 2 DO bitmask bytes (DO 1-8, DO 9-16)
       byte3 = 0x10 + (addr-1),  byte4 = 0x02,  data = 2 bytes
       checksum covers bytes [0..3] in abyRaw (= spec bytes 3..6)
       -------------------------------------------------------- *)
    E_INU_CardType.DIGITAL:
        abyRaw[0] := GVL_INU.INU_ADDR_OFS_DIGITAL + byAddr - 1;
        abyRaw[1] := GVL_INU.INU_CMD_DIGITAL;
        abyRaw[2] := WORD_TO_BYTE(aResults[iCurrentSlot].wDO_Cmd AND 16#00FF);  (* DO 1-8  *)
        abyRaw[3] := WORD_TO_BYTE(SHR(aResults[iCurrentSlot].wDO_Cmd, 8));      (* DO 9-16 *)
        abyRaw[4] := CalcChecksum(pBuf := ADR(abyRaw[0]), byLen := 4);
        byRawLen  := GVL_INU.INU_TX_RAWPAYLOAD_DIGITAL;    (* 5 *)

    ELSE
        BuildPollFrame := FALSE;
        RETURN;

END_CASE

(* ============================================================
   Build wire frame: SOF + stuffed payload + EOF
   Stuffing rule: if abyRaw[i] = 0x0A → write 0x0A 0x0A in output
   The SOF (0x0A 0x02) and EOF (0x0A 0x03) are never stuffed.
   ============================================================ *)
pBuf[0] := GVL_INU.INU_SOF1;   (* 0x0A *)
pBuf[1] := GVL_INU.INU_SOF2;   (* 0x02 *)
byOut   := 2;

FOR i := 0 TO INT(byRawLen) - 1 DO
    pBuf[byOut] := abyRaw[i];
    byOut := byOut + 1;
    IF abyRaw[i] = GVL_INU.INU_STUFF_BYTE THEN
        pBuf[byOut] := GVL_INU.INU_STUFF_BYTE;  (* insert extra 0x0A *)
        byOut := byOut + 1;
    END_IF
END_FOR

pBuf[byOut]     := GVL_INU.INU_EOF1;  (* 0x0A *)
pBuf[byOut + 1] := GVL_INU.INU_EOF2;  (* 0x03 *)
pLen^            := byOut + 2;

BuildPollFrame := TRUE;
