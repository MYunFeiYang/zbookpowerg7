# Windows ↔ macOS PMC 逐位对照操作卡（ZBook Power G7 / CML-H）

> **目的**：回答最后一个未决问题——同一台机器在 Windows DRIPS 98.47% 时，`SLP_S0_DBG` 与 `SLP_S0_RES` 的**硬件实测**到底满足哪些条件，和 macOS 的 `CC7=100% / SLP_S0=0` 逐位差在哪。
> **本卡只采数，不改 BIOS / 注册表 / 电源方案 / 驱动 / macOS 配置**。唯一的可选写入是 `SLP_S0_DBG0` bit31（诊断锁存位，Linux `intel_pmc_core` 每次读 S0ix 调试位都会置/清它），可恢复。
> **前置**：Windows 已能复现那次 98.47% DRIPS（12-24 12:42 长睡）；不需要重跑 2 h 长睡，**30–60 min 合盖电池睡眠**即可（只要 SleepStudy 显示进过 DRIPS）。

---

## 0. 一句话原理

- CML-H 的 `PWRMBASE` 固定为 **`0xFE000000`**（Linux `drivers/platform/x86/intel/pmc/cnp.c` 与 Intel 400 系 PCH Datasheet Vol2 620855-002 §5.3.9–11/128–129 均确认），因此可直接按物理地址读 PMC 寄存器，无需找 PCI BAR。
- `SLP_S0_DBG0/1/2`（`0xFE0010B4/0B8/0BC`）在 CPU 首次进入 C10 时**锁存**；置 bit31 `LATCH_SLPS0_EVENTS` 可强制重新锁存并保留到读完（Linux `pmc_core_slps0_dbg_latch()` 的做法：读 `0x10B4` → `| 0x80000000` 写入 → 读 3 个寄存器 → `& ~0x80000000` 清位）。
- `SLP_S0_RES`（`0xFE00193C`，本机 LPIT 频率 9580 Hz）是**累计驻留计数**：睡眠期间增长 ⇒ `SLP_S0#` 真实断言过；恒 0 ⇒ 没进 S0ix。
- `PPRSR0/1`（`0xFE001DE0/1DE4`）是**实时** power-gate request 状态，**醒后读数反映的是 S0，不是 halt 快照**；醒后读它只能作旁证，不能拿来判断「DRIPS 期间谁在请求供电」。真正的 halt 快照只有 `SLP_S0_DBG0/1/2`（锁存）+ `SLP_S0_RES`（累计）。

---

## 1. 工具准备（Windows 侧，管理员）

