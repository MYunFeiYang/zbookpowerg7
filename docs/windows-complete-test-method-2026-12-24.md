# Windows 侧一次性完整测试法（2026-12-24）

> 这份文档是「先测 Windows」这一步的**唯一操作清单**：一次睡眠会话把判定「这台机器能不能进深 S0ix」所需的全部数据拿齐，不再因为漏采而重测。

> **结果（2026-12-24 13:03 采集）**：Windows 进了深 S0ix——HW DRIPS 98.47%、0.646 W、仅 Lid 唤醒。⇒ 按下面的判据，硬件能力存在，macOS 线继续；H6 证伪。详见 [windows-sleep-test-result-2026-12-24.md](windows-sleep-test-result-2026-12-24.md)。该次为 ACS 默认的待机网络静默模式。
> 配套脚本已补全采集项：`sleep-probe/win-sleep-prep.cmd`（睡前）、`sleep-probe/win-sleep-collect.cmd`（醒后）。
> 判读细则与陷阱见 [windows-verification-checklist-2026-12-24.md](/Volumes/Common/workplace/zbookpowerg7/docs/windows-verification-checklist-2026-12-24.md)；旧命令卡见 [windows-verification-runbook.md](/Volumes/Common/workplace/zbookpowerg7/docs/windows-verification-runbook.md)。

---

## 0. 为什么先测 Windows：它是「可行性判据」，不是「技术前置」

- 逻辑上 macOS 成功并不要求 Windows 成功；但厂商只对 Windows 做认证，**Windows 默认配置 + 干净条件下能不能进深 S0ix（PC10 / SLP_S0# / HW DRIPS）**是这台机器「平台/固件到底给不给深 S0ix」的最直接判据：
  - Windows 能进深 S0ix ⇒ 硬件能力存在，macOS 线值得继续，且 Windows 的 DRIPS/瓦数/blocker 名单就是对照基线；
  - Windows 原生也进不去（或耗电一样高）⇒ 平台层不提供，继续在 macOS 侧盲调没有意义，应停手换方向（Windows 上查 blocker / Linux 对照 / 降级目标）。
- 现有的唯一 Windows 样本（12-24 09:02–09:07，302.56 s / 347 mWh ≈ 4.13 W）**不能当判据**：只有 5 分钟、带外接 HDMI、无 HW DRIPS 字段、无分项。所以必须补一次干净、完整、一次到位的测试。
- 口径提醒：Windows 失败 ≠ 100% 硬件不支持（Windows 自己的驱动也可能挡），但它足以把「继续 macOS 盲改」的优先级降到最低。

---

## 1. 一次到位要拿到的 7 类数据

| # | 数据 | 由什么产生 | 回答什么 |
|---|---|---|---|
| 1 | SleepStudy HTML + XML（7 天） | `powercfg /sleepstudy` | 官方 `Info.HwLowPowerStateTime`（HW DRIPS）、`BlockerGroups`、段时长/容量 |
| 2 | System Sleep Diagnostics HTML + XML | `powercfg /systemsleepdiagnostics` | 另一份官方 DRIPS/阻塞者视角，交叉验证 |
| 3 | 电池报告 | `powercfg /batteryreport` | 独立瓦数估算，与 SleepStudy ΔmWh 对照 |
| 4 | 睡前后快照 | prep 脚本 | 睡眠可用性、唤醒源/定时器/请求、Hibernate-after、合盖动作、完整电源方案 |
| 5 | 系统/固件版本 | prep 脚本 | BIOS 版本、机型、CPU、Windows build（留档对照） |
| 6 | 醒后唤醒信息 + 系统事件日志 | collect 脚本 | 是谁把机器叫醒、是否中途醒来 |
| 7 | （可选）硬件计数器 + WPR 轨迹 | HWiNFO / RWEverything / `wpr` | MSR 0x632（PKG_C10_RESIDENCY）与 SLP_S0_RES 的直接证据；设备级归因 |

---

## 2. 操作步骤（按顺序，一次做完）

### 步骤 0｜准备
1. 接上 AC、开机、亮屏、解锁，**不要拔任何东西**。
2. 以**管理员**身份打开 CMD（右键 → 以管理员身份运行）。
3. （可选，建议）准备两个只读小工具：HWiNFO64（便携版，Sensors-only 模式）、RWEverything（读 MSR/物理内存）。Windows 11 若拦 RWEverything 的驱动就跳过，不勉强。

