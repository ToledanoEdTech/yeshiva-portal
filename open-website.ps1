# Opens the yeshiva portal locally. Entry point: open-website.bat
$ErrorActionPreference = "Stop"
$ProjectRoot = Split-Path -Parent $MyInvocation.MyCommand.Path
$PreferredPort = 3055
$PortRangeEnd = 3065
$SiteMarker = "yeshiva-logos.png"

Set-Location $ProjectRoot

try {
    $Host.UI.RawUI.WindowTitle = "פורטל ישיבה - פתיחה מקומית"
} catch {}

try {
    chcp 65001 | Out-Null
    [Console]::OutputEncoding = [System.Text.UTF8Encoding]::new()
    $OutputEncoding = [Console]::OutputEncoding
} catch {}

function Fail($Message) {
    Write-Host ""
    Write-Host "שגיאה: $Message" -ForegroundColor Red
    Write-Host ""
    Read-Host "לחץ Enter כדי לסגור"
    exit 1
}

function Get-ListeningPids([int]$Port) {
    $ids = New-Object System.Collections.Generic.List[int]
    try {
        $connections = Get-NetTCPConnection -LocalPort $Port -State Listen -ErrorAction Stop
        foreach ($connection in $connections) {
            $processId = [int]$connection.OwningProcess
            if ($processId -gt 0 -and -not $ids.Contains($processId)) {
                $ids.Add($processId)
            }
        }
        if ($ids.Count -gt 0) {
            return $ids
        }
    } catch {}

    $pattern = ":$Port\s+\S+\s+(LISTENING|מאזין)\s+(\d+)"
    $matches = netstat -ano | Select-String -Pattern $pattern
    foreach ($match in $matches) {
        $processId = [int]$match.Matches[0].Groups[2].Value
        if ($processId -gt 0 -and -not $ids.Contains($processId)) {
            $ids.Add($processId)
        }
    }
    return $ids
}

function Test-PortFree([int]$Port) {
    return @(Get-ListeningPids $Port).Count -eq 0
}

function Get-PythonCommand {
    foreach ($name in @("python", "py")) {
        $cmd = Get-Command $name -ErrorAction SilentlyContinue
        if (-not $cmd) { continue }
        try {
            if ($name -eq "py") {
                $version = & py -3 --version 2>&1
                if ($LASTEXITCODE -eq 0 -and "$version" -match "Python 3") {
                    return @{ File = "py"; Args = @("-3") }
                }
            } else {
                $version = & python --version 2>&1
                if ($LASTEXITCODE -eq 0 -and "$version" -match "Python 3") {
                    return @{ File = "python"; Args = @() }
                }
            }
        } catch {}
    }
    return $null
}

function Test-OurSite([int]$Port) {
    if (Test-PortFree $Port) {
        return $false
    }

    try {
        $response = Invoke-WebRequest -Uri "http://127.0.0.1:$Port/" -UseBasicParsing -TimeoutSec 3
        return ($response.StatusCode -eq 200 -and $response.Content -like "*$SiteMarker*")
    } catch {
        return $false
    }
}

function Find-OurServer {
    for ($port = $PreferredPort; $port -le $PortRangeEnd; $port++) {
        if (Test-OurSite $port) {
            return $port
        }
    }
    return $null
}

function Get-FreePort {
    for ($port = $PreferredPort; $port -le $PortRangeEnd; $port++) {
        if (Test-PortFree $port) {
            return $port
        }
    }
    Fail "לא נמצא פורט פנוי בין $PreferredPort ל-$PortRangeEnd. סגור שרתים מקומיים ישנים ונסה שוב."
}

function Wait-AndOpen([string]$Url, [int]$Port) {
    $deadline = (Get-Date).AddSeconds(20)
    while ((Get-Date) -lt $deadline) {
        if (Test-OurSite $Port) {
            Start-Process $Url
            return $true
        }
        Start-Sleep -Milliseconds 300
    }
    return $false
}

Write-Host "========================================"
Write-Host "  פורטל ישיבה תיכונית - פתיחה מקומית"
Write-Host "========================================"
Write-Host ""
Write-Host "תיקייה: $ProjectRoot" -ForegroundColor Gray
Write-Host ""

if (-not (Test-Path (Join-Path $ProjectRoot "index.html"))) {
    Fail "לא נמצא index.html. הרץ את הקובץ מתוך תיקיית האתר."
}

$runningPort = Find-OurServer
if ($runningPort) {
    $url = "http://localhost:$runningPort/"
    Write-Host "האתר כבר רץ לוקאלית." -ForegroundColor Green
    Write-Host "  $url"
    Write-Host "  נפתח הדפדפן. האתרים האחרים שלך לא יושפעו."
    Write-Host ""
    Start-Process $url
    Read-Host "לחץ Enter כדי לסגור את החלון הזה"
    exit 0
}

$python = Get-PythonCommand
if (-not $python) {
    Fail "Python 3 לא נמצא. התקן מ-https://www.python.org והרץ שוב."
}

$Port = Get-FreePort
$Url = "http://localhost:$Port/"

Write-Host "מפעיל את האתר..."
Write-Host "  $Url"
if ($Port -ne $PreferredPort) {
    Write-Host "  פורט $PreferredPort תפוס על ידי אתר אחר, לכן האתר רץ על $Port." -ForegroundColor Yellow
} else {
    Write-Host "  פורט קבוע $PreferredPort - לא ייפתח אתר אחר במקומו." -ForegroundColor Gray
}
Write-Host "  הדפדפן ייפתח כשהאתר מוכן."
Write-Host "  לעצירה: Ctrl+C בחלון הזה."
Write-Host ""

$serverArgs = @()
$serverArgs += $python.Args
$serverArgs += @("-m", "http.server", "$Port", "--bind", "127.0.0.1", "--directory", $ProjectRoot)

$server = Start-Process -FilePath $python.File -ArgumentList $serverArgs -PassThru -WindowStyle Hidden
if (-not $server) {
    Fail "לא הצלחתי להפעיל את השרת המקומי."
}

try {
    $opened = Wait-AndOpen $Url $Port
    if ($server.HasExited) {
        Fail "השרת המקומי נעצר מיד אחרי ההפעלה."
    }
    if (-not $opened) {
        Fail "השרת עלה, אבל האתר לא נפתח. בדוק שאין חסימה מקומית ונסה שוב."
    }

    Write-Host "האתר פתוח בדפדפן." -ForegroundColor Green
    Write-Host "השאר את החלון הזה פתוח כל עוד אתה עובד על האתר."
    Write-Host ""

    while (-not $server.HasExited) {
        Start-Sleep -Seconds 1
    }

    Write-Host "השרת נעצר."
} finally {
    if ($server -and -not $server.HasExited) {
        Stop-Process -Id $server.Id -Force -ErrorAction SilentlyContinue
    }
}

Read-Host "לחץ Enter כדי לסגור"
