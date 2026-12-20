set shell := ["bash", "-euo", "pipefail", "-c"]

default:
    @just --list

# Edit an encrypted SOPS env file in place (e.g. `just edit-secret downloads gluetun`)
edit-secret stack name:
    sops "stacks/{{ stack }}/secrets/{{ name }}.sops.env"

# Re-encrypt all *.sops.env files after updating keys in .sops.yaml
update-keys:
    find stacks -name '*.sops.env' -exec sops updatekeys -y {} +

# Verify no plaintext secret files are tracked by git
check-secrets:
    @if git ls-files '*.env' | grep -vE '\.(sops\.env|env\.example)$'; then \
      echo "ERROR: plaintext .env file is tracked by git!" >&2; \
      exit 1; \
    else \
      echo "OK: no plaintext .env files tracked."; \
    fi
