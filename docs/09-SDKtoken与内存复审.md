# 09 · SDK token 写入、配对打通、闪烁与内存复审

日期：2026-12-26
设备：Waveshare ESP32-S3-Touch-AMOLED-1.75C（`gadget-12116c`）

---

## 一、SDK token：写进去了

用户给了 `mgst_…` 格式的 SDK token，固件的写入命令是 `>sdk_token=<token>`（明文已脱敏，凭据只运行时写设备 NVS）：

```
>mgst_<REDACTED>
```

格式校验（`main/identity.c:205` `identity_sdk_token_valid`）：
- 长度 48、前缀 `mgst_`、字符集 `[A-Za-z0-9_-]`、末位校验字符 ∈ `AEIMQUYcgkosw048` ✅

写入后设备自动重启（`identity_set_sdk_token` → `muse_restart_soon(MUSE_RESTART_SETUP)`）。
banner 确认固件已识别（只报长度与 SHA-256 前 8 位，不报明文）：

```
link.app:   SDK token:  48 chars, sha256 <REDACTED>
```

**token 的作用**：`link_pairing_init(..., identity_sdk_token())` 把它带上配对确认，
配对日志会明说：

```
link.pairing: pairing_confirmed carries the SDK token (48 chars, sha256 <REDACTED>)
```

**token 不能替代手机配对**：device credentials（access/refresh token）由云端在配对
确认后签发，必须走 BLE + Muse App。写完 SDK token 后设备仍显示
`no device credentials in NVS, waiting for BLE provision` —— 这是对的，不是 bug。

---

## 二、配对打通后的完整链路（此前从未验证过）

SDK token 写好后，设备与手机 App 建立 BLE 连接并完成配对：

```
setup stage: confirm -> confirmed
link.pairing: pairing_confirmed carries the SDK token
link.ble: RX action: pairing_encrypted / wifi_scan
```

随后云端链路全通：

```
setup=done wifi=up ws=up raw=up ble=off
link.avatar: ready 320x320; ms=3787 peak=309092
muse_voice: reply audio after 5.85s
muse_voice: muse reply: 4.00s of audio, 9.83s total
```

**状态机实测**（真实语音回合，`>ptt=1` / `>ptt=0`）：

```
t= 0.2  mode=1 clip=0   IDLE
t=15.3  mode=2 clip=0   LISTENING   录音中
t=19.6  mode=3 clip=6   THINKING → talking
t=21.6  mode=4 clip=6   SPEAKING  → talking
t=28.3  mode=4 clip=0   回到 idle
t=28.6  mode=1 clip=0   IDLE
```

**语音动画在真实云端回合里确实被触发**，不再是 bench 命令。

---

## 三、三个问题的根因

### 3.1 回复没有声音 —— 根因：Fish TTS 没配 key，且云端 TTS 在这个 SDK 里没实现

日志证据：**每一帧 TTS 都是 `-100.0 dBFS`**

```
muse_voice: tts frame 1: -100.0 dBFS (max -100.0)
muse_voice: tts level summary: 232 frames, peak -100.0 dBFS, avg -100.0 dBFS
```

这不是「声音小」，是**全零静音**（PCM 全 0）。

代码路径审完了：

1. `start_tts()` → `tts_speak(i)` → `s_tts.load()->start(text)`
2. `s_tts` 唯一注册者是 `muse_tts_fish.c`（`muse_tts_fish_register()`，
   `muse_chat_session.cpp:4973`）—— **Fish Audio provider**
3. Fish 没 key → `fish_start` 失败 → `tts_speak` 返回 false → 走 `pace_shown()` →
   `s_turn.silent = true` → `pace_silently()` 往输出流灌 256 字节零 →
   **播放出 4.62 s 的静音，长度和真语音一模一样**

**`CONFIG_MUSE_TTS_FROM_CLOUD=1` 不是云端 TTS。** 它的 Kconfig 原文：

> *Keeps proactive/voice replies queued for speech even when streamed text is empty,
> so a registered TTS provider (Fish Audio) can speak them; with no provider set,
> captions are paced in silence.*

它只是让回复**别被丢掉**（`output_modality: "voice"` 让云端回语音风格的文字），
真正发声仍然靠 Fish provider。

**进一步确认云端 TTS 未实现**：`K_TTS` 流类型在整个 `muse_chat_session.cpp` 里
只有「处理」代码，**没有任何 `open_stream(K_TTS, ...)` 调用**：

| K_TTS 出现位置 | 作用 |
|---|---|
| 278 | 枚举定义 |
| 284 | `msg` 字段注释 |
| 1624 | `turn_reset_streams()` 清理 |
| 3859 | `stream_data()` 收数据 |
| 3921 | `stream_end()` |

`mark(M_TTS)` 这个标记点**一次都没被调用**。全 SDK 的 HTTP 端点只有
`/chat/subscribe`、`/chat/stream`、`/widgets/state` —— 没有取 MP3 的端点。

**结论：这台设备要出声，唯一路径是配 Fish Audio key**：

```
>voice.fish.key=<Fish API Key>
>voice.fish.ref=<reference_id>
```

两个都存 NVS，查询不回显密钥。

### 3.2 回复时屏幕一直闪 —— 两个原因，都已修

