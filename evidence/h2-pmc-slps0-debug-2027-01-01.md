# H2 深入取证：PMC SLP_S0 Debug 与 LTR 寄存器解码（2027-01-01，基于 B 组 cycle5 睡眠闩锁值）

数据来源：已加载的只读工具 kext `PMCDump`（1.6.3，`pmc-base=0xfe000000`，通过 `ioreg -r -c PMCDump` 读取 `pmc-regs` 全 0x2000 字节原始映射，`0x10B4` 写入 bit31 `CNP_PMC_LATCH_SLPS0_EVENTS` 后由 PMCDump 在每次入睡 arm、唤醒时读取 `slps0-dbg0/1/2`）。位定义来自 Linux `drivers/platform/x86/intel/pmc/cnp.c`（CNP/CML 共用 `cnp_reg_map`）与 `core.c`（bit=1 表示该前置条件达成 Yes，bit=0 表示未达成 No）。

## 1. 睡眠 halt blocker 与门控字现状

- cycle5 halt：`Last SLP_S0 blockers at halt = ("SPI/eSPI","SPA","GBE","HDA_PGD0","HDA_PGD3","CSE","CNVI")`。
- 与 12-28 基线 `("SPA","GBE","SPE","CSE","CNVI")` 相比：**`SPE`（SouthPort E，bit21）现在已门控（gating byte2 `0x97 → 0xb7`）**，而 `SPI/eSPI`（bit2）不再门控；`SPA`（SouthPort A，bit4）始终不门控。
- 未门控的 IP 中属于 PCH 电源门控（PPFEAR）视角的非 CSME/PSF 组只有：**`SPA`、`GBE`、`CSE`、`CNVI`（以及偶发 HDA_PGD 与不再门控的 SPI/eSPI）**。SPB/SPC/SPD 均已门控。
- 功耗/C-state 结果：`PC3 ≈ 100%`、`PC10 = 0`、`SLP_S0 residency = 0`，睡眠中 CPU 连续 CC7 但包级停在 PC3，PMC 从未进入 SLP_S0。

## 2. 根端口 D3hot 已达成，SPA 仍不门控 → H2 的“根端口 D0 卡住 SPA”部分彻底证伪

cycle5 睡眠 `Root port D3hot last sleep`：
- `00:1b.0`（NVMe 根端口）：PMCSR `0x0000 → 0x0003`，唤醒前恢复仍为 `0x0003`（整段睡眠停在 D3hot），背后 1/1 设备（01:00.0 NVMe）在 D3hot，L1.2 ctl1 = `0x40582801`（L1.2 使能）。
- `00:1c.0`（雷电 JHL7540 根端口）：PMCSR `0x0000 → 0x0003`，唤醒前恢复为 `0x0003`（**雷电根端口自身也进了 D3hot**），背后 **6/6 下游桥全部在 D3hot**，唤醒恢复 PMCSR `0x0000`、配置头完整还原。注意其 `ctl1 after = 0x00000000`（不支持 L1 PM substates）。

即使 **00:1c.0（JHL7540 整条雷电链路）与 00:1b.0 在 halt 都处于 D3hot**，且 `PCIE_CLKREQS_IDLE` = Yes（见下节），`SPA` 依然不门控、`PCIE_LOW_POWER` 依然为 No。说明 SPA 不门控并非简单由这两个根端口 PMCSR D0 或端点 D0 造成。

## 3. PMC SLP_S0 Debug Maps（0x10B4 闩锁：cycle5 halt 实际卡点）

闩锁原始值：`map0 = 0x80000032`（低 8 位 `0x32`）、`map1 = 0x8c9`、`map2 = 0x29a`（入睡 arm 前 live 值 `map0=0x32` 等相同，说明这些状态在清醒态已为此值并在 halt 全程未翻转成 Yes）。对照 Linux `cnp.c` 解码：

### map0（D3 状态要求）—— `0x32`
- 达成 Yes：`OTG_D3`(1)、`SDX_D3`(4)、`SATA_D3`(5)
- **未达成 No：`AUDIO_D3`(0)、`XHCI_D3`(2)、`LPIO_D3`(3)**（另 UFS0/UFS1/EMMC 无对应硬件）

### map1（时钟/振荡器关断）—— `0x8c9`
- 达成 Yes：`SDIO_PLL_OFF`(0)、`OC_PLL_OFF`(3)、`LPC_CLKS_GATED`(6)、**`PCIE_CLKREQS_IDLE`(7)**、`AON2_ROSC_GATED`(11)
- **未达成 No：`USB2_PLL_OFF`(1)、`AUDIO_PLL_OFF`(2)、`MAIN_PLL_OFF`(4)、`XOSC_OFF`(5)、`AUDIO_ROSC_OFF`(8)、`HPET_XOSC_CLK_REQ`(9)、`PMC_ROSC_SLOW_CLK`(10)、`CLKACKS_DEASSERTED`(12)**

