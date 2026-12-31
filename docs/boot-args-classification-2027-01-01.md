# boot-args 分类（2027-01-01，阶段 B 第 3 项：只提交分类结论，不删参数）

依据：`config.plist` 实机生效基线（A 组基线含 `-s0ixhdaearly` 时为 31 项，约 497 B；当前为 B 组 A/B 暂存的 30 项，不含 `-s0ixhdaearly`）。
以下分类按“基线 31 项”口径列出全部参数，标明当前是否在位。

| # | 参数 | 分类 | 去留理由（仅结论，未据此删改） |
|---|---|---|---|
| 1 | `-igfxblr` | 长期保留 | WhateverGreen 背光修复，显示/亮度正常前提 |
| 2 | `-igfxblt` | 长期保留 | WhateverGreen 背光时序修复，防背光异常 |
| 3 | `-igfxhdmidivs` | 长期保留 | WhateverGreen HDMI 信号参数，HDMI 外接显示配置一部分 |
| 4 | `igfxonlnfbs=0` | 长期保留 | 避免 3 个 framebuffer 全在线冲突，与当前 `IGPU` 注入配套 |
| 5 | `igfxrpsc=1` | 长期保留 | IGPU 电源状态控制修复，避免唤醒后显存/功耗异常 |
| 6 | `-amfipassbeta` | 长期保留 | AppleMCCSControl/自定义驱动 AMFI 豁免依赖 |
| 7 | `-lilubetaall` | 长期保留 | Lilu 系插件（WhateverGreen/AppleALC 替代 SimpleHDA/TGLDmic/VoodooI2C 等）跨 macOS 26 加载需要 |
| 8 | `revpatch=sbvmm` | 长期保留 | RestrictEvents 关闭 VMM 判定/匹配平台，SMBIOS `MacBookPro16,4` 服务兼容性依赖 |
| 9 | `rtcfx_exclude=0E-FF` | 长期保留 | RTCMemoryFixup 只动低位并避开 0x0E-0xFF CMOS（BIOS 设置区），防 CMOS 误写（保留当前限制范围，不再扩大） |
| 10 | `keepsyms=1` | 纯调试（建议保留） | panic 符号化必需；成本为零，历次 IOReport panic 定位靠它 |
| 11 | `-vi2c-force-polling` | 长期保留 | VoodooI2C 触控板使用轮询规避中断风暴/唤醒卡死（实测组合一部分） |
| 12 | `-btlfxallowanyaddr` | 长期保留 | BluetoothLegacyFixup 允许任意蓝牙地址加载（macOS 26 蓝牙栈兼容） |
| 13 | `-tgldmiclilu` | 长期保留 | TGLDmic 0.6.4 内建数字麦 Lilu 钩子开关，README 内建麦前提 |
| 14 | `-btleadv` | 长期保留 | BTLEAdvFixup 广播修复开关，AirDrop/Continuity 需要 |
| 15 | `cstates=0x1ff` | 长期保留 | 声明 C3–C10 可用（0x1ff），XCPM 深 C 状态进入前提 |
| 16 | `-s0ixlans0ix` | 长期保留（收益有限） | IntelMausi 进入 LAN S0ix（睡眠中 GBE_NO_LINK 已为 Yes），无副作用证据 |
| 17 | `-s0ixlanphyreach` | 实验待证 | LAN PHY reachability 配合参数，未单独做过 A/B 功耗收益测量 |
| 18 | `-s0ixhdapm` | 长期保留 | HDA 睡眠电源管理主开关，配 `s0ixhdapg=0` 允许 HDA 在睡眠关电源门控（HDA 睡眠态多数轮 PPFEAR HDA_PGD 仍 0，属 macOS HDA 时序固有限制） |
| 19 | `s0ixhdapg=0` | 长期保留 | 允许 HDA PGCTL 门控（`0` 代表允许，与上游 README 一致），已显式传入避免默认值歧义 |
| 20 | `-s0ixwifipm` | 长期保留（收益有限） | Wi-Fi PCI PM 尝试，CNVW `CNVI` 位在 halt 仍未门控（受 CNVi 固件/射频限制），但无副作用 |
| 21 | `-s0ixd3` | 长期保留 | 通用 PCI D3 支持基础开关 |
| 22 | `-s0ixlpssd3` | 长期保留 | LPSS（I2C/SPI/UART）D3 处理；halt 时 `LPIO_D3` debug 位仍为 No，但 LPSS 电源域状态可保持 |
| 23 | `-s0ixl12` | 实验待证（保留） | PCIe L1.2 尝试；本机 00:1c.0 无 L1 PM substates，00:1b.0 已 armed L1.2，LTR 聚合仍偏紧，单独收益未分离 |
| 24 | `-s0ixclkpm` | 实验待证（保留） | 端点 CLKREQ# 启用；`PCIE_CLKREQS_IDLE` 在 halt 已为 Yes，但 SPA / `PCIE_LOW_POWER` 未随之改善 |
| 25 | `-s0ixrpd3` | 实验待证（建议长期保留或再验证） | 本机自加补丁：已实测 00:1b.0 与 00:1c.0 根端口睡眠均写入 PMCSR 0x0003、唤醒恢复 0x0000，6/6 雷电下游桥与 NVMe 均 D3hot，无副作用；对 SPA 门控无收益（H2 根端口 D0 假设被证伪），对功耗/安全边界无害 |
| 26 | `-itlwmlidwake` | 实验待证 | ForbiddenItlwm 合盖唤醒链路参数，与开盖唤醒 2.5–5.4 s 正常完成相关，未单独拆出对比 |
| 27 | `-itlawdlunassoc` | 实验待证 | ForbiddenItlwm AWDL 未关联模式参数，AWDL 当前正常，对 SLP_S0 无已知贡献 |
| 28 | `-s0ixecfilter` | 长期保留 | EC GPE 过滤（配 `SSDT-LIDWAKE`），开盖唤醒稳定走 `GPE 0x24 / GPE 0x6e (EC)`、Lid Open、Dark Wake 0 次 |
| 29 | `s0ixecignore=01,02,03,05,06,07,08,09,0a,0b,0c,0d,0e,10,12,13,14,15,16,17,18,19,1a,1b,1c,1d,1e,1f,20,21,22,23,24,25,26,27,28,29,2a,2b,2c,2d,2e,2f,30,31,32,33,34,35,36,37,38,39,3a,3b,3c,3d,3e,3f,40`（以 config.plist 实值为准） | 长期保留 | 精确屏蔽非唤醒 EC query 源、只放行 EC 事件，本机合盖期间 DarkWake=0 的关键配置（注意：极长字符串由 config.plist 原值保存） |
| 30 | `-itlawdlfakeranging` | 实验待证 | 其他 EFI（840 G7）学习加入，二进制字符串存在，未观测到独立收益或副作用，保留观察 |

## 基线之外、当前被 B 组 A/B 暂存移除的参数

- `-s0ixhdaearly`：本地自编译 `S0ixStandby` 的实验选项（H1 验证对象）。H1 5+5 轮 A/B 结论为**无稳定收益**，详见 `evidence/h1-ab-conclusion-2027-01-01.md`。当前 `config.plist` 暂存态即不含该项（30 项），NVRAM `boot-args` 同步为 30 项；A 组基线备份在 `docs/backups/config-pre-h1-bgroup-20270101.plist`。

## 已移除且不再使用的调试参数（背景记录）

- `-s0ixdebug`、`-s0ixpcidump` 已于 2026-12-31 清理移除：前者无活动代码读取，后者会引入 PCI 配置读取副作用（上游亦警告部分配置读取卡住 PC3）。
