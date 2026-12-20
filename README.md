# homelab-stacks

GitOps Docker Compose stacks for TrueNAS (`truenas.home.arpa`), managed by
[`doco-cd`](https://github.com/kimdre/doco-cd), encrypted with [SOPS](https://getsops.io/) + `age`,
and kept up to date by [Renovate](https://docs.renovatebot.com/).

## Layout

| Path | Purpose |
| :--- | :--- |
| `.doco-cd.yaml` | Active stacks reconciled by `doco-cd` (YAML multi-document format) |
| `.sops.yaml` | SOPS `age` recipients for `stacks/*/secrets/*.sops.env` (used once secret stacks are added) |
| `renovate.json` | Weekly Renovate config with Docker image digest pinning |
| `truenas/doco-cd-app.yaml` | Custom App YAML to paste into TrueNAS WebUI |
| `stacks/filebrowser/` | FileBrowser (`:8082`) |
| `stacks/navidrome/` | Navidrome (`:4533`) |
| `stacks/jellyfin/` | Jellyfin (`:8096`) |
| `stacks/downloads/` | Gluetun + qBittorrent + MeTube + Deunhealth (`:8085`, `:8081`) |

All host bind mounts use absolute `/mnt/apps/stacks/<stack>/...` and `/mnt/NAS/media/...` paths so
existing TrueNAS data and configs are preserved regardless of `doco-cd`'s internal clone directory.

## First-Time Bootstrap (`filebrowser`)

`filebrowser` has no secrets, so you can validate `doco-cd` + Renovate before setting up SOPS keys.

### 1. Publish the repository

```bash
git add -A
git commit -m "feat: scaffold doco-cd with filebrowser stack"
gh repo create homelab-stacks --public --source=. --push
```

### 2. Create the `apps/doco-cd` dataset & deploy `doco-cd`

1. In TrueNAS WebUI: **Datasets → `apps` → Add Dataset**, name it **`doco-cd`** (Dataset Preset:
   **Apps**). This creates `/mnt/apps/doco-cd` as a proper ZFS dataset visible in the GUI.
2. Stop **`filebrowser`** in Dockge so there is no container-name/port conflict.
3. In TrueNAS WebUI: **Apps → Discover Apps → Install via YAML**, paste
   `truenas/doco-cd-app.yaml`, and deploy.
4. Watch `doco-cd` reconcile (`ssh -t truenas 'sudo docker logs -f doco-cd'`) and verify
   `http://truenas.home.arpa:8082`.
5. Install the **Renovate** GitHub App on `SYKwong/homelab-stacks` to pin and update image digests
   weekly.

## Migrating Additional Stacks

Migrate one stack at a time:

1. Add `stacks/<name>/compose.yaml` (using absolute `/mnt/apps/stacks/<name>/...` paths).
2. Append a new `---` document for `<name>` in `.doco-cd.yaml`.
3. Stop `<name>` in Dockge, push to `main`, and verify via `docker ps` / `docker logs doco-cd`.

When migrating a stack with secrets (such as `downloads`), generate the TrueNAS + workstation `age`
keys, add their public keys to `.sops.yaml`, uncomment `SOPS_AGE_KEY_FILE` and the
`sops_age_key.txt` mount in `truenas/doco-cd-app.yaml`, and encrypt `stacks/<name>/secrets/*.sops.env`.

## Day-to-Day Commands

```bash
just edit-secret <stack> <name>   # Edit encrypted env file in $EDITOR
just update-keys                  # Re-encrypt after changing .sops.yaml
just check-secrets                # Ensure no plaintext .env is tracked
```
