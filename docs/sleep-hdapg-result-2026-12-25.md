# 睡眠功耗优化：HDA 门控（-s0ixhdapg=0）生效 —— 2026-12-25

> 目标：PC10 进不去的前提下尽量降功耗（用户 m05908）。
> 本轮唯一改动：S0ixStandby boot-args 增加 `s0ixhdapg=0`，并清掉 5 个诊断/无效参数。

## 改了什么

- boot-args 新增 `s0ixhdapg=0`（S0ixStandby.cpp `hdaSleep()`：Deep Idle 时把 HDA `0x44 PGCTL` 写成 0、`0x48 CGCTL` 置 `0x00fb09ff`；`hdaWake()` 恢复原值）。0x1b 里 bit0/1/3 让 HDA 在 halt 时仍算"未门控"，这是 halt blocker 列表里 `HDA_PGD0/HDA_PGD3` 的来历（FINDINGS §15）。
- 去掉诊断/无效参数：`-s0ixdbg`、`-s0ixpmcdump`、`-s0ixpcidump`、`-s0ixishpm`（本机无 ISH 00:13.0）、`-s0ixtpmidle`（本机 dTPM，无 CRB）。
- 两处 config 都改了：`/Volumes/ESP/EFI/OC/config.plist` 与仓库 `EFI/OC/config.plist`（md5 `864ef81923625aa85dd725423a94b8dd`）。备份：`EFI/oc/config.plist.bak-pre-hdapg-20261225`、`docs/backups/config-pre-hdapg-20261225.plist`。
- 生效方式：重启（`PE_parse_boot_argn` 只读一次）。重启后 `nvram -p boot-args` 已含 `s0ixhdapg=0`。

## 验证：一次真实 Deep Idle（AC）

- 16:59:58 启动 `tools/s0ixstandby/s0ix-test.sh sleep 60`（root）；17:00:28 真正入睡（"Entering Sleep state due to 'Software Sleep'"）；17:03:18 由电源键唤醒（PWRB），睡眠 170 s。
- 前两次尝试（16:41、16:47）在 sleepnow 后 5–8 秒被键盘/触控板事件点亮显示、取消睡眠——**输完密码后 20 秒内别碰键鼠/触控板**。另：`do shell script` 里用 `nohup … &` 后台化的子进程会被杀掉，必须同步跑。

`ioreg -rc S0ixStandby` 结果（睡眠后）：

| 项 | 改动前（12-24 记录） | 本次 |
|---|---|---|
| Last sleep type | — | 7（Deep Idle） |
| HDA PGCTL 进入 halt | 0x0000001b（未变） | **0x0000001b → 0x00000000** |
| HDA CGCTL | — | 0x00000000 → 0x007b09ff |
| Last SLP_S0 blockers at halt | SPA, GBE, **HDA_PGD0**, **HDA_PGD3**, SPE, CSE, CNVI | **SPA, GBE, SPE, CSE, CNVI** |
| Halt C-states | CC7 100 / PC3 100 / PC10 0 | CC7 100 / PC3 100 / PC10 0 |
| 醒后 HDA PCI PM | PGCTL 0x1b | PGCTL 0x1b（已恢复） |

- **HDA 两个 blocker 消失**，是 12-24 以来 halt blocker 列表第一次变短。
- 醒后音频正常：`system_profiler SPAudioDataType` 有内建麦克风/线路输入/内建输出（默认输出 44100），AppleHDAController CodecList 在。
- 剩余 blocker 都不是 S0ixStandby 能处理的：`GBE`（I219-LM 0d4e 是 CNP gen1，`-s0ixlanulp` 只支持 ADP+ gen2，`-s0ixlanpm/s0ixlans0ix` 已开且日志有 "S0ix entry/exit done"）、`CSE`（CSME 固件）、`CNVI`（Wi-Fi 挂 CNVi）、`SPA/SPE`（未知/不可控）。SLP_S0 仍为 0，PC10 仍为 0——**PC10 上限不变**。

## 还没量化的

- 本次只证明"门控在 halt 时真的生效"，**没有测整机功耗**。需要一次拔电过夜：`tools/sleep-power-measure.sh start`（拔电后）→ 合盖 → 次日醒后 `stop --save`。
- 基线：12-21 21:36 → 12-22 08:58（S0ixSleep 时代 + cstates=0x1ff）Δ2313 mAh / 11.37 h = **2.244 W**（`docs/backups/sleep-power-samples/points.jsonl`）。今晚的结果与之比较。
- 口径提醒：电池电量计在 S0ix 期间停走、唤醒后补偿，**短睡（<30 min）的整机数字不可信**；以 ioreg mAh + 电压为准，不要用 pmset %。

## PGCTL 位定义（Intel 400 系列 PCH 数据手册，17:37 补）

来源：Intel 400 Series Chipset Family PCH Datasheet Vol 2（doc 620855-002，<https://cdrdv2-public.intel.com/620855/620855-002.pdf>），§6.1.23 Power Gating Control (PGCTL)—Offset 44h（p.258），Default 0h：

| bit | 字段 | 含义 |
|---|---|---|
| 4 | LSRMD | LP SRAM Retention Module Disable |
| 3 | HSRMD | HP SRAM Retention Module Disable |
| 2 | — | Reserved（400 系列；Linux SOF 的 ADSPPGD=bit2 是 TGL+ 的定义） |
| 1 | CTLPGD | D3 Power Gating Disable —— 1 = 关闭 D3 下的 power gating |
| 0 | LPAPGD | Low Power Audio Power Gating Disable —— 1 = 关闭 Primary well (gated-controller) 域的 power gating |

原文："D3PGD are meant for the Intel HD Audio driver software to control whether the Intel HD Audio subsystem should be power gated or not in D3."

- AppleHDAController 在本机留下的 `0x1b` = bits 4,3,1,0：**CTLPGD=1、LPAPGD=1，两个 power gating disable 位都被置位** → gating 被禁止。
- `s0ixhdapg=0` 把 PGCTL 清成 0（手册默认值）→ disable 位清零 → gating 允许。与 12-25 实测一致（0x1b：HDA_PGD0/PGD3 在列表；0x00：消失）。
- CML-U 先例（#22）：`s0ixhdapg=0` 得 0x00（disable 位同为 0）却没 gate；去掉后得 0x10（只置 LSRMD）gate 了——差别只在 LSRMD。手册没说 LSRMD 会阻止 gating，本机 0x00（LSRMD=0）也 gate 了。两台 CML 的差别仍待维护者解释；但 0x1b 的两个 disable 位足以解释本机。

（已下载 /tmp/intel400.pdf；/tmp/intel100.pdf 是 100/C230 系列同类定义，字段一致。）
