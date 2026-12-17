param(
    [string]$PostgresBin = 'C:\Program Files\PostgreSQL\18\bin',
    [string]$JavaHome = $env:JAVA_HOME,
    [string]$StateDirectory = (Join-Path $env:LOCALAPPDATA 'MedKlinikCursovaya'),
    [string]$LanAddress,
    [int]$DatabasePort = 55448,
    [string]$DatabaseUrl,
    [string]$DatabaseUser,
    [string]$DemoPassword,
    [int]$ApiPort = 8877,
    [switch]$RestartApi
)

$ErrorActionPreference = 'Stop'
$databaseConfig = Join-Path $StateDirectory 'database.json'
if (-not $DatabaseUrl -and (Test-Path -LiteralPath $databaseConfig)) {
    $config = Get-Content -LiteralPath $databaseConfig -Raw | ConvertFrom-Json
    $DatabaseUrl = [string]$config.url
    if (-not $DatabaseUser) { $DatabaseUser = [string]$config.user }
}
$databasePasswordFile = Join-Path $StateDirectory 'db-password.txt'
if ($DatabaseUrl) {
    if (-not $DatabaseUser) { throw "DatabaseUser is required with DatabaseUrl" }
    if (-not (Test-Path -LiteralPath $databasePasswordFile)) { throw "Put the database password into $databasePasswordFile" }
}
if (-not $JavaHome) { $JavaHome = 'C:\Program Files\Android\openjdk\jdk-21.0.8' }
$java = Join-Path $JavaHome 'bin\java.exe'
$lib = Join-Path $PSScriptRoot 'server\build\install\server\lib'
$scripts = Join-Path (Split-Path $PSScriptRoot -Parent) 'database'
$psql = Join-Path $PostgresBin 'psql.exe'
$pgCtl = Join-Path $PostgresBin 'pg_ctl.exe'
$pgData = Join-Path $StateDirectory 'pgdata'
$runtimeLib = Join-Path $StateDirectory 'api-lib'
$passwordFile = Join-Path $StateDirectory 'setup-password.txt'
$appPasswordFile = Join-Path $StateDirectory 'app-password.txt'
$appUser = 'medklinik_app'
$appDatabase = 'medklinik_demo'
$health = "http://127.0.0.1:$ApiPort/api/health"
$hostArguments = @('-h', '127.0.0.1', '-p', "$DatabasePort", '-w')
$connection = $hostArguments + @('-U', 'medklinik_setup')
$appConnection = $hostArguments + @('-U', $appUser)
$tlsStore = Join-Path $StateDirectory 'clinic-tls.p12'
$tlsPassword = Join-Path $StateDirectory 'clinic-tls-password.txt'
if ($LanAddress -and (!(Test-Path -LiteralPath $tlsStore) -or !(Test-Path -LiteralPath $tlsPassword))) {
    throw "The local HTTPS certificate is missing from $StateDirectory"
}

function New-PasswordFile([string]$Path) {
    $buffer = New-Object byte[] 24
    $random = [Security.Cryptography.RandomNumberGenerator]::Create()
    try { $random.GetBytes($buffer) } finally { $random.Dispose() }
    [IO.File]::WriteAllText($Path, ([BitConverter]::ToString($buffer) -replace '-', ''))
}

function Invoke-Checked([string]$Executable, [string[]]$Arguments) {
    $ErrorActionPreference = 'Continue'
    & $Executable @Arguments
    if ($LASTEXITCODE -ne 0) { throw "$(Split-Path $Executable -Leaf) exited with code $LASTEXITCODE" }
}

if (-not (Test-Path -LiteralPath $java)) { throw "Java was not found at $java" }
if (-not $DatabaseUrl -and -not (Test-Path -LiteralPath $psql)) { throw "PostgreSQL was not found at $PostgresBin" }
if (-not (Test-Path -LiteralPath $lib)) {
    $previousJava = $env:JAVA_HOME
    Push-Location $PSScriptRoot
    try {
        $env:JAVA_HOME = $JavaHome
        Invoke-Checked (Join-Path $PSScriptRoot 'gradlew.bat') @(':server:installDist')
    } finally { $env:JAVA_HOME = $previousJava; Pop-Location }
}

