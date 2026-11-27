# syntax=docker/dockerfile:1
# Windows prebuilds via clang-cl/lld-link with the MSVC CRT + Windows SDK from xwin.

FROM base AS toolchain
ARG LLVM_VERSION=19
ARG XWIN_VERSION=0.10.0
RUN set -eux; \
    apt-get update; \
    apt-get install -y --no-install-recommends \
        clang-${LLVM_VERSION} lld-${LLVM_VERSION} llvm-${LLVM_VERSION}; \
    rm -rf /var/lib/apt/lists/*; \
    # clang picks its MSVC-compatible driver mode from the executable name
    ln -s /usr/bin/clang-${LLVM_VERSION} /usr/local/bin/clang-cl; \
    ln -s /usr/bin/lld-link-${LLVM_VERSION} /usr/local/bin/lld-link; \
    clang-cl --version; lld-link --version
# Running xwin accepts the Microsoft software license terms
# (https://go.microsoft.com/fwlink/?LinkId=2086102).
RUN set -eux; \
    xwin_pkg="xwin-${XWIN_VERSION}-$(uname -m)-unknown-linux-musl"; \
    curl -fsSL "https://github.com/Jake-Shadle/xwin/releases/download/${XWIN_VERSION}/${xwin_pkg}.tar.gz" \
        | tar -xz -C /usr/local/bin --strip-components=1 "${xwin_pkg}/xwin"; \
    xwin --accept-license --arch x86_64,aarch64 splat --output /xwin; \
    rm -rf .xwin-cache /usr/local/bin/xwin
# node.lib import libraries (N-API symbols are imported from node.exe).
RUN set -eux; \
    v="$(node -p process.version)"; \
    for arch in x64 arm64; do \
        mkdir -p "/node-lib/$arch"; \
        curl -fsSL -o "/node-lib/$arch/node.lib" "https://nodejs.org/dist/$v/win-$arch/node.lib"; \
    done

FROM toolchain AS build
WORKDIR /src
COPY --from=deps /src/node_modules node_modules
COPY . .
RUN bash scripts/docker/windows/compile.sh /out

FROM scratch
COPY --from=build /out/ /
