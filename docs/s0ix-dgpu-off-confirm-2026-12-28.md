# dGPU 断电 SSDT 复核 + 下一步（2026-12-28）

## 纠正

之前一次口头判断说 `SSDT-dGPU-PowerOff-Darwin` 是空操作（依据：DSDT 里 `PEG0.PEGP` 没有 `_OFF`）。
**这是错的**：当时 `grep 'Method (_OFF' *.dsl | head -30` 被截断，漏掉了 `SSDT-23.dsl`。
用户实测：SSDT 启用 → 独显断电；禁用 → 独显显示。

## 实际机制

- `docs/SysReport/ACPI/SSDT-23.dsl:3554`：`Scope (\_SB.PCI0.PEG0.PEGP)` 内
  `Method (_OFF, 0, Serialized) { \_SB.PCI0.SGOF (Zero) }`（`_ON` → `\_SB.PCI0.SGON (Zero)`）。
  `SGOF` 是 HP GPU SSDT 的断电序列（SSDT-23.dsl:3182，内部走 G00F / PEG0.SAVR / LTRE / RTDS 等）。
- `SSDT-dGPU-PowerOff-Darwin.dsl`：`Device (DGPU) { _HID "DGPU1000"; _INI { If (CondRefOf (\_SB.PCI0.PEG0.PEGP._OFF)) { \_SB.PCI0.PEG0.PEGP._OFF () } } }`
  → CondRefOf 成立 → boot 时调用 `_OFF` → `SGOF(0)` → 独显断电。
- 旁证：ioreg 无 `10de` 设备；`PEG0@1` 的 `IOPCIExpressLinkStatus=0xD103`（DLL Active=0，链路 down）；
  `PEGP` 子树只有 LCD/CRT/TV/DVI 显示节点，无 IOPCIDevice。旧记录（docs/pmcdump-v16-sleep-scan-2026-11-23.md:485）也是「独显确认断电 ✓」。

## 结论

维护者 labrouss 提的「dGPU 仍带电/链路 active 是 PC3 的原因」在本机不成立：独显已被 SSDT 断电，PEG0 链路 down。

## 下一步

按维护者建议 #2：加 `-s0ixpcidump` 启动一次（只读；0.10.21+ 睡眠时只读 bus-0 函数，不动链路），
重启后看 S0ixStandby 的 `PCIe link PM (awake)` / `PCIe link PM at sleep`：
各根端口 link state、L1 substates，并确认 SPA/SPE 是哪些根端口组。
已写入 EFI/OC/config.plist 与 ESP 副本（备份 config.plist.bak-pre-pcidump-20261228 / docs/backups/config-pre-pcidump-20261228.plist）。
注意：原 boot-args 里的 `-s0ixdebug` 不是 S0ixStandby 的参数（源码只认 `-s0ixdbg`），一直无效，保留未动。
