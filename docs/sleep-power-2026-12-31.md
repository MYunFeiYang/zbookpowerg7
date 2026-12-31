# 2026-12-31 拔电 Deep Idle 睡眠功耗样本

## 原始记录（用户 21:32 提供）

`tools/sleep-power-measure.sh start` 19:39:23 +0800 → `stop` 21:29:44 +0800，6621 s ≈ 1.8392 h，电池供电：
- mAh 5445/5679 (95.9%) → ΔmAh = 505.0（平均电压 11.383 V）
- 掉电率 **4.83 %/h**，**3.126 W**（274.6 mAh/h）

## 口径核对

`pmset -g log` 对齐：19:39:56 进入 Idle Sleep（Using Batt, Charge 99%），21:29:26 `Wake from Deep Idle [CDNVA] : due to LID/Lid Open Using BATT (Charge:91%)`，连续睡眠 **6690 s ≈ 111.5 min**，覆盖测量窗口 99% 以上 ⇒ 这是有效拔电 Deep Idle 睡眠整机功耗，不是清醒 idle 混合值。唤醒 2.917 s（与前几日 2.52–2.60 s 同档，无卡死、无 panic）。

本次为重启后第 2 次睡眠（`Sleep count=2`），`Last sleep type=7`；`Last SLP_S0 blockers at halt = ("SPI/eSPI","SPA","GBE","HDA_PGD0","HDA_PGD3","CSE","CNVI")`。

## 解读

- **3.126 W 是目前最低的拔电 Deep Idle 整机实测**，低于 11-23 四组过夜基线 3.61/3.67/3.68/3.70 W（约 -15%）；期间已合入 `-s0ixrpd3`、`-s0ixhdaearly`、EC 事件过滤、timer coalescing（仅清醒态）等改动。
- **仍不是 PC10**：halt 时 PCH 域（SPA/GBE/CSE/CNVI）未门控，Windows 同机 DRIPS 98.47% / 0.646 W 的 5.6 倍差距仍在；本次 `HDA_PGD0`/`HDA_PGD3` 与 `SPI/eSPI` 再次出现，说明 `-s0ixhdaearly` 对 HDA 门控时序只是改善、未彻底消除（上游维护者计划中的 opt-in 变体尚未落地）。
- **精度限制**：`docs/tooling-gotchas.md:194` 已记录本机电池量表刻度漂移可达 ±30%，3.126 W 与 3.63–3.77 W 的 15% 差异只能作趋势参考，不能作为严格电源改进量定论；要钉绝对值需墙插功率计。
- 本次 `stop` 未带 `--save`，未落盘到 `docs/backups/sleep-power-samples/`。
