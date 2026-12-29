# SPA / SPE 静态功课（2026-12-29，只读，未改配置、未发起睡眠）

维护者 2026-12-28 20:46（issue #22）说：HDA 厘清后，PC3 100% 更可能是 **SPA/SPE 根端口组**——
`00:1c.0`（Thunderbolt 根端口）CLKREQ off、无 L1 substates，以及 CSE 仍 on。
本文只做静态核对：把 SPA/SPE 这两个 PMC 门控位与 12-28 的 at-sleep 快照、上游源码、Linux PCI 核心对起来。

## 1. 组映射（上游脚本，Linux pmc_core 的同一张表）

`macos/s0ix-suggest.sh:99-103`：

| 组 | 根端口 | 本机实际 |
|---|---|---|
| SPA | 00:1c.0–3（RP01–04） | 只有 **00:1c.0**（→ 03:00.0 Thunderbolt 桥） |
| SPE | 00:1b.0–3（RP17–20） | 只有 **00:1b.0**（→ 01:00.0 NVMe 15b7:501a） |

脚本对这两组的判据原文（`s0ix-suggest.sh:283`）：
> a PCIe root-port group with a link that isn't in L1.2 or a device that isn't in D3

## 2. 12-28 18:43 那次睡眠（带 `-s0ixpcidump`）的 at-sleep 快照

**SPA — 00:1c.0（根端口）**

```
00:1c.0 8086:06b8 (root port) D0, ASPM L1, CLKREQ off, LTR on
```

- 没有 `L1SS cap` 字段 ⇒ 该根端口**没有 L1 PM Substates 能力**，链路永远进不了 L1.2。
- 下游：03:00.0（TB 桥 8086:15e7）、04:00.0 / 04:01.0 / 04:02.0（桥）、05:00.0（TB xHCI 15e9）、07:00.0（NHI 15e8）。
  清醒快照里全部 D0、都有驱动；07:00.0 自 0.12.0 起被 `-s0ixd3` 跳过（Thunderbolt 控制器）。
- 所以按「link 不在 L1.2 / device 不在 D3」的判据，SPA 亮着是"预期"的——维护者点名的就是它。

**SPE — 00:1b.0（根端口）**

```
00:1b.0 8086:06c0 (root port) D0, ASPM L1, CLKREQ off, LTR on,
         L1SS cap 0x00b0281f ctl1 0x40582805 [ASPM L1.2 on, PCI-PM L1.2 on]
         ctl2 0x000000b0 [T_POWER_ON 44 us]
```

- 端点 01:00.0 NVMe 在**睡眠动作时已是 D3hot**：`PCI-PM L1.2 last sleep = "1 link(s) set to PCI-PM L1.2 for the halt (CLKREQ# enabled on 1 by -s0ixclkpm), 0 already on, 0 skipped (endpoint not in D3hot)"`
  （`l12Apply()` 只对 PMCSR 状态=3 的端点下手，`S0ixPci.cpp:845`）。
- 12-29 09:03 醒来后的同一属性（无 `-s0ixpcidump`，配置只删了这一项）仍然是 `1 link(s) set … 0 skipped`，blockers 仍是 `(SPA, GBE, SPE, CSE, CNVI)`。

⇒ **对 SPE，上游判据的两条看似都满足了（端点 D3hot + L1.2 armed/enabled），SPE 照样亮。**
所以「L1.2 或设备 D3」不是充分条件，还缺一条。

## 3. 本次新发现：macOS 留根端口在 D0，Linux 会把根端口放进 D3hot

- Linux `pci_pm_suspend_noirq()`（v7.3.9 `drivers/pci/pci-driver.c` ~937-953）：

```c
	if (!pci_dev->state_saved) {
		pci_save_state(pci_dev);
		/* If the device is a bridge with a child in D0 below it,
		 * it needs to stay in D0, so check skip_bus_pm ... */
		if (!pci_dev->skip_bus_pm && pci_power_manageable(pci_dev))
			pci_prepare_to_sleep(pci_dev);
	}
```

  bridge 也在内：只要下游没有留在 D0 的设备（否则 `skip_bus_pm`），**根端口同样被 `pci_prepare_to_sleep` 写进 D3hot**。
  Linux 在本机 s2idle（`module_blacklist=iwlwifi`）能到 SLP_S0 89%，说明 SPA/SPE 被它清掉了。
