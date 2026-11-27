# syntax=docker/dockerfile:1
# macOS prebuilds via zig cc (bundles macOS headers; no Apple SDK needed).

FROM zig AS build
WORKDIR /src
COPY --from=deps /src/node_modules node_modules
COPY . .
RUN bash scripts/docker/macos/compile.sh /out

FROM scratch
COPY --from=build /out/ /
