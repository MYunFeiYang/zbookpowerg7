# Windows 本机睡眠实测结果（2026-12-24）

> 数据来源：`zbook-power-check/`（12:42 prep，13:03 collect，Windows 11 26100.9974 / BIOS T75 01.25.00）。
> 主证据：`sleepstudy-20261224.xml` 的 ScenarioInstances[23]、`sleepstudy-20261224.html` 内嵌 JSON、`13-system-last400.txt`（GBK）、`battery-20261224.html`。
> 本页回答 `docs/s0ix-problem-solving-methodology-v2-2026-12-24.md` 的 H6：**「Windows 在本机也进不了深 S0ix」——已证伪。**

## 一、判决

**Windows 在本机成功进入了深 S0ix（DRIPS）**：20 分 26 秒的睡眠里硬件低功耗状态占 **98.47%**，整机平均 **0.646 W**，唤醒原因只有开盖（Lid），期间无虚假唤醒。

⇒ 平台、BIOS、EC、内存、PCH 都支持深 S0ix。macOS 停在包级 PC3 的阻塞点**在 macOS 这一侧的软件/驱动**（IOSF fabric 没被 block），不是固件/硬件天花板。

**一个必须记住的限定**：这次是 Windows 自己断网的「disconnected standby」（12:42:21 连接状态被 Adaptive Connected Standby 置为 Disconnected，12:42:44 Wi-Fi/Ethernet/蓝牙断电；`EnergySaverInStandby=True`、`ConnectedStandby=False`）。所以它证明的是「**网络关掉时**平台能进深 S0ix」；「Wi-Fi 保持连接时能否同样深」还没测过。