- macOS 的 at-sleep 快照：`00:1b.0 … D0`、`00:1c.0 … D0` —— 根端口没动。
- S0ixStandby 的 `-s0ixd3` **明确跳过 bridge**（`S0ixStandby.cpp:1228`）：

```c
		if (base == 0x06 || base == 0x03 || base == 0x05)   // bridges, display, memory: never
			continue;
```

  本机 `D3 devices` 只有 `00:04.0 8086:1903`、`00:12.0 8086:06f9` 两个 driverless endpoint。上游 boot-arg 全表也没有任何「根端口/桥进 D3hot」的开关。
- 旁证（CNP400 vol2 §14.1.17 `D0I3_MAX_POW_LAT_PG_CONFIG`，I2C 的 D0i3 门控，通用模式）：
  `D3-Hot Enable (I3_ENABLE): If 1, then function will power gate when idle and the POWERSTATE bits in the function = 11 (D3).`
  ——PCH IP 的门控以**功能自身 POWERSTATE=D3** 为前提。该 datasheet 没有直接写 PCIe 组的门控条件（已检索 vol2 全文）。

**假设 H**：Cannon Point 的 PCIe 控制器组（SPA…SPF）要门控，需要**根端口功能本身进 D3hot**；
链路 L1.2、或下游设备在 D3hot，都不够。Linux 的 PCI 核心在 suspend 时顺手把根端口写进 D3hot，所以 Linux 清得掉；
macOS 的根端口一直是 D0，所以 SPA/SPE 清不掉。

## 4. 两个组各意味着什么

### SPE（00:1b.0 → NVMe）：可能是最小的一步

- 下游只有 01:00.0 NVMe，睡眠动作时已经在 D3hot。按 H，只差把 **00:1b.0 的 PMCSR 写 D3hot**（唤醒先恢复 D0）。
- 顺序与 Linux 一致（PCI 规则：下游在 D0 时桥必须 D0；这里下游已 D3hot，合法）。
- 风险/未知：IOPCIFamily 对 root port 的 D3 处理与唤醒恢复在 macOS 上没有先例；kext 要保存/恢复 PMCSR，且唤醒恢复必须早于 NVMe 驱动 resume。

### SPA（00:1c.0 → Thunderbolt 链）：大得多

- 根端口无 L1SS 能力，链路不可能 L1.2。
- 下游 03:00.0 / 04:00.0 / 04:01.0 / 04:02.0（桥）、05:00.0（TB xHCI）、07:00.0（NHI）都在 D0。
  要把 00:1c.0 写进 D3hot，按 PCI 规则得先让这一整条链都进 D3hot（或 D3cold）。
- NHI 07:00.0 的裸 D3hot 在 840 G8 上曾冻结唤醒（`-s0ixd3` 的注释，上游因此排除 Thunderbolt 控制器）；上游 0.12.0 的 `-s0ixtbtpm`/`-s0ixtcssrtd3` 也只覆盖 Ice Lake 及以后的集成 TB。
- 本机的 `TBTSleep`（SGOV 断 TB 轨）当前 `armed=0`，12-29 的睡眠没有断轨；`lastSleep` 字符串来自此前 armed 的验证，不是这次睡眠。
  即便断轨，按 H 根端口仍 D0，SPA 不会清。

## 5. 下一步（需要你点头才做）

1. **先问维护者**：有没有人在 CML/CNP 上试过把根端口写 D3hot？他要不要这个数据？
2. 若要试，先做 SPE 单点：加一个默认关的 boot-arg，在睡眠动作 `l12Apply()` 之后对 00:1b.0 写 PMCSR D3hot，唤醒动作恢复 D0；
   睡一次看 `Last SLP_S0 blockers at halt` 里 SPE 是否消失（以及 PC3 是否松动）。不成功则回滚。
3. SPA 暂不动——要先把整条 TB 链的 D3hot 想清楚（NHI 是已知雷）。

## 6. 其它已确认事实（12-29 09:03 醒后 ioreg）

