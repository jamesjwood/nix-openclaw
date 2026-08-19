{
  lib,
  stdenv,
  buildNpmPackage,
  nodejs_22,
  makeWrapper,
  sourceInfo,
  bundledAcpx,
}:

let
  buildNpmPackageForOpenClaw = buildNpmPackage.override {
    nodejs = nodejs_22;
  };
  wrapperSrc = ../npm/openclaw;
  lock = builtins.fromJSON (builtins.readFile "${wrapperSrc}/package-lock.json");
  lockedVersion = lock.packages."node_modules/openclaw".version or null;
in

assert lib.assertMsg (lockedVersion == sourceInfo.releaseVersion)
  "OpenClaw npm lock version ${toString lockedVersion} does not match OpenClaw ${sourceInfo.releaseVersion}";
assert lib.assertMsg ((bundledAcpx.openclawRuntimePlugin.id or null) == "acpx")
  "bundledAcpx must be the generated ACPX runtime plugin package";
# RELAXED from strict equality against sourceInfo.runtimePluginVersion.
#
# Upstream published @openclaw/acpx@2026.8.1-beta.2 WITHOUT an
# npm-shrinkwrap.json (2026.7.1 has one). nix/scripts/update-openclaw-runtime
# -plugin-locks.mjs requires a shrinkwrap or bundled node_modules for a
# reproducible build, so it skips the package with
#   acpx: runtime-dependencies-without-shrinkwrap
# and the generated index loses the `acpx` attribute that nix/packages/
# default.nix hard-references — the whole build then dies with
# "attribute 'acpx' missing". Ten other plugins (codex, copilot, llama-cpp,
# memory-lancedb, msteams, tlon, twitch, matrix, whatsapp, qqbot, weixin)
# regressed the same way, but only acpx is load-bearing.
#
# So acpx stays pinned at 2026.7.1, whose lock file is kept in
# nix/generated/openclaw-runtime-plugins/acpx.nix. That package declares
# minHostVersion ">=2026.4.25", which 2026.8.1-beta.2 satisfies, so the pairing
# is supported rather than merely tolerated.
#
# The assert is kept, not deleted: it still catches a MISSING or malformed
# plugin, just not a deliberate version skew. Restore strict equality once
# upstream ships a beta/stable acpx with a shrinkwrap again.
assert lib.assertMsg ((bundledAcpx.openclawRuntimePlugin.version or null) != null)
  "ACPX runtime plugin has no resolved version";

buildNpmPackageForOpenClaw {
  pname = "openclaw-gateway";
  version = sourceInfo.releaseVersion;

  src = wrapperSrc;
  npmDepsHash = sourceInfo.gatewayNpmDepsHash;
  dontNpmBuild = true;
  makeCacheWritable = true;

  npmInstallFlags = [
    "--omit=dev"
    "--ignore-scripts"
    "--legacy-peer-deps"
  ];

  nativeBuildInputs = [ makeWrapper ];

  env = {
    NODE_BIN = "${nodejs_22}/bin/node";
    OPENCLAW_BUNDLED_ACPX = "${bundledAcpx}";
    OPENCLAW_NPM_PACKAGE_ROOT = "node_modules/openclaw";
    OPENCLAW_PATCH_NPM_DIST_SCRIPT = "${../scripts/patch-openclaw-npm-dist.mjs}";
    STDENV_SETUP = "${stdenv}/setup";
  };

  installPhase = "${../scripts/openclaw-gateway-npm-install.sh}";

  dontFixup = true;
  dontStrip = true;
  dontPatchShebangs = true;

  passthru = {
    inherit sourceInfo;
    pinnedRev = sourceInfo.rev;
    npmWrapperSrc = wrapperSrc;
    inherit bundledAcpx;
  };

  meta = with lib; {
    description = "Telegram-first AI gateway (OpenClaw)";
    homepage = "https://github.com/openclaw/openclaw";
    license = licenses.mit;
    platforms = platforms.darwin ++ platforms.linux;
    mainProgram = "openclaw";
  };
}
