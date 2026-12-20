{
  lib,
  stdenv,
  buildGoModule,
  fetchFromGitHub,
  installShellFiles,
  versionCheckHook,
  nix-update-script,
}:

buildGoModule (finalAttrs: {
  pname = "brig";
  version = "0.7.5";

  src = fetchFromGitHub {
    owner = "brig-sh";
    repo = "brig";
    tag = "v${finalAttrs.version}";
    hash = "sha256-zaMeljzn7NQ9DLT4v4IKvYTyabu09wF7Usf+vgIX3Cc=";
  };

  vendorHash = "sha256-55pdjgKmEUsbA1ngtK2bOJvvw/M0s+EAjb1ZULVbz2I=";

  subPackages = [
    "cmd/brig"
    "cmd/brigd"
    "cmd/brig-broker"
  ];

  env.CGO_ENABLED = 0;

  # The binary reads the tag and commit the Go toolchain embeds from a git
  # checkout. A tarball carries none, so the values are passed here, the way
  # the upstream Makefile does for a worktree. Without them `brig version`
  # prints "dev".
  ldflags = [
    "-s"
    "-w"
    "-X github.com/brig-sh/brig/internal/buildinfo.gitCommit=7e622d3faf4a81970f0175d8fc50e6beb2ce83d1"
    "-X github.com/brig-sh/brig/internal/buildinfo.gitCommitTime=2026-12-15T21:14:03Z"
    "-X github.com/brig-sh/brig/internal/buildinfo.gitDescribe=v${finalAttrs.version}-0-g7e622d3"
  ];

  nativeBuildInputs = [ installShellFiles ];

  # The tests are written for a source checkout: one of them expects a test
  # binary built from a tarball to carry no commit. The stamped values above
  # are for the shipped binaries only.
  preCheck = ''
    ldflags="-s -w"
  '';

  postInstall = lib.optionalString (stdenv.buildPlatform.canExecute stdenv.hostPlatform) ''
    installShellCompletion --cmd brig \
      --bash <($out/bin/brig completion bash) \
      --fish <($out/bin/brig completion fish) \
      --zsh <($out/bin/brig completion zsh)
  '';

  # On darwin the secret store tests write to the real login keychain.
  doCheck = !stdenv.hostPlatform.isDarwin;

  nativeInstallCheckInputs = [ versionCheckHook ];
  versionCheckProgramArg = "version";
  doInstallCheck = true;

  passthru.updateScript = nix-update-script { };

  meta = {
    description = "Run coding agents in a microVM sandbox";
    longDescription = ''
      Brig boots a coding agent in a microVM and hands it a project directory
      and named credentials, nothing else. This package holds the brig CLI,
      the brigd session daemon and the brig-broker credential broker. It does
      not include a runtime: Brig drives hull on macOS and on Linux, where
      hull boots sandboxes through containerd and the urunc shim.
      `brig doctor` reports what is missing, and
      https://brig.sh/docs/install/ says how to install the runtime.
    '';
    homepage = "https://brig.sh";
    changelog = "https://github.com/brig-sh/brig/releases/tag/v${finalAttrs.version}";
    license = lib.licenses.asl20;
    mainProgram = "brig";
    maintainers = with lib.maintainers; [ pmoust ];
    platforms = lib.platforms.unix;
  };
})
