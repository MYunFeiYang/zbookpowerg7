# hdmi-recolor — 外接触发泛红后的重训兜底

适用：HP ZBook Power G7（i7-10750H / UHD 630）与当前 macOS 26 OpenCore 配置。

最后更新：**2026-12-23**。本工具处理的是「外接 HDMI 屏画面整体偏红、像缺绿色/蓝色」这一已知现象；它不判断颜色，也不修复其他 HDMI 故障。

## 当前状态与定位

- 当前 EFI 已是 HDMI 直出配置（`framebuffer-con1-type=00080000`、`has-lspcon`、`enable-hdmi20` 等保留；配置里没有 `preferred-lspcon-mode=0` 键）。11-27 停掉服务的实机记录中，采用该配置后热插拔/睡眠唤醒未再泛红；这是当前主行为，工具不是使用 HDMI 的必要条件。
- `hdmi-recolor` 是可选的**事后重训兜底**：一旦泛红再次出现，用一次刷新率往返让链路重新训练。它不是“只要装了就不会再泛红”的保证；历史记录显示泛红可反复出现，因此保留该工具作为兜底。
- 2026-12-29 起常驻服务带 `HDMI_RECOLOR_SELFTEST=1` 启动（见下节），**每次开机/登录启动后自动补修一次外接屏**，覆盖「刚重启就泛红」而 watcher 原本「基线已存在、启动不动作」的缺口。
- **本机当前确实已安装并在常驻运行**。11-27 曾移除，11-30 重新安装，12-03 由当时源码重编译并启动，12-23 再核 `launchctl print gui/$(id -u)/com.thinkway.hdmi-recolor` 为 `state = running`。服务标签是 `com.thinkway.hdmi-recolor`，plist 位于 `~/Library/LaunchAgents/`，程序位于 `~/automation-workspace/`，不在仓库内。其他机器或抹盘后应以该命令和日志为准，不要引用旧文档的“已删除”。

## 已确认的现象与边界

- 泛红出现在外接输出链路内部；曾同步采集泛红态与正常态：ioreg 显示属性、截屏像素 RGB、ColorSync ICC/gamma 表、显示器侧 DDC/CI 的 VCP 读数均不能区分两者。因此当前只能由人眼发现泛红，程序无法“只在红时修”，采用的是出现外接屏事件就重训一次的策略。
- 本机 `IOI2CTransactionTypes=19`，没有用户态可直接访问的 native AUX，无法直接写 LSPCON DPCD。有效且低风险的办法是对外接屏实行一次像素时钟不同的刷新率切换，使 DP 链路重新训练；旧记录中反复验证 `1920x1080@60`（148.5 MHz）↔ `1920x1080@30`（74.25 MHz）有效。`1080p50` 与 `1080p60` 像素时钟同为 148.5 MHz，不会可靠触发重训。
- 工具只对外接屏动作，不碰内屏；恢复原模式时窗口与分辨率不变，屏幕会短促闪一下。默认不改分辨率，`--deep` 才允许应急换分辨率。
- 当前适用的相关 boot-arg 是 `igfxonlnfbs=0`；配置**没有**旧文档提到的 `igfxonln=1`，不要为治疗泛红加回它。HDMI 仍通过本机 LSPCON/固件路径工作，LS 直出模式可能没有 HDMI 2.0 的完整带宽（例如 4K60），对当前 1080p 使用没有实际损失；不建议仅为验证旧现象随意回滚到 PCON。

## 触发与当前时序

源码为 `hdmi-recolor-watch.c`（常驻）和 `hdmi-recolor.c`（单次工具）。以下数值均以当前源码为准：

| 阶段 | 当前行为 |
|------|----------|
| 检测热插拔 | IOKit framebuffer 一般兴趣通知为主（含 `kIOFBNotifyDisplayModeChanged`），同批事件 1.2 s debounce；另有 1 s 轮询兜底与跨睡眠时间跳跃检测。不能只依赖显示设备集合变化，快速拔插时集合可能未明显变化 |
| 等待系统收尾 | 热插拔后至少等 **5 s**（`MIN_SETTLE_SEC`）；同时要求 ICC/显示配置时间戳连续 **2 s** 无变化（`QUIET_SEC`）；最长等 **20 s** 后不再等并尝试修复。通常约 5 秒量级，实际由系统写入活动决定，不承诺毫秒级固定延迟 |
| 实际重训 | **单轮 `60 → 30 → 回 60`**：切到 1080p30 后保持 **2 s**，再切回原模式；不做第二轮、切回后不额外睡眠、不循环。修复动作本身受 `CGDisplaySetDisplayMode` API 开销影响，2 s 是数据保持间隔，不等于整次调用耗时 |
| 修复后防循环 | 成功修复后进入 **15 s** 抑制窗口；自身动作会尾随两批 framebuffer 事件（曾观测约 +7 s、+17 s），窗口用于吸收它们。窗口若短于 10 s 会形成每 10 s 重训一次的循环，曾实测复现；15 s 是已验证下限之上的保留值 |
| 睡眠唤醒 | 检测到唤醒后先静默 **5 s** 躲开瞬态；窗口期内到达的相关事件记为待办而不是丢弃，结束后若仍有外接屏，则无条件补修一次（不依赖唤醒一定产生通知），再按默认流程等待稳定与重训。另见下表说明 |
| 开机/服务启动 | watcher 默认建基线后「启动不动作」，因此刚重启即泛红不会被修。当前 LaunchAgent 设 `EnvironmentVariables.HDMI_RECOLOR_SELFTEST=1`，启动时把基线置空并立即走完整流程（自检模式），等显示配置稳定后做一次 `60-30-60`；修完照常进 15 s 抑制窗口吸收尾随事件。若 `KeepAlive` 导致服务异常重启，也会再自检一次 |