### map2（电源域/请求/低功耗状态）—— `0x29a`
- 达成 Yes：`CSME_GATED`(1)（注意：CSME 核心门控信号已为 Yes，但 `CSE` PPFEAR 电源域仍显示未门控）、`DYN_FLEX_IO_IDLE`(3)、**`GBE_NO_LINK`(4)**（睡眠中 GbE 链路报告无链路，但 `GBE` PPFEAR 仍未门控）、`ISH_VNNAON_REQ_ACT`(7)、`CNV_VNNAON_REQ_ACT`(9)
- **未达成 No：`MPHY_CORE_GATED`(0)、`USB2_SUS_GATED`(2)、`THERM_SEN_DISABLED`(5)、`PCIE_LOW_POWER`(6)**、`ISH_VNN_REQ_ACT`(8)、`CNV_VNN_REQ_ACT`(10)、`NPK_VNNON_REQ_ACT`(11)、`PMSYNC_STATE_IDLE`(12)、`ALST_GT_THRES`(13)、`PMC_ARC_PG_READY`(14)

## 4. PMC LTR 表与 LTR_IGNORE（0x1B0C）——与 Linux 行为的显著差异

实时解码（偏移与缩放系数来自 Linux `core.h` / `core.c`）：

| IP | LTR 寄存器 | 原始值 | Non-Snoop | Snoop | REQ 标志 |
|---|---|---|---|---|---|
| `CUR_PLT`（当前平台目标） | 0x1B50 | 0x00040201 | 4 ns | 513 ns | — |
| `CUR_ASLT`（当前聚合系统 LTR） | 0x1B54 | 0x008c4623 | 140 ns | 17504 ns | — |
| `SOUTHPORT_A` | 0x1B60 | 0x00000000 | 0（no-req） | 0（no-req） | 无 |
| `SOUTHPORT_B` | 0x1B64 | 0x00000000 | 0 | 0 | 无 |
| `SOUTHPORT_C` | 0x1B80 | 0x00000000 | 0 | 0 | 无 |
| `SOUTHPORT_D` | 0x1B94 | 0x00000000 | 0 | 0 | 无 |
| `SOUTHPORT_E` | 0x1B98 | 0x88458845 | **70656 ns (70.7 µs)** | **70656 ns (70.7 µs)** | **均有 REQ** |
| `XHCI` | 0x1B70 | 0x000088a0 | 0（no-req） | **163840 ns (163.8 µs)** | **Snoop REQ** |
| `CNV`（CNVi Wi-Fi） | 0x1BF0 | 0x8a778a77 | **646144 ns (646 µs)** | **646144 ns (646 µs)** | **均有 REQ** |
| `GIGABIT_ETHERNET` | 0x1B6C | 0x00000000 | 0（no-req） | 0（no-req） | 无 |
| `LTR_IGNORE`（0x1B0C） | 0x1B0C | **0x00000000** | — | — | — |

Linux `drivers/platform/x86/intel/pmc/core.c` 在 `pmc_core_suspend()` 中默认 `ltr_ignore_all_suspend = true`，执行 `pmc_core_ltr_ignore_all()`：**把 `LTR_IGNORE` 写为 `0x7FFFF` 再清除 bit6(ME)，即 `0x7FFBF`（十进制 `524223`）**，唤醒后恢复；此外 `cnl_suspend` 单独 ignore bit3(GBE)。而本机 macOS 睡眠期间 **`LTR_IGNORE` 始终为 `0`**，且 `CNV`（646 µs）、`XHCI`（164 µs）、`SOUTHPORT_E`（70.7 µs）都在发 LTR REQ。

同时注意：CNP `slps0_dbg` 地图中 LTR 并不是独立 bit（LTR 阻塞反映在 `CUR_ASLT` / 聚合门槛与 `PMSYNC_STATE_IDLE`/`ALST_GT_THRES` 等状态），所以 `LTR_IGNORE` 是否能单独解开 SLP_S0 属于**待实验证伪的假设**，不能凭 LTR 数值高就直接下结论——因为 `MAIN_PLL_OFF`、`XOSC_OFF`、`USB2_PLL_OFF`、`PCIE_LOW_POWER` 等硬件时钟/PHY 条件同时为 No，其中任一都独立阻塞 SLP_S0 进入。

## 5. 最小可证伪下一步实验提案（未执行，等待用户确认）

- **实验 H2-LTR**：利用已加载 `PMCDump` 的 root sysctl `debug.pmcdump.ltr_ignore`（无需改 kext / config / SSDT，无需重启），在入睡前临时写 `LTR_IGNORE = 0x7FFBF`（或更保守只写 `CNV + XHCI + SOUTHPORT_E` = bit10|bit4|bit13 = `0x2410` = `9232`），做 3 次合盖→开盖，唤醒后立即恢复 `0`，与 B 组最近 3 轮（`HDA_PGD*` 全有、SLP_S0=0）对比 `Last SLP_S0 blockers`、`SLP_S0 residency`、`PC10` 与 `slps0-dbg` 闩锁变化。
  - 设置：`sudo sysctl -w debug.pmcdump.ltr_ignore=9232`（或 `524223` 全屏蔽非 ME 项）
  - 回退/恢复：`sudo sysctl -w debug.pmcdump.ltr_ignore=0`（或重启自动清零，PMC 寄存器不持久）
  - 风险：PMC 仅放宽入睡前对这些 IP 的 LTR 延迟容忍度检查，理论上不屏蔽 GPE/PCIe 唤醒事件；未知项是 CML 平台固件对该寄存器的预期，若出现异常立即写回 0 并重启即可完全恢复。
