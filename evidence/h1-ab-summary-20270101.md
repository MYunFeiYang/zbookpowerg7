# H1 A/B 终版汇总：`-s0ixhdaearly` 对 HDA_PGD0/PGD3 的影响（2027-01-01）

## 实验设计
- 场景完全一致：AC 供电、`Clamshell Sleep` → `Deep Idle (type 7)` → Lid Open 唤醒，每轮合盖约 2–4.5 分钟，全程未人为发起 dark wake。
- A 组（31 项 boot-args，含 `-s0ixhdaearly` + `-s0ixhdapm s0ixhdapg=0`）：boot 06:10:22，`Sleep count` 1→5（06:14–06:41）。
- B 组（30 项 boot-args，仅删 `-s0ixhdaearly`，其余 29 项与 A 组逐项一致）：boot 06:45:39，`Sleep count` 1→5（06:49–07:11）。
  - B 组开机 `HDA PCI PM`：`on (-s0ixhdapm, CGCTL mask 0x00fb09ff), PGCTL 0x0000001b, CGCTL 0x00000000`（PGCTL 保持 `0x1b`，无提前写 0）。

## 逐轮结果（halt 时 `Last SLP_S0 blockers at halt` 是否含 `HDA_PGD0/PGD3`）
| 轮 | A 组（开 `-s0ixhdaearly`） | A 组 WakeTime | B 组（关 `-s0ixhdaearly`） | B 组 WakeTime |
| --- | --- | --- | --- | --- |
| 1 | 无（正） | 5.513 s | 无（正） | 2.627 s |
| 2 | 有（反） | 5.346 s | 有（反） | 5.405 s |
| 3 | 有（反） | 5.421 s | 有（反） | 5.455 s |
| 4 | 有（反） | 2.722 s | 有（反） | 2.648 s |
| 5 | 有（反） | 2.658 s | 有（反） | 2.598 s |
| **合计** | **1 正 4 反（出现率 80%）** | — | **1 正 4 反（出现率 80%）** | — |

- 两组的逐轮正负序列**完全相同**：正、反、反、反、反。
- 10 轮全部开盖正常唤醒，`Dark Wake` 计数 0，未出现 45 s dark wake 或 GFX0 挂死；`Wake GPEs armed during halt` 始终为 `GPE 0x69, GPE 0x6e (EC)`。

## 结论（H1）
- **H1 支持（`-s0ixhdaearly` 对 HDA_PGD0/PGD3 无稳定收益）**：满足判定条件「同样场景下，移除该参数后 blocker 出现率不高于保留时」——移除前后 blocker 出现率均为 **80%（4/5）**，差值 0 个百分点，正负序列逐轮一致。结合此前 4 个自然样本（2 正 2 反），累计证据一致表明提前写 PGCTL 并不能改变 halt 时 HDA 是否进入 PG 状态。
- **配置处置**：**永久移除 `-s0ixhdaearly`**（即保持当前已生效的 30 项 boot-args，不再恢复含它的 31 项备份 `docs/backups/config-pre-h1-ab-20270101.plist`）；`-s0ixhdapm s0ixhdapg=0` 按长期配置保留。二进制中的补丁代码不触发即不执行，无需专门重启换回上游 kext。
- 逐轮原始快照：`evidence/sleep-20270101-hdaearly-on-cycle{1..5}.txt`、`evidence/sleep-20270101-hdaearly-off-cycle{1..5}.txt`；A 组单独汇总 `evidence/h1-a-group-summary-20270101.md`。
