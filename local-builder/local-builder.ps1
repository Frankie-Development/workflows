param(
    [switch]$VerboseConsole
)

$ErrorActionPreference = "Stop"
$ScriptDir = Split-Path -Parent $MyInvocation.MyCommand.Path
$ConfigPath = Join-Path $ScriptDir "local-builder.config.json"
$LogPath = Join-Path $ScriptDir "local-builder.log"

function Write-Log {
    param([string]$Message, [string]$Level = "INFO")
    $stamp = Get-Date -Format "yyyy-MM-dd HH:mm:ss"
    $line = "[$stamp] [$Level] $Message"
    Add-Content -Path $LogPath -Value $line -Encoding UTF8
    if ($VerboseConsole) {
        Write-Host $line
    }
}

function Show-TrayNotification {
    param(
        [string]$Title,
        [string]$Message,
        [ValidateSet("Info", "Warning", "Error")]
        [string]$IconType = "Info"
    )
    try {
        Add-Type -AssemblyName System.Windows.Forms
        Add-Type -AssemblyName System.Drawing
        $notify = New-Object System.Windows.Forms.NotifyIcon
        $notify.Icon = [System.Drawing.SystemIcons]::Information
        $notify.BalloonTipIcon = [System.Windows.Forms.ToolTipIcon]::$IconType
        $notify.BalloonTipTitle = $Title
        $notify.BalloonTipText = $Message
        $notify.Visible = $true
        $notify.ShowBalloonTip(5000)
        Start-Sleep -Milliseconds 1200
        $notify.Dispose()
    } catch {
        Write-Log "No se pudo mostrar notificación de Windows: $($_.Exception.Message)" "WARN"
    }
}

# Evitar instancias duplicadas si el usuario hace doble clic dos veces
$createdNew = $false
$mutex = New-Object System.Threading.Mutex($true, "Global\FrankieLocalBuilderMutex", [ref]$createdNew)
if (-not $createdNew) {
    Write-Log "Ya hay una instancia de local-builder ejecutándose." "WARN"
    Show-TrayNotification -Title "Local Builder" -Message "Ya hay un compilador local en ejecución." -IconType "Warning"
    exit 0
}

