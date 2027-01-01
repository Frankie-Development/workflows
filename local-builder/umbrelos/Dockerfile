FROM ubuntu:24.04

ARG DEBIAN_FRONTEND=noninteractive
ARG RUNNER_VERSION=2.323.0
ARG ANDROID_CMDLINE_TOOLS_VER=11076708
ARG INSTALL_INNO=true

ENV TZ=America/Lima \
    LANG=C.UTF-8 \
    LC_ALL=C.UTF-8 \
    JAVA_HOME=/usr/lib/jvm/java-21-openjdk-amd64 \
    ANDROID_HOME=/opt/android-sdk \
    ANDROID_SDK_ROOT=/opt/android-sdk \
    APPIMAGE_EXTRACT_AND_RUN=1 \
    OSXCROSS_ROOT=/opt/osxcross

# 1. Dependencias base, toolchain C/LLVM, libs GUI Linux (egui/eframe/rfd), Wine y Java 21
RUN dpkg --add-architecture i386 \
 && apt-get update \
 && apt-get install -y --no-install-recommends \
      ca-certificates curl wget git jq zip unzip tar xz-utils sudo file \
      build-essential pkg-config clang lld llvm cmake ninja-build \
      dpkg fakeroot squashfs-tools genisoimage \
      libxcb-render0-dev libxcb-shape0-dev libxcb-xfixes0-dev \
      libxkbcommon-dev libssl-dev libgtk-3-dev libatk1.0-dev \
      openjdk-21-jdk \
      xvfb wine wine64 wine32:i386 \
      libicu74 libkrb5-3 zlib1g \
 && rm -rf /var/lib/apt/lists/*

# 2. GitHub CLI (gh)
RUN mkdir -p -m 755 /etc/apt/keyrings \
 && curl -fsSL https://cli.github.com/packages/githubcli-archive-keyring.gpg \
      -o /etc/apt/keyrings/githubcli-archive-keyring.gpg \
 && chmod go+r /etc/apt/keyrings/githubcli-archive-keyring.gpg \
 && echo "deb [arch=$(dpkg --print-architecture) signed-by=/etc/apt/keyrings/githubcli-archive-keyring.gpg] https://cli.github.com/packages stable main" \
      > /etc/apt/sources.list.d/github-cli.list \
 && apt-get update \
 && apt-get install -y --no-install-recommends gh \
 && rm -rf /var/lib/apt/lists/*

# 3. Android SDK (command-line tools + platform-tools + build-tools 35 + platform 35)
RUN mkdir -p "${ANDROID_HOME}/cmdline-tools" \
 && curl -fsSL "https://dl.google.com/android/repository/commandlinetools-linux-${ANDROID_CMDLINE_TOOLS_VER}_latest.zip" \
      -o /tmp/cmdline-tools.zip \
 && unzip -q /tmp/cmdline-tools.zip -d "${ANDROID_HOME}/cmdline-tools" \
 && mv "${ANDROID_HOME}/cmdline-tools/cmdline-tools" "${ANDROID_HOME}/cmdline-tools/latest" \
 && rm -f /tmp/cmdline-tools.zip \
 && yes | "${ANDROID_HOME}/cmdline-tools/latest/bin/sdkmanager" --sdk_root="${ANDROID_HOME}" --licenses >/dev/null \
 && "${ANDROID_HOME}/cmdline-tools/latest/bin/sdkmanager" --sdk_root="${ANDROID_HOME}" \
      "platform-tools" \
      "platforms;android-35" \
      "build-tools;35.0.0"

# 4. appimagetool (para generar AppImage en Linux sin FUSE dentro de Docker)
RUN curl -fsSL "https://github.com/AppImage/appimagetool/releases/download/continuous/appimagetool-x86_64.AppImage" \
      -o /usr/local/bin/appimagetool \
 && chmod +x /usr/local/bin/appimagetool

# 5. Usuario no-root 'runner' con sudo sin contraseña
RUN useradd -m -s /bin/bash runner \
 && echo "runner ALL=(ALL) NOPASSWD:ALL" > /etc/sudoers.d/runner \
 && chmod 0440 /etc/sudoers.d/runner \
 && chown -R runner:runner "${ANDROID_HOME}"

# 6. GitHub Actions Runner (Linux x64)
RUN mkdir -p /home/runner/actions-runner \
 && curl -fsSL "https://github.com/actions/runner/releases/download/v${RUNNER_VERSION}/actions-runner-linux-x64-${RUNNER_VERSION}.tar.gz" \
      -o /tmp/actions-runner.tar.gz \
 && tar -xzf /tmp/actions-runner.tar.gz -C /home/runner/actions-runner \
 && rm -f /tmp/actions-runner.tar.gz \
 && chown -R runner:runner /home/runner/actions-runner

USER runner
WORKDIR /home/runner

ENV CARGO_HOME=/home/runner/.cargo \
    RUSTUP_HOME=/home/runner/.rustup \
    WINEPREFIX=/home/runner/.wine \
    PATH="/home/runner/.cargo/bin:${ANDROID_HOME}/cmdline-tools/latest/bin:${ANDROID_HOME}/platform-tools:${OSXCROSS_ROOT}/target/bin:${PATH}"

# 7. Rust stable + targets multiplataforma + cargo-xwin
RUN curl --proto '=https' --tlsv1.2 -sSf https://sh.rustup.rs \
      | sh -s -- -y --default-toolchain stable --profile minimal \
 && rustup target add \
      x86_64-unknown-linux-gnu \
      x86_64-pc-windows-msvc \
      i686-pc-windows-msvc \
      aarch64-pc-windows-msvc \
      aarch64-apple-darwin \
      x86_64-apple-darwin \
 && cargo install cargo-xwin --locked

# 8. Pre-instalar Inno Setup 7 en Wine (evita descargarlo en cada build)
RUN if [ "${INSTALL_INNO}" = "true" ]; then \
      curl -fsSL "https://github.com/jrsoftware/issrc/releases/download/is-7_1_1/innosetup-7.1.1-x64.exe" \
        -o /tmp/innosetup-7-x64.exe \
      && WINEDEBUG=-all xvfb-run -a wine /tmp/innosetup-7-x64.exe /VERYSILENT /SUPPRESSMSGBOXES /NORESTART /SP- /ALLUSERS \
      && rm -f /tmp/innosetup-7-x64.exe; \
    fi

COPY --chown=runner:runner entrypoint.sh /home/runner/entrypoint.sh
RUN sed -i 's/\r$//' /home/runner/entrypoint.sh && chmod +x /home/runner/entrypoint.sh

ENTRYPOINT ["/home/runner/entrypoint.sh"]
