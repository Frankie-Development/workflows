# Local Builder silencioso (`run-local-builder.bat`)

Permite completar la **Etapa 4 (`release_local`)** de cualquier workflow de `Frankie-Development/workflows` directamente en tu PC Windows sin dejar un servicio consumiendo RAM todo el día.

## Cómo funciona

1. **Si la Etapa 4 (`4. Release ... (PC local)`) ya está en espera:** haces doble clic en `run-local-builder.bat`. Se ejecuta de forma completamente silenciosa (sin ventana de consola), toma el build pendiente, compila con los mismos GitHub Secrets, publica el Release y se cierra solo al terminar.
2. **Si el run quedó congelado en `Queued` en Ubuntu por más de 5 minutos:** si configuraste `github_token` en `local-builder.config.json`, el mismo doble clic detecta el atasco, destraba el workflow pasándolo directo a `runner_target=local` y lo compila al instante.

---

## Instalación única (5 minutos)

1. Abre PowerShell en esta carpeta y ejecuta el asistente:

```powershell
Set-ExecutionPolicy -Scope Process Bypass
.\setup-local-runner.ps1
```

2. Cuando te pida la URL destino:
   * **Recomendado (organización):** `https://github.com/Frankie-Development` — un solo runner en `C:\actions-runner` sirve para **todas** tus apps de la organización.
   * Obtén el token temporal en GitHub: **Organization Settings → Actions → Runners → New self-hosted runner → Windows x64**.
3. *(Opcional, recomendado para auto-rescate de `Queued > 5 min`)* Edita `local-builder.config.json` (ignorado por Git) y agrega:
   * `github_token`: un Fine-grained PAT con permiso **Actions: Read and write** sobre tus repos.
   * `watched_repos`: lista de repos a vigilar (ej. `["Frankie-Development/Cardeck"]`).

### Verificación

* En GitHub (**Organization Settings → Actions → Runners**) debe aparecer tu equipo con la etiqueta `local-builder` en estado `Offline` (normal: solo se conecta cuando haces doble clic en `run-local-builder.bat`).
* Para ver logs en vivo durante la primera prueba, ejecuta:

```powershell
.\run-local-builder.bat --console
```

* Los logs silenciosos siempre se guardan en `local-builder\local-builder.log`.
