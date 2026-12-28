# Personal Script Library

自用脚本合集，目前包含 **2 个 Windows 小工具** 和 **1 个油猴脚本**（均由 AI 辅助编写）。

![Platform](https://img.shields.io/badge/Platform-Windows-blue)
![PowerShell](https://img.shields.io/badge/PowerShell-5.1%20%2F%207.x-5391FE)
![Python](https://img.shields.io/badge/Python-3.13-3776AB)
![Tampermonkey](https://img.shields.io/badge/Tampermonkey-Userscript-orange)

## 目录

- [脚本总览](#脚本总览)
- [仓库结构](#仓库结构)
- [1. Codex 离线中文启用](#1-codex-离线中文启用)
- [2. Wallpaper Engine 壁纸压缩](#2-wallpaper-engine-壁纸压缩)
- [3. B站直播间点赞-API版（油猴）](#3-b站直播间点赞-api版油猴)
- [免责声明](#免责声明)

---

## 脚本总览

| 脚本 | 类型 | 一句话说明 | 直达链接 |
| --- | --- | --- | --- |
| **Codex 离线中文启用** | Batch / Python | 修改本地 LevelDB 缓存，离线开启 Codex Desktop 自带的中文界面 | [进入目录](https://github.com/JingKiOll/Personal-Script-Library/tree/main/Codex%E7%A6%BB%E7%BA%BF%E4%B8%AD%E6%96%87%E5%90%AF%E7%94%A8) |
| **Wallpaper-4Kto1080P.ps1** | PowerShell | 把指定分辨率档位的大体积壁纸视频批量压到目标分辨率，自带校验与回滚 | [查看脚本](Wallpaper-4Kto1080P.ps1) |
| **B站直播间点赞-API版** | Tampermonkey | 直接调用 B 站接口自动点赞，悬浮面板控制，不占鼠标、全屏自动隐藏 | [一键安装](https://raw.githubusercontent.com/JingKiOll/Personal-Script-Library/main/%E6%B2%B9%E7%8C%B4%E8%84%9A%E6%9C%ACtampermonkey/B%E7%AB%99%E7%9B%B4%E6%92%AD%E9%97%B4%E7%82%B9%E8%B5%9E-API%E7%89%88.user.js) · [源码](油猴脚本tampermonkey/B站直播间点赞-API版.user.js) |

> **下载方式提示**
> - **油猴脚本**：确保浏览器已安装 [Tampermonkey](https://www.tampermonkey.net/) 扩展，点击上方「一键安装」即可跳转安装页。
> - **PowerShell 脚本**：点开「查看脚本」→ 右上角 Raw → 右键另存为（保持 UTF-8 编码）。
> - **Codex 中文启用**：该工具由多个文件配合工作，请点击仓库右上角 **Code → Download ZIP** 下载完整压缩包并解压，不要只单独下载 `.bat`。

---

## 仓库结构

```text
Personal-Script-Library/
├── Codex离线中文启用/
│   ├── 启动-激活.bat              # 一键入口（自动建 .venv、装依赖、透传参数）
│   ├── codex_zh_activate.py       # 核心 Python 脚本
│   └── requirements.txt           # 依赖清单（plyvel-next==2.1.2）
├── Wallpaper-4Kto1080P.ps1        # 壁纸视频批量压缩脚本
├── 油猴脚本tampermonkey/
│   └── B站直播间点赞-API版.user.js # B站直播 API 自动点赞（v5.6）
└── README.md
```

---

## 1. Codex 离线中文启用

离线修改 Codex Desktop 的 Local Storage（LevelDB）缓存，开启其内置的 i18n 中文开关，无需修改程序本体文件。

### 功能特性

- **原地写入开关**：查找 Codex 的 Local Storage 缓存，读取/生成 `stable_id`，计算 Statsig 缓存 key 并写入 `enable_i18n=true`
- **自动环境隔离**：`启动-激活.bat` 自动在项目目录创建 `.venv`，安装 `plyvel-next==2.1.2`
- **自动备份**：写入前将原 `leveldb` 目录完整备份为同级 `leveldb.bak.<时间戳>`
- **安全模式**：支持 `--dry-run`（只预览不写入）和 `--verify`（写入后读回校验）

### 环境要求

- Windows
- Python 3.13（64 位），已加入系统 `PATH`
- 已安装 Codex Desktop
- **首次运行需联网**（用于 pip 安装 `plyvel-next`）

### 使用方法

1. **彻底退出 Codex**，包括右下角系统托盘图标。
2. 进入 `Codex离线中文启用` 文件夹，**双击 `启动-激活.bat`**。
3. 完成后重新打开 Codex。若界面仍显示英文，手动进入 `Settings → Language` 选择「**简体中文**」。

<details>
<summary><b>进阶命令行用法（点击展开）</b></summary>

在该目录下打开终端执行（所有参数会直接透传给 Python 脚本）：

```bat
:: 正常激活
启动-激活.bat

:: 只查看会修改什么，不实际写入
启动-激活.bat --dry-run

:: 写入后立即读回并校验开关状态
启动-激活.bat --verify

:: 自动查找失败时，手动指定 leveldb 目录
启动-激活.bat --db "C:\path\to\Local Storage\leveldb"
```

</details>

### 如何恢复英文原版缓存

退出 Codex，删除当前被修改的 `leveldb` 目录，把备份目录 `leveldb.bak.<时间戳>` 重命名回 `leveldb` 即可（或把备份目录里的文件覆盖回原目录）。

> [!WARNING]
> - 这是第三方工具，与 OpenAI 官方无关。
> - 修改客户端远程开关缓存可能涉及服务条款风险，请自行评估后使用。

---

## 2. Wallpaper Engine 壁纸压缩

`Wallpaper-4Kto1080P.ps1` 扫描指定目录（或单个 mp4），把**分辨率精确等于门槛档位、且体积超过门槛**的视频重编码到目标分辨率，用于节省磁盘空间。横竖屏方向保持与原视频一致，不满足条件的文件一律跳过。

### 核心特点

- **精确档位匹配**：提供 `720p` / `1080p` / `2k` / `4k` 四档简写（横竖对调算同一档，如 `1080x1920` 算 `1080p`；`3840x1600` 等非标准分辨率自动忽略）
- **交互式菜单**：启动后先确认/修改参数再扫描，改错了筛选条件会提示重新扫描，不会拿旧列表乱压
- **四步安全机制**：安检 → 转码 → 整段解码校验 + 分辨率复查 → 备份替换（失败自动回滚，原文件不会被破坏）
- **兼容处理**：自动绕过 npm 生成的 `.ps1` 包装脚本直接调用底层 `ffmpeg`/`ffprobe`，兼容 PowerShell 5.1 与 7.x

### 环境要求

- Windows PowerShell 5.1 或 PowerShell 7.x
- 已安装 `ffmpeg` / `ffprobe` 并加入 `PATH`
- **建议运行前先退出 Wallpaper Engine 和 Steam**（避免 mp4 被占用导致替换失败；失败时原文件也是安全的，只是白转一遍）

### 快速开始

在脚本所在目录打开 PowerShell / pwsh：

```powershell
# PowerShell 7 (推荐)
pwsh -NoProfile -ExecutionPolicy Bypass -File .\Wallpaper-4Kto1080P.ps1 -Root "D:\你的壁纸目录"

# Windows PowerShell 5.1
powershell -ExecutionPolicy Bypass -File .\Wallpaper-4Kto1080P.ps1 -Root "D:\你的壁纸目录"
```

> **注意 `-Root` 参数**：不传时默认扫描 `D:\Games Launcher\Steam\steamapps\workshop\content\431960`（Steam 创意工坊目录）。请根据你的实际壁纸路径传入 `-Root`，支持目录或单个 `.mp4` 文件。

启动后进入交互主菜单：

```text
1  扫描   —— 按当前条件找出候选文件（只生成列表，不动文件）
2  处理   —— 转码已扫描出的候选文件（未扫描或条件已改动会拒绝执行）
3  改设置 —— 调整目标分辨率、门槛档位、体积、线程、CRF 等
9  退出
```

<details>
<summary><b>命令行参数表（点击展开）</b></summary>

| 参数 | 说明 | 默认值 |
| --- | --- | --- |
| `-Root` | 要扫描的目录或单个 mp4 路径 | Steam 工坊 `431960` 目录（见上方提示） |
| `-Target` | 目标分辨率：`720p` / `1080p` / `2k` / `4k` | `1080p` |
| `-Threshold` | 门槛档位（只处理精确等于该档位的视频） | `4k` |
| `-MinSizeMB` | 体积门槛（MB），大于该值才处理 | `20` |
| `-Threads` | 编码线程数（1 ~ 8） | `2` |
| `-Preset` | x264 编码预设（`ultrafast` ~ `veryslow`） | `medium` |
| `-CRF` | 视频质量 0~51，越小越清晰（壁纸建议 18~23） | `20` |
| `-AudioBitrate` | 音频码率 32~320 kbps | `192` |

</details>

### 单个文件的处理流程与日志

1. **安检**：检查体积、是否有残留 `.bak`、`ffprobe` 读取的分辨率是否精确匹配门槛档位。
2. **转码**：ffmpeg 缩放到目标档位框内，保持横竖方向，宽高取偶数（x264 要求）。
3. **验货**：整段解码一遍确认无损坏，再用 `ffprobe` 复查分辨率确实达标。
4. **替换**：原件改名为 `.bak` → 新文件改为原名 → 删除 `.bak`；若改名失败自动把 `.bak` 还原。

- **日志位置**：脚本同目录下的 `wallpaper-4kto1080p.log`（追加写入）。
- **中断恢复**：若 Ctrl+C 中断留下 `.bak`，把它改回 `.mp4` 即可恢复原件；`.wp_*.tmp.mp4` 是临时文件，确认任务已结束后可直接删除。Steam 工坊文件也可通过「验证游戏文件完整性」恢复。

---

## 3. B站直播间点赞-API版（油猴）

不模拟鼠标点击按钮，而是直接请求 B 站点赞接口（`likeReportV3`），在直播间页面挂一个悬浮小面板控制开关。

- **运行环境**：浏览器 Tampermonkey 扩展 + 已登录的 B 站账号
- **适用页面**：`https://live.bilibili.com/*`（含把播放器套在 iframe 里的活动页面）
- **当前版本**：v5.6（仓库文件名 `B站直播间点赞-API版.user.js`）

### 安装

1. 安装并启用 Tampermonkey 扩展，确保已登录 B 站网页版。
2. 点击 [**一键安装脚本**](https://raw.githubusercontent.com/JingKiOll/Personal-Script-Library/main/%E6%B2%B9%E7%8C%B4%E8%84%9A%E6%9C%ACtampermonkey/B%E7%AB%99%E7%9B%B4%E6%92%AD%E9%97%B4%E7%82%B9%E8%B5%9E-API%E7%89%88.user.js)。
3. 打开任意直播间（网址需带数字房间号，如 `https://live.bilibili.com/xxxxxxx`），稍等 1~2 秒出现悬浮按钮。

### 面板交互说明

| 操作 | 效果 |
| --- | --- |
| **点击按钮主体** | 开始 / 停止自动点赞（粉色 🤍 = 停止，蓝色 ❤️ = 运行中） |
| **点击右侧数字角标** | 弹窗确认后将本次累计计数归零 |
| **进入全屏（原生全屏 / B站网页全屏）** | 面板自动隐藏，退出全屏恢复显示 |

### 规则与自定义

- **默认节奏**：每 2 秒请求 1 次点赞；单页累计成功达到 **300 次**自动停止。
- **计数规则**：纯内存计数，不写 `localStorage`。停止再开不清零，刷新网页归零。
- **防重复面板**：通过顶层窗口占用锁保证一页只有一个面板；自动贴在点赞按钮那一行上方，并避开弹幕输入框。
- **改参数**：用 Tampermonkey 编辑器打开脚本，找到顶部的常量区修改保存即可：

  ```javascript
  const LIKE_INTERVAL = 2000;       // 点赞间隔（毫秒）
  const MAX_CLICKS    = 300;        // 单页最大点赞次数上限
  // ↓↓↓ 脚本内「可手动修改区」↓↓
  const FIXED_BOTTOM = 30;          // 固定位置时距底距离
  const FIXED_RIGHT  = 30;          // 固定位置时距右距离
  const AUTO_POSITION = true;       // true=贴在点赞行上方；false=用上面的固定位置
  const SHOW_TEST_BTN = false;      // 是否显示「测1次」调试按钮（失败排查时可开）
  const HIDE_ON_FULLSCREEN = true;  // 全屏时是否自动隐藏面板
  ```

> [!TIP]
> 如果开启后一直不涨计数，可先把 `SHOW_TEST_BTN` 改为 `true`，点击面板上的「测1次」，再按 F12 打开浏览器控制台（Console）筛选 `[点赞]` 查看接口返回的错误原因（如未登录、Cookie 失效或触发风控）。

> [!WARNING]
> 频繁调用接口存在触发 B 站风控或违反平台规则的风险，请合理设置间隔，后果自负。

---

## 免责声明

本仓库所有脚本均为个人自用分享，按「原样」提供，不保证适用于所有环境或版本。修改客户端缓存、重编码本地文件、调用第三方平台接口均可能带来不可预期的后果，使用前请自行评估风险并做好必要备份。
