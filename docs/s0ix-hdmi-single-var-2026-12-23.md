# 拔 HDMI 单变量实验（2026-12-23 18:13 唤醒）

## 1. 设计

在 `docs/s0ix-maximal-joint-test-2026-12-23.md` 的 15:52 最全联合运行时配置上，仅改变「外接屏 PHL 241B8Q（HDMI + LSPCON 8.41）在线 → 拔线、只留内屏」一个变量，验证显示引擎/LSPCON 是否为 PC3→PC6 的缺失必要条件。零 EFI/ESP/plist 改动，`enable=0` 已归零，唤醒后已恢复 `HDA PGCTL=0x1b` 与 `ifconfig en0 up`。

## 2. 读数对照

| 指标 | 15:52 基线（双屏在线） | 18:13 拔 HDMI |
|---|---|---|
| 睡眠时长 | 199,399 ms | 227,623 ms |
| `pkg_mw` / `core_mw` / `psys_mw` | 886 / 0 / 286 | 888 / 0 / 280 |
| `pc` 分布 | `2:0,3:1002,6:0,7:0,8:0,9:0,10:0` | `2:1,3:1001,6:0,7:0,8:0,9:0,10:0` |
| `SLP_S0_RES(0x193C)` | 0 | 0 |
| `LTR_IGNORE(0x1B0C)` | 0x8 | 0x8 |
| `SLP_S0_DBG 0x10B4/10B8/10BC` | 80000032 / 00000ac9 / 0000028a | 80000032 / 000008c9 / 0000028a |
| 唤醒 | `reason=0x1 userwake=2 mwait_fail=0` | `reason=0x1 userwake=2 mwait_fail=0` |
| `cfgw` / `l12` / `idle` | 12/1 / 1/1/0 / `idleWait=2` | 12/2 / 1/2/0 / `idleWait=2` |

## 3. 判读（按 `docs/s0ix-experiment-methodology.md`）

拔 HDMI 并入最全联合集后，包级仍 `PC3≈100% / PC6–PC10=0 / SLP_S0_RES=0`，功耗无实质变化（888 vs 886 mW）。按「测点未饱和才判读」纪律：这只能说明**拔掉外接屏+HDMI LSPCON 不是充分条件**，不能在饱和基线下断言显示引擎/LSPCON 与 PC3 上限无关；但它闭合了运行时唯一未测的显示侧充分性假设。

下一步应补同机 Windows **电池供电**（拔 AC）睡眠实测（`powercfg /batteryreport` + `/sleepstudy`），把「Windows 基本不掉电」从接电观察变成可量化的同机对照，再决定切设备低功耗编排还是 CPU/PCU 侧。
