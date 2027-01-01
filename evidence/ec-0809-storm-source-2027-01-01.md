# 电池下 `_Q08` / `_Q09` EC 唤醒事件源头排查（只读）——2027-01-01

本轮为纯只读排查：没有改任何 boot-args、`config.plist`、sysctl 或寄存器，没有发起睡眠或唤醒。

## 1. 先把 `EC filter log` 的字符串含义读准（修正上一轮表述中的标签歧义）

原始属性（本轮唤醒后读取）：

- `"EC filter totals" = "1 sleeps, 1583 ignored wakes, 1583 queries ignored, 0 empty EC events; SCI vector 0x49, gate hits 1583"`
- `"EC replay result" = "#1: 3 methods, 0 failed"`
- `"EC filter log" = ("#1 06:39:23 UTC EC event that wakes, 1583 ignored wakes, queries: 09 08 09 08 ... (前 32 个)")`

对照上游源码 `~/automation-workspace/s0ixstandby/S0ixStandby/S0ixEcFilter.cpp`：

1. **字符串里的 `"%s, %u ignored wakes"`（第 348–350 行）填的是 `kExit[gExit]` 和 `gLoops`**：
   - `"EC event that wakes"` = `kExit[4]`，是 `ecFilterLoop()` **最终退出循环的原因码 `gExit=4`**（退出时遇到一个不在忽略列表里的查询码，`wake = true`）。
   - 数字 `1583` 是 `gLoops`，即**在本次睡眠期间被过滤循环接住、处理后重新回睡的 MWAIT C10 循环次数**。上游把 `%u ignored wakes` 这个标签直接套在 `gLoops` 上，读起来容易误解；`EC filter totals` 里的真实查询忽略总数是独立变量 `gQIgnored = 1583`。
2. **本次睡眠里实际发生了什么**：
   - 在 08:19:50 → 14:39:11 的睡眠中，硬件从 `MONITOR/MWAIT C10`（`S0ixEcFilter.cpp:309–312`）**被打断退出了 1583 次**（每次恰好由 EC GPE `0x6e` 触发、每次排空得到 1 个查询码：`1583 queries ignored`、`0 empty EC events`、`gate hits 1583`——1583 次中断全部经临时 EOI-only IDT 门干净吞掉，无一漏网）。
   - 这 1583 次都在 S0ixStandby 的 Deep Idle active action 里、在 **macOS 看到唤醒之前**被重新哄回 MWAIT C10，所以 macOS 层面 `Sleep count` 只从 0 变到 1、无 DarkWake、最终 14:39 才由 LID 正常唤醒。
   - `queries:` 序列只记录前 32 个（`kQueryLimit = 32` 且 `if (gSeqN < sizeof(gSeq))` 截断，`S0ixEcFilter.cpp:94,188`），所以列表停在开头的 32 个 `09 08` 交替，末尾看不到真正触发退出的那个查询码。
   - 真正在 14:39 让循环退出的原因：`gOrder` 去重后共有 **3 个不同的查询码**（`EC replay result` 重放 3 个方法成功：`gOrder` 在重放后已清零，无法直接读回第 3 个码的值，但可推断为 **`0x0A`**）。判据：
     - `_Q0A` 就是盒盖开关查询（见下文），它**故意不在 `s0ixecignore` 中**（列表为 `01,02,03,05,06,07,08,09,0c,...`，没有 `0a`），退出原因恰为「非忽略查询码 `wake=true`」；
     - 同内核 ACPI 唤醒原因正是 `Wake reason: LID`；
     - 历史上插电源时开盖唤醒的日志也是 `"0 ignored wakes, queries: [0A]"`——方括号 `[0A]` 表示非忽略查询（`S0ixEcFilter.cpp:354`），`gLoops=0` 表示一进来就遇到 LID 查询 `0x0A` 直接退出循环、没有忽略任何中间唤醒。两端行为完全吻合。

