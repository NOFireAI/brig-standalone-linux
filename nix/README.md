# Brig with its Linux runtime, from Nix

The flake at the root of this repository builds Brig together with the
runtime it drives on Linux, so one `nix build` gives a host everything a
sandbox needs.

| Package | What it is |
| --- | --- |
| `brig` | `brig`, `brigd` and `brig-broker`, built from the Brig release. The same expression as `pkgs/by-name/br/brig` in nixpkgs. |
| `urunc` | `urunc` and `containerd-shim-urunc-v2`, built from the commit the bundle release pins. |
| `hull` | The runtime Brig drives, built from the commit the bundle release pins. |
| `brig-guest` | The guest kernel, the initrd, the signed checksum files and the static monitors (`hvi`, `cloud-hypervisor`, `virtiofsd`), taken from the bundle release tarball. |
| `brig-runtime` | The default. `brig` wrapped with the environment the bundle's `brig-env.sh` sets, `brig-containerd` to run containerd with the bundle's config, `hull` with the same containerd address, and a systemd unit. containerd comes from nixpkgs. |

Only root drives this stack, as with the bundle's node-wide install. There
is no rootless path here yet, and rootless is the safer shape: the host
directories a sandbox shares are then reached with a user's own
privileges and not root's. The bundle's `--rootless` mode and
[docs/rootless.md](../docs/rootless.md) describe it.

containerd comes from the nixpkgs that `flake.lock` pins, so its version is
not the one `scripts/build-bundle.sh` pins for the bundle. At this lock, nix
gives containerd 2.4.1 where the bundle carries 2.3.5, and `nix flake update`
moves it. Brig, urunc and hull are built with nixpkgs' Go 1.26, the line the
bundle uses.

There is no nerdctl and there are no CNI plugins. Brig puts each sandbox that
has a network on a gateway that hull runs as a process. To look at the
sandboxes by hand, use `sudo ./result/bin/hull ps`.

## Install on a host with nix

```sh
nix build github:NOFireAI/brig-standalone-linux#brig-runtime
sudo cp result/lib/systemd/system/brig-containerd.service /etc/systemd/system/
sudo systemctl daemon-reload
sudo systemctl enable --now brig-containerd
sudo ./result/bin/brig doctor
sudo ./result/bin/brig run ubuntu ~/demo
```

`nix build` needs flakes on. A fresh single-user nix has them off; put
`experimental-features = nix-command flakes` in `~/.config/nix/nix.conf`.

`nix profile install` on the same output puts `brig` on your PATH with its
shell completions. Run it under `sudo` with the full path, since `sudo`
resets PATH.

To update from a version of this package that drove nerdctl, remove its
sandboxes with `brig rm` first. Brig on hull does not remove a sandbox that
was booted on nerdctl.

The host needs `/dev/kvm` and the `vhost_vsock` module:

```sh
sudo modprobe vhost_vsock
echo vhost_vsock | sudo tee /etc/modules-load.d/brig.conf
```

## NixOS

The flake exports a module. With it, the unit, the kernel modules and the
directories are declared, and `brig` is on PATH:

```nix
{
  inputs.brig-runtime.url = "github:NOFireAI/brig-standalone-linux";
  outputs = { nixpkgs, brig-runtime, ... }: {
    nixosConfigurations.host = nixpkgs.lib.nixosSystem {
      system = "x86_64-linux";
      modules = [
        brig-runtime.nixosModules.default
        {
          services.brig.enable = true;
          services.brig.package = brig-runtime.packages.x86_64-linux.brig-runtime;
          system.stateVersion = "25.11";
        }
      ];
    };
  };
}
```

`nix flake check` runs a NixOS VM test of the module: the unit comes up,
the socket appears, `brig doctor` finds the runtime and the boot assets.
The test VM has no network, so it boots no sandbox. It needs KVM on the
host that runs it, and on single-user nix it hangs with no output unless
the build user can open `/dev/kvm` and `~/.config/nix/nix.conf` has
`system-features = nixos-test kvm`.

