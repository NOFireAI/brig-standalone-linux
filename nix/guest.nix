{
  lib,
  stdenvNoCC,
  fetchurl,
}:

# The guest kernel, the container-initrd and the monitors, taken from the
# Linux runtime bundle release. The kernel and the initrd come from
# brig-sh/boot-assets, and hvi is a static binary from brig-sh/hvi-vmm. Until
# those build here, the bundle tarball is the source, pinned by the sha256 its
# signed checksums.txt lists. The initrd and urunc have to match, so this
# release is one whose pins.env names the commits in urunc.nix and hull.nix.
#
# virtiofsd and cloud-hypervisor come from the same tarball although nixpkgs
# has both: urunc pivots into a monitor rootfs of its own before it spawns
# them, and a dynamically linked binary cannot find its interpreter in there.
# The bundle's builds are static.
#
# brig checks the kernel and initrd against share/guest/SHA256SUMS, and that
# file against the release's checksums.txt, whose cosign signature and
# certificate sit beside it, the way the bundle's installer leaves them.
let
  version = "0.1.0-rc26";
  base = "https://github.com/NOFireAI/brig-standalone-linux/releases/download/v${version}";
  release =
    name: hash:
    fetchurl {
      url = "${base}/${name}";
      sha256 = hash;
    };
  checksums = release "checksums.txt" "7d960550fbea4d25fa43600c1a6c61a176964afbaa2d54a8255d83ea51353d90";
  signature = release "checksums.txt.sig" "73606fce8dd3e1ff0256b745f93e3ebd40780fbdccf9c091c7c72abcb2e8a4d2";
  certificate = release "checksums.txt.pem" "a08ea83385f197a51fdc28c6b53277ea398d31a4f5293f2d1b8fb2a629f07219";
  arch =
    stdenvNoCC.hostPlatform.go.GOARCH
      or (if stdenvNoCC.hostPlatform.isAarch64 then "arm64" else "amd64");
  hashes = {
    amd64 = "ac96a95a11eea611754cfc3a92fa54d6e61982525da28e9a33ffc3b362d46e4a";
    arm64 = "f13d80c22aba3841de436e7d347fcc374f0f4628397f5293d6946ec8d73f4c99";
  };
in
stdenvNoCC.mkDerivation {
  pname = "brig-guest";
  inherit version;

  src = fetchurl {
    url = "${base}/brig-standalone-v${version}-linux-${arch}.tar.gz";
    sha256 = hashes.${arch};
  };

  dontBuild = true;
  dontFixup = true;

  installPhase = ''
    runHook preInstall
    mkdir -p $out/share $out/bin
    cp -r share/guest $out/share/guest
    cp ${checksums} $out/share/guest/checksums.txt
    cp ${signature} $out/share/guest/checksums.txt.sig
    cp ${certificate} $out/share/guest/checksums.txt.pem
    install -m 0755 bin/hvi bin/cloud-hypervisor $out/bin/
    install -m 0755 libexec/virtiofsd $out/bin/virtiofsd
    runHook postInstall
  '';

  meta = {
    description = "Guest kernel, initrd and monitors for Brig sandboxes on Linux";
    homepage = "https://github.com/NOFireAI/brig-standalone-linux";
    sourceProvenance = [ lib.sourceTypes.binaryNativeCode ];
    license = lib.licenses.asl20;
    platforms = [
      "x86_64-linux"
      "aarch64-linux"
    ];
  };
}
