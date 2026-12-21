#requires -Version 5.1
<#
===============================================================================
 Wallpaper-4Kto1080P.ps1 —— 壁纸批量降到指定分辨率（交互菜单版）
===============================================================================

【作用】
  扫描你指定的目录或单个 mp4，把分辨率「正好等于门槛档位」且体积超过门槛的
  视频重新编码到目标档位（保持原视频横竖方向），以节省磁盘空间。
  不满足条件的一律跳过，绝不改动原文件。

【分辨率用简写，不用输 2560x1440 这种（避免宽高弄反）】
  720p  = 1280 x 720
  1080p = 1920 x 1080
  2k    = 2560 x 1440
  4k    = 3840 x 2160
  横竖屏跟随原视频：判断和缩放都按原视频方向，横竖对调也算同一档
  （例如 1080x1920 也算 1080p）。
  门槛是「精确档位」：指定 2k 就只处理 2k，不会连 4k 一起处理。
  非标准分辨率（如 3840x1600）不匹配任何档位，会被跳过（本版忽略）。

【交互流程】
  启动只做检查，不扫描，直接进主菜单。每一步/每个选项：
    1 扫描   —— 按当前设置扫一次，列出符合条件的文件（只显示文件名 + 大小，
                 不带路径）。生成候选列表。
    2 处理   —— 处理已扫描的候选；没扫描过 / 设置已改动，会拒绝并提示先扫描；
                 处理完回主菜单但不重新扫描。
    3 改设置 —— 进设置菜单改参数，退出后「按需」才让旧候选过期。
    9 退出
  主菜单每次都会先显示当前设置和候选状态，再等你输入。

【状态标记（避免"扫完才改设置"的矛盾）】
  - 已扫描：有没有生成过候选列表。
  - 过期(dirty)：改了门槛分辨率或体积门槛后，旧候选不再可信。
  处理前检查：没扫描 -> 请先扫描；已过期 -> 请重新扫描；都 OK 才处理。
  改设置时只改目标分辨率/线程/预设/CRF/音频码率，不会让候选过期（这些不影响筛选）。

【设置菜单（主菜单选 3）】
  1 目标分辨率   2 门槛分辨率   3 文件体积门槛   4 线程数
  5 编码预设     6 CRF          7 音频码率       0 返回主菜单
  所有输入都防呆：分辨率只认 720p/1080p/2k/4k；数值必须是范围内的整数
  （像 180.16 这种带小数的会判非法、要求重输）；预设只能从列表里选；
  菜单只能输有效编号。直接回车 = 保持当前值。

【命令行参数（不进设置菜单，只在这里传入或用默认值）】
  -Root          目录或单个 mp4 文件。默认 D:\Games Launcher\Steam\steamapps\workshop\content\431960
                 只扫你指定的这里，不再扫默认路径。
  -Target        目标分辨率 720p/1080p/2k/4k，默认 1080p
  -Threshold     门槛分辨率 720p/1080p/2k/4k，默认 4k
  -MinSizeMB     文件体积门槛(MB)，默认 20
  -Threads       编码线程 1~8，默认 2
  -Preset        编码预设，默认 medium
  -CRF           0~51，默认 20（越小越清晰但越大，壁纸建议 18~23）
  -AudioBitrate  音频码率 32~320 kbps，默认 192

【处理流程（每个候选文件）】
  安检：体积达标 -> 无残留 .bak -> ffprobe 读得到分辨率 -> 分辨率精确等于门槛档位
  转码：缩到目标档位的框内，保持原视频横竖方向，宽高取偶数（x264 要求）
  验货：整段解码一遍 + ffprobe 复查分辨率确实降到了目标框内
  替换：原件改名 .bak -> 新件改名顶上 -> 删除 .bak
        第二步失败则把 .bak 改回原名（回滚），保证不会两头落空
  任何一步失败或跳过，原文件都保持原样，不会被破坏。

