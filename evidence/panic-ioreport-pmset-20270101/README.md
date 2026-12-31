# 两次 pmset / IOReportFamily 内核 GP panic 对照（2026-12-28 与 2027-01-01）

两次 panic 原始文件均放在本目录（只读复制，未修改系统文件）：

| 时间 | 文件 | 进程 | panic 栈顶到根因段 | 当时配置背景 |
| --- | --- | --- | --- | --- |
| 2026-12-28 17:44:54 | `Kernel-2026-12-28-174454.panic` | `pid 5930: pmset` | `OSCollectionIterator::initWithCollection+0x23` → `IOReporter::configureAllReports` → `IOReportUserClient::_configureInterests`（`IOReportFamily 47.0`），trap 13 | 当时正在测 PEG0 D3hot（次日已完整回滚，未再启用） |
| 2027-01-01 01:01:42 | `Kernel-2027-01-01-010142.panic` | `pid 49573: pmset` | 同上（逐字相同的函数栈与 offset `initWithCollection+0x23` / `configureAllReports+0x7e`） | **已无任何 PEG0 D3hot**（该参数 12-28 已移除），当前 31 项 boot-args；`Last Sleep` `base_nano=0`（该次开机未进入正常睡眠）；触发后系统自动重启（`last reboot` 01:01，05:32 用户再次重启） |

结论要点：
- 01-01 的复现证明：12-28 那次 `IOReportFamily` `OSCollectionIterator` GP **不是 PEG0 D3hot 引起**（当时 PEG0 D3hot 早已不在）；栈内无 S0ixStandby 帧。
- 两起都是 `pmset` 进程调用 IOReport 通道订阅（`IOReportUserClient::_configureInterests`）时触发，因此实验采集脚本只使用已被反复验证安全的 `pmset -g` / `pmset -g custom` / `pmset -g log`，不调用 `pmset -g raw` / `rawlog` 等未验证子命令。
- 01-01 01:01 的自动重启也是 05:32:40 当前 boot 之前的上一次启动，`Sleep count=0` 因此未记录任何睡眠统计。
