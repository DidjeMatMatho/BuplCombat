# Joue une manche complete entre plusieurs processus Godot sur cette machine.
#   powershell -File tests\run_lan_test.ps1 -Godot C:\chemin\godot_console.exe
param([Parameter(Mandatory)][string]$Godot, [int]$Clients = 7)

$project = Split-Path $PSScriptRoot -Parent
$logs = Join-Path $env:TEMP "bupl_lan_test"
New-Item -ItemType Directory -Force $logs | Out-Null

function Start-Player([string]$Name, [string]$Role) {
    $a = "--headless --path `"$project`" --script res://tests/test_lan.gd -- --role=$Role --name=$Name --clients=$Clients"
    $p = Start-Process $Godot $a -PassThru -NoNewWindow -RedirectStandardOutput "$logs\$Name.log" -RedirectStandardError "$logs\$Name.err"
    $null = $p.Handle   # sinon ExitCode reste vide sous PowerShell 5.1
    $p
}

$all = @(Start-Player "Hote" "host")
Start-Sleep -Seconds 1
for ($i = 1; $i -le $Clients; $i++) { $all += Start-Player "C$i" "client" }
$all | ForEach-Object { if (-not $_.WaitForExit(130000)) { $_.Kill() } }

$failed = 0
foreach ($n in @("Hote") + (1..$Clients | ForEach-Object { "C$_" })) {
    $line = Get-Content "$logs\$n.log" -Encoding UTF8 | Select-String "^(ok|ECHEC)"
    if ("$line" -notmatch "^ok") { $failed++ }
    "$n -> $line"
    Get-Content "$logs\$n.err" -Encoding UTF8 | Select-String "ERROR" -Context 0, 2 | Select-Object -First 4
}
if ($failed) { "ECHECS : $failed"; exit 1 } else { "TEST LAN REUSSI" }
