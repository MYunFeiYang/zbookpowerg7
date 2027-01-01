# H4 证伪：切断雷电供电轨后 SPA 仍不门控（2027-01-01）

## 命题与证伪条件

- **H4 命题**：雷电被屏蔽后，其根端口 / 下游仍作为一套 PCIe 拓扑存在（00:1c.0 → 03:00.0 → 04:xx → 15e8 NHI / 15e9 xHCI），是 `SPA` 不门控的嫌疑源之一。
- **证伪条件**：物理上或逻辑上彻底移除该拓扑后，`SPA` 状态毫无变化。
- **结论：H4 证伪。** 用 TBTSleep 在每次睡眠时切掉雷电供电轨（`SGOV(pin=50462732, level=~0x1)`，返回 0x0），5 轮睡眠后 `SPA` 仍然在 blocker 列表里、halt 门控字与基线逐字节相同、`PC10` 仍为 0。

## 手段：TBTSleep 切轨

- 系统里早已有 `/Library/LaunchDaemons/com.thinkway.tbtsleep-arm.plist`（2026-12-10 19:16 安装）：每次开机 sleep 20 s 后 `sysctl -w debug.tbtsleep.probe=1; sysctl -w debug.tbtsleep.armed=1`，日志 `/var/log/tbtsleep-arm.log` 每次启动都有 `debug.tbtsleep.armed: 0 -> 1`。
- `debug.tbtsleep.armed` 是 **sysctl**，不是 boot-arg（先前误加进 boot-args 的 `debug.tbtsleep.armed=1` 是死参数，已移除，见提交 `c7d69c5`）。
- 本次重启（17:34:18）后 `sysctl debug.tbtsleep.armed` = 1；5 轮睡眠后 ioreg `TBTSleepDiag` 的属性证明 `setPowerState` 真的执行了：
  - `lastSleep = "OFF SGOV(pin=50462732,level=0xfffffffe)=0x0"`
  - `lastWake  = "ON SGOV(pin=50462732,level=0x1)=0x0"`
  - `lastAction = "ON SGOV(pin=50462732,level=0x1)=0x0"`
- 注意：ioreg 的 `diagnostic` 字符串里仍写 `armed=0`，那是 `probe` 在 `armed` 之前跑时留下的旧快照，不能作为判据。

## 逐轮数据（AC，合盖 → 开盖，Deep Idle `Sleep type 7`，全部 EC/LID 唤醒）

| 轮 | 检测时刻 | Sleep count | halt blockers | halt 门控字 | PC3 % | PC10 % | CLKREQ# off | PCIE_LP | PPRSR0 / PPRSR1 |
|---|---|---|---|---|---|---|---|---|---|
| 1 | 2027-01-01 17:46:56 | 1 | SPA,GBE,CSE,CNVI | "6cffb7060000701c" | 88.65 | 0.0 | True | False | 0x480093 / 0xe38fb700 |
| 2 | 2027-01-01 17:49:20 | 2 | SPA,GBE,CSE,CNVI | "6cffb7060000701c" | 90.28 | 0.0 | True | False | 0x480083 / 0xe38fb700 |
| 3 | 2027-01-01 17:51:41 | 3 | SPA,GBE,CSE,CNVI | "6cffb7060000701c" | 85.27 | 0.0 | True | False | 0x480093 / 0xe38fb700 |
| 4 | 2027-01-01 17:53:41 | 4 | SPA,GBE,CSE,CNVI | "6cffb7060000701c" | 82.48 | 0.0 | True | False | 0x480083 / 0xe38fb700 |
| 5 | 2027-01-01 17:56:06 | 5 | SPA,GBE,CSE,CNVI | "6cffb7060000701c" | 86.41 | 0.0 | True | False | 0x480093 / 0xe38fb700 |

- 5 轮 `Last wake source` 均为 `"GPE 0x24, GPE 0x6e (EC)"`。
- `00:1b.0`（NVMe 根端口）5/5 轮 `0x0000 → 0x0003 → 唤醒 0x0003 → 恢复 0x0000`，1/1 下游 D3hot。
- `00:1c.0`（雷电根端口）第 2–5 轮 6/6 下游 D3hot、D3hot 写入生效；第 1 轮 2/6 下游 D3hot、未应用（`after 0xffff`，属该补丁既有的「下游未全部 D3hot 则跳过」行为）。
- `HDA PCI PM` 5/5 轮：`PMCSR D3(0x000b)/D3(0x000b), PGCTL 0x0000001b->0x00000000, CGCTL 0x00000000->0x007b09ff`。
- 采集脚本 `evidence/h2-lid-collect-20270101.py`（`collect.py h4 5`），原始数据 `evidence/h4-tb-rail-cut-20270101.json`、日志 `evidence/h4-tb-rail-cut-20270101.log`。

## 对 S0ix 结论的意义

- `SPA` 对应的根端口 / 下游在睡眠时既已进 D3hot（`-s0ixrpd3`）、NVMe 链路 L1.2 与否无影响（Arm 1）、现在连雷电供电轨都被切断，`SPA` 仍然不门控 ⇒ `SPA` 不是雷电拓扑本身造成的。
- 与 H2 各臂一致：`SPA`/`SPE` 不门控的原因在根端口上游的 PCH/PMC 电源状态机（`XOSC_OFF`/`MAIN_PLL_OFF`/`USB2_PLL_OFF` 均为 No，`PCIE_LP_STS=No`），不在 PCIe 端点或链路侧。
- 附带说明：launchd 自 12-10 起每次启动都 armed=1，因此此前基线 / Arm 1 的睡眠很可能也已经切过 TB 轨；本轮用 `lastSleep`/`lastWake` 明确证实了这一点。