1. 下载 **RWEverything**（`RwEverything.exe` 便携版，无需安装，管理员运行；它自带内核驱动，Secure Boot 可能拦截未签名驱动，若启动报错记下提示即可，不要去改 Secure Boot）。
2. 管理员 CMD 确认 SleepStudy 可复现：`powercfg /sleepstudy /duration 7 /output "%USERPROFILE%\Desktop\zbook-power-check\sleepstudy-before-pmc.html"`。
3. 在桌面建 `%USERPROFILE%\Desktop\zbook-power-check\pmc-compare\`，用于存填写好的读数表。

> RWEverything 操作路径（不同版本菜单名略有差异）：**Access → Memory**（或 Physical Memory）→ 输入起始物理地址与长度（十六进制）→ **Read**；要写 DWORD 时先读原件、选中 4 字节、右键 **Edit / Write** 输入新值、立刻再 Read 核对。参考操作范式见 [RWEverything 使用说明](https://www.positioniseverything.net/rweverything-hardware-read-write-utility/)（读基线 → 最小掩码写 → 回读确认）。

### 1.1 若 RWEverything 启动即报「驱动无法加载 / Access Denied」

Win10/11 22H2+ 上 `RwDrv.sys` 被 **Microsoft Vulnerable Driver Blocklist** 拦截；而只要**内存完整性（HVCI）或 Smart App Control 任一开启**，该封锁清单就会被强制，**只关其中一个无效**。这是驱动签名/策略问题，与 Secure Boot 无关，不要去改 Secure Boot 或 BitLocker。

临时放行（**仅本次采集，采完立刻还原**）：

1. `Win + I` → 隐私和安全性 → Windows 安全性 → 设备安全性 → 核心隔离详细资料 → **内存完整性 = 关** → 重启。
2. 管理员 CMD 关闭易受攻击驱动封锁清单并重启：
   ```bat
   reg add "HKLM\SYSTEM\CurrentControlSet\Control\CI\Config" /v VulnerableDriverBlocklistEnable /t REG_DWORD /d 0 /f
   shutdown /r /t 0
   ```
3. 管理员运行 RWEverything，按步骤 A–D 读数。
4. **还原**（顺序相反，再重启一次）：
   ```bat
   reg add "HKLM\SYSTEM\CurrentControlSet\Control\CI\Config" /v VulnerableDriverBlocklistEnable /t REG_DWORD /d 1 /f
   ```
   再回到核心隔离详细资料把**内存完整性 = 开**，重启确认。

若 Smart App Control 处于「开」状态，需先设为「关」（不可从关直接切回开，需重置/重装才能恢复，故**不要**为这次采集去动 SAC；先查 `Microsoft Defender → 应用和浏览器控制 → Smart App Control` 是否为「评估/关」）。

不改动系统防护的替代：使用带微软签名的 [WinPmem 4.0 RC2 signed](https://github.com/Velocidex/WinPmem/releases/tag/v4.0.rc1)（`go-winpmem_amd64_1.0-rc2_signed.exe`）加载已签名内存驱动后读取 `0xFE000000` 区间；但它只提供整机内存镜像 `acquire`，需要事后按物理地址偏移切出 4 字节，操作量远大于 RWEverything。

### 1.2 一键脚本（推荐，免 GUI、免手抄寄存器）

把整目录 [tools/windows-pmc-kit](/Volumes/Common/workplace/zbookpowerg7/tools/windows-pmc-kit/) 拷到 Windows 机（内含 `Rw.exe` v1.7.0.0 x64 便携版 12,587,935 字节，已内嵌 `RwDrv.sys`，SHA-256 `5e009cdfc283d7f0d3dd777d40bcd23ecd78d8d7e93fc9cedcfb6d9dbe0b7701`；来源 [PyRW 随包二进制](https://github.com/csm10495/PyRW/blob/master/pyrw/bin/x64/Rw.exe)，因[官网下载链](http://rweverything.com/download)当前跳转至无关站点）。脚本优先用同目录 `Rw.exe`，也可 `-RwPath` 指定。**全程只需双击两次同一个 `.cmd`**：

1. 第一次双击（自动提权）→ 检查 SAC、保存原 HVCI/VDB 状态、临时关闭两者、注册一个最高权限的 AtLogOn 任务并自动重启。
2. 重启登录后**自动**执行睡眠前采集：用 `Rw.exe /Min /NoLogo /Stdout /Command="R32 0xFE..."` 读 6 个寄存器，必要时 `W32 0xFE0010B4 <原值|0x80000000>` 置诊断锁存位，并提示你合盖。
3. 拔掉 AC/HDMI/USB、合盖 **30–60 min** 后开盖登录，第二次双击 `.cmd` → 读 6 个寄存器、恢复锁存位、还原 HVCI/VDB、跑 `powercfg /sleepstudy`，在 `%USERPROFILE%\Desktop\zbook-power-check\pmc-compare\` 生成 `pmc-result.json` 与 `pmc-result.txt`，最后重启一次生效防护。
4. 把 `pmc-result.json`（及 `sleepstudy-pmc.xml`）拷回 `/Volumes/Common/workplace/zbookpowerg7/`，macOS 侧只需一条命令：
   ```bash
   python3 tools/s0ix-pmc-compare.py --result pmc-result.json \
     --mac-dbg 0x80000032,0x00000ac9,0x0000028a --mac-res 0x00000000
   ```

脚本基于 RWEverything 自带命令行（`R32`/`W32`，见 [PyRW](https://github.com/csm10495/PyRW) 与 [RWEverything CLI 示例](https://gist.github.com/Earthbadger/166436d791822d6b140d58e231cb1075)）；除诊断锁存位外不写任何硬件寄存器，异常时可用 `-Stage restore` 强制还原防护并删除计划任务。

---

## 2. 步骤 A：先做「零写入」预读（推荐第一步）

醒着的状态下，用 RWEverything 读这 **6 个地址**（长度 4 字节、DWORD、小端；地址列填物理地址，值列填 8 位十六进制）：

| 地址 | 名称 | 读出值 | 备注 |
|---|---|---|---|
| `0xFE0010B4` | `SLP_S0_DBG0` | `________` | 看 bit31 是否已是 `8` 开头（Windows PEP 可能已自己 arm） |
| `0xFE0010B8` | `SLP_S0_DBG1` | `________` | |
| `0xFE0010BC` | `SLP_S0_DBG2` | `________` | |
| `0xFE00193C` | `SLP_S0_RES` | `________` | 记作 `R_before`，必须记，醒后要算增量 |
| `0xFE001DE0` | `PPRSR0` | `________` | 仅 S0 基线旁证 |
| `0xFE001DE4` | `PPRSR1` | `________` | 仅 S0 基线旁证 |

**分支判断**：
- 若 `0xFE0010B4` 的 bit31 已为 1（值 `8xxxxxxx`）且 `SLP_S0_DBG0/1/2` 非全 0 ⇒ Windows 已自行锁存，**跳到步骤 C**，无需任何写入。
- 若 `SLP_S0_DBG0/1/2` 全 0，或想确认这一次长睡的锁存 ⇒ 做步骤 B（一次 bit31 写入）。

---

## 3. 步骤 B：arm `LATCH_SLPS0_EVENTS`（唯一可选写入）

1. 在读出的 `0xFE0010B4` 原值 `d0` 上**只置 bit31**：`new = d0 | 0x80000000`（例如 `d0=0x00000032` → 写 `0x80000032`）。不要改其他位。
2. 写入 `0xFE0010B4 = new`，**立刻回读**确认 bit31 = 1；把 `d0` 和 `new` 都记进表。
3. 保持 RWEverything 不动（不要清位），直接进入步骤 C。

> 安全性：这是 Intel EDS 定义的诊断锁存位，Linux `intel_pmc_core` 每次读 `SLP_S0_DBG` 前都置位、读完清位；不涉及供电/时钟/固件控制。万一中途出错，把 `0xFE0010B4` 写回 `d0` 即可恢复。

---

## 4. 步骤 C：与 macOS 对齐的一次干净电池睡眠

1. 拔 HDMI/DP/USB-C 显示与外接 USB 设备，拔 AC（与 12-24 12:42 那次 98.47% DRIPS 条件一致）。
2. 合盖 **30–60 min**，期间不开盖、不插电、不触控板/键盘唤醒。
3. 开盖唤醒、登录。

---

## 5. 步骤 D：醒后立刻读数（**先读，后清锁存位**）

用 RWEverything 按此顺序读并填表：

| 顺序 | 地址 | 名称 | 读出值 | 含义 |
|---|---|---|---|---|
| 1 | `0xFE0010B4` | `SLP_S0_DBG0` | `________` | bit31 应为 1（锁存有效）；`AUDIO_D3`(b0)/`XHCI_D3`(b2)/`LPIO_D3`(b3) 等 1=满足 |
| 2 | `0xFE0010B8` | `SLP_S0_DBG1` | `________` | `MAIN_PLL_OFF`(b4)/`XOSC_OFF`(b5)/`AUDIO_PLL_OFF`(b2) 等 1=满足 |
| 3 | `0xFE0010BC` | `SLP_S0_DBG2` | `________` | `CSME_GATED`(b1)/`MPHY_CORE_GATED`(b0)/`GBE_NO_LINK`(b4)/`PCIE_LOW_POWER`(b6)/`PMSYNC_STATE_IDLE`(b12) 1=满足；`ISH_VNNAON_REQ_ACT`(b7)/`CNV_VNNAON_REQ_ACT`(b9) 1=活跃阻塞 |
| 4 | `0xFE00193C` | `SLP_S0_RES` | `________` | 记作 `R_after`；`R_after - R_before > 0` 即硬件进过 S0ix |
| 5 | `0xFE001DE0` | `PPRSR0` | `________` | S0 实时旁证（非 halt 快照） |
| 6 | `0xFE001DE4` | `PPRSR1` | `________` | S0 实时旁证（非 halt 快照） |

**读完再清位**：把 `0xFE0010B4` 写回 `d0 & 0x7FFFFFFF`（或步骤 A 读到的原值），恢复现场。

然后跑一次常规采集确认本次确实进了 DRIPS：
```bat
powercfg /sleepstudy /duration 7 /output "%USERPROFILE%\Desktop\zbook-power-check\sleepstudy-pmc.html"
powercfg /sleepstudy /duration 7 /output "%USERPROFILE%\Desktop\zbook-power-check\sleepstudy-pmc.xml" /xml
```

---

## 6. 步骤 E：回传（只需 6 个数 + 目录）

若用 §1.2 一键脚本，直接拷 `pmc-result.json` + `sleepstudy-pmc.xml` 回 `/Volumes/Common/workplace/zbookpowerg7/`，说「PMC 读好了」即可。

手工路径：把这 6 个十六进制值（含 `R_before`、`d0`/`new`、SleepStudy 的 DRIPS%）贴回来，或把 `%USERPROFILE%\Desktop\zbook-power-check\pmc-compare\` 连同 `sleepstudy-pmc.xml` 拷到 `/Volumes/Common/workplace/zbookpowerg7/`。

我这边用 [s0ix-pmc-compare.py](/Volumes/Common/workplace/zbookpowerg7/tools/s0ix-pmc-compare.py) 逐位对照，例：
```bash
python3 tools/s0ix-pmc-compare.py \
  --win-dbg 0x...,0x...,0x... --win-res 0x... \
  --mac-dbg 0x80000032,0x00000ac9,0x0000028a --mac-res 0x00000000
