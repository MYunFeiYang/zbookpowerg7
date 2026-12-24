# Windows 侧复核清单（2026-12-24）

> 可直接照抄的逐步命令卡与两个一键批处理见 [windows-verification-runbook.md](/Volumes/Common/workplace/zbookpowerg7/docs/windows-verification-runbook.md) 与 `sleep-probe/win-sleep-prep.cmd`、`sleep-probe/win-sleep-collect.cmd`。本文保留判读规则与陷阱说明。

## 0. 目的与要回答的三个问题

Windows 不是优化目标，而是验证「同硬件 capable」这条 macOS 追 PC6 前提的**同机对照**。现有 12-24 09:07 `sleepstudy.html` 里那段电池睡眠（302.56 s / 347 mWh ≈ 4.13 W）是单次短样本，带外接 HDMI、无 RAPL 分项、无 HW DRIPS 字段，因此**既不能坐实也不能证伪**。一次复核要同时回答：

1. 4.13 W 是真耗电还是 BMS 滤波/短窗伪影？
2. Windows 睡眠时**具体耗电点**在哪（锚到设备/激活器/平台状态，不是总瓦数）？
3. Windows 在这台机器上**最好情况**能到什么状态与多少瓦？

零配置改动、零 BIOS/EFI 改动；除可选的 WPR 轨迹外全是只读报告。

## 1. 前置条件

- **管理员 CMD 或 PowerShell** 运行全部命令（SleepStudy 报告要求提权）。
- **拔掉 HDMI**（与 macOS 18:13 那格对齐，消掉 `ExternalMonitorState=Connected` 这个条件混杂）；内屏合盖。
- 先查 `powercfg /q SCHEME_CURRENT SUB_SLEEP HIBERNATEIDLE`：`Current DC Power Setting Index` 必须为 `0`，否则睡到一半会被「Hibernate after」切换成休眠，样本作废（记录原值，不改）。
- 睡眠期间不要开盖、不要插 AC；若要做「最好情况」的第二格，再单独断 Wi-Fi 重复一次。

## 2. 睡前列只读快照

```bat
powercfg /a
powercfg /waketimers
powercfg /devicequery wake_armed
powercfg /lastwake
powercfg /requests
powercfg /q SCHEME_CURRENT SUB_SLEEP HIBERNATEIDLE
```

记下 `powercfg /a` 原文（已知：仅「S0 低电量待机连接的网络 / 休眠 / 快速启动」，S3 被 AOAC 压住）与已武装唤醒设备清单。

## 3. 主测：拔 HDMI/DP/USB-C 显示与 USB 设备 + 拔 AC + 合盖 90–120 min（至少 60 min）

- 5 分钟太短，BMS 拔电后的 SOC 滤波 settling 和周期性维护突发都无法分离；≥30 min 才能看线性度，≥1 h 才可能拿到 SleepStudy 的 residency 字段。
- 可选同时启动 WPR 轨迹（要设备级归因时做；需先装 Windows Performance Toolkit）：

```bat
wpr -start Power
```

- 开盖唤醒、登录后先停轨迹再出报告：

```bat
wpr -stop C:\Reports\standby.etl
powercfg /sleepstudy /duration 7 /output C:\Reports\sleepstudy-20261224-hdmi-off.html
powercfg /batteryreport /output C:\Reports\battery-20261224-hdmi-off.html
```

