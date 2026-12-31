# zbookpowerg7

面向 **HP ZBook Power G7**（Intel Comet Lake、10 代移动平台）的 OpenCore Hackintosh 配置。

最后更新：**2026-12-31**。当前实测系统为 **macOS 26.7.5（25G450）**。本文记录仓库内 `EFI/oc/` 的当前配置与已核实行为；**实际生效的配置以 `EFI/oc/config.plist` 为准**，系统升级或改配置后需重新核对。

## 当前配置概览

| 项目 | 当前情况 |
|------|----------|
| 机型 / SMBIOS | HP ZBook Power G7；`MacBookPro16,4` |
| 处理器 / 核显 | Intel Core i7-10750H（6 核 12 线程）；Intel UHD 630，仅使用核显。当前 `EFI/oc/Kexts` 与 `config.plist` 为这份 EFI 自带的版本，`config.plist` 中 `Kernel → Add` 启用 **33 项**（29 个独立 kext + 4 个子插件；2026-12-31 新增 DeepIdleInputWake.kext） |
| 独显 | NVIDIA Quadro P620（Pascal）。现代 macOS 不支持该 GPU，配置不依赖它提供显示或计算；已核实现运行态 ioreg 不枚举 NVIDIA 设备。ACPI 中保留 `SSDT-dGPU-PowerOff-Darwin.aml` |
| 引导器 | OpenCore **1.0.9(Mod)**，第三方构建；未使用 OCLP。`SecureBootModel=Disabled`、`Vault=Optional`、`AuthRestart=False`、`ScanPolicy=0`，`csr-active-config=ff0f0000`（即 `0x0FFF`，SIP 全关） |
| 有线网络 | Intel I219-LM → `IntelMausi.kext 1.0.9` |
| 无线网络 | Intel Wi‑Fi 6 AX201（`8086:06F0`）→ **ForbiddenItlwm 0.8.0（上游 v0.8.0-alpha.2 发布版，2026-12-28 升级）**。2026-12-28 在 26.7.5（25G450）实机检查 `ItlwmAWDLBuildCheck=verified`、`ItlwmAWDLInterfaceBuild=forbidden-0.8.0-alpha.2`、`awdl0` 与 `llw0` 均已创建且 `awdl0` 为 UP,RUNNING；检查环境未提供可连接的 AP，不能据此判断现场 Wi‑Fi 信号质量 |
| 蓝牙 | `IntelBluetoothFirmware 2.5.3` + 同源修改命名/可执行名以通过版本检查的 `BlueToolFixup_Mod 2.7.2` + **`BTLEAdvFixup 0.9.15`**（随 v0.8.0-alpha.2 配套升级）。**不含** `IntelBTPatcher` |
| USB | `USBPorts.kext 1.0`（codeless，配置映射）；USB-C xHCI 由 `AppleUSBXHCITR` 驱动并挂在 `15e9`（`05:00.0`）上（本 boot 未插 USB-C 外设，插拔与 DP-Alt 尚未在本 boot 实测；详见下文雷电状态核对） |
| 声卡 / 输出 | Realtek ALC236，`AppleALC 1.9.9` + **`SimpleHDA 1.0.3`**；`PciRoot(0x0)/Pci(0x1F,0x3)` 注入 `layout-id=55`、`hda-gfx=onboard-1`、`pci-aspm-default=2`。layout 55 为 `ALC236 for HP-240G8 by 8DireZ3`；外放、3.5 mm 耳机输出已验证。SimpleHDA 不自带原版 AppleHDA 的整套系统替换，不写系统卷、不需要 root patch，系统卷封条为 `Sealed: Yes` |
| 内置数字麦克风 | **可用**。由合入 SoundWire 初始化修补的 `TGLDmic.kext 0.6.4` 驱动，必须保留 `-tgldmiclilu`。macOS 默认输入可能是「内建线路输入」，需选 **「内建麦克风」**；详见 [麦克风说明](docs/macos-mic-troubleshooting.md) |
| 耳机孔麦克风 | ALC236 模拟通路可用：插 TRRS 耳麦后在「声音 → 输入」选 **「线路输入」**；是否自动切换不应视为内置麦能否工作的判据 |
| 触控板 | ELAN073D（I²C）+ `VoodooI2C 2.9.1` / `VoodooI2CHID 1.0` / `VoodooI2CServices 1.0`，另有 `VoodooGPIO 1.1`、`VoodooInput 1.1.7`。`SSDT-TPD3-PIN2.aml` 提供 GPIO 描述，`SSDT-I2C0-GNVS.aml` 一并启用；`-vi2c-force-polling` 与 GPIO 配置并存 |
| 风扇 / EC | `SMCSuperIO 1.3.9` 按 `ec-device=generic` 读取 ELAN EC；`fan-count=1`、`fan0-addr=0x2E` 等已配置，监控软件可显示 RPM |
| 雷电 | Intel JHL7540（Titan Ridge）。当前为**固定屏蔽方案**，只保留 USB-C 的 USB3 能力，不提供雷电隧道、扩展坞或 40Gbps 支持；详见下文 |
| 存储 | 仓库历史记录为 WD Blue SN570；`NVMeFix 1.1.4` 保留。更换硬盘或升级系统后请重新回归测试 |
| HDMI 外接输出 | HDMI 由主板 LSPCON（固件 8.41）以 **PCON 模式**把 DisplayPort 转成 HDMI（`enable-lspcon-support`、`framebuffer-con1-has-lspcon`、`framebuffer-con1-index=3`、`framebuffer-con1-type=00080000`；配置里没有 `preferred-lspcon-mode=0`，默认即 PCON）。显卡送出的是 YCbCr 4:4:4、8 位、limited 信号。`enable-hdmi20` 在 macOS 11+ 已无实现，2026-12-31 已从配置移除。LS 直出模式（`preferred-lspcon-mode=0`）11-27 试过：泛红消失，但唤醒后外接屏不枚举，11-30 已回退（提交 `0d97d46`），不要再试。`hdmi-recolor` 重训工具本机已安装并常驻；详见 [HDMI 说明](hdmi-recolor/README.md) |

 `EFI/oc/Kexts` 自带的其余关键组件：Lilu 1.7.3、VirtualSMC / SMCProcessor / SMCSuperIO / SMCBatteryManager 1.3.9、WhateverGreen 1.7.2、S0ixStandby 0.12.0（2026-12-28 由 0.10.23 升级，2026-12-24 起启用，S0ixSleep 0.1.8 仅留磁盘备份、已从 config.plist 移除条目；2026-12-29 起 kext 为本地实验构建：上游 0.12.0 源码 + `-s0ixrpd3` 与 `-s0ixhdaearly` 补丁，md5 `7feba5107ca506a649f2a52b93ea808b`，原版备份 `S0ixStandby.kext.bak-20261229-1145`，前一实验版备份 `S0ixStandby.kext.bak-20261229-1445`）、RTCMemoryFixup 1.0.8、ECEnabler 1.0.6、AMFIPass 1.4.1、CpuTscSync 1.1.3、RestrictEvents 1.1.7、PMCDump 1.6.3、TBTSleep 0.1.0（当前 `armed=0` unarmed，只做诊断、不执行 `SGOV` 切电）、VoodooPS2Controller 2.3.8、BrightnessKeys（`Info.plist` 无短版本号，`CFBundleVersion` 为 1.0.4）。以上为从当前 EFI 核实的随附版本；部分 acidanthera 组件版本高于其公开 release 标签，属于后续开发/修改构建，不据此推断上游“最新版本”或升级收益。SimpleHDA 与 ForbiddenItlwm 的 `MaxKernel` 为 `25.99.99`，升级到下一代 Darwin 大版本前应等上游适配，而不是只改 `MaxKernel`。另有 **DeepIdleInputWake 1.1.1**（2026-12-31 加入，上游 Release 资产，Lilu 插件，bundle id `com.agostino64.DeepIdleInputWake`，md5 `61553c4dcadfa1af3853979677644166`）：让 PS/2 键盘能从 Deep Idle 唤醒；2026-12-31 14:23 重启后已加载并实测键盘唤醒成功（`KbdUserWakes=1`、`UserWakePublished=1`，最后唤醒源 `GPE 0x24`）。

