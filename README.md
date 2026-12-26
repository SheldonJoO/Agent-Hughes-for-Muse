# Agent Hughes for Muse

> **200 块，圆屏，能跟 AI 说话，形象还会动。**
>
> 中文区第一个能照着做的 Muse Gadget 中文满血固件。🤔

官方那个是旗舰手表芯，成本下不来。
这个只要一块 **微雪 ESP32-S3-Touch-AMOLED-1.75C**（32MB Flash / 8MB PSRAM / 466×466 圆 AMOLED / 双麦 / 扬声器 / BLE 5），约 200 人民币。

刷上本项目的固件，它就变成：

- **界面全中文**，不再是英文菜单
- **按住说话，回复出声**，还能换成你自己的 Fish 克隆声
- **主动消息也出声**，不再只是亮屏给文字
- **短按 talk 键实时通话**，能打断 Muse 说话
- **同步你自己的个人形象**，黑底待机动画（idle + 唤醒 2 段，为 8MB 内存稳定性优化）
- **大陆能连**，代理配置方法写清楚了

硬件不动，只改固件。嘎嘎乱杀。

项目名致敬 Hugh Everett（多世界诠释）——让一个小屏幕里的形象，活出更多可能。

---

## 这项目解决什么

官方 `facebookincubator/muse-gadget-sdk` 的出厂固件是"残血版"：

| 残血点 | 本项目状态 |
|--------|-----------|
| 屏幕 UI 全英文 | ✅ 全量简体中文界面 |
| 中文显示成方框 | ✅ 换小米 MiSans 字体，修好 fallback |
| 按住说话只回文字、没声音 | ✅ TTS 出声（Fish 克隆声优先，云端兜底） |
| 主动消息只亮屏、不出声 | ✅ 主动播报也走 TTS 引擎朗读 |
| 只能用官方合成音 | ✅ 可换自己的 Fish Audio 克隆声（Key/ID 运行时写入，不进固件） |
| 没有实时语音通话 | ✅ 短按 talk 键进通话，软件回音消除支持打断 |
| 个人形象不同步 | ✅ 同步 Muse App 的个人头像 |
| 形象动画实验开关默认不开 | ✅ 同步黑底动画（idle + 唤醒 2 段），192×192 HQ 不降画质 |
| 云端换形象后动画卡死 | ✅ 移植上游恢复机制，通话结束自动恢复动画 |
| 开实时通话后动画饿死 | ✅ 修复 PSRAM 内存准入地板 + 用 2 段小 pack 降低内存抖动（详见 [06](docs/06-动画内存准入修复.md)） |
| 大陆连不上 Muse | 📖 官方已有代理入口，配置方法见 [04-代理配置方法](docs/04-代理配置方法.md) |

## 硬件

**微雪 ESP32-S3-Touch-AMOLED-1.75C**（带 C 的那块，别买错）

32MB Flash / 8MB PSRAM / 466×466 圆 AMOLED / 双麦 / 扬声器 / BLE 5

先说实话：这块板配置不高，动画和流畅度别跟旗舰比。它的杀招是便宜、中文、能照着做。

## 目录结构

