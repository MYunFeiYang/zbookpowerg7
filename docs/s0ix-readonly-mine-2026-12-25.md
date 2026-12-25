# 只读挖掘记录：上游/分支/issue/社区是否有 CML-H (CNP-H) 的 macOS S0ix 新路径（2026-12-25）

> 依据用户 2026-12-25 的指示：**只读挖掘新路径，不重启、不睡眠、不改配置**（m05677 的选择）。
> 本轮全程只读：git ls-remote / git fetch 到 `/tmp/s0ix-audit`（裸库，工作区外）、web 搜索/抓取；未触碰 EFI、未加载/重编 kext、未执行任何 sysctl 写入。
> 结论：**没有新路径**。12-24 19:14 的收口结论不变。

---

## 1. 上游 S0ixStandby 最新状态（12-25 15:16 检查）

- `git ls-remote https://github.com/labrouss/S0ixStandby`：`HEAD = main = 37264dc`（0.11.4，unreleased；提交时间 2026-12-24 20:25Z）。无更新。
- 已读 `CHANGELOG.md` 0.10.23 → 0.11.4 全部条目，**没有一条与 Comet Lake-H / Cannon Point-H 的 SLP_S0 有关**：
  - 0.10.23：`-s0ixishpm` 支持 00:13.0 的 ISH（Cannon Point/Comet Point 的 ISH 在 00:13.0；针对 CML-U issue #22）→ 本机 00:12.0 不是 ISH、且无 ISH PCI 功能（已在 12-24 核销）。
  - 0.10.24–0.11.0：App History/Tests/Help、`-s0ixsatadevslp`（SATA boot SSD 的 DevSleep，Dynabook G83）、`-s0ixsatapm`。
  - 0.11.1–0.11.2：App Tests/Help。
  - 0.11.3：`s0ix-suggest` 新增 `s0ixltrignore` 提示（PC10 低 + PMC LTR 有 sub-ms 端口；#30 TGL SATA 机）、`-s0ixsatadevslp` 长睡复测。
  - 0.11.4：`-s0ixhaltgpe` / `-s0ixlidpoll`（**唤醒源**，Surface Laptop 3 ICL 的 lid 无 `_PRW`）；SATA D3/PME 状态改由 publish timer 发布。
- 这些全是**唤醒/新平台**功能，对「PPRSR 17 域不释放 → 无 SLP_S0」这一卡点没有作用。

## 2. 全量 fork 审计（20 个 fork，`git fetch` 后本地 `rev-list` 对比 upstream main）

方法：`git init --bare /tmp/s0ix-audit`，`fetch labrouss/S0ixStandby +refs/heads/*:refs/up/*`，再逐个 fork `fetch +refs/heads/*:refs/fork/<user>/*`，`git rev-list --count refs/up/main..<ref>` 找「上游没有的 commit」。

| fork / 分支 | 上游没有的 commit | 内容 | 对 CML-H 的意义 |
|---|---|---|---|
| aleramosdev `feat/dell7410-cometlake-s0ix` | 3 | Dell 7410（CML-U）零 boot-arg 默认值：`wifiPM/hdaPM(含 hdaPg=0)/ishPM/acNoRtc` 默认开；halt 期间 arm `PM1_EN.PWRBTN_EN`；Safe Mode/Installer 不加载 | **唯一的 CML 分支，但是 CML-U**；改的默认值本机 boot-args 已显式全开（`-s0ixwifipm -s0ixhdapm -s0ixishpm` 等），无新机制 |
| Inward-dev（brandonedley）`hda-cgctl` / `hpet-comparator-fix` / `s0i3-ish-hda-lpm` / `fix-snprintf-clamping` | 4 | PR #10 `-s0ixhdapm` CGCTL；PR #11 HPET 比较器 0xFFFFFFFF（ADL-P 的 `PWRM+0x1C6C bit19`）；PR #15 ISHPM + HDA LPM；snprintf 截断修复 | HPET 修已在上游 0.5.13+ 默认开启；`-s0ixhdapm` 已用；均为 ADL/TGL 场景 |
| keenerdavid18 `lpss-d3` / `ec-filter` / `e16-deep-idle` | 37 | PR #27 `-s0ixlpssd3`（TGL/ADL/RPL：Linux pmc_core 要求 `LPSS_PG_STS`；ThinkPad E16 Gen 3）；PR #26 EC filter；E16 的 NVMe/TCSS/lid pad 诊断分支 | `-s0ixlpssd3` 本机 boot-args 已有；其余是 E16 平台诊断 |
| ann0see `s0ixmaskgpe-diagnostic` | 32 | 与 keenerdavid18 同族的 NVMe/TCSS/EC/lid-wake 诊断与 `s0ixmaskgpe`（新平台） | 新平台唤醒/诊断，非 CML-H SLP_S0 |
| lppsuixn `ec-wake-replay` / `pr/ec-wake-replay` | 9 | 已并入上游（PR #31）的 EC query drain/replay | 已在上游 |
| agostino64 `deep-idle-input-wake*` / `acpi-power-button-wake` | 27 | DeepIdleInputWake（Deep Idle 下键盘/触控板/电源键唤醒），PR #17/18/20/21 | 唤醒源，非 SLP_S0 |
| bangmaple `hp-probook-4-g1i` | 7 | HP ProBook 4 G1i（**Arrow Lake-H**）计划：ARL 双 PMC 只读报告、TCSS D3cold、键盘灯 | 无关平台 |
| Thatisjigen `acer/current` | 3 | Alder/Raptor Lake 默认跳过 LPS0 entry/exit、电源键全唤醒 | 无关平台 |
| AbyanDimas `hp14s-*` | 3 | HP 14s 的 RTL8822CE `-s0ixrtwpm` / `-s0ixd3sleep` | 无关平台（RTL8822CE） |
| amirrhamzh `main` | 1 | PR #32 `-s0ixrtsxpm` 扩到 RTS524A/RTS525A | SD 读卡器电源门控，非 CML-H |
| pnxl `main` / `imgbot` | 2 | PR #40 **Ice Lake-LP (cpu-7e) 平台表**；ImgBot 图片优化 | ICL，不是 CML |
| YangZhou91 `fix-s4-lpm-substates` | 1 | PR #33 S4 休眠恢复清 LPM 残留计数 | 计数显示，非 SLP_S0 |
| coolchenK `feat/rtsx522a-pm` | 1 | PR #23 RTS522A（已并入上游为 `-s0ixrtsxpm`） | 已在上游 |
| 其余 7 个（blackmailswitch, khangthk, ekin678, aditdotid, macintelk, KoalafiedDev, tiwarisatyadeep） | 0 | 与上游无差异（或仅落后） | — |

