# syntax=docker/dockerfile:1
# Linux (glibc) prebuilds via zig cc, pinned to an old glibc for compatibility.

FROM zig AS build
WORKDIR /src
COPY --from=deps /src/node_modules node_modules
COPY . .
RUN bash scripts/docker/linux/compile.sh /out

FROM scratch
COPY --from=build /out/ /
