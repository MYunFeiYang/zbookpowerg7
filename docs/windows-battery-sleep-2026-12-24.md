# Windows 电池供电睡眠实测（2026-12-24 09:07 `sleepstudy.html`）

> **⚠ 已被 2026-12-24 13:03 的完整测试推翻（本文 §3 第 2–4 条作废）**：那次 302.56 s / 347 mWh（4.13 W）样本只有 5 分钟、HDMI 在线、没有 HW DRIPS 字段，不能当判据。当天 12:42–13:03 的干净测试：HW DRIPS 98.47%、平均 0.646 W、退出原因 Lid、无虚假唤醒 ⇒ **Windows 进得了深 S0ix**。结论与数据见 [windows-sleep-test-result-2026-12-24.md](windows-sleep-test-result-2026-12-24.md)。本文的 4.13 W 只作为「带 HDMI + 短样本」的历史记录保留。

## 1. 数据来源

用户已重跑 `powercfg /sleepstudy /output ...`，生成 `sleepstudy.html`（471,480 B，mtime 2026-12-24 09:07:36），覆盖 2026-12-17 09:07 至 12-24 09:07 共 7 天，其中新增一段**拔 AC、电池供电**的合盖睡眠。未生成新的 `battery-report.html`（仍是 12-23 16:41 旧版）。

`var LocalSprData` JSON 已解出到 `/tmp/spr2.json`。`SESSION_TYPE_NAMES` 映射：0=Active、1=Screen Off、2=Sleep、7=Shutdown、11=Report Generated。

## 2. 关键证据

| 项目 | 数值 |
|---|---|
| Scenario 15（Type 2 = Sleep，DRIPS） | `OnAc=false`，`Enter=Transition To Sleep`、`Exit=Lid`，`LidState=Closed`，`ExternalMonitorState=Connected` |
| 时段（本地） | 2026-12-24 09:02:26 → 09:07:29，**302.56 s（5.04 min）** |
| 电量 | `EntryRemainingCapacity=65774 mWh` → `ExitRemainingCapacity=65427 mWh`，**Δ=347 mWh** |
| 功率 | 347 mWh / 302.56 s = **4.13 W**（EnergyDrains 同段 306 s / 347 mWh = 4.08 W） |
| `Activity` | 0（无活跃计数） |
| BlockerGroups | `Audio Activity / PDC Phases / Activators / FX Devices / Processors / PEP Pre-Vetoes / SOC Subsystems` **全部 blockers=0** |
| `HasTraceSessionData` | false（无 DRIPS residency 直方图） |

注意前一段 Scenario 13（09:02:17–09:02:21，`OnAc=true`，65879→65774，Δ105 mWh）是拔 AC 瞬间的 `FullChargeCapacity` 重标定（65774 即满充容量），不是真实耗电，不得计入睡眠功耗。即使从 347 mWh 中扣掉约 10 s 开合盖过渡（按 10 W 计 ≈ 28 mWh），纯睡眠仍约 **3.8 W**。

## 3. 判读

1. 与 macOS 对比：macOS 18:13 最全联合拔 HDMI `pkg_mw=888 mW`（不含整机），此前整机电池法约 2.244 W；**Windows 电池睡眠 4.13 W ≈ macOS 整机的 1.84×**，远非「基本不掉电」。所谓 Windows 不掉电是接电观察的错觉（AC 下电源来自适配器，电池不放电；12-23 16:36–16:48 三段 DRIPS 电量全部恒定 65601 mWh）。
2. Windows PEP 无 blocker 报告却仍 4.13 W ⇒ 固件/Windows 同样**没有进入深度 S0ix（PC10 + SLP_S0）**，而是停在浅 S0ix/Connected Standby（Wi-Fi/维护任务/设备唤醒路径维持供电）；`ConnectedStandby=True` 与 `powercfg /a` 报「待机 (S0 低电量待机) 连接的网络」一致。
3. 这彻底推翻「硬件/BIOS 支持深度 S0ix、只有 macOS 不行」的前提，也解释了 macOS 所有联合实验为何永远 `PC6–PC10=0 / SLP_S0_RES=0`：**不是 macOS 少调了某个旋钮，而是这台 ZBook Power G7（CML-H + T75 01.25.00）在 Windows 原生 PEP 下也达不到深 S0ix**。
4. 对比 Windows 接电 12-23 16:44:21–16:48:09 的三段 DRIPS（总计 482 s，blockers 全 0）与电池 302.56 s 同为零 blocker，说明 AC/DC 差异不改变其浅待机本质；电量百分比视觉上「几乎不变」只看 5 分钟（0.53%/5min ≈ 0.106%/min，整夜 8h ≈ 51%）会造成误判。