- `Last SLP_S0 blockers at halt = (SPA, GBE, SPE, CSE, CNVI)`；`Last gating status at halt = 6cff97060000701c`
- `Last halt C-state percent`: PC3=100、PC10=0；`Sleep count=1`、`Last sleep type=7`
- `D3 devices`: 00:04.0、00:12.0；`HDA PCI PM`: PGCTL 0x1b→0、CGCTL 0→0x00fb09ff（HDA 这次不在 blockers 里）
- 当前 boot-args 已删 `-s0ixpcidump`（26 项，config 与 NVRAM 同步；重启后生效）

## 7. 实验实现（2026-12-29，已构建、已暂存，未重启）

按上面的假设 H 做了一个默认关的 boot-arg：`-s0ixrpd3`（`S0ixStandby` 上游 0.12.0 源码 + 本地补丁）。

- 源码：`~/automation-workspace/s0ixstandby`（`S0ixStandby/S0ixStandby.cpp` 的 `setupRootPortD3()` / `rpD3Sleep()` / `rpD3Wake()`；`S0ixStandby.hpp` 的 `RpDev` 结构）。
- 发现（`setupRootPortD3()`，定时器里执行一次，不在睡眠动作里分配）：bus 0、`8086`、class `0604`、设备号 `0x1b..0x1e` 的 PCH 根端口，且次级/下级总线上有功能；把次级总线号范围内的 `IOPCIDevice` 在清醒时收集成列表（最多 4 个根端口 × 8 个下游）。
- 睡眠（`rpD3Sleep()`，在 `l12Apply()` 之后、`pciSleep()` 之前）：只对「列表里每个下游功能的 PMCSR 状态 = D3hot」且「根端口当前在 D0」的根端口，保存 16 个 dword 的配置头，然后把 PMCSR 写为 D3hot（清 PME_Status，保留其它位）。本机只有 `00:1b.0`（SPE → `01:00.0` NVMe）满足；`00:1c.0`（SPA → Thunderbolt 链）因为下游 `03:00.0` 等还在 D0 而被跳过。
- 唤醒（`rpD3Wake()`，`ltrIgnoreWake()` 之后、`l12Restore()` 之前）：写回 D0，等 10 ms，比对可写配置（command、BAR、总线号、内存/IO 窗口、bridge control 等；跳过只读/状态位），有差异则还原；记录 `pmWake`。
- 可观测属性（ioreg）：`Root port D3hot`（启动 60 s 内：选中了哪个根端口、PMCSR、下游清单）、`Root port D3hot last sleep`（`D0(0x....) before sleep, D3(0x....) after, D0(0x....) at wake, n/m behind in D3hot[, header restored][, not applied]`）、日志 `root port 00:1b.0 D3hot for the halt: PMCSR ...`。
- 构建：`make SDK=/Users/thinkway/automation-workspace/s0ixsleep/MacKernelSDK` → `build/Release/S0ixStandby.kext`，md5 `2e0d4535714e83c73b373462da15eda0`；`nm -u` 与原版相比无新增未定义符号；`Info.plist` 版本仍 0.12.0（v0.12.0-dirty）。
- 暂存：仓库 `EFI/OC/Kexts/S0ixStandby.kext` 与 `/Volumes/ESP/EFI/OC/Kexts/S0ixStandby.kext`（原版备份 `*.bak-20261229-1145`）；两个 `config.plist` 的 boot-args 末尾追加 `-s0ixrpd3`（现 27 项，md5 `4f7308a8888812d7a08645c2b12ad2ef`，备份 `config.plist.bak-20261229-1145`）；NVRAM `boot-args` 同步追加（管理员）。
- **尚未重启、尚未睡眠**。下次重启后：ioreg 应出现 `Root port D3hot = "00:1b.0 8086:06c0: on (-s0ixrpd3), PMCSR 0x...., 1 function(s) behind: 01:00.0 PM"`；睡一次后看 `Root port D3hot last sleep` 与 `Last SLP_S0 blockers at halt` 中 SPE 是否消失、PC3 是否松动。若异常，回滚：恢复 `*.bak-20261229-1145` 的 kext 与 config、NVRAM 删 `-s0ixrpd3`。

## 8. 重启后核实（2026-12-29 12:00）

