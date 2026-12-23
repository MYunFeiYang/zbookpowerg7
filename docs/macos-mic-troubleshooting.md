# 内置麦克风说明（HP ZBook Power G7）

最后更新：**2026-12-23**。适用当前 `EFI/oc/` 配置与 macOS 26.7.4 实机。

## 当前结论

**内建数字麦克风已经可以正常使用。** 这不是靠换 `layout-id` 修好的：内建麦挂 Intel SoundWire，不走 Realtek ALC236 模拟通路；现在由合并修补版 **TGLDmic 0.6.4** 直接驱动，并有持续音频流、重启后及睡眠唤醒后的真实录音证据。

如果打开「声音 → 输入」看到默认选中 **「内建线路输入」**、对它说话没有电平，**不代表内建麦坏了**。当前音频栈默认输入可能是 `Built-in Line Input`（device `0x72`），真实的内建数字麦是 **「内建麦克风」/ `Built-in Microphone`（device `0x62`）**。把它选为输入即可；这是设备选择问题，不是配置缺失。

| 项目 | 当前事实 |
|------|----------|
| 内建麦硬件通路 | Intel SST/SoundWire 数字麦（ACPI `HDAS.SNDW` 链路），非 ALC236 模拟输入 |
| 当前驱动 | `EFI/oc/Kexts/TGLDmic.kext`，版本 **0.6.4**，`com.labrouss.TGLDmic`；是 fork 修补合并构建，不是上游归档原版 |
| 必需 boot-arg | **`-tgldmiclilu`**（使 TGLDmic 在 Lilu 下注入）；当前 boot-args 是精确配置，不要删除该项 |
| 系统默认输入 | 可能为「内建线路输入」`0x72`；请手动选 **「内建麦克风」`0x62`** |
| 快速复测 | 本机 `rec-mic-test` 可自动选中内建麦 `0x62` 录音，结束后恢复原有 `0x72`；也可在系统设置手动选后看输入电平或用语音备忘录录音 |
| 模拟耳机麦 | 插 TRRS 耳麦后选「线路输入」可走 ALC236；它与内建数字麦是两条独立通路 |
| USB / 蓝牙麦 | 仍可作为可选输入，不需要为内建麦禁用它们 |

## 音频组件与当前 EFI

| 项目 | 当前值 | 说明 |
|------|--------|------|
| Codec | Realtek ALC236（`10EC:0236`） | 旧硬件实查；系统信息里看到 ALC236 只说明模拟 codec，不涵盖数字麦 |
| `AppleALC.kext` | 1.9.9 | 当前启用 |
| `SimpleHDA.kext` | **1.0.3** | 当前启用；旧文档中的 1.0.0 已过期。SimpleHDA 将所需 AppleHDA 逻辑静态编入并在运行时注册，不写系统卷、无需 root patch，系统卷封条保持 `Sealed: Yes` |
| 音频 DeviceProperties | `PciRoot(0x0)/Pci(0x1F,0x3)`：`layout-id=55`、`hda-gfx=onboard-1`、`pci-aspm-default=2` | layout 55 上游标识为 `ALC236 for HP-240G8 by 8DireZ3`；供扬声器、耳机与模拟线路输入使用，不负责数字麦 |
| 数字麦驱动 | `TGLDmic.kext 0.6.4` + Lilu 1.7.3 | 合并了 SoundWire DMA 缓冲预分配/重试修复，必须配合 `-tgldmiclilu` |
| `SSDT-SNDW-off.aml` | 仍启用 | `ACPI → Add` 的旧注释理由是“mic unsupported”，该理由已过期。保留它是现状，不把它当成内建麦可用的原因；本轮没有关闭它做对照，不推断关闭后的行为 |
| 旧 `alctcsel=1` / `alcverbs=1` | 不在当前 boot-args | 无关当前内建数字麦，不要为它加回旧参数或重复轮换 layout |
| 旧 `layout 19`、`68` | 非当前 | 历史上用于模拟音频实验，未解决当时的内建麦问题；当前保持 55 |

外放与耳机输出已验证正常。耳机孔麦克风是 ALC236 的模拟输入，layout 55 下插 TRRS 耳麦、在输入列表中手动选「线路输入」可工作；不要将它的自动切换情况与内建数字麦是否正常混为一谈。

`EFI/scripts/install-mic-auto-switch.sh` 里的 MicFix + MicInputSwitch 是外部/耳机输入自动选择辅助，安装脚本仍检查旧前提 `alcverbs=1`，其规则也不是内建数字麦工作的条件。不需要为了内建麦重新安装 MicFix、`oc-setup.sh mic install` 或更改 layout。

## 修复来源与版本辨识

- 上游 TGLDmic 曾在 macOS 下出现数字麦无法启动、SoundWire DMA 分配失败等问题；旧上游仓库后来归档。当前本机所装 **不是** 上游未修补的原始 0.6.4，也不是上游后续 0.6.5。
- fork（`Bintangarya1212/TGLDmicEx`）在提交 `fa01b22` 中通过提前预分配/失败时重试 DMA 缓冲区等方式处理 SoundWire 初始化失败，是本机合并修补版的功能来源。本机版本还回退了 fork 中 `findImicTag` 相关路径，保留 `num-internal-mics>=1` 探测；两者配套，单独拿一个普通官方构建替换不能假定仍有同样结果。
- 因此文档或排障时应使用 **“合并修补版 TGLDmic 0.6.4 + `-tgldmiclilu`”** 这一完整表述，并核实实际加载的是本仓库随附的 `TGLDmic.kext`。不要用仅看版本号是否大于 0.6.4、或从上游 release 名称推断修复状态。

## 实机证据（可复核）