## 引导参数（boot-args）

`EFI/oc/config.plist` 的 `NVRAM → Add → 7C436110-AB2A-4BBB-A880-FE41995C9F82 → boot-args` 当前共 **30 项**（2027-01-01 H1 A/B 5+5 轮证实 `-s0ixhdaearly` 无收益后永久移除该参数，ESP 与 NVRAM 均已同步；2026-12-31 17:50 参照 RumiDaNeko 的 EliteBook 840 G7 EFI 加入 `-itlawdlfakeranging`，仅影响 Apple Watch 测距/AirDrop 辅助，本机 ForbiddenItlwm 0.8.0 二进制含该开关；同批按 3 份 HP EFI 的共同做法启用 `ACPI/Quirks/ResetLogoStatus`、`Kernel/Quirks/LapicKernelPanic`、`Kernel/Quirks/PanicNoKextDump`、`Misc/Debug/DisableWatchDog`，均与 Deep Idle/HDMI/内建麦/AirDrop 无关，备份见 `docs/backups/config-pre-efi-study-20261231.plist`；以下为 2026-12-29：移除了诊断项 `-s0ixpcidump`，加入实验项 `-s0ixrpd3` 与 `-s0ixhdaearly`；2026-12-31：参照 RumiDaNeko 的 EliteBook 840 G7 EFI 加入 `-itlwmlidwake`、`-itlawdlunassoc`；2026-12-31 晚些：加入 `s0ixhaltgpe=0x6e`（实测被 macOS 重写清掉、无效，已移除，先后由 `SSDT-LID-PRW0.aml` 与 `SSDT-LIDWAKE.aml` 取代），加入 `-s0ixecfilter` 与 `s0ixecignore=…`（EC 事件过滤，只让开盖/键盘等真正的事件唤醒）；2026-12-31 17:20 清理：移除死参数 `-s0ixdebug`（当前载入的 kext 无解析者，仅已禁用的 S0ixSleep.kext 里有）与冗余参数 `-s0ixlanpm`（`-s0ixlans0ix` 已隐含，见 `S0ixStandby.cpp:501`）；同批移除 `DeviceProperties` 中无实现的 `enable-hdmi20`、禁用的 `S0ixSleep.kext` / `ext4_x64.efi` / `OpenLinuxBoot.efi` 条目与禁用的 `RTC _CRS` 补丁；`NVRAM/Delete` 含 `boot-args`，下次启动由 OpenCore 重写生效，备份见 `docs/backups/config-pre-cleanup-20261231.plist`），逐字为：