## 3.1 测量伪影复核（用户 m01274 质疑「会不会是测量问题」）

支持「真实耗电」的内部证据：睡眠窗内 `EntryFullChargeCapacity = ExitFullChargeCapacity = 65774`（无容量重标定），`RemainingCapacity` 单调下降 347 mWh，`Activity=0`，`LidState=Closed`、`ExitReason=Lid`。105 mWh 的容量跳变发生在**拔 AC 之前/瞬间**（65879→65774），已排除在睡眠窗外；BMS 在拔电后的 SOC 滤波 settling 通常只有几十 mWh，不足以解释 347 mWh。

但确实存在两个**条件混杂 / 未排除的测量风险**，因此 4.13 W 暂应标为「一次性 5 分钟样本」而非定论：
1. `EventLog.ExternalMonitorState = Connected`：Windows 这次是**外接 HDMI 在线**下合盖睡眠，与 macOS 18:13 拔 HDMI 那次条件不同；Modern Standby 可能为外接显示/LSPCON 维持供电（属真实耗电，但是可去掉的负载，不是同一基线）。
2. 仅 302.56 s，且 `HasTraceSessionData=false`（无 DRIPS RAPL 直方图），无法区分「恒定 4 W」与「起始滤波跳变 + 周期性维护突发」。

独立交叉验证手段：重跑一次**拔 HDMI + 拔 AC + 合盖 20–30 min**，然后同时出 `powercfg /batteryreport`（其 Battery drains 表用独立估算器给出 mW，与 sleepstudy 的 ΔmWh/Δt 互为校验）与新的 `powercfg /sleepstudy`；若两条曲线都是线性、量级一致，则 4 W 成立，若呈阶跃后持平则是 BMS 伪影。

## 3.2 用户 m01302 转向「具体耗电点 / 最好情况」的口径校正

- **不要把 4.13 W 与 11 月 macOS 3.6 W 直接比**：macOS 当前整机基线已降到 **2.244 W**（12-21→22，`cstates=0x1ff` 后，README.md:55），包级 RAPL 0.886–0.888 W；Windows 4.13 W 是**带外接 HDMI、5 分钟短窗**的未复核值，且两个系统的整机口径都缺设备级归因。
- 具体耗电点以 macOS 唯一一次实测 RAPL 分解为骨架（`docs/sleep-rapl-first-measurement-2026-11-23.md`、`docs/core-c6-vs-package-c3-2026-11-23.md`），并区分「11-23 实测（3.6 W 时代）」与「当前（2.244 W 时代）」两个截面。
- 最好情况：当前实测最好 2.244 W / 包 0.886 W；若软件真能进 PC6，旧推断整机 2.81–3.04 W **已被现状超越**，说明剩余 S0ix 空间很小；真正的最低档是 S5 关机 ≈0.2 W（12h≈2.4 Wh）。参考锚点：Framework 13 Intel RPL-P + Linux S0ix 98.9% = 0.53 W、M2 Pro/Max Mac = 0.38 W ⇒ 说明这是「AOAC 固件 + 无 PEP」的地板，不是 i7-10750H 的硬件物理地板。

## 4. 影响与下一步

- 优先级重排：继续在 macOS 追 PC6 已无对照依据；若要解决睡眠耗电，应转向**真 S3 / S4** 或降低浅 S0 待机本身（切断网络待机、禁用唤醒源、睡眠时关闭外设/背光/LSPCON）。
- 可量化验证项：`powercfg /a` 是否列出 S3（当前只列 S0 低电量待机 + 休眠 + 关机）；Windows 拔网线/关 Wi-Fi 后同法测电池睡眠，看 4.13 W 回落多少；macOS 侧关 Wi-Fi/蓝牙后测电池睡眠是否同样回落。
