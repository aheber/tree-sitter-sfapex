# Run from the repo root:  docker buildx bake -f scripts/docker/docker-bake.hcl <macos|windows|linux>

group "default" {
  targets = ["macos", "windows", "linux"]
}

# Shared stages from common.Dockerfile
target "base" {
  context    = "."
  dockerfile = "scripts/docker/common.Dockerfile"
  target     = "base"
}

target "deps" {
  inherits = ["base"]
  target   = "deps"
}

target "zig" {
  inherits = ["base"]
  target   = "zig"
}

# Platform builds: shared stages are wired in as named contexts
target "_platform" {
  context  = "."
  contexts = {
    base = "target:base"
    deps = "target:deps"
  }
  output = ["type=local,dest=prebuilds"]
}

target "_zig_platform" {
  inherits = ["_platform"]
  contexts = {
    zig = "target:zig"
  }
}

target "macos" {
  inherits   = ["_zig_platform"]
  dockerfile = "scripts/docker/macos/Dockerfile"
}

target "linux" {
  inherits   = ["_zig_platform"]
  dockerfile = "scripts/docker/linux/Dockerfile"
}

target "windows" {
  inherits   = ["_platform"]
  dockerfile = "scripts/docker/windows/Dockerfile"
}