```text
-igfxblr -igfxblt -igfxhdmidivs igfxonlnfbs=0 igfxrpsc=1 -amfipassbeta -lilubetaall revpatch=sbvmm rtcfx_exclude=0E-FF keepsyms=1 -vi2c-force-polling -btlfxallowanyaddr -tgldmiclilu -btleadv cstates=0x1ff -s0ixlans0ix -s0ixlanphyreach -s0ixhdapm s0ixhdapg=0 -s0ixwifipm -s0ixd3 -s0ixlpssd3 -s0ixl12 -s0ixclkpm -s0ixrpd3 -itlwmlidwake -itlawdlunassoc -s0ixecfilter s0ixecignore=01,02,03,05,06,07,08,09,0c,10,11,12,13,15,16,18,19,24,25,26,29,2a,50,51,86,87 -itlawdlfakeranging
```

- **`igfxonlnfbs=0`**：只针对匹配的内建 framebuffer 生效，不吞掉外接屏的真实检测。当前配置**没有** `igfxonln=1`；不要把旧记录里的 `igfxonln=1` 加回来，它曾与外接输出冲突并诱发泛红。
- **`-igfxblr` / `-igfxblt`**：从旧 S4 实验沿用保留，未做单变量删除测试；不是拼写错误。上游关于新系统下 `blt` 的报告与本机是否命中，未做 DEBUG 级核证；此处只记保留事实。
- **`-igfxhdmidivs`**：高像素时钟下的规避项；**`igfxrpsc=1`**：RPS 控制；两项均为现用核显参数。
- **`-amfipassbeta` / `-lilubetaall`**：让 AMFIPass 及测试版环境下的插件可加载；属于当前保留项。
- **`revpatch=sbvmm`**：配合 RestrictEvents 获取 OTA 更新；**`keepsyms=1`**：保留内核符号，便于分析 panic。
- **`rtcfx_exclude=0E-FF`**：RTC 排除范围为 `0x0E–0xFF`。已放弃 S4 且 `hibernatemode=0`，旧文档中的分段留空方案不再适用。
- **`-vi2c-force-polling`**：触控板跟手性的已测保留项；移除后出现不跟手。它与 GPIO 中断描述并存，不能据此说触控板只走轮询、没有 GPIO 配置。
- **`-btlfxallowanyaddr`**：对应 BlueToolFixup 的 `_cs_validate_page` 同地址检查放宽，保留给当前 `BlueToolFixup_Mod`。它是否缓解 Intel 蓝牙在 S0ix 唤醒时的崩溃尚无对照证据，不能把蓝牙稳定性全归功于它或声称根治。
- **`-tgldmiclilu`**：不是遗留项；合并版 `TGLDmic` 注入数字麦所必需，删除会失去当前可用的内建麦。
- **`-btleadv`**：`BTLEAdvFixup 0.9.15` 所需；与 Intel 蓝牙固件加载是不同组件。
- **`-s0ixdebug`（已移除，2026-12-31）**：旧 S0ixSleep 的诊断参数；当前启用 kext 中无解析者（仅已禁用的 `S0ixSleep.kext` 含该字面量），属死参数。
- **`-s0ixlans0ix -s0ixlanphyreach -s0ixhdapm s0ixhdapg=0 -s0ixwifipm -s0ixd3 -s0ixlpssd3 -s0ixl12 -s0ixclkpm`**：S0ixStandby 的睡眠门控组（`-s0ixlanpm` 已移除：`-s0ixlans0ix` 在源码中直接 `lanPM = bootArg("-s0ixlanpm") || lanS0ix` 隐含它）（0.10.23 上定稿 2026-12-25，0.12.0 沿用）。`s0ixhdapg=0` 让 HDA 在 Deep Idle halt 时 PGCTL 0x1b→0（醒后恢复 0x1b），halt blocker 少 `HDA_PGD0/HDA_PGD3`，见 [HDA 门控实测](docs/sleep-hdapg-result-2026-12-25.md)。`-s0ixlanulp`（仅 ADP+ I219 gen2）、`-s0ixishpm`（本机无 ISH）、SATA 三参数（本机无 SATA）与 `-s0ixtpmidle`（本机 dTPM）不适用，未开。
- **`-s0ixrpd3`（本机自加，2026-12-29 起长期保留）**：本机在 0.12.0 源码上自加的 boot-arg（默认关），只对「次级总线上每个功能都已在 D3hot」的 PCH PCIe 根端口生效：Deep Idle halt 时把该根端口自己写进 D3hot，wake 动作最先恢复 D0（若 header 被复位则还原）。已实测 `00:1b.0`（SPE 组 → NVMe `01:00.0`）整晚 D3hot + L1.2 armed、唤醒干净恢复 D0；13:52 自动 Idle Sleep 时 `00:1c.0`（SPA 组 → Thunderbolt 链）6/6 下游全 D3hot 时也生效并干净恢复。但两种情况下 SPA/SPE 仍未门控、包级仍 PC3 100 / PC10 0，证伪「根端口留 D0 阻断 SPA/SPE」。见 [SPA/SPE 静态功课](docs/s0ix-spa-spe-static-2026-12-29.md) 与 [PCIDUMP 移除记录](docs/s0ix-pcidump-removed-2026-12-29.md)。
- **`-s0ixhdaearly`（已永久移除，2027-01-01）**：本机自加补丁（需配合 `-s0ixhdapm`），把 PGCTL `0x44` / CGCTL `0x48` 的写入从 `IOPlatformSleepAction` 提前到开机 D0 阶段的 `setupHdaPM()`，用于验证 HDA 门控写入时序假设（上游 #22）。2027-01-01 受控 A/B 各 5 轮（同为 AC Clamshell Sleep → Deep Idle `type 7` → 开盖唤醒，约 2–4.5 分钟/轮）：开启组 1 正 4 反（`HDA_PGD0/PGD3` 出现率 **80%**），移除组同为 1 正 4 反（**80%**），逐轮正负序列完全一致（正、反、反、反、反）；此前 4 个自然样本也是 2 正 2 反。**结论：H1 支持（无稳定收益），已从 `config.plist` 与 ESP 永久移除（当前 30 项 boot-args），B 组实机 `HDA PCI PM` 确认 `-s0ixhdaearly` 已不生效、PGCTL 保持 `0x1b` 原值**（详见 [H1 A/B 汇总](evidence/h1-ab-summary-20270101.md)）。只影响 HDA 两个 blocker，不改变 PC3/PC10。
- **`-s0ixpcidump`（已移除，2026-12-29）**：12-28 为抓 at-sleep PCI 快照临时加入的只读诊断项；上游维护者在 issue #22 怀疑其 `hdaSleep()` 之后对 `00:1f.3` 的配置空间读取会干扰 HDA 门控（先例 #14 ThinkPad E16）。删除后 13:52 自动 Idle Sleep 仍出现 `HDA_PGD0/PGD3` ⇒ 读取干扰不是唯一原因，属门控时序依赖（见 [PCIDUMP 移除记录](docs/s0ix-pcidump-removed-2026-12-29.md)）。
- **`cstates=0x1ff`**：核心空闲状态控制。改后实测核心进入 C7（CC7 100%、`core_mw=0`），整机实测收益见下；它不控制包级是否进入 PC10。
- **`-itlwmlidwake`（2026-12-31 加入，14:23 重启后已注入；对 Wi‑Fi 重连速度的影响未量）**：ForbiddenItlwm 0.8.0-alpha.2 自带的可选开关（Tahoe/Sequoia 构建）：合盖 Deep Idle 后开盖时，驱动在 macOS 上电之前就启动 Wi‑Fi 并等固件就绪最多 1 s，随后仍由 macOS 选网并加入。上游报告称开盖后自动重连从 256 s 降到约 10 s；需要 LID 信息（本机 `SSDT-LID-G7` 提供）。2027-01-01 实机 ioreg 已核对 `ItlwmLidWakeState = "enabled"`；Wi‑Fi 重连秒数前后对比仍未单独量过。
- **`-itlawdlunassoc`（2026-12-31 加入，14:23 重启后已注入；未连 Wi‑Fi 时的隔空投送尚未测试）**：ForbiddenItlwm 0.8.0-alpha.2 自带的可选开关（Tahoe/Sequoia，`AIRPORT_WCL` 非 MLD 卡；本机 AX201 属于此类）：允许 AWDL 监听在 Wi‑Fi 开着但未关联 AP 时工作，从而**没有连 Wi‑Fi 也能隔空投送**；5 GHz 信道仍需附近信标或 `itlwm_cc` 提供监管信息。加入前本机只在已连 Wi‑Fi 时验证过 AWDL/隔空投送可用。

