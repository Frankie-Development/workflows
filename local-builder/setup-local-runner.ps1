<#
.SYNOPSIS
    Instala y registra el GitHub Actions Self-Hosted Runner en Windows con la etiqueta 'local-builder'.
    Recomendado registrarlo a nivel de Organización (ej. Frankie-Development) para que un solo runner
    atienda a todas tus apps automáticamente.
#>

$ErrorActionPreference = "Stop"
$ScriptDir = Split-Path -Parent $MyInvocation.MyCommand.Path

function Get-LatestRunnerVersion {
    param([string]$GhBase)
    [Net.ServicePointManager]::SecurityProtocol = [Net.SecurityProtocolType]::Tls12
    $url = "$GhBase/actions/runner/releases/latest"
    try {
        $req = [System.Net.HttpWebRequest]::Create($url)
        $req.Method = "GET"
        $req.AllowAutoRedirect = $false
        $req.UserAgent = "Frankie-Local-Builder"
        $req.Timeout = 15000
        $resp = $req.GetResponse()
        try {
            $loc = $resp.Headers["Location"]
            if ($loc -and $loc -match "/tag/v([0-9]+\.[0-9]+\.[0-9]+)") {
                return $Matches[1]
            }
        } finally {
            $resp.Close()
        }
    } catch [System.Net.WebException] {
        $webResp = $_.Exception.Response
        if ($webResp) {
            try {
                $loc = $webResp.Headers["Location"]
                if ($loc -and $loc -match "/tag/v([0-9]+\.[0-9]+\.[0-9]+)") {
                    return $Matches[1]
                }
            } finally {
                $webResp.Close()
            }
        }
    } catch {
        # Se pedirá la versión manualmente si falla la resolución automática
    }
    return $null
}

Write-Host ""
Write-Host "=== Configuración de Frankie Local Builder (Self-Hosted Runner) ===" -ForegroundColor Cyan
Write-Host ""

$runnerDir = Read-Host "Carpeta donde instalar el runner [C:\actions-runner]"
if ([string]::IsNullOrWhiteSpace($runnerDir)) { $runnerDir = "C:\actions-runner" }
$runnerDir = $runnerDir.Trim()

$ghBase = "https://" + "github.com"

Write-Host ""
Write-Host "URL destino en GitHub:" -ForegroundColor Yellow
Write-Host "  - Nivel Organización (recomendado para todas las apps): $ghBase/Frankie-Development"
Write-Host "  - Nivel Repositorio individual: $ghBase/Frankie-Development/Cardeck"
$targetUrl = Read-Host "Pega la URL de la organización o repositorio [$ghBase/Frankie-Development]"
if ([string]::IsNullOrWhiteSpace($targetUrl)) { $targetUrl = "$ghBase/Frankie-Development" }
$targetUrl = $targetUrl.Trim().TrimEnd('/')

Write-Host ""
Write-Host "En GitHub abre: Settings -> Actions -> Runners -> New self-hosted runner (Windows x64)" -ForegroundColor Yellow
Write-Host "Copia únicamente el --token temporal que muestra GitHub."
$regToken = Read-Host "Pega el registration token"
if ([string]::IsNullOrWhiteSpace($regToken)) {
    throw "El registration token es obligatorio."
}
$regToken = $regToken.Trim()

$runnerName = Read-Host "Nombre de este runner [$env:COMPUTERNAME-local-builder]"
if ([string]::IsNullOrWhiteSpace($runnerName)) { $runnerName = "$env:COMPUTERNAME-local-builder" }
$runnerName = $runnerName.Trim()

New-Item -ItemType Directory -Force -Path $runnerDir | Out-Null

