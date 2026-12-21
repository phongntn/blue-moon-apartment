param(
    [ValidateSet('Watch', 'Start', 'Stop', 'Status', 'Logs')] [string] $Action = 'Watch',
    [ValidateRange(1, 60)] [int] $IntervalSeconds = 2,
    [ValidateRange(1, 100)] [int] $Tail = 6,
    [switch] $Build
)

$ErrorActionPreference = 'Stop'
$projectRoot = Split-Path -Parent $PSScriptRoot
$composeArgs = @(
    '--ansi', 'never',
    '--project-name', 'blue-moon-data-sim',
    '-f', (Join-Path $projectRoot 'BE/database/local-db/compose.yaml'),
    '-f', (Join-Path $PSScriptRoot 'compose.yaml'),
    '--profile', 'app'
)

function Invoke-SimulatorCompose {
    param([string[]] $CommandArgs)
    docker compose @composeArgs @CommandArgs
    if ($LASTEXITCODE -ne 0) {
        throw "Docker Compose failed (exit $LASTEXITCODE)."
    }
}

function Start-Simulator {
    $startArgs = @('up', '-d', '--wait')
    if ($Build) { $startArgs += '--build' }
    $startArgs += 'simulator'
    Invoke-SimulatorCompose -CommandArgs $startArgs
}

function Stop-Simulator {
    Invoke-SimulatorCompose -CommandArgs @('stop', 'simulator')
}

function Show-SimulatorStatus {
    Write-Host "Blue Moon Simulator | $(Get-Date -Format 'HH:mm:ss dd/MM/yyyy')"
    Write-Host ''
    $statusLines = @(Invoke-SimulatorCompose -CommandArgs @('ps', '-a', '--format', '{{.Service}}|{{.Status}}', 'db', 'backend', 'simulator'))
    if ($statusLines.Count -eq 0) { Write-Host 'No simulator project containers found.' }
    foreach ($line in $statusLines) {
        $service, $status = $line -split '\|', 2
        Write-Host ('{0,-12} {1}' -f $service, $status)
    }
}

switch ($Action) {
    'Start' { Start-Simulator; return }
    'Stop' { Stop-Simulator; return }
    'Status' { Show-SimulatorStatus; return }
    'Logs' { Invoke-SimulatorCompose -CommandArgs @('logs', '--follow', '--tail', [string]$Tail, 'simulator'); return }
}

if ([Console]::IsInputRedirected -or [Console]::IsOutputRedirected) {
    Show-SimulatorStatus
    Invoke-SimulatorCompose -CommandArgs @('logs', '--no-log-prefix', '--tail', [string]$Tail, 'simulator')
    Write-Host 'Use -Action Start, Stop, Status or Logs for non-interactive control.'
    return
}

$message = ''
while ($true) {
    Clear-Host
    try {
        Show-SimulatorStatus
        Write-Host ''
        Invoke-SimulatorCompose -CommandArgs @('logs', '--no-log-prefix', '--tail', [string]$Tail, 'simulator')
    } catch {
        Write-Host $_.Exception.Message -ForegroundColor Red
    }
    if ($message) { Write-Host "`n$message" }
    Write-Host "`n[S] Start    [D] Stop    [Q] Quit (leave simulator as is)"

    $deadline = (Get-Date).AddSeconds($IntervalSeconds)
    while ((Get-Date) -lt $deadline -and -not [Console]::KeyAvailable) {
        Start-Sleep -Milliseconds 100
    }
    if (-not [Console]::KeyAvailable) { continue }

    try {
        switch ([Console]::ReadKey($true).Key) {
            'S' {
                Start-Simulator
                $message = 'Simulator started.'
            }
            'D' {
                Stop-Simulator
                $message = 'Simulator stopped. Backend and database are still available.'
            }
            'Q' { return }
        }
    } catch {
        $message = $_.Exception.Message
    }
}
