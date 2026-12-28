# -s0ixpcidump 首次 boot 的 awake 报告（2026-12-28 11:53 重启）

配置：boot-args 27 项，末尾 `-s0ixpcidump`（0.10.23，默认 `s0ixpcidumpmask=7`：睡眠时只读 bus-0 函数）。
本次 boot 后 `Sleep count = 0`，所以只有 `PCIe link PM (awake)`（30 s 时采集）；`PCIe link PM at sleep` 要等下一次睡眠才会出现。

## 根端口与链路（awake）

| 根端口 | ACPI | 下游 | ASPM/CLKREQ/LTR | L1SS | 链路（IOPCIExpressLinkStatus） |
|---|---|---|---|---|---|
| 00:01.0 8086:1901 | PEG0 | 无（独显已断电） | L0s+L1 / off / on | — | 0xD103：DLL **inactive**（链路 down） |
| 00:1c.0 8086:06b8 | RP01 | 03:00.0 8086:15e7 雷电链 | L1 / off / on | 根端口**无** L1SS 能力 | 0x7043：Gen3 x4，DLL **active** |
| 00:1b.0 8086:06c0 | RP17 | 01:00.0 15b7:501a NVMe | L1 / off / on | cap 0x00b0281f，ctl1 0x00002805（ASPM L1.2 on、PCI-PM L1.2 on），ctl2 0x28 | 0x7043：Gen3 x4，DLL **active** |

- 只有这 3 个根端口存在（DSDT 里有 RP01–RP24 共 24 个，其余 22 个不在 macOS 的 PCI 列表里）。
- `-s0ixclkpm` 已给 00:1b.0→01:00.0 武装 L1.2（port ctl1 0x40582801 / device ctl1 0x40580001，T_POWER_ON 44 us 在设备侧）。
- NVMe 01:00.0 15b7:501a：D0，ASPM L1，LTR on，LTR max snoop/no-snoop 0x1008。
- 雷电：03:00.0 15e7（IOPCI2PCIBridge）D0，ASPM L1，CLKREQ on，L1SS cap 0x0028001f 但 ctl1 0x40500000 → **L1.1/L1.2 全 off**；
  04:00.0/04:01.0/04:02.0 15e7 也都是 D0（ASPM L1 / L1 / off）；05:00.0 15e9 xHCI 由 AppleUSBXHCITR 驱动 D0（ASPM off）；
  07:00.0 15e8 NHI 无驱动 → 60.872 s 被 `-s0ixd3` 放进 D3hot（`D3 devices` 列表里）。
- 其余：00:04.0 1903、00:12.0 06f9 也是 `-s0ixd3` 的 D3hot 设备；00:14.3 AX201（AirportItlwm）D0 ASPM off；00:15.0/15.1 LPSS D0（有驱动）；00:16.0 06e0 HECI D0；00:1f.3 HDA D0；00:1f.6 I219-LM D0。

## SPA / SPE 与根端口组的对应（推断）

Intel 文档把 PCH PCIe 控制器编号 #1..#6 记为 SPA..SPF（700 系列文档 "Private Configuration Space Target Port ID" 表：PCIe Controller #1 (SPA) … #5 (SPE)）。
按每控制器 4 个端口（RP01–04=#1 … RP17–20=#5）：
- **SPA ↔ RP01（00:1c.0）→ 雷电 15e7 链**
- **SPE ↔ RP17（00:1b.0）→ NVMe**

正好就是 blocker 列表里 SPA、SPE 两个都在的原因：本机只有这两条 PCH PCIe 链路在用。
（该对应是推断：CNP 数据手册没有逐端口给控制器编号；但两个在用端口恰好各落一组、且 blocker 里正好是这两个名字。）

## 下一步

一次睡眠后（用户的测量睡眠即可）读 ioreg 的 `PCIe link PM at sleep`（默认 mask 7 只读 bus-0 根端口）：
看 RP17 的 ASPM/L1.2 是否在 halt 时真的 armed、RP01 的 ASPM L1 位是否在，以及 PMCSR 状态；
再对照 blocker 列表是否仍为 SPA、GBE、SPE、CSE、CNVI。
