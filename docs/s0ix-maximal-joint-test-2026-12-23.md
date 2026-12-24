# 最全运行时联合实验（2026-12-23 15:52 唤醒）

按 [S0ix 实验方法论](s0ix-experiment-methodology.md) 的「先联合充分、再逐项减法」执行：把此前所有 plausible 必要条件（含被旧单因素实验「排除」的 GbE 断链与 LTR_IGNORE）一次性全开，目标是先拿到一次 PC6+ 成功基线，再做减法。

## 1. 本次 armed 组合（零重启、全运行时）

| 类别 | 值 |
|---|---|
| 路径 | `enable=1 wait=2 idle_wait=2 idle_off=1 idle_cb=1 idle_ecwake=1` |
| 计时器 | `hpet_fix=1`、`pit=1` |
| 设备 D3hot | `cfgw` 11 条：`0:4.0:d4` `0:12.0:54` `0:14.2:84` `7:0.0:84` `4:2.0:84` `4:1.0:84` `4:0.0:84` `3:0.0:84` `0:14.3:cc` `0:16.0:54` `0:1c.0:a4`，全 `=3/3` |
| 音频 | `cfgw` 第 12 槽 `0:1f.3:48=00fb09ff/00fb09ff`；MMIO `PGCTL@0xF00FB044=0`（唤醒后写回 `0x1b`） |
| 链路 | `l12=00:1b.0`、`l12_awake=1`（NVMe ASPM/PCI-PM L1.2，唤醒态也开） |
| LTR | `LTR_IGNORE@0xFE001B0C=0x00000008`（Linux `cnl_suspend` 的 GBE bit3） |
| GbE | `ifconfig en0 down`（`status: inactive`，唤醒后 `up` 恢复） |
| 诊断/杂项 | `pci_diag=0`、`pmc_diag=1`、`dark_quiet=1`、`safety=0` |

## 2. 判读结果：**联合充分集失败，PC6+ 仍未出现**

- 睡眠 **199,399 ms（3.32 min）**，AC 供电，正常唤醒（`reason=0x1`、`userwake=2`、`mwait_fail=0`）；唤醒后已恢复 `PGCTL=0x1b` 与 `ifconfig en0 up`。
- `pc=2:0,3:1002,6:0,7:0,8:0,9:0,10:0` ⇒ **PC3 占 100%，PC6–PC10 全 0**。
- `pkg_mw=886`、`core_mw=0`、`psys_mw=286`（与上次 900 mW 基本同档，无实质下降）。
- `cfgw=12/1`（12 条全部执行 1 次）、`l12=1/1/0`、`l12_awake=1/1`、`idle_off=1/22/0x0`（22 个非引导核已 off）、`idle=7/2/2/0x520/0x100/2/2/0x0`（`idleWait=2`、`idleWaitUsed=2`，确实走中断驱动 MWAIT C10）、`mwait=4`。
- PMC：`SLP_S0_RES(0x193C)=0`（PCH 从未进 SLP_S0）；`LTR_IGNORE(0x1B0C)=0x00000008` 全程保持；`SLP_S0_DBG 0x10B4/10B8/10BC = 80000032/00000ac9/0000028a` 前后不变（§14.4 已证此表依赖 C10 entry、属循环判据，不作依据）。
- PCI 睡眠快照：`00:1f.6` GbE、`00:1f.3` HDA、`01:00.0` NVMe 等均 D3；TB3 桥 `03:00.0/04:*/07:00.0` 经 cfgw 仍 D0（但 `L1SS` 与链路状态已受控）。

## 3. 结论与纪律

