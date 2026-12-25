# 社区确认记录：CML-H 的 HDA `s0ixhdapg=0` 方向与「优化是否到位」（2026-12-25）

> 用户指示（m06446）：「在社区确认一下哈」。本轮只读 + 在 issue #22 发了一条评论；未重启、未睡眠、未改 EFI/boot-args。
> 结论：社区已确认 **Comet Lake 平台的 CPUID 在 Deep Idle 下到不了 PC10（PC6/SLP_S0 0%）**；本机「CML-H + s0ixhdapg=0」的 HDA 方向与维护者对 CML-U 的建议相反，已发帖请维护者确认（无回复前不改配置）。

## 1. 已发帖（上游 issue #22，2026-12-25 17:17 CST）

- 评论：<https://github.com/labrouss/S0ixStandby/issues/22#issuecomment-8062055502>（作者 MYunFeiYang）。
- 内容：本机配置（ZBook Power G7、i7-10750H 0xA065、CNP-H、macOS 26.7.4 25G429、S0ixStandby 0.10.23、S0ixSleep 禁用、dTPM IFX0785 无 CRB、CNVi AX201、I219-LM 0d4e gen1、仅 NVMe、无 ISH 00:12.0=06f9 thermal）；状态 CC7 100 % / PC3 98–100 % / PC10 0 % / SLP_S0 0；boot-args 清单。
- 问题：维护者 2026-12-09 在 #22 对 CML-U 用户说「remove `s0ixhdapg=0`, keep `-s0ixhdapm` … that argument turns the controller's power gating off (your PGCTL is 0)」，而 BOOT-ARGS.md 写「`s0ixhdapg=0xNN` sets PGCTL for the halt (e.g. `0` for HDA power gating, S0i3.0 tests)」。本机实测（1 次 Deep Idle ~170 s，电源键唤醒，醒后音频正常）：
  - `-s0ixhdapm`：PGCTL 0x1b→0x1b、CGCTL 0x00→0x7b09ff；halt blocker 含 HDA_PGD0/HDA_PGD3。
  - `-s0ixhdapm s0ixhdapg=0`：PGCTL 0x1b→0x00、CGCTL 0x00→0x7b09ff；halt blocker = SPA, GBE, SPE, CSE, CNVI（无 HDA_PGD*）。
  - 因 `blockerNames()` 在 gating bit=0 时列出该 IP，PGCTL=0 后 HDA_PGD0/PGD3 从列表消失 → 看起来是域真的 gate 了。请确认 CML-H 应保留 `s0ixhdapg=0` 还是相反。
- 另问：CML-H + dTPM + CNVi、无 ISH 还有什么可试；PPRSR0/1 早期 halt 快照 0x98681293 / 0xe38fbfc7 不动；`s0ixltrignore` 两次阴性。
- 截至 17:18 无新回复（API 查 since 2026-12-25T09:17Z 仅自己这一条）。

## 2. 社区已有证据（支持「CML 到不了 PC10」）

- Dell Latitude 7430 Hackintosh（iqsanfm）[docs/SLEEP.md](https://github.com/iqsanfm/Dell-Latitude-7430-Hackintosh/blob/main/docs/SLEEP.md)（Alder Lake-P 实机，靠 CPUID spoof 测不同 XCPM 表）：
  - 表：Comet Lake 5 次测试，5/5 唤醒 OK，**S0ix (SLP_S0) 0 %，Package C-state PC6 99 %，Core C6 99 % / CC7 0 %**；Ice Lake 12 次测试，S0ix **96.1–99.9 %**，PC10 96–99 %，CC7 99 %。
  - 原文：「Dengan Comet Lake, XCPM berhenti di core C6 saat Deep Idle, sehingga package hanya sampai PC6 dan S0ix 0 %」（Comet Lake 时 XCPM 在 Deep Idle 停在 core C6，package 只到 PC6，S0ix 0 %）；换 Ice Lake spoof 后 PC10 99 %。
  - 该文另注：halt 时 ISH 与 CNVi 仍在 IP 列表里，SLP_S0 仍达成但只到 S0i2.0（S0i3.0 0 %）；30 分钟睡：Ice Lake 电池掉 30 mAh ≈ 0.9 W，括号「(Comet Lake ±1.4 W)」。
  - 意义：社区第三方独立数据——**Comet Lake 这一代 CPUID 的 XCPM 表在 Deep Idle 下就是到不了 PC10，且 SLP_S0=0 %**；与 12-24 结论（CML-H 上限 PC3/SLP_S0=0）一致。该机是 ADL-P 硬件 spoof，并非真 CML-H，不能直接当 CML-H 的 PC3 证据。
- 上游 v0.11.5–v0.11.7（12-25 08:00–09:10Z）：全是唤醒/lid/GPE/文本 boot-arg 解析修复（#39），**无 CML-H SLP_S0 新解法**；本机仍是 0.10.23，未升级。
- #22 里没有其他 CML-H 报告；CML-U 的两例（小新 Pro13 2019 81XB、2020IML）靠 PTT 关闭 / `-s0ixtpmidle` 达到 89–98.7 %，本机是 dTPM + CNVi 的 CML-H，不适用。
- 中文社区（远景 pcbeta、V2EX、掘金）与通用搜索：没有 CML-H/CNP-H 在 macOS 下 SLP_S0>0 的案例；只搜到本仓库自己（MYunFeiYang/zbookpowerg7）。

## 3. 附：`-s0ixhdapm` 的代码语义（本地 0.10.23 克隆）

- `S0ixStandby.cpp:1505-1507` 注释：「PCI config space remains writable in D3hot: clear PGCTL.ADSPPGD (b2), set PGCTL.LSRMD (b4)」；`wantPg = hdaPgSet ? hdaPgValue : ((hdaPgSaved & ~(1u<<2)) | (1u<<4))`。本机 PGCTL=0x1b（bit2 已是 0）→ 默认变换后仍是 0x1b；`s0ixhdapg=0` 时直接写 0。
- `S0ixStandby.cpp:1080-1100` `blockerNames()`：`gated = (b[i/8] >> (i%8)) & 1`，`if (gated || !name || isInfrastructureIP(...)) continue;` → 列表里出现 = 该 IP 在 halt 时 gating bit 为 0（未 gate）。
- 上游 CHANGELOG 0.5.x：「New `s0ixhdapg=0xNN` … `0` lets HDA power gate, one of the two S0i3.0 requirements macOS misses on the X1 Yoga Gen 7 (#7)」；CHANGELOG 0.8.1 又写「HDA power domains still on with `s0ixhdapg=0` set: suggests trying without it (that argument turns power gating off)」→ 上游文档自相矛盾，正是本次发帖要确认的点。

## 4. 下一步

- 等维护者（labrouss）在 #22 回复；若确认 `s0ixhdapg=0` 方向对，则本机配置无需改动；若相反，则需改回并在下一次睡眠验证。
- 不再自行安排睡眠测试；整机功耗数据仍等用户自测（m06385）。