【运行前必做】
  1. 先退出 Wallpaper Engine 和 Steam，否则 mp4 可能被占用导致改名失败
     （失败时原文件是安全的，只是白转一遍）。
  2. 确认 ffmpeg / ffprobe 已安装且在 PATH 中；脚本启动时会检查，缺了直接退出。
  3. 目录不是默认路径就用 -Root "你的目录"；只查单个文件就 -Root "文件.mp4"。

【怎么运行】
  pwsh -NoProfile -ExecutionPolicy Bypass -File "D:\WorkSpaceOfBuddy\脚本编写\Wallpaper-4Kto1080P.ps1"
  若执行策略不拦截，也可以直接：
  & "D:\WorkSpaceOfBuddy\脚本编写\Wallpaper-4Kto1080P.ps1"

【环境兼容性】
  - 兼容 Windows PowerShell 5.1 与 PowerShell 7.x。
  - 本文件保存为 UTF-8 带 BOM：PS5.1 必须靠 BOM 才能正确读取中文，
    否则中文提示会乱码。改动本文件后请保持 BOM。
  - PS 7.4+ 的 $PSNativeCommandUseErrorActionPreference 会把 ffmpeg 写入
    stderr 的信息当成终止错误。脚本内已设为 $false，成功失败统一用
    $LASTEXITCODE 判断；该设置只在脚本内生效，不改你的全局配置。

【关于本机 ffprobe / ffmpeg】
  本机这两个命令可能是 npm 生成的 .ps1 包装脚本，在 pwsh 7.7 下转发 $args
  给底层 exe 时输出会丢失，导致 ffprobe 返回空、所有文件被误判。
  脚本开头用 Resolve-Binary 绕过包装脚本，直接定位到底层 exe；换机器或换
  安装方式时该函数会自动判断：不是 .ps1 包装就用 PATH 里的命令。

【日志】
  脚本同目录的 wallpaper-4kto1080p.log（追加写入），出问题先看它。

【出问题怎么办】
  - 这些是 Steam 创意工坊文件，原件可用 Steam 的"校验文件完整性"恢复，
    所以脚本不自己留备份。壁纸转坏就在 Steam 里校验工坊文件完整性。
  - Ctrl+C 中断：唯一风险窗口是"两步换文件"的两行改名之间。在该壁纸目录
    找 .bak 或 .wp_*.tmp.mp4（随机名临时文件）：前者改回 .mp4 恢复原件，
    后者直接删即可；若回滚失败请保留 .bak 供手动恢复。
  - 日志关键词："无法读取分辨率 / 转换失败 / 解码校验失败 / 临时文件校验失败 /
    备份原文件失败 / 替换失败 / 备份删除失败"，都写着原文件是否已动。
#>
[CmdletBinding()]
param(
    # 目录或单个文件：只扫这里，默认路径不再额外扫描
    [string]$Root = "D:\Games Launcher\Steam\steamapps\workshop\content\431960",

    [ValidateSet('720p','1080p','2k','4k')]
    [string]$Target = '1080p',

    [ValidateSet('720p','1080p','2k','4k')]
    [string]$Threshold = '4k',

    [ValidateRange(1, 100000)]
    [int]$MinSizeMB = 20,

    [ValidateRange(1, 8)]
    [int]$Threads = 2,

    [ValidateSet('ultrafast','superfast','veryfast','faster','fast','medium','slow','slower','veryslow')]
    [string]$Preset = 'medium',

    [ValidateRange(0, 51)]
    [int]$CRF = 20,

    [ValidateRange(32, 320)]
    [int]$AudioBitrate = 192
)

Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'
$PSNativeCommandUseErrorActionPreference = $false

# ---------- 分辨率档位表：Long=长边, Short=短边 ----------
$script:Tiers = @{
    '720p'  = @{ Long = 1280; Short = 720  }
    '1080p' = @{ Long = 1920; Short = 1080 }
    '2k'    = @{ Long = 2560; Short = 1440 }
    '4k'    = @{ Long = 3840; Short = 2160 }
}
$script:Presets = @('ultrafast','superfast','veryfast','faster','fast','medium','slow','slower','veryslow')