### 步骤 1｜睡前采集（接 AC 时做）
- 右键 `sleep-probe/win-sleep-prep.cmd` → **以管理员身份运行**；若要 WPR 轨迹：`win-sleep-prep.cmd trace`（需 Windows Performance Toolkit）。
- 手工等价命令见 §3。
- 核对三件事（脚本结尾也会提示）：
  - `05-hibernate-idle.txt`：`Current DC Power Setting Index: 0x00000000`（否则睡到一半会转休眠）；
  - `06-lid-action.txt`：`Current DC Power Setting Index: 0x00000001`（合盖 = 睡眠）；
  - `04-requests.txt`：没有活动请求（全是 None）。
- （可选）硬件计数器「睡前值」：HWiNFO64 记录 `CPU Package C-State Residency` 的 C6/C8/C10 读数；RWEverything 读 **MSR 0x632**（PKG_C10_RESIDENCY，64 位）与 **物理地址 0xFE00193C**（PWRMBASE+0x193C，SLP_S0_RES），把数值和时间写进 `%OUT%\hwcounters-before.txt`。
- 若 `01-waketimers.txt` 里有定时唤醒，记下即可（不改）。

### 步骤 2｜执行睡眠
1. 拔掉外接显示（HDMI / DP / USB-C）和所有 USB 设备（鼠标、U 盘、扩展坞）。
2. 拔掉 AC 电源适配器。
3. **合盖**，等 **90–120 分钟**（至少 60 分钟；≥1 h 才有机会拿到 HW DRIPS 字段，越长越能看线性度）。
4. 期间**不要开盖、不要插电、不要碰机器**。

### 步骤 3｜醒后采集
1. 开盖唤醒、登录。
2. 右键 `sleep-probe/win-sleep-collect.cmd` → **以管理员身份运行**。
3. （可选）再读一次 MSR 0x632 与 0xFE00193C，写进 `%OUT%\hwcounters-after.txt`。

### 步骤 4｜回传
- 把整个 `%USERPROFILE%\Desktop\zbook-power-check` 文件夹拷到 `/Volumes/Common/workplace/zbookpowerg7/`，回一句「跑好了」。

---

## 3. 手工命令（不用脚本时照抄，管理员 CMD）

```bat
set OUT=%USERPROFILE%\Desktop\zbook-power-check
mkdir "%OUT%"
:: --- 睡前 ---
powercfg /a                                              > "%OUT%\00-available-sleepstates.txt"
powercfg /waketimers                                     > "%OUT%\01-waketimers.txt"
powercfg /devicequery wake_armed                         > "%OUT%\02-wake-armed.txt"
powercfg /lastwake                                       > "%OUT%\03-lastwake.txt"
powercfg /requests                                       > "%OUT%\04-requests.txt"
powercfg /q SCHEME_CURRENT SUB_SLEEP HIBERNATEIDLE       > "%OUT%\05-hibernate-idle.txt"
powercfg /q SCHEME_CURRENT SUB_BUTTONS LIDACTION         > "%OUT%\06-lid-action.txt"
powercfg /q SCHEME_CURRENT                               > "%OUT%\07-power-scheme-all.txt"
systeminfo                                               > "%OUT%\08-systeminfo.txt"
powershell -NoProfile -Command "Get-CimInstance Win32_BIOS | Format-List Manufacturer,SMBIOSBIOSVersion,ReleaseDate; Get-CimInstance Win32_ComputerSystem | Format-List Manufacturer,Model,SystemFamily; Get-CimInstance Win32_Processor | Format-List Name" > "%OUT%\09-bios.txt"
ver                                                      > "%OUT%\10-winver.txt"
:: --- 睡眠：拔 HDMI/DP/USB-C 显示、拔 USB 设备、拔 AC、合盖 90-120 min ---
:: --- 醒后 ---
powercfg /batteryreport /output "%OUT%\battery-20261224.html"
powercfg /sleepstudy /duration 7 /output "%OUT%\sleepstudy-20261224.html"
powercfg /sleepstudy /duration 7 /output "%OUT%\sleepstudy-20261224.xml" /xml
powercfg /systemsleepdiagnostics /output "%OUT%\sleepdiag-20261224.html"
powercfg /systemsleepdiagnostics /output "%OUT%\sleepdiag-20261224.xml" /xml
powercfg /lastwake                                       > "%OUT%\11-lastwake-after.txt"
powercfg /waketimers                                     > "%OUT%\12-waketimers-after.txt"
wevtutil qe System /c:400 /rd:true /f:text               > "%OUT%\13-system-last400.txt"
wevtutil epl System "%OUT%\System.evtx"
```