- `sysctl -n kern.bootargs` 末尾为 `-s0ixclkpm -s0ixrpd3`（27 项，生效）。
- `kmutil showloaded`：`com.labrouss.S0ixStandby (0.12.0)` 已加载（本地构建，md5 `2e0d4535714e83c73b373462da15eda0`）。
- ioreg `S0ixStandby`：`Root port D3hot = "00:1b.0 8086:06c0: on (-s0ixrpd3), PMCSR 0x0000, 1 function(s) behind: 01:00.0 PM; 00:1c.0 8086:06b8: on (-s0ixrpd3), PMCSR 0x0000, 6 function(s) behind: 03:00.0 PM 04:00.0 PM 04:01.0 PM 04:02.0 PM 05:00.0 PM 07:00.0 PM"`；`Sleep count = 0`（尚未睡眠）。
- 选中的两个根端口：`00:1b.0`（SPE → NVMe `01:00.0`）与 `00:1c.0`（SPA → 雷电链 `03:00.0`、`04:00.0`、`04:01.0`、`04:02.0`、`05:00.0`、`07:00.0`）。是否真的写 D3hot 由睡眠时的「下游全部 D3hot」判定：预计只有 `00:1b.0` 会被写，`00:1c.0` 下游 awake 在 D0 会被跳过；结果看 `Root port D3hot last sleep`。

## 9. 第一次 `-s0ixrpd3` 睡眠（2026-12-29 12:04:47 → 12:33:10，1703 s）

- pmset：12:04:47 Software Sleep（pid 219）→ 12:33:10 唤醒（Deep Idle，PWRB/User）。`Sleep count = 1`、`Last sleep type = 7`、`Last wake source = PWRBTN, GPE 0x24`。
- `Root port D3hot last sleep = "00:1b.0 8086:06c0: D0 (0x0000) before sleep, D3 (0x0003) after, D0 (0x0000) at wake, 1/1 behind in D3hot, not applied; 00:1c.0 8086:06b8: D0 (0x0000) before sleep, D3 (0xffff) after, D0 (0x0000) at wake, 2/6 behind in D3hot, not applied"`。
  - `00:1b.0`（SPE → NVMe 01:00.0）：PMCSR `0x0000 → 0x0003 → 0x0000`，D3hot 写入确实发生，唤醒后未报 `header restored`。
  - `00:1c.0`（SPA → 雷电链）：下游只有 2/6 在 D3hot，被跳过（`0xffff` 是未写过的初值占位）。
  - 字符串里的 `not applied` 是报告 bug：`rpD3Wake()` 里 `r.applied = false;` 在 publish 之前执行，标志被唤醒时清掉；不是没写。
- `Last SLP_S0 blockers at halt = (SPA, GBE, SPE, CSE, CNVI)`（与 10:15 不带 rpd3 的那次相同）；`Last gating status at halt = 6cff97060000701c`（逐位相同）；PC3 100 / CC7 100 / PC10 0。
- `PCI-PM L1.2 (sleep)`：`00:1b.0 -> 01:00.0 15b7:501a: armed with CLKREQ# (-s0ixclkpm) (ctl1 port 0x40582801, device 0x40580001, ctl2 0xb0, threshold 90000 ns); 00:1c.0 -> 03:00.0: no L1 PM Substates`；`PCI-PM L1.2 last sleep = 1 link set, 0 skipped`。
- **结论**：根端口 00:1b.0 进 D3hot 一整晚，SPE 门控位仍未置位、gating word 不变 ⇒ 假设 H（根端口留在 D0 是 SPE 不退出的原因）对 SPE 不成立，或至少不充分（还需要别的条件，例如 L1.2 在 D3hot 后仍保持 armed、或下游/上游其它约束）。

## 10. 诊断补丁（2026-12-29 12:40，已构建并暂存，待下次重启）

- `pmWakeBefore`：`rpD3Wake()` 在写回 D0 **之前**读 PMCSR —— 判断 D3hot 是否撑过了整个 halt（若为 `0x0003` 则端口整晚都在 D3hot）。
- `ctl1After`：`rpD3Sleep()` 写 D3hot 后立即读 L1SS ctl1（`l1ssCap + 8`）—— 判断进 D3hot 是否把 L1.2 使能清掉；`setupRootPortD3()` 用 `extendedFindPCICapability(kIOPCIExpressL1PMSubstatesCapability)` 记录根端口的 L1SS 偏移。
- 去掉唤醒时 `r.applied = false;`（不再误报 `not applied`）。
- 新属性格式：`00:1b.0 8086:06c0: before sleep 0x0000, after 0x0003, at wake before restore 0x...., after restore 0x...., 1/1 behind in D3hot, ctl1 after 0x........`（`ctl1 after` 为 0 表示该根端口没有 L1SS 能力）。
- 构建 md5 `7dc3760f4b9516cce6f0f1e96123b516`（`nm -u` 与上一版相同）；已替换仓库与 ESP 的 kext（上一版备份 `*.bak-20261229-1242`）。下次重启加载。

