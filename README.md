<div align="center">

<br/>

<img src="assets/logo.svg" alt="Frankie-Development Workflows icon" width="120" />

# Frankie-Development Workflows

### Pipelines Reutilizables de 4 Etapas con Respaldo Local Silencioso

<br/>

[![Android](https://img.shields.io/badge/Android-8.0%2B-3DDC84?style=for-the-badge&logo=android&logoColor=white&labelColor=0d1117)](#android)
[![Windows](https://img.shields.io/badge/Windows-10%2F11-0078D6?style=for-the-badge&labelColor=0d1117)](#rust)
[![Linux](https://img.shields.io/badge/Linux-Ubuntu-FCC624?style=for-the-badge&logo=linux&logoColor=white&labelColor=0d1117)](#arquitectura)

<br/>

[**Arquitectura**](#arquitectura) · [**Android**](#android) · [**Rust**](#rust) · [**Local Builder**](#local-builder)

<br/>

</div>

> [!NOTE]
> Este repositorio debe ser **público** para que cualquier app (pública o privada, en cualquier organización o cuenta personal) pueda invocar sus workflows con `workflow_call`. No almacena código de apps ni secretos: cada repositorio pasa sus propios Secrets al ejecutar.

---

<div align="center">

<h1><a id="arquitectura"></a>Arquitectura de 4 Etapas</h1>

<table>
  <tr>
    <td width="50%" valign="top">

#### Resiliencia en la Nube
- **Etapa 1 — `check_status`:** Consulta el estado oficial de **GitHub Actions** antes de compilar. Si reporta degradación o incidente, salta directo a tu PC local en el mismo run.
- **Etapa 2 — Runner principal:** Compila en `ubuntu-latest` (Android) o `windows-latest` (Rust) con `timeout-minutes` controlado.
- **Etapa 3 — Pool de respaldo:** Si la Etapa 2 falla o expira, reintenta automáticamente en `ubuntu-22.04` / `windows-2022`.

    </td>
    <td width="50%" valign="top">

#### Seguridad y Respaldo Local
- **Etapa 4 — `release_local`:** Si fallan las etapas en la nube o eliges `runner_target=local`, espera al runner `[self-hosted, local-builder]` activado por tu `.bat` silencioso.
- **Cero tags huérfanos:** El commit `chore(release): vX.Y.Z [skip ci]`, el tag y la sincronización de `develop` solo se ejecutan **después** de que la compilación y los checksums `SHA256SUMS.txt` terminen sin errores.
- **Notas OTA limpias:** Genera secciones *Novedades* y *Mejoras y correcciones* desde Conventional Commits, sin `Full Changelog`.

    </td>
  </tr>
</table>

</div>

---

<div align="center">

<h1><a id="android"></a>Uso en Apps Android</h1>

</div>

Copia [`templates/caller-android-release.yml`](templates/caller-android-release.yml) como `.github/workflows/release.yml` en tu repositorio Android y ajusta `app_name` y `apk_prefix`:

```yaml
jobs:
  release:
    uses: Frankie-Development/workflows/.github/workflows/android-release.yml@main
    with:
      app_name: "Cardeck"
      apk_prefix: "Cardeck"
      bump: ${{ github.event.inputs.bump || 'auto' }}
      exact_version: ${{ github.event.inputs.exact_version || '' }}
      runner_target: ${{ github.event.inputs.runner_target || 'auto' }}
    secrets:
      ANDROID_KEYSTORE_BASE64: ${{ secrets.ANDROID_KEYSTORE_BASE64 }}
      ANDROID_KEYSTORE_PASSWORD: ${{ secrets.ANDROID_KEYSTORE_PASSWORD }}
      ANDROID_KEY_ALIAS: ${{ secrets.ANDROID_KEY_ALIAS }}
      ANDROID_KEY_PASSWORD: ${{ secrets.ANDROID_KEY_PASSWORD }}
      RELEASES_REPO_TOKEN: ${{ secrets.RELEASES_REPO_TOKEN }}
```

---

<div align="center">

<h1><a id="rust"></a>Uso en Apps Rust</h1>

</div>

Copia [`templates/caller-rust-release.yml`](templates/caller-rust-release.yml) como `.github/workflows/release.yml` en tu repositorio Rust. Cada repositorio decide qué plataformas y splits activar (por defecto solo compila Windows simple):

```yaml
jobs:
  release:
    uses: Frankie-Development/workflows/.github/workflows/rust-release.yml@main
    with:
      app_name: "MiAppRust"
      binary_name: "mi-app-rust"
      artifact_prefix: "mi-app-rust"
      # Windows: splits Inno Setup 7 (x64, x86, arm64, universal) + Portable Universal (1 solo .exe)
      inno_iss_path: "packaging/windows/installer.iss"
      inno_arches: "x64,x86,arm64,universal"
      portable_universal: true
      portable_universal_arch: "x86"
      # macOS (opcional): .dmg Apple Silicon, Intel y/o Universal
      enable_macos: true
      macos_arches: "silicon,intel,universal"
      # Linux (opcional): x64 y/o arm64 en .AppImage, .deb y/o .tar.gz
      enable_linux: true
      linux_arches: "x64,arm64"
      linux_formats: "tar.gz,deb,appimage"
      bump: ${{ github.event.inputs.bump || 'auto' }}
      exact_version: ${{ github.event.inputs.exact_version || '' }}
      runner_target: ${{ github.event.inputs.runner_target || 'auto' }}
    secrets:
      RELEASES_REPO_TOKEN: ${{ secrets.RELEASES_REPO_TOKEN }}
      PRIVATE_DEPS_TOKEN: ${{ secrets.PRIVATE_DEPS_TOKEN }}
```

---

<div align="center">

<h1><a id="local-builder"></a>Local Builder Silencioso</h1>

</div>

Consulta [`local-builder/README.md`](local-builder/README.md) para registrar tu PC una sola vez con `setup-local-runner.ps1` y usar `run-local-builder.bat` cuando GitHub Actions esté degradado o en espera.
