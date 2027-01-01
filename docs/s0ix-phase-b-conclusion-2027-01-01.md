# S0ix 阶段 B 结论（2027-01-01）

## 一句话

阶段 B 的 4 条假设全部有了结论：**H1 不支持、H2 支持（原因在 PCH/PMC 侧）、H3 证伪、H4 证伪**。macOS 侧所有可动旋钮（参数 / 根端口 D3hot / L1.2 / 切雷电供电轨）都试过，`SPA` 始终不门控、包级始终 PC3、PC10 = 0。剩余唯一已知阻塞是上游 #22 确认的 **CSME D0i3 握手**，S0ixStandby 无法从外部驱动完成。

## 假设台账

| 假设 | 内容 | 判据 | 结果 | 证据 |
|---|---|---|---|---|
| H1 | `-s0ixhdaearly` 把 HDA 门控写入提前，能消除 `HDA_PGD0/PGD3` | 受控 A/B 各 5 轮 | **不支持**（开启 1 正 4 反 = 80%，移除 1 正 4 反 = 80%，逐轮正负序列完全一致） | `evidence/h1-ab-summary-20270101.md`、`evidence/h1-ab-conclusion-2027-01-01.md` |
| H2 | `SPA/SPE` 不门控来自根端口 / 链路侧（ASPM、L1.2、CLKREQ#、PMC LTR 请求、根端口 D0） | 改掉上游任一处后仍不门控 | **支持**（4 类手段全部无效 ⇒ 原因在更上游 PCH/PMC 状态机） | 本文件下节 |
| H3 | P620（PEG0 00:01.0）`_OFF` 只关电源没断链路，仍在耗电或占 ASPM | blocker / 链路 / 训练日志都无 PEG 痕迹 | **证伪**（PEG0 已在 D3hot、DLLLA=0 链路未激活、无 L1SS、无 PEG blocker、无训练日志） | `evidence/h3-p620-not-involved-20270101.md` |
| H4 | 雷电被屏蔽后根端口 / 下游拓扑仍在，是 `SPA` 不门控的嫌疑源 | 物理或逻辑移除拓扑后 `SPA` 毫无变化 | **证伪**（切掉雷电供电轨后 `SPA` 仍不门控、门控字不变） | `evidence/h4-tb-rail-cut-20270101.md` |

## H2 各臂数据（全部 AC，合盖 → 开盖，Deep Idle `Sleep type 7`，LID/EC 唤醒）

| 手段 | 轮数 | halt blockers | halt 门控字 | PC3 % | PC10 % | 备注 |
|---|---|---|---|---|---|---|
| 基线（有 `-s0ixclkpm` + `-s0ixl12`） | 5 | SPA,GBE,CSE,CNVI | `6cffb7060000701c` | 87.8–93.6 | 0 | NVMe 链路 L1.2 armed |
| Arm 1：去掉 `-s0ixclkpm`（留 `-s0ixl12`） | 5 | 同上 | 同上 | 86.1–92.9 | 0 | 0 条链路被编程 ⇒ `-s0ixl12` 也是死参数 |
| LTR_IGNORE（`debug.pmcdump.ltr_ignore`） | 3 | 同上 | 同上 | — | 0 | 无变化（`evidence/ltr-ab-summary-2027-01-01.md`） |
| `-s0ixrpd3` 根端口 D3hot（更早实验） | 多次 | 同上 | 同上 | 100（旧） | 0 | 根端口已 D3hot，仍不门控 |
| H4：TBTSleep 切雷电供电轨 | 5 | 同上 | 同上 | 82.5–90.3 | 0 | `SGOV(pin=50462732, level=~0x1)=0x0` |

- 基线 / Arm 1 全部轮次 `CLKREQS_OFF=Yes`、`PCIE_LP=No`、`XOSC_OFF=No`、`MAIN_PLL_OFF=No`、`USB2_PLL_OFF=No`。
- 基线 / Arm 1 / H4 的 `00:1b.0`（NVMe 根端口）都 `0x0000 → 0x0003 → 唤醒 0x0003 → 恢复 0x0000`；`00:1c.0` 多数轮 6/6 下游 D3hot 写入生效（偶发 2/6 未应用，属补丁既有的「下游未全部 D3hot 则跳过」）。
- H1/H2 的 10 轮 + H4 的 5 轮，`Last SLP_S0 blockers at halt` 始终含 `SPA`，`SPE` 在 `-s0ixclkpm` 移除后也不再出现（NVMe 根端口 00:1b.0 仍被 `-s0ixrpd3` 写入 D3hot）。

## 本次阶段 B 的配置变更

| 参数 | 处置 | 依据 |
|---|---|---|
| `-s0ixhdaearly` | 永久移除 | H1 A/B 无收益（80% vs 80%） |
| `-s0ixclkpm` | 永久移除 | Arm 1 与基线完全一致 |
| `-s0ixl12` | 永久移除 | 无 clkpm 时 0 条链路被编程，死参数 |
| `debug.tbtsleep.armed=1` | 从未生效，已移除 | `armed` 是 sysctl，由 `/Library/LaunchDaemons/com.thinkway.tbtsleep-arm.plist` 每次开机 `sysctl -w debug.tbtsleep.armed=1` 武装 |
| `-s0ixpmcdump` | 保留（只读诊断） | H2 期间用于读 halt PMC 页，无写入副作用 |

当前 boot-args 29 项（467 B，md5 `493acbc3b2a23e9f55107d0e070f69a7`），ESP 已同步，`README.md` 已更新。

## 还剩下什么

- **唯一已知阻塞**：上游 #22 确认的 CSME D0i3 握手——macOS 的 `AppleIntelMEIDriver` 不走 Linux 式 `mei_stop` → HBM PGI / `H_D0I3C`，S0ixStandby 无法从外部驱动完成；没有文档化的 macOS 开关。
- **可预见的结论**：macOS 侧已无参数 / kext 手段能把包级从 PC3 推到 PC10；继续调参只会在噪声里打转。
- **实用策略不变**：Deep Idle 是唯一可用睡眠路径；接电过夜合盖、拔电过夜关机；等上游或新 macOS 出现新机制。