```

---

## 7. macOS 侧已知对照值（已采，无需重测）

| 寄存器 | macOS 值 | 性质 | 关键位 |
|---|---|---|---|
| `SLP_S0_DBG0` | `0x80000032` | halt 锁存 | `AUDIO_D3=0`, `XHCI_D3=0`, `LPIO_D3=0`；`OTG/SDX/SATA_D3=1` |
| `SLP_S0_DBG1` | `0x00000ac9`（另一次 `0x000008c9`） | halt 锁存 | `MAIN_PLL_OFF=0`, `XOSC_OFF=0`, `AUDIO_PLL_OFF=0`, `USB2_PLL_OFF=0`；`PCIE_CLKREQS_IDLE=1` |
| `SLP_S0_DBG2` | `0x0000028a` | halt 锁存 | `CSME_GATED=1`, `DYN_FLEX_IO_IDLE=1`；`MPHY_CORE_GATED=0`, `GBE_NO_LINK=0`, `PCIE_LOW_POWER=0`, `PMSYNC_STATE_IDLE=0`, `ISH_VNNAON_REQ_ACT=1`, `CNV_VNNAON_REQ_ACT=1` |
| `SLP_S0_RES` | `0` | 累计驻留 | 全程 `SLP_S0#` 未断言 |
| `PPRSR0` | `0x98681293` / `0x98680093` | **启动期快照**（非 halt） | 12 域请求供电（含 `CSE`/`CSE_PMT`/`CSE_USBR`/`MPHY`/`HDA`/`XHCI`） |
| `PPRSR1` | `0xe38fbfc7` | **启动期快照**（非 halt） | 5 个 CSME 域 + bit19 CNVi WiFi AGT51 请求供电 |