### 10.1 写后审计：`rpD3Sleep()` 之后没有别的代码碰 `00:1b.0`

- `onSleep()` 里 `rpD3Sleep()` 之后只依次调用：`pciSleep()`（仅 `pciDump && (pciDumpMask & 1)`，即 `-s0ixpcidump` 且掩码含 bit0；现已去掉该参数）、`sataSlumberSleep()`、`sataSleep()`（同样需 `-s0ixpcidump`）、`pmeSleep()`、`tbtSleep()`、`sataD3Sleep()`、HPET 清理、`dsmEntry()`、`ecArm`。
- `tbtSleep()` 只写 `tbtNhi[]`（`s0ixIsTbtNhi(did)` 的雷电 NHI）的 VSEC `kVsCap22/kVsCap19`，不写 `8086:06c0` 根端口的 PMCSR。`pmeSleep`/`sata*`/`dsmEntry` 的对象也不是 00:1b.0。
- 全树 PMCSR 写入点逐条核对：`S0ixLpss.cpp:91/103`（lpssSleep）、`S0ixStandby.cpp:1862/1888/1898/1915/1942/1950`（sol/lan 等）、`S0ixStandby.cpp:1148`（d3Enter）——这些都在 `rpD3Sleep()` **之前**；`S0ixStandby.cpp:2145/2161` 是我们的写/还原。没有其它写 00:1b.0 PMCSR 的路径。
- 因此「写进去之后被自家代码改回去」可排除。剩下要等硬件读数验证的只有两件：D3hot 是否保持到 halt（`pmWakeBefore`）与 L1.2 使能是否被 D3hot 清掉（`ctl1After`）。

## 11. 第二次 `-s0ixrpd3` 睡眠（带诊断，2026-12-29 12:51:00 → 12:57:24，384 s）——假设 H 对 SPE 被证伪

- pmset：12:51:00 Software Sleep（pid 219）→ 12:57:24 唤醒（Deep Idle，PWRB/User，WakeTime 2.534 s）。`Sleep count = 1`、`Last sleep type = 7`、`Last wake source = PWRBTN, GPE 0x24`。
- `Root port D3hot last sleep = "00:1b.0 8086:06c0: before sleep 0x0000, after 0x0003, at wake before restore 0x0003, after restore 0x0000, 1/1 behind in D3hot, ctl1 after 0x40582805; 00:1c.0 8086:06b8: before sleep 0x0000, after 0xffff, at wake before restore 0xffff, after restore 0x0000, 2/6 behind in D3hot, ctl1 after 0x00000000, not applied"`。
  - `00:1b.0`：写 D3hot 后 `0x0003`，**唤醒写回 D0 之前再读仍是 `0x0003`** ⇒ 整个 halt 期间根端口都在 D3hot；写回后 `0x0000`，无 `header restored`。
  - `00:1b.0` 的 L1SS `ctl1` 写 D3hot 后为 `0x40582805`，与睡前 `0x40582801` 相比只多出 bit 2，**bit 0（PCI-PM L1.2 Enable）仍为 1** ⇒ 进 D3hot 没有把 L1.2 使能清掉。
  - `00:1c.0`（SPA）：2/6 下游在 D3hot，未写（`0xffff` 占位，`not applied` 正确）。
