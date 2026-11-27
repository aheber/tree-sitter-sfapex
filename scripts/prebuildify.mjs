// Builds the N-API prebuilds for one target platform (x64 + arm64).
//
//   node scripts/prebuildify.mjs <win32|darwin|linux> [--docker]
//
// Builds natively with prebuildify when the host is that platform and has the
// required toolchain. Otherwise, or if the native build fails for any reason,
// cross-compiles in a Linux container (scripts/docker/<target>/Dockerfile).
// --docker skips the native attempt.

import { spawnSync } from "node:child_process";
import { existsSync, rmSync } from "node:fs";
import { join } from "node:path";
import { fileURLToPath } from "node:url";

const root = fileURLToPath(new URL("..", import.meta.url));
const ARCHES = ["x64", "arm64"];

const capture = (cmd, args) => {
  const res = spawnSync(cmd, args, { cwd: root, encoding: "utf8" });
  return res.status === 0 ? res.stdout.trim() : "";
};
const succeeds = (cmd, args) => spawnSync(cmd, args, { stdio: "ignore" }).status === 0;
const hasPython = () =>
  ["python3", "python", "py"].some((py) => succeeds(py, ["--version"]));

const PLATFORMS = {
  win32: {
    dockerTarget: "windows",
    prebuildifyArgs: [],
    missingTools() {
      const vswhere = join(
        process.env["ProgramFiles(x86)"] ?? "C:\\Program Files (x86)",
        "Microsoft Visual Studio", "Installer", "vswhere.exe",
      );
      if (!existsSync(vswhere)) return "Visual Studio Installer (vswhere.exe) not found";
      const components = {
        x64: "Microsoft.VisualStudio.Component.VC.Tools.x86.x64",
        arm64: "Microsoft.VisualStudio.Component.VC.Tools.ARM64",
      };
      for (const arch of ARCHES) {
        const found = capture(vswhere, [
          "-products", "*", "-latest", "-requires", components[arch], "-property", "installationPath",
        ]);
        if (!found) return `MSVC build tools for ${arch} (${components[arch]}) not installed`;
      }
      return null;
    },
  },
  darwin: {
    dockerTarget: "macos",
    prebuildifyArgs: ["--strip"],
    missingTools() {
      if (!capture("xcode-select", ["-p"])) {
        return "Xcode Command Line Tools not installed (run: xcode-select --install)";
      }
      if (!capture("xcrun", ["--find", "clang++"])) return "clang++ not found via xcrun";
      return null;
    },
  },
  linux: {
    dockerTarget: "linux",
    // A native build would require the build host's (newer) glibc, so Linux is
    // always cross-compiled against glibc 2.17, matching tree-sitter's prebuilds.
    nativeUnsupported: "Linux prebuilds are always cross-compiled to target glibc 2.17",
  },
};

const platform = process.argv[2];
const cfg = PLATFORMS[platform];
if (!cfg) {
  console.error(`usage: node scripts/prebuildify.mjs <${Object.keys(PLATFORMS).join("|")}> [--docker]`);
  process.exit(2);
}
const log = (msg) => console.log(`[prebuildify ${platform}] ${msg}`);
const run = (cmd, args, opts = {}) =>
  spawnSync(cmd, args, { cwd: root, stdio: "inherit", ...opts }).status === 0;

function cleanOutputs() {
  for (const arch of ARCHES) {
    rmSync(join(root, "prebuilds", `${platform}-${arch}`), { recursive: true, force: true });
  }
}

function whyNotNative() {
  if (cfg.nativeUnsupported) return cfg.nativeUnsupported;
  if (process.argv.includes("--docker")) return "--docker given";
  if (process.platform !== platform) return `host is ${process.platform}`;
  const missing = cfg.missingTools();
  if (missing) return missing;
  if (!hasPython()) return "Python (required by node-gyp) not found";
  return null;
}

function buildNative() {
  // prebuildify finds node-gyp on the PATH npm sets up for scripts; a shell is
  // needed on Windows to resolve the .cmd shims.
  for (const arch of ARCHES) {
    log(`native build: ${platform}-${arch}`);
    const args = ["--napi", ...cfg.prebuildifyArgs, "--platform", platform, "--arch", arch];
    if (!run("prebuildify", args, { shell: process.platform === "win32" })) return false;
  }
  return true;
}

function buildDocker() {
  const osType = capture("docker", ["info", "--format", "{{.OSType}}"]);
  if (!osType) throw new Error("Docker is not available (is the engine running? check DOCKER_CONTEXT).");
  if (osType !== "linux") {
    throw new Error(`Docker engine is in '${osType}' mode; the cross-compile image needs a Linux engine.`);
  }
  log(`cross-compiling in Linux container (scripts/docker/${cfg.dockerTarget}/Dockerfile)`);
  return run("docker", ["buildx", "bake", "-f", "scripts/docker/docker-bake.hcl", cfg.dockerTarget]);
}

cleanOutputs();
let ok = false;
const reason = whyNotNative();
if (reason) {
  log(`skipping native build: ${reason}`);
} else if (buildNative()) {
  ok = true;
} else {
  log("native build failed; falling back to Docker");
  cleanOutputs();
}

if (!ok) {
  try {
    ok = buildDocker();
  } catch (err) {
    log(err.message);
  }
}

if (!ok) {
  log("build failed");
  process.exit(1);
}
for (const arch of ARCHES) {
  const dir = `prebuilds/${platform}-${arch}`;
  const built = existsSync(join(root, dir));
  log(`${built ? "built" : "MISSING"}: ${dir}`);
  if (!built) process.exitCode = 1;
}