WPR 轨迹（仅 `win-sleep-prep.cmd trace` 或用下面两条）：

```bat
wpr -start Power
wpr -stop "%OUT%\standby.etl"
```

---

## 4. 判读（拿到报告后我按这个算）

- **只取 `Type=2` 且 `OnAc=false` 的段**（`Type=1` 是关屏，不算睡眠）。
- **深 S0ix 判据**：`HW% = (Info.HwLowPowerStateTime / 1e7) / (Duration / 1e6) × 100`（Hw 单位 100 ns，Duration 单位 µs）：
  - `HW% ≥ 90%` ⇒ 深 S0ix 达标（硬件 DRIPS）；
  - `80% ≤ HW% < 90%` ⇒ 临界，需看 `SwLowPowerStateTime` 与 blocker；
  - `HW% < 80%` 或字段缺失 ⇒ 未进深 S0ix。
- **瓦数**：`ΔmWh / 时长(h)`（如 347 mWh / 0.084 h ≈ 4.13 W），与 `batteryreport` 的 Battery drains 表独立估算交叉；看长睡是否线性，排除 BMS 滤波/短窗伪影。
- **耗电点**：`BlockerGroups` 的 `ActiveTimePercent`（FX Devices / SOC Subsystems / Processors / Activators）；`sleepdiag` 的 blockers；事件日志里的唤醒源；有 ETL 时用 WPA 的 Platform Idle State / DRIPS graph / Device Dstate。
- **硬件计数器**（若采了）：MSR 0x632 醒后 − 睡前 > 0 ⇒ 包进入了 PC10；0xFE00193C 醒后 − 睡前 > 0 ⇒ SLP_S0# 拉低过。两者任一为 0 都与「深 S0ix」矛盾，要回头查读数方法。
- 参考 Microsoft [Modern standby SleepStudy](https://learn.microsoft.com/en-us/windows-hardware/design/device-experiences/modern-standby-sleepstudy) 分级：DRIPS < 80% 或掉电 ≥ 1%/h 红；80–94% 或 0.33–1%/h 黄；其余绿。

---

## 5. 决策树（这次结果直接决定下一步）

| 结果 | 结论 | 下一步 |
|---|---|---|
| HW% ≥ 90%，耗电低 | Windows 支持深 S0ix | 平台 capable → 继续 macOS 线；以 Windows 的 blocker 名单/DRIPS 为线索 |
| HW% ≥ 90%，但瓦数高 | 支持，但有设备耗电 | 仍 capable → 继续 macOS 线；瓦数目标参考此值 |
| HW% < 80% 或无字段 | Windows 原生也未进深 S0ix | 停止 macOS 盲改；先看 sleepdiag/事件日志找 Windows 侧 blocker，或做 Linux `rtcwake -m freeze` 对照 |
| 报告里没有新的 Type=2 段 | 根本没睡成 | 看 `11-lastwake-after.txt` / 事件日志找原因（唤醒源/合盖动作/设置），修条件后只重测睡眠一步 |

---

## 6. 可选第二格（只在需要时，不是必须）

- 若主测后显示 Wi-Fi/网络是 blocker，或想看「最好情况」：**断 Wi-Fi**（关网络待机）后按同样步骤再跑一次，报告另存 `...-nowifi.html`。
- 不建议改的东西：S3 / `PlatformAoAcOverride` 注册表、BIOS AOAC 开关（`docs/firmware-facts-ledger.md:299` 已封板）、任何电源方案设置。全程只读。

---

## 7. 预期产出文件（`%OUT%`）

`00-available-sleepstates.txt`、`01-waketimers.txt`、`02-wake-armed.txt`、`03-lastwake.txt`、`04-requests.txt`、`05-hibernate-idle.txt`、`06-lid-action.txt`、`07-power-scheme-all.txt`、`08-systeminfo.txt`、`09-bios.txt`、`10-winver.txt`、`battery-20261224.html`、`sleepstudy-20261224.html`、`sleepstudy-20261224.xml`、`sleepdiag-20261224.html`、`sleepdiag-20261224.xml`、`11-lastwake-after.txt`、`12-waketimers-after.txt`、`13-system-last400.txt`、`System.evtx`，以及可选的 `hwcounters-before.txt`、`hwcounters-after.txt`、`standby.etl`。
