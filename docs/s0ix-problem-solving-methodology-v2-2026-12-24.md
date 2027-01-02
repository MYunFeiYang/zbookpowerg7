# S0ix 解题方法论 v2（2026-12-24）

> 配套 `docs/s0ix-experiment-methodology.md`（实验纪律 v1，2026-12-23）。v1 管"怎么测才有效"；v2 管"往哪测、测什么、怎么判"。
> 一句话：**现在还不是「完整方法论」——缺「哪个 IOSF agent 没 block」与「macOS 怎么让它 block」两环的公开知识；但问题已被形式化，剩下的路可以按本文的登记表逐条消去。**

## 0. 目标与形式化

- 目标：包级离开 PC3 → 进入 BCLK-off 深包态（PC6+）→ `SLP_S0#` 拉低（真 S0ix）。
- 实机事实（2026-12-24）：CPU 侧已达标（C10 请求发出、CC7 11,165 次、ring C7 11,165 次且 `NOT_RING_C7=0`）；PCU 每次尝试 BCLK-off 都被 `PKGC_BCLK_MODE_DEMOTE_CAUSE_IOSF_NOT_BLOCKED` 驳回（**计数 13,471 = `PKGC_C3_ENTRANCE` 13,471，1:1**）；`SLP_S0_RES_COUNTER=0`。
- 所以：**问题 ⇔ 让 PCH 侧完成「IOSF fabric blocked」握手**。不是 CPU C 态、不是 ring、不是 LTR 单点、不是 `_DSM`。

## 1. 因果模型（2026-12-24 版）

```
core CC7 ✓ → ring C7 ✓ → pkg C3 ✓ → BCLK-off PC6+ ✗（IOSF_NOT_BLOCKED）→ SLP_S0 ✗
```

| 事实 | 等级 | 依据 |
|---|---|---|
| BCLK mode = 包级 BCLK-off 深包态；`DEMOTE_CAUSE` = 请求未被采纳的原因；`RESOLVE_CAUSE` 只在真发生 BCLK-off 时计；`BOOT_FSM_LAST_WAKE_CAUSE` 只在真深睡时计 | HIGH | AppleIntelCPUPowerManagement 字符串 + 实测（resolve/wake 全 0 只因从未进入，**不能**读成"还有别的门"） |
| `IOSF_NOT_BLOCKED` = PCH PMC 未向 CPU PCU 置「平台已 quiesce」：所有 PCH IOSF agent idle/power-gated 且 IOSF-SB 排空 | SPEC | 无任何公开文档定义该信号/寄存器（Intel 400 系列与 CML datasheet、专利、Linux、coreboot、EDK2 全 0 命中）；400 系列只有 PM_SYNC(PCH→CPU)/PM_DOWN(CPU→PCH) 两根边带 |
| 没有 OS 可见字段点名"哪个 agent 没 block" | HIGH | 同上 |
| `PPFEAR`（0x1D90，8 字节）是 **live** RO 状态（1=gated/Off，0=On，**无 latch**）；清醒态 "On" 是正常待机态，不能当阻塞者证据 | HIGH | 本轮实测两读之间位变化 |
| `SLP_S0_DBG`（0x10B4–0x10BC）才是 latch，但只在 C10/SLP_S0 入口捕获 → 对本机**循环依赖**，不可用 | HIGH | Intel 400 系列寄存器库原文 |
| 无 PMC/PM_CFG 总开关能"请求 fabric block"；per-IP 开关在各 IP 内：HDA `CGCTL`（D31:F3 +0x48）IOSFSTCGE b20 / IOSFBTCGE b19 / IOSFSDCGE b8 / IOSFBDCGE b7；`PGCTL`（+0x44）CTLPGD b1 / LPAPGD b0。**两者都已在 12-23 联合实验按 Linux 值写过**：`cfgw 0:1f.3:48=00fb09ff`（b20/b19/b8/b7 本就=1）+ `PGCTL=0` | HIGH | iosf-fabric 子代理 + EDK2 + `s0ix-maximal-joint-test-2026-12-23.md:12` |
| PEP `\_SB.PEPD` 的 Intel `_DSM` 只是 EC/热通知钩子（fn3/4→EC SLPT=6/0、TBT；fn5/6→GUAM），**不写 PMC**；S0ixStandby §11 实测调用前后 C 态不变 → **PEP 不是 PC6 的钥匙** | HIGH | windows-pep 子代理；推翻旧「缺 PEP」结论 |
| Linux `cnp_pfear_map` 是 495 系列（CNP-LP）布局，**不适用 400 系列 CNP-H** | HIGH | ppfear-decode 子代理对照官方位表 |
| `PM_CFG` 0x1818 = `0x2baf0007`：**bit29 `ALLOW_24_OSC_SD`=1、bit25 `ALLOW_USB2_CORE_PG`=1（两个权限位本来就已置位）**；bit27 `DBG_MODE_LOCK`=1、bit22 `PMCREAD_DISABLE`=0（可读）。本轮纠正子代理的误读（它写成 0）。→ 权限位不是阻碍，H1/H2 无需测 | HIGH（读数 + 逐位复算） | `pmcdump-v16-sleep-scan-2026-11-23.md:228` 的 0x2baf0007 + 实机复算 |

