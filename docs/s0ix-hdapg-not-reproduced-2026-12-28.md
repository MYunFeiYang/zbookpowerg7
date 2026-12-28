# 2026-12-28：s0ixhdapg=0 的 HDA 门控没有复现（12:12 Idle Sleep）→ 已到社区确认

## 观察

| 睡眠 | 触发 | HDA at sleep | blockers at halt | gating status at halt |
|---|---|---|---|---|
| 2026-12-25 17:00:28（170 s） | `pmset sleepnow`（Software Sleep） | PMCSR D3(0xb)/D3(0xb)，PGCTL 0x1b → **0x00**，CGCTL 0x00 → 0x7b09ff | SPA GBE SPE CSE CNVI（无 HDA） | 未记录 |
| 2026-12-28 12:12:59（1282 s） | 自动 Idle Sleep | PMCSR D3(0xb)/D3(0xb)，PGCTL 0x1b → **0x00**，CGCTL 0x00 → 0x7b09ff | SPA GBE **HDA_PGD0 HDA_PGD3** SPE CSE CNVI | `6ced97060000701c` |

- 12-28：sleep count 1、type 7（Deep Idle）、PC3 100 %、CC7 100 %、PC10 0 %、SLP_S0 residency 0 us，唤醒源 PWRBTN（GPE 0x24 + EC GPE 0x6e），12:34:21 醒来。
- 12-28 的 gating word 与加 `s0ixhdapg=0` 之前（12-24 四次睡眠）逐位相同。
- kext 自己的记录：`hdaSleep()` 的写确实发生并读回 0（`HDA PCI power state` 属性）。
- 12-25 与 12-28 的 boot-args 唯一差异：12-28 多了 `-s0ixpcidump`（诊断项，`pciSleep()` 在 sleep action 里、`hdaSleep()` 之后读 bus-0 配置，含 00:1f.3 的 PMCSR / pcieCap+0x10 / L1SS 读）。
- 触发方式也不同：Software Sleep vs 自动 Idle Sleep。
- 两者共同的顺序：`hdaSleep()` 写 PGCTL 时 PMCSR 已经是 D3(0xb)。

## 假设（待社区确认）

1. `-s0ixpcidump` 的 bus-0 配置读（sleep action 或 60 s 的 setupPciDump）影响 HDA 门控；
2. 门控决定发生在 D3 进入时，设备已在 D3hot 后才清 PGCTL 不立即生效；
3. 12-25 的结果是偶发 / 与触发路径（Software Sleep vs Idle Sleep）有关。

## 社区确认

- 在 labrouss/S0ixStandby issue #22 发评论（2026-12-28T04:46Z 左右）：
  https://github.com/labrouss/S0ixStandby/issues/22#issuecomment-8139451960
- 内容：上表数据、三个差异点、询问是否有已知条件会让 HDA 门在 PGCTL=0 时仍不开（codec D0、link 状态、`-s0ixpcidump` 嫌疑），并补充了 dGPU 已断电（SSDT-23 `_OFF` → `SGOF`，ioreg 无 10de，PEG0 link inactive）与本次 at-sleep PCIe 快照。
- 结论：**未得到社区回复前不改 boot-args、不安排睡眠测试**。保持 `s0ixhdapg=0`。

## 附：12-28 sleep 的 at-sleep PCIe 快照（-s0ixpcidump）

- 00:01.0 PEG0：D0，ASPM L0s+L1，CLKREQ off，LTR on
- 00:1b.0 → NVMe 01:00.0：D0，ASPM L1，L1SS cap 0x00b0281f ctl1 0x40582805 [PCI-PM L1.2 on，CLKREQ# armed]，ctl2 0x000000b0
- 00:1c.0 → 雷电 03:00.0：D0，ASPM L1，CLKREQ off，LTR on，无 L1SS
- D3：00:04.0、00:12.0、00:14.0、00:14.3、00:15.0、00:15.1、00:1f.3、00:1f.6
- D0：00:02.0、00:14.2、00:16.0
- 链路后的函数（01:00.0、03:00.0、04:00.0、04:01.0、04:02.0、05:00.0、07:00.0）sleep 时未读（mask 7）