- **`s0ixhaltgpe=0x6e`（2026-12-31 加入；重启后实测无效；当日已从 boot-args 移除）**：S0ixStandby 0.11.4+ 的实验项。在 Deep Idle halt 前最后一刻把 GPE0 的 0x6e 使能位置 1（本机 EC0 的 `_GPE` = 0x6e，`EC wake` 属性给出 enable 在 I/O 0x187d bit 6），唤醒后恢复原值、状态位留给 macOS 的 GPE 处理。本机 lid 设备 `\_SB.LID` 没有 `_PRW`，macOS 因此没把 EC GPE 算作唤醒源（`Wake GPEs armed during halt` 只有 0x69）；开盖是 EC `_Q0A` → `Notify(LID)`，GPE armed 后应能唤醒。副作用：任何 EC 事件（电池、AC、充电、温度）都可能唤醒，可能带来 dark wake；上游建议配合 `-s0ixecfilter` + `s0ixecignore`（先看 `EC filter log` 确定要忽略的 `_Qxx`）。验证：重启后 `ioreg -c S0ixStandby | grep "Halt GPEs"` 应见 `GPE 0x6e armed by s0ixhaltgpe`；一次合盖睡眠后开盖，看 `Last wake source` 是否含 `GPE 0x6e (EC)` 和 `Halt GPEs last sleep`。 **2026-12-31 12:31 实测结果**：`Halt GPEs last sleep = "GPE 0x6e armed by s0ixhaltgpe, but cleared again before the halt ended, status set at wake (not armed then)"`——kext 在 quiesce 动作确实 armed 了，但随后被 AppleACPIPlatform 按各设备 `_PRW` 重写 GPE0_EN 清掉（`Wake GPEs armed during halt` 仍只有 GPE 0x69；GPE 0x69 来自未屏蔽的 `RP0x` 根端口自身 `_PRW`（`GPRW(0x69, 0x04)`），不是来自已被 `_STA=0` 隐藏的 `RP01.PXSX`），开盖不醒，只能按电源键。上游文档写明 `s0ixhaltgpe` 与 `-s0ixecwake` 同限：「if macOS rewrites GPE0_EN after the quiesce action, Halt GPEs last sleep says cleared again before the halt ended」。要让 macOS 自己 arm 0x6e 只能靠 ACPI 表；本机最终改用 `SSDT-LIDWAKE.aml`（见下），不再保留此参数。
- **`SSDT-LIDWAKE.aml`（`_PRW`）+ `-s0ixecfilter` + `s0ixecignore=…`（2026-12-31 13:04 部署，14:23 重启后开盖唤醒已验证）**：本机 `\_SB.LID` 没有 `_PRW`，macOS 不把 EC GPE 0x6e 算作唤醒源，开盖不醒。12:54 先试过上游 `wake-ssdt-gen.sh` 的 `LID_PRW0=1` 分支（PRW0-only 表 `SSDT-LID-PRW0.aml`，`Name (PRW0, Package{0x6e,0x03})`，76 B，md5 `f650d12c568ff70f554a906cf46af8db`）：13:02 重启加载成功，`S0ixStandby` 读到 `Lid device = "\_SB.LID: _PRW none, PRW0 GPE 0x6e"`，但 14:00 合盖睡眠（`Sleep count=1`、`Last sleep type=7`）后开盖不醒——`EC GPE at last halt = disabled by macOS`、`Wake GPEs armed during halt = GPE 0x69`（无 0x6e），`EC filter log = "#1 06:00:30 UTC not the EC, 0 ignored wakes, queries: [0A]"`（过滤确实看到了开盖 `_Q0A`，但 GPE 没 armed），最后是按键（GPE 0x24）叫醒的，`Last wake source = GPE 0x24, GPE 0x6e (EC)`。原因：上游文档写明 PRW0 只是**附加**的 S0 wake GPE，AppleACPIPlatform 仍要从 `_PRW` 取固件的 wake GPE（PBTN-PRW0.md：「AppleACPIPlatform still obtains the firmware wake GPE from `_PRW`」）；PRW0 分支是给「有 `_PRW` 但 macOS 不 arm」的机型（ThinkPad L13 Yoga Gen 4、Latitude 7430）用的；本机 lid 没有 `_PRW`，上游 `wake-ssdt-gen.sh` 的默认分支是 `SSDT-LIDWAKE`（`_PRW`），`LID_PRW0=1` 只是 `_PRW` 出问题时的退路。现已改为 `SSDT-LIDWAKE.aml`（`Method (_PRW)`：`_OSI("Darwin")` 返回 `Package{0x6e, 0x03}`，否则 `{0x6e, 0}`；100 B，md5 `9c728894fbca1e6f54a1673c45fcd9ad`，ACPI → Add 第 18 项，替换原 PRW0 表）。**代价/风险**（上游 HP EliteBook 840 G8，Tiger Lake + WhateverXe 实测）：① 任何 EC 事件（电池/AC/充电/热敏）都会成为唤醒源；② 上游记录到 lid/EC 唤醒会变成 45 s dark wake，dark wake 后再睡会让 `GFX0()` 挂死（AC 约 20 分钟内可复现；电池过夜开盖时出现），因此上游 README 写「Not for the HP 840 G8」；③ 生成器注释还提醒 `_PRW` 可能让 macOS 在 awake 时把该 GPE 当 wake-only，EC 事件延迟或丢失。本机是 Comet Lake-H + WhateverGreen（不是 TGL WhateverXe），GFX0 挂死是否适用未知；缓解手段是同时开 `-s0ixecfilter` + `s0ixecignore`（26 个非开盖 `_Qxx`：`01,02,03,05,06,07,08,09,0c,10,11,12,13,15,16,18,19,24,25,26,29,2a,50,51,86,87`，来自 DSDT 逐项分类、**不含开盖 `_Q0A`**），名单内的 EC 事件在 halt 内被直接消化并回睡、不产生 dark wake；键盘走 GPE 0x24、电源键 PWRBTN、RTC 不受影响。重启后看：`Wake GPEs armed during halt` 应含 `GPE 0x6e (EC)`（`LID` 设备出现 `acpi-wake-gpe`），合盖→开盖应能唤醒；再看 `EC filter log`/`EC filter totals` 与 `Since boot … dark wakes`。低电量提醒：电池状态事件被忽略后，睡眠中电池掉到极低不会把机器叫醒（本机 `hibernatemode=0`/`standby=0` 本来也不存盘）。回退：删这张表（或换回 PRW0）并重启。

