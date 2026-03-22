(* ============================================================
   DUT_INU_NodeResult.st
   Shared result / command record for one INU node slot.

   Written by  : FB_INU_Driver  (AI/DI/pulse data after each poll)
   Written by  : FB_INU_Device  (AO/DO command fields each scan)
   Read by     : FB_INU_Driver  (AO/DO commands when building TX frame)
   Read by     : FB_INU_Device  (AI/DI data copied to its outputs)

   Field usage by card type:
     I30_ANALOG   aiAI_Raw[0..7]  aiAO_Cmd[0..7]
     C2000_ANALOG aiAI_Raw[0..7]  aiAO_Cmd[0..3]   (channels 4-7 unused in TX)
     DIGITAL      wDI  abyPulseCount[0..15]  wDO_Cmd
   ============================================================ *)

TYPE DUT_INU_NodeResult :
STRUCT

    (* ----------------------------------------------------------
       Status (maintained by FB_INU_Driver)
       ---------------------------------------------------------- *)
    bDataValid      : BOOL;
    bComError       : BOOL;
    byRetryCount    : BYTE;
    dwPollCount     : DWORD;
    dwErrorCount    : DWORD;
    dwLastPollTick  : DWORD;

    (* ----------------------------------------------------------
       Analogue inputs — written by FB_INU_Driver after RX parse
       Raw range: 0..4000
       NTC temperature: °C = aiAI_Raw[ch] × INU_TEMP_SCALE + INU_TEMP_OFFSET
       Voltage/current: scale in application from 0..4000
       Spec note: bytes 5-12 = AI 1-4, bytes 13-20 = AI 5-8.
                  The spec labels both groups "Analog ingång 1-4";
                  treat as channels 0-3 and 4-7 respectively.
       ---------------------------------------------------------- *)
    aiAI_Raw        : ARRAY[0..7] OF INT;   (* raw 0..4000 from RX frame         *)

    (* ----------------------------------------------------------
       Digital inputs — written by FB_INU_Driver (DIGITAL cards only)
       ---------------------------------------------------------- *)
    wDI             : WORD;                 (* DI 1-16 bitmask; bit 0 = DI 1     *)

    (* ----------------------------------------------------------
       Pulse counters — written by FB_INU_Driver (DIGITAL cards only)
       Each counter wraps 0..255 independently.
       ---------------------------------------------------------- *)
    abyPulseCount   : ARRAY[0..15] OF BYTE; (* index 0 = DI channel 1 counter    *)

    (* ----------------------------------------------------------
       Analogue output commands — written by FB_INU_Device, read
       by FB_INU_Driver when building the TX frame.
       Raw range: 0..1000  (0=0V/0mA, 1000=10V/20mA)
       ---------------------------------------------------------- *)
    aiAO_Cmd        : ARRAY[0..7] OF INT;

    (* ----------------------------------------------------------
       Digital output command — written by FB_INU_Device, read
       by FB_INU_Driver when building the TX frame.
       ---------------------------------------------------------- *)
    wDO_Cmd         : WORD;                 (* DO 1-16 bitmask; bit 0 = DO 1     *)

    (* ----------------------------------------------------------
       Raw RX frame storage (diagnostics / protocol development)
       ---------------------------------------------------------- *)
    abyRawFrame     : ARRAY[0..63] OF BYTE;
    byRawFrameLen   : BYTE;

END_STRUCT
END_TYPE
