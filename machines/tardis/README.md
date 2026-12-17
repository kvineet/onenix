# Tardis

Tardis is an `x86_64-linux` NixOS storage host with ZFS, NFS, and a WireGuard
link to `kv-vpc`. This document describes the repository configuration, not
verified live-machine state.

## NixOS integration

The [main flake](../../flake.nix) registers `nixosConfigurations.tardis` with
Disko and integrated Home Manager. It follows the main flake's NixOS 26.11
input; `system.stateVersion` remains `26.05`.

- [configuration.nix](./configuration.nix) imports the disk layout,
  [hardware configuration](./hardware-configuration.nix), and
  [common configuration](../common/configuration.nix).
- [disk-config.nix](./disk-config.nix) defines both pools and their mounts.
- [home.nix](./home.nix) imports the minimal user environment and defines the
  `rebuild` abbreviation for Tardis.
- Boot uses systemd-boot with UEFI variable access. No custom kernel package is
  selected; retain a kernel supported by the selected ZFS package.

From the repository root, build without activating:

```sh
nix build .#nixosConfigurations.tardis.config.system.build.toplevel
```

On Tardis, apply the configuration from the repository root:

```sh
sudo nixos-rebuild switch --flake .#tardis
```

Do not duplicate Disko-generated filesystem entries in the hardware
configuration.

## Remote updates from GitHub

Commit and push the intended configuration changes to `kvineet/onenix` on
`main` before deploying. From a workstation with Nix and `nixos-rebuild`
available, run:

```sh
nixos-rebuild switch \
  --flake github:kvineet/onenix/main#tardis \
  --target-host kvineet@tardis.local \
  --build-host kvineet@tardis.local \
  --sudo
```

This fetches the flake from GitHub, builds on Tardis, and activates the
resulting system on Tardis using sudo. It can be run outside a local checkout;
uncommitted or unpushed local changes are not included. The committed
`flake.lock` determines dependency versions; this command does not update
them automatically.

The workstation must be able to resolve and SSH to `tardis.local` using an
authorized key. The `kvineet` user has passwordless sudo in the current
configuration. If mDNS is unavailable, replace `tardis.local` in both host
arguments with Tardis's LAN IP or reachable WireGuard address (`10.100.0.1`).
Fetching a private GitHub repository also requires appropriate Nix/GitHub
authentication on the machine evaluating the flake.

For a reproducible deployment of a specific revision, replace `main` in the
flake URL with the full Git commit SHA:
`github:kvineet/onenix/COMMIT_SHA#tardis`.

To deploy local changes instead, run the same command from the repository
root with `--flake .#tardis`. New files must be added to Git for the local Git
flake to include them.

## Layout

- System SSD: 1 GiB UEFI ESP mounted at `/boot`, followed by the
  single-disk ZFS pool `rpool` with datasets for `/`, `/nix`, and `/home`.
- Two HDDs: ZFS pool `tank` with a two-disk mirror (RAID1-style redundancy).
  Usable capacity is approximately that of the smaller HDD; one HDD may fail.
  The `tank/photos`, `tank/public`, and `tank/nas` datasets are mounted at
  `/srv/photos`, `/srv/public`, and `/srv/nas` respectively.
- Cache SSD: dedicated L2ARC read cache for `tank`. It provides no additional
  storage capacity or redundancy. Losing the cache does not lose pool data.
  It does not cache `rpool`.
- Compression is enabled; encryption and swap are not configured.

The system SSD is not mirrored. Keep backups of both pools: a mirror is not
a backup. L2ARC also consumes RAM for metadata and may not help every workload.

## Before provisioning

The four whole-disk `/dev/disk/by-id/` paths in
[disk-config.nix](./disk-config.nix) are already populated:

| Role | Configured device ID |
| --- | --- |
| System SSD | `ata-WDC_WDS240G2G0A-00JH30_184442805877` |
| Cache SSD | `ata-KINGSTON_SV300S37A120G_50026B774607207A` |
| Mirror HDD 1 | `ata-ST4000VN006-3CW104_WW6B2A6P` |
| Mirror HDD 2 | `ata-ST4000VN006-3CW104_WW6B4ED4` |