### 1.1 CNP-H 的 PPFEAR 解码（按 400 系列 datasheet 布局，非 Linux cnp 表）

- `PPFEAR0 = 0xFF97AD64`：gated(1)：SPI/eSPI(2)、PCIe B(5)、PCIe C(6)、ADSP1(8)、ADSP3(10)、Legacy Audio(12)、SATA(13)、LPC(15)、SMB(16)、ISH(17)、SD(20)、ME1(24)、xDCI(25)、DCI(26)、ME2–6(27–31)；**未 gate(0)：xHCI(3)、PCIe A(4)、GbE(7)、ADSP2(9)、LPSS(14)、Trace Hub(19)、PCIe E(21)**。
- `PPFEAR1 = 0x1C7048FF`：ME7–14(0–7)=1、PCIe F(22)=1、ADSP4/5/6(26–28)=1；**CNVi(19)=0（On）**。
- 用法：仅作清醒态线索（哪些 IP 在 D0/未 gate），不能单独当阻塞者证据。逐 IP 消去时以"把该 IP 送进 D3/关断后看 demote 计数"为准。

## 2. 判据（测点与判读）

| 测点 | 读法 | 判读 |
|---|---|---|
| `PKGC_C6_ENTRANCE_COUNTER` | `~/automation-workspace/pmc-probe dump pmtelemetry_cpu`（组 `pmtelemetry_cpu / cstate_counter`） | **主判据**：睡眠后增量 > 0 = 已进 BCLK-off |
| `PKGC_BCLK_MODE_DEMOTE_CAUSE_IOSF_NOT_BLOCKED` | 同上（2026-12-24 11:28 实测：`C3_ENTRANCE=31,672`、`IOSF_NOT_BLOCKED=31,672`、`C6–C10=0`、`RING_C7_ENTRY=11,174`） | **否决点**：增量仍 == `PKGC_C3_ENTRANCE` 增量 → 未解决 |
| `PKGC_BCLK_RESOLVE_CAUSE_*`（10 个） | 同上 | 成功后才开始计；全 0 不提供信息 |
| `SLP_S0_RES_COUNTER` | PMC 0x193C（经 PMCDump/调试接口） | > 0 = PCH 已进 SLP_S0（成功） |
| `PKGC_C3_ENTRANCE` / `PKGC_RING_C7_ENTRY_COUNTER` | stat | 上下文（确认睡眠确实发生） |
| `PPFEAR` 0x1D90–0x1D97 | 清醒时读 | 仅清醒态线索，无 latch |
| `PM_CFG` 0x1818 / `HDA CGCTL` 0xF00FB048 / `HDA PGCTL` 0xF00FB044 | 读写后回读 | 确认干预生效 |

判读规则：主判据未过时，所有下游阴性只写「单独不充分 / 在饱和基线下不可判」，不写「排除」。

## 3. 假设登记表（H1–H6，按序；H1/H2/H3 已作废）