## 2. 为什么会连锁触发：LID 唤醒借用的是 EC 共用的 GPE `0x6E`

- DSDT 中嵌入式控制器设备为 `\_SB.PCI0.LPCB.EC0`（`_HID = "PNP0C09"`），其 `_GPE = 0x6E`（`docs/SysReport/ACPI/DSDT.dsl:26931-26935`）。**EC 的所有 ACPI SCI 查询事件（电池、交流电、热控、盒盖开关）共用同一条 GPE `0x6E`**。
- 本机 BIOS 原生的 `\_SB.LID` 没有 `_PRW`。我们的 `EFI/OC/ACPI/SSDT-LIDWAKE.dsl` 给 `\_SB.LID` 注入了 `_PRW = {0x6e, 0x03}`（按 S0ixStandby 官方 `macos/wake-ssdt-gen.sh` 模板生成）。该文件头部注释第 5–8 行就明确写了这个副作用：
  > *Side effect: any EC event (battery, AC, charging, thermal) can then wake the machine. Use it with `-s0ixecfilter` …*
- 实测 `S0ixStandby` 也确认这一点：`"Lid device" = "\_SB.LID: _PRW GPE 0x6e, PRW0 none"`，halt 期间布防的唤醒 GPE 包含 `GPE 0x6e (EC)`。

所以因果链是：**为了合盖状态感知开盖唤醒而给 LID 绑定 EC GPE `0x6E` → EC 的其他电池查询事件也会把 CPU 从 MWAIT C10 敲醒 → `-s0ixecfilter` 在 kext 层把它们拦回去重睡，只放行 `_Q0A`（`0x0A` 开盖）和电源键/RTC**。

## 3. `_Q08`、`_Q09`、`_Q0A` 在 AML 里到底做什么

EC 查询码 `0xXX` 对应 AML 方法 `_QXX`（ACPI 规范：主机写 `0x84` 即新版 `QR_EC` 到 `0x66` 读回的字节就是查询码，OS 分发给 `_Qxx`）。

### `_Q09`（`DSDT.dsl:28662-28686`）——电池状态/剩余电量变化通知

- `PWUP (0x04, One)`：往 AML 变量 `GACP` 里 OR 入电池变更标志（`DSDT.dsl:27654-27678`，只是 AML 层的「待更新电池信息位」记录，不直接写 EC 危险寄存器）。
- `Notify (BAT0, 0x80)`：向电池设备发 **Status Change（状态变化）** 通知。
- 在 `ECMX` 互斥锁下计算 `ODVA = (BDC * BDV) / 0x000F4240`：EC RAM 字段 `BDC` 为 16 位剩余容量（mAh，`DSDT.dsl:27118`），`BDV` 为 16 位电池电压（mV，`DSDT.dsl:27127`），乘积除以 `10^6` 即**剩余电量 mWh**。
- 调 `IETM.ODVP()` 并 `Notify (IETM, 0x88)`：通知 Intel 动态热管理（DPTF/IETM）更新平台功率预算。

### `_Q08`（`DSDT.dsl:28604-28650`）——电池信息/容量信息更新通知

- `PWUP (0x06, One)`（更新 `GACP` 中的 info/present 标志位）。
- `EC15 = EC13()`：`EC13`（`docs/SysReport/ACPI/SSDT-1.dsl:68-86`）读 `BDV`、`BDC` 计算 `BDV*BDC/1e6` 并对余数 ≥500000 进位，即四舍五入到整数 mWh 的**电池剩余能量（Wh 级换算值）**。
- `GBAP()`：刷新电池在位状态 `NBAP`（`DSDT.dsl:27631`）。
- `Notify (BAT1, 0x80)` / `Notify (BAT0, 0x81)`（Information Change，电池容量/规格信息变化通知）+ 同样更新 `ODVA`、`IETM` 热通知与 `UDTS(Zero, Zero)`。

### `_Q0A`（`DSDT.dsl:28652-28660`）——盒盖事件