## 睡眠、功耗与使用策略

- **唤醒来源（2026-12-31 14:51 最新核实）**：**开盖、PS/2 键盘、电源键均可从 Deep Idle 唤醒。** `SSDT-LIDWAKE.aml` + `-s0ixecfilter` 在 14:23 重启后生效，14:48:56 合盖 → 14:51:36 开盖实测：`pmset` 记 `Wake from Deep Idle [CDNVA] : due to LID/Lid Open Using AC`，`WakeTime 2.544 sec`；`Wake GPEs armed during halt = "GPE 0x69, GPE 0x6e (EC)"`，`Lid device = "\_SB.LID: _PRW GPE 0x6e, PRW0 none"`，`EC filter log = "#1 06:51:34 UTC EC event that wakes, 0 ignored wakes, queries: [0A]"`（开盖事件被放行，期间没有 EC dark wake）。本次 `DeepIdleInputWake` 的 `KbdUserWakes=0`，因为唤醒来自开盖而不是键盘。另：Deep Idle 唤醒后内建屏会比外接屏晚亮约 2 s——Apple 驱动等待面板上电状态位 2 s 超时后才点亮（`hwSetPanelPower : Timeout powering ON the panel!!`，`PP_STATUS=0x80000008`），链路训练本身只需几十毫秒；这是 Deep Idle 路径的固有现象，无参数可改，不必再查。12-31 23:27:42 开盖一次 `WakeTime 5.753 s`（常规 2.52–2.60 s）：`AppleIntelFramebuffer SetState(2) 5299 ms`，`hwSetPanelPower : Timeout powering ON the panel!!` 从 23:27:37.164 上电到 23:27:42.298 超时共 5.13 s，是同一面板上电超时机制走了完整重试，不是新回归；23:27:37 的 mDNSResponder 维护唤醒紧接开盖，无 DarkWake。以下为当日排障过程（历史记录）：13:02 之前开盖不能唤醒（`pmset` 记 `PWRB/Lid Open` 或 `PWRB/User`，但开盖不醒；`Wake GPEs armed during halt` 只有 GPE 0x69）。曾加入 `s0ixhaltgpe=0x6e`（开盖唤醒，已证明无效并移除）与 `DeepIdleInputWake.kext 1.1.1`（PS/2 键盘按键唤醒，Lilu 插件，上游 Release 资产 md5 `61553c4dcadfa1af3853979677644166`，Kernel → Add 第 33 项、S0ixStandby 之后；触控板是 polling 模式，不能唤醒）。**2026-12-31 12:31 实测**：睡眠一次后由电源键唤醒，`Last wake source = PWRBTN, GPE 0x24, GPE 0x6e (EC)`；`Halt GPEs last sleep` 显示 0x6e 被清（见上）。DeepIdleInputWake 已 armed（`KbdState=1` KbdReady、`KbdIrq=1`、`KbdCmdBefore=0x64 → KbdCmdAfter=0x65`、`Sleeps=1`、`Wakes=1`），但 `KbdUserWakes=0`、`KbdStatusAtWake=0x54`（bit0=0，唤醒时 8042 无按键数据）——该次唤醒没有收到按键，键盘唤醒尚未真正验证；VoodooPS2Controller 2.3.8 已加载，触控板 `TpState=3`（轮询模式，不能唤醒）。 **12-31 12:40 键盘唤醒实测成功**：合盖睡眠后按键盘键，`Sleep count=2`、`Wakes=2`、`KbdUserWakes=1`、`KbdWakeByte=1`（make code）、`UserWakeResult=1`、`UserWakePublished=1`、`LidAtWake=1`、`UserWakeSource=1`（键盘）、`Last wake source = GPE 0x24`，`pmset` 记 `Wake from Deep Idle [CDNVA] : due to /UserActivity Assertion`（直接全醒，无 dark wake）；`Halt GPEs last sleep` 仍显示 0x6e 被清、`status clear at wake`。**2026-12-31 12:54 部署**：`s0ixhaltgpe=0x6e` 移除，改用 `SSDT-LID-PRW0.aml` + `-s0ixecfilter` + `s0ixecignore=…`（见上），等下次重启验证开盖唤醒，并确认唤醒源只剩开盖、键盘、电源键、RTC。**12-31 13:02 重启验证 PRW0**：加载成功但睡眠时 macOS 仍把 EC GPE 关掉（`EC GPE at last halt = disabled by macOS`、armed 只有 GPE 0x69），开盖不醒（过滤看到 `[0A]`），按键才醒。**13:04 改为 `SSDT-LIDWAKE.aml`（`_PRW`）**，保留 `-s0ixecfilter` + `s0ixecignore`，14:23 重启后验证通过（见本条开头）。后续只需留意上游在 HP 840 G8 上记录的「EC/lid 唤醒变成 45 s dark wake → 再睡后 GFX0 挂死」是否在本机出现（看 `Since boot … dark wakes`）。
- 本机只走 **Deep Idle**：S4 休眠与 HBFX 已放弃，S3 被禁用，`hibernatemode=0`。请保持 `SSDT-DeepIdle.aml`、`SSDT-PCI0.LPCB-Wake-AOAC.aml` 等 AOAC/Wake 相关项启用；去掉 Deep Idle 相关配置后合盖只会关屏，没有可用的系统睡眠路径。
- **建议策略：接电过夜合盖睡眠；拔电过夜直接关机。** 短时间离开仍可合盖睡眠，但电池睡眠确实持续掉电，不是关机。`pmset-reduce-wake.sh` 设置 `womp=0 powernap=0 tcpkeepalive=0 proximitywake=0 standby=0 autopoweroff=0 hibernatemode=0 disksleep=0 disablesleep=0 networkoversleep=0`，电池模式 `lowpowermode=1 powernap=0`。旧功耗数字不再适用。2026-12-31 复核：其余项与脚本一致，只有 `disksleep` 实测为 1（脚本目标 0，原因未查；对本机 NVMe 无实际影响，重跑脚本即可对齐）。
- **整机同口径实测**（拔电合盖，整机电池容量法，功率为夜均）：2026-12-10→11 为 **2.483 W / 12.6 小时**；2026-12-21→22 开启 `cstates=0x1ff` 后为 **2.244 W / 11.37 小时**。单段单样本，不能当长期平均值或保证值。按电压统一／库仑效率／各自端点折算，改善约 **0.14–0.24 W（约 6–10%）**；电压归一为 2.482→2.340 W（−0.142 W），库仑效率为 215.8→203.4 mAh/h（−5.8%）。这些是整机实际改善范围。
- **收益来自核心 C6→C7**：CPU 包 RAPL 由约 1.82 W 降至 0.87 W（powerlog；kext 读数约 0.836–0.94 W），`core_mw=0`；12-10 夜没有同口径包级遥测，因此不能把包级降幅直接当作整机收益，也不能把整机改善全部归因于 `cstates` 而略过同夜其他变量。
- **未解决的包级限制**：12-21 夜间采样中封装仍为 PC3，未观察到 PC6–PC10，SLP_S0 断言计数为 0。Deep Idle 的可用不等于包级进入 PC10，也不要把理论值当作已获得收益。
- **平台能力已由 Windows 实测证实（2026-12-24，优先级高于上面旧结论）**：同机同 BIOS 在 Windows 下合盖睡眠 20 分 26 秒，HW DRIPS **98.47%**、平均 **0.646 W**、仅开盖唤醒（[结果](docs/windows-sleep-test-result-2026-12-24.md)）。⇒ 平台/BIOS/EC **支持深 S0ix，不是硬件问题**；包级停在 PC3 是 macOS 侧（驱动/IP 没让 PCH 的 IOSF fabric 完成 block）。注意该次 Windows 是 ACS 默认的「待机网络静默」模式（Wi-Fi 开着，睡着时系统静默网络，唤醒立即可用）。
- 以上整机功率是拔电过夜对照，不是墙插待机功耗，也不是“每小时掉电百分之几”。如需重新计量，分别记录拔电睡眠前后的电池容量与时长，同口径对比，避免与 AC 睡眠或 CPU 包功率混算。
- **S0ix 现状（2026-12-30 收口）**：上游维护者在 issue #22 确认根因是 CSME 的 D0i3 握手（本机 `00:16.0 8086:6e0` 已由 `AppleIntelMEIDriver` 匹配，但 macOS 不走 Linux 式 `mei_stop` → HBM PGI/`H_D0I3C`），S0ixStandby 无法从外部驱动；`Last SLP_S0 blockers at halt` 始终是 `SPA/GBE/SPE/CSE/CNVI`（± `HDA_PGD0/PGD3`），PC3 100% / PC10 0、SLP_S0 计数 0。macOS 侧已无已知参数/kext 手段，详见 [S0ix 现状汇总](docs/s0ix-status-2026-12-30.md)。