Verify these against the target's disk serial numbers and back up existing
data before provisioning. Change the paths if the hardware differs.
**Running Disko in destroy/format mode erases all four selected disks,
including the cache SSD.** Do not rerun destructive provisioning on an
existing installation as a routine rebuild.

## ZFS maintenance

ZFS support is included in the initrd for the root pool. Both pools use 4 KiB
sector alignment, Zstandard compression, disabled access-time updates, and
automatic TRIM. NixOS runs a scrub of all pools weekly and a periodic TRIM job.
Forced root-pool imports are disabled, so a pool that appears active on another
host will not be imported silently. Keep `networking.hostId = "7a4d1f20"`
stable after provisioning.

## WireGuard

[configuration.nix](./configuration.nix) creates `wg0` at `10.100.0.1/24`
and opens UDP port `51820`. The `wireguard-key` service generates
`/var/lib/wireguard/private.key` if absent or empty and derives
`/var/lib/wireguard/public.key` before the interface starts. The private key
is retained across rebuilds with owner-only permissions. Back it up securely.

Obtain the server public key after the interface starts:

```sh
sudo wg show wg0 public-key
```

### kv-vpc peer

The `wireguard-peer-kv-vpc` service configures the peer at runtime from:

- `/var/lib/wireguard/peers/kv-vpc.public`: kv-vpc's WireGuard public key.
- `/var/lib/wireguard/peers/kv-vpc.endpoint`: its reachable `hostname:port` or
  `IP:port`, normally using UDP port `51820`.

The service is skipped if either file is missing. To provision them on Tardis,
replace the example values below with kv-vpc's actual public key and endpoint:

```sh
sudo install -d -m 0700 /var/lib/wireguard/peers
printf '%s\n' 'REPLACE_WITH_KV_VPC_PUBLIC_KEY' | \
  sudo tee /var/lib/wireguard/peers/kv-vpc.public >/dev/null
printf '%s\n' 'REPLACE_WITH_KV_VPC_ENDPOINT:51820' | \
  sudo tee /var/lib/wireguard/peers/kv-vpc.endpoint >/dev/null
sudo systemctl restart wireguard-peer-kv-vpc
sudo wg show wg0
```

The peer uses allowed IPs `10.100.0.2/32,10.200.0.0/16`, a 25-second persistent
keepalive, and an explicit route to `10.200.0.0/16` through `wg0`. Restart the
peer service after changing either file.

On kv-vpc, the reciprocal
[WireGuard module](../kv-vpc/modules/wireguard.nix) reads Tardis's public key
from `/var/lib/wireguard/peers/tardis.public`. It allows
`10.100.0.1/32,192.168.68.0/24` and adds a route to Tardis's LAN. Copy only
the public key between hosts and restart `wireguard-peer-tardis` on kv-vpc
after provisioning it.

### Routing

IPv4 forwarding and NAT are enabled on Tardis. `wg0` is the internal NAT
interface and `enp3s0` is the external interface for the `192.168.68.0/24` LAN.
These settings support forwarded traffic from the tunnel through the LAN
interface; they do not configure clients to use Tardis as an internet gateway.
Verify the interface name and subnet before deploying to different hardware.

## mDNS

Avahi publishes the host as `tardis.local` and advertises its workstation
service on multicast-capable local interfaces. IPv4 `.local` name resolution is
enabled through NSS, and the firewall permits mDNS traffic on UDP port 5353.

mDNS normally does not cross routed networks, including WireGuard, unless an
mDNS reflector or repeater is configured between them.

## NFS

The three `tank` datasets are exported below an NFSv4 root at `/srv` to:

- LAN clients in `192.168.68.0/24`, with TCP port 2049 allowed on `enp3s0`.
- WireGuard clients in `10.100.0.0/24`, with TCP port 2049 allowed on `wg0`.

Both exports use `rw,sync,no_subtree_check,root_squash,fsid=0,crossmnt`.
The LAN export additionally uses `insecure`, allowing clients to use
unprivileged source ports. NFSv3 is disabled. `crossmnt` exposes the mounted
child datasets through the NFSv4 namespace, and `nfs-server` requires all
three dataset mountpoints before starting.