```
Agent-Hughes-for-Muse/
├── README.md                       本文件
├── docs/
│   ├── 01-功能与固件.md             功能清单、固件版本、烧录说明
│   ├── 02-中文固件改造.md           中文 UI / MiSans / 云端 TTS 改造点
│   ├── 03-动画动态调整过程.md       白底→黑底、卡死、画质问题的完整排障时间线
│   ├── 04-代理配置方法.md           大陆 HTTP CONNECT / SOCKS5 代理配置与补洞
│   ├── 05-构建与烧录.md             从零编译、打补丁、烧录步骤
│   ├── 06-动画内存准入修复.md       实时通话饿死动画的诊断与修复（RESERVE 门槛）
│   ├── 07-当前可用状态与回退.md     可用组合快照与回退步骤
│   ├── 08-240px语音动画.md          240px 语音动画包与动嘴验证
│   ├── 09-SDKtoken与内存复审.md     SDK token 存储位置与内存占用复审
│   └── 10-分区代理与声音稳定性修复.md  分区重划、代理纠正、TTS 重试（2026-12-26 归档）
├── patches/
│   └── agent-hughes.patch           全部源码改动（基于上游 8e5cc11）
├── configs/
│   └── sdkconfig.muse-waveshare-s3-175c-zh-misans   板级配置 overlay
├── tools/
│   ├── gen_cjk_misans_font.sh       MiSans 字体子集生成脚本
│   └── LICENSE-misans.txt           小米 MiSans 字体许可协议
├── firmware/
│   └── muse-gadget-*.bin            可直接烧录的中文固件（已脱敏，无 SDK token）
└── assets/
    ├── avatar-pack-hq.mav           192×192 黑底动画包（idle+唤醒 2 段，191KB，推荐）
    ├── idle.mp4 / waking.mp4        动画原始片段
    └── avatar-preview-black.png     屏幕实拍预览（黑底、清晰）
```

## 快速开始

1. **只想用**：直接烧 `firmware/` 里的最新 bin 到 1.75C 板（只烧 `0x20000` app 分区，不擦 NVS，配对和 Wi-Fi 会保留）。详细步骤见 [05-构建与烧录](docs/05-构建与烧录.md)。
2. **想改**：clone 官方 `facebookincubator/muse-gadget-sdk`，checkout 到 `8e5cc11`，打上 `patches/agent-hughes.patch`，按 [05](docs/05-构建与烧录.md) 编译。
3. **大陆网络**：先按 [04-代理配置方法](docs/04-代理配置方法.md) 在设备上配好局域网代理，否则连不上 Muse 云端。

### 可选：换成你自己的 Fish Audio 克隆声

固件默认用 Muse 云端合成音，开箱即用。要用自己的声音，通过设备 console（BLE/串口助你连接）写入两项，写在设备 NVS 里：

```
voice.fish.key=<Fish Audio API Key>
voice.fish.ref=<你的 reference_id>
```

两项都写入后，**回复和主动播报**都会用克隆声朗读；清空任一项即回退云端。查询 `voice.fish.key` / `voice.fish.ref` 只回 `set`/`unset`，绝不回显值。详见 [01-功能与固件](docs/01-功能与固件.md)。

### 动画段数与内存的取舍

默认推荐 **2 段**（idle + 唤醒，`assets/avatar-pack-hq.mav`，191KB，192×192 HQ）。这是实测后的选择：这块板 8MB PSRAM 要同时装实时通话、动画解码器和屏幕快照，5 段包（495KB）会让内存在 761KB↔94KB 间剧烈抖动，动画解码器被反复挤掉、卡死。换 2 段后稳定 20fps 连续播放，`admit_why=0`。详见 [06-动画内存准入修复](docs/06-动画内存准入修复.md)。

想要 5 段轮播也可以：用 `esp32/tools/muse/avatar_clips.py` 导出 5 段包并安装，固件里的 `CONFIG_MUSE_AVATAR_CAROUSEL` 会自动在多段包上启用轮播（2 段包下自动关闭）。代价是内存余量变小，建议不同时开实时通话。

## 星标与许可

- 本项目源码改动：Apache-2.0（随上游 Muse Gadget SDK）。
- 小米 MiSans 字体：见 `tools/LICENSE-misans.txt`，按其许可要求 embedded 使用并保留声明。
- 个人形象素材由项目作者授权在本仓库展示，仅作效果演示。
- **SDK token、Wi-Fi 密码、代理账号密码、Fish API Key 与声音 reference_id 都不会出现在仓库任何文件或固件里**，全部运行时写入设备 NVS。SDK token 需自行从 gadgets.muse.ai 获取并烧入设备。

## 致谢

- Meta `facebookincubator/muse-gadget-sdk` 开源固件
- 社区 wupsbr/waveshare-muse-gadget-sdk、muse-gadget-zh-hant 的先行探索
- 小米 MiSans 字体
