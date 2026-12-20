{
  lib,
  buildGoModule,
  fetchFromGitHub,
}:

# urunc and its containerd shim, from the branch the Linux runtime bundle
# builds: brig-reviewed on NOFireAI/urunc_fork. No urunc release reads the boot
# annotations Brig sets or knows the hvi monitor, so a release is not an
# option yet. The commit is the one the bundle release records in its pins.env
# as URUNC_REF.
buildGoModule (finalAttrs: {
  pname = "urunc";
  version = "0-unstable-2026-12-13";

  src = fetchFromGitHub {
    owner = "NOFireAI";
    repo = "urunc_fork";
    rev = "c8f33802c36bf823eca7a54545154f2f922878e7";
    hash = "sha256-DJ5JmTFMSnsryxPnpfs7On6oULzsXTLdj7sYeMuMEic=";
  };

  vendorHash = "sha256-l+57HxbkLm5g2ow6ihURGgHEK4W2QCRlcTllG9ZkUds=";

  subPackages = [
    "cmd/urunc"
    "cmd/containerd-shim-urunc-v2"
  ];

  # libcontainer's nsenter is C, so the urunc binary needs cgo. The shim
  # does not, but one derivation builds both.
  env.CGO_ENABLED = 1;
  tags = [
    "netgo"
    "osusergo"
  ];

  ldflags = [
    "-s"
    "-w"
    "-X main.version=${finalAttrs.version}"
  ];

  # The shim execs the OCI runtime that go-runc names, and the upstream
  # Makefile seds that name from runc to urunc in the vendored source before
  # it builds. go-runc v1.0.0 declares it as a const, so a linker flag cannot
  # set it. The vendor directory is a copy by this point, with the store's
  # read-only permissions.
  postConfigure = ''
    f=vendor/github.com/containerd/go-runc/runc.go
    chmod u+w "$(dirname $f)" $f
    grep -q 'DefaultCommand = "runc"' $f
    sed -i 's/DefaultCommand = "runc"/DefaultCommand = "urunc"/' $f
  '';

  # The tests want KVM and a monitor.
  doCheck = false;

  meta = {
    description = "Container runtime that boots the container as a microVM";
    homepage = "https://github.com/NOFireAI/urunc_fork";
    license = lib.licenses.asl20;
    platforms = lib.platforms.linux;
  };
})
