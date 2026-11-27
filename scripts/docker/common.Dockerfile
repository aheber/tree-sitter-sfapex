# syntax=docker/dockerfile:1
# Shared stages for the prebuild cross-compiles, consumed by the platform
# Dockerfiles as named contexts (see docker-bake.hcl).

ARG NODE_IMAGE=node:22-trixie-slim

# Node + download tools. Node headers ship in /usr/local/include/node.
FROM ${NODE_IMAGE} AS base
RUN set -eux; \
    apt-get update; \
    apt-get install -y --no-install-recommends ca-certificates curl xz-utils; \
    rm -rf /var/lib/apt/lists/*

# node-addon-api headers, at the version pinned in the lockfile.
FROM base AS deps
WORKDIR /src
COPY package.json package-lock.json ./
RUN npm ci --omit=dev --omit=peer --ignore-scripts --no-audit --no-fund

# zig cc: cross-compiles to macOS and to Linux at a pinned glibc version.
FROM base AS zig
ARG ZIG_VERSION=0.17.1
RUN set -eux; \
    zig_pkg="zig-$(uname -m)-linux-${ZIG_VERSION}"; \
    curl -fsSL "https://ziglang.org/download/${ZIG_VERSION}/${zig_pkg}.tar.xz" | tar -xJ -C /opt; \
    ln -s "/opt/${zig_pkg}/zig" /usr/local/bin/zig; \
    zig version