# ---------- 可变设置（命令行只是初始值，菜单可改） ----------
$script:settings = @{
    Target       = $Target
    Threshold    = $Threshold
    MinSizeMB    = $MinSizeMB
    Threads      = $Threads
    Preset       = $Preset
    CRF          = $CRF
    AudioBitrate = $AudioBitrate
}
$script:Root       = $Root
$script:candidates = @()
$script:scanned    = $false
$script:dirty      = $false

# ---------- 工具定位：绕过 npm 的 .ps1 包装脚本，直接找底层 exe ----------
function Resolve-Binary {
    param([string]$Name, [string]$RelativeExe)
    $cmd = Get-Command $Name -ErrorAction SilentlyContinue
    if (-not $cmd) { throw "未找到 $Name，请先安装并加入 PATH" }
    if ($cmd.CommandType -eq 'ExternalScript') {
        $candidate = Join-Path (Split-Path $cmd.Source -Parent) $RelativeExe
        if (Test-Path -LiteralPath $candidate) { return $candidate }
    }
    return $cmd.Source
}
$script:ffmpegCmd  = Resolve-Binary 'ffmpeg'  'node_modules\ffmpeg.cmd\ffmpeg\bin\ffmpeg.exe'
$script:ffprobeCmd = Resolve-Binary 'ffprobe' 'node_modules\ffmpeg.cmd\ffmpeg\bin\ffprobe.exe'
Write-Host "使用 ffmpeg : $($script:ffmpegCmd)"  -ForegroundColor DarkGray
Write-Host "使用 ffprobe: $($script:ffprobeCmd)" -ForegroundColor DarkGray

if (-not (Test-Path -LiteralPath $script:Root)) { throw "目录或文件不存在: $($script:Root)" }

$logDir = if ($PSScriptRoot) { $PSScriptRoot } else { (Get-Location).Path }
$script:transcriptStarted = $false
try {
    Start-Transcript -Path (Join-Path $logDir 'wallpaper-4kto1080p.log') -Append -ErrorAction Stop | Out-Null
    $script:transcriptStarted = $true
} catch {
    Write-Warning "日志启动失败，本次不记录日志：$($_.Exception.Message)"
}

# ---------- 分辨率档位精确匹配（横竖对调都算） ----------
function Test-TierMatch {
    param([int]$W, [int]$H, [hashtable]$Tier)
    $L = $Tier.Long; $S = $Tier.Short
    return (($W -eq $L -and $H -eq $S) -or ($W -eq $S -and $H -eq $L))
}

# ---------- 缩放框：横屏 LxS，竖屏 SxL（跟随原视频方向） ----------
function Get-ScaleBox {
    param([int]$W, [int]$H, [hashtable]$Tier)
    if ($W -ge $H) { return @($Tier.Long, $Tier.Short) }   # 横屏
    return @($Tier.Short, $Tier.Long)                      # 竖屏
}

