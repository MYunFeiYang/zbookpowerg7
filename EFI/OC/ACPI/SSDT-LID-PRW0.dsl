/*
 * SSDT-LID-PRW0 for this machine, written by macos/wake-ssdt-gen.sh (S0ixStandby).
 * PRW0 on \_SB.LID: AppleACPIPlatform arms EC GPE 0x6e for S0 wake (no _PRW rename).
 * Side effect: any EC event (battery, AC, charging, thermal) can then wake the
 * machine. Use it with -s0ixecfilter: the kext answers those EC events inside
 * the halt and goes back to sleep without a dark wake, and only lets real ones
 * (the lid) wake. Without the filter, the EC dark wakes led to GFX0 hangs on
 * the HP EliteBook 840 G8. Test on battery first, then on AC while charging,
 * and watch "Since boot ... dark wakes" and "EC replay result" in s0ix-status.sh.
 */
DefinitionBlock ("", "SSDT", 2, "S0IX", "LIDPRW0", 0x00000001)
{
    External (\_SB.LID, DeviceObj)

    Scope (\_SB.LID)
    {
        Name (PRW0, Package (0x02) { 0x6e, 0x03 })
    }
}
