(* ============================================================
   METHOD FB_INU_Driver.ParseResponse
   Validate and decode one complete, de-stuffed INU response frame.
   Writes decoded data into aResults[iSlot].

   De-stuffed frame layout (0-indexed):

   ANALOG (23 bytes — both i30 Analog and 2000 Analog):
     [0]     0x0A                SOF byte 1
     [1]     0x02                SOF byte 2
     [2]     (raw AND 0x0F)+1    node address (check against expected)
     [3]     0xXX                status / echo (ignored)
     [4..5]  AI ch.0  INT16 LE   (spec: Analog ingång 1)
     [6..7]  AI ch.1  INT16 LE   (spec: Analog ingång 2)
     [8..9]  AI ch.2  INT16 LE   (spec: Analog ingång 3)
     [10..11] AI ch.3 INT16 LE   (spec: Analog ingång 4)
     [12..13] AI ch.4 INT16 LE   (spec: bytes 13-14, labelled AI 1 again — treated as ch.4)
     [14..15] AI ch.5 INT16 LE
     [16..17] AI ch.6 INT16 LE
     [18..19] AI ch.7 INT16 LE
     [20]    checksum            XOR([2..19]) XOR 0xFF
     [21]    0x0A                EOF byte 1
     [22]    0x03                EOF byte 2

   DIGITAL (27 bytes):
     [0]     0x0A                SOF byte 1
     [1]     0x02                SOF byte 2
     [2]     (raw AND 0x0F)+1    node address
     [3]     0xXX                status (ignored)
     [4]     DI  1-8  bitmask    bit 0 = DI 1
     [5]     DI  9-16 bitmask    bit 0 = DI 9
     [6..21] Pulse counters      byte[6]=DI1 cnt, …, byte[21]=DI16 cnt  (0..255, wraps)
     [22]    unknown             stored in raw frame for future analysis
     [23]    unknown
     [24]    checksum            XOR([2..23]) XOR 0xFF
     [25]    0x0A                EOF byte 1
     [26]    0x03                EOF byte 2

   Returns TRUE on success (data written to aResults[iSlot]).
   Returns FALSE on length mismatch, bad SOF/EOF, wrong address,
   or checksum error — driver will retry.
   ============================================================ *)

METHOD ParseResponse : BOOL
VAR_INPUT
    pBuf    : POINTER TO BYTE;   (* de-stuffed RX bytes                  *)
    byLen   : BYTE;              (* number of de-stuffed bytes           *)
    iSlot   : INT;               (* result-buffer slot to write into     *)
END_VAR
VAR
    byExpLen    : BYTE;
    byChkCov    : BYTE;          (* checksum coverage byte count         *)
    byChkIdx    : BYTE;          (* 0-indexed position of chksum byte    *)
    byExpChk    : BYTE;
    byRxAddr    : BYTE;
    pChkStart   : POINTER TO BYTE;
    ch          : INT;
    ofs         : INT;
    wRaw        : WORD;
END_VAR

(* Guard *)
IF pBuf = 0 OR iSlot < 0 OR iSlot >= GVL_INU.INU_MAX_DEVICES THEN
    ParseResponse := FALSE;
    RETURN;
END_IF

CASE aeCardType[iSlot] OF

    (* ======================================================== *)
    E_INU_CardType.I30_ANALOG,
    E_INU_CardType.C2000_ANALOG:

        byExpLen  := GVL_INU.INU_RX_LEN_ANALOG;   (* 23 *)
        byChkCov  := GVL_INU.INU_CHKSUM_COV_ANALOG; (* 18 *)
        byChkIdx  := 20;

        (* Length *)
        IF byLen <> byExpLen THEN
            ParseResponse := FALSE; RETURN;
        END_IF

        (* SOF / EOF *)
        IF pBuf[0] <> 16#0A OR pBuf[1] <> 16#02
        OR pBuf[21] <> 16#0A OR pBuf[22] <> 16#03 THEN
            ParseResponse := FALSE; RETURN;
        END_IF

        (* Address: spec says (byte[2] AND 0x0F) + 1 = node address *)
        byRxAddr := (pBuf[2] AND 16#0F) + 1;
        IF byRxAddr <> abyNodeAddr[iSlot] THEN
            ParseResponse := FALSE; RETURN;
        END_IF

        (* Checksum: XOR of pBuf[2..19] XOR 0xFF *)
        pChkStart := pBuf + 2;
        byExpChk  := CalcChecksum(pBuf := pChkStart, byLen := byChkCov);
        IF byExpChk <> pBuf[byChkIdx] THEN
            ParseResponse := FALSE; RETURN;
        END_IF

        (* Extract all 8 AI channels (INT16 little-endian, raw 0..4000) *)
        (* ch 0..3 = spec bytes 5-12; ch 4..7 = spec bytes 13-20        *)
        FOR ch := 0 TO 7 DO
            ofs  := 4 + ch * 2;   (* byte[4],[6],[8],[10],[12],[14],[16],[18] *)
            wRaw := BYTE_TO_WORD(pBuf[ofs]) OR SHL(BYTE_TO_WORD(pBuf[ofs + 1]), 8);
            aResults[iSlot].aiAI_Raw[ch] := WORD_TO_INT(wRaw);
        END_FOR

        ParseResponse := TRUE;

    (* ======================================================== *)
    E_INU_CardType.DIGITAL:

        byExpLen  := GVL_INU.INU_RX_LEN_DIGITAL;     (* 27 *)
        byChkCov  := GVL_INU.INU_CHKSUM_COV_DIGITAL;  (* 22 *)
        byChkIdx  := 24;

        IF byLen <> byExpLen THEN
            ParseResponse := FALSE; RETURN;
        END_IF

        IF pBuf[0] <> 16#0A OR pBuf[1] <> 16#02
        OR pBuf[25] <> 16#0A OR pBuf[26] <> 16#03 THEN
            ParseResponse := FALSE; RETURN;
        END_IF

        byRxAddr := (pBuf[2] AND 16#0F) + 1;
        IF byRxAddr <> abyNodeAddr[iSlot] THEN
            ParseResponse := FALSE; RETURN;
        END_IF

        pChkStart := pBuf + 2;
        byExpChk  := CalcChecksum(pBuf := pChkStart, byLen := byChkCov);
        IF byExpChk <> pBuf[byChkIdx] THEN
            ParseResponse := FALSE; RETURN;
        END_IF

        (* DI bitmask: [4] = DI 1-8,  [5] = DI 9-16 *)
        aResults[iSlot].wDI :=
            BYTE_TO_WORD(pBuf[4]) OR SHL(BYTE_TO_WORD(pBuf[5]), 8);

        (* Pulse counters: [6..21] = DI channels 1..16 *)
        FOR ch := 0 TO 15 DO
            aResults[iSlot].abyPulseCount[ch] := pBuf[6 + ch];
        END_FOR

        (* Bytes [22],[23] = unknown; stored in abyRawFrame for analysis *)

        ParseResponse := TRUE;

    ELSE
        ParseResponse := FALSE;

END_CASE
