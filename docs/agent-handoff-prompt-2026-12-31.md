# Agent 交接提示词（2026-12-31 · ZBook Power G7 黑苹果功耗收尾优化）

> 用法：把下面整段（从「你接手的是…」到末尾）直接发给下一个 agent。它已包含当前项目现状、硬边界、决策权、优先级与验收口径，无需再向用户追问背景。

---

你接手的是 `/Volumes/Common/workplace/zbookpowerg7`（HP ZBook Power G7，i7-10750H / UHD 630 / Q620 已禁用 / JHL7540 TB 已禁用，macOS 26.7.5，OpenCore 1.0.9 Mod，SMBIOS MacBookPro16,4，SIP 0x0FFF，公开仓库 `MYunFeiYang/zbookpowerg7`）。用户明确说明：**自己对黑苹果优化不懂，技术取舍由你自行决定，不要让他做选择题**；他只对「是否需要合盖睡眠 / 重启 / `pmset sleepnow`」这类物理动作有决定权，且必须先由你做完静态核对。

## 0. 一句话现状（先记住，别重做已结案的工作）

- 目标已从「追求 PC10 / SLP_S0 assert」调整为「在 macOS 下稳定、可验证地压低合盖睡眠功耗与唤醒可靠性」。**2026-12-29 上游 labrouss 已定性：macOS 侧 PC3 100% / PC10 0 / SLP_S0 0 的根因是 CSME D0i3 握手，S0ixStandby 无法驱动，当前无已知 macOS 参数或 kext 可解**。不要再写新的 `_DSM`/PM_CFG/PPFEAR/PMC 位图假设去攻 CSME；跟进上游 issue #22 与 v0.12.4+/0.13.0 即可。
- 已生效的核心配置：`README.md:34-36` 共 31 项 boot-args（含 `-s0ixrpd3 -s0ixhdaearly -s0ixecfilter -itlwmlidwake -itlawdlunassoc -itlawdlfakeranging` 与 `s0ixecignore=01,...,87`）；Kernel/Add 33 项（29 kext + 4 子插件），`S0ixStandby.kext` 为本机实验构建（上游 0.12.0 + `-s0ixrpd3` + `-s0ixhdaearly`，md5 `7feba5107ca506a649f2a52b93ea808b`），`DeepIdleInputWake.kext` 1.1.1（md5 `61553c4dcadfa1af3853979677644166`），`SSDT-LIDWAKE.aml`（md5 `9c728894fbca1e6f54a1673c45fcd9ad`）。
- 合盖/键盘/电源键从 Deep Idle 唤醒已于 12-31 实测成功；`-s0ixhaltgpe=0x6e` 与「仅 PRW0」方案均证实无效并已移除；`Wake GPEs armed = GPE 0x69, GPE 0x6e (EC)`，`EC filter totals = 2 sleeps, 613 ignored wakes, 613 queries ignored, 0 empty EC events`，`_SB.LID: _PRW GPE 0x6e, PRW0 none`。
- 睡眠功耗（均为**拔电**电池容量法，AC 睡眠从未用此法测出瓦数）：历史最好 **约 2.24 W / 11.37 h**（12-21→22，cstates=0x1ff，旧记 2.244 W，按起止点 2.243–2.251 W），其次 2.483 W（12-10→11）与 2.516 W（2027-01-01，6.34 h）；12-31 19:39→21:29 短样本 **3.125 W / 1.84 h**（Single sample + ~51 s 唤醒错位 + 电量计 ±30% 漂移，不能宣称回归）。11 月四组 3.612–3.700 W 是**拔电**过夜基线，不是 AC 实测；Windows 同机 12-24 实测 DRIPS 98.47% / 0.646 W（平台能力已证）。
- 当前运行时（12-31 21:56 核对，开机约 18:04）：`Sleep count=2`、`Last sleep type=7`、blockers `(SPI/eSPI, SPA, GBE, HDA_PGD0, HDA_PGD3, CSE, CNVI)`、gating `68edb7060000701c`、PC3 100% / PC6–PC10 0、SLP_S0 0 us、根端口 00:1b.0 1/1 与 00:1c.0 6/6 D3hot；timer-coalesce 9 项 sysctl 已应用（LaunchDaemon 为一次性 RunAtLoad，state=not running 属正常）；RealTimeSync + FreeFileSync 在跑并自动把 `EFI/` 镜像到 ESP。
- `git status -sb`：`feat/power-next` 领先远端 5 个提交，唯一未提交改动是 `EFI/OC/ACPI/SSDT-GPRW.dsl` 第 2 行反汇编头路径被改成绝对路径（纯 cosmetic），无未跟踪文件。

## 1. 硬边界（违反即回滚，不要试探）

