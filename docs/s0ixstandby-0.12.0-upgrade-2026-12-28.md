# S0ixStandby 0.10.23 → 0.12.0 升级（2026-12-28 15:37）

## 做了什么

| 项 | 值 |
|---|---|
| 升级前 | `com.labrouss.S0ixStandby` 0.10.23，二进制 sha256 `8cb5da7137e7e42c851508733202d87d0d611b0e21dd4c4d76ea75207f4675d9`（adhoc 签名） |
| 升级后 | `com.labrouss.S0ixStandby` 0.12.0，二进制 sha256 `e98630a59bc0dc82b0cb60108cac55dbc64649cd54dfcb11614f1f144dcf57f6`（release 包未签名，与本机其余 OC kext 一致） |
| 来源 | GitHub release `v0.12.0` → `S0ixStandby-0.12.0-Release.zip`（sha256 `565870fdb45d7924ab3ff81e910d0d876374a619d2d2a1f51a66892c9b3b6ada`，74 140 B，只含 `S0ixStandby.kext/Contents/{Info.plist,MacOS/S0ixStandby}`） |
| 回退 | 不留 `.bak` 副本：kext 纳入 git（`EFI/OC/Kexts/S0ixStandby.kext` 已提交，此前 0.10.23 未入库）；要 0.10.23 可从上游 release `v0.10.23` 重新下载 |
| 安装位置 | 仓库 `EFI/OC/Kexts/S0ixStandby.kext` 与 ESP `/Volumes/ESP/EFI/OC/Kexts/S0ixStandby.kext` 已同步，两边二进制 sha256 相同 |
| config.plist | 只改 `Kernel/Add` 里 S0ixStandby 条目的 `Comment`：`S0ixStandby 0.10.23 | …` → `S0ixStandby 0.12.0 | …`；`BundlePath`/`ExecutablePath`/`Enabled=true` 不变。仓库与 ESP 的 config.plist 仍逐字节相同（md5 `02e84af2143c29fc5b78de60638589e6`，`plutil -lint` OK） |
| boot-args | 未动（仍 27 项）。11 个 s0ix 参数在 0.12.0 源码里全部仍识别 |

## 为什么预期没有功能变化（CML-H）

- 0.11.0–0.11.2：App 的 History 修复 / Tests 页 / Help 页（只注入 kext 时无关）。
- 0.11.3–0.11.4：SATA DevSleep 文档；`s0ixhaltgpe` / `s0ixlidpoll`（给没有 `_PRW` 的 lid，Surface Laptop 3）。本机无 SATA，lid 走 EC GPE、唤醒正常。
- 0.11.5–0.11.6、0.11.9：文本型 boot-arg 改从 NVRAM 读（修 `s0ixhaltgpe=0x4d` 之类以数字开头的值）、EC GPE 报告、ICL-LP 平台表。本机不用这些参数。
- 0.11.7：wake-ssdt-gen.sh 的 lid 模板、文档。
- 0.11.8：**纯文档**——把 #22 的 `s0ixhdapg` 结果写进 BOOT-ARGS。
- 0.12.0：内置 Thunderbolt（Ice Lake 及以后）的 `-s0ixtbtpm` / `-s0ixtbtdiag` / `-s0ixtcssrtd3`；`-s0ixd3` 不再把 Thunderbolt 控制器置 D3hot，但 `s0ixIsTbtNhi()` 只列 8A17/8A0D、9A1B/9A1D/9A1F/9A21、463E/466D、A73E/A76D、7EB2/7EC2/7EC3 —— 本机的离散 Titan Ridge `15e8` 不在其中，行为不变。
- 唯一触及既有路径的是 0.11.4 把 `pmePublish()` / `sataPublishWake()` 从 wake action 挪到 publish timer；本机 `PME status at wake` = none，该路径不写 registry。

## 重启后验证（待做）

1. `kextstat | grep -i s0ixstandby` → 版本应为 0.12.0；`kmutil showloaded` 同。
2. `ioreg -p IOService -n S0ixStandby -r -l -w0 | grep -E 'Version|Sleep count|blockers|HDA PCI power state'` → 与升级前同形。
3. 若有新属性：`TBT` 仅在带 `-s0ixtbtdiag` 时出现（本机未开）。
4. 再睡一次（用户同意后）：`Last SLP_S0 blockers at halt` 应仍为 SPA GBE HDA_PGD0 HDA_PGD3 SPE CSE CNVI（前提是 AppleHDA 驱动这次正常加载——12-28 11:53 那次 boot 因 `IOHDACodecDevice` 断言没加载）。
