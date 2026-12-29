# 移除 `-s0ixpcidump` 后的睡眠结果（2026-12-29）

## 配置

- macOS 26.7.5（25G450），S0ixStandby 0.12.0，S0ixSleep 禁用，`s0ixhdapg=0` 保留。
- boot-args 26 项（已删 `-s0ixpcidump`，其余与 12-25 相同）：
  `-igfxblr -igfxblt -igfxhdmidivs igfxonlnfbs=0 igfxrpsc=1 -amfipassbeta -lilubetaall revpatch=sbvmm rtcfx_exclude=0E-FF keepsyms=1 -vi2c-force-polling -btlfxallowanyaddr -tgldmiclilu -btleadv -s0ixdebug cstates=0x1ff -s0ixlanpm -s0ixlans0ix -s0ixlanphyreach -s0ixhdapm s0ixhdapg=0 -s0ixwifipm -s0ixd3 -s0ixlpssd3 -s0ixl12 -s0ixclkpm`
- 10:06:18 重启；重启后 `sysctl -n kern.bootargs` 26 项、无 `-s0ixpcidump`（改前运行时 27 项）。
- 仓库与 ESP 的 `config.plist` md5 `831f89545712d81be4143df3e090fd26`；NVRAM 同步。

## 本次睡眠

- `pmset -g log`：2026-12-29 10:15:12 进入 `Software Sleep` → 10:24:07 唤醒，535 s，`Wake from Deep Idle [CDNVA] due to PWRB/User`。
- `ioreg -c S0ixStandby`：`Sleep count = 1`、`Last sleep type = 7`、`Last wake source = PWRBTN, GPE 0x24`。
- `Last SLP_S0 blockers at halt` = **SPA, GBE, SPE, CSE, CNVI**（无 HDA_PGD0 / HDA_PGD3）。
- `Last gating status at halt` = **`6cff97060000701c`**。
- `Last halt C-state percent`：CC7 100 / PC3 100 / PC10 0；`Last C-state percent`：PC3 99。SLP_S0 仍为 0。

## 与 12-28 对比

| 睡眠 | 触发 | `-s0ixpcidump` | blockers at halt | gating status at halt |
|---|---|---|---|---|
| 2026-12-25 17:00:28，170 s | Software Sleep | 无 | SPA GBE SPE CSE CNVI | （未记录） |
| 2026-12-28 12:12:59，1282 s | Idle Sleep | 有 | SPA GBE **HDA_PGD0 HDA_PGD3** SPE CSE CNVI | `6ced97060000701c` |
| 2026-12-29 10:15:12，535 s | Software Sleep | 无 | SPA GBE SPE CSE CNVI | `6cff97060000701c` |

gating word 按字节小端解位（bit i ↔ `IP names[i]`）：

- 12-28 → 12-29 的 XOR = `0x1200`，即 **bit 9（HDA_PGD0）与 bit 12（HDA_PGD3）从 0 变 1**，其余 62 位完全一致。
- 也就是说，去掉 `-s0ixpcidump` 后 HDA 的两个域在 halt 时确实进入了 gating，与 12-25 那次一致。

## 结论

- 一个干净样本（Software Sleep，535 s）支持维护者 labrouss 的假设：睡眠动作里对 00:1f.3 的配置空间读取会让 HDA 的门控关不上；去掉该只读诊断参数后门控恢复。
- 仍需后续 1–2 次（至少一次自动 Idle Sleep）确认不复现。
- 包级不变：halt 时 CC7 100 / PC3 100 / PC10 0，SLP_S0 0。剩余 blocker：SPA、GBE、SPE、CSE、CNVI。
- 下一步（按维护者建议）：SPA/SPE 根端口组 —— `00:1c.0`（RP01，雷电根端口）CLKREQ off、根端口无 L1SS 能力，下游 03:00.0 15e7 雷电链在睡眠快照中仍为 D0；以及 CSE 仍 on。
  （`docs/s0ix-pcidump-awake-2026-12-28.md`：SPA ↔ RP01 00:1c.0 → 雷电；SPE ↔ RP17 00:1b.0 → NVMe。）

## 上游

- 已回复 issue #22：<https://github.com/labrouss/S0ixStandby/issues/22#issuecomment-8171915750>（2026-12-29 10:36:47 北京时间）。
- 2026-12-29 13:37 以 append-only 形式补充在同一条评论末尾（含 4 项新硬证据：PPFEAR0/1 逐位解码、`-s0ixrpd3` 证伪根端口假设、MEI 客户端为空、CSME 固件 14.1.80.2616 已最新），**未新增评论**；issue 仍为 open、29 条评论。

## 13:52 自动 Idle Sleep 补样（2026-12-29 14:02 唤醒，判定了维护者的二选一）

- `13:52:50 → 14:02:34`（584 s），触发 `Idle Sleep`、Deep Idle、PWRB/Lid Open 唤醒，无 panic；这是去掉 `-s0ixpcidump` 后的首次自动 Idle Sleep。
- `Last SLP_S0 blockers at halt = (SPA, GBE, HDA_PGD0, HDA_PGD3, SPE, CSE, CNVI)`，`Last gating status at halt = 6ced97060000701c`（较 `12:51` 的 `6cff97060000701c` 恰清掉 PPFEAR0 bit9/bit12 = `HDA_PGD0`/`HDA_PGD3`）。
- **结论**：无 `-s0ixpcidump` 时 HDA_PGD0/PGD3 仍会间歇回来 ⇒ 维护者 12-28 评论里的「配置空间读取干扰」不是唯一原因，属于他给出的第二种可能「门控时序依赖」（PGCTL 写入时机），可回 issue #22 告知以决定是否把 PGCTL 写提前到 D3 之前。
- 另：本次 `-s0ixrpd3` 首次在 `00:1c.0`（RP01 雷电根端口）生效：`before 0x0000 → after 0x0003 → at wake 0x0003 → after restore 0x0000`，`6/6 behind in D3hot`、`header restored`；SPA 依然未门控、包级仍 PC3 100 / PC10 0，进一步证伪「根端口留 D0 阻断 SPA/SPE」。
- 已以 append-only 的 "Update 2" 追加到 issue #22 原评论 [8171915750](https://github.com/labrouss/S0ixStandby/issues/22#issuecomment-8171915750)（2026-12-29 14:07，无新评论；`PATCHED len: 3828`）。
