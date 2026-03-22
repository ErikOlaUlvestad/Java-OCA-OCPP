(* ============================================================
   METHOD FB_INU_Driver.DeStuffRxBuffer  {attribute 'hide'}
   Remove 0x0A byte-stuffing from the raw received byte stream.

   Stuffing rule (from spec): any 0x0A in the payload was doubled
   by the device on transmit.  Two consecutive 0x0A bytes in the
   raw stream represent a single 0x0A in the logical frame.
   The SOF (0x0A 0x02) and EOF (0x0A 0x03) bytes are unaffected
   because 0x02 / 0x03 ≠ 0x0A, so the collapse only fires on
   true 0x0A 0x0A pairs.

   Writes de-stuffed bytes to abyRxDestuffed[] and sets
   byRxDestuffLen (both declared as VAR in the owner FB).
   ============================================================ *)

METHOD PRIVATE DeStuffRxBuffer
VAR
    i       : INT;
    j       : INT;
END_VAR

i := 0;
j := 0;

WHILE i < INT(byRxLen) DO
    abyRxDestuffed[j] := abyRxBuf[i];
    j := j + 1;

    (* Collapse 0x0A 0x0A → single 0x0A (skip the second byte) *)
    IF     abyRxBuf[i] = 16#0A
       AND i + 1 < INT(byRxLen)
       AND abyRxBuf[i + 1] = 16#0A THEN
        i := i + 2;
    ELSE
        i := i + 1;
    END_IF
END_WHILE

byRxDestuffLen := BYTE(j);