# ---------- 防呆输入 ----------
function Read-Menu {
    param([string]$Prompt, [string[]]$Valid)
    while ($true) {
        $v = (Read-Host $Prompt).Trim()
        if ($v -in $Valid) { return $v }
        Write-Host "  无效选择，请输入 $($Valid -join '/')。" -ForegroundColor Yellow
    }
}
function Read-Confirm {
    param([string]$Prompt)
    while ($true) {
        $v = (Read-Host "$Prompt [y/n]").Trim().ToLower()
        if ($v -eq 'y') { return $true }
        if ($v -eq 'n') { return $false }
        Write-Host "  无效输入，请输入 y（同意）或 n（取消）。" -ForegroundColor Yellow
    }
}
function Read-Tier {
    param([string]$Prompt, [string]$Current)
    while ($true) {
        $v = (Read-Host "$Prompt (当前: $Current)").Trim().ToLower() -replace '\s',''
        if ([string]::IsNullOrWhiteSpace($v)) { return $Current }
        if ($script:Tiers.ContainsKey($v)) { return $v }
        Write-Host "  无效：只接受 720p / 1080p / 2k / 4k。" -ForegroundColor Yellow
    }
}
function Read-IntInRange {
    param([string]$Prompt, [int]$Min, [int]$Max, [int]$Current)
    while ($true) {
        $v = (Read-Host "$Prompt (当前: $Current; 范围 $Min~$Max)").Trim()
        if ([string]::IsNullOrWhiteSpace($v)) { return $Current }
        $n = 0
        if ([int]::TryParse($v, [ref]$n) -and $n -ge $Min -and $n -le $Max) { return $n }
        Write-Host "  无效：请输入 $Min~$Max 之间的整数（不要带小数）。" -ForegroundColor Yellow
    }
}
function Read-Preset {
    param([string]$Current)
    while ($true) {
        $v = (Read-Host "编码预设 (当前: $Current; 可选 $($script:Presets -join '/'))").Trim().ToLower()
        if ([string]::IsNullOrWhiteSpace($v)) { return $Current }
        if ($v -in $script:Presets) { return $v }
        Write-Host "  无效：请从列表里选一个预设名。" -ForegroundColor Yellow
    }
}

# ---------- 显示 ----------
function Show-Settings {
    $s = $script:settings
    Write-Host ""
    Write-Host "========== 当前设置 ==========" -ForegroundColor Green
    Write-Host ("  目标分辨率  : {0}" -f $s.Target)
    Write-Host ("  门槛分辨率  : {0} (仅处理此档)" -f $s.Threshold)
    Write-Host ("  文件体积门槛: {0} MB" -f $s.MinSizeMB)
    Write-Host ("  线程数      : {0}" -f $s.Threads)
    Write-Host ("  编码预设    : {0}" -f $s.Preset)
    Write-Host ("  CRF         : {0}" -f $s.CRF)
    Write-Host ("  音频码率    : {0} kbps" -f $s.AudioBitrate)
    Write-Host ("  路径/文件   : {0}" -f $script:Root)
}
function Show-Candidates {
    Write-Host ""
    if (-not $script:scanned) {
        Write-Host "候选列表：尚未扫描" -ForegroundColor DarkGray
        return
    }
    $tag = if ($script:dirty) { "（设置已改，结果可能过期，请重新扫描）" } else { "" }
    $color = if ($script:dirty) { 'Yellow' } else { 'DarkGray' }
    Write-Host "候选列表：$($script:candidates.Count) 个 $tag" -ForegroundColor $color
    $i = 0
    foreach ($c in $script:candidates) {
        $i++
        Write-Host ("  {0,2}. {1}  ({2} MB)" -f $i, $c.Name, [math]::Round($c.Length / 1MB, 1))
    }
}

# ---------- 扫描 ----------
function Invoke-Scan {
    Write-Host ""
    Write-Host "正在扫描..." -ForegroundColor DarkGray
    $list = @()
    if (Test-Path -LiteralPath $script:Root -PathType Leaf) {
        $files = @(Get-Item -LiteralPath $script:Root)
    } else {
        $files = @(Get-ChildItem -LiteralPath $script:Root -Recurse -File -Filter *.mp4)
    }
    $tier = $script:Tiers[$script:settings.Threshold]
    foreach ($f in $files) {
        if ($f.Extension -ine '.mp4') { continue }
        if ($f.Length / 1MB -le $script:settings.MinSizeMB) { continue }
        $bak = "$($f.FullName).bak"
        if (Test-Path -LiteralPath $bak) { continue }
        $dims = & $script:ffprobeCmd -v error -select_streams v:0 -show_entries stream=width,height -of csv=p=0 "$($f.FullName)"
        if (-not $dims) { continue }
        $line = @($dims)[0]
        $parts = $line.Split(',')
        if ($parts.Count -lt 2) { continue }
        $w = [int]$parts[0]; $h = [int]$parts[1]
        if (-not (Test-TierMatch $w $h $tier)) { continue }
        $list += [pscustomobject]@{
            FullName = $f.FullName
            Name     = $f.Name
            Length   = $f.Length
            W        = $w
            H        = $h
        }
    }
    $script:candidates = $list
    $script:scanned    = $true
    $script:dirty      = $false
    Write-Host "扫描完成：$($list.Count) 个符合条件的文件。" -ForegroundColor Green
    Show-Candidates
}