注意：`powercfg /sleepstudy` **没有 `/trace` 参数**（语法只有 `/output`、`/xml`、`/duration`、`/transformxml`，见 [Microsoft Learn: powercfg command-line options](https://learn.microsoft.com/en-us/windows-hardware/design/device-experiences/powercfg-command-line-options)）；轨迹必须走 WPR 的 `Power` profile，见 [Microsoft Learn: Using WPA to analyze Modern Standby](https://learn.microsoft.com/en-us/windows-hardware/design/device-experiences/using-windows-performance-analyzer-to-analyze-modern-standby-issues)。

## 4. 判读规则（拿到 HTML 后我按这些算）

| 问题 | 判据 | 结论口径 |
|---|---|---|
| 4.13 W 是否真实 | `sleepstudy` 电池段 `ΔmWh / (Duration/1e6 / 3600)` 与 `batteryreport` 的 Battery drains 表独立估算器是否量级一致；长睡是否线性而非「起始阶跃后持平」 | 两者一致且线性 ⇒ 真耗电；阶跃后持平 ⇒ BMS 伪影 |
| 是否进深 S0ix | 该段 metadata 是否含 `Info.HwLowPowerStateTime` / `Info.SwLowPowerStateTime`（单位 100 ns，除以 1e7 得秒，与 `Duration` µs 对照）。`HW% = Hw / (Duration/1e6)` | 有值且 HW ≥90% ⇒ 硬件 DRIPS 达标；无字段或 HW <80% ⇒ 未进深 S0ix（注意：本机 12-24 报告元数据仅 25 项、缺该字段，本身即一条证据） |
| 具体耗电点 | ① `BlockerGroups` 里 `[FX Devices] / [SOC Subsystems] / [Processors] / [Activators]` 的 `ActiveTimePercent`；② 若有 `standby.etl`，WPA 的 **Platform Idle State**（DRIPS 驻留）、**DRIPS graph**（Top activators / devices 的 `% Reason Time`）、**Device Dstate** | 锚到具体设备/激活器；此前 4.13 W 那段的 7 组 blocker 全为 0，说明不是单点驱动阻塞，而是平台状态级开销 |
| 最好情况 | 断 Wi-Fi（并关掉「网络待机」）再重复一格；与 `powercfg /a` 允许的 S4 休眠对照 | S0 侧最低瓦数 + S4 侧最低瓦数分别给出 |

Microsoft [Modern standby SleepStudy](https://learn.microsoft.com/en-us/windows-hardware/design/device-experiences/modern-standby-sleepstudy) 的分级：DRIPS <80% 或掉电 ≥1%/h 为红；80–94% 或 0.33–1%/h 为黄；其余为绿。本机 12-24 那格 347/65774 = 0.528%/h 折合 6.3%/h 外推，属红档（但样本太短，须复核）。可用的解析脚本（`residency.py` / `blockers.py`）见 [tsvinc: Read S0ix residency and drain from powercfg /sleepstudy](https://tsvinc.dev/guides/sleepstudy-s0ix-residency-drain/)。

## 5. 已知陷阱

1. **只看 `Type=2` 且 `OnAc=false`**：`Type=1` 是 Screen Off（AC 下常是关屏未睡），把它算进去会得出「HW DRIPS=0」的错误结论。
2. **AC 段看不到瓦数**：电池不放电，`Entry/ExitRemainingCapacity` 恒定，不能当省电证据。
3. **拔 AC 瞬间的容量重标定**：12-24 09:02:17–09:02:21 的 105 mWh（65879→65774）是 `FullChargeCapacity` 重标定，不算睡眠耗电；睡眠窗内 65,774 保持不变才算真实放电。
4. **短睡无 residency**：十几秒到几分钟的段经常没有 `Info.HwLowPowerStateTime`；≥1 h 的段才有判读力。
5. **别顺手改 S3/注册表**：`powercfg /a` 显示 S3「当支持 S0 低电量待机时禁用」，改 `PlatformAoAcOverride` 属于高风险固件编排试验（`docs/firmware-facts-ledger.md:299` 已建议封板），此清单不碰。

## 6. 回报给我什么

把 `sleepstudy-*.html`、`battery-*.html`（以及若有 `standby.etl`）放到工作区 `/Volumes/Common/workplace/zbookpowerg7/`，回一句「跑好了」即可；我按第 4 节解析并把三个问题的答案写进 `docs/windows-battery-sleep-2026-12-24.md`。
