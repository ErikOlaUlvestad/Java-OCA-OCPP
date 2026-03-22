(* ============================================================
   METHOD FB_INU_Driver.CalcChecksum
   Compute the frame checksum over bytes pBuf[0..byLen-1].

   Returns : computed checksum byte (or low byte of CRC-16)
             High byte of CRC-16 is written to pHighByte^ when
             GVL_INU.INU_CHKSUM_TYPE = 2 and pHighByte <> 0.

   *** THIS IS A SKELETON STUB — fill in from the INU spec ***

   Likely candidates for older Scandinavian BAS protocols:
     Type 0  XOR of all covered bytes
     Type 1  LRC  (two's complement of byte sum, i.e. 0x100 - (sum MOD 0x100))
     Type 2  CRC-16/Modbus (polynomial 0x8005, init 0xFFFF)

   Set GVL_INU.INU_CHKSUM_TYPE to match the spec.
   ============================================================ *)

METHOD CalcChecksum : BYTE
VAR_INPUT
    pBuf       : POINTER TO BYTE;   (* pointer to start of covered data     *)
    byLen      : BYTE;              (* number of bytes to cover             *)
    pHighByte  : POINTER TO BYTE;   (* optional: receives CRC high byte     *)
END_VAR
VAR
    i          : BYTE;
    byAcc      : BYTE   := 0;
    wCRC       : WORD   := 16#FFFF;
    byBit      : BYTE;
END_VAR

IF pBuf = 0 OR byLen = 0 THEN
    CalcChecksum := 0;
    RETURN;
END_IF

CASE GVL_INU.INU_CHKSUM_TYPE OF

    (* ---- Type 0 : XOR of all covered bytes ---- *)
    0:
        FOR i := 0 TO byLen - 1 DO
            byAcc := byAcc XOR pBuf[i];
        END_FOR
        CalcChecksum := byAcc;

    (* ---- Type 1 : LRC (two's complement sum) ---- *)
    1:
        FOR i := 0 TO byLen - 1 DO
            byAcc := byAcc + pBuf[i];
        END_FOR
        CalcChecksum := WORD_TO_BYTE((16#100 - BYTE_TO_WORD(byAcc)) AND 16#FF);

    (* ---- Type 2 : CRC-16 / Modbus ---- *)
    (* TODO: verify polynomial and init value against INU spec *)
    2:
        wCRC := 16#FFFF;
        FOR i := 0 TO byLen - 1 DO
            wCRC := wCRC XOR BYTE_TO_WORD(pBuf[i]);
            FOR byBit := 0 TO 7 DO
                IF wCRC AND 16#0001 <> 0 THEN
                    wCRC := SHR(wCRC, 1) XOR 16#A001;
                ELSE
                    wCRC := SHR(wCRC, 1);
                END_IF
            END_FOR
        END_FOR
        CalcChecksum := WORD_TO_BYTE(wCRC AND 16#00FF);   (* low byte *)
        IF pHighByte <> 0 THEN
            pHighByte^ := WORD_TO_BYTE(SHR(wCRC, 8));     (* high byte *)
        END_IF

    ELSE
        (* ====================================================
           TODO – add custom checksum algorithm here if the INU
                  spec uses something other than XOR, LRC, or CRC-16.
           ==================================================== *)
        CalcChecksum := 0;

END_CASE