# ---------- 改设置 ----------
function Invoke-Settings {
    $oldThreshold = $script:settings.Threshold
    $oldMinSize   = $script:settings.MinSizeMB
    while ($true) {
        Show-Settings
        Write-Host ""
        Write-Host "  1 目标分辨率   2 门槛分辨率   3 文件体积门槛   4 线程数"
        Write-Host "  5 编码预设     6 CRF          7 音频码率       0 返回主菜单"
        $c = Read-Menu "  请选择 (0-7): " @('0','1','2','3','4','5','6','7')
        switch ($c) {
            '1' { $script:settings.Target       = Read-Tier "目标分辨率" $script:settings.Target }
            '2' { $script:settings.Threshold    = Read-Tier "门槛分辨率" $script:settings.Threshold }
            '3' { $script:settings.MinSizeMB    = Read-IntInRange "文件体积门槛(MB)" 1 100000 $script:settings.MinSizeMB }
            '4' { $script:settings.Threads      = Read-IntInRange "线程数" 1 8 $script:settings.Threads }
            '5' { $script:settings.Preset       = Read-Preset $script:settings.Preset }
            '6' { $script:settings.CRF          = Read-IntInRange "CRF" 0 51 $script:settings.CRF }
            '7' { $script:settings.AudioBitrate = Read-IntInRange "音频码率(kbps)" 32 320 $script:settings.AudioBitrate }
            '0' {
                # 只有改了影响筛选的项、且已有候选，才标记为过期
                if ($script:scanned -and
                    ($script:settings.Threshold -ne $oldThreshold -or
                     $script:settings.MinSizeMB  -ne $oldMinSize)) {
                    $script:dirty = $true
                }
                return
            }
        }
    }
}