try {
    Write-Log "=== Iniciando Frankie Local Builder ==="

    if (-not (Test-Path $ConfigPath)) {
        $msg = "Falta local-builder.config.json. Ejecuta setup-local-runner.ps1 o copia local-builder.config.example.json."
        Write-Log $msg "ERROR"
        Show-TrayNotification -Title "Local Builder - Error" -Message $msg -IconType "Error"
        exit 1
    }

    $config = Get-Content -Path $ConfigPath -Raw -Encoding UTF8 | ConvertFrom-Json
    $runnerDirs = @($config.runner_dirs | Where-Object { $_ -and (Test-Path $_) })
    if ($runnerDirs.Count -eq 0) {
        $msg = "Ninguna ruta en runner_dirs existe. Ejecuta setup-local-runner.ps1 primero."
        Write-Log $msg "ERROR"
        Show-TrayNotification -Title "Local Builder - Error" -Message $msg -IconType "Error"
        exit 1
    }

    $queuedThreshold = if ($config.queued_threshold_minutes) { [int]$config.queued_threshold_minutes } else { 5 }
    $idleTimeout = if ($config.idle_timeout_minutes) { [int]$config.idle_timeout_minutes } else { 15 }
    $workflowFile = if ($config.workflow_file) { [string]$config.workflow_file } else { "release.yml" }
    $token = if ($config.github_token) { [string]$config.github_token } else { "" }
    $watchedRepos = @($config.watched_repos | Where-Object { $_ })

    $apiBase = "https://" + "api." + "github.com"

    # Paso 1: Revisión inteligente de runs en Queued (si hay github_token configurado)
    $rescuedCount = 0
    $readyLocalCount = 0

    if ($token.Trim().Length -gt 0 -and $watchedRepos.Count -gt 0) {
        $headers = @{
            "Authorization"        = "Bearer $($token.Trim())"
            "Accept"               = "application/vnd.github+json"
            "X-GitHub-Api-Version" = "2022-11-28"
            "User-Agent"           = "Frankie-Local-Builder"
        }

        foreach ($repo in $watchedRepos) {
            try {
                $runsUrl = "$apiBase/repos/$repo/actions/workflows/$workflowFile/runs?per_page=3"
                $runsResp = Invoke-RestMethod -Uri $runsUrl -Headers $headers -Method Get
                $activeRun = $runsResp.workflow_runs | Where-Object { $_.status -in @("queued", "in_progress", "waiting") } | Select-Object -First 1

                if (-not $activeRun) {
                    Write-Log "[$repo] Sin ejecuciones activas en $workflowFile."
                    continue
                }

                $jobsUrl = "$apiBase/repos/$repo/actions/runs/$($activeRun.id)/jobs"
                $jobsResp = Invoke-RestMethod -Uri $jobsUrl -Headers $headers -Method Get
                $jobs = @($jobsResp.jobs)

                # Si la etapa 4 (PC local) ya está esperando, NO cancelar nada
                $localJob = $jobs | Where-Object {
                    $_.status -eq "queued" -and ($_.name -match "PC local|release_local|local")
                } | Select-Object -First 1

                if ($localJob) {
                    $readyLocalCount++
                    Write-Log "[$repo] Run #$($activeRun.run_number) ya está esperando en etapa local ('$($localJob.name)'). Se completará el mismo run."
                    continue
                }

                # Si un job de nube (etapa 1/2/3) lleva >= queuedThreshold minutos atascado en Queued, rescatar a local
                $stuckCloudJob = $jobs | Where-Object { $_.status -eq "queued" } | Select-Object -First 1
                if ($stuckCloudJob) {
                    $createdUtc = [DateTime]::Parse($activeRun.created_at).ToUniversalTime()
                    $elapsedMin = ([DateTime]::UtcNow - $createdUtc).TotalMinutes
                    Write-Log ("[$repo] Run #$($activeRun.run_number) en Queued desde hace {0:N1} min (umbral: {1} min)." -f $elapsedMin, $queuedThreshold)

                    if ($elapsedMin -ge $queuedThreshold) {
                        Write-Log "[$repo] Rescatando run #$($activeRun.run_number) atascado -> cancelando cola congelada y disparando etapa local..." "WARN"
                        Invoke-RestMethod -Uri "$apiBase/repos/$repo/actions/runs/$($activeRun.id)/cancel" -Headers $headers -Method Post | Out-Null
                        Start-Sleep -Seconds 2

                        $dispatchBody = @{
                            ref    = "main"
                            inputs = @{
                                bump          = "auto"
                                runner_target = "local"
                            }
                        } | ConvertTo-Json -Depth 4

                        Invoke-RestMethod -Uri "$apiBase/repos/$repo/actions/workflows/$workflowFile/dispatches" -Headers $headers -Method Post -Body $dispatchBody -ContentType "application/json" | Out-Null
                        $rescuedCount++
                        Write-Log "[$repo] Workflow despachado directo a runner_target=local."
                    }
                }
            } catch {
                Write-Log "[$repo] Error al consultar GitHub API: $($_.Exception.Message)" "WARN"
            }
        }
    } else {
        Write-Log "Modo directo sin github_token: iniciando runner local para tomar cualquier etapa 4 en espera."
    }

    $startMsg = if ($rescuedCount -gt 0) {
        "Se rescataron $rescuedCount build(s) atascado(s). Compilando localmente en segundo plano..."
    } elseif ($readyLocalCount -gt 0) {
        "$readyLocalCount build(s) esperando en PC local. Compilando en segundo plano..."
    } else {
        "Runner local activo en segundo plano (espera máxima: $idleTimeout min)..."
    }
    Show-TrayNotification -Title "Frankie Local Builder" -Message $startMsg -IconType "Info"

    # Paso 2: Levantar el/los runner(s) self-hosted en segundo plano y cerrarlo automáticamente tras completar el job
    $completedJobs = 0
    $lastResult = "Idle"

    foreach ($dir in $runnerDirs) {
        $runCmd = Join-Path $dir "run.cmd"
        if (-not (Test-Path $runCmd)) {
            Write-Log "No se encontró run.cmd en $dir" "WARN"
            continue
        }

        Write-Log "Iniciando runner en: $dir"
        $psi = New-Object System.Diagnostics.ProcessStartInfo
        $psi.FileName = "cmd.exe"
        $psi.Arguments = "/c `"$runCmd`""
        $psi.WorkingDirectory = $dir
        $psi.UseShellExecute = $false
        $psi.CreateNoWindow = $true
        $psi.RedirectStandardOutput = $true
        $psi.RedirectStandardError = $true

        $proc = New-Object System.Diagnostics.Process
        $proc.StartInfo = $psi
        $null = $proc.Start()

        $deadline = (Get-Date).AddMinutes($idleTimeout)
        $jobRunning = $false
        $jobFinished = $false
        $outTask = $proc.StandardOutput.ReadLineAsync()
        $errTask = $proc.StandardError.ReadLineAsync()
        $outClosed = $false
        $errClosed = $false

        while (-not $proc.HasExited -or (-not $outClosed) -or (-not $errClosed)) {
            if (-not $outClosed -and $outTask.IsCompleted) {
                $outLine = $outTask.Result
                if ($null -ne $outLine) {
                    Write-Log "[runner] $outLine"

                    if ($outLine -match "Running job:") {
                        $jobRunning = $true
                        $deadline = (Get-Date).AddMinutes(35)
                    }
                    if ($outLine -match "Job .+ completed with result:\s*(\w+)") {
                        $lastResult = $Matches[1]
                        $completedJobs++
                        $jobFinished = $true
                        Write-Log "Job completado con resultado: $lastResult. Cerrando runner en 5s..."
                        Start-Sleep -Seconds 5
                        break
                    }
                    $outTask = $proc.StandardOutput.ReadLineAsync()
                } else {
                    $outClosed = $true
                }
            }

            if (-not $errClosed -and $errTask.IsCompleted) {
                $errLine = $errTask.Result
                if ($null -ne $errLine) {
                    Write-Log "[runner-err] $errLine" "WARN"
                    $errTask = $proc.StandardError.ReadLineAsync()
                } else {
                    $errClosed = $true
                }
            }

            if ($jobFinished) { break }
            if ((Get-Date) -gt $deadline) {
                $reason = if ($jobRunning) { "Tiempo máximo de ejecución agotado" } else { "Tiempo de espera agotado ($idleTimeout min) sin nuevos jobs" }
                Write-Log "$reason en $dir. Cerrando runner."
                break
            }

            Start-Sleep -Milliseconds 250
        }

        if (-not $proc.HasExited) {
            try {
                & taskkill /PID $proc.Id /T /F 2>$null | Out-Null
            } catch {
                $proc.Kill()
            }
        }
        $proc.Dispose()
    }

    if ($completedJobs -gt 0) {
        $icon = if ($lastResult -eq "Succeeded") { "Info" } else { "Warning" }
        Show-TrayNotification -Title "Frankie Local Builder" -Message "Build local finalizado: $lastResult ($completedJobs job)." -IconType $icon
    } else {
        Show-TrayNotification -Title "Frankie Local Builder" -Message "Sin builds pendientes en espera. Runner cerrado." -IconType "Info"
    }

    Write-Log "=== Frankie Local Builder finalizado (jobs=$completedJobs, resultado=$lastResult) ==="
} finally {
    $mutex.ReleaseMutex() | Out-Null
    $mutex.Dispose()
}
