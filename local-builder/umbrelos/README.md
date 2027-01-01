# GitHub Actions Self-Hosted Runner para UmbrelOS (Docker)

Contenedor Linux (`x86_64`) pensado como **respaldo local en UmbrelOS** para los workflows de `Frankie-Devs/workflows`.

## Qué incluye listo de fábrica

| Plataforma | Herramientas preinstaladas |
| :--- | :--- |
| **Android** | OpenJDK 21 + Android SDK (`platform-tools`, `platforms;android-35`, `build-tools;35.0.0`) + caché persistente de Gradle |
| **Linux (`x64`)** | Rust stable + dependencias GUI (`egui`/`eframe`/`rfd`) + `dpkg` + `appimagetool` (`APPIMAGE_EXTRACT_AND_RUN=1`, sin FUSE) |
| **Windows (`x64`, `x86`, `arm64`)** | `cargo-xwin` + targets MSVC + Wine + `xvfb-run` + **Inno Setup 7** preinstalado |
| **macOS (opcional)** | Targets `aarch64-apple-darwin` y `x86_64-apple-darwin` + `llvm-lipo` + `genisoimage`; solo requiere montar `/opt/osxcross` en `docker-compose.yml` |

---

## Despliegue en UmbrelOS

> **Requisito:** servidor/mini-PC **x86_64** (necesario para Wine + Inno Setup 7 y la imagen base x64).

1. Copia la carpeta `local-builder/umbrelos/` a tu servidor UmbrelOS (por ejemplo en `~/runners/frankie-builder`).
2. Crea tu archivo `.env` a partir de la plantilla:

```bash
cp env.example .env
nano .env
```

3. Completa `RUNNER_URL` (por defecto `https://github.com/Frankie-Devs`) y **una** de las dos credenciales:
   * `GITHUB_PAT` *(recomendado)*: PAT con permiso de runners de organización (`Self-hosted runners: Read and write`).
   * `RUNNER_TOKEN`: token temporal copiado desde **Organization Settings → Actions → Runners → New self-hosted runner**.
4. Construye y levanta el contenedor:

```bash
docker compose up -d --build
```

5. Verifica los logs de registro:

```bash
docker compose logs -f github-runner
```

En pocos segundos aparecerá en GitHub bajo **Organization Settings → Actions → Runners** con las etiquetas `self-hosted`, `Linux`, `X64`, `local-builder` en estado **Idle**.

---

## Cómo se activa desde tus workflows

* **Prioridad siempre en la nube:** `rust-release.yml` y `android-release.yml` intentan primero GitHub Actions (`windows-latest`, `macos-14`, `ubuntu-22.04`).
* **Respaldo automático:** si GitHub Actions está degradado o falla, el workflow deriva automáticamente al runner `[self-hosted, Linux, local-builder]` (o `[self-hosted, local-builder]` en Windows, que detecta `runner.os == 'Linux'` y usa `cargo-xwin` + Wine).
* **Forzar ejecución local:** al lanzar `workflow_dispatch`, elige `runner_target: local`.
