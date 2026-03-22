(* ============================================================
   DUT_INU_NodeResult.st
   Shared result record for one INU node.

   Written by  : FB_INU_Driver  (in its internal aResults[] array)
   Read by     : FB_INU_Device  (via pointer returned by GetResultPtr)

   TODO – once the INU spec is confirmed:
     • Adjust array sizes to match actual channel counts per device.
     • Replace arAI/arAO/wDI/wDO with properly named signals if the
       spec defines a fixed, named data model (e.g. supply temp,
       return temp, valve position, alarm bitmask, …).
     • Set INU_AI_SCALE in GVL_INU to match the raw→engineering
       conversion factor from the spec.
   ============================================================ *)

TYPE DUT_INU_NodeResult :
STRUCT

    (* ----------------------------------------------------------
       Status flags (maintained by driver)
       ---------------------------------------------------------- *)
    bDataValid      : BOOL;     (* TRUE once at least one good response      *)
    bComError       : BOOL;     (* TRUE when retries exhausted on last cycle *)
    byRetryCount    : BYTE;     (* retry counter at time of last result      *)

    (* Counters for diagnostics / trending *)
    dwPollCount     : DWORD;    (* cumulative successful polls               *)
    dwErrorCount    : DWORD;    (* cumulative errors (timeout + parse fail)  *)
    dwLastPollTick  : DWORD;    (* driver tick at last successful poll       *)

    (* ----------------------------------------------------------
       Process data
       TODO – replace placeholder channels with the real INU
              data model once the spec is known.
       ---------------------------------------------------------- *)

    (* Analogue inputs  (e.g. temperatures, pressures, flow) *)
    (* TODO: confirm number of AI channels per INU device    *)
    arAI            : ARRAY[0..7] OF REAL;  (* engineering value (°C, bar…) *)
    aiAI_Raw        : ARRAY[0..7] OF INT;   (* raw integer direct from frame *)

    (* Analogue outputs / setpoints (e.g. valve, damper cmd) *)
    (* TODO: confirm number of AO channels per INU device    *)
    arAO            : ARRAY[0..7] OF REAL;  (* engineering value             *)
    aiAO_Raw        : ARRAY[0..7] OF INT;   (* raw integer                   *)

    (* Digital inputs  (alarms, run-status, …)               *)
    (* TODO: expand to ARRAY OF WORD if more than 16 DI bits *)
    wDI             : WORD;                 (* bitmask; bit 0 = DI channel 0 *)

    (* Digital outputs / coils                               *)
    (* TODO: expand if more than 16 DO bits                  *)
    wDO             : WORD;                 (* bitmask; bit 0 = DO channel 0 *)

    (* ----------------------------------------------------------
       Raw frame storage — kept for offline diagnostics and
       protocol development.  Not required in production.
       ---------------------------------------------------------- *)
    abyRawFrame     : ARRAY[0..63] OF BYTE;
    byRawFrameLen   : BYTE;

END_STRUCT
END_TYPE
