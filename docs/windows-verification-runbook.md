# Windows 复核：逐步命令卡（2026-12-24）

> **2026-12-24 更新**：脚本已补全采集项（合盖动作、完整电源方案、systeminfo/BIOS、System Sleep Diagnostics、事件日志、醒后 lastwake/waketimers），睡眠时长改为 **90–120 min（至少 60 min）**。一次到位的完整清单与判读/决策树见 [windows-complete-test-method-2026-12-24.md](/Volumes/Common/workplace/zbookpowerg7/docs/windows-complete-test-method-2026-12-24.md)。
> **注意**：两个 `.cmd` 必须是 **CRLF + 纯 ASCII**（2026-12-24 曾因 LF 换行导致 cmd 逐词报「不是内部或外部命令」，已修正）。以后编辑后请用 `file` 确认是 `with CRLF line terminators`。

全部命令在**管理员 CMD / PowerShell** 执行；零配置改动，只生成报告。
输出目录统一：`%USERPROFILE%\Desktop\zbook-power-check`（简称 `%OUT%`）。

---

## 方式 A：两条命令脚本（推荐，最省事）

| 时机 | 操作 |
|---|---|
| 睡前 | 右键 `sleep-probe/win-sleep-prep.cmd` → **以管理员身份运行** |
| 若还要 WPR 设备级轨迹 | 管理员 CMD 执行 `win-sleep-prep.cmd trace`（需先装 Windows Performance Toolkit） |
| 检查 | `%OUT%\05-hibernate-idle.txt` 中 `Current DC Power Setting Index` 必须为 `0x00000000` |
| 睡眠 | **拔 HDMI/DP/USB-C 显示与 USB 设备 → 拔 AC → 合盖 90–120 min（至少 60 min）**，期间不开盖、不插电 |
| 醒后 | 右键 `sleep-probe/win-sleep-collect.cmd` → **以管理员身份运行** |
| 回传 | 把整个 `zbook-power-check` 文件夹拷到 `/Volumes/Common/workplace/zbookpowerg7/`，说「跑好了」 |

`prep` 逐条执行：`powercfg /a`、`/waketimers`、`/devicequery wake_armed`、`/lastwake`、`/requests`、`/q SCHEME_CURRENT SUB_SLEEP HIBERNATEIDLE`、`/q SCHEME_CURRENT SUB_BUTTONS LIDACTION`、`/q SCHEME_CURRENT`（全量）、`systeminfo`、BIOS/机型/CPU（CIM）、`ver`（各存一个 txt）。
`collect` 逐条执行：`powercfg /batteryreport /output ...`、`powercfg /sleepstudy /duration 7 /output ...html`、`... /xml`、`powercfg /systemsleepdiagnostics /output ...html`、`... /xml`、醒后 `/lastwake`、`/waketimers`、`wevtutil qe System /c:400 /rd:true /f:text`、`wevtutil epl System System.evtx`；仅当 `prep trace` 启动过轨迹时才 `wpr -stop standby.etl`。

---

## 方式 B：手工逐条命令（不用脚本时照抄）

### 步骤 1｜睡前只读快照

```bat
set OUT=%USERPROFILE%\Desktop\zbook-power-check
mkdir "%OUT%"

powercfg /a                                                      > "%OUT%\00-available-sleepstates.txt"
powercfg /waketimers                                             > "%OUT%\01-waketimers.txt"
powercfg /devicequery wake_armed                                 > "%OUT%\02-wake-armed.txt"
powercfg /lastwake                                               > "%OUT%\03-lastwake.txt"
powercfg /requests                                               > "%OUT%\04-requests.txt"
powercfg /q SCHEME_CURRENT SUB_SLEEP HIBERNATEIDLE               > "%OUT%\05-hibernate-idle.txt"
```

核对：`05-hibernate-idle.txt` 必须出现 `Current DC Power Setting Index: 0x00000000`（非 0 则会被 Hibernate after 截断，先记下原值，不要改）。

### 步骤 2｜（可选）启动 WPR Power 轨迹

仅当要回答「具体哪个设备/激活器不让 SoC 进 DRIPS」时做；需 Windows Performance Toolkit（`where wpr` 可查）。

```bat
wpr -start Power
```

### 步骤 3｜执行一次干净的电池长睡

1. 拔外接 PHL 241B8Q 的 HDMI 线（与 macOS 18:13 那格对齐）。
2. 拔电源适配器。
3. 合盖 **90–120 min**（≥1 h 才有机会拿到 HW DRIPS 字段），期间不要开盖、不要插电。
4. 开盖唤醒、登录。

### 步骤 4｜醒后出报告

```bat
powercfg /batteryreport /output "%OUT%\battery-20261224.html"
powercfg /sleepstudy /duration 7 /output "%OUT%\sleepstudy-20261224.html"
powercfg /sleepstudy /duration 7 /output "%OUT%\sleepstudy-20261224.xml" /xml
```

仅当步骤 2 启动过轨迹：

```bat
wpr -stop "%OUT%\standby.etl"
```

### 步骤 5｜回传

把 `%OUT%` 整个文件夹拷到 `/Volumes/Common/workplace/zbookpowerg7/`，回一句「跑好了」。

---

## 可选第二格：Windows 的「最好情况」

主测完成后，再重复步骤 1–4 一次，仅增加一项：**断 Wi-Fi**（或关「网络待机」），同样拔 HDMI、拔 AC、合盖 ≥30 min，报告另存 `...-nowifi.html`。用于给出 S0 侧最低瓦数；S4 休眠作为另一已知档位（`powercfg /a` 已确认可用，无 S3）。

## 我拿到报告后按什么判读

- 只取 `Type=2 且 OnAc=false` 的段（`Type=1` 是关屏不算睡眠）。
- `ΔmWh / 时长` 算瓦数，与 `batteryreport` 的估算器交叉核对；看长睡是否线性，排除短窗/BMS 伪影。
- 看 metadata 是否含 `Info.HwLowPowerStateTime`（硬件 DRIPS，单位 100 ns）与 `SwLowPowerStateTime`，据此判断是否进深 S0ix。
- 看 `BlockerGroups` 的 `ActiveTimePercent`；有 ETL 时用 WPA 的 **Platform Idle State** / **DRIPS graph** / **Device Dstate** 锚具体设备与激活器。

判读阈值与陷阱细则见 [windows-verification-checklist-2026-12-24.md](/Volumes/Common/workplace/zbookpowerg7/docs/windows-verification-checklist-2026-12-24.md)。
