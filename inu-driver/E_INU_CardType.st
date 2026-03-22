(* ============================================================
   E_INU_CardType.st
   The four INU card types.  The type determines:
     • Address byte offset in TX frame (byte 3)
     • TX payload length and AO/DO channel count
     • Expected RX frame length after de-stuffing
   ============================================================ *)

TYPE E_INU_CardType :
(
    UNKNOWN      := 0,

    (* i30 Analog:   byte3 = 0x50+(addr-1)  TX: 8×AO INT16  RX: 8×AI INT16 *)
    I30_ANALOG   := 1,

    (* 2000 Analog:  byte3 = 0x30+(addr-1)  TX: 4×AO INT16  RX: 8×AI INT16 *)
    C2000_ANALOG := 2,

    (* i30/2000 Digital (identical protocol):
                     byte3 = 0x10+(addr-1)  TX: 16 DO bits  RX: 16 DI bits + 16 pulse counters *)
    DIGITAL      := 3
);
END_TYPE