> 口径提醒：macOS 的 `PPRSR0/1` 来自 `sysctl debug.s0ix.pmc` 的 `start=`（开机早期快照），与 Windows 醒后读的 `PPRSR0/1` 都**不是** halt 时刻的同一类数据；真正可比的是 `SLP_S0_DBG0/1/2` 与 `SLP_S0_RES`。若日后要严格比对 halt 时刻的 `PPRSR0/1`，需要内核态在 DRIPS 进入点采样（WinDbg KDNET 或专用驱动），不在这张操作卡范围内。

---

## 8. 判读决策树

| Windows 结果 | 说明 | 下一步 |
|---|---|---|
| `R_after > R_before` 且 `SLP_S0_DBG` 多项满足（尤其 `CSME_GATED=1`、`MAIN_PLL_OFF=1`、`XOSC_OFF=1`、`MPHY_CORE_GATED=1`、`GBE_NO_LINK=1`、`PMSYNC_STATE_IDLE=1`） | 坐实硬件/固件能力齐备，差异落在 Windows 驱动把 GLAN/HDAS/XHC/CNVW 静默 + CSME 客户端 quiesce 的完整协同态；macOS 缺的是这套协同，不是单个寄存器 | 维持现行结论 `CC7=100%/PC3=99%`，不再叠加 boot-arg/kext |
| `R_after > R_before` 但 Windows 某些 `SLP_S0_DBG` 位与 macOS 一样为 0 | 这些位不是 S0ix 的必要条件（部分条件被 latch 时序/硬件实现绕过），应修正 §2.2 的「缺失位=阻塞」判据 | 按实测差异表重排优先级，但仍不构成 macOS 可执行修复 |
| `R_after == R_before` 且 `SLP_S0_DBG0/1/2` 全 0（bit31 未锁存） | 本次未进 DRIPS 或 latch 未生效 | 确认 SleepStudy 的 DRIPS%，重做步骤 B–D 一次 |
| RWEverything 驱动装不上 / 读 `0xFE00193C` 恒 0xFFFFFFFF | 见 §1.1：HVCI + 驱动封锁清单拦截 `RwDrv.sys`，或地址空间选错 | 按 §1.1 临时放行并还原；或先用 `0xFE0010B4` 能否读到非全 F 值区分「驱动问题」与「地址空间问题」 |