# Descargar la última versión oficial de actions/runner para win-x64 sin usar api.github.com (evita rate limit 60/h)
$configCmd = Join-Path $runnerDir "config.cmd"
if (-not (Test-Path $configCmd)) {
    Write-Host "Resolviendo última versión de actions-runner (win-x64)..." -ForegroundColor Cyan
    $ver = Get-LatestRunnerVersion -GhBase $ghBase

    if (-not $ver) {
        Write-Host "No se pudo detectar la versión automáticamente." -ForegroundColor Yellow
        $verInput = Read-Host "Escribe la versión que muestra GitHub en 'Download' (ej. 2.323.0)"
        $ver = $verInput.Trim().TrimStart('v')
        if ($ver -notmatch "^[0-9]+\.[0-9]+\.[0-9]+$") {
            throw "Versión inválida: '$verInput'. Usa formato X.Y.Z (ej. 2.323.0)."
        }
    }

    $assetName = "actions-runner-win-x64-$ver.zip"
    $downloadUrl = "$ghBase/actions/runner/releases/download/v$ver/$assetName"
    $zipPath = Join-Path $runnerDir $assetName

    Write-Host "Descargando $assetName..." -ForegroundColor Cyan
    [Net.ServicePointManager]::SecurityProtocol = [Net.SecurityProtocolType]::Tls12
    Invoke-WebRequest -Uri $downloadUrl -OutFile $zipPath -UseBasicParsing

    Write-Host "Extrayendo en $runnerDir..." -ForegroundColor Cyan
    Expand-Archive -Path $zipPath -DestinationPath $runnerDir -Force
    Remove-Item $zipPath -Force
}

# Verificar si ya existe un runner configurado en esta carpeta
$existingRunnerFile = Join-Path $runnerDir ".runner"
if (Test-Path $existingRunnerFile) {
    Write-Host ""
    Write-Host "Aviso: '$runnerDir' ya tiene un runner configurado:" -ForegroundColor Yellow
    try {
        $prevInfo = Get-Content -Path $existingRunnerFile -Raw -Encoding UTF8 | ConvertFrom-Json
        Write-Host "  - Nombre: $($prevInfo.agentName)" -ForegroundColor Gray
        Write-Host "  - Destino: $($prevInfo.gitHubUrl)" -ForegroundColor Gray
    } catch {
        Write-Host "  (No se pudo leer el detalle de .runner)" -ForegroundColor Gray
    }
    $answer = Read-Host "¿Limpiar esa configuración local y volver a registrar aquí? (S/N)"
    if ($answer -notmatch "^[sSyY]$") {
        throw "Operación cancelada. Vuelve a ejecutar el script eligiendo otra carpeta (ej. C:\actions-runner-frankie)."
    }
    Remove-Item `
        (Join-Path $runnerDir ".runner"), `
        (Join-Path $runnerDir ".credentials"), `
        (Join-Path $runnerDir ".credentials_rsaparams") `
        -Force -ErrorAction SilentlyContinue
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
    if ($LASTEXITCODE -ne 0) {
        throw "config.cmd falló con código de salida $LASTEXITCODE. Revisa el token (caduca en ~1 hora) y la URL destino."
    }
} finally {
    Pop-Location
}

# Crear o actualizar local-builder.config.json con la carpeta recién registrada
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
} else {
    try {
        $existingCfg = Get-Content -Path $localCfg -Raw -Encoding UTF8 | ConvertFrom-Json
        $dirs = @($existingCfg.runner_dirs | Where-Object { $_ })
        if ($dirs -notcontains $runnerDir) {
            $dirs += $runnerDir
            $existingCfg.runner_dirs = $dirs
            $existingCfg | ConvertTo-Json -Depth 4 | Set-Content -Path $localCfg -Encoding UTF8
            Write-Host ""
            Write-Host "Agregada '$runnerDir' a runner_dirs en $localCfg" -ForegroundColor Green
        }
    } catch {
        Write-Host "Aviso: no se pudo actualizar $localCfg automáticamente ($($_.Exception.Message))." -ForegroundColor Yellow
    }
}

Write-Host ""
Write-Host "Listo! Cuando un release pase a la etapa local (o lleve >5 min en Queued), solo haz doble clic en:" -ForegroundColor Green
Write-Host "  $(Join-Path $ScriptDir 'run-local-builder.bat')" -ForegroundColor White