After connecting WireGuard, a Linux client can mount the export with:

```sh
sudo mkdir -p /mnt/photos /mnt/public /mnt/nas
sudo mount -t nfs4 10.100.0.1:/photos /mnt/photos
sudo mount -t nfs4 10.100.0.1:/public /mnt/public
sudo mount -t nfs4 10.100.0.1:/nas /mnt/nas
```

The export uses `root_squash`. Write access therefore follows the numeric user
and group ownership and permissions stored on each dataset; configure matching
UIDs/GIDs or ACLs for clients that need to write. LAN clients can use
`tardis.local` or Tardis's LAN IP instead of `10.100.0.1`. WireGuard clients
must have `10.100.0.1/32` (or the tunnel subnet) in their `AllowedIPs`, with
a corresponding peer configured on Tardis.

### Ownership and Immich storage

Tardis fixes `kvineet`'s UID to `1000` and reserves UID/GID `980` for `immich`.
Tmpfiles rules configure:

- `/srv/photos`: mode `2775`, owned by `kvineet:users`.
- `/srv/photos/immich`: mode `0700`, owned by `immich:immich`.
- `/srv/nas` and `/srv/public`: recursively set to mode `2775` and ownership
  `kvineet:users`.

The local `immich` account supplies storage ownership; Tardis does not enable
the Immich application service. The
[kv-vpc Immich module](../kv-vpc/modules/immich.nix) mounts `10.100.0.1:/photos`
at `/mnt/photos` and bind-mounts its `library`, `ext-library`, `thumbs`, and
`encoded-video` directories into `/datadisk/immich/`. Those paths are directly
under `/srv/photos` on Tardis, not under `/srv/photos/immich`; verify their
existence and UID/GID permissions separately.

## Cloudflare DDNS

The native Cloudflare DDNS service is configured to update
`tardis.kvineet.in` at startup and every five minutes. The records are DNS-only
(not proxied), because Cloudflare's standard proxy does not carry WireGuard UDP
traffic. Their TTL is 300 seconds.

Create a scoped Cloudflare API token with `Zone:DNS:Edit` and `Zone:Zone:Read`
for the `kvineet.in` zone. Do not put it in this repository. After activating
the NixOS configuration, create the service credential file:

```sh
sudo install -d -m 0750 -o cloudflare-ddns -g cloudflare-ddns /var/lib/cloudflare-ddns
printf '%s\n' 'CLOUDFLARE_API_TOKEN=REPLACE_WITH_TOKEN' | \
  sudo install -m 0440 -o root -g cloudflare-ddns /dev/stdin \
    /var/lib/cloudflare-ddns/credentials.env
sudo systemctl restart cloudflare-ddns
```

The service remains inactive while the credential file is absent. Verify it
with `systemctl status cloudflare-ddns` and confirm both records in Cloudflare.
No separate `ip6Domains` override is configured. Only publish an AAAA record
if Tardis has globally reachable IPv6 and UDP 51820
is allowed by the IPv6 firewall; otherwise set `ip6Domains = [ ];` in the
service configuration. IPv4 still requires router port forwarding unless
Tardis owns the public IPv4 address directly.

## SSH

OpenSSH listens on port 22 and permits public-key authentication for `kvineet`
using the authorized keys inherited from the
[minimal configuration](../minimal/configuration.nix). Password and
keyboard-interactive authentication, root login, and X11 forwarding are
disabled; `MaxAuthTries` is `3`. Verify that the
corresponding private key works before ending the installation session:

```sh
ssh kvineet@tardis.local
```

The `kvineet` account is a normal user in the `wheel` group. Because it has no
password and SSH is key-only, members of `wheel` can use `sudo` without a
password. Access to the declared SSH private key therefore grants full
administrative access and must be protected accordingly.

Port 22 is currently open on all interfaces to support initial provisioning.
After WireGuard peers are configured and tested, it can be restricted to `wg0`
by setting `services.openssh.openFirewall = false` and adding port 22 to
`networking.firewall.interfaces.wg0.allowedTCPPorts`.