---

## 9. 来源

- Intel 400 Series PCH Datasheet Vol 2（620855-002）§5.3.9–11 / §5.3.90 / §5.3.128–129
- Linux `drivers/platform/x86/intel/pmc/{cnp.c,core.c,core.h}`：`CNP_PMC_SLPS0_DBG_OFFSET=0x10B4`、`CNP_PMC_PPRSR0=0x1DE0`、`CNP_PMC_LATCH_SLPS0_EVENTS=BIT(31)`、`pmc_core_slps0_dbg_latch()`
- chipsec `cfg/8086/pch_4xx.xml`；本机已验证 `PWRMBASE=0xFE000000`、LPIT 频率 9580 Hz
- [如何在 Windows 11 執行 RW Tool？(關閉 Driver Block Rules)](https://adersaytech.com/kb-article/run-rw-tool-on-win11-22h2.html)；[StackOverflow: RWeverything / He do not working on Windows 11](https://stackoverflow.com/questions/75356963/rweverything-he-do-not-working-on-windows-11)
- 既有分析：[s0ix-macos-solution-path-2026-12-24.md](/Volumes/Common/workplace/zbookpowerg7/docs/s0ix-macos-solution-path-2026-12-24.md) §2.2 / §9.6–9.7、[pmcdump-v16-sleep-scan-2026-11-23.md](/Volumes/Common/workplace/zbookpowerg7/docs/pmcdump-v16-sleep-scan-2026-11-23.md) §13