| 时间 | 证据 | 结论 |
|------|------|------|
| 2026-11-25 16:12 换入合并修补版重启后，16:20 检测 | `BootResult=SUCCESS FW_READY`、`InjectState=2`、`Streaming=Yes`；`HookFills` 从 0 持续增长到 249；日志出现 `DMA buffers pre-allocated early (557824 bytes)`，无 `FAIL DMA alloc` | 初始化完成，数字麦进入持续流式工作；不是仅有设备节点 |
| 2026-11-25 后续长时间运行，随后从 Deep Idle 睡眠唤醒再测 | 仍成功，HookFills/实际录音可用 | 不是只在刚启动偶然成功；Deep Idle 唤醒后仍可用 |
| 2026-11-26 09:03 过夜睡眠唤醒后 | 内建麦克风仍正常 | 跨夜睡眠不是当前阻塞条件 |
| 2026-12-11 系统升级/重启后，SimpleHDA 1.0.3 下用 `rec-mic-test` | `MIC_DEV=0x62`；录到 132300 帧，其中非零 226179 样本计数（含双声道计数），峰值 0.0645；结束后还原输入为 `0x72` | 无需二次重启；有真实非零音频，非仅驱动自报成功 |

采样注意：`HookFills` 有回写延迟（约 5 秒级），刚读取或刚结束探针立刻读可能拿到旧值，应以日志中周期性统计或等其稳定后读取为准。集成 DSP 的峰值不是唯一可靠判据，短录音的增益/环境也会影响；确认是否恢复应组合看 `BootResult=SUCCESS FW_READY`、`Streaming=Yes`、`HookFills` 是否随时间增加，以及 `rec-mic-test` 实际录得非零样本。单次看到旧值或默认线路输入无电平，不足以判定驱动失败。

## 历史故障复盘（已被推翻，仅作档案）

**2026-06-11（历史）**：当时配置尚未加载可用的 TGLDmic，内建数字麦确实没有信号；音频输出和耳机孔正常，手动选择「内建麦克风」时输入电平不跳、录音无有效输入。当时文档据此写的“macOS 无法驱动内建数字麦 / 不必再修 / 只能用 USB、蓝牙或耳机孔麦”等**现时结论现已全部作废**。当时对“Hackintosh 不可能驱动数字麦”的推断也已被 2026-11-25 的修复实机推翻。

历史记录中 macOS 能列出「内置麦克风」而无声，说明不能只看列表名称判断输入端；但**今天**列表里的「内建麦克风」已对应可用的真实数字麦流。历史轮换 layout（55、19、68 等）、Wind 调查与早期探针，只说明模拟 layout 不解决数字麦驱动问题，并不证明所有 macOS 数字麦路径无解。本文件此前出现的 `alctcsel=1`/`alcverbs=1`、`layout 19/68`、早期配置路径与“内置麦不可修复”等说法均只属于上述历史阶段。

### 为什么换 layout 不适用

```
Intel SST 控制器 (8086:06C8)
├── LINKTYPE_02 → Realtek ALC236 (10EC:0236)   ← 外放 / 3.5 mm 孔，AppleALC 驱动
└── LINKTYPE_03 → SoundWire 数字麦阵列          ← 早期缺驱动；现由修补版 TGLDmic 驱动
```

layout 只描述 AppleHDA/AppleALC 的模拟 codec 节点与路由，不能为 SoundWire 数字麦提供数据通路。所以旧 `layout 19/68` 实验无效，不是当前修复手段；当前数字麦正常也不依赖更换 layout。

## 常见误判与操作

1. **看起来没有电平**：先确认输入选的是「内建麦克风」而不是默认「内建线路输入」。默认线路输入对着内建麦无声是正常的。
2. **复核方法**：运行 `rec-mic-test`，确认其临时选择 `0x62`、录音峰值/非零样本及结束后恢复的输入设备；或 `系统设置 → 声音 → 输入 → 内建麦克风` 后说话观察电平、录音回放。
3. **不要为“修麦”删 `-tgldmiclilu`**，也不要盲目加旧 `alctcsel`/`alcverbs`、换 layout 或安装旧 MicFix。若需要检查加载态，应看 TGLDmic 是否实际加载及上述状态字段/日志，而非仅看系统信息中是否有设备名称。
4. **睡眠后短暂不可录**：现有核验显示 Deep Idle 唤醒后可恢复；若单次异常，先确认输入设备是否被切换成线路输入，再按证据表采集，不直接回滚到旧“不支持”结论。
5. **外放/耳机与内建麦可同时存在**：输出由 SimpleHDA/AppleALC 提供，数字麦由 TGLDmic 驱动，互不等同。升级系统后若较新构建行为异常，先核对 TGLDmic 修补版版本、`-tgldmiclilu` 和实际录音，不把问题归为 layout。

## 相关文件

- `EFI/oc/config.plist`：当前 boot-args、`layout-id`、ACPI/Kext 启用状态。
- `EFI/oc/Kexts/TGLDmic.kext`、`SimpleHDA.kext`、`AppleALC.kext`：当前驱动（随附版本以本仓库为准）。
- `EFI/oc/ACPI/`：对应 `.aml` 与 `.dsl` 源码；`SSDT-SNDW-off.aml` 仍启用但旧用途注释过期。
- `docs/SysReport/ACPI/DSDT.dsl`：本机原始 ACPI 导出（历史快照）。
- [根 README](../README.md)：整机、boot-args 与功耗背景。

**一句话：内建数字麦现在能用；选对 `0x62`「内建麦克风」，保留修补版 TGLDmic 0.6.4 和 `-tgldmiclilu`，不要再用旧“不支持”结论。**
