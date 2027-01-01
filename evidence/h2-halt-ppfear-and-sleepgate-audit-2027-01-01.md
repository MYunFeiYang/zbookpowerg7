# halt 时 PPFEAR 真实未门控全集、S0ixStandby 过滤项与 sleep_gate 放弃说明（2027-01-01）

本轮本来计划测试 `PMCDump` 的 `sleep_gate=1`（睡眠时将 I2C0/I2C1/SERIO/XHC/CNVW/HDEF 写 D3hot、唤醒恢复 D0）能否让 SLP_S0 调试位 `USB2_PLL_OFF` / `XHCI_D3` 变 Yes。**在改任何 sysctl 之前的只读核对中发现该实验的前提已经被实机数据否定**，因此**没有开启 `sleep_gate`**（实机核查 `debug.pmcdump.sleep_gate = 0`、`d3_targets = 0`、`ltr_ignore = 0`，未做任何持久化改动）。以下是只读发现与审计依据。

## 1. `sleep_gate` 的已知缺陷与风险（源码 `~/automation-workspace/pmcdump-kext/PMCDump.cpp` 与仓库 `docs/pmcdump-v16-sleep-scan-2026-11-23.md`）

- **mode 2（`sleep_gate=2`，全端点）有明确 panic 记录**：源码第 379 行注释：`mode2 panics IGPU RENDER SafeForceWake 2/2 (2026-11-19 §81)`。绝不启用。
- **`sleep_gate=1` 在驱动 suspend 之前写 D3hot**（`PMCDump::setPowerState(0)` 在 PM 树广播早期触发，另有 `kIOMessageSystemWillSleep` 兴趣通知冗余路径，两条路径都幂等执行 `sleepGate`），注释自述 I2C0/I2C1 触控板总线「VoodooI2C implements no sleep gating」、`XHC`、`HDEF(audio loss!)`。若唤醒恢复 D0 与驱动恢复时序竞争，存在触控板/音频/USB 唤醒后失效风险。
- **`sleepGate` 在睡眠入口扫描所有 25 个 PCI 设备配置空间**（含 `00:1f.3` `HDEF`）——上游维护者曾指出睡眠时读 HDEF 配置空间可能与 `HDA_PGD*` 抖动相关（且 12-28 和 01-01 两次 IOReportFamily `OSCollectionIterator` panic 均与 `pmset`/IOReport 读取链相关，我们对睡眠期多发 PCI 配置访问持保守态度）。

## 2. 只读证据：`sleep-scan` 证明这些设备睡眠中自己会进 D3，且 halt 时 XHCI/LPSS 已门控

当前 `PMCDump`（1.6.x，`powerdriver-hits = 17`、`interest-hits = 208`、`pm-reg-driver = 0`、`sleep-scan-passes = 3`）已经发布睡眠转换早期的 PCI 快照（`sleep-scan` 在 `setPowerState(0)` 后 200 ms/次采样，实测记录到 3 pass 就因状态改变停止）。对比 `sleep-scan-first`（pass 0，转换起始）与 `sleep-scan`（pass 2，约 400–600 ms 处）：

| 设备（BDF 说明） | Device ID | pass 0 PMCSR | pass 2 PMCSR | 说明 |
| --- | --- | --- | --- | --- |
| `XHC` (`00:14.0`) | `0x06ed` | `0x0008` (D0) | `0x010b` (D3) | 驱动自行将 XHCI 推到 D3hot |
| `CNVW` (`00:14.3`) | `0x06f0` | `0x0008` (D0) | `0x000b` (D3) | CNVW 自行进 D3hot |
| `I2C0` (`00:15.0`) | `0x06e8` | `0x0008` (D0) | `0x000b` (D3) | I2C0 自行进 D3hot |
| `I2C1` (`00:15.1`) | `0x06e9` | `0x0008` (D0) | `0x000b` (D3) | I2C1 自行进 D3hot |
| `HDEF` (`00:1f.3`) | `0x06c8` | `0x0008` (D0) | `0x000b` (D3) | HDEF 自行进 PCI PMCSR D3hot |
| NVMe (`01:00.0` `501a:15b7`) | `0x501a` | `0x0008` (D0) | `0x000b` (D3) | NVMe 自行进 D3hot |
| `IMEI` (`00:16.0`, MEI/HECI) | `0x06e0` | `0x0008` (D0) | `0x0008` (D0) | 转换期保持 D0（属 CSME 域） |
| `GLAN` (`00:1f.6`, I219 `0x0d4e`) | `0x0d4e` | `0x0008` (D0) | `0x0008` (D0) | 转换早期仍 D0（睡眠动作后期由 IntelMausi 自管） |
| `00:1b.0` NVMe 根端口 | `0x06c0` | `0x0000` (D0) | `0x0000` (D0) | pass 2 仍 D0；最终 halt 前由 `S0ixStandby` `-s0ixrpd3` 写到 D3（另一属性已证实睡眠后 `0x0003`） |
| `00:1c.0` TB 根端口 | `0x06b8` | `0x0000` (D0) | `0x0000` (D0) | 同上 |

更重要的是，从 `S0ixStandby` 属性 **`"Last gating status at halt" = "68edb7060000701c"`**（halt 时冻结的 64 位 PPFEAR，映射 `0xFE00193C + 1108 = 0xFE001D90` = PMC `PPFEAR0..`；源码 `blockerNames` 确认 `bit=1` 为已门控，`bit=0` 为未门控）解码，**halt 那一刻 `XHCI`（byte0 bit3 = 1）和 `LPSS`（byte1 bit6 = 1）已经是门控状态（=1）**！