## 雷电与脚本状态

`SSDT-thunderbolt-nhi-disable.aml` 仅在 Darwin 下把 `_SB.PCI0.RP01.PXSX` 的 NHI `_STA` 置 0；同时 `Kernel → Block` 的两项 `com.apple.iokit.IOThunderboltFamily`、`com.apple.driver.AppleThunderboltNHI` 均为 `Enabled=true`、`Strategy=Disable`。这里的 Enabled 是启用屏蔽规则，并非启用雷电隧道。当前没有旧版的多档位切换，也不保证任何雷电扩展坞/外置显卡；USB-C 只按 USB3 方式使用。2027-01-01 实机核对：ACPI `RP01` 下无 `PXSX` 节点，但 `00:1c.0` 根端口自身（含 `_PRW` `GPE 0x69`）及下游 JHL7540 的 6 个 PCIe 功能仍在总线上枚举；`AppleThunderboltNHI` 未加载，而 `IOThunderboltFamily` 二进制仍作为依赖在内核内存中加载（0 个实例，`Strategy=Disable` 只禁匹配不禁依赖加载）。USB-C USB3 驱动 `AppleUSBXHCITR` 声明 `kUSBSleepSupported=No`，当前未插外设实测。

`EFI/scripts/oc-setup.sh` 的部分旧子命令已退役（2026-12-31 提交 `cd5e35a`）：`tb` 与 `mic` 现在直接报错退出，不再修改 EFI；旧 `tb-thunderbolt-profile.sh` 按 `EFI/OC` 大写路径/旧 SSDT 与补丁档位工作，**不能作为当前雷电切换或修复方案**。当前雷电就是上文固定屏蔽，内建数字麦靠合入 SoundWire 补丁的 `TGLDmic 0.6.4` + `-tgldmiclilu`，日常请手动选「内建麦克风」或用 `rec-mic-test` 复测。`pmset` 对应现用的 `pmset-reduce-wake.sh`。`pmset -a ttyskeepawake 0` 已核实为 0（AC/电池均同），无需另改。

