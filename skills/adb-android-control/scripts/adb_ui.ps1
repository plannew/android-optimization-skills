<#
.SYNOPSIS
    Natural Android UI control helper over ADB (Observe -> Act -> Verify).
.DESCRIPTION
    Zero-dependency PowerShell 5.1+ CLI for inspecting UI hierarchy, resolving
    element coordinates, tapping by selector, scrolling, typing ASCII text,
    sending keyevents, launching apps/settings, and capturing screenshots.
#>
[CmdletBinding()]
param(
    [Parameter(Mandatory = $true)]
    [ValidateSet("state", "dump", "tap", "wait", "swipe", "scroll", "type", "key", "launch", "appinfo", "screenshot")]
    [string]$Action,

    [string]$Serial = "",
    [string]$Text = "",
    [string]$Desc = "",
    [string]$Id = "",
    [string]$Class = "",
    [switch]$Contains,
    [switch]$ClickableOnly,
    [switch]$All,
    [int]$Index = 0,

    [int]$X = -1,
    [int]$Y = -1,
    [int]$X1 = -1,
    [int]$Y1 = -1,
    [int]$X2 = -1,
    [int]$Y2 = -1,

    [ValidateSet("up", "down", "left", "right")]
    [string]$Direction = "down",
    [double]$DistanceRatio = 0.5,
    [int]$DurationMs = 350,

    [string]$Key = "",
    [string]$Package = "",
    [string]$Out = "",
    [int]$TimeoutSec = 10,
    [switch]$TapOnMatch,
    [switch]$Enter
)

$ErrorActionPreference = "Stop"
[Console]::OutputEncoding = [System.Text.Encoding]::UTF8

function Resolve-AdbPath {
    $cmd = Get-Command adb -ErrorAction SilentlyContinue
    if ($cmd) { return $cmd.Source }
    $sdkAdb = Join-Path $env:LOCALAPPDATA "Android\Sdk\platform-tools\adb.exe"
    if (Test-Path $sdkAdb) { return $sdkAdb }
    throw "adb.exe not found in PATH or $sdkAdb"
}

function Resolve-DeviceSerial {
    param([string]$AdbPath, [string]$RequestedSerial)
    $lines = & $AdbPath devices | Select-Object -Skip 1 | Where-Object { $_ -match "^\S+\s+device\b" }
    $online = @($lines | ForEach-Object { ($_ -split "\s+")[0].Trim() })
    if ($online.Count -eq 0) {
        throw "No online ADB device found. Check USB cable, USB Debugging, or run 'adb devices -l'."
    }
    if ($RequestedSerial) {
        if ($online -notcontains $RequestedSerial) {
            throw "Device '$RequestedSerial' is not online. Connected devices: $($online -join ', ')"
        }
        return $RequestedSerial
    }
    if ($online.Count -gt 1) {
        throw "Multiple ADB devices connected ($($online -join ', ')). Pass -Serial <SERIAL> explicitly."
    }
    return $online[0]
}

function Invoke-Adb {
    param([string]$AdbPath, [string]$DeviceSerial, [string[]]$AdbArgs)
    & $AdbPath -s $DeviceSerial @AdbArgs
}

function Get-ScreenSize {
    param([string]$AdbPath, [string]$DeviceSerial)
    $raw = (Invoke-Adb $AdbPath $DeviceSerial @("shell", "wm", "size")) -join "`n"
    if ($raw -match "Override size:\s*(\d+)x(\d+)") {
        return @{ Width = [int]$Matches[1]; Height = [int]$Matches[2] }
    }
    if ($raw -match "Physical size:\s*(\d+)x(\d+)") {
        return @{ Width = [int]$Matches[1]; Height = [int]$Matches[2] }
    }
    throw "Could not parse screen size from 'wm size': $raw"
}

