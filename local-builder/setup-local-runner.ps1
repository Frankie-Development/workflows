<#
.SYNOPSIS
    Instala y registra el GitHub Actions Self-Hosted Runner en Windows con la etiqueta 'local-builder'.
    Recomendado registrarlo a nivel de Organización (ej. Frankie-Development) para que un solo runner
    atienda a todas tus apps automáticamente.
#>

$ErrorActionPreference = "Stop"
$ScriptDir = Split-Path -Parent $MyInvocation.MyCommand.Path

Write-Host ""
Write-Host "=== Configuración de Frankie Local Builder (Self-Hosted Runner) ===" -ForegroundColor Cyan
Write-Host ""

$runnerDir = Read-Host "Carpeta donde instalar el runner [C:\actions-runner]"
if ([string]::IsNullOrWhiteSpace($runnerDir)) { $runnerDir = "C:\actions-runner" }

$ghBase = "https://" + "github.com"
$apiBase = "https://" + "api." + "github.com"

Write-Host ""
Write-Host "URL destino en GitHub:" -ForegroundColor Yellow
Write-Host "  - Nivel Organización (recomendado para todas las apps): $ghBase/Frankie-Development"
Write-Host "  - Nivel Repositorio individual: $ghBase/Frankie-Development/Cardeck"
$targetUrl = Read-Host "Pega la URL de la organización o repositorio [$ghBase/Frankie-Development]"
if ([string]::IsNullOrWhiteSpace($targetUrl)) { $targetUrl = "$ghBase/Frankie-Development" }

Write-Host ""
Write-Host "En GitHub abre: Settings -> Actions -> Runners -> New self-hosted runner (Windows x64)" -ForegroundColor Yellow
Write-Host "Copia únicamente el --token temporal que muestra GitHub."
$regToken = Read-Host "Pega el registration token"
if ([string]::IsNullOrWhiteSpace($regToken)) {
    throw "El registration token es obligatorio."
}

$runnerName = Read-Host "Nombre de este runner [$env:COMPUTERNAME-local-builder]"
if ([string]::IsNullOrWhiteSpace($runnerName)) { $runnerName = "$env:COMPUTERNAME-local-builder" }

New-Item -ItemType Directory -Force -Path $runnerDir | Out-Null

# Descargar la última versión oficial de actions/runner para win-x64 si no existe config.cmd
$configCmd = Join-Path $runnerDir "config.cmd"
if (-not (Test-Path $configCmd)) {
    Write-Host "Buscando última versión de actions-runner (win-x64)..." -ForegroundColor Cyan
    $latest = Invoke-RestMethod -Uri "$apiBase/repos/actions/runner/releases/latest" -Headers @{ "User-Agent" = "Frankie-Local-Builder" }
    $asset = $latest.assets | Where-Object { $_.name -match "^actions-runner-win-x64-[0-9.]+\.zip$" } | Select-Object -First 1
    if (-not $asset) {
        throw "No se pudo encontrar el paquete win-x64 en GitHub."
    }

    $zipPath = Join-Path $runnerDir $asset.name
    Write-Host "Descargando $($asset.name)..." -ForegroundColor Cyan
    Invoke-WebRequest -Uri $asset.browser_download_url -OutFile $zipPath

    Write-Host "Extrayendo en $runnerDir..." -ForegroundColor Cyan
    Expand-Archive -Path $zipPath -DestinationPath $runnerDir -Force
    Remove-Item $zipPath -Force
}

Write-Host "Registrando runner con etiqueta 'local-builder' (modo bajo demanda, NO servicio permanente)..." -ForegroundColor Cyan
Push-Location $runnerDir
try {
    & .\config.cmd `
        --url $targetUrl `
        --token $regToken `
        --name $runnerName `
        --labels "local-builder" `
        --work "_work" `
        --unattended `
        --replace
} finally {
    Pop-Location
}

# Crear local-builder.config.json si aún no existe
$localCfg = Join-Path $ScriptDir "local-builder.config.json"
if (-not (Test-Path $localCfg)) {
    $cfgObj = [ordered]@{
        runner_dirs              = @($runnerDir)
        github_token             = ""
        queued_threshold_minutes = 5
        idle_timeout_minutes     = 15
        workflow_file            = "release.yml"
        watched_repos            = @(
            "Frankie-Development/Cardeck"
        )
    }
    $cfgObj | ConvertTo-Json -Depth 4 | Set-Content -Path $localCfg -Encoding UTF8
    Write-Host ""
    Write-Host "Creado $localCfg" -ForegroundColor Green
    Write-Host "Opcional: añade un github_token (Fine-grained PAT con Actions: Read and write) en ese archivo para rescatar runs atascados en Queued > 5 min automáticamente." -ForegroundColor Yellow
}

Write-Host ""
Write-Host "Listo! Cuando un release pase a la etapa local (o lleve >5 min en Queued), solo haz doble clic en:" -ForegroundColor Green
Write-Host "  $(Join-Path $ScriptDir 'run-local-builder.bat')" -ForegroundColor White
