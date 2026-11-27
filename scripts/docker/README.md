# Prebuilds

Builds the N-API prebuilds for macOS, Windows, and Linux (x64 + arm64) from any host.
The targets match the prebuilds shipped by `tree-sitter`.

```sh
npm run prebuildify-mac        # → prebuilds/darwin-{x64,arm64}
npm run prebuildify-windows    # → prebuilds/win32-{x64,arm64}
npm run prebuildify-linux      # → prebuilds/linux-{x64,arm64}
npm run prebuildify-all        # all of the above

npm run prebuildify-mac -- --docker   # force the container build
```

## How it builds

For macOS and Windows, the script builds **natively** if the host can. Otherwise,
or if the native build fails, it **cross-compiles in a Linux container**. Linux is
always built in the container: a native build would require the build host's
newer glibc.

| Target  | Native requirements | Container toolchain |
|---------|---------------------|---------------------|
| macOS   | macOS with Xcode Command Line Tools and Python 3 | [`zig cc`](https://ziglang.org): bundles the macOS headers, so no Apple SDK is needed |
| Windows | Windows with VS Build Tools (MSVC x64 **and** ARM64 components) and Python 3 | `clang-cl` + `lld-link` with the MSVC CRT/SDK from [xwin](https://github.com/Jake-Shadle/xwin) |
| Linux   | n/a (container only) | `zig cc`, targeting glibc 2.17 |

The container builds produce the same thing as native node-gyp:

- the N-API entry point
- C++ exceptions enabled
- only system runtime dependencies: `libSystem` on macOS, `KERNEL32` on Windows (static CRT), and
  glibc ≥ 2.17 on Linux (static libc++, so there's no libstdc++ version requirement)

## Docker requirements

- Docker with Buildx (`docker buildx bake`) and a **Linux** engine. Docker Desktop
  on Windows must be in Linux-containers mode.
- Building the Windows image accepts the
  [Microsoft software license terms](https://go.microsoft.com/fwlink/?LinkId=2086102)
  for the MSVC CRT and SDK.
- To use a remote Docker host, set `DOCKER_CONTEXT`:

  ```sh
  docker context create build-host --docker "host=ssh://user@host"
  DOCKER_CONTEXT=build-host npm run prebuildify-windows
  ```

## Files

| Path | Purpose |
|------|---------|
| `../prebuildify.mjs` | Picks native or container and runs the build |
| `docker-bake.hcl` | Wires the shared stages into each platform build and writes the output to `prebuilds/` |
| `common.Dockerfile` | Shared stages: Node base image, `node-addon-api` from the lockfile, and Zig |
| `<platform>/Dockerfile` | Platform toolchain plus build, built on the shared stages (`macos/`, `windows/`, `linux/`) |
| `<platform>/compile.sh` | Compiles and links both arches inside the container |
| `/.dockerignore` (repo root) | Limits the build context to the sources the build needs |

To run a container build directly, or to override a tool version (`NODE_IMAGE`,
`ZIG_VERSION`, `LLVM_VERSION`, `XWIN_VERSION`):

```sh
docker buildx bake -f scripts/docker/docker-bake.hcl windows --set '*.args.LLVM_VERSION=20'
```
