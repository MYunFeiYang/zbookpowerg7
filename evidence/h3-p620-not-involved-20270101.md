# H3 证伪：P620（00:01.0 根端口 PEG0）不参与 SPA 不门控

日期：2027-01-01 17:27（Deep Idle 活动窗口，29/30 项 boot-args 下；本轮 5 轮基线 + 5 轮 Arm 1 的 halt blocker 均无 PEG 项）

## 命题与证伪条件

- **H3 命题**：P620 的 `_OFF` 只关了电源资源，没断链路，可能仍在耗电或占用 ASPM。
- **证伪条件**：在 halt blocker、根端口 L1.2 状态、以及唤醒后链路训练日志里，都找不到 PEG 相关痕迹。
- **结论：不支持 H3（证伪条件三条全部满足）。**

## 三条证伪条件逐条核对

### ① halt blocker 无 PEG

- 10 轮（5 基线 + 5 Arm 1）`Last SLP_S0 blockers at halt` 全部为 `("SPA","GBE","CSE","CNVI")`，无 PEG 字样。
- S0ixStandby 用 CML-H（`cpu-a5`）的 IP names 表（Gating bytes=8，offset=1108）解码 PPFEAR；该表没有 PEG 项，PPFEAR0/1 中也没有任何 PEG 位。halt 门控字 `6cffb7060000701c` 与基线一致。

### ② PEG0 链路无 L1.2 / 链路已断

`ioreg -r -n PEG0 -l`（17:27 快照）：

| 属性 | 值 | 解码 |
|---|---|---|
| `vendor-id` / `device-id` | `0x8086` / `0x1901` | Intel 00:01.0 PCIe root port（PEG0） |
| `class-code` | `0x060400` | PCI-to-PCI bridge |
| `IOPCIExpressLinkStatus` | `0xD103` | speed=3(8GT/s)、width=0x10(x16)、**DLLLA(bit13)=0（数据链路未激活）**、Link Training(bit11)=0 |
| `IOPCIExpressLinkCapabilities` | `0x261ad03` | max speed 3、max width x16、L1 支持 |
| Capability 链 | **无 L1PMSubstates** | 没有 L1.1/L1.2 能力 |
| `IOPowerManagement` | CurrentPowerState=2 Max=3 | D3hot |

- S0ixStandby 的 `PCI-PM L1.2 (sleep)` 只列 `00:1b.0 -> 01:00.0` 与 `00:1c.0 -> 03:00.0` 两条链，**没有 00:01.0**（无 L1SS 能力，永远不可能 armed L1.2）。
- PEG0 只有 `IOPP` 一个子节点，**没有 PEGP 设备**（独显从未枚举）；`kmutil showloaded | grep -i nvidia` 为空，无任何 NVIDIA kext 加载。
- `SSDT-dGPU-PowerOff-Darwin` 在 Darwin 下执行 PEGP `_OFF`，实机 PEGP 不存在（已断电），只有 PEG0 根端口本身留在 PCI 树里。

### ③ 唤醒后链路训练日志无 PEG

`log show --start "2027-01-01 17:08:50" --end "17:09:10" --predicate 'process == "kernel"'`（17:08:54 那次 LID 唤醒）：

```
17:08:54.043 Df kernel (IOPCIFamily) PEG0::setDevicePowerState(2, 0, 0)
17:08:54.043 Df kernel (IOPCIFamily) PEG0::saveDeviceState(0x100)
17:08:54.043 Df kernel (IOPCIFamily) PEG0::setPCIPowerState(2->0,0)
17:08:54.374 Df kernel (IOPCIFamily) ACPI S0 WAKE
17:08:54.375 Df kernel (IOPCIFamily) PEG0::setPCIPowerState(0->2,2)
```

- 睡眠进入时 PEG0 被 IOPCIFamily 正常 `2->0`（D3hot），唤醒时 `0->2`（D0）恢复；
- 窗口内**没有任何 PEG0 的 link training / retrain 日志**（同一窗口里 `pci-bridge(3:0:0)/(4:0:0)/(4:1:0)/(4:2:0): pci restore no link` 是雷电桥的 "no link"，与 PEG 无关）；
- 无 NVIDIA kext，自然也没有 NVIDIA 侧的链路训练。

## 说明

- `IOPCIExpressLinkStatus` 的 DLLLA=0 说明 PEG0 的下行链路在活动期也从未建立（独显断电后没有 endpoint 应答），不是"断链后又被训练起来"。
- 因此 H3 的"P620 仍在耗电或占用 ASPM"不成立：没有设备、没有 L1.2 能力、没有 PEG 门控位、唤醒也无链路训练痕迹。
- 备注：H3 命题本身是否定句（"可能仍在耗电"），本报告按「三选一结论（对 Hx 命题本身）」写为 **不支持**（= 怀疑不成立、证伪条件满足）。
