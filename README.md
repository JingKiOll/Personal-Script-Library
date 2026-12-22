# Personal Script Library

自用脚本合集，目前包含两个 Windows 小工具(都是AI做的)：

- 离线启用 Codex Desktop 自带中文语言包
- 批量压缩 Wallpaper Engine 的高分辨率壁纸视频

## 脚本列表

| 脚本 | 类型 | 功能说明 |
|---|---|---|
| `Codex离线中文启用/启动-激活.bat` | Batch/Python | bat会自动创建项目内 `.venv`，安装 `plyvel-next==2.1.2`，然后运行 Python 脚本。脚本会查找 Codex 的 Local Storage 缓存，读取/生成 `stable_id`，计算 Statsig 缓存 key，在已有 evaluation 上原地写入 `enable_i18n=true`，写前自动备份。支持 `--dry-run` 和 `--verify`。 |
| `Wallpaper-4Kto1080P.ps1` | PowerShell | 扫描指定目录或单个 mp4，把“分辨率精确等于门槛档位且体积超过门槛”的视频重编码到目标分辨率，保持横竖方向。带安检、转码、解码校验、分辨率复查和失败回滚。 |

## 使用方法

### 1. Codex 离线中文启用

**环境要求**

- Windows
- Python 3.13 64 位，并已加入 PATH
- 已安装 Codex Desktop
- 首次运行需要联网安装 `plyvel-next==2.1.2`

**正常激活**

先彻底退出 Codex，包括托盘图标，然后进入 `Codex离线中文启用` 目录，双击 `启动-激活.bat`，或执行：

```bat
启动-激活.bat
```

首次运行会自动创建 `.venv` 并安装依赖。

**只看会写什么，不实际写入**

```bat
启动-激活.bat --dry-run
```

**写入后读回校验**

```bat
启动-激活.bat --verify
```

**手动指定 leveldb 目录**

```bat
启动-激活.bat --db "C:\path\to\Local Storage\leveldb"
```

**恢复**

脚本会在写入前把缓存目录备份到同级：

```text
leveldb.bak.<时间戳>
```

退出 Codex 后，把备份目录里的文件覆盖回原 `leveldb` 目录即可。

**注意**

- 这是第三方工具，与 OpenAI 无关。
- 修改客户端远程开关缓存可能不符合服务条款，请自行评估风险。
- 如果界面仍是英文，请在 Codex 的 `Settings -> Language` 中选择「简体中文」。

---

### 2. Wallpaper-4Kto1080P.ps1

**环境要求**

- Windows PowerShell 5.1 或 PowerShell 7.x
- 已安装 `ffmpeg` / `ffprobe` 并加入 PATH
- 建议先退出 Wallpaper Engine (我用的时候系统托盘里没关)，避免 mp4 文件被占用

**基本运行**

- 我是直接在脚本目录下打开pwsh然后./Wallpaper-4Kto1080P.ps1。

```powershell
pwsh -NoProfile -ExecutionPolicy Bypass -File .\Wallpaper-4Kto1080P.ps1 -Root "D:\你的壁纸目录" -Target 1080p -Threshold 4k -MinSizeMB 20
```

如果用 Windows PowerShell 5.1：

```powershell
powershell -ExecutionPolicy Bypass -File .\Wallpaper-4Kto1080P.ps1 -Root "D:\你的壁纸目录"
```

**交互菜单**

启动后不会立即扫描，先进入菜单：

```text
1 扫描   —— 找出符合条件的视频
2 处理   —— 转码已扫描出的候选文件
3 改设置 —— 调整目标分辨率、门槛、体积、线程、CRF 等
9 退出
```

**常用参数**

| 参数 | 说明 | 默认值 |
|---|---|---|
| `-Root` | 要扫描的目录或单个 mp4 | 脚本内默认路径 |
| `-Target` | 目标分辨率：`720p` / `1080p` / `2k` / `4k` | `1080p` |
| `-Threshold` | 只处理该精确档位 | `4k` |
| `-MinSizeMB` | 体积门槛，单位 MB | `20` |
| `-Threads` | 编码线程数，1~8 | `2` |
| `-Preset` | x264 预设 | `medium` |
| `-CRF` | 视频质量，0~51，越小越清晰 | `20` |
| `-AudioBitrate` | 音频码率，32~320 kbps | `192` |

**处理流程**

1. 检查体积、残留 `.bak`、分辨率是否精确匹配门槛档位
2. 使用 ffmpeg 缩放到目标分辨率，并保持原视频横竖方向
3. 整段解码校验，并用 ffprobe 复查分辨率
4. 原件改名为 `.bak`，新文件顶上，成功后删除 `.bak`
5. 任一步失败则回滚，原文件保持原样

**日志与恢复**

脚本会在同目录生成：

```text
wallpaper-4kto1080p.log
```

如果中断后留下 `.bak`，把 `.bak` 改回 `.mp4` 即可恢复原件；`.wp_*.tmp.mp4` 是临时文件，确认失败后可直接删除。
