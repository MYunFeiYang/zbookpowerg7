# 网卡与触控板：睡眠功耗侧复核（2026-12-31）

前提：Deep Idle 稳定，包级停在 PC3（PC10=0），`Last SLP_S0 blockers at halt = ("SPI/eSPI","SPA","GBE","CSE","CNVI")`。本文只回答「这两块还有没有可落地的睡眠优化」，**不改 EFI、不重启、不发起睡眠测试**。

## 1. 有线网卡 I219-LM（00:1f.6 8086:0b4e）

### 已做到位
- `LAN PCI power state` = `00:1f.6: D3 at the sleep action, D3 during the halt, Command 0x0400 (memory space enabled for MMIO), S0ix entry done, S0ix exit done`。
- `-s0ixlanpm -s0ixlans0ix -s0ixlanphyreach` 已完整执行 Linux e1000e 的 S0ix entry/exit 流程（MAC DPG、mPHY/K1-off、PHY MDIC 步进），PHY 可达、D3hot 已给，无跳过项。

### `GBE` 仍留在 halt blocker 的真正原因
- **物理链路**：`ifconfig en0` = `1000baseT <full-duplex>, status: active`，即睡眠时网线插着。
- 对应 PMC 条件：`SLP_S0_DBG2 = 0x0000028a`，`GBE_NO_LINK`(bit4)=0、`MPHY_CORE_GATED`(bit0)=0（见 `docs/s0ix-macos-solution-path-2026-12-24.md` 第 41、48、132 行）。
- `ifconfig en0 down` **不会**断开 PHY 链路（`IntelMausi IOLinkStatus=3 / IOLinkSpeed=1Gbps`）。
- 上游 labrouss/S0ixStandby #14 的实证：TGL Latitude 5420 插网线时连 Linux 都是 PC8 99% / SLP_S0 0，拔掉网线才 99.6%（~0.5 W）。

### 唯一未用旋钮及其边界
- `-s0ixlanulp`：v0.12.4 起扩展到 CNP–TGP I219。在 PHY 步骤之后查 `FWSM & 0x8000`（ME 固件有效），写 H2ME 的 `0x800|0x1000`（ULP+ENFORCE）；唤醒时先清 ULP 再恢复 PHY，若 1 s 超时则网卡停在 ULP 直到重启。
- 本机 kext 为 0.12.0 基线 + 自改选项，**不含这段代码**；且插着网线时 ULP 也解不开 GBE 电源域。
- 0.13.0 的 `-s0ixlans0ix` GbE LTR ignore 仅对 TGL/ADL/RPL（有 PMC LTR map）生效，对 CML-H 不适用；历史上 PMC 直写 `LTR_IGNORE` 也是阴性。
- **结论**：网卡侧零成本、零风险、唯一有实证收益的动作是**睡眠时拔网线（或改走 Wi-Fi）**；不值得为 `-s0ixlanulp` 换 kext 基线再重启。

## 2. 触控板（ELAN073D + VoodooI2C + `-vi2c-force-polling`）

### 睡眠时总线已经断电
- `VoodooI2CControllerDriver::setPowerState(whichState=0)` 调 `toggleBusState(kVoodooI2CStateOff)` + `stopI2CInterrupt()`，唤醒时 `initialiseBus()` + `startI2CInterrupt()`。
- `-s0ixlpssd3` 已让 `LPSS PCI power state` = `00:15.0: D3 at the sleep action, D3 during the halt; 00:15.1: D3 at the sleep action, D3 during the halt`（开机时两条为 D0，由睡眠动作切入 D3hot）。
- 实测 `DarkWakes=0`、`CC7 100%`、`core_mw=0`，说明睡眠期间没有周期性轮询唤醒。

### 轮询模式的真实代价
- `-vi2c-force-polling` 是 VoodooI2CHID 在**清醒态**的 `IOTimerEventSource` 定时轮询；睡眠期间 IOKit timer 冻结，不影响睡眠功耗路径。
- 11-03 提交说明「拉低 PC10 驻留率、抬高 DeepIdle 待机功耗」在本配置下没有机制支撑；11-12 A/B 只验证了「去掉后触控板不跟手」，没有睡眠功耗对照。
- **结论**：触控板睡眠侧无可优化空间；轮询只影响清醒时的 CPU 占用与手感，保持现状。

## 3. 顺带更正的过时文档
- `docs/bios-update-forensics-2026-10-09.md` 与 `docs/fan-ec-control-audit.md` 里 `Fan Always on while on AC Power = *Enable` 是 9-20 的历史基线；用户 2026-12-31 确认该开关**早已关闭**，两处已补注，勿再当作当前待优化项。