1. **上述全部运行时因素合起来也不是充分条件**：睡眠期 PCI 遍历、`LTR_IGNORE` 严值聚合、HDA CGCTL/PGCTL、GbE 链路、HPET/PIT 轮询、NVMe L1.2、暗唤醒重睡、设备 D3hot、核心 C7、非引导核 off 全都已处理，包级仍钉在 PC3。
2. **现在不能做减法**：减法的前提是成功的联合充分基线；没有成功基线时逐项删除只会重犯单因素错误。
3. **剩余未测轴在运行时之外**，与 `core-c6-vs-package-c3-2026-11-23.md:98` 的历史推断一致：卡点在 **BCLK 关断 + IMVP VR 降压（PCU 经 SVID/IMVP 与主板 VR 协商，macOS 无对应驱动）**，或 CPU 侧 C10 虽由 MWAIT 请求但 PUNIT 未协同、或 EFI 级 PEPD `_DSM`/XOSI 缺失。下一步应先在睡眠期直读 CPU 侧 package residency MSR（0x3F8–0x3FA / 0x60D / 0x630–632）与 MCHBAR+0x5D30 ILTR Override，确认 CPU 侧到底到了哪一层，再决定是否值得 EFI 级 PEPD 实验；任何 EFI 改动都要重启并单独记录。

## 4. 与历史多次睡眠数据的交叉印证

本次不是孤立阴性，历次独立实验（含两组真正的联合实验）读数高度一致：

| 实验 | 条件 | 结果 |
|---|---|---|
| `deepidle-power-audit-2026-11-12.md` §920 | **Linux 7.2.5 联合叠加**：关 Radeon/gmux iGPU、TB 两控制器压到 macOS 同款 D3、LTR_IGNORE 全 IP `0x1fbdf`、IRTL 调低、MSR 0xE2、i915 零引用、XHCI idle、DPMS off、rfkill、组合叠加 | `PC3 98.8–99%`、`PC6..PC10=0`、3.5W；核心 CC7 99.6%、GFX RC6 99% |
| 同上 §919 | **同机同固件对照**：MacBookPro14,3 (KBL-H + SPT-H PCH, Apple 固件) macOS 13.7.8 空闲 | `PC10 ~81%`（拔外设）/ `PC7 ~95%` @ ~0.2W ⇒ 硬件 capable，但 Linux 联合叠加仍卡 PC3 |
| `pmcdump-v16...` §15 | `en0 down` 断链 11.6 h，`GBE_NO_LINK=1` | `PKGC_C6_ENTRANCE=0`、`slps0-res=0` |
| 同上 §66 / audit §1670 | 5 个 LTRcap 设备 + TB 全注入，483 s AC | `C3:99%`、`PC6..PC10 MSR 全零`、`slps0-res=0` |
| audit §67 | PMC `LTR_IGNORE=0x7FFFFF` 全放通，176 s AC | `C3:97%`、`C6–C10=0`、`slps0-res=0` |
| `sleep-power-final-2026-11-20.md` §四 | 用户态 D3/LTR/ASPM、L1.2 substates、EC GPE 阻断 v3（电池 18m46s）、0xE2、CPUFriend、器件裁剪 | 全部阴性；v3 为 `C2 21% / C3 78% / C6–C10 0` |
| 12-21→22 夜间 | `cstates=0x1ff` 后核心 CC7 100%、`core_mw=0` | 包级仍 PC3，`pkg_mw≈0.87–0.94W` |
| **本次 12-23** | **macOS 侧最全运行时联合（`pci_diag=0` 无自伤探头）** | **`PC3 100%`、`PC6–PC10=0`、`SLP_S0_RES=0`** |

⇒ 两组真正的联合充分集尝试（Linux 全叠加 + 本次 macOS 全armed）独立得出同一结论；外加十余次单因素/组合实验，包级从未出现 PC6+。据此可把「某个运行时设备/计时器/LTR 参数单独挡路」降到很低权重，剩余嫌疑集中在 CPU/PCU 侧 BCLK+VR 协同与固件 PEPD 层。

唯一未跑的运行时轴是 `machdep.xcpm.maxbusdelay=4294967295`（§68/§829-③），但 §1527 实测该 oid **只读**、无法写入，且 §1240 反汇编已证睡眠路径 `xcpm_cpu_halt` 入口会把 MCHBAR+0x5D30 清零 ⇒ 该 override 不是睡眠期卡 PC3 的门。
