# 阶段 A：README 与实机状态静态核验（2026-12-31）

只读核验，不触发睡眠、重启或任何 EFI 写入。核验对象为 README 中「独显 P620」「雷电屏蔽」「睡眠与电源管理」三方向的声明与实机证据。

## 1. 独显 P620

| README 声明 | 实机证据 | 差异 |
|---|---|---|
| `SSDT-dGPU-PowerOff-Darwin.aml` 启用；P620 在 macOS 下不工作（README.md:13/93） | 无 NVIDIA `IOPCIDevice` 枚举；00:01.0 PEG0 无下游设备；`Last SLP_S0 blockers at halt` 无 PEG/NVIDIA；12-28 后无新 panic | 配置一致。但系统卷 `/Library/Extensions/` 留有 4 个 10.13 NVIDIA Web Driver v10.3.3 残留 kext（`NVDAGM100HalWeb`、`NVDAGP100HalWeb`、`NVDAResmanWeb`、`NVDAStartupWeb`），12-31 每次启动被 `kernelmanagerd` 报 `invalid codeful kernel extension in the restricted lookup table` 4 条；未加载、不在 EFI 内 |

处理：阶段 B 已备份 15 MB 到 `docs/backups/nvda-weblegacy-20261231/`（EFI 外、gitignore），并从 `/Library/Extensions/` 删除这 4 个 kext；仅消除启动日志噪声，与 EFI、睡眠功耗无关。下次自然启动可复核报错消失。

## 2. 雷电屏蔽

| README 声明 | 实机证据 | 差异 |
|---|---|---|
| `SSDT-thunderbolt-nhi-disable.aml` 在 Darwin 下把 `_SB.PCI0.RP01.PXSX` 的 NHI `_STA` 置 0；`Kernel → Block` 屏蔽 `IOThunderboltFamily` 与 `AppleThunderboltNHI`；固定屏蔽，USB-C 仅 USB3（README.md:13/24/74/93） | `SSDT-thunderbolt-nhi-disable.dsl` 目标确为 `_SB.PCI0.RP01.PXSX`，对应 DSDT.dsl:13355 `RP01._ADR = 0x001C0000`（00:1c.0）；实机 IOACPIPlane `RP01@1c0000` 下无 `PXSX@0`（RP02–RP08 下有）；`IOThunderboltFamily 9.3.3` 在、`AppleThunderboltNHI` 不在；3 天统一日志 DarkWake 0 次、全部 `Wake from Deep Idle [CDNVA]`；halt blocker 无 TB/NHI；系统 USB 仅 HP HD Camera + IntelBluetoothFirmware，无 USB-C 设备可实测 | 屏蔽配置一致。README.md:76 旧表述「`tb`/`mic` 仍按旧路径工作」已与 22:00 提交 `cd5e35a`（改为显式报错退役）不符 |

处理：README.md:76 已改为「`tb`/`mic` 直接报错退出、不再修改 EFI」。

## 3. 睡眠与电源管理

| README 声明 | 实机证据 | 差异 |
|---|---|---|
| 31 项 boot-args、timer coalescing、pmset 关后台唤醒、Deep Idle 唤醒 2.52–2.60 s、3.126 W、PC3 100% / PC10 0、SLP_S0 0、`-s0ixhdaearly` 仅单一样本支持（README.md:28/32/49-51/57/62/64/67/70/74/78） | boot-args 31 项 488 B 与 NVRAM/ESP 逐字一致；timer coalescing LaunchDaemon 跨重启持久化且 sysctl 生效；`pmset -a ttyskeepawake` AC/电池均 0；`WakeTime` 2.52–2.60 s（12-31 21:29 为 2.917 s），`hwSetPanelPower : Timeout powering ON the panel!!` 出现在唤醒前 0.25–0.47 s；统一日志 3 天 DarkWake 0 次；halt blocker `(SPI/eSPI,SPA,GBE,HDA_PGD0,HDA_PGD3,CSE,CNVI)`；12-31 14:23 后 `DeepIdleInputWake 1.1.1` 已加载并实测键盘唤醒（`KbdUserWakes=1`、`UserWakePublished=1`、最后唤醒源 `GPE 0x24`） | 除 README.md:28 仍写「DeepIdleInputWake 待下次重启验证」外全部一致 |

处理：README.md:28 已更新为已加载并实测键盘唤醒成功。统一日志无 `HDA_PGD`/`SLP_S0` 字符串（这些只存在于 ioreg 属性），后续取证应以 ioreg 为准。

## 4. 未改动项

未改 boot-args、SSDT、kext、config.plist；未启用独显或恢复雷电；未发起重启或睡眠测试。工作树在 `feat/power-next`；最新 panic 仍是 2026-12-28 17:44:54。
