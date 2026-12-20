{
  lib,
  buildGoModule,
  fetchFromGitHub,
}:

# hull, the runtime Brig drives. On Linux it is a containerd client that boots
# an image through urunc. hull publishes no Linux release, so it is built from
# the commit the bundle release records in its pins.env as HULL_REF. hull
# checks the urunc keys it writes against one urunc commit, so this pin and
# the one in urunc.nix move together.
buildGoModule (finalAttrs: {
  pname = "hull";
  version = "0.3.3-unstable-2026-12-13";

  src = fetchFromGitHub {
    owner = "brig-sh";
    repo = "hull";
    rev = "dfb8f966acf3eb3e8bc662819d96a33573fa34cd";
    hash = "sha256-mQRKa4mvYkg/o7QBnOMUWdXlhS52kLg9S00bBX/bWW0=";
  };

  vendorHash = "sha256-PobrDbWk871hcSxs6AClXrAmNiPuGCcnf7XNJ3+kJHo=";

  subPackages = [ "cmd/hull" ];

  env.CGO_ENABLED = 0;

  # hull reads its version from the git data the Go toolchain embeds, and a
  # tarball carries none. Without these values it reports "dev", and Brig then
  # stops pinning images by digest. They are what the upstream Makefile passes
  # for this commit, and a bump changes all three. No telemetry endpoint is
  # set, so this hull sends no telemetry.
  ldflags = [
    "-s"
    "-w"
    "-X github.com/brig-sh/hull/internal/buildinfo.gitCommit=${finalAttrs.src.rev}"
    "-X github.com/brig-sh/hull/internal/buildinfo.gitCommitTime=2026-12-13T00:51:03Z"
    "-X github.com/brig-sh/hull/internal/buildinfo.gitDescribe=v0.3.3-7-gdfb8f96"
  ];

  doInstallCheck = true;
  installCheckPhase = ''
    runHook preInstallCheck
    $out/bin/hull --version | grep -F "v0.3.4-0.20261213005103-dfb8f966acf3 "
    runHook postInstallCheck
  '';

  meta = {
    description = "Runtime that boots container images as microVMs";
    homepage = "https://github.com/brig-sh/hull";
    license = lib.licenses.asl20;
    mainProgram = "hull";
    platforms = [
      "x86_64-linux"
      "aarch64-linux"
    ];
  };
})
