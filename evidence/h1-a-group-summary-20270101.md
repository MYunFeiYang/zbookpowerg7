# H1 A 组（`-s0ixhdaearly` 开启）5 轮受控合盖开盖汇总（2027-01-01 06:14–06:41）

环境：全程 AC 供电，`Clamshell Sleep` → `Deep Idle (type 7)` → Lid Open 唤醒；`Sleep count` 在单次 boot（06:10:22）内递增 1→5。boot-args 共 31 项，含 `-s0ixhdaearly`。

| 轮次 | 入睡→唤醒 | 时长 | `Last SLP_S0 blockers at halt` | 含 HDA_PGD*? | WakeTime | dark wake / GFX0 异常 |
| --- | --- | --- | --- | --- | --- | --- |
| 1 | 06:14:47→06:18:34 | 227 s | SPI/eSPI, SPA, GBE, CSE, CNVI | **无（正样本）** | 5.513 s | 0 / 无 |
| 2 | 06:20:58→06:24:31 | 213 s | SPI/eSPI, SPA, GBE, HDA_PGD0, HDA_PGD3, CSE, CNVI | 有（反） | 5.346 s | 0 / 无 |
| 3 | 06:26:35→06:30:29 | 234 s | 同第 2 轮 | 有（反） | 5.421 s | 0 / 无 |
| 4 | 06:31:56→06:36:11 | 255 s | 同第 2 轮 | 有（反） | 2.722 s | 0 / 无 |
| 5 | 06:37:36→06:41:25 | 229 s | 同第 2 轮 | 有（反） | 2.658 s | 0 / 无 |

- 出现率：`HDA_PGD0/PGD3` **4/5 = 80%**（不含 A 组此前的自然样本；若合并 README 的 4 个自然样本 2 正 2 反，累计为 3 正 6 反）。
- 5 轮 `Wake GPEs armed during halt` 均为 `GPE 0x69, GPE 0x6e (EC)`，`Last wake source` 均为 `GPE 0x24, GPE 0x6e (EC)`（开盖），无 45 s dark wake、无 GFX0 挂死。
- 逐轮原始文件：`evidence/sleep-20270101-hdaearly-on-cycle{1..5}.txt`。
