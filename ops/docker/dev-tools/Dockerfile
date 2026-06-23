# ==============================================================================
# Dev toolbox — shellcheck, shellspec+kcov, Python (pyyaml + pytest), Node
#               (prettier + commitlint + spectral), and a read-only git facade.
#
# Build from project root (context doesn't matter):
#   docker build -t dev-tools -f ops/docker/dev-tools/Dockerfile .
#
# Run (mount the project root at /work):
#   docker run --rm -v "$(pwd):/work" --user "$(id -u):$(id -g)" dev-tools <command>
# ==============================================================================

# Ubuntu rather than Alpine: kcov requires glibc (ptrace/debug interfaces) and
# does not build reliably against musl libc. Everything else would work on Alpine.
FROM ubuntu:24.04

# Avoid interactive prompts during apt
ENV DEBIAN_FRONTEND=noninteractive

# ─── System packages ──────────────────────────────────────────────────────────
# binutils-dev / elfutils / libdw-dev / libcurl4-openssl-dev / libssl-dev: kcov compile-time deps
# python3 / python3-pip / python3-venv: Python toolchain
# curl / git / bash / jq: general utilities
RUN apt-get update && apt-get install -y --no-install-recommends \
        bash \
        binutils-dev \
        ca-certificates \
        cmake \
        curl \
        elfutils \
        g++ \
        gcc \
        git \
        jq \
        libcurl4-openssl-dev \
        libdw-dev \
        libssl-dev \
        libelf-dev \
        make \
        python3 \
        python3-pip \
        python3-venv \
        xz-utils \
    && rm -rf /var/lib/apt/lists/*

# ─── shellcheck ───────────────────────────────────────────────────────────────
ARG SHELLCHECK_VERSION=0.11.0
RUN curl -fsSL "https://github.com/koalaman/shellcheck/releases/download/v${SHELLCHECK_VERSION}/shellcheck-v${SHELLCHECK_VERSION}.linux.x86_64.tar.xz" \
        | tar -xJ --strip-components=1 -C /usr/local/bin "shellcheck-v${SHELLCHECK_VERSION}/shellcheck" \
    && chmod +x /usr/local/bin/shellcheck

# ─── kcov ─────────────────────────────────────────────────────────────────────
# Build from source — binary releases are not reliably available for Ubuntu 24.04
ARG KCOV_VERSION=43
RUN curl -fsSL "https://github.com/SimonKagstrom/kcov/archive/refs/tags/v${KCOV_VERSION}.tar.gz" \
        | tar -xz -C /tmp \
    && cmake -S "/tmp/kcov-${KCOV_VERSION}" -B /tmp/kcov-build \
        -DCMAKE_BUILD_TYPE=Release \
        -DCMAKE_INSTALL_PREFIX=/usr/local \
    && cmake --build /tmp/kcov-build --parallel "$(nproc)" \
    && cmake --install /tmp/kcov-build \
    && rm -rf /tmp/kcov-build "/tmp/kcov-${KCOV_VERSION}"

# ─── shellspec ────────────────────────────────────────────────────────────────
# shellspec locates its lib/libexec dirs relative to the script's own path
# (SHELLSPEC_ROOT="${SHELLSPEC_SELF%/*}"), so the full distribution must live
# together. We install to /opt/shellspec and symlink the binary.
ARG SHELLSPEC_VERSION=0.28.1
RUN curl -fsSL "https://github.com/shellspec/shellspec/archive/refs/tags/${SHELLSPEC_VERSION}.tar.gz" \
        | tar -xz -C /opt \
    && mv "/opt/shellspec-${SHELLSPEC_VERSION}" /opt/shellspec \
    && ln -s /opt/shellspec/shellspec /usr/local/bin/shellspec

# ─── Python packages ──────────────────────────────────────────────────────────
# pytest: test runner
# pytest-cov: coverage reporting (wraps coverage.py)
RUN pip3 install --no-cache-dir --break-system-packages \
        diff-cover \
        pyyaml \
        pytest \
        pytest-cov

# ─── Node.js ──────────────────────────────────────────────────────────────────
ARG NODE_MAJOR=22
RUN curl -fsSL "https://deb.nodesource.com/setup_${NODE_MAJOR}.x" | bash - \
    && apt-get install -y --no-install-recommends nodejs \
    && rm -rf /var/lib/apt/lists/*

# ─── prettier + commitlint + spectral ────────────────────────────────────────
# Installed globally so they are available as CLI commands without npxa
RUN npm install -g --no-fund --no-audit \
        @commitlint/cli \
        @stoplight/spectral-cli \
        prettier

# ─── git — safe directory + read-only facade ──────────────────────────────────
# Allow git to operate on any directory (needed when /work is a mounted volume)
RUN git config --system safe.directory '*'

# Wrapper that blocks tree-mutating subcommands
RUN printf '%s\n' \
        '#!/usr/bin/env bash' \
        'readonly _BLOCKED="commit|push|pull|fetch|merge|rebase|cherry-pick|revert|tag"' \
        'if [[ "${1:-}" =~ ^($_BLOCKED)$ ]]; then' \
        '  printf "git %s is disabled in this container\n" "$1" >&2' \
        '  exit 1' \
        'fi' \
        'exec /usr/bin/git "$@"' \
        > /usr/local/bin/git \
    && chmod +x /usr/local/bin/git

# ─── User ─────────────────────────────────────────────────────────────────────
# Set HOME to a world-writable directory so tools that need a home dir work
# correctly when the container is run with --user $(id -u):$(id -g).
ENV HOME=/tmp

# ─── Working directory ────────────────────────────────────────────────────────
WORKDIR /work
