param(
    [Parameter(Mandatory = $true)]
    [ValidateNotNullOrEmpty()]
    [string]$DeviceSerial,
    [string]$AdbPath = "$env:LOCALAPPDATA\Android\Sdk\platform-tools\adb.exe"
)

$OutputEncoding = [System.Text.Encoding]::UTF8
[Console]::OutputEncoding = [System.Text.Encoding]::UTF8
$adb = $AdbPath
$s = $DeviceSerial

& $adb connect $s | Out-Null

# Ensure screen is on
$powerState = & $adb -s $s shell "dumpsys power" | Select-String "mPowerState=0"
if ($powerState) {
    & $adb -s $s shell "input keyevent 26"
    Start-Sleep -Seconds 1
}

# Check lockscreen
$focus = (& $adb -s $s shell "dumpsys window windows" | Select-String "mCurrentFocus") -join "`n"
if ($focus -match "Keyguard") {
    Write-Error "Man hinh may tinh bang van dang khoa PIN (Keyguard). Vui long mo khoa man hinh truoc khi chay script."
    exit 1
}

$targetPackages = @(
    # PERSISTENT & DoCoMo / Japanese local services
    "jp.co.fsi.fs1seg",
    "com.nttdocomo.mmb.android.mmbsv.process",
    "com.nttdocomo.android.paletteui",
    "jp.co.nttdocomo.bridgelauncher",
    "com.nttdocomo.android.docomo_market",
    "com.nttdocomo.android.store",
    "com.nttdocomo.android.applicationmanager",
    "com.nttdocomo.android.accountauthenticator",
    "com.nttdocomo.android.areamail",
    "com.nttdocomo.android.atf",
    "com.nttdocomo.android.dcmvoicerecognition",
    "com.nttdocomo.android.docomoset",
    "com.nttdocomo.android.mediaplayer",
    "com.nttdocomo.android.pf.dcmwappush",
    "com.nttdocomo.android.pf.iac.dcmdbagent",
    "com.nttdocomo.android.sdcardbackup",
    "com.nttdocomo.android.socialphonebook",
    "com.nttdocomo.android.voiceeditor",
    "com.nttdocomo.android.voicesearch",
    "jp.co.nttdocomo.agenttimer",
    "jp.co.nttdocomo.saigaiban",
    "jp.co.labelgate.moratouch",
    "jp.co.omronsoft.android.decoemojimanager_docomo",
    "jp.co.sony.tablet.PersonalSpace",
    "com.uievolution.gguide.android",
    "com.threelm.dm.app.docomo",
    "com.rsupport.rsperm.ntt",
    "com.mcafee.android.scanservice",
    "com.sony.drbd.reader.other.jp",
    "com.somc.so03e.manual",
    # Obsolete Sony / Google / Social services
    "com.google.android.apps.plus",
    "com.google.android.talk",
    "com.google.android.videos",
    "com.google.android.apps.books",
    "com.google.android.youtube",
    "com.facebook.katana",
    "com.google.android.marvin.talkback",
    "com.sony.snei.mu.tablet",
    "com.sony.snei.np.android.account",
    "com.sonyericsson.trackid",
    "com.sonyericsson.androidapp.appnavi",
    "com.sony.nfx.app.sfrc",
    "com.sonyericsson.facebook.postview",
    "com.sonyericsson.facebook.proxylogin",
    "com.sonyericsson.fbmediadiscovery",
    "com.sonyericsson.androidapp.fbcalendarsync",
    "com.sonyericsson.androidapp.fbmusiclike",
    "com.sonyericsson.androidapp.fbsetupwizard",
    "com.sonyericsson.eventstream.twitterpostviewer",
    "com.sonymobile.twitter.account",
    "com.sonymobile.twitter.setupwizard",
    "com.sonyericsson.textinput.chinese",
    "com.sonyericsson.android.pobox"
)

function Get-CenterFromBounds([string]$bounds) {
    if ($bounds -match '\[(\d+),(\d+)\]\[(\d+),(\d+)\]') {
        $x = [int](([int]$matches[1] + [int]$matches[3]) / 2)
        $y = [int](([int]$matches[2] + [int]$matches[4]) / 2)
        return @($x, $y)
    }
    return $null
}

function Get-UiXml {
    & $adb -s $s shell "uiautomator dump /data/local/tmp/ui.xml >/dev/null 2>&1" | Out-Null
    $tmp = [System.IO.Path]::GetTempFileName()
    & $adb -s $s pull /data/local/tmp/ui.xml $tmp 2>$null | Out-Null
    if (Test-Path $tmp) {
        $content = Get-Content -Raw -Encoding UTF8 $tmp
        Remove-Item $tmp -ErrorAction SilentlyContinue
        if ($content -match "<\?xml") {
            return [xml]$content
        }
    }
    return $null
}

$alreadyDisabled = (& $adb -s $s shell "pm list packages -d") | ForEach-Object { ($_ -replace "^package:", "").Trim() }
$installedAll = (& $adb -s $s shell "pm list packages") | ForEach-Object { ($_ -replace "^package:", "").Trim() }

$pending = $targetPackages | Where-Object { ($installedAll -contains $_) -and ($alreadyDisabled -notcontains $_) }
Write-Host "So goi can kiem tra & tat: $($pending.Count)"

$disablePt = $null
$okPt = $null

foreach ($pkg in $pending) {
    & $adb -s $s shell "am start -W -a android.settings.APPLICATION_DETAILS_SETTINGS -d package:$pkg >/dev/null 2>&1"
    Start-Sleep -Milliseconds 700

    $xml = Get-UiXml
    if (-not $xml) {
        Write-Warning "Khong doc duoc UI cho $pkg"
        continue
    }

    $btn = $xml.SelectNodes("//node[@class='android.widget.Button']") | Where-Object {
        $_.enabled -eq "true" -and $_.text -match "^(Tắt|Vô hiệu hoá|Vô hiệu hóa|Disable)$"
    } | Select-Object -First 1

    if (-not $btn) {
        Write-Host "[SKIP] $pkg (Nut Tat bi khoa hoac khong co san)"
        continue
    }

    $pt = Get-CenterFromBounds $btn.bounds
    if (-not $pt) { continue }
    $disablePt = $pt

    & $adb -s $s shell "input tap $($pt[0]) $($pt[1])"
    Start-Sleep -Milliseconds 800

    $dlgXml = Get-UiXml
    if ($dlgXml) {
        $okBtn = $dlgXml.SelectNodes("//node[@class='android.widget.Button']") | Where-Object {
            $_.enabled -eq "true" -and $_.text -match "^(OK|Đồng ý|Có|Tắt ứng dụng|Disable)$"
        } | Select-Object -First 1
        if ($okBtn) {
            $okPt = Get-CenterFromBounds $okBtn.bounds
            & $adb -s $s shell "input tap $($okPt[0]) $($okPt[1])"
            Start-Sleep -Milliseconds 500
            Write-Host "[DISABLED] $pkg"
            continue
        }
    }
    Write-Host "[TAPPED] $pkg (Khong thay hop thoai xac nhan)"
}

Write-Host "=== DANH SACH CAC GOI DANG TAT (DISABLED) ==="
& $adb -s $s shell "pm list packages -d"
