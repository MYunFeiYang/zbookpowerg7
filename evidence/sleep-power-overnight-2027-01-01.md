# 拔电合盖电池功耗实测（6.34 小时连续 Deep Idle）——2027-01-01

## 1. 测量条件与区间（无任何 AC 供电、单次连续睡眠）

- 测量脚本：`tools/sleep-power-measure.sh start`（08:19:21）与 `stop`（14:39:34）。起止两点在 `docs/backups/sleep-power-samples/points.jsonl` 中 **`on_ac` 均为 `"no"`**（确认整段走电池供电；采样器 `evidence/sleep-power-2027-01-01.jsonl` 08:19:00 记录 `ac=true`，08:19:21 起点时已拔线，14:39:24 终点前采样 `ac=false`）。
- 电池参数：`CurrentCapacity/AppleRawMaxCapacity = 5664/5664 mAh` 满充（DesignCapacity 7170 mAh，实际满充容量为标称设计容量的 **79.0%**，CycleCount 141）。`tools/sleep-power-measure.sh` 以实测 `mAh × 起止电压均值` 计瓦数，不受设计容量缩水影响；`%/h` 以实际 `MaxCapacity` 计。
- **精确睡眠/唤醒事件**（统一日志 `log show`，本次分析全程未调用 `pmset` 查睡眠历史，规避 01:01:42 的 IOReportFamily panic 路径）：
  - `08:19:50.929`：`powerd [com.apple.powerd:sleepWake] Entering Sleep state due to 'Clamshell Sleep'`
  - `14:39:11.365`：`AppleACPIPlatformPower Wake reason: LID`
  - `14:39:25.542`：`Wake from Deep Idle [CDNVA] : due to LID/Lid Open`
  - **纯 Deep Idle 睡眠时长**：08:19:50.929 → 14:39:11.365 = **22760.4 s = 6.3223 h**（脚本整个区间 08:19:21→14:39:34 为 22813 s = 6.3369 h，前后合计仅约 53 s 清醒）。
  - `S0ixStandby`：`Sleep count` 由 **0 → 1**（全程只睡了这一次），`Last sleep type = 7`，`Last wake source = "GPE 0x24, GPE 0x6e (EC)"`，**无 DarkWake、无中途唤醒、无新 panic**（最新 panic 仍为 01-01 01:01 和 12-28 17:44 两份）。
- 被动采样器 `evidence/sleep-power-sampler.py`（pid 4993）已正常 SIGTERM 退出，无残留进程。

## 2. 掉电与功率结果

脚本原始结算（`points.jsonl` 原值：`start mAh=5663, V=11.934V`、`stop mAh=4256, V=10.735V`）：

- **ΔmAh = 1407 mAh**（5663 → 4256），掉电 **24.84 %**（占满充 5664 mAh）
- **窗口时长 6.3369 h**（纯睡眠占 99.8%），**掉电率 = 3.92 %/h**
- 起止电压均值 `vavg = (11.934 + 10.735) / 2 = 11.335 V`，**平均功率 ≈ 222.0 mAh/h × 11.335 V = 2.516 W（2516 mW）**
- 修正项（量级极小）：扣除入睡前 29.9 s 与开盖后 ~14–23 s 清醒耗电（唤醒后 1 分钟清醒期电池从 4258 mAh 掉到 4231 mAh，推得清醒放电约 18 W，折合 ~6 mAh），纯睡眠段约 `1401 mAh / 6.3223 h = 221.5 mAh/h`；若考虑终点 `10.735 V` 含开盖负载压降、纯睡眠开路均压更接近 ~11.5–11.7 V，则功率区间为 **约 2.52–2.60 W**。即按保守口径 **≈2.52 W**。

## 3. 与历史同口径电池睡眠样本对比

全部取自 `docs/backups/sleep-power-samples/points.jsonl` 中 ≥0.5 h、起止 `on_ac` 均为 `no` 的配对（同一脚本公式）：

| 日期区间 | 时长 | ΔmAh | 掉电率 (%/h) | 估算功率 |
| --- | ---: | ---: | ---: | ---: |
| 2026-11-04 19:36→08:50 | 13.24 h | 4414 | 5.81 | 3.700 W |
| 2026-11-06 18:38→08:47 | 14.15 h | 4736 | 5.84 | 3.669 W |
| 2026-11-09 21:09→08:55 | 11.76 h | 3823 | 5.67 | 3.612 W |
| 2026-11-26 21:35→08:56 | 11.35 h | 3193 | 4.90 | 3.175 W |
| 2026-12-10 20:30→09:06 | 12.60 h | 2720 | 3.76 | **2.483 W** |
| 2026-12-21 21:36→08:58 | 11.37 h | 2312 | 3.55 | **2.243 W** |
| 2026-12-31 19:39→21:29 | 1.84 h | 505 | 4.84 | 3.125 W |
| **2027-01-01 08:19→14:39** | **6.34 h（纯睡 6.32 h）** | **1407** | **3.92** | **2.516 W** |

