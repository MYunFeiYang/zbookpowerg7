/*
 * SSDT-LIDWAKE for this machine, written from the template of
 * macos/wake-ssdt-gen.sh (S0ixStandby).
 * A _PRW on \_SB.LID (it has none) pointing at EC GPE 0x6e.
 * Side effect: any EC event (battery, AC, charging, thermal) can then wake the
 * machine. Use it with -s0ixecfilter: the kext answers those EC events inside
 * the halt and goes back to sleep without a dark wake, and only lets real ones
 * (the lid) wake.
 */
DefinitionBlock ("", "SSDT", 2, "S0IX", "LIDWAKE", 0x00000000)
{
    External (\_SB.LID, DeviceObj)

    Scope (\_SB.LID)
    {
        Method (_PRW, 0, NotSerialized)
        {
            If (_OSI ("Darwin"))
            {
                Return (Package (0x02) { 0x6e, 0x03 })
            }

            Return (Package (0x02) { 0x6e, Zero })
        }
    }
}
