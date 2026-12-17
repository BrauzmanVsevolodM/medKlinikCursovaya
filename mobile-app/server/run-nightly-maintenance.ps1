param(
    [string]$PostgresBin = 'C:\Program Files\PostgreSQL\18\bin',
    [string]$StateDirectory = (Join-Path $env:LOCALAPPDATA 'MedKlinikCursovaya'),
    [int]$DatabasePort = 55448
)

$ErrorActionPreference = 'Stop'
$log = Join-Path $StateDirectory 'maintenance.log'
$psql = Join-Path $PostgresBin 'psql.exe'
$databaseConfig = Join-Path $StateDirectory 'database.json'
$saved = @{}
foreach ($name in 'PGPASSWORD', 'PGCLIENTENCODING', 'PGCONNECT_TIMEOUT', 'LC_MESSAGES') {
    $saved[$name] = [Environment]::GetEnvironmentVariable($name)
}

function Write-MaintenanceLog([string]$Message) {
    Add-Content -LiteralPath $log -Value "$(Get-Date -Format 'yyyy-MM-dd HH:mm:ss') $Message" -Encoding UTF8
}

$exitCode = 0
try {
    if (-not (Test-Path -LiteralPath $psql)) { throw "PostgreSQL was not found at $PostgresBin" }

    if (Test-Path -LiteralPath $databaseConfig) {
        $config = Get-Content -LiteralPath $databaseConfig -Raw | ConvertFrom-Json
        if ([string]$config.url -notmatch '^jdbc:postgresql://([^:/?]+)(?::(\d+))?/([^?]+)') { throw 'Unsupported url in database.json' }
        $dbHost = $Matches[1]
        $dbPort = if ($Matches[2]) { $Matches[2] } else { '5432' }
        $dbName = $Matches[3]
        $dbUser = [string]$config.user
        $passwordFile = Join-Path $StateDirectory 'db-password.txt'
    } else {
        $dbHost = '127.0.0.1'
        $dbPort = "$DatabasePort"
        $dbName = 'medklinik_demo'
        $dbUser = 'medklinik_app'
        $passwordFile = Join-Path $StateDirectory 'app-password.txt'
    }

    $env:PGPASSWORD = [IO.File]::ReadAllText($passwordFile).Trim()
    $env:PGCLIENTENCODING = 'UTF8'
    $env:PGCONNECT_TIMEOUT = '30'
    $env:LC_MESSAGES = 'C'
    try { [Console]::OutputEncoding = [Text.Encoding]::UTF8 } catch { }

    $ErrorActionPreference = 'Continue'
    $output = @(& $psql -h $dbHost -p $dbPort -U $dbUser -w -d $dbName -X -v ON_ERROR_STOP=1 -At `
        -c 'CALL project.nightly_maintenance()' 2>&1 | ForEach-Object { "$_".Trim() } | Where-Object { $_ })
    $psqlCode = $LASTEXITCODE
    $ErrorActionPreference = 'Stop'

    if ($psqlCode -ne 0) { throw "psql exited with code ${psqlCode}: $($output -join ' | ')" }
    $noShow = $output | Where-Object { $_ -match '^\d+$' } | Select-Object -First 1
    if ($null -eq $noShow) { throw "Unexpected psql output: $($output -join ' | ')" }
    Write-MaintenanceLog "успех: помечено неявок $noShow ($dbHost/$dbName)"
} catch {
    $exitCode = 1
    Write-MaintenanceLog "ошибка: $(($_.Exception.Message -replace '\s+', ' ').Trim())"
} finally {
    foreach ($name in $saved.Keys) { [Environment]::SetEnvironmentVariable($name, $saved[$name]) }
}
exit $exitCode
