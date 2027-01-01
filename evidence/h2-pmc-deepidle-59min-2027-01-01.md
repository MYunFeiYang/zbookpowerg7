# H2 基线长睡眠样本（59 分钟 Deep Idle）的 PMC 锁存数据与自动 RTC 循环教训（2027-01-01）

## 1. 本样本时间线与结果

- 配置：基线 31 项 boot-args（原 30 项 + 纯只读 `-s0ixpmcdump`），接 AC。
- 入睡：`15:35:29` `powerd` 记录 `Entering Sleep state due to 'Software Sleep pid=14803'`（无 Sleep revert）。
- 内核 S0 唤醒：`16:34:32.919` `ACPI S0 WAKE`（持续睡眠约 59 分钟）；`Last wake source = "GPE 0x24"`，`Last sleep type = 7`（Deep Idle）。完整用户态唤醒 `Wake from Deep Idle` 在 `16:36:17`（用户输入触发 `/UserActivity Assertion`）才发生。
- halt 时未门控 blocker（过滤后报告）：**`("SPA","GBE","CSE","CNVI")`（仅 4 项）**——本次睡眠 **`HDA_PGD0`/`HDA_PGD3`/`SPI/eSPI` 均未出现在 halt blocker 列表中**；halt 门控字 `6cffb7060000701c`（byte0 = `0x6c` 而非 `0x68`，bit2 `SPI/eSPI` 也已门控）。`MPHY`/`XHCI`/`LPSS`/`SPE`/`XHCI` 等全部已门控。
- 59 分钟期间 CPU Package C-state 驻留（PMCDump MSR delta，TSC delta `9997997796710` ≈ 1h）：
  - **PC3 = 94.79%**，PC2 = 0.06%，**PC6/PC7/PC8/PC9/PC10 全部 = 0.00%**。
  - 即 CPU 封装在 95% 的时间里到了 **PC3**，到不了 PC6/PC10；瓶颈在 PCH SLP_S0/电源岛门控，而非核心 C 状态。

## 2. halt / 唤醒后 PMC 寄存器页解码（关键原始证据）

注意页基址：`PMC page address = 0xfe001000`（`0xFE001000`），4KB 缓冲内 BAR `0x1xxx` 寄存器位于缓冲偏移 `(0x1xxx - 0x1000)`（此前脚本误用 `0x1DE0` 直接当 4KB 缓冲下标已修正）。

- `SLP_S0` debug 锁存寄存器（`at halt` 与 `after halt` 两份快照一致，说明是本次睡眠期间锁存值）：
  - `DBG_0 (0x10B4) = 0x80000032`
  - `DBG_1 (0x10B8) = 0x000008c9` → 关键状态位：**`PCIE_CLKREQS_OFF_STS` (bit7) = 1（PCIe CLKREQ# 已经拉低/关闭状态已达成）**，`LPC_CLKS_GATED_STS` (bit6) = 0、**`XOSC_OFF_STS` (bit5) = 0（主晶振未关）**、**`MAIN_PLL_OFF_STS` (bit4) = 0（主 PLL 未关）**、`OC_PLL_OFF_STS` (bit3) = 1、**`AUDIO_PLL_OFF_STS` (bit2) = 0**、**`USB2_PLL_OFF_STS` (bit1) = 0（USB2 PLL 未关）**。
  - `DBG_2 (0x10BC) = 0x0000029a` → **`PCIE_LP_STS` (bit6) = 0（PCIe 未进入低功耗链路状态）**、`PMSYNC_IDLE_STS` (bit12) = 0、`CNV_VNN_REQ_STS` (bit10) = 0、`GBE_NO_LINK_STS` (bit4) = 1（网线未插，无链路）、`CSME_PG_STS` (bit1) = 1、**`MPHY_CORE_PG_STS` (bit0) = 0（ModPHY 核心电源门控未完成）**。
