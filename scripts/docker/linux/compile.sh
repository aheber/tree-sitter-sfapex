#!/usr/bin/env bash
# Runs inside the build stage of linux/Dockerfile. Targets glibc 2.17 (the same
# floor as tree-sitter's own Linux prebuilds) and links libc++ statically, so
# the only runtime dependency is glibc itself.
#
# Usage: compile.sh <out-dir>   -> <out-dir>/linux-{x64,arm64}/tree-sitter-sfapex.node
set -euo pipefail

out="${1:?usage: compile.sh <out-dir>}"
glibc="${GLIBC_VERSION:-2.17}"
grammars=(apex soql sosl sflog)
napi_dir="$(node -p "require('node-addon-api').include_dir")"

# Zig's cache must be writable; keep it out of the source tree.
export ZIG_GLOBAL_CACHE_DIR=/tmp/zig-cache ZIG_LOCAL_CACHE_DIR=/tmp/zig-cache

for arch in x64 arm64; do
  case "$arch" in
    x64)   target="x86_64-linux-gnu.$glibc" ;;
    arm64) target="aarch64-linux-gnu.$glibc" ;;
  esac

  echo "==> linux-$arch ($target)"
  obj="/tmp/obj/$arch"
  mkdir -p "$obj" "$out/linux-$arch"

  common=(
    -target "$target" -O2 -fPIC -fvisibility=hidden
    -DNDEBUG -DBUILDING_NODE_EXTENSION
    -DNODE_GYP_MODULE_NAME=tree_sitter_sfapex_binding
    -I/usr/local/include/node
    -Iapex/src
  )

  pids=()
  for g in "${grammars[@]}"; do
    zig cc "${common[@]}" -std=c11 -c "$g/src/parser.c" -o "$obj/$g.o" & pids+=($!)
  done
  zig c++ "${common[@]}" -std=c++17 -fexceptions -DNAPI_CPP_EXCEPTIONS \
    "-I$napi_dir" -c bindings/node/binding.cc -o "$obj/binding.o" & pids+=($!)
  for p in "${pids[@]}"; do wait "$p"; done

  # napi_* stay undefined and resolve from the node binary at load time.
  zig c++ -target "$target" -shared -s \
    -Wl,-z,undefs \
    -o "$out/linux-$arch/tree-sitter-sfapex.node" \
    "$obj"/*.o
done