# ---------- 处理 ----------
function Invoke-Process {
    Write-Host ""
    if (-not $script:scanned) {
        Write-Host "请先选 1 扫描，再处理。" -ForegroundColor Yellow
        return
    }
    if ($script:dirty) {
        Write-Host "门槛分辨率或体积门槛已改动，请先选 1 重新扫描。" -ForegroundColor Yellow
        return
    }
    if ($script:candidates.Count -eq 0) {
        Write-Host "没有符合条件的文件可处理。" -ForegroundColor Yellow
        return
    }

    $s = $script:settings
    $targetTier = $script:Tiers[$s.Target]
    $L = $targetTier.Long; $S = $targetTier.Short

    Show-Candidates
    Write-Host ""
    Write-Host "  即将处理 $($script:candidates.Count) 个文件：目标 $($s.Target) / 门槛 $($s.Threshold) / CRF $($s.CRF) / 预设 $($s.Preset)" -ForegroundColor Cyan
    if (-not (Read-Confirm "  确认开始处理？")) {
        Write-Host "  已取消，未改动任何文件。" -ForegroundColor DarkGray
        return
    }

    $total = $script:candidates.Count
    $idx = 0
    $countOk = $countFail = 0
    $bytesBefore = $bytesAfter = 0L

    foreach ($c in $script:candidates) {
        $idx++
        Write-Progress -Id 1 -Activity "壁纸压缩" -Status "第 $idx/$total 个: $($c.Name)" -PercentComplete ([math]::Round(100 * $idx / $total))

        $src      = $c.FullName
        $fileName = $c.Name
        $srcBytes = $c.Length
        $w = $c.W; $h = $c.H

        # 安检（再确认一遍，防止扫描后文件被换掉）
        if ($srcBytes / 1MB -le $s.MinSizeMB) { continue }
        $bak = "$src.bak"
        if (Test-Path -LiteralPath $bak) {
            Write-Warning "发现残留备份，已跳过: $bak"
            continue
        }
        $dims = & $script:ffprobeCmd -v error -select_streams v:0 -show_entries stream=width,height -of csv=p=0 "$src"
        if (-not $dims) {
            Write-Warning "无法读取分辨率，已跳过: $src"
            continue
        }
        $parts = (@($dims)[0]).Split(',')
        if ($parts.Count -lt 2) { continue }
        $w = [int]$parts[0]; $h = [int]$parts[1]
        if (-not (Test-TierMatch $w $h $script:Tiers[$s.Threshold])) { continue }

        # 缩放框：跟随原视频方向
        $box = Get-ScaleBox $w $h $targetTier
        $fw = $box[0]; $fh = $box[1]
        $vf = "scale='min($fw,iw)':'min($fh,ih)':force_original_aspect_ratio=decrease:flags=lanczos,scale='trunc(iw/2)*2':'trunc(ih/2)*2'"

        Write-Host ""
        Write-Host "开始转换: $fileName ($([math]::Round($srcBytes/1MB,1)) MB, ${w}x${h} -> $($s.Target))" -ForegroundColor Cyan

        $tmpName = '.wp_{0}_{1}.tmp.mp4' -f $fileName, [guid]::NewGuid().ToString('N')
        $tmp = Join-Path (Split-Path -Parent $src) $tmpName
        try {
            $tmpHandle = [System.IO.File]::Open($tmp, [System.IO.FileMode]::CreateNew, [System.IO.FileAccess]::Write, [System.IO.FileShare]::None)
            $tmpHandle.Dispose()
        } catch {
            Write-Host "无法创建临时文件，已跳过: $src" -ForegroundColor Red
            $countFail++
            continue
        }
        $tmpItem = Get-Item -LiteralPath $tmp -Force -ErrorAction SilentlyContinue
        if ($tmpItem -and ($tmpItem.Attributes -band [IO.FileAttributes]::ReparsePoint)) {
            Write-Warning "临时路径是链接，已跳过: $src"
            Remove-Item -LiteralPath $tmp -Force -ErrorAction SilentlyContinue
            $countFail++
            continue
        }
        $lastSpeed = ''
        & $script:ffmpegCmd -y -hide_banner -nostats -v error -progress pipe:1 -i "$src" -vf $vf `
            -threads $s.Threads -filter_threads $s.Threads -c:v libx264 -crf $s.CRF `
            -preset $s.Preset -pix_fmt yuv420p -c:a aac -b:a "$($s.AudioBitrate)k" "$tmp" | ForEach-Object {
            if ($_ -match '^speed=(\S+)' -and $Matches[1] -ne $lastSpeed) {
                $lastSpeed = $Matches[1]
                Write-Progress -Id 2 -Activity "转码中: $fileName" -Status "速度 $lastSpeed"
            }
        }
        Write-Progress -Id 2 -Activity "转码中: $fileName" -Completed
        if ($LASTEXITCODE -ne 0 -or -not (Test-Path -LiteralPath $tmp)) {
            Write-Host "转换失败，原文件未动: $src" -ForegroundColor Red
            if (Test-Path -LiteralPath $tmp) { Remove-Item -LiteralPath $tmp -Force }
            $countFail++
            continue
        }

        # 验货 1：整段解码
        & $script:ffmpegCmd -v error -i "$tmp" -f null NUL
        if ($LASTEXITCODE -ne 0) {
            Write-Host "解码校验失败，原文件未动: $src" -ForegroundColor Red
            Remove-Item -LiteralPath $tmp -Force
            $countFail++
            continue
        }

        # 验货 2：复查分辨率落在目标框内（长边<=L 且 短边<=S）
        $tdims = & $script:ffprobeCmd -v error -select_streams v:0 -show_entries stream=width,height -of csv=p=0 "$tmp"
        if (-not $tdims) {
            Write-Host "临时文件校验失败，原文件未动: $src" -ForegroundColor Red
            Remove-Item -LiteralPath $tmp -Force
            $countFail++
            continue
        }
        $tparts = (@($tdims)[0]).Split(',')
        if ($tparts.Count -lt 2) {
            Write-Host "临时文件校验失败，原文件未动: $src" -ForegroundColor Red
            Remove-Item -LiteralPath $tmp -Force
            $countFail++
            continue
        }
        $tw = [int]$tparts[0]; $th = [int]$tparts[1]
        if ([math]::Max($tw, $th) -gt $L -or [math]::Min($tw, $th) -gt $S) {
            Write-Host "临时文件分辨率异常，原文件未动: $src" -ForegroundColor Red
            Remove-Item -LiteralPath $tmp -Force
            $countFail++
            continue
        }

        # 替换：.bak 中转 + 回滚
        $replaceOk = $false
        try {
            Rename-Item -LiteralPath $src -NewName "$fileName.bak" -ErrorAction Stop
            try {
                Rename-Item -LiteralPath $tmp -NewName $fileName -ErrorAction Stop
                $replaceOk = $true
                $newBytes = (Get-Item -LiteralPath $src).Length
                $bytesBefore += $srcBytes; $bytesAfter += $newBytes; $countOk++
                Write-Host "完成: $fileName -> ($([math]::Round($newBytes/1MB,1)) MB, ${tw}x${th})" -ForegroundColor Green
            } catch {
                $restored = $false
                try {
                    if (Test-Path -LiteralPath $bak) {
                        Rename-Item -LiteralPath $bak -NewName $fileName -Force -ErrorAction Stop
                        $restored = $true
                    }
                } catch { Write-Warning "回滚失败，请手动把 $bak 改回 $fileName" }
                if (-not $restored) { Write-Warning "已保留备份 $bak 供手动恢复，请勿删除" }
                if (Test-Path -LiteralPath $tmp) { Remove-Item -LiteralPath $tmp -Force }
                $countFail++
                Write-Host "替换失败: $($_.Exception.Message)" -ForegroundColor Red
            }
            if ($replaceOk -and (Test-Path -LiteralPath $bak)) {
                try { Remove-Item -LiteralPath $bak -Force -ErrorAction Stop }
                catch { Write-Warning "备份删除失败，请手动删除: $bak" }
            }
        } catch {
            if (Test-Path -LiteralPath $tmp) { Remove-Item -LiteralPath $tmp -Force }
            $countFail++
            Write-Host "备份原文件失败，原文件未动: $($_.Exception.Message)" -ForegroundColor Red
        }
    }
    Write-Progress -Id 1 -Activity "壁纸压缩" -Completed

    $saved = $bytesBefore - $bytesAfter
    Write-Host ""
    Write-Host "========== 处理汇总 ==========" -ForegroundColor Green
    Write-Host "成功: $countOk  失败: $countFail" -ForegroundColor Green
    Write-Host "原大小: $([math]::Round($bytesBefore/1MB,1)) MB -> 现大小: $([math]::Round($bytesAfter/1MB,1)) MB" -ForegroundColor Green
    Write-Host "节省:   $([math]::Round($saved/1MB,1)) MB" -ForegroundColor Green

    # 处理完成：清空候选，回主菜单但不重新扫描
    $script:candidates = @()
    $script:scanned    = $false
    $script:dirty      = $false
}

# ---------- 主菜单循环 ----------
try {
    while ($true) {
        Show-Settings
        Show-Candidates
        Write-Host ""
        Write-Host "  1 扫描   2 处理   3 改设置   9 退出"
        $choice = Read-Menu "  请选择 (1/2/3/9): " @('1','2','3','9')
        switch ($choice) {
            '1' { Invoke-Scan }
            '2' { Invoke-Process }
            '3' { Invoke-Settings }
            '9' { return }
        }
    }
} finally {
    if ($script:transcriptStarted) {
        try { Stop-Transcript } catch {}
    }
}
