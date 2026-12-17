# Headless NixOS bootstrap ISO

This directory is a standalone flake that builds an `x86_64-linux` NixOS live
installer for remote installation with `nixos-anywhere`. Boot the target machine
from the ISO, connect over SSH, and deploy a host configuration from the main
repository flake.

Booting this ISO does **not** automatically partition disks or install NixOS.
The live environment and the final installed system are configured separately.

## Files

- [flake.nix](./flake.nix): defines `nixosConfigurations.installer`, using the
  `nixos-26.11` nixpkgs input independently of the repository's main flake.
- [flake.lock](./flake.lock): pins the installer dependencies.
- [installer.nix](./installer.nix): configures the minimal live image, networking,
  SSH access, and utilities.
- [id_ed25519.pub](./id_ed25519.pub): public key authorized for both `root` and
  `nixos` in the live environment.

## Prerequisites

- Nix with the `nix-command` and `flakes` experimental features enabled.
- An `x86_64-linux` builder, either local or configured as a remote builder.
- An x86-64 target machine that can boot the ISO from USB or virtual media.
- A network connection for the target. DHCP is enabled by default; wired
  networking is the simplest headless setup. No Wi-Fi credentials are configured.
- The private SSH key matching the public key embedded in the image.

The target also needs access to the repositories and binary caches required
during installation.

## 1. Configure SSH access

Before building, ensure [id_ed25519.pub](./id_ed25519.pub) contains a public key
whose private key you control. To use your workstation's default Ed25519 key,
run this from the repository root:

```bash
cp "$HOME/.ssh/id_ed25519.pub" bootstapISO/id_ed25519.pub
```

Only copy the **public** key. Never copy a private key into this directory or
the image. Rebuild the ISO after changing the authorized key.

SSH password and keyboard-interactive authentication are disabled. Root login
is permitted using a key, and the same public key is also authorized for `nixos`.
The image contains the public key, not the private key needed to authenticate.

## 2. Update the NixOS release and pinned packages

Check the [official NixOS download page](https://nixos.org/download/) for the
latest stable NixOS release. In [flake.nix](./flake.nix), update `nixpkgs.url`
to the corresponding release branch, replacing `YY.MM` below with that version:

```nix
nixpkgs.url = "github:NixOS/nixpkgs/nixos-YY.MM";
```

Then, from the repository root, update the installer's lock file:

```bash
(
  cd bootstapISO &&
  nix flake update
)
```

This refreshes [flake.lock](./flake.lock) to the latest pinned revision and
packages available on the selected release branch, not the unstable channel.
Run it even if `nixpkgs.url` already points to the latest stable release.
The subshell keeps your working directory at the repository root for the
following steps.

## 3. Build the ISO

From the repository root:

```bash
nix build \
  ./bootstapISO#nixosConfigurations.installer.config.system.build.isoImage \
  --out-link result-bootstrap-iso

ls -lh result-bootstrap-iso/iso/
```

The resulting `.iso` file is under `result-bootstrap-iso/iso/`. Its volume label
is `NIXOS_LIVE`.

Write that ISO to a USB drive using an image-writing tool, or attach it as
virtual CD/DVD media to a VM. Writing an image to USB erases the selected drive;
verify the destination device first.

## 4. Boot and connect

Boot the target from the installer media and allow it to acquire a DHCP lease.
The live hostname is `nixos`, and Avahi advertises it through mDNS:

```bash
ssh -i "$HOME/.ssh/id_ed25519" root@nixos.local
```

Use the private key corresponding to the public key embedded in the ISO.
If mDNS is unavailable, obtain the target's IP address from your DHCP server
or run `ip -br address` at its console, then connect to `root@<ip-address>`.

`nixos.local` requires working mDNS resolution on the workstation and usually
the same local network. If multiple installers are running, use the target's
IP address to avoid hostname ambiguity.

The live image also includes `git`, `curl`, `jq`, `vim`, `tmux`, `htop`, `lsof`,
and `rsync`.

## 5. Install a host configuration

**Installation is destructive.** Before running `nixos-anywhere`, review the
chosen host's configuration and Disko layout, back up important data, and
verify that every configured disk path matches the intended target device.
Inspect the target disks over SSH:

```bash
ssh -i "$HOME/.ssh/id_ed25519" root@nixos.local \
  'lsblk -o NAME,PATH,SIZE,TYPE,FSTYPE,MOUNTPOINTS,MODEL'
```

From the repository root on your workstation, replace `HOST` below with the
intended `nixosConfigurations` attribute in the
[main flake](../flake.nix). The selected configuration must provide the Disko
layout and boot configuration appropriate for that machine.

```bash
nix run github:nix-community/nixos-anywhere -- \
  --flake ".#HOST" \
  --ssh-key "$HOME/.ssh/id_ed25519" \
  --target-host root@nixos.local
```

Replace `nixos.local` with the target IP address when necessary. The selected
host configuration controls networking, users, and SSH access after installation;
the live ISO's authorized key and hostname do not automatically carry over.
Remove or detach the installer media when booting the installed system.

For the Azure-specific installation workflow, use the
[kv-vpc runbook](../machines/kv-vpc/readme.md) rather than assuming its disk
layout is suitable for another machine.
