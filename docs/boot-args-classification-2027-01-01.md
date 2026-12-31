# 当前 30 项 boot-args 三分类（2027-01-01，Phase B 第 1 项：仅提交分类结论，不删参数）

背景：H1（`-s0ixhdaearly`）已通过 5+5 轮受控 A/B 证明无收益并**单独**从配置移除（当前 30 项已在 NVRAM、仓库 `config.plist`、ESP 三处生效）。以下为剩余 **30 项**的分类，本轮**不改动任何其他参数**。

## 一、长期保留（25 项）
| 参数 | 分类理由（实测/源码依据） |
| --- | --- |
| `-igfxblr` `-igfxblt` `-igfxhdmidivs` `igfxonlnfbs=0` `igfxrpsc=1`（5） | WhateverGreen 核显/HDMI/面板参数，26.7.4/26.7.5 下 HDMI 与内屏已验证正常（外接屏 12-29 复核无泛红），与睡眠门控无冲突，保留不动。 |
| `-amfipassbeta` `-lilubetaall` `revpatch=sbvmm`（3） | macOS 26 上 Lilu/AMFIPass/RestrictEvents 加载与补丁兼容所必需，去掉会破坏 kext 加载或系统组件补丁。 |
| `rtcfx_exclude=0E-FF`（1） | RTCMemoryFixup 排除 `0x0E–0xFF` CMOS 范围，防止清 RTC 补丁写坏 HP 固件使用的 CMOS 字节；长期保留。 |
| `keepsyms` 除外——`-vi2c-force-polling`（1） | VoodooI2C 强制轮询模式，触控板稳定工作依赖；睡眠态不跑轮询，不影响 S0ix halt。 |
| `-btlfxallowanyaddr` `-btleadv`（2） | BTLEAdvFixup 蓝牙广播/地址兼容参数（AWDL/AirDrop 与蓝牙工作依赖），保留。 |
| `-tgldmiclilu`（1） | TGLDmic 内建数字麦经 Lilu 补丁使能开关，去掉即失去内建麦；保留。 |
| `-itlawdlfakeranging`（1） | 参考 840 G7 EFI 加的 ForbiddenItlwm 测距兼容参数（本机二进制含此开关），无害，保留。 |
| `cstates=0x1ff`（1） | XCPM CPU C-state 使能掩码（CC7 在 halt 时已达 100%），CPU 包级 C-state 进入的前提，保留。 |
| `-s0ixlans0ix` `-s0ixlanphyreach`（2） | I219 GbE 走 S0ix flow（`LAN PCI power state` 实测睡眠/唤醒 S0ix entry done / exit done、halt 中 D3）；`SPA`/`GBE` 不门控另由 H2 追查，不因此删已工作的网卡 S0ix 流程。 |
| `-s0ixhdapm` `s0ixhdapg=0`（2） | HDA PM 使能 + `PGCTL` 门控掩码（上游 #22 推荐），10 轮 A/B 中约 20% 睡眠 HDA 确实完成门控（无 HDA_PGD*），保留基础 PM。 |
| `-s0ixwifipm`（1） | Wi-Fi（00:14.3）睡眠进 D3 电源管理（`Wi-Fi PCI power state` 实测 sleep action D3），保留。 |
| `-s0ixd3`（1） | 无驱动 PCI 端点（00:04.0、00:12.0 等信号处理控制器）睡眠进 D3hot，`D3 devices` 确认生效，保留。 |
| `-s0ixlpssd3`（1） | LPSS I2C/SPI 控制器电源管理支持（halt 时 LPSS 位已门控，不在 `Last SLP_S0 blockers at halt` 中），保留。 |
| `-s0ixl12` `-s0ixclkpm`（2） | PCIe L1.2 及端点 CLKREQ# 支持：`PCI-PM L1.2 last sleep` 实测 `00:1b.0 → NVMe (15b7:501a)` 在 halt 进入 L1.2（1 link armed），保留。 |
| `-s0ixecfilter` `s0ixecignore=…`（2） | EC GPE 唤醒过滤器：B 组 5 轮 `EC filter totals` 均为 `5 sleeps, 0 ignored wakes, 0 queries ignored`、dark wake 为 0，开盖唤醒正常；保留（若后续 -itlwmlidwake 等变量移除对照，可一并复核）。 |

## 二、实验待证（4 项，暂不删）
| 参数 | 现状与验证计划 |
| --- | --- |
| `-s0ixrpd3` | 本机自加补丁：B 组睡眠期间 `00:1b.0` 与 `00:1c.0` **两个根端口本身都进了 D3hot**（PMCSR `0x0003`，下游分别 1/1、6/6 D3hot，唤醒 PMCSR 完整恢复 `0x0000`），证明机制工作正常；但 **halt 时 `SPA` 仍未门控、`PC10` 仍为 0**，没有可观测的功耗收益。建议在 H2 根端口/上游对照完成后单独做一次「保留 vs 移除」验证再决定去留。 |
| `-itlwmlidwake` | 12-31 参考 EliteBook 840 G7 EFI 加入（ForbiddenItlwm 合盖 lid wake 相关）：加后 `SPE` 开始门控但同批有其他变更，因果未分离 → 实验待证，计划在 H2 中单独 A/B（对合盖→开盖循环、dark wake、Wi-Fi/AW 唤醒记录）。 |
| `-itlawdlunassoc` | 12-31 同批加入（ForbiddenItlwm AWDL unassociated 模式）：与 AWDL 关联态有关，无单独 S0ix 收益证据 → 实验待证，可在 Wi-Fi/睡眠对照中与 `-itlwmlidwake` **分开逐个** A/B（遵守「禁止一次堆叠多个猜测补丁」）。 |

## 三、纯调试（1 项，暂不删）
| 参数 | 说明与建议 |
| --- | --- |
| `keepsyms=1` | 内核 panic backtrace 保留符号名（纯调试属性，不增加运行期功耗/唤醒源）；2027-01-01 01:01 的 `pmset` `IOReportFamily` panic 能精确定位到 `OSCollectionIterator::initWithCollection` 正依赖它。当前 H2/H3 排错期**建议暂留**，全部实验收尾时可一键去掉（需重启生效）。 |

## 计数核对
25（长期保留）+ 4（实验待证）+ 1（纯调试）= **30 项**，与 `config.plist`、ESP、NVRAM 当前生效值一致。