**净结果**：20 个 fork 中没有一个做 CML-H / CNP-H 的 SLP_S0；唯一 Comet Lake 工作是 Dell 7410 的 CML-U 默认参数开关，没有引入任何新机制。

## 3. Issue / PR 时间线（GitHub API，按创建时间倒序前 10 条，12-25 15:17 取）

- #40（PR，open，12-25）pnxl：Add Ice Lake platform table（cpu-7e）。
- #39（PR，已合入 0.11.4）lidpoll / haltgpe。
- #38（open，12-23）RPL-HX（i7-14650HX，cpu-0xB7）无 S0ixPlatforms 表 + LPIT 计数地址疑问 → **不是 CML**。
- #37（open）MSI Modern 14 B11MOU（TGL）。
- #36（open）Surface Laptop 3（ICL）。
- #34（open）Dell Latitude 7420（TGL-LP）SLP_S0 99.5%。
- #33（PR）S4 LPM 计数；#32（PR）RTS525A；#31（PR）EC replay。
- **没有新的 Comet Lake 相关 issue/PR**；#22（CML-U 的 PTT/CRB 路线）仍是唯一 CML 线程。

## 4. 社区/网页搜索（12-25 15:16–15:17，EN + 中文）

- 搜索词：`S0ixStandby Comet Lake-H SLP_S0`、`S0ixStandby issue Cannon Point Comet Lake macOS sleep`、`ZBook Power G7 macOS S0ix SLP_S0 sleep PC3`、`Comet Lake-H 黑苹果 S0ix SLP_S0 睡眠 PC10`、`ZBook Power G7 黑苹果 睡眠 S0ix` 等。
- 结果：只返回已知的 S0ixStandby 仓库/文档、S0ixSleep、本机仓库 `MYunFeiYang/zbookpowerg7`（仍写 PC3），**没有任何新的 CML-H + macOS SLP_S0>0 案例或新项目**。
- 说明：本轮 `platform_search(github)` 与 `api.github.com/search/issues` 均因网络失败（fetch failed / ECONNRESET）；GitHub 数据改用 `git ls-remote` + `git fetch`（可用）和 issues 列表 API（web_fetch 可用）取得，覆盖等价。

## 5. 判定

- 上游 0.10.24–0.11.4、20 个 fork、最近 10 条 issue/PR、EN/ZH 社区搜索：**均未出现 CML-H/CNP-H 在 macOS 下 SLP_S0>0 的新证据，也没有针对「PPRSR 17 域（含 8 个 CSME 域）不释放」的新开关**。
- 唯一新增的 Comet Lake 代码（Dell 7410 fork）只说明 CML-U 在既有机制（PTT CRB / ISHPM 等）下工作，与本机 dTPM + CNVi AX201 的 CML-H 不同构型；其改动（默认开 `-s0ixwifipm -s0ixhdapm -s0ixishpm`）本机已全部显式启用。
- **维持 12-24 结论**：macOS 下 CML-H 的可交付上限仍是 `CC7=100% / PC3=99% / SLP_S0=0`；`S0ID=1`、EC 固件立即撤回 `SLPT`、PPRSR0/1 的 17 域请求未释放是固件级协同缺失，公开资料无已文档化的 macOS 侧解。
- 本轮未做任何重启/睡眠/配置改动（只读）。

## 6. 本轮只读数据落点

- 裸库：`/tmp/s0ix-audit`（`refs/up/main`、`refs/fork/*`、`refs/pr/*`）；可 `git log --oneline refs/up/main..refs/fork/aleramosdev/feat/dell7410-cometlake-s0ix` 复现。
- GitHub API 原始输出（forks 列表）：`/var/folders/pk/p4jj651n7731mrgxvfqs53rc0000gn/T/dsh-spill-vIoDAF/session-2abb248b9d1a/4403d54ff9b8-web_fetch.txt`；issues 列表：同目录 `35cabb2d79ee-web_fetch.txt`。
- 相关文档：`docs/s0ix-macos-solution-path-2026-12-24.md` §7.4/§8.3/§9.4/§9.7。