function Get-UiXmlDocument {
    param([string]$AdbPath, [string]$DeviceSerial, [string]$SaveCopyPath = "")
    $remotePaths = @("/data/local/tmp/agy_ui.xml", "/sdcard/agy_ui.xml")
    $localTemp = [System.IO.Path]::GetTempFileName()
    try {
        $dumpedRemote = $null
        foreach ($rp in $remotePaths) {
            $outLines = Invoke-Adb $AdbPath $DeviceSerial @("shell", "uiautomator", "dump", $rp) 2>&1
            $joined = ($outLines -join " ")
            if ($LASTEXITCODE -eq 0 -and $joined -match "UI hierchary dumped|UI hierarchy dumped|dumped to") {
                $dumpedRemote = $rp
                break
            }
        }
        if (-not $dumpedRemote) {
            throw "uiautomator dump failed (screen may be off, secure/FLAG_SECURE, or busy animation). Try screenshot instead."
        }
        & $AdbPath -s $DeviceSerial pull $dumpedRemote $localTemp | Out-Null
        if ($LASTEXITCODE -ne 0 -or -not (Test-Path $localTemp)) {
            throw "Failed to pull $dumpedRemote"
        }
        Invoke-Adb $AdbPath $DeviceSerial @("shell", "rm", $dumpedRemote) | Out-Null

        $xmlText = [System.IO.File]::ReadAllText($localTemp, [System.Text.Encoding]::UTF8)
        if ($SaveCopyPath) {
            [System.IO.File]::WriteAllText($SaveCopyPath, $xmlText, [System.Text.Encoding]::UTF8)
        }
        [xml]$doc = $xmlText
        return $doc
    }
    finally {
        if (Test-Path $localTemp) { Remove-Item $localTemp -Force -ErrorAction SilentlyContinue }
    }
}

function Parse-UiNodes {
    param([xml]$XmlDoc)
    $nodes = $XmlDoc.SelectNodes("//node")
    $list = New-Object System.Collections.Generic.List[object]
    $idx = 0
    foreach ($n in $nodes) {
        $bounds = $n.GetAttribute("bounds")
        if ($bounds -match "^\[(\d+),(\d+)\]\[(\d+),(\d+)\]$") {
            $x1 = [int]$Matches[1]; $y1 = [int]$Matches[2]
            $x2 = [int]$Matches[3]; $y2 = [int]$Matches[4]
            $cx = [int](($x1 + $x2) / 2)
            $cy = [int](($y1 + $y2) / 2)
        }
        else {
            $cx = -1; $cy = -1
        }
        $list.Add([PSCustomObject]@{
            Idx       = $idx
            Text      = $n.GetAttribute("text")
            Desc      = $n.GetAttribute("content-desc")
            Id        = $n.GetAttribute("resource-id")
            Class     = $n.GetAttribute("class")
            Package   = $n.GetAttribute("package")
            Clickable = ($n.GetAttribute("clickable") -eq "true")
            Enabled   = ($n.GetAttribute("enabled") -eq "true")
            Focused   = ($n.GetAttribute("focused") -eq "true")
            Bounds    = $bounds
            CenterX   = $cx
            CenterY   = $cy
        })
        $idx++
    }
    return $list
}

function Match-Value {
    param([string]$Candidate, [string]$Pattern, [bool]$Partial)
    if ([string]::IsNullOrEmpty($Pattern)) { return $true }
    if ([string]::IsNullOrEmpty($Candidate)) { return $false }
    if ($Partial) {
        return $Candidate.IndexOf($Pattern, [System.StringComparison]::OrdinalIgnoreCase) -ge 0
    }
    return [string]::Equals($Candidate, $Pattern, [System.StringComparison]::OrdinalIgnoreCase)
}

function Find-TargetNodes {
    param($Nodes)
    $hasSelector = ($Text -or $Desc -or $Id -or $Class)
    $matched = $Nodes | Where-Object {
        $ok = $true
        if ($ClickableOnly) { $ok = $ok -and $_.Clickable }
        if ($hasSelector) {
            if ($Text)  { $ok = $ok -and (Match-Value $_.Text $Text $Contains.IsPresent) }
            if ($Desc)  { $ok = $ok -and (Match-Value $_.Desc $Desc $Contains.IsPresent) }
            if ($Id)    { $ok = $ok -and (Match-Value $_.Id $Id $true) }
            if ($Class) { $ok = $ok -and (Match-Value $_.Class $Class $true) }
        }
        elseif (-not $All) {
            $ok = $ok -and ($_.Clickable -or -not [string]::IsNullOrWhiteSpace($_.Text) -or -not [string]::IsNullOrWhiteSpace($_.Desc))
        }
        $ok
    }
    return @($matched)
}