也就是说：
- XHCI 早已在 halt 时进入门控，`sleep_gate` 再把它拉一次 D3hot 没有改变 halt 状态的机制基础。
- SLP_S0 debug 闩锁 `dbg0=0x32` 中的 `XHCI_D3 = No` 与 halt 时 `PPFEAR[XHCI]=1`（已门控）并存，说明 `XHCI_D3` 调试位记录的是 SLP_S0 FSM 的 D3 握手条件（在 latch 布防的睡眠转换过程中未满足），并非最终 halt 电源门控状态。`HDEF` 同理：PCI PMCSR 已到 `D3hot (0x000b)`，但 `HDA_PGD0`/`HDA_PGD3` 电源门控域（`PGCTL`）仍未关。

## 3. 被 S0ixStandby 过滤掉的 halt 未门控域（重要审计发现）

`S0ixStandby.cpp:1012-1020` 的 `isInfrastructureIP()` 对名称前缀 **`"PMC", "OPI", "SBR", "PSF", "CSME", "NPK_AON", "RES_"`** 一律从 `"Last SLP_S0 blockers at halt"` 中隐藏；平台表 `"Non-blocking IPs"` 另排除 `"NPK_VNN", "Fuse"`。

因此 `"Last SLP_S0 blockers at halt" = ("SPI/eSPI","SPA","GBE","HDA_PGD0","HDA_PGD3","CSE","CNVI")` **只是过滤后的 7 项**，原始 64 位 halt PPFEAR `68edb7060000701c` 里 `bit=0`（未门控）实际还有大量被隐藏的 **CSME 私有电源域**：

- byte3 (`0x06`)：bit0 `CSME_FSC`、bit3 `CSE`（在报告内）、bit4 `CSME_KVM`、bit5 `CSME_PMT`、bit6 `CSME_CLINK`、bit7 `CSME_PTIO` 未门控（bit1 `USB3_OTG` = 1 已门控、bit2 `EXI` = 1 已门控）。
- byte4 (`0x00`)：`CSME_USBR` / `CSME_SUSRAM` / `CSME_SMT1` / `CSME_SMT4` / `CSME_SMS2` / `CSME_SMS1` / `CSME_RTC` / `CSME_PSF`（S0ixStandby 表名 `CSME_PSF`，Linux `cnp.c` 名 `CSME_PS`，同为 index 39）**全部未门控**。
- byte5 (`0x00`)：`SBR0..SBR5`、`CSME_PECI`、`PSF1` **全部未门控**。
- byte6 (`0x70`)：bit0..2 `PSF2/PSF3/PSF4`、bit3 **`CNVI`** 未门控（bit4..6 已门控）；byte7 (`0x1c`)：bit0 `SBR7`、bit1 `NPK_AON` 以及 bit5..7 `PSF6/7/8` 未门控。

**结论**：halt 时真正的大头未门控电源域是 **CSME（管理引擎）私有供电/SRAM/RTC/内部总线域整片未门控**（它们因前缀 `CSME`/`SBR`/`PSF` 被 `S0ixStandby` 的报告隐藏了）。这与上游维护者在 issue #22 中给出的判断完全一致：根本阻塞在 **CSME 未完成 D0i3 进入握手**，且 S0ixStandby 无法从外部驱动这一步。剩下的非 CSME 未门控项才是 `SPI/eSPI`、`SPA`、`GBE`、`HDA_PGD0`、`HDA_PGD3`、`CNVI` 这 6 个。

## 4. 由此得出的实验取舍

- 放弃执行 `sleep_gate=1`：对 `XHCI`/`LPSS`/`HDEF` 的 PCI PMCSR D3hot 它们自己已经完成；强行在驱动 suspend 前写 D3hot 不解决 halt 时的 PGCTL 门控（HDA）或 CSME D0i3（CSME 私有域），还引入触控板/音频/USB 唤醒竞争风险。
- 剩余非 CSME 未门控项中：
  - `GBE`：插网线时在 halt 仍报告未门控（尽管 `dbg2` 显示 `GBE_NO_LINK = Yes`）。拔掉网线后是否门控可以纯被动观察（无需改配置）。
  - `HDA_PGD0`/`HDA_PGD3`：即便 HDEF 在 PCI PMCSR D3hot，`PGD0`/`PGD3` 仍取决于 codec 电源序列与 BIOS `PGCTL` 硬件逻辑，`-s0ixhdapm`（现有配置）只能拿到约 20% 的偶发通过，`-s0ixhdaearly` 已被 H1 A/B 否定。
  - `SPI/eSPI`、`SPA`、`CNVI`：时钟/链路低功耗握手未达成（`XOSC_OFF`、`MAIN_PLL_OFF`、`USB2_PLL_OFF`、`PCIE_LOW_POWER` 等 SLP_S0 debug 位在 latch 窗口内均为 No），其背后是 macOS 电源栈 + BIOS SLP_S0 固件序列的组合行为。
  - CSME D0i3 相关（`CSE` 及数十个隐藏的 CSME 私有域）：没有 macOS 可用的外部驱动手段；自写 MEI D0i3 驱动成本高、风险大且上游明确无法代为完成。