| # | 假设 | 依据 | 操作 | 预期 | 成本/风险 |
|---|---|---|---|---|---|
| H1 | ~~PM_CFG bit29=1 是深态前提~~ | **已排除（不成立）**：`0x2baf0007` 的 bit29 本来 =1（允许 24 MHz XOSC 在 S0 关断）。子代理误读为 0，已按实机值复算纠正 | 无需实验 | — | — |
| H2 | ~~PM_CFG bit25=1 是深态前提~~ | **已排除（不成立）**：bit25 本来 =1（允许 USB2 core PHY PG） | 无需实验 | — | — |
| H3 | ~~HDA 的 IOSF trunk/backbone 时钟门控未开~~ | **已作废**：`CGCTL=0x00fb09ff` 的 b20/b19/b8/b7 本来就 =1（子代理/旧笔记误写为 0，已逐位复算纠正）；12-23 联合实验已把 `CGCTL` 写成 Linux 值 `0x00fb09ff`、`PGCTL=0`，结果仍 PC3 100% → 联合内不充分 | 无需重测 | — | — |
| H4 | 某个 PCH IP 未被 quiesce（按清醒 PPFEAR On 列表：Trace Hub、ADSP2、LPSS、PCIe A/E、CNVi、xHCI、GbE） | 无寄存器点名失败者，只能 per-IP 消去 | 逐个：让该 IP 进 D3 / 关断（驱动卸载、电源状态、BIOS 关设备）→ 睡眠 → 读 demote 计数 | 若命中，demote 计数不再随 C3 增长 / C6>0 | 中；需逐个且不可同时动多项 |
| H5 | 固件/BIOS 有 S0ix 选项或权限位被固件清掉 | EDK2 上电会清 USB2 PG 位 | 查 BIOS setup / `PchRegsPmc` 相关位；对比 Windows 下同寄存器读数 | 信息性 | 低 |
| H6 | Windows 在本机也进不了深 S0ix | ~~`docs/windows-battery-sleep-2026-12-24.md`：电池睡眠 4.13 W（5 分钟、HDMI 在线、无 DRIPS trace）~~ → **已证伪**：`docs/windows-sleep-test-result-2026-12-24.md` 实测深 S0ix 98.47%、0.646 W | 已完成（12-24 13:03 采集） | Windows 进了深 S0ix ⇒ 平台/固件支持，阻塞在 macOS 侧 | **已证伪**；限定：Windows 是断网（disconnected）待机 |

## 4. 实验协议（每个 H 照做）

1. **基线快照**：`debug.s0ix.stat` 全量 + PM_CFG/CGCTL 原值；确认无自伤探头（`pci_diag=0`、`pmc_diag=1`、`dark_quiet=1`、`safety=0`），记录睡眠时长与供电（AC/DC）。
2. **单次改动 + 回读**：写一个寄存器位/改一个 IP，立即回读确认（如 `PM_CFG` 写后读回 bit 置位）。
3. **睡眠 ≥120 s**（理想 5–10 min，避免短窗滤波伪影）→ 唤醒。
4. **读判据**：Δ`PKGC_C6`、Δ`IOSF_NOT_BLOCKED`、Δ`PKGC_C3`、`SLP_S0_RES`、resolve 原因；必要时读 PPFEAR（清醒）。
5. **回退**：寄存器恢复原值（或重启复位）；记录是否遗留额外变量。
6. **重复 2–3 次**再下结论；措辞遵守 v1 §0（「单独不充分」而非「排除」）。
7. 若任何一次 `C6>0`：立即固化成功基线（改动 + 回读值），再做逐项减法找最小集。

## 5. 决策树

```
睡眠后 ΔPKGC_C6 > 0 ?
├─ 是 → 成功：固化改动（kext boot-time write），逐项减法求最小集
└─ 否 → 读 ΔIOSF_NOT_BLOCKED 是否仍 == ΔPKGC_C3 ?
        ├─ 是（仍被 IOSF 挡）→ 回读确认改动生效 → 按序换下一个 H（H4→H5→H6）
        └─ 否（demote 原因变了）→ 看新的 demote cause 名，转向对应子系统
H4–H6 全阴性 → 结论：本机 OS 侧无法完成 IOSF block；剩余只有固件/BIOS 修改，或接受 PC3（H6 可佐证）
```

## 6. 已封死 / 不可判清单（措辞纪律）

| 表述 | 判读 | 理由 |
|---|---|---|
| PEP `_DSM` 是 PC6 钥匙 | **已推翻**（不是） | S0ixStandby §11 直接测过：调用前后 C 态不变；`_DSM` 只写 EC/热 |
| LTR ignore / D3hot 全覆盖 / GbE down / NVMe L1.2 / HPET / `cstates=0x1ff` / HDA PGCTL=0 / arm bit31 | **单独不充分，不可判必要性** | 全在饱和基线（C6 恒 0）上 |
| PPFEAR 清醒态 "On" = 阻塞者 | **不可判** | live 无 latch，睡眠中读不到 |
| Linux `cnp_pfear_map` 位图 | **不适用** | 495 系列布局 ≠ 400 系列 |
| resolve/wake 计数全 0 = 还有别的门 | **不成立** | 只在真进入深态时计 |
| Windows 原生也进不了深 S0ix | **已证伪**：Windows 深 S0ix 98.47%、0.646 W（12-24 实测） | `docs/windows-sleep-test-result-2026-12-24.md`；限定是 disconnected 待机 |

