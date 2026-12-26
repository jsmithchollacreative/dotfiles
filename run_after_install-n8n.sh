#!/usr/bin/env bash
# Installs the self-hosted n8n service on a new machine.
#
# Clones jsmithchollacreative/n8n into $HOME/code/n8n and installs its
# per-user systemd units (n8n Docker stack + Cloudflare Tunnel, idempotent).
# It no-ops cleanly wherever Docker, a running *user* systemd manager, or the
# tools to fetch the repo are missing, so it never breaks `chezmoi apply`
# (CI runners, macOS, minimal containers).
#
# Deliberately not `set -e`: a run_after hook must not fail the apply, so every
# risky step is handled explicitly and the script always exits 0.
set -uo pipefail

log() { printf 'install-n8n: %s\n' "$*"; }

REPO_SLUG="jsmithchollacreative/n8n"
REPO_DIR="${HOME:-$PWD}/code/n8n"

# --- prerequisites ----------------------------------------------------------
if ! command -v docker >/dev/null 2>&1; then
  log "docker unavailable, skipping"
  exit 0
fi
if ! command -v systemctl >/dev/null 2>&1; then
  log "systemd unavailable, skipping"
  exit 0
fi
# `timeout` guards against a hang when there is no reachable user bus.
if ! timeout 5 systemctl --user is-system-running >/dev/null 2>&1; then
  log "no running user systemd manager, skipping"
  exit 0
fi

# --- fetch or update the repo (best effort) ---------------------------------
fetch_repo() {
  if [ -d "$REPO_DIR/.git" ]; then
    if git -C "$REPO_DIR" pull --ff-only --quiet 2>/dev/null; then
      log "updated $REPO_DIR"
    else
      log "kept existing $REPO_DIR"
    fi
    return 0
  fi
  if command -v gh >/dev/null 2>&1 && gh repo clone "$REPO_SLUG" "$REPO_DIR" -- --quiet 2>/dev/null; then
    log "cloned $REPO_DIR"
    return 0
  fi
  if command -v git >/dev/null 2>&1 && git clone --quiet "git@github.com:${REPO_SLUG}.git" "$REPO_DIR" 2>/dev/null; then
    log "cloned $REPO_DIR"
    return 0
  fi
  log "could not fetch the repo"
  return 1
}

fetch_repo || exit 0

if [ ! -x "$REPO_DIR/scripts/install-service.sh" ]; then
  log "install script missing in $REPO_DIR, skipping"
  exit 0
fi

# --- install / refresh the services (never fail the apply) -------------------
if "$REPO_DIR/scripts/install-service.sh"; then
  log "n8n services ready"
else
  log "service install failed (continuing)"
fi

exit 0