- 但 `Last SLP_S0 blockers at halt = (SPA, GBE, SPE, CSE, CNVI)`、`Last gating status at halt = 6cff97060000701c` 与之前几次逐项相同；PC3 100 / PC10 0。
- gating word 的采样时机已核对：`gatingAtHalt` 在 `callPlatformFunction("IOPlatformQuiesceAction")` 里读（`S0ixStandby.cpp:2241-2245`），晚于 `IOPlatformSleepAction` 的 `onSleep()`/`rpD3Sleep()`，读到的是写 D3hot 之后的状态。
- **结论**：根端口 00:1b.0 在整个 halt 期间处于 D3hot、L1.2 使能位仍 armed，SPE 门控位依然没有置位（gating word 不变）⇒ 「根端口留在 D0 是 SPE 不退出的原因」不成立；SPE 的门控条件在这两点之外（或 SPE 的门控不只看根端口状态）。`-s0ixrpd3` 对 SPA 的 `00:1c.0` 从未生效（2/6 下游在 D3hot，被跳过）。
- 构建 md5 `7dc3760f4b9516cce6f0f1e96123b516`（UUID `268D75AB-F310-37CE-8D7A-5B2D15CD9961`）。

## 12. 缺口核查：gating word 就是 PPFEAR0/1，CSME 未进 D0i3 的硬证据（2026-12-29 13:10）

- **寄存器映射确认**：`S0ixPlatforms.cpu-a5` 的 `"Gating offset from SLP_S0 counter" = 1108 (0x454)`，counterAddr 为 `0xfe00193c`（`SLP_S0_RES` 0x193C，boot 日志），故 gating word 读自 **`0x193C + 0x454 = 0x1D90 = PPFEAR0`**，8 字节覆盖 PPFEAR0（0x1D90）+ PPFEAR1（0x1D94）。IOReport 的 64 位 IP 名表正是 Linux `intel_pmc_core` 的 `pch_ip_power_gating_status` 位序，与 datasheet 的 AGT/PPFEAR 位一一对应。
- **字节序解码**：`Last gating status at halt = 6cff97060000701c` 按小端读为 `PPFEAR0 = 0x0697ff6c`、`PPFEAR1 = 0x1c700000`：
  - PPFEAR0 未门控（bit=0）：bit4 SPA(PCIe A)、bit7 GBE、bit19 Trace Hub、bit21 SPE(PCIe E)、bit24 ME dom1、bit27 ME dom2、bit28 ME dom3、bit29 ME dom4、bit30 ME dom5、bit31 ME dom6；
  - PPFEAR1 未门控：bit0 ME dom7、bit1 ME dom8、bit2 ME dom9、bit4 ME dom11、bit5 ME dom12、bit6 ME dom13、bit7 ME dom14、bit19 CNVi_Wifi。
  - 对照 datasheet 的 CSME 门控判据 `PPFEAR0[31:24]=0xF9 且 PPFEAR1[7:0]=0xFF`：本机为 `0x06` / `0x00`，**14 个 CSME 域全部未门控**；SPA、SPE、GBE、CNVi_Wifi、Trace Hub 也未门控。其余 bit（xHCI/SATA/HDA/ADSP/SPI/serial I/O/LPC/SMB/ISH/SD/PCIe B/C/F 等）均为 1。
- **可直接读到的硬事实**（`Last gating status at halt = 6cff97060000701c`，按 IOReport 位序展开）：
  - `bit4 SPA`、`bit7 GBE`、`bit21 SPE`、`bit27 CSE`、`bit51 CNVI` = 0（未门控）——与 `Last SLP_S0 blockers at halt = (SPA, GBE, SPE, CSE, CNVI)` 逐项吻合；
  - 另有一批 `CSME_*`（bit24,28–39,46）、`SBR*`（40–45,55–56）、`PSF*`（47–50,61–63）也为 0，但在 `isInfrastructureIP()` 里被过滤（前缀 `PMC/OPI/SBR/PSF/CSME/NPK_AON/RES_`）；
  - `bit19 NPK_VNN`、`bit22 Fuse` 在 `Non-blocking IPs` 中过滤。
  - 结论：与 PPFEAR 位图完全一致——真正的功能性 blocker 是 SPA / GBE / SPE / CNVI + 14 个 CSME 域（gating word 中 `CSE` + `CSME_*` 全部为 0；`SBR*`/`PSF*` 被 `isInfrastructureIP()` 过滤，不参与 S0ix 判定）。
