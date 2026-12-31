# Windows 唤醒后重复 0x50 蓝屏与 PMC 抓取中止（2026-12-29）

## 结论
停止使用提权 Rw.exe/RwDrv.sys 做睡眠后 PMC 抓取。两次完全相同的内核 bugcheck 已构成 Windows 侧独立稳定性问题，不再为 S0ix 位级互证冒第三次风险。S0ix 结论不依赖该抓取值。

## 两次事件（Event 1001，全日志仅此两条）
- 2026-12-29 18:37:12：`0x00000050 (0xffffffffffffffd0, 0x0000000000000002, 0xfffff800be0e106a, 0x0000000000000002)` → `C:\Windows\Minidump\122926-14640-01.dmp`
- 2026-12-29 20:28:33：`0x00000050 (0xffffffffffffffd0, 0x0000000000000002, 0xfffff801ecce106a, 0x0000000000000002)` → `C:\Windows\Minidump\122926-14812-01.dmp`
- 参数 1/2/4 与 ntoskrnl 页内偏移 `0x...106a` 完全一致（仅 ASLR 基址不同）。系统 Windows 11 26H2 build 26300.9974。

## 第二次的关键反证
- 睡眠 18:45:50 → 唤醒 20:19:29（94 min，无崩溃）；post 于 20:26:55 启动，~20:27:40 崩溃。
- `capture.log` 在 20:26–20:27 之间**没有任何 post 阶段行**，包括 `Read-All` 在每次 `Rw-Read32` 之前写的 `reading ...`；即崩溃发生在首次 PMC 读之前（15 s settle 或脚本启动阶段）。
- 因此 ≥80% 把握：至少第二次并非 Rw.exe 读 PMC 直接导致；RwDrv 不再被认定为元凶。更像 Windows 26H2 唤醒后延迟触发的内核/驱动恢复路径缺陷（无 WinDbg，无法定责具体驱动）。
- 重启后 bit31 锁存位自动清零，HVCI/VDB/SAC 未改动（原本均为 0），系统自动恢复。

## 已保住的成果
- `zbook-power-check/sleepstudy-20261229-battery34m.xml`：34.5 min 电池合盖、0 mAh 放电、99.7% Resiliency。
- `zbook-power-check/pmc-result-20261229-short-ac.json`：短 AC 睡眠 11 bits Windows=OK / macOS=MISS。
- `zbook-power-check/pmc-baseline-20261229-1844.json`：18:44 唤醒态 8 寄存器基线。
- 剩余未取得：Windows 睡眠后 SLP_S0_DBG0/1/2 锁存位与 PPFEAR 睡眠值（仅作互证，不影响决策）。
