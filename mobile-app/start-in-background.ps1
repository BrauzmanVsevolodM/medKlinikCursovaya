param([guid]$LanInterface)

$ErrorActionPreference = 'Stop'
$state = Join-Path $env:LOCALAPPDATA 'MedKlinikCursovaya'
$log = Join-Path $state 'background.log'
$statusFile = Join-Path $state 'background-status.json'
$bootstrap = Join-Path $PSScriptRoot 'start-demo.ps1'
$powershell = Join-Path $PSHOME 'powershell.exe'
$health = 'http://127.0.0.1:8877/api/health'

New-Item -ItemType Directory -Force -Path $state | Out-Null
if ((Test-Path -LiteralPath $log) -and (Get-Item -LiteralPath $log).Length -gt 524288) {
    Move-Item -LiteralPath $log -Destination (Join-Path $state 'background.previous.log') -Force
}

function Get-ClinicApi {
    try { return (Invoke-RestMethod -Uri $health -TimeoutSec 3 -ErrorAction Stop) }
    catch { return $null }
}

function Write-ClinicLog([string]$Message) {
    Add-Content -LiteralPath $log -Value "$(Get-Date -Format s) $Message" -Encoding UTF8
}

function Get-ClinicLanAddress {
    if ($LanInterface -eq [guid]::Empty) { return }
    $adapter = Get-NetAdapter -Physical | Where-Object { [guid]$_.InterfaceGuid -eq $LanInterface -and $_.Status -eq 'Up' }
    if (!$adapter) { return }
    Get-NetIPAddress -InterfaceIndex $adapter.ifIndex -AddressFamily IPv4 -ErrorAction SilentlyContinue |
        Where-Object { $_.AddressState -eq 'Preferred' -and $_.IPAddress -match '^(10\.|192\.168\.|172\.(1[6-9]|2[0-9]|3[01])\.)' } |
        Select-Object -First 1 -ExpandProperty IPAddress
}

function Start-ClinicBackend([string]$Address) {
    $args = '-NoLogo -NoProfile -NonInteractive -File "{0}"' -f $bootstrap
    if ($Address) { $args += ' -LanAddress "{0}"' -f $Address }
    $launcher = Start-Process -FilePath $powershell -ArgumentList $args -WindowStyle Hidden -PassThru `
        -RedirectStandardOutput (Join-Path $state 'bootstrap.log') `
        -RedirectStandardError (Join-Path $state 'bootstrap-error.log')
    [void]$launcher.Handle
    $deadline = (Get-Date).AddSeconds(65)
    do {
        if ($launcher.WaitForExit(500)) {
            if ($launcher.ExitCode -eq 0) { return }
            throw 'Backend startup failed. See bootstrap.log and bootstrap-error.log.'
        }
    } while ((Get-Date) -lt $deadline)

    Stop-Process -Id $launcher.Id -ErrorAction SilentlyContinue
    throw 'Backend startup timed out. See bootstrap.log and bootstrap-error.log.'
}

$configuredOn = $null
$nextStart = [datetime]::MinValue
$lastState = ''
Write-ClinicLog 'Background service started'
while ($true) {
    $api = Get-ClinicApi
    $address = Get-ClinicLanAddress
    $now = Get-Date
    if ((!$api.ok -or [string]$api.lanAddress -ne [string]$address -or $configuredOn -ne $now.Date) -and $now -ge $nextStart) {
        $nextStart = $now.AddSeconds(25)
        try {
            Start-ClinicBackend $address
            $api = Get-ClinicApi
            if ($api.ok) { $configuredOn = $now.Date }
        } catch { Write-ClinicLog $_.Exception.Message }
    }

    $currentState = "api=$([bool]$api.ok) lan=$($api.lanAddress)"
    if ($currentState -ne $lastState) {
        Write-ClinicLog $currentState
        @{ api = [bool]$api.ok; lan = $api.lanAddress; updated_at = (Get-Date -Format o) } |
            ConvertTo-Json -Compress | Set-Content -LiteralPath $statusFile -Encoding UTF8
        $lastState = $currentState
    }
    Start-Sleep -Seconds 4
}