A sandbox needs network, which the test VM has not. To boot one on NixOS,
give the configuration above a VM variant and build that:

```nix
virtualisation.vmVariant.virtualisation = {
  memorySize = 4096;
  cores = 2;
  diskSize = 8192;
  graphics = false;
};
```

```sh
nix build .#nixosConfigurations.host.config.system.build.vm
./result/bin/run-nixos-vm
```

Two things only showed up on NixOS, because `/usr/sbin` and `/lib` exist on
Debian:

- urunc runs `/usr/sbin/mke2fs` by default to build the overlay-block
  rootfs. `urunc.toml` points it at the nixpkgs `mke2fs`.
- urunc used to bind `/lib`, `/lib64` and `/usr/lib` into the monitor's
  rootfs, and NixOS has no `/lib` or `/usr/lib`. urunc now binds only the
  directories a monitor lists in `host_libs`. The monitors here are static,
  so `urunc.toml` lists none.

## Why some pieces are binaries

Three things in `brig-guest` are not built here. The guest kernel and the
initrd come from `brig-sh/boot-assets`, and `hvi` is a static build from
`brig-sh/hvi-vmm`. All three are taken from the bundle release tarball, pinned
by the sha256 its signed `checksums.txt` lists. That release is the one whose
`pins.env` names the urunc and hull commits built here, so a bump moves all of
them together.

`virtiofsd` and `cloud-hypervisor` are in nixpkgs, but the nixpkgs builds
are dynamically linked. `urunc` pivots into a monitor rootfs of its own
before it spawns them, and a dynamically linked binary cannot find its
interpreter in there. The bundle carries static builds, so those are used.

## State and paths

Same as the bundle's node-wide install: state under `/var/lib/brig/agent`,
the containerd socket at `/run/brig/containerd.sock`. Each gateway's socket
and log are in `/root/.brig`.

## Known problems

- The image's user must be root. hull at this pin refuses an image whose
  `USER` is a name, and a sandbox with a network does not boot when the image's
  user is numeric and not root.
- `brig stop` and `brig rm` can fail with `still running 5s after SIGKILL` or
  `end the execs in container`. It happens when the guest was slow to answer
  while it booted, and it happened on most stops in the nested NixOS VM below.
  Run the command again after 30 seconds.

## Tested

On 20 December 2026, x86_64, in KVM guests with nested virtualization.

Ubuntu 24.04 on an EC2 `c8i.2xlarge` with single-user nix, following the steps
above:

- `brig doctor` reports hull as the runtime and marks nothing `!!`.
- `brig run` of the `ubuntu` profile takes 3 seconds with the pull. In the
  guest, DNS resolves, `apt-get` installs a package and an HTTPS request
  succeeds. A file written under `/work/demo` appears on the host.
- Isolated, shared and offline sandboxes boot, and one on `cloud-hypervisor`
  offline.
- With a deny-by-default policy that allows one host, the guest reaches that
  host and reaches neither another one nor an address outside the policy.
- `brig rm` leaves no monitor. The gateway of an isolated sandbox goes with it.
  The shared one stays, as Brig keeps it for the next sandbox.
- The unit, `vhost_vsock` and a new sandbox come back after a reboot.
- `nix store verify` passes on the closure, and root wrote nothing under
  `/nix/store`.

NixOS 27.05 from the module, as a qemu VM on that host with user-mode network,
so the sandbox was a third level of virtualization: `brig run ubuntu` boots,
the guest agent answers, DNS and HTTPS work, and files are shared in both
directions. Most stops fail as described above.

On a scripted host, run `brig telemetry off` or `on` once first. The
first `brig run` on a tty otherwise waits on the consent prompt, and
`brig run` without `-d` stays attached.

Not tested: aarch64, which evaluates but was not built, a NixOS host on real
hardware, and `brigd`.