**如实结论**：

- 本次 **2.516 W（3.92 %/h）属于本机历史最好的一档**，与 12-10 的 2.483 W 相当，接近 12-21 的历史最低 2.243 W（差距约 0.27 W，部分来自电池量表不同循环间的 SOC 步进/满充容量校准差异——`MaxCapacity` 从 5736 变为 5679 再到 5664）。
- 相对 11 月上中旬基线（3.61–3.70 W、5.7–5.8 %/h）低约 **30%**，相对昨晚（12-31）的 3.125 W 低约 **19%**。但**不是历史新低**。
- **没有 PC 状态层面的突破**：halt 时 blocker 仍是那 7 项 `(SPI/eSPI, SPA, GBE, HDA_PGD0, HDA_PGD3, CSE, CNVI)`，`Last gating status at halt` 仍为 `68edb7060000701c`，SLP_S0 驻留仍为 0、PC10 仍为 0。也就是说 2.5 W 是 Deep Idle（PCH 未进 SLP_S0）在电池上的现实上限区间，而非进入更深 C/PC 状态的结果。
- **实用预期**：拔电合盖一晚（按 8 h 折算）掉电约 **31%**（约 1.7 Ah）。同机 Windows Modern Standby（DRIPS 98.47%，实测 ~0.65 W）一晚只掉约 5–6%，差距仍来自 PC10/CSME D0i3 未达成。

> **补充更正（同日详细溯源见 `evidence/ec-0809-storm-source-2027-01-01.md`）**：`S0ixEcFilter.cpp:350` 日志字符串里 `"%u ignored wakes"` 填的是 `gLoops`（MWAIT C10 循环被 EC GPE 打断后过滤回睡的次数），不是单个事件的计数；`EC filter totals` 显示本次共打断 MWAIT C10 1583 次、忽略查询 1583 个（1:1），最后由非忽略查询（`_Q0A` LID，`0x0A` 不在 `s0ixecignore` 中）退出循环完成正常开盖唤醒。源头是 HP EC 固件在电池放电模式下的周期电池状态（`_Q09`）与容量信息（`_Q08`）SCI 上报。

## 4. 新发现：电池模式下 EC 每 ~14 秒触发一次唤醒事件，被 `-s0ixecfilter` 拦下

本次 `S0ixStandby` 的 `EC filter log` 为：

```
"#1 06:39:23 UTC EC event that wakes, 1583 ignored wakes, queries: 09 08 09 08 09 08 09 08 09 08 09 08 09 08 09 08 ..."
```

- 时间 `06:39:23 UTC` = 北京时间 `14:39:23`，对应本次睡眠结尾（整个 6.32 小时睡眠记录在该环形缓冲事件 #1 中，计数为累计 ignored）。
- **在拔电（电池）状态下，EC 在整个 6.32 小时里产生了 1583 次被过滤掉的唤醒事件**，折合 **约 250 次/小时（平均每 ~14.4 秒一次）**，最近 16 次查询码全部为 `09 08` 循环。
- 对比之前 AC 供电下的记录：如 `"0 ignored wakes, queries: [0A]"`（查询码 `0A`）——**插电源适配器时 EC 查询是 `0x0A` 且没有这些唤醒风暴；拔到电池后 EC 变成高频发送 `0x09`/`0x08` 查询并伴随唤醒事件**。
- 当前 `s0ixecignore` 列表包含 `08` 和 `09`，因此这 1583 次全部被 `S0ixStandby` EC filter 忽略，没有变成 macOS DarkWake（`Sleep count` 只 +1、无 dark wake 日志、唤醒一次由 LID 触发）。**若没有 `-s0ixecfilter`，这台机器拔电合盖很可能被 EC 每十几秒唤醒一次，功耗远不止 2.5 W。**
- 后续值得单独查的问题（本次未展开）：电池下 EC `0x08`/`0x09` 查询风暴的来源（如 USB-C PD 协商、电池电量计/热控轮询或 EC 固件在 DC 模式下的周期中断），以及这 1583 次 GPE 是否在硬件层面反复打断 PCH 深睡眠尝试。

## 5. 关于 `pmset` 的安全备注

本次起止脚本 `sleep-power-measure.sh` 各执行了一次 `pmset -g batt`（08:19:21 与 14:39:34），均正常完成未触发 panic。结合 12-28 17:44:54 与 01-01 01:01:42 两次 `IOReportUserClient::_configureInterests → OSCollectionIterator::initWithCollection` 崩溃（当时均由 `pmset` 触发），说明 `pmset` 访问 IOReport 的 panic 是**低频偶发而非必现**；我们做高频循环监控仍坚持只用 `ioreg` 读，以彻底避开该路径。
