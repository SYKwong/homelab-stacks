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
| `truenas/doco-cd-app.yaml` | Custom App YAML to paste into TrueNAS WebUI |
| `stacks/filebrowser/` | FileBrowser (`:8082`) |
| `stacks/navidrome/` | Navidrome (`:4533`) |
| `stacks/jellyfin/` | Jellyfin (`:8096`) |
| `stacks/downloads/` | Gluetun + qBittorrent + MeTube + Deunhealth (`:8085`, `:8081`) |
| `stacks/qnetd/` | Corosync QDevice (`corosync-qnetd`) 3rd quorum vote for Proxmox cluster (`:5403/tcp`) |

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
