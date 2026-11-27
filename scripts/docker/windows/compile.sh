#!/usr/bin/env bash
# Runs inside the build stage of windows/Dockerfile. Mirrors what node-gyp +
# MSVC do for binding.gyp: static CRT (/MT), C++ exceptions for node-addon-api,
# and node-gyp's delay-load hook so the addon works in renamed hosts (Electron).
#
# Usage: compile.sh <out-dir>   -> <out-dir>/win32-{x64,arm64}/tree-sitter-sfapex.node
set -euo pipefail

out="${1:?usage: compile.sh <out-dir>}"
grammars=(apex soql sosl sflog)
napi_dir="$(node -p "require('node-addon-api').include_dir")"
hook=/usr/local/lib/node_modules/npm/node_modules/node-gyp/src/win_delay_load_hook.cc

for arch in x64 arm64; do
  case "$arch" in
    x64)   triple=x86_64-pc-windows-msvc;  xarch=x86_64 ;;
    arm64) triple=aarch64-pc-windows-msvc; xarch=aarch64 ;;
  esac

  echo "==> win32-$arch"
  obj="/tmp/obj/$arch"
  mkdir -p "$obj" "$out/win32-$arch"

  common=(
    "--target=$triple" /nologo /O2 /MT /Gy
    -Wno-unused-command-line-argument
    -imsvc /xwin/crt/include
    -imsvc /xwin/sdk/include/ucrt
    -imsvc /xwin/sdk/include/um
    -imsvc /xwin/sdk/include/shared
    /DWIN32 /D_WINDOWS /DNDEBUG /DBUILDING_NODE_EXTENSION
    /DNODE_GYP_MODULE_NAME=tree_sitter_sfapex_binding
    '/DHOST_BINARY="node.exe"'
    /I/usr/local/include/node
    /Iapex/src
  )

  pids=()
  for g in "${grammars[@]}"; do
    clang-cl "${common[@]}" /std:c11 /c "$g/src/parser.c" "/Fo$obj/$g.obj" & pids+=($!)
  done
  clang-cl "${common[@]}" /std:c++17 /EHsc /DNAPI_CPP_EXCEPTIONS /D_HAS_EXCEPTIONS=1 \
    "/I$napi_dir" /c bindings/node/binding.cc "/Fo$obj/binding.obj" & pids+=($!)
  clang-cl "${common[@]}" /c "$hook" "/Fo$obj/win_delay_load_hook.obj" & pids+=($!)
  for p in "${pids[@]}"; do wait "$p"; done

  lld-link /nologo /DLL /OPT:REF /OPT:ICF \
    "/OUT:$out/win32-$arch/tree-sitter-sfapex.node" \
    "$obj"/*.obj \
    "/LIBPATH:/xwin/crt/lib/$xarch" \
    "/LIBPATH:/xwin/sdk/lib/um/$xarch" \
    "/LIBPATH:/xwin/sdk/lib/ucrt/$xarch" \
    "/node-lib/$arch/node.lib" delayimp.lib \
    /DELAYLOAD:node.exe

  rm -f "$out/win32-$arch"/*.lib "$out/win32-$arch"/*.exp
done
