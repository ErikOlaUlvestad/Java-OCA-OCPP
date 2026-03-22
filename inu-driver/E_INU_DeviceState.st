(* ============================================================
   E_INU_DeviceState.st
   State enumeration for each FB_INU_Device instance.
   ============================================================ *)

TYPE E_INU_DeviceState :
(
    UNREGISTERED := 0,  (* not yet registered with FB_INU_Driver    *)
    REGISTERED   := 1,  (* active in driver poll schedule           *)
    DATA_VALID   := 2,  (* at least one successful poll received     *)
    COM_ERROR    := 3,  (* consecutive timeouts / retries exhausted  *)
    DISABLED     := 4   (* bEnable = FALSE                          *)
);
END_TYPE