**原因一：mode 在 SPEAKING 和 IDLE 之间反复跳。**

`muse_ui.c` 里这一行：

```c
.mode = mode == MUSE_MODE_SPEAKING && muse_voice_reply_waiting() ? MUSE_MODE_IDLE : mode,
```

`reply_waiting` 在**音频缓冲排空时**就置 true（两段消息之间的间隙），
于是：缓冲空 → mode 降 IDLE → clip 从 talking 掉回 idle → 下一块音频到 → 又回 SPEAKING。
整个回复期间这个翻转在持续发生，画面就是一顿一顿。

**修法**：mode 由语音任务单点管理。

- `muse_ui.c`：不再二次改写，`.mode = mode`
- `muse_voice.c`：`chat_reply()` 结束时显式 `set_mode(MUSE_MODE_IDLE)`
  （原来回复结束后 mode 停在 SPEAKING，UI 那句降级其实是在兜底）

**原因二：解码器每圈循环重开。**

`muse_avatar_motion.c` 原来在 clip 循环边界：

```c
if(frame==pack.clip[clip].frames) {
    if(!pack.clip[clip].loop) {atomic_store(&s_want,MUSE_CLIP_IDLE);continue;}
    muse_vdec_close(dec);dec=NULL;continue;   // ← 每圈 alloc+free 224 KB
}
```

每个 clip 都以 IDR 开头，不需要跨圈预测参考帧，**解码器根本不必重开**。
每圈重开的后果：
- PSRAM 反复 alloc/free 224 KB → **堆碎片化**，账面空闲比实际持有的还低
- 新解码器预热期间画面停更 → 用户看到的卡顿

**修法**：同 clip 内循环只重置游标，解码器留着。

### 3.3 内存还是紧 —— 完整实测账

用差分法（`avatar.motion=0/1`、`avatar.source=builtin/personal`）实测：

| 组件 | 占用 | 依据 |
|---|---|---|
| 动画（240px） | **475–487 K** | 关掉动画后 PSRAM 上升 487 K |
| 云端静图（320×320） | **212 K** | 切 builtin 后上升 212 K |
| 回复期间语音/会话路径 | **~340 K** | 回复时 PSRAM 从 1059 K 掉到 694 K |
| 动画解码器（tinyh264, mbs=17×17=289, refs=1） | 224 K | `dec_bytes(2, 289, 289)` |
| 帧缓冲 240×240×2 × 2 帧 | 225 K | published + pending |
| scratch（MUSE_AVATAR_FRAME_MAX） | 32 K | |
| 会话 SCRATCH × 5（WS 传输帧重组） | 320 K | `SCRATCH=64K`，帧上限 65535，砍不动 |
| 会话 MP3_BUF / IN / OUT | 222 K | compact 模式已开 |

**240px 的理论值 481 K 与实测 487 K 吻合**，账目是准的。

**修复效果**：

| 指标 | 修复前 | 修复后 | 变化 |
|---|---|---|---|
| 稳态 PSRAM 空闲 | 758 K | **1059 K** | +300 K |
| `peak_decode_us` | 3,865,012 | **693,316** | −82% |
| `late_frames` | 1278 | **72** | −94% |
| `skipped_frames` | 83 | **9** | −89% |

**剩余风险**：回复期间 PSRAM 最低 **222 K**。动画 475 K + 语音会话 340 K 同时在场。
这是 4 MB PSRAM 装 240px 动画的固有代价，不是 bug。

**若要更多余量**，按性价比排序：

1. **降到 192px**：动画 487 K → 329 K，**省 158 K**（用户明确要求 240px，未擅自改）
2. **帧缓冲池化**（复用而非每帧 malloc/free）：省 ~115 K 峰值 + 消除碎片
3. **回复期间让动画 yield**：已有 `muse_avatar_motion_yield()` 机制，
   但 talking 必须播，不能全停

---

## 四、本轮改动清单

| 文件 | 改动 |
|---|---|
| `components/muse/muse_ui.c` | pose.mode 不再被 `reply_waiting` 降级 |
| `components/muse/muse_voice.c` | `chat_reply()` 结束显式 `set_mode(MUSE_MODE_IDLE)`；加 `set_mode` 前置声明 |
| `components/muse/muse_avatar_motion.c` | clip 循环不再 close/reopen 解码器；`cursor=0;frame=0;due=0` |
| `build_with_avatar_pack.py` | 重编列表加入 `muse_ui.c`、`muse_voice.c`（此前漏编，改动不生效） |

固件：`muse-gadget-240px-修复闪烁-省内存-202612261200.bin`（4067328 B）

---

## 五、仍未修复 / 待办

- **回复没有声音** —— 待用户提供 Fish Audio API key + reference_id
- 回复期间 PSRAM 最低 222 K（余量偏薄，见上表三条优化路径）
- `dec_us: 77436` —— 240×240 的 YUV→RGB565 是纯 C 逐像素循环，77 ms/帧
  吃掉 12fps 帧预算（83 ms）的 93%。SIMD 化可大幅降低
- #42 主动播报待验收
- 「配对即清空一切」未做自动恢复
- 误建的 fork `SheldonJoO/muse-gadget-sdk` 需用户手动删（助手 403 无权限）
- `HushesMuseMiband` 按用户要求暂停中