- `PPRSR0 / PPRSR1`：halt 时 `0x98480093 / 0xe38fbfc7`，唤醒后 `0x00480093 / 0xe38fb700`（bit27/28/31 等差异对应醒后 OS 驱动恢复电源请求）。
- `MODPHY_PM_CFG1 / CFG2`（`0x10C0 / 0x10C4`）：`0x00000000 / 0xffffffc0`（原始值留档，未做未核实解释）。
- **重要测量坑**：`S0ixStandby` 读到的 LPIT SystemMemory residency counter（`0xfe00193c`，其上报 frequency 仅 `9580 Hz`）在睡眠前后均为 **`0`**（`Residency counter at start = 0`、`at wake = 0`、`Last residency us = 0`）。因此**本机 `Last residency us = 0` 不代表 Deep Idle 没睡够，而是该 LPIT 固件计数器地址/时钟在本 HP BIOS 下不走字**；真实 C-state 驻留必须以 PMCDump 的 MSR `0x60d/0x3f8/...` 差值为准。

## 3. 关于 PC10=0 的判断依据（回答验收标准第 3 条）

- 清醒空闲时本机可达 PC10（历史测试短时 PC10 非 0，且 59 分钟睡眠中 PC3 高达 94.79%——CPU 核心与 C-state 硬件本身能深层睡眠）。
- 但 halt 时 **PCH SLP_S0 FSM 条件未全部满足**：已达成 `PCIE_CLKREQS_OFF_STS`（CLKREQ 已低）与部分域门控（XHCI、LPSS、SPE、SPI/eSPI、HDEF 等 23+ 个域），却卡在 **`PCIE_LP_STS=No`、`MPHY_CORE_PG_STS=No`、`XOSC_OFF_STS=No`、`MAIN_PLL_OFF_STS=No`、`USB2_PLL_OFF_STS=No`**，以及 `SPA`、`GBE`、`CSE`、`CNVI` 门控位为 0，和大量 CSME 私有域（`CSME_USBR/SUSRAM/RTC/PSF` 等）未门控。
- 上游 issue #22 维护者与本机证据一致：**这是 PCH/CSME/PMIC 平台电源序列在 macOS 电源路径下未闭合的限制**（macOS 不像 Linux 内核那样完整执行 CSME D0i3 请求与 BIOS PMC S0ix 条件序列），而非单纯 S0ixStandby 少加一个 PCI D3hot 参数。当前 kext 路径（包括我们的 `-s0ixrpd3`、`-s0ixhdapm`）已经能把 PCI 层能关的都关到 halt 门控状态，剩下的卡在 PCH/CSME FSM 的上游条件。

## 4. 为什么放弃全自动 RTC 唤醒循环，改用合盖→开盖 A/B（与 H1 相同方法）

本轮两次无人值守 RTC 自动循环暴露本机固定行为，不适合拿来做每轮 5 分钟的对照实验：
1. 本机 `System Sleep Timer` 被设为 **1 分钟**，闲置睡眠定时器与脚本显式睡眠叠加会产生 `Sleep revert` 风暴（第一轮因此 3 分钟无法入睡）。
2. 即使关掉闲置定时器后成功入睡（本次 59 分钟长睡），到点 RTC 闹钟（15:40:25）**没有在预定时间把机器完整唤醒**；真正内核 `ACPI S0 WAKE` 拖到约 54 分钟后才发生，醒来后 powerd 也不产生完整 `Wake from Deep Idle`（`UserIsActive` 缺失），维持在 dark/maintenance 态并很快回睡，导致用户态脚本的循环计数与唤醒检测失真。
3. 相反，H1 的「人工合盖睡眠 → 开盖唤醒」在本机 **10/10 干净成功**，每次唤醒都有明确 `Wake from Deep Idle`、halt blockers、halt PMC 页、MSR PC 驻留和 `WakeTime`，且每轮只需合盖睡 **60–90 秒**、开盖 10 秒，5 轮约 10 分钟即可完成，噪声小、效率高。
