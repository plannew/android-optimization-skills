<#
.SYNOPSIS
    100% Read-only Android baseline and diagnostic collector over ADB.
.DESCRIPTION
    Collects static package lists and runtime diagnostics (RAM, ZRAM, batterystats,
    Doze whitelist, alarms, top CPU, thermal, settings) into an isolated output directory
    before any debloat or background-restriction changes are proposed.
#>
[CmdletBinding()]
param(
    [Parameter(Mandatory = $true)]
    [string]$OutDir,

    [string]$Serial = "",
    [string]$Prefix = "baseline"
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
    if ($online.Count -eq 0) { throw "No online ADB device found." }
    if ($RequestedSerial) {
        if ($online -notcontains $RequestedSerial) { throw "Device '$RequestedSerial' not online ($($online -join ', '))." }
        return $RequestedSerial
    }
    if ($online.Count -gt 1) { throw "Multiple ADB devices ($($online -join ', ')). Specify -Serial." }
    return $online[0]
}

function Save-AdbCommand {
    param([string]$AdbPath, [string]$DeviceSerial, [string]$OutFile, [string[]]$AdbArgs)
    $utf8NoBom = New-Object System.Text.UTF8Encoding($false)
    try {
        $output = & $AdbPath -s $DeviceSerial @AdbArgs 2>&1
        $text = ($output | Out-String)
        [System.IO.File]::WriteAllText($OutFile, $text, $utf8NoBom)
    }
    catch {
        [System.IO.File]::WriteAllText($OutFile, "ERROR: $($_.Exception.Message)`n", $utf8NoBom)
    }
}

$adb = Resolve-AdbPath
$dev = Resolve-DeviceSerial -AdbPath $adb -RequestedSerial $Serial
if (-not (Test-Path $OutDir)) { New-Item -ItemType Directory -Path $OutDir -Force | Out-Null }

$tasks = @(
    @{ Name = "${Prefix}_getprop.txt";               Args = @("shell", "getprop") },
    @{ Name = "${Prefix}_enabled_packages.txt";      Args = @("shell", "pm", "list", "packages", "-e", "--user", "0") },
    @{ Name = "${Prefix}_disabled_packages.txt";     Args = @("shell", "pm", "list", "packages", "-d", "--user", "0") },
    @{ Name = "${Prefix}_3p_packages.txt";           Args = @("shell", "pm", "list", "packages", "-3", "--user", "0") },
    @{ Name = "${Prefix}_system_packages.txt";       Args = @("shell", "pm", "list", "packages", "-s", "--user", "0") },
    @{ Name = "${Prefix}_packages_uid.txt";          Args = @("shell", "pm", "list", "packages", "-U", "--user", "0") },
    @{ Name = "${Prefix}_proc_mem_zram.txt";         Args = @("shell", "cat", "/proc/meminfo") },
    @{ Name = "${Prefix}_meminfo.txt";               Args = @("shell", "dumpsys", "meminfo") },
    @{ Name = "${Prefix}_deviceidle.txt";            Args = @("shell", "dumpsys", "deviceidle") },
    @{ Name = "${Prefix}_alarm.txt";                 Args = @("shell", "dumpsys", "alarm") },
    @{ Name = "${Prefix}_batterystats.txt";          Args = @("shell", "dumpsys", "batterystats") },
    @{ Name = "${Prefix}_top.txt";                   Args = @("shell", "top", "-n", "1", "-b") },
    @{ Name = "${Prefix}_thermal_battery.txt";       Args = @("shell", "dumpsys", "battery") },
    @{ Name = "${Prefix}_thermalservice.txt";        Args = @("shell", "dumpsys", "thermalservice") },
    @{ Name = "${Prefix}_isub.txt";                  Args = @("shell", "dumpsys", "isub") },
    @{ Name = "${Prefix}_device_policy.txt";         Args = @("shell", "dumpsys", "device_policy") },
    @{ Name = "${Prefix}_standby_buckets.txt";       Args = @("shell", "am", "get-standby-bucket") },
    @{ Name = "${Prefix}_settings_global.txt";       Args = @("shell", "settings", "list", "global") },
    @{ Name = "${Prefix}_settings_secure.txt";       Args = @("shell", "settings", "list", "secure") },
    @{ Name = "${Prefix}_settings_system.txt";       Args = @("shell", "settings", "list", "system") }
)

Write-Output "Collecting read-only audit for '$dev' into '$OutDir'..."
foreach ($t in $tasks) {
    $path = Join-Path $OutDir $t.Name
    Save-AdbCommand -AdbPath $adb -DeviceSerial $dev -OutFile $path -AdbArgs $t.Args
    Write-Output "  [OK] $($t.Name)"
}
Write-Output "Done ($($tasks.Count) files)."