**清醒 idle 调优（2026-12-31 已部署，立即生效、无需重启）**：`EFI/scripts/install-timer-coalesce.sh` 安装 `/Library/LaunchDaemons/com.thinkway.timer-coalesce.plist` + `/Library/Scripts/timer-coalesce.sh`，把 `kern.timer_coalesce_{kt,fp,ts,tier0}_scale=1`、`_ns_max=10000000`、`tier1_ns_max=20000000`（实时线程与音频/显示硬中断不合并）。来源：HP-Envy-X360-13bf0xxx-EFI 的 `scripts/macos/hp-power-tuning.sh`，本机 `docs/deepidle-power-audit-2026-11-12.md:1662` 曾实测清醒 idle 3.01 W→2.33 W，此前未持久化；只降清醒功耗，不改变睡眠地板与 PC3→PC10。卸载并恢复默认：`EFI/scripts/uninstall-timer-coalesce.sh`。

## 目录

| 路径 | 说明 |
|------|------|
| `EFI/oc/config.plist` | 引导、kext、ACPI、DeviceProperties、NVRAM 等的当前配置 |
| `EFI/oc/Kexts/` | 当前随附 kext；含 `TGLDmic.kext`、合并版 SimpleHDA 等 |
| `EFI/oc/ACPI/` | 编译后的 `.aml` 与对应 `.dsl` 源码。`ACPI → Add` 启用 18 项；`ACPI/disabled/` 中的文件未被引用 |
| `EFI/oc/Drivers/` | 目录内有若干 `.efi`；`UEFI/Drivers` 当前仅 **6 个启用条目**（`OpenRuntime`、`OpenCanopy`、`HfsPlus`、`ToggleSipEntry`、`FirmwareSettingsEntry`、`ResetNvramEntry`）。`OpenLinuxBoot`、`ext4_x64` 的禁用条目已于 2026-12-31 从 config 删除，`AudioDxe` 亦无条目。UEFI 音频未启用，因此不会开机 Chime |
| `EFI/oc/Tools/` | 目录内有 `OpenShell.efi` 与 `startup.nsh`，但 `config.plist` 的 `UEFI` 下**没有** `Tools` 条目，当前并未启用；需要时再在 OpenCore 中添加 |
| `docs/SysReport/` | 本机 ACPI 等原始导出（历史快照，不随配置更新自动重写） |
| [docs/s0ix-experiment-methodology.md](docs/s0ix-experiment-methodology.md) | S0ix 实验方法论：为何单因素阴性只能证伪充分性、先联合充分再逐项减法、历史「排除」结论降级清单 |
| [docs/s0ix-problem-solving-methodology-v2-2026-12-24.md](docs/s0ix-problem-solving-methodology-v2-2026-12-24.md) | S0ix 解题方法论 v2：因果模型、测点判据、假设登记表 H1–H6（H1–H3 已作废）、决策树、已封死/不可判清单 |
| [docs/s0ix-maximal-joint-test-2026-12-23.md](docs/s0ix-maximal-joint-test-2026-12-23.md) | 2026-12-23 最全运行时联合实验：全开仍 PC3 100% / PC6–PC10 全 0，判读与下一步 |
| [docs/windows-sleep-test-result-2026-12-24.md](docs/windows-sleep-test-result-2026-12-24.md) | 2026-12-24 Windows 同机实测：深 S0ix 98.47%、0.646 W，H6「Windows 也进不了深 S0ix」证伪；平台支持，问题在 macOS 侧 |
| [docs/macos-mic-troubleshooting.md](docs/macos-mic-troubleshooting.md) | 内建数字麦当前可用结论、驱动版本、复测方法与历史纠错 |
| [hdmi-recolor/](hdmi-recolor/) | HDMI 泛红用户态重训工具源码、安装脚本与 [使用说明](hdmi-recolor/README.md) |
| `EFI/scripts/` | 辅助脚本；使用前先核对是否已适配当前 EFI（见上） |

