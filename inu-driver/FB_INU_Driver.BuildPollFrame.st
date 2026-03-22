(* ============================================================
   METHOD FB_INU_Driver.BuildPollFrame
   Assemble a read-all-data request frame for node byAddr into
   the caller-supplied buffer, and write the frame length.

   Returns : TRUE  — frame assembled OK
             FALSE — cannot build frame (spec not yet implemented)

   *** THIS IS A SKELETON STUB — fill in from the INU spec ***

   When the spec arrives, replace the placeholder block below
   with the correct byte layout.  Key questions to answer:
     1. Exact byte order and field widths
     2. Which command code triggers a full data response
     3. Are there separate read-AI / read-DI commands, or one
        combined "read all" command?
     4. Is the address field one byte or two?
     5. What does the checksum cover (all bytes? header only?)
   ============================================================ *)

METHOD BuildPollFrame : BOOL
VAR_INPUT
    byAddr  : BYTE;                     (* target node address               *)
    pBuf    : POINTER TO BYTE;          (* pointer to caller TX buffer       *)
    pLen    : POINTER TO BYTE;          (* pointer to caller length variable *)
END_VAR
VAR
    byIdx   : BYTE := 0;
    byChk   : BYTE;
END_VAR

(* Guard against null pointers *)
IF pBuf = 0 OR pLen = 0 THEN
    BuildPollFrame := FALSE;
    RETURN;
END_IF

(* ================================================================
   TODO – replace the entire block below with the real INU frame.

   Template (adjust to match spec):

     pBuf[0] := GVL_INU.INU_SOH;
     pBuf[1] := byAddr;
     pBuf[2] := GVL_INU.INU_CMD_READ_ALL;
     (* ... additional header / data bytes as required ... *)
     byIdx   := 3;   (* number of bytes before checksum *)
     byChk   := CalcChecksum(pBuf := pBuf, byLen := byIdx);
     pBuf[byIdx]     := byChk;
     pBuf[byIdx + 1] := GVL_INU.INU_EOT;
     pLen^ := byIdx + 2;
     BuildPollFrame := TRUE;
   ================================================================ *)

(* ----- PLACEHOLDER — remove once spec-based builder is in ----- *)
pBuf[0] := GVL_INU.INU_SOH;
pBuf[1] := byAddr;
pBuf[2] := GVL_INU.INU_CMD_READ_ALL;
pBuf[3] := GVL_INU.INU_EOT;
pLen^   := 4;
BuildPollFrame := FALSE;   (* <- change to TRUE after implementing above *)
(* ----- END PLACEHOLDER ----------------------------------------- *)
