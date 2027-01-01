# LTR_IGNORE 对照实验结果（H2 支线，2027-01-01）

## 目的与假设

Linux `intel_pmc_core` 在 suspend 时默认 `ltr_ignore_all_suspend=true`，写入 `LTR_IGNORE = GENMASK(ltr_ignore_max, 0)` 后清除 bit6（ME）——对应 CNP（Cannon Lake PCH，Comet Lake-H 同源）的掩码为 `0x7FFBF`。本机未运行时 `LTR_IGNORE = 0`，且 CNV（Wi-Fi）、XHCI、SOUTHPORT_E 等仍有非零 LTR 请求。假设：LTR 未忽略阻止 PCH 进入低功耗时钟门控。

实验 A/B：仅通过 `PMCDump` kext 暴露的 root sysctl `debug.pmcdump.ltr_ignore` 在每次睡眠布防期写入 `524223`（`0x7FFBF`），唤醒后立即写回 `0`。不改 config.plist、不改 kext、不重启。

注意：`PMCDump` 的 `ltrIgnoreHandler` 内部使用 18 位掩码（`0x3FFFF`），实际生效并回读为 **`262079`（`0x3FFBF`）**。被屏蔽的 bit18 是 `UFSX2`（本机无 UFS 存储），因此其余所有存在的 LTR 项（索引 0–17，含 SOUTHPORT_A–E、GBE、XHCI、CNV、ME 等）全部成功忽略。睡眠唤醒后 `LTR_IGNORE` 为 0（脚本立即写 0 且硬件睡眠状态转换亦清零），每轮实测读回值均为 `0`。

## 采集脚本

脚本已留存仓库副本：`evidence/h2-ltr-ignore-runner.sh`。
以 `osascript` 管理员权限在后台独立会话运行（脱离终端，不依赖 DSH 会话存活），通过 `Sleep count` 计数单调递增判断入睡与唤醒，避免读取 `pmset`（两次 panic 均为 `pmset` 触发 `IOReportFamily` `OSCollectionIterator::initWithCollection+0x23`）。
`LTR_IGNORE` 在每次唤醒后、脚本退出时（`EXIT/TERM/INT` 钩子）均自动写回 `0`。实验结束后已核实：
- `/tmp/h2-ltr-status.txt` 为 `ALL_DONE（3 轮已完成，LTR_IGNORE=0）`，采集进程已退出；
- 实机 `sysctl -n debug.pmcdump.ltr_ignore` 当前值为 `0`；
- `Sleep count` 由 5 依次变为 8（3 次连续睡眠）；全部 `Last sleep type = 7`（Deep Idle）；无 dark wake，唤醒原因均为 `GPE 0x24, GPE 0x6e (EC)`（合盖开盖），无新增 kernel panic。

## 三轮原始结果

| 轮次 | 完成时间 | 场景/供电 | Sleep count | 入睡期间 LTR_IGNORE | 唤醒后 LTR_IGNORE | Last sleep type | SLP_S0 `Last residency us` | PMC 硬件 `0x193C` | `Last SLP_S0 blockers at halt` | `slps0-dbg1` | `slps0-dbg2` |
| --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- |
| 1 | 07:45:37 | 合盖 ≥5 分钟 / AC | 5→6 | `0x3FFBF` | 0 | 7 | 0 | 0→0 | `("SPI/eSPI","SPA","GBE","HDA_PGD0","HDA_PGD3","CSE","CNVI")` | `0x8c9` (2249) | `0x29a` (666) |
| 2 | 07:49:55 | 合盖 ≥4 分钟 / AC | 6→7 | `0x3FFBF` | 0 | 7 | 0 | 0→0 | 同上（完全一致） | `0x8c9` (2249) | `0x29a` (666) |
| 3 | 07:58:08 | 合盖 ≥8 分钟 / AC | 7→8 | `0x3FFBF` | 0 | 7 | 0 | 0→0 | 同上（完全一致） | `0x8c9` (2249) | `0x29a` (666) |

原始逐轮输出（含 EC filter log、唤醒源、Total residency us 等）见同目录：
- `h2-ltr-cycle1.txt`
- `h2-ltr-cycle2.txt`
- `h2-ltr-cycle3.txt`

## 判读

1. **「只忽略 LTR 即可让本机进入 SLP_S0」被证伪**：三轮全部满足 LTR 已忽略条件（除本机不存在的 UFSX2 外全部 18 项），且唤醒后正确恢复 `0`，但 SLP_S0 驻留仍为 `0`（`0x193C` 硬计数零增量），`slps0-dbg` 闩锁位与未开 LTR 忽略时逐位相同。
2. LTR 不是当前第一级因果链卡点：真正未达成 Yes 的是时钟与电源硬件信号——`XOSC_OFF`、`MAIN_PLL_OFF`、`USB2_PLL_OFF`、`USB2_SUS_GATED`、`AUDIO_D3`/`XHCI_D3`/`LPIO_D3`（map0）、`HPET_XOSC_CLK_REQ`、`CLKACKS_DEASSERTED`、`PCIE_LOW_POWER`。根端口 PMCSR D3hot、NVMe L1.2、TB 6/6 下游 D3hot、PCIe CLKREQ# 全部空闲（`PCIE_CLKREQS_IDLE = Yes`）在这些条件未达成时都不足以驱动 SLP_S0。
3. 该实验本身安全（3 轮全部正常 Deep Idle 与开盖唤醒，`LTR_IGNORE` 已恢复 `0`），**实验用位开关不设为长期配置**，维持 `LTR_IGNORE=0` 现状。