New-Item -ItemType Directory -Force -Path $StateDirectory | Out-Null
if (-not $DatabaseUrl) {
if (-not (Test-Path -LiteralPath (Join-Path $pgData 'PG_VERSION'))) {
    New-PasswordFile $passwordFile
    Invoke-Checked (Join-Path $PostgresBin 'initdb.exe') @('-D', $pgData, '-U', 'medklinik_setup',
        '--auth=scram-sha-256', '--encoding=UTF8', '--locale=C', "--pwfile=$passwordFile")
}

& $pgCtl status -D $pgData | Out-Null
if ($LASTEXITCODE -ne 0) {
    Invoke-Checked $pgCtl @('start', '-D', $pgData, '-l', (Join-Path $StateDirectory 'postgres.log'),
        '-o', "-h 127.0.0.1 -p $DatabasePort", '-w', '-t', '25')
}

$previousPassword = $env:PGPASSWORD
$previousEncoding = $env:PGCLIENTENCODING
try {
    $env:PGPASSWORD = [IO.File]::ReadAllText($passwordFile).Trim()
    $env:PGCLIENTENCODING = 'UTF8'
    if (-not (Test-Path -LiteralPath $appPasswordFile)) { New-PasswordFile $appPasswordFile }
    $appPassword = [IO.File]::ReadAllText($appPasswordFile).Trim()
    $roleExists = Invoke-Checked $psql ($connection + @('-XAt', '-d', 'postgres', '-c', "SELECT 1 FROM pg_roles WHERE rolname = '$appUser'"))
    if ($roleExists -ne '1') {
        Invoke-Checked $psql ($connection + @('-Xq', '-d', 'postgres', '-c', "CREATE ROLE $appUser LOGIN PASSWORD '$appPassword'"))
    }
    $databaseExists = Invoke-Checked $psql ($connection + @('-XAt', '-d', 'postgres', '-c', "SELECT 1 FROM pg_database WHERE datname = '$appDatabase'"))
    if ($databaseExists -ne '1') {
        Invoke-Checked (Join-Path $PostgresBin 'createdb.exe') ($connection + @('-O', $appUser, $appDatabase))
    }
    $env:PGPASSWORD = $appPassword
    $command = $appConnection + @('-X', '-q', '-v', 'ON_ERROR_STOP=1', '-d', $appDatabase)
    Invoke-Checked $psql ($command + @('-c', 'CREATE SCHEMA IF NOT EXISTS project'))
    $schemaExists = Invoke-Checked $psql ($command + @('-At', '-c', "SELECT to_regclass('project.appointment') IS NOT NULL"))
    if ($schemaExists -ne 't') {
        $localProperties = Join-Path $PSScriptRoot 'local.properties'
        if (-not $DemoPassword -and (Test-Path -LiteralPath $localProperties)) {
            $line = Get-Content -LiteralPath $localProperties | Where-Object { $_ -match '^demo\.password=(.+)$' } | Select-Object -First 1
            if ($line) { $DemoPassword = ($line -split '=', 2)[1].Trim() }
        }
        if (-not $DemoPassword) { throw 'Set demo.password in local.properties or pass -DemoPassword' }
        $arguments = $command + @('-c', "SET medklinik.demo_password = '$($DemoPassword -replace "'", "''")'")
        foreach ($file in Get-ChildItem -LiteralPath $scripts -Filter '0*.sql' | Sort-Object Name) {
            $arguments += @('-f', $file.FullName)
        }
        Invoke-Checked $psql $arguments
    }
} finally {
    $env:PGPASSWORD = $previousPassword
    $env:PGCLIENTENCODING = $previousEncoding
}
}

try { $response = Invoke-RestMethod $health -TimeoutSec 4 } catch { $response = $null }
$ready = $response.ok -eq $true
$listenAddressChanged = $ready -and [string]$response.lanAddress -ne [string]$LanAddress
$listening = netstat.exe -ano -p tcp | Select-String "127\.0\.0\.1:$ApiPort\s+0\.0\.0\.0:0\s+LISTENING\s+(\d+)"
if (($RestartApi -or $listenAddressChanged) -and $listening) {
    $serverPid = [int]$listening.Matches[0].Groups[1].Value
    $process = Get-CimInstance Win32_Process -Filter "ProcessId = $serverPid"
    if (-not ($process.CommandLine -and ($process.CommandLine.Contains($lib) -or $process.CommandLine.Contains($runtimeLib)) -and
        $process.CommandLine.Contains('ru.course.medklinik.server.MedServer'))) {
        throw "Port $ApiPort is used by another application"
    }
    Stop-Process -Id $serverPid -ErrorAction Stop
    Wait-Process -Id $serverPid -Timeout 8 -ErrorAction SilentlyContinue
    $ready = $false
}
if (-not $ready) {
    $files = Get-ChildItem -LiteralPath $lib -Filter '*.jar' -File | Sort-Object Name
    if (!$files) { throw "Server libraries were not found in $lib" }
    $hashes = $files | ForEach-Object { (Get-FileHash -LiteralPath $_.FullName).Hash }
    $sha = [Security.Cryptography.SHA256]::Create()
    try { $revision = [BitConverter]::ToString($sha.ComputeHash([Text.Encoding]::ASCII.GetBytes($hashes -join ''))).Replace('-', '') }
    finally { $sha.Dispose() }
    $activeLib = Join-Path $runtimeLib $revision.Substring(0, 24)
    New-Item -ItemType Directory -Force -Path $activeLib | Out-Null
    foreach ($file in $files) {
        $target = Join-Path $activeLib $file.Name
        if (!(Test-Path -LiteralPath $target) -or (Get-FileHash -LiteralPath $target).Hash -ne (Get-FileHash -LiteralPath $file.FullName).Hash) {
            Copy-Item -LiteralPath $file.FullName -Destination $target -Force
        }
    }
    $previousPort = $env:MED_PORT
    $previousDatabase = $env:MED_DB_URL
    $previousDbUser = $env:MED_DB_USER
    $previousDbPassword = $env:MED_DB_PASSWORD_FILE
    $previousLan = $env:MED_LAN_ADDRESS
    $previousStore = $env:MED_TLS_KEYSTORE
    $previousTlsPassword = $env:MED_TLS_PASSWORD_FILE
    try {
        $env:MED_PORT = "$ApiPort"
        if ($DatabaseUrl) {
            $env:MED_DB_URL = $DatabaseUrl
            $env:MED_DB_USER = $DatabaseUser
            $env:MED_DB_PASSWORD_FILE = $databasePasswordFile
        } else {
            $env:MED_DB_URL = "jdbc:postgresql://127.0.0.1:$DatabasePort/$appDatabase"
            $env:MED_DB_USER = $appUser
            $env:MED_DB_PASSWORD_FILE = $appPasswordFile
        }
        $env:MED_LAN_ADDRESS = $LanAddress
        $env:MED_TLS_KEYSTORE = $tlsStore
        $env:MED_TLS_PASSWORD_FILE = $tlsPassword
        $hostsFile = Join-Path $StateDirectory 'api-hosts.txt'
        Set-Content -LiteralPath $hostsFile -Value '127.0.0.1 localhost' -Encoding ASCII
        $server = Start-Process -FilePath $java -ArgumentList @(('"-Djdk.net.hosts.file={0}"' -f $hostsFile), '-cp', ('"{0}\*"' -f $activeLib), 'ru.course.medklinik.server.MedServer') `
            -WindowStyle Hidden -PassThru -RedirectStandardOutput (Join-Path $StateDirectory 'api.log') `
            -RedirectStandardError (Join-Path $StateDirectory 'api-error.log')
    } finally {
        $env:MED_PORT = $previousPort
        $env:MED_DB_URL = $previousDatabase
        $env:MED_DB_USER = $previousDbUser
        $env:MED_DB_PASSWORD_FILE = $previousDbPassword
        $env:MED_LAN_ADDRESS = $previousLan
        $env:MED_TLS_KEYSTORE = $previousStore
        $env:MED_TLS_PASSWORD_FILE = $previousTlsPassword
    }
    for ($attempt = 0; $attempt -lt 20; $attempt++) {
        try { $ready = (Invoke-RestMethod $health -TimeoutSec 2).ok } catch { $ready = $false }
        if ($ready) { break }
        if ($server.HasExited) { break }
        Start-Sleep -Milliseconds 300
    }
    if (-not $ready) { throw "Check the local API log at $StateDirectory\api-error.log" }
    if (-not $server.HasExited) { Set-Content -LiteralPath (Join-Path $StateDirectory 'api.pid') -Value $server.Id }
}

if ($DatabaseUrl) { Write-Output "MedKlinikCursovaya database: $DatabaseUrl ($DatabaseUser)" }
Write-Output "MedKlinikCursovaya API: $health"
if ($LanAddress) { Write-Output "MedKlinikCursovaya Wi-Fi: https://${LanAddress}:9443/api/health" }