- 调 `G0BF()` 后 `Notify (LID, 0x80)`（LID Status Change）——**这就是盒盖开关状态变化的 EC 查询码**。这就是为什么 `0x0A` 被有意排除在 `s0ixecignore` 之外：放行它，开盖才能经 `_Q0A` → `Notify (LID, 0x80)` 把 macOS 叫醒。

## 4. 源头判断与能耗评估

1. **源头是 HP EC 固件在电池放电模式下的周期性电池遥测上报**：放电时剩余 mAh/mWh、放电倍率持续变化，EC 固件周期交替发出 `_Q09`（状态/剩余能量）和 `_Q08`（能量/容量信息），各约 **每 28.8 秒一次**，两者错开约 14.4 秒，形成观测到的 `09 08 09 08` 交替。插着电源且满充（100%）时电池遥测不再周期变化，因此 EC 不发这两个周期查询（插电源时的 `[0A]` 只是开盖事件）。
2. **这不是 macOS 独有的硬件异常，也不是睡不深的元凶**：
   - Windows Modern Standby 在 DRIPS 期间也会收到并处理电池 SCI，Windows 电源策略不在系统恢复层面唤醒它们，因此仍能维持 98.47% DRIPS；
   - Linux `s2idle` 循环同样在 s2idle 循环内部直接执行这些查询并回睡（`S0ixEcFilter.cpp:9` 注释）；
   - macOS 原生行为会把每次 EC SCI 唤醒升级成一次完整 DarkWake（上游 `S0ixEcFilter.cpp:7` 在 ThinkPad E16 上也记录过「电池下每 15–20 秒一次」的同款现象，我们这台是平均 14.4 秒一次）。没有 `-s0ixecfilter`，这 6.32 小时里会多出上千次 DarkWake。
3. **`-s0ixecfilter` 拦掉后的残余代价很小，不是剩下那 ~1.9 W 差距的来源**：
   - 这 1583 次打断发生在 CPU 已进入 MWAIT C10、其余核心离线、中断关闭的阶段，每次只做一次 `QR_EC`（读 1 字节）+ 清 GPE 状态 + EOI + 重新 MWAIT C10，单次毫秒级就回睡；显示、GPU、Wi-Fi、磁盘、用户进程全程未醒。
   - 本次睡眠全程带这 1583 次拦截，实测功率仍达 **2.516 W（历史最好一档）**；且本次 `Last residency us (SLP_S0)` 仍为 0（SLP_S0 在 macOS 下本来就没进），说明**这些 EC 唤醒打断的是 CPU MWAIT C10，不是把 SLP_S0 从开启状态打断成 0**。把它们源头关掉也挤不出和 Windows 0.65 W 之间的那部分差距（那部分来自 PC10/CSME D0i3 未达成）。
4. **建议维持现状，不要去改 EC 寄存器或精简 EC filter**：
   - 不建议从 `s0ixecignore` 移除 `08`/`09` 或关闭 `-s0ixecfilter`——那会把每 ~14.4 秒一次的电池事件直接变成 macOS DarkWake，严重恶化拔电待机。
   - 不建议给 `0x66`/`0x62` 发未知厂商命令去「关闭 EC 电池轮询」——EC 控制键盘、电池充放电保护、风扇，风险远大于预计收益（预计上限收益在 mW 到几十 mW 量级，而代价风险是电池/输入设备异常）。
   - `s0ixecignore` 必须继续保留 `08`、`09` 且继续排除 `0a`（LID 唤醒查询）。

### 后续只读观察（可选，零风险）

如果下次插着电源合盖过夜，醒来后看一眼 `ioreg -r -c S0ixStandby -l | grep -E "EC filter (totals|log)|EC replay result"`（无需 `pmset`），若 AC 下 `ignored wakes`（即 `gLoops`）接近 0，就能再正向验证一次「`09`/`08` 风暴只在电池放电时出现」这一对比结论。