## 7. 未解问题

- 哪个 PCH IOSF agent 没 block？无 OS 可见答案 → 只能 per-IP 消去（H4）。
- **本机是否存在任何 OS 侧可改的旋钮？** 目前看到的权限/门控位（PM_CFG bit29/25、HDA CGCTL b20/b19/b8/b7、LTR_IGNORE、PGCTL）全部已是最宽松值，联合实验仍阴性。~~越来越像固件/硬件层不支持深 S0ix~~ → Windows 实测深 S0ix 98.47%，**硬件/固件支持，问题在 macOS 侧**。
- ~~PM_CFG bit29/25 是否影响 PC6？~~ 已答：两位本来就 =1（权限已给），不是阻碍。
- 固件是否提供 S0ix/权限位选项？BIOS setup 未见。
- ~~Windows 在本机是否停在浅 S0ix？~~ 已答：Windows 进深 S0ix（98.47%，0.646 W）；未答的是「Wi-Fi 保持连接时」Windows 能否同样深。

## 8. 下一步（按序）

1. ~~H1/H2（PM_CFG bit29/25）~~、~~H3（HDA CGCTL）~~ → 全部作废：权限位/门控位本来就已置位，或联合实验已按 Linux 值写过仍阴性。**OS 可见的「权限/门控」旋钮已穷尽。**
2. H4：按清醒 PPFEAR On 列表逐 IP 消去（xHCI 00:14.0、CNVi 00:14.3、LPSS 00:14.2/00:15.x、HDA 00:1b.0、GbE 00:1f.6、PCIe A/E、ADSP2、Trace Hub）。每项：单独让该 IP 进 D3/关断 → 睡眠 ≥120 s → 看 demote 计数是否变化；每项需回读确认（如 PMCSR/驱动状态）。
3. H5：固件/BIOS 选项排查（S0ID、深睡选项、同机 Windows 下 PM_CFG/PPFEAR 对照）。
4. ~~H6：Windows 对照~~ → 已完成，H6 证伪（深 S0ix 98.47%、0.646 W）。可选补测：Windows 待机网络改「保持连接」再睡 ≥10 分钟，回答「Wi-Fi 常连是否影响深 S0ix」。

## 9. 外部对照三源法（防止再被"借来的位图"误导）

- 顺序：**官方 datasheet（400 系列 Vol1 620854 / Vol2 620855；CML DS 615211）> 实机回读 > Linux/EDK2 代码**。
- 任何从 Linux/EDK2 借用的寄存器位图必须先核对平台代号（CNP-LP 495 vs CNP-H 400）；位名对不上时以官方位表为准。
- 外部先例（Launchpad #2174973、lkml Ye Shu 的 GbE 案例）只能提供"必要条件候选"，不能当本机结论；本机结论只认本机回读。
- 子代理调研结论与实机读数冲突时，以实机回读为准，并在文档里写明纠错。

## 10. 2026-12-24 13:10 更新：Windows 实测（H6 已证伪）

- 见 `docs/windows-sleep-test-result-2026-12-24.md`。要点：20 分 26 秒睡眠，硬件低功耗 98.47%，平均 0.646 W，唤醒原因 Lid，无虚假唤醒；封装 42 mW、DRAM 592 mW；退出时延 1256 ms。
- 限定：Windows 自己断网（Adaptive Connected Standby → Disconnected；EnergySaverInStandby=True）。所以只证明「网络关掉时平台能深 S0ix」。
- 前 13.9 秒短睡眠 = 电量 ≥90% 时 High 区 Hibernate Budget 0% 的策略行为，非硬件。
- 结论修正：平台/固件/EC 支持深 S0ix，macOS 卡在包级 PC3 是 **OS 侧（macOS 驱动/IP）没让 PCH IOSF 完成 block**。主线仍是 H4 逐 IP 消去；H5 降为信息性。
- macOS 11 月拔电基线 3.61–3.70 W（PC3）vs Windows 接电 0.646 W（深 S0ix），差约 5.6 倍，全部来自包级没离开 PC3；12-21 后 macOS 拔电约 2.24–2.52 W，差距仍约 3.5–3.9 倍（口径不同，仅作量级对照）。