将整个 `EFI/` 按 OpenCore 常规方式放到 ESP 根目录使用，**替换前先备份可启动的 EFI**。`EFI/oc/` 已被 git 跟踪，不要用 `git checkout -- EFI/` 恢复个别文件，那会把引导器与其他组件静默换回旧版。备份与临时实验文件放在 `EFI/` 之外，避免被镜像进 ESP。

## 已知限制与升级提醒

- Deep Idle 是当前唯一可用睡眠路径，但包级仍停留在低功耗浅层状态；整机功耗只能按上述实测范围预期，不能承诺某个固定瓦数。
- 独显 P620 在 macOS 下不工作；雷电功能被固定屏蔽。需要扩展坞、雷电存储或 eGPU 时，本配置不能提供支持。
- 内建麦正常工作的前提是合并版 `TGLDmic 0.6.4`、Lilu 与 `-tgldmiclilu`，并在输入设备中选中「内建麦克风」。`SSDT-SNDW-off.aml` 仍启用但旧注释已过期；不要把它当作内建麦已可用的原因，也不要据此声称关闭它效果如何。
- 当前在 macOS **26.7.5（25G450）**核实：ForbiddenItlwm v0.8.0-alpha.2 + BTLEAdvFixup 0.9.15 的 AWDL/蓝牙广播已加载，SimpleHDA 1.0.3 与 TGLDmic 0.6.4 均加载、内建麦克风与音频输出可见；2026-12-29 08:59:24→09:03:30 软件睡眠 246 s、Deep Idle、PWRB/User 正常唤醒（WakeTime 2.540 s，无 panic），`S0ixStandby` 记录 `Last sleep type 7`、`Last SLP_S0 blockers at halt = (SPA, GBE, SPE, CSE, CNVI)`，与 26.7.4 同档；外接 HDMI 已在 26.7.5 复核正常（无泛红）。后续再升级 26.x 时，若 ForbiddenItlwm 白名单不含新构建，隔空投送会退化为纯 Wi‑Fi；驱动参数不是通用的版本绕过承诺，不推荐使用未经核实的 `-itlawdlanybuild`。先在可回退的前提下备份 EFI 与数据，升级后优先验证 Wi‑Fi/AWDL、内建数字麦、外接 HDMI 与睡眠唤醒。
- **IOReportFamily 与 `pmset` 的偶发 GP panic（未定位）**：2026-12-28 17:44:54 与 2027-01-01 01:01:42 各出现一次完全相同的内核 general protection（`pmset` 调用 `IOReportUserClient::_configureInterests` → `IOReporter::configureAllReports` → `OSCollectionIterator::initWithCollection+0x23`）。第二次发生时 PEG0 D3hot 早已回滚，说明与 PEG0 D3hot 无关（当时 05:32 已再次重启，未观察到后续睡眠异常）。原始 panic 文件与说明见 [evidence/panic-ioreport-pmset-20270101/](evidence/panic-ioreport-pmset-20270101/README.md)。采集脚本只用 `pmset -g` / `pmset -g custom` / `pmset -g log`，避免 `pmset` 的 IOReport 通道读取子命令。本地只读唤醒后采集脚本为 `tools/sleep-cycle-collect.sh <label>`（按仓库约定本地维护不入库，输出写入 `evidence/sleep-*.txt`）。
- HDMI 泛红是否出现只能靠人眼判断，`hdmi-recolor` 是事后重训兜底，不检测红色，也不能修复“外接屏根本没有枚举”的情况；详见该目录文档。

---

*仅供学习与交流；请确保在合法授权的设备上使用。*
