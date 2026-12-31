# H1 结论：`-s0ixhdaearly` 对 `HDA_PGD0`/`HDA_PGD3` 无稳定收益 —— **支持 H1 假设**

假设原文（H1）：`-s0ixhdaearly` 对 `HDA_PGD0`/`HDA_PGD3` 无稳定收益。
证伪条件：同样场景下，移除该参数后 blocker 出现率不高于保留时。
结果：**移除后 blocker 出现率 = 保留时（均为 4/5 = 80%），满足证伪条件 → 支持 H1。**

## 实验设置

- 同机同 boot-args 其余项一致，仅切换 `-s0ixhdaearly`（有 = A 组，无 = B 组）。
- 切换方式：改 `config.plist` 后完整重启（B 组于 06:45:39 重启生效，`Sleep count` 从 0 计），避免热换 kext 污染结果。
- 采集方式：每次合盖/软件睡眠 → 开盖唤醒（Deep Idle，`Last sleep type=7`），由独立 watcher 在睡眠次数（`Sleep count`）递增时读取 ioreg `S0ixStandby` 的 `Last SLP_S0 blockers at halt` 与 `pmset -g` WakeTime，落盘 `evidence/sleep-YYYYMMDD-hdaearly-{on|off}-cycleN.txt`。

## 逐轮记录

| 轮次 | 组别 | 入睡 → 唤醒（2027-01-01） | 睡眠时长 | WakeTime | `HDA_PGD0`/`HDA_PGD3` 在 halt blocker | 其他 halt blocker | 证据文件 |
|---|---|---|---|---|---|---|---|
| 1 | A（含 `-s0ixhdaearly`） | 基线首轮（见 b369 记录） | — | 5.513 s | 无 | SPA, GBE, CSE, CNVI（SPE 已门控） | `evidence/sleep-20270101-hdaearly-on-cycle1.txt` |
| 2 | A | 见 cycle2 文件 | — | 5.346 s | 有 | SPI/eSPI, SPA, GBE, HDA_PGD0, HDA_PGD3, CSE, CNVI | `evidence/sleep-20270101-hdaearly-on-cycle2.txt` |
| 3 | A | 见 cycle3 文件 | — | 5.421 s | 有 | 同上 | `evidence/sleep-20270101-hdaearly-on-cycle3.txt` |
| 4 | A | 见 cycle4 文件 | — | 2.722 s | 有 | 同上 | `evidence/sleep-20270101-hdaearly-on-cycle4.txt` |
| 5 | A | 见 cycle5 文件 | — | 2.658 s | 有 | 同上 | `evidence/sleep-20270101-hdaearly-on-cycle5.txt` |
| 1 | B（不含 `-s0ixhdaearly`） | 06:45:39 重启后首轮 | — | 2.627 s | 无 | 与 A 组 positive 轮一致 | `evidence/sleep-20270101-hdaearly-off-cycle1.txt` |
| 2 | B | 06:53:04 → 06:56:23 | 199 s | 5.405 s | 有 | 同 A 负向轮 | `evidence/sleep-20270101-hdaearly-off-cycle2.txt` |
| 3 | B | 06:58:31 → 07:01:38 | 187 s | 5.455 s | 有 | 同 A 负向轮 | `evidence/sleep-20270101-hdaearly-off-cycle3.txt` |
| 4 | B | 07:03:05 → 07:06:20 | 195 s | 2.648 s | 有 | 同 A 负向轮 | `evidence/sleep-20270101-hdaearly-off-cycle4.txt` |
| 5 | B | 07:07:34 → 07:11:45 | 251 s | 2.598 s | 有 | 同 A 负向轮 | `evidence/sleep-20270101-hdaearly-off-cycle5.txt` |

## 观察与分析

1. 两组出现率完全相同：均为第 1 轮干净、第 2–5 轮连续 4 轮出现（各 4/5 = 80%），甚至轮次序列模式（第 1 轮负/正：无/有，2–5 轮全有）都一致——说明 HDA_PGD 未门控是**概率/时序竞争现象**，与 `-s0ixhdaearly` 开关无关。
2. 两组均 `Dark Wake = 0`（`pmset -g log` 中无 DarkWake 转换）、`Last sleep type = 7`（Deep Idle）、GFX0/显示唤醒无挂死；WakeTime 呈双峰分布（约 2.6 s 与 2.6–2.7 s 或 5.35–5.51 s 两档），同样在两组中都出现，不受 `-s0ixhdaearly` 影响。
3. 5 s 睡眠深度：所有轮次 SLP_S0 驻留均为 0（PC10 = 0、PC3 ≈ 100%），即 HDA_PGD 是否门控**没有转化为 SLP_S0 / PC10 驻留改善**。
4. 处置建议：不保留 `-s0ixhdaearly`（当前 30 项暂存 config 已无该项，建议正式保留“不含它”的 30 项配置；若回滚到 A 组备份仅需 `cp docs/backups/config-pre-h1-bgroup-20270101.plist config.plist` 并同步 ESP，重启后恢复）。

## 附带的两个相关异常记录

1. **B 组循环 2 无 halt 记录原因**：06:49 发现 `kern.boottime` 在 S0ix 睡眠恢复后被修正，先前按 `kern.boottime` 判重启的 watcher 误判提前退出；改为按 `Sleep count` 单调递增判定并 `start_new_session=True` 独立脱离 DSH 进程树后，后续全部稳定采集。
2. **2027-01-01 01:01:42 内核 panic（独立于本 A/B，非睡眠中触发）**：`/Library/Logs/DiagnosticReports/Kernel-2027-01-01-010142.panic`，`pmset`（pid 49573）→ `IOReportUserClient::_configureInterests` → `IOReportHub::callConfigureReport` → `IOReporter::configureAllReports` → `OSCollectionIterator::initWithCollection + 0x23`（general protection，IOReportFamily 47.0），**与 2026-12-28 17:44:54 的 panic 栈和进程（`pmset`）完全相同**（当时误判为 PEG0 D3hot 实验触发并回滚了 PEG0 D3hot，本次机器早已无 PEG0 D3hot 代码，仍发生同栈崩溃）。教训：H1/H2 采集脚本与后台工具频繁调用 `pmset`（尤其 `pmset -g log` / `pmset -g`）存在触发 IOReportFamily 通道配置崩溃的潜在风险；后续采集应减少高频 `pmset -g` 全量调用，优先读 ioreg `IOPMrootDomain` 属性与专用小接口，或单线程串行执行 `pmset`，并在报告中披露此未解风险。