function Escape-AdbInputText {
    param([string]$RawText)
    # ADB 'input text' uses %s for spaces and passes the string through device sh
    $escaped = $RawText -replace "\\", "\\\\"
    $escaped = $escaped -replace " ", "%s"
    foreach ($ch in @('"', "'", '(', ')', '&', '|', ';', '<', '>', '*', '?', '~', '`', '$')) {
        $escaped = $escaped.Replace($ch, "\$ch")
    }
    return $escaped
}

$adb = Resolve-AdbPath
$dev = Resolve-DeviceSerial -AdbPath $adb -RequestedSerial $Serial

switch ($Action) {
    "state" {
        $model = (Invoke-Adb $adb $dev @("shell", "getprop", "ro.product.model")) -join ""
        $android = (Invoke-Adb $adb $dev @("shell", "getprop", "ro.build.version.release")) -join ""
        $sdk = (Invoke-Adb $adb $dev @("shell", "getprop", "ro.build.version.sdk")) -join ""
        $size = Get-ScreenSize $adb $dev

        $power = (Invoke-Adb $adb $dev @("shell", "dumpsys", "power")) | Select-String -Pattern "mWakefulness=|Display Power: state=" | Select-Object -First 3
        $win = (Invoke-Adb $adb $dev @("shell", "dumpsys", "window")) | Select-String -Pattern "mDreamingLockscreen=|isStatusBarKeyguard=|mCurrentFocus=" | Select-Object -First 4
        $act = (Invoke-Adb $adb $dev @("shell", "dumpsys", "activity", "activities")) | Select-String -Pattern "topResumedActivity=|mResumedActivity:|ResumedActivity:" | Select-Object -First 2

        Write-Output "Serial:  $dev"
        Write-Output "Device:  $($model.Trim()) (Android $($android.Trim()), SDK $($sdk.Trim()))"
        Write-Output "Screen:  $($size.Width)x$($size.Height)"
        Write-Output "--- Power ---"
        $power | ForEach-Object { Write-Output $_.Line.Trim() }
        Write-Output "--- Window / Lock ---"
        $win | ForEach-Object { Write-Output $_.Line.Trim() }
        Write-Output "--- Resumed Activity ---"
        $act | ForEach-Object { Write-Output $_.Line.Trim() }
    }

    "dump" {
        $doc = Get-UiXmlDocument -AdbPath $adb -DeviceSerial $dev -SaveCopyPath $Out
        $allNodes = Parse-UiNodes $doc
        $filtered = Find-TargetNodes $allNodes
        Write-Output "Device: $dev | Total nodes: $($allNodes.Count) | Shown: $($filtered.Count)"
        if ($Out) { Write-Output "Saved raw XML: $Out" }
        $filtered | ForEach-Object {
            $idShort = if ($_.Id) { ($_.Id -split "/")[-1] } else { "" }
            $flags = @()
            if ($_.Clickable) { $flags += "CLK" }
            if (-not $_.Enabled) { $flags += "DIS" }
            if ($_.Focused) { $flags += "FOC" }
            $flagStr = $flags -join ","
            Write-Output ("[{0,3}] ({1,4},{2,4}) [{3,-7}] text={4} | desc={5} | id={6} | {7}" -f $_.Idx, $_.CenterX, $_.CenterY, $flagStr, [string]$_.Text, [string]$_.Desc, $idShort, $_.Bounds)
        }
    }

    "tap" {
        if ($X -ge 0 -and $Y -ge 0) {
            Invoke-Adb $adb $dev @("shell", "input", "tap", "$X", "$Y") | Out-Null
            Write-Output "Tapped coordinates ($X, $Y) on $dev"
            break
        }
        if (-not ($Text -or $Desc -or $Id -or $Class)) {
            throw "Provide either -X and -Y, or a selector (-Text, -Desc, -Id, -Class)."
        }
        $doc = Get-UiXmlDocument -AdbPath $adb -DeviceSerial $dev
        $matches = Find-TargetNodes (Parse-UiNodes $doc)
        if ($matches.Count -eq 0) {
            throw "No UI node matched selector (Text='$Text', Desc='$Desc', Id='$Id', Class='$Class'). Run -Action dump to inspect current screen."
        }
        if ($Index -ge $matches.Count) {
            throw "Requested -Index $Index out of range (matched $($matches.Count) node(s))."
        }
        $target = $matches[$Index]
        if ($target.CenterX -lt 0) {
            throw "Matched node has invalid bounds: $($target.Bounds)"
        }
        Invoke-Adb $adb $dev @("shell", "input", "tap", "$($target.CenterX)", "$($target.CenterY)") | Out-Null
        Write-Output "Tapped [$Index/$($matches.Count - 1)] at ($($target.CenterX), $($target.CenterY)) text='$($target.Text)' desc='$($target.Desc)' id='$($target.Id)'"
    }

    "wait" {
        if (-not ($Text -or $Desc -or $Id -or $Class)) {
            throw "Provide a selector (-Text, -Desc, -Id, -Class) for -Action wait."
        }
        $deadline = (Get-Date).AddSeconds($TimeoutSec)
        $found = $null
        while ((Get-Date) -lt $deadline) {
            try {
                $doc = Get-UiXmlDocument -AdbPath $adb -DeviceSerial $dev
                $matches = Find-TargetNodes (Parse-UiNodes $doc)
                if ($matches.Count -gt 0 -and $Index -lt $matches.Count) {
                    $found = $matches[$Index]
                    break
                }
            }
            catch {
                # Transient dump error during screen transition; retry until timeout
            }
            Start-Sleep -Milliseconds 800
        }
        if (-not $found) {
            throw "Timed out after ${TimeoutSec}s waiting for (Text='$Text', Desc='$Desc', Id='$Id', Class='$Class')."
        }
        Write-Output "Found at ($($found.CenterX), $($found.CenterY)) text='$($found.Text)' desc='$($found.Desc)' id='$($found.Id)'"
        if ($TapOnMatch) {
            Invoke-Adb $adb $dev @("shell", "input", "tap", "$($found.CenterX)", "$($found.CenterY)") | Out-Null
            Write-Output "Tapped matched node ($($found.CenterX), $($found.CenterY))."
        }
    }

    "swipe" {
        if ($X1 -lt 0 -or $Y1 -lt 0 -or $X2 -lt 0 -or $Y2 -lt 0) {
            throw "Provide -X1, -Y1, -X2, -Y2 for -Action swipe."
        }
        Invoke-Adb $adb $dev @("shell", "input", "swipe", "$X1", "$Y1", "$X2", "$Y2", "$DurationMs") | Out-Null
        Write-Output "Swiped ($X1,$Y1) -> ($X2,$Y2) in ${DurationMs}ms on $dev"
    }

    "scroll" {
        $size = Get-ScreenSize $adb $dev
        $w = $size.Width; $h = $size.Height
        $cx = [int]($w / 2); $cy = [int]($h / 2)
        $ratio = [Math]::Max(0.15, [Math]::Min(0.8, $DistanceRatio))
        $dy = [int]($h * $ratio / 2)
        $dx = [int]($w * $ratio / 2)

        switch ($Direction) {
            "down"  { $sx1 = $cx; $sy1 = $cy + $dy; $sx2 = $cx; $sy2 = $cy - $dy }
            "up"    { $sx1 = $cx; $sy1 = $cy - $dy; $sx2 = $cx; $sy2 = $cy + $dy }
            "right" { $sx1 = $cx + $dx; $sy1 = $cy; $sx2 = $cx - $dx; $sy2 = $cy }
            "left"  { $sx1 = $cx - $dx; $sy1 = $cy; $sx2 = $cx + $dx; $sy2 = $cy }
        }
        Invoke-Adb $adb $dev @("shell", "input", "swipe", "$sx1", "$sy1", "$sx2", "$sy2", "$DurationMs") | Out-Null
        Write-Output "Scrolled $Direction ($sx1,$sy1) -> ($sx2,$sy2) in ${DurationMs}ms on $dev"
    }

    "type" {
        if ([string]::IsNullOrEmpty($Text)) {
            throw "Provide -Text for -Action type."
        }
        if ($Text -match "[^\x00-\x7F]") {
            Write-Warning "Non-ASCII characters detected. Android 'adb shell input text' only supports ASCII reliably; consider ADBKeyBoard or clipboard paste for Vietnamese/Unicode."
        }
        $escaped = Escape-AdbInputText -RawText $Text
        Invoke-Adb $adb $dev @("shell", "input", "text", $escaped) | Out-Null
        if ($Enter) {
            Invoke-Adb $adb $dev @("shell", "input", "keyevent", "66") | Out-Null
        }
        Write-Output "Typed text on $dev (Enter=$($Enter.IsPresent))"
    }

    "key" {
        if (-not $Key) { throw "Provide -Key for -Action key." }
        $keyMap = @{
            "home"    = "KEYCODE_HOME"
            "back"    = "KEYCODE_BACK"
            "enter"   = "KEYCODE_ENTER"
            "wakeup"  = "KEYCODE_WAKEUP"
            "sleep"   = "KEYCODE_SLEEP"
            "power"   = "KEYCODE_POWER"
            "recents" = "KEYCODE_APP_SWITCH"
            "menu"    = "KEYCODE_MENU"
            "del"     = "KEYCODE_DEL"
            "tab"     = "KEYCODE_TAB"
            "esc"     = "KEYCODE_ESCAPE"
            "volup"   = "KEYCODE_VOLUME_UP"
            "voldown" = "KEYCODE_VOLUME_DOWN"
            "mute"    = "KEYCODE_VOLUME_MUTE"
            "space"   = "KEYCODE_SPACE"
        }
        $normalized = $Key.ToLowerInvariant()
        $resolvedKey = if ($keyMap.ContainsKey($normalized)) { $keyMap[$normalized] } else { $Key }
        Invoke-Adb $adb $dev @("shell", "input", "keyevent", $resolvedKey) | Out-Null
        Write-Output "Sent keyevent '$resolvedKey' to $dev"
    }

    "launch" {
        if (-not $Package) { throw "Provide -Package for -Action launch." }
        $res = (Invoke-Adb $adb $dev @("shell", "cmd", "package", "resolve-activity", "--brief", $Package)) | Select-Object -Last 1
        if ($res -and $res -match "^$Package/") {
            Invoke-Adb $adb $dev @("shell", "am", "start", "-n", $res.Trim()) | Out-Null
            Write-Output "Launched $($res.Trim()) on $dev"
        }
        else {
            Invoke-Adb $adb $dev @("shell", "monkey", "-p", $Package, "-c", "android.intent.category.LAUNCHER", "1") | Out-Null
            Write-Output "Launched $Package via monkey on $dev"
        }
    }

    "appinfo" {
        if (-not $Package) { throw "Provide -Package for -Action appinfo." }
        Invoke-Adb $adb $dev @("shell", "am", "start", "-W", "-a", "android.settings.APPLICATION_DETAILS_SETTINGS", "-d", "package:$Package") | Out-Null
        Write-Output "Opened App Info for $Package on $dev"
    }

    "screenshot" {
        $outPath = if ($Out) { $Out } else { Join-Path (Get-Location) ("screen_{0}_{1}.png" -f $dev, (Get-Date -Format "yyyyMMdd_HHmmss")) }
        $outDir = Split-Path -Parent $outPath
        if ($outDir -and -not (Test-Path $outDir)) { New-Item -ItemType Directory -Path $outDir -Force | Out-Null }
        $remotePng = "/data/local/tmp/agy_screen.png"
        Invoke-Adb $adb $dev @("shell", "screencap", "-p", $remotePng) | Out-Null
        & $adb -s $dev pull $remotePng $outPath | Out-Null
        Invoke-Adb $adb $dev @("shell", "rm", $remotePng) | Out-Null
        Write-Output "Saved screenshot to $outPath"
    }
}
