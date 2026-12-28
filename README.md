# homelab-stacks

GitOps Docker Compose stacks for TrueNAS (`truenas.home.arpa`), managed by
[`doco-cd`](https://github.com/kimdre/doco-cd), encrypted with [SOPS](https://getsops.io/) + `age`,
and kept up to date by [Renovate](https://docs.renovatebot.com/).

## Layout

| Path | Purpose |
| :--- | :--- |
| `.doco-cd.yaml` | Active stacks reconciled by `doco-cd` (YAML multi-document format) |
| `.sops.yaml` | SOPS `age` recipients for `stacks/*/secrets/*.sops.env` |
| `renovate.json` | Renovate config with Docker image digest pinning and grouped PRs |
| `.github/workflows/ci.yml` | PR/push CI: Compose & `.doco-cd.yaml` schema validation, `renovate.json` check, YAML/Dockerfile lint, secrets scan, image manifest (`linux/amd64`) & Trivy CVE summary |
| `.github/workflows/update-flake.yml` | Weekly `nix flake update` workflow (opens and squash-merges PR after verifying outputs) |
| `truenas/doco-cd-app.yaml` | Custom App YAML to paste into TrueNAS WebUI |
| `stacks/filebrowser/` | FileBrowser (`:8082`) |
| `stacks/navidrome/` | Navidrome (`:4533`) |
| `stacks/jellyfin/` | Jellyfin (`:8096`) |
| `stacks/downloads/` | Gluetun + qBittorrent + MeTube + Deunhealth (`:8085`, `:8081`) |
| `stacks/qnetd/` | Corosync QDevice (`corosync-qnetd`) 3rd quorum vote for Proxmox cluster (`:5403/tcp`) |
| `stacks/attic/` | Attic private Nix binary cache (`:8086`, SQLite on `/mnt/apps/stacks/attic/db`, chunks on `/mnt/NAS/nix-cache`) |
| `stacks/open-webui/` | Open WebUI chat frontend (`:8087`, backed by Gufo/`llama-swap` on `192.168.50.40:8080/v1`) |

All host bind mounts use absolute `/mnt/apps/stacks/<stack>/...` and `/mnt/NAS/media/...` paths so
existing TrueNAS data and configs are preserved regardless of `doco-cd`'s internal clone directory.

## TrueNAS `doco-cd` Bootstrap

1. In TrueNAS WebUI: **Datasets → `apps` → Add Dataset**, name it **`doco-cd`** (Dataset Preset:
   **Apps**). This creates `/mnt/apps/doco-cd` as a ZFS dataset visible in the GUI.
2. Place the TrueNAS `age` private key at `/mnt/apps/doco-cd/sops_age_key.txt` (`chmod 600`) so
   `doco-cd` can decrypt `stacks/*/secrets/*.sops.env`.
3. In TrueNAS WebUI: **Apps → Discover Apps → Install via YAML**, paste
   `truenas/doco-cd-app.yaml`, and deploy.
4. Watch `doco-cd` reconcile (`ssh -t truenas 'sudo docker logs -f doco-cd'`) and verify running
   containers with `docker ps`.

## Adding a New Stack

1. Add `stacks/<name>/compose.yaml` (using absolute `/mnt/apps/stacks/<name>/...` paths).
2. If the stack needs secrets, encrypt them under `stacks/<name>/secrets/*.sops.env` using the
   recipients in `.sops.yaml`.
3. Append a new `---` document for `<name>` in `.doco-cd.yaml`.
4. Merge to `main` and verify reconciliation via `docker ps` / `docker logs doco-cd`.

## Day-to-Day Commands

```bash
just edit-secret <stack> <name>   # Edit encrypted env file in $EDITOR
just update-keys                  # Re-encrypt after changing .sops.yaml
just check-secrets                # Ensure no plaintext .env is tracked
```

## Proxmox QDevice (`qnetd`) One-Time TLS Bootstrap

`stacks/qnetd` runs official Debian `corosync-qnetd` (`:5403/tcp`, NSS DB persisted at `/mnt/apps/stacks/qnetd/config`) as the 3rd quorum vote for the Proxmox `homelab` cluster. Because mutual TLS (`tls: on`) stores certificates in binary NSS SQLite databases (`cert9.db` / `key4.db`), `doco-cd` cannot perform the initial CSR signing automatically—this one-time exchange is only required when bootstrapping a brand-new `qnetd` NSS DB:

1. **Export the QNetd CA cert on TrueNAS** (after `doco-cd` starts `corosync-qnetd`):
   ```bash
   ssh -t truenas 'sudo install -m 644 /mnt/apps/stacks/qnetd/config/nssdb/qnetd-cacert.crt /tmp/qnetd-cacert.crt'
   ```
2. **Generate the cluster CSR on a Proxmox node** (with `corosync-qdevice` installed on all cluster nodes):
   ```bash
   scp -3 truenas:/tmp/qnetd-cacert.crt pve-n150:/tmp/qnetd-cacert.crt
   ssh pve-n150 'corosync-qdevice-net-certutil -i -c /tmp/qnetd-cacert.crt && corosync-qdevice-net-certutil -r -n homelab && rm -f /tmp/qnetd-cacert.crt'
   scp -3 pve-n150:/etc/corosync/qdevice/net/nssdb/qdevice-net-node.crq truenas:/tmp/qdevice-net-node.crq
   ```
3. **Sign the CSR inside `corosync-qnetd` on TrueNAS:**
   ```bash
   ssh -t truenas 'sudo docker cp /tmp/qdevice-net-node.crq corosync-qnetd:/tmp/qdevice-net-node.crq && sudo docker exec corosync-qnetd corosync-qnetd-certutil -s -c /tmp/qdevice-net-node.crq -n homelab && sudo docker cp corosync-qnetd:/etc/corosync/qnetd/nssdb/cluster-homelab.crt /tmp/cluster-homelab.crt && sudo chmod 644 /tmp/cluster-homelab.crt && sudo rm -f /tmp/qnetd-cacert.crt /tmp/qdevice-net-node.crq'
   ```
4. **Import the signed cert on the primary Proxmox node and distribute the `.p12` bundle to every other cluster node:**
   ```bash
   scp -3 truenas:/tmp/cluster-homelab.crt pve-n150:/tmp/cluster-homelab.crt
   ssh pve-n150 'corosync-qdevice-net-certutil -M -c /tmp/cluster-homelab.crt && rm -f /tmp/cluster-homelab.crt'
   # On each additional Proxmox node (e.g. pve-aix1pro):
   scp -3 pve-n150:/etc/corosync/qdevice/net/nssdb/qdevice-net-node.p12 pve-aix1pro:/tmp/qdevice-net-node.p12
   ssh pve-n150 "certutil -L -d /etc/corosync/qdevice/net/nssdb -n 'QNet CA' -a" | ssh pve-aix1pro 'cat > /tmp/qnetd-cacert.crt && corosync-qdevice-net-certutil -i -c /tmp/qnetd-cacert.crt && corosync-qdevice-net-certutil -m -c /tmp/qdevice-net-node.p12 && rm -f /tmp/qnetd-cacert.crt /tmp/qdevice-net-node.p12'
   ```
5. **Enable `corosync-qdevice` on all Proxmox nodes** (after adding the `quorum.device` block pointing to `192.168.51.10:5403`, `algorithm: ffsplit`, `tls: on` to `/etc/pve/corosync.conf`) and verify `pvecm status` reports `Quorate Qdevice`.

## Attic Nix Binary Cache (`attic`) One-Time Bootstrap

`stacks/attic` runs `ghcr.io/zhaofengli/attic` (`:8086`, SQLite DB on `/mnt/apps/stacks/attic/db`, Zstd deduplicated chunks on `NAS/nix-cache`, 30-day GC retention). On a brand-new database, create the private `homelab` cache and mint scoped JWTs once:

```bash
# 1. Mint a 1h admin token and create the private cache (using a temp config dir)
ssh -t truenas 'sudo docker exec attic atticadm -f /attic/server.toml make-token --sub admin --validity "1h" --create-cache homelab --configure-cache homelab --configure-cache-retention homelab --pull homelab --push homelab'
nix shell nixpkgs#attic-client -c attic login homelab https://cache.kyle-kwong.com <ADMIN_TOKEN>
nix shell nixpkgs#attic-client -c attic cache create homelab
nix shell nixpkgs#attic-client -c attic cache info homelab   # record Public Key for nix-config

# 2. Mint long-lived least-privilege tokens (store in nix-config via agenix)
ssh -t truenas 'sudo docker exec attic atticadm -f /attic/server.toml make-token --sub nix-clients --validity "10y" --pull homelab'
ssh -t truenas 'sudo docker exec attic atticadm -f /attic/server.toml make-token --sub nix-runner --validity "10y" --pull homelab --push homelab'
```