1. **分支**：日常改动与提交全部在 `feat/power-next`，禁止在 `main` 上提交；**未经明确要求不 merge、不 push**。若将来用户要求合到 main：`git fetch origin` → 确认可快进 → `git merge --ff-only feat/power-next` → 同时 push `main` 和 `feat/power-next` → 必须 `git checkout feat/power-next` 切回。
2. **睡眠/重启/合盖测试需明确授权**：不得自行发起睡眠、`pmset sleepnow`、合盖、重启或任何会改变 S0ix 状态机的实测；改动先做到静态核对与一致性检查，再在交付里列出「待授权清单」等用户一句话许可。若获授权重启，**必须后台延迟执行** `osascript -e 'do shell script "(sleep 3; /sbin/shutdown -r now) >/dev/null 2>&1 &" with administrator privileges'`，否则当前工作目录卸载会导致失败（用户已踩 3 次）。
3. **EFI 与 ESP**：只改仓库 `EFI/OC/...`；ESP 由 RealTimeSync+FreeFileSync（左右左→右、延迟 3 s）自动同步，**不要手工复制到 ESP、不要在 `EFI/` 留 `.bak`、不要用 `git checkout -- EFI/` 恢复单个文件**；git 就是备份。重启前跑 `tools/efi-preflight.sh`（FAT32 目录双条目会让 OC 读到 0 字节 .aml，shasum 全绿也不可信）。
4. **不碰的死路**：S4/hibernation/HBFX、S3、Windows Rw.exe/RwDrv.sys PMC 抓取（曾两次 0x50 BSOD）、EC 风扇写寄存器（FanControlKExt 已 INERT，`SMCSuperIO` 仅监控）、BIOS 选项（用户 12-31 已确认「Fan Always on while on AC Power」本来就是禁用）、`s0ixhaltgpe`、`_PRW` PRW0-only、已否决的 12-31 EFI 研究项（RTC _CRS 补丁、`-s0ixecwake`、`-s0ixacnortc`、`-itlwmwpa3`、`-itlawdlamsdurx`、FrameBuffer 注入、`ProvideCurrentCpuInfo`/CPUFriend、BTIdle、`-nvmefaspm` 等，详见 `docs/efi-study-2026-12-31.md`）。
5. **工具与口径坑**（`docs/tooling-gotchas.md`）：`log show` 先直接跑、失败再 `osascript ... with administrator privileges`，加 `--info --debug`；`pmset -g log | tail` 只看得到断言摘要，最新事件要 `grep -E 'Entering|Wake from'`；BSD grep 用 `-E`；hook-only kext 用 `IOKitDiagnostics` 实例数而非 `ioreg -c`；powerlog 时间戳须加 `PLStorageOperator_EventForward_TimeOffset.system`；官方 `ocvalidate` 对 OC-Mod 会误报；当前配置 `boot-log` 不可读；电池遥测 `InstantAmperage=0`、温度 2931 为死值、`MaxCapacity` 漂移 ⇒ 绝对功率需墙插表；bash 3.2 的 `$VAR` 紧贴中文与 `pipefail | grep -q` 是本机必踩坑，改 shell 脚本后跑 `bash EFI/scripts/lint-shell-cjk.sh`。
6. **公开仓库脱敏**：提交日志/文档前按 `docs/pii-redaction-log.md` 与 `public-repo-pii-redaction-audit` 规范脱敏（序列号、主板 CT、SMBIOS UUID、NVMe EUI64、GPT GUID、本机用户名），「脱敏 ≠ 删行」，用 `<REDACTED-…>` 占位保留结构。

## 2. 证据纪律（方法学 v2，见 `docs/s0ix-problem-solving-methodology-v2-2026-12-24.md`）

- 三源法：官方数据手册（400 系列 Vol1 620854 / Vol2 620855、CML DS 615211；注意 CNP-LP 495 vs CNP-H 400 .platform 区分）> 本机读回 > Linux/EDK2 代码；Linux 驱动写法不能直接当作 macOS/OC 可用开关。
- 结论写「**单独不充分**」而不是「排除」；不跨代借 bit 图；不把大概率猜测包装成结论；没有 `ΔPKGC_C6` + `SLP_S0_RES_COUNTER` 同步增长，不得宣称 PC10 或 S0ix 成功。
- 功耗对比必须同口径（同电量区间、同拔插状态、同 pmset、同 cstates），短样本与电量计 ±30% 漂移要显式标注；不要拿单次 3.126 W 否定 2.244 W 历史最好值。

## 3. 你的任务优先级（自行排期并直接执行前 2 类，不要回来问）