当前`doFix` 的日志标记是「单次重训 60-30-60（间隔 2s）」，成功后 `err=0/0` 并清理存档。2026-12-23 08:55 的真实日志：08:55:13 检测到睡眠/唤醒时间跳跃约 52536 s，08:55:21 检测到 hotplug，08:55:26 开始修复，08:55:31 `err=0/0 成功`，随后尾随事件被抑制，没有进入循环。这证明当前实现是**单次往返**；旧文档中的其他轮数、更短停留或更长等待均是历史版本，不再适用。

唤醒后的 5 s 静默期与修复后的 15 s 防循环期是两个独立变量。唤醒路径若在静默结束后没有外接屏则跳过；若期间外接屏被拔掉，以当前在线状态为准，不做空操作。唤醒到自己按下的等待仍受系统收尾、API 开销影响，不能承诺总在某个精确秒数内完成。

## 使用

常驻服务正常时无需操作：插拔 HDMI 或从睡眠唤醒，若外接屏存在且需要，后台按上述流程重训一次。

只读或手动命令（二进制在 `~/automation-workspace/`）：

```bash
~/automation-workspace/hdmi-recolor              # 默认：等待外接屏稳定后重训一次
~/automation-workspace/hdmi-recolor --now        # 不等稳定窗口，立即尝试
~/automation-workspace/hdmi-recolor --status     # 只读：当前外接屏、模式与像素时钟
~/automation-workspace/hdmi-recolor --plan       # 只读：预演同分辨率候选与预计像素时钟变化，不切模式
~/automation-workspace/hdmi-recolor --gentle     # 明确只允许通过刷新率变化触发重训
~/automation-workspace/hdmi-recolor --restore    # 按上次存档恢复原模式
~/automation-workspace/hdmi-recolor --mode 1920x1080@60   # 手动指定模式
~/automation-workspace/hdmi-recolor --deep       # 应急：允许换分辨率等更激进候选，可能重排窗口
```

候选选择：同分辨率下优先找像素时钟相对变化至少 10%、刷新率相对差至少 20% 的档；都满足时优先 30 Hz，否则取像素时钟变化最大的候选。没有候选就明确放弃，默认绝不改分辨率。像素时钟计算对每块屏现场枚举的模式表执行，不写死显示器型号；换屏先用 `--plan` 预演。`--deep` 仅在默认找不到候选且确有应急需要时使用，不是日常选项；恢复存档或手动修复前，先确认当前是哪一个外接屏。

日志：`~/automation-workspace/hdmi-recolor.log`（达到约 512 KB 上限后轮转/清空）。排查时先看是否处于抑制期、等待稳定期的多少秒、最终 `err=0/0` 还是候选不足/外接屏消失。修复函数要求当前有在线的外接屏；如果 HDMI 屏根本没有被系统枚举，本工具会跳过，不能当作枚举/黑屏/无输出修复工具。

## 安装与自检

需要 clang：`xcode-select --install`（未安装开发者工具时）。仓库内是源码与脚本，已编译二进制和 LaunchAgent 在用户目录，不在仓库或 EFI 中。

```bash
bash hdmi-recolor/bootstrap.sh
```

`bootstrap.sh` 编译两个 `.c` 到 `~/automation-workspace/hdmi-recolor` 与 `hdmi-recolor-watch`，复制安装脚本，再运行 `install-hdmi-agent.sh` 写入带 `RunAtLoad`、`KeepAlive`（节流 5 s）的 LaunchAgent 到 `~/Library/LaunchAgents/`，在 Aqua GUI 会话引导并打印状态与日志路径。脚本适用于当前用户登录会话，不需要 sudo。修复兜底也可运行 `~/automation-workspace/修复外接屏泛红.command`（双击或 shell 执行）；重新安装/更新时先读脚本确认行为。

自检命令：

```bash
launchctl print "gui/$(id -u)/com.thinkway.hdmi-recolor"
tail -n 30 ~/automation-workspace/hdmi-recolor.log
```

`launchctl print` 应显示 `state = running`；日志应有当前 boot 的启动轮转后的新记录。若只是手动停止服务，`launchctl bootout "gui/$(id -u)/com.thinkway.hdmi-recolor"`；恢复用 `bash hdmi-recolor/bootstrap.sh`。测试时不要让手动实例与常驻 watcher 同时操作同一块屏，否则可能互相抢事件。

关闭开机自动补修：从 `~/Library/LaunchAgents/com.thinkway.hdmi-recolor.plist` 删除 `EnvironmentVariables`（改前备份为 `com.thinkway.hdmi-recolor.plist.bak-20261229-1508`），再 `launchctl bootout` + `launchctl bootstrap gui/$(id -u)` 重载；注意重跑 `bootstrap.sh` 会覆盖该环境变量并恢复开机自检。

## 源码文件

- `hdmi-recolor-watch.c`：常驻监视器，热插拔/唤醒检测、等待稳定、抑制与单次补修。
- `hdmi-recolor.c`：手动一次性工具及只读预演。
- `bootstrap.sh`：编译并调用安装脚本。
- `install-hdmi-agent.sh`：生成并引导 LaunchAgent。
- `修复外接屏泛红.command`：手动双击兜底。