- **对照 CNP400 vol2 datasheet 5.3.123/5.3.124**：`PPFEAR0[31:24]=0xF9 且 PPFEAR1[7:0]=0xFF` 时 Intel ME 才算 power gated；这是 CSME 固件与 HECI/D0i3 握手的结果，不是 PCIe 根端口 D3hot 能改变的。已实现并验证的 `-s0ixrpd3`、`-s0ixd3`、`-s0ixhdapm`/`s0ixhdapg=0`、`-s0ixlanpm`/`-s0ixlans0ix`、`-s0ixl12`/`-s0ixclkpm`、`-s0ixlpssd3`、`-s0ixwifipm` 已把各自可控的外设推到 D3hot/L1.2，仍未触发 CSME 门控。
- **Intel 官方《Linux S0ix Troubleshooting》（01.org 归档）对照**：
  - `SPA`/`SPE` 未门控时，官方建议逐个禁用/排查其下的 PCIe 根端口；本机 `00:1b.0` 已实测整晚 D3hot + L1.2 armed，SPE 仍不门控，`00:1c.0` 下有已知会冻结唤醒的雷电 NHI（`07:00.0`），不能盲写 D3hot；
  - `GBE` 官方注明「On is expected when reading from OS」——`LAN PCI power state` 已证实 `00:1f.6` 在睡眠动作与 halt 全程 D3，GBE 位可能是读取伪影；
  - `CSME_GATED` 若 No，官方要求更新 CSME 固件并报 bug；`SLP_S0_DBG`/`MPHY_CORE_GATED` 只在 PC10 时可采，本机 PC3 100% 无法读取。
- **自做项结论**：静态与受控实验能做的已做完（26 项 boot-args、`-s0ixrpd3` 两次睡眠 + 诊断位、datasheet 位级核对、上游对照）。剩余 `SPA/GBE/SPE/CSE/CNVI` 中 3 个（CSE/CNVI/PC3 下的 MPHY）属于 CSME/固件侧，2 个（SPA/SPE）有已验证的硬件约束；没有低风险、可自行完成且能清零 halt blockers 的开关。不要再加 boot-arg 或改 kext。

## 13. 最后两项自做核查：MEI 客户端会话 & CSME 固件版本（2026-12-29 13:27）

- **MEI 客户端清单（只读）**：`AppleIntelMEIDriver`（00:16.0 Comet Lake HECI Controller，`IOPowerManagement CurrentPowerState=1`）下无打开的 `AppleIntelMEUserClient`（`AppleIntelMEUserClient=0`）；`AppleIntelMEClientController`（IMEI 1，iGPU 侧）同样无活跃 user client（`AppleIntelMEUserClient=0`）。⇒ macOS 侧没有滞留的 HECI/MEI 客户端会话在拦 CSME D0i3；不存在可自行关停的客户端。
- **CSME 固件版本核销（纠正旧台账误读）**：`docs/firmware-facts-ledger.md:304` 的 `ME Firmware 14.1.79.2540` 是 2026-09-20 的**旧基线**，不是当前值。2026-09-30 Windows Update 已刷入 HP T75 BIOS `01.25.00`（`firmware-revision = <00001901>` → `0x01190000`，`docs/bios-update-forensics-2026-10-09.md` §1-3），同批 `MePending.bin` 更新。离线扫描 `/Volumes/TZBOOK/Windows/System32/config/system`：UTF-16LE `14.1.80.2616` 出现 1 次、`14.1.79.2540` 0 次、`01.25.00` 8 次、`01.24.02` 0 次；HP 官方最新 SoftPaq [sp173876](https://ftp.hp.com/pub/softpaq/sp173501-174000/sp173876.html)（BIOS 01.25.00，2026-07-31，MD5 `2fde5cc33b52b7c0d1d7bf33f46ec5f0`）所含 ME 恰为 `14.1.80.2616`。⇒ **CSME 固件已是官方最新版**，Intel  troubleshooting guide 的「更新 CSME 固件」建议已满足；无需再刷 BIOS/ME。
- **自做项最终结论**：全部可自行完成且低风险的核查/改动已做完（26+1 项 boot-args、`-s0ixrpd3`、PPFEAR 逐位解码、MEI 客户端、CSME 固件版本、Intel 官方指南逐条对照）。剩余 `SPA/GBE/SPE/CSE/CNVI` 中 CSME 14 域的 D0i3 握手属闭源 ME 固件/Apple 平台插件边界，macOS 侧没有可调开关；`SPA/SPE` 已受 `00:1c.0` 雷电链与 D3hot 实验约束。后续只等上游或新固件/新 macOS 版本带来的新机制，不再盲加参数或刷固件。