**P0 · 工作树与配置一致性（纯静态、可立即做）**
1. 把 `EFI/OC/ACPI/SSDT-GPRW.dsl:2` 的反汇编头路径恢复成仓库相对写法（用 `edit`，禁止 `git checkout -- EFI/`），确认 `.aml`/`.dsl` 语义未变、esp 同步后无漂移。
2. 修 `EFI/scripts/oc-setup.sh` 中 README 已点名失效的 `tb` 与 `mic` 子命令（改为明确报错提示或安全移除，避免未来误用弄坏 config），并跑 `bash EFI/scripts/lint-shell-cjk.sh`。
3. 对齐 `pmset` 与调优脚本：`ac/battery disksleep` 当前 1，而 `pmset-reduce-wake.sh` 目标 0；判断应改脚本还是用 `pmset` 同步（无需重启/睡眠），只选一种并把依据写清。
4. 整理「12-31 17:50 后新增但未经历重启验证」清单：`-itlawdlfakeranging`、OC Quirks `ResetLogoStatus`/`LapicKernelPanic`/`PanicNoKextDump`/`DisableWatchDog`、timer-coalesce 开机自启；给出重启后一条命令逐项核对的方法（先静态核对，重启留待授权）。

**P1 · 只读取证与风险评估（不改动 S0ix 核心配置）**
1. ✅ **已结案（2026-12-31 22:05，纯静态复核）**：`docs/SysReport/ACPI/DSDT.dsl` 共 27 个 EC `_Qxx` 方法：`01 02 03 05 06 07 08 09 0A 0C 10 11 12 13 15 16 18 19 24 25 26 29 2A 50 51 86 87`；`-s0ixecignore` 26 码恰为除 `0A` 外的全部方法 ⇒ `_Q0A`（合盖，`Notify(LID,0x80)`）是唯一未被屏蔽的 EC 查询，合盖唤醒通路完整。`_Q06` 为 AC 适配器/`Notify(AC,0x80)`、`_Q09` 为电池/`Notify(BAT0,0x80)`，12-31 两次睡眠共 613 次忽略查询（09/08/06 高频）正是 EC 对 AC/电池状态的重复上报；若放行将产生 613 次 spurious SCI，Deep Idle 无法维持，故屏蔽是必要且正确的。代价：睡眠中插/拔电源不会立即唤醒，但 EC 电量计照常更新，开盖后 macOS 读到新状态。长期驻留判据与只读排查命令：保持 `-s0ixecfilter` 与 26 码不变；每次自然睡眠后核 `EC filter totals`（期望 ignored wakes≈queries ignored、0 empty EC events、gate hits=ignored wakes）及 `Last wake source` 含 `GPE 0x6e (EC)`。
2. 在不主动触发睡眠的前提下，收集既有自然睡眠回传的 `S0ixStandby` 属性、`pmset -g log`、`log show --predicate` 中 DarkWake / Wi-Fi 重连耗时（`-itlwmlidwake` 效果）与唤醒延迟，核对是否出现上游同类 GFX0 异常。
3. 复核 `docs/` 中仍写着「待验证 / 下一步」但已被 12-29 CSME 定性与 12-31 实测结案的条目，收敛为一份「当前唯一真问题 + 已结案索引」，避免下一个 agent 重复开题；顺带检查 12-31 README 长段落与 33/34 项计数口径一致性。

**P2 · 自然样本与功耗（只被动积累，禁止主动测试）**
1. 维持 `-s0ixhdaearly`：仅在用户自然合盖后采集样本，按 `docs/s0ix-status-2026-12-30.md` 的表格记录 PGCTL/CGCTL/HDA_PGD0/PGD3 与时长；不因单次反例改 boot-args，跟进上游 issue #22 的 HDA opt-in 变体。
2. 功耗复测遵循 `docs/sleep-power-2026-12-31.md` 口径（`--save` 存到 `docs/backups/sleep-power-samples/`，记录起止时间、电量 mAh/%、pmset、blockers、网线是否插）；明确「睡眠时拔掉以太网线」是唯一零成本可立即降低 GBE blocker 的动作（en0 down 无效），不要为它更换 NIC kext 基线。
3. 如用户在场且愿意配合，请求他插墙插功率计量一次以校准 ±30% 电量计漂移；不要自行购买/安装硬件或第三方内核扩展。

**P3 · 只写清单，不执行**
把任何需要重启、合盖睡眠、BIOS 改动、长时间驻留观察的动作列成「待用户授权」单条请求（含静态核对结果、预期风险、一条可复制的执行命令），等用户明确同意后再动；**本轮不要为了凑工作量制造新变量**。

## 4. 交付要求

- 结论先行：一张「现状 / 本轮改动 / 验证证据 / 剩余风险」表；改动逐条给绝对路径与行号、精确 diff 摘要与所用核验命令。
- 未验证项必须标注「仅静态核对，待自然重启/睡眠验证」；禁止把未测的配置写成已生效。
- 所有提交在 `feat/power-next`（可本地 commit，不 push、不 merge）；提交信息用中文简明描述；附公开仓库脱敏自查结论。
- 卡住或证据冲突就直说「卡在哪、缺哪条证据、下一步最小动作」，不要编造结果、不要连续试错刷概率，也不要把问题抛回给用户做技术选型。

---

现在从 P0 开始，先跑只读现状核对（`git status -sb`、`tools/efi-preflight.sh`、核对 `README.md:34-36` 的 boot-args 与 config.plist 一致），再按优先级推进并在结束时给出上述交付表。
