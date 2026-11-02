# Run this beside lazycord.exe to register lazycord:// channel links for this user.
$ErrorActionPreference = 'Stop'
$Executable = (Resolve-Path (Join-Path $PSScriptRoot 'lazycord.exe')).Path
$ProtocolKey = 'HKCU:\Software\Classes\lazycord'
New-Item -Path $ProtocolKey -Force | Out-Null
Set-Item -Path $ProtocolKey -Value 'URL:Lazycord channel link'
New-ItemProperty -Path $ProtocolKey -Name 'URL Protocol' -Value '' -PropertyType String -Force | Out-Null
$CommandKey = New-Item -Path "$ProtocolKey\shell\open\command" -Force
Set-Item -Path $CommandKey.PSPath -Value ('"{0}" "%1"' -f $Executable)
Write-Host 'Registered lazycord:// channel links for the current user.'
