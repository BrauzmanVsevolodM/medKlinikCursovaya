param(
    [Parameter(Mandatory = $true)][guid]$InterfaceGuid,
    [string]$JavaHome = 'C:\Program Files\Android\openjdk\jdk-21.0.8'
)

$ErrorActionPreference = 'Stop'
Start-Transcript -Path (Join-Path $env:LOCALAPPDATA 'MedKlinikCursovaya\firewall-install.log') -Force | Out-Null
$name = 'MedKlinikCursovaya-HTTPS'
$adapter = Get-NetAdapter -Physical | Where-Object { [guid]$_.InterfaceGuid -eq $InterfaceGuid }
if (!$adapter) { throw 'The specified physical network adapter was not found' }
$java = Join-Path $JavaHome 'bin\java.exe'
if (!(Test-Path -LiteralPath $java)) { throw "Java was not found at $java" }

$config = @{
    Name = $name
    DisplayName = 'MedKlinikCursovaya HTTPS (Wi-Fi)'
    Direction = 'Inbound'
    Action = 'Allow'
    Enabled = 'True'
    Profile = 'Any'
    Protocol = 'TCP'
    LocalPort = 9443
    RemoteAddress = 'LocalSubnet'
    InterfaceAlias = $adapter.Name
    Program = $java
}
if (Get-NetFirewallRule -Name $name -ErrorAction SilentlyContinue) {
    Set-NetFirewallRule @config
} else { New-NetFirewallRule @config | Out-Null }

Get-NetFirewallRule -Name $name | Select-Object Name, Enabled, Direction, Action
Stop-Transcript | Out-Null
