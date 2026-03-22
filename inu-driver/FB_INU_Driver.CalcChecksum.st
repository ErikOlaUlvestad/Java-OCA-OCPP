(* ============================================================
   METHOD FB_INU_Driver.CalcChecksum
   INU checksum: XOR of all covered bytes, then XOR 0xFF.

   This matches all three card-type specs:
     "Checksumma Byte (03+04+..+N) Bitvis XOR 16#FF"

   Returns the one-byte checksum value.
   ============================================================ *)

METHOD CalcChecksum : BYTE
VAR_INPUT
    pBuf    : POINTER TO BYTE;   (* pointer to first covered byte    *)
    byLen   : BYTE;              (* number of bytes to cover         *)
END_VAR
VAR
    i       : BYTE;
    byAcc   : BYTE := 0;
END_VAR

IF pBuf = 0 OR byLen = 0 THEN
    CalcChecksum := 0;
    RETURN;
END_IF

FOR i := 0 TO byLen - 1 DO
    byAcc := byAcc XOR pBuf[i];
END_FOR

CalcChecksum := byAcc XOR 16#FF;