**这不是用户关了 Wi-Fi**：Wi-Fi 在睡眠前后都是开着、连着的（唤醒 13:02:55.153 连接状态 Connected，13:02:55.4 Wi-Fi 恢复）。Microsoft 文档写明：Windows 10 2004 起 Adaptive Connected Standby (ACS) 是 Modern Standby 在电池下的默认连接策略，Windows 在睡眠中静默网络活动、唤醒时立即可用（[Network connectivity](https://learn.microsoft.com/en-us/windows-hardware/design/device-experiences/modern-standby-network-connectivity)）。System Power Report 的「Networking in standby」字段就是看这个——本次会话值为 **False**（`Settings.ConnectedStandby=False`，HTML 里标签为 "Networking In Standby"）。要让 Windows 在睡眠中保持网络，按文档需开启远程桌面或让某个 UWP 应用「始终」在后台运行（本次 `RemoteDesktopEnabled=False`）。

## 二、关键数字（ScenarioInstances[23] / Session 25）

| 项 | 值 | 说明 |
|---|---|---|
| 进入 / 退出 | 12:42:35.308 → 13:02:56.297（本地） | Kernel-Power 566：会话 3→4；退出 507 原因 **Lid** |
| 时长 | 1225.994 s（20 分 26 秒） | XML `Duration` 单位 100 ns |
| 硬件低功耗 | 1207.226 s = **98.47%** | `HwLowPowerStateTime` |
| 软件低功耗 | 1206.207 s = 98.39% | `LowPowerStateTime` |
| 放电 | 61443 → 61223 mWh = **220 mWh** | 平均 **646 mW**（XML `EnergyDrain=646` 就是平均功率 mW，不是能量；已用 Active 段 168.7 s / 1390 mWh → 29.7 W ≈ 29785 校验） |
| 进入原因 / 退出原因 | Transition To Sleep / Lid | `CsEnterReason=0x101`、`CsExitReason=0xf` |
| 退出时延 | 总 1256 ms；屏幕亮 1134 ms；显示器上电 1132 ms；resiliency exit 121 ms；DAM 1 ms | `MSExitPerformance` |
| 阻塞计数 | `PreVetoCount=0`、`DirectedDripsTransitionCount=0` | |
| 唤醒时延 | Max Wake IRP 91–110 ms；Max SetPowerOid 3168 ms | 设备表 |

### 能耗拆解（`SrumData.EnergyMeterData`，session 25）

| rail | EnergyConsumption（mJ） | PowerConsumption（mW） |
|---|---|---|
| RAPL_Package0_PKG | 52272 | **42** |
| RAPL_Package0_PP0 | 36854 | 30 |
| RAPL_Package0_PP1 | 197 | 0 |
| RAPL_Package0_DRAM | 725833 | **592** |

单位经对照 Active 段验证：PowerConsumption=mW、EnergyConsumption=mJ（14855396 mJ / 482.12 s = 30.82 W）。DRAM 0.592 W + PKG 0.042 W ≈ 0.634 W，与电池侧 0.646 W 自洽。**睡眠期的大头是 DRAM（592 mW），封装只占 42 mW。**

### 阻塞项（全是进入/退出瞬间的零头）

TopBlockers 的 ActiveTime 单位是 100 ns：Low Power Phase 5.38 s、Ethernet 4.59 s、HDA 4.10 s、xHCI 1.85 s、PDC activator 1.13 s、NoHwDrips.C10 2.35 s、WCMNetActivation（Wi-Fi）1.14 s、NDIS 1.14 s、USB Root Hub 1.71 s、Bluetooth HS14 1.58 s。
阶段占比：Resiliency Phase 99.1%、Low Power Phase 0.4%。Drips 桶：16 min 70%、4 min 24%、1 min 4%、16 s 1%。
设备表：I219-LM、AX201、HDA、xHCI→Root Hub→Bluetooth 都只在前几秒出现活动；Wi-Fi 有 1 次 Spurious Wake（无指示原因）、Power Transitions 2。SoC 子系统 `NoHwDrips.C10`（USB2 PHY / eMMC / UFS / CNVi）也只有 2.35 s。

## 三、事件时间线（`13-system-last400.txt`，时间已本地化）

| 时间 | 来源/ID | 内容 |
|---|---|---|
| 12:42:16.353 | Kernel-Power 506 | 进入新型待机，原因 **Lid** |
| 12:42:21.797 | Kernel-Power 172 | 备用连接状态：**Disconnected**，原因 Adaptive Connected Standby |
| 12:42:30.258 | Kernel-Power 507 | 退出新型待机，原因 **Austerity Battery Drain Budget Exceeded** |
| 12:42:30.262 | Kernel-Power 506 | 再次进入新型待机（同一原因） |
| 12:42:35.308 | Kernel-Power 566 | 会话 3→4（即 ScenarioInstances[23] 起点） |
| 12:42:41.678 | Kernel-Power 172 | 连接状态 Disconnected，原因 Policy Setting |
| 12:42:44 | Netwtw10 7025/7026、e1dexpress 27、BTHUSB 18 | Wi-Fi / 有线 / 蓝牙下线 |
| 13:02:55.153 | Kernel-Power 172 | 连接状态 Connected |
| 13:02:55.4 | Netwtw10 7021 | Wi-Fi 恢复 |
| 13:02:56.215 | TPM 17 | 「TPM 硬件无法执行 TPM 命令」（唤醒瞬间，仅记录） |
| 13:02:56.297 | Kernel-Power 507 / 566 | 退出新型待机，原因 **Lid**；会话 4→5 |

**前 13.9 秒那次短睡眠是 Windows 的策略行为，不是硬件问题**：电量 93% 落在 High 区（≥90%），该区 Hibernate Budget 设 0% ⇒ Restricted Standby 预算为 0 ⇒ 立刻被「Austerity Battery Drain Budget Exceeded」踢出再进入。XML 的 `Battery Updates` 里 Hibernate Reject Reason =「Budget Action Disabled At High Battery」。之后 5 秒进入正式睡眠并稳定 20 分钟。

## 四、电池报告旁证

`battery-20261224.html`：12:42:16 进入 Connected standby（94%，61,617 mWh），12:42:42 转 Suspended（93%，61,443 mWh），13:03:07 生成报告（93%，61,443 mWh）。「Battery usage」表只列了 12:42:16 那 26 秒的 174 mWh（进入阶段，≈24 W 的瞬时开销），睡眠段的 220 mWh 取自 SleepStudy 的 Discharge。电池计量在睡眠中同样不刷新（与 macOS 现象一致）。

## 五、对 macOS 工作的意义

- macOS 侧当时（11 月）实测：拔电 S0ix 睡眠整机 **3.61–3.70 W**，封装 2.06 W，包级停在 PC3，PCH IOSF_NOT_BLOCKED。对照 Windows 接电 **0.646 W** ⇒ 差距约 5.6 倍，**全部来自包级没离开 PC3**，不是"平台本来就费电"。（口径补充：3.6 W 是拔电电池法、0.646 W 是接电；12-21 后 macOS 拔电已降至约 2.24–2.52 W，相对 Windows 仍约 3.5–3.9 倍，PC10 仍为 0。）
- H6 作废；H4（逐 IP 消去，让 PCH IOSF 完成 block）仍是主线。
- 建议补一个对照（可选，代价一次重启）：Windows 下把待机网络改成「保持连接」（`EnergySaverInStandby` 关掉），再睡 ≥10 分钟。若仍能深 S0ix ⇒ Wi-Fi 常连不是本平台的天花板，macOS 上 itlwm 的处理只是 OS 侧驱动问题；若明显退化 ⇒ 为 macOS 睡眠时断开 Wi-Fi 提供先例。**此项未做之前，不要把「Wi-Fi 保持连接时也能深睡」当作已证事实。**
- TPM 17 事件出现在唤醒瞬间；与 S0ixStandby 仓库的 Comet Lake TPM/CSME 线索只是时间上相关，本机（CML-H，非 CML-U）尚无证据表明相关，仅记录。
