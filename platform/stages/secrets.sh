#!/usr/bin/env bash
# Ensure ~/.secrets exists and is readable only by its owner.
#
# API keys live outside the repo entirely — `.gitignore` carries `**/secrets*`
# so nothing of this shape can ever be committed by accident. That rule is also
# why this file needs an explicit `!platform/stages/secrets.sh` un-ignore: the
# glob matched the stage's own definition, so the stage was registered by both
# platform manifests while its file was silently untracked. Every install run
# then reported `secrets BROKEN` on a fresh clone, on both platforms.
#
# Two shapes are supported, because both are in use:
#   ~/.secrets        a single file of `export FOO=...` lines
#   ~/.secrets/       a directory of *.env fragments, one per service
# zshrc sources whichever it finds. The directory form scales better once
# there is more than a handful of services, and keeps unrelated keys from
# sharing a file. Non-.env files (*.pem and friends) may sit alongside; they
# are data, not shell, and are deliberately not sourced.
#
# Advisory about content, strict about permissions: this stage never writes a
# key and never edits an existing file. It only guarantees the container is
# present and not world- or group-readable.

_secrets_path() { printf '%s\n' "$HOME/.secrets"; }

# 0 iff ~/.secrets exists in either shape AND is owner-only.
secrets_check() {
  local p; p="$(_secrets_path)"
  [ -e "$p" ] || return 1

  local mode
  mode="$(stat -c '%a' "$p" 2>/dev/null || stat -f '%Lp' "$p" 2>/dev/null)"
  [ -n "$mode" ] || return 1

  # Directory wants 700, file wants 600. Anything looser is a finding:
  # these are live credentials on a multi-user-capable OS.
  if [ -d "$p" ]; then
    [ "$mode" = "700" ] || return 1
    # A fragment left group/world-readable defeats the directory's own mode
    # the moment the directory is opened up, so check them too.
    local f
    for f in "$p"/*; do
      [ -e "$f" ] || continue
      mode="$(stat -c '%a' "$f" 2>/dev/null || stat -f '%Lp' "$f" 2>/dev/null)"
      [ "$mode" = "600" ] || return 1
    done
    return 0
  fi

  [ "$mode" = "600" ]
}

secrets_apply() {
  local p; p="$(_secrets_path)"

  if [ ! -e "$p" ]; then
    # Default to the directory shape: it is the one that keeps scaling, and
    # an empty directory is a clearer prompt than an empty file.
    mkdir -p "$p" && chmod 700 "$p" \
      && ok "  created $p (add one <service>.env per key set)" \
      || { fail "  could not create $p"; return 1; }
    return 0
  fi

  # Exists but is too permissive — tighten in place. Never rewrite content.
  if [ -d "$p" ]; then
    chmod 700 "$p" || return 1
    local f
    for f in "$p"/*; do
      [ -f "$f" ] || continue
      chmod 600 "$f" || return 1
    done
    ok "  tightened $p to 700, fragments to 600"
  else
    chmod 600 "$p" || return 1
    ok "  tightened $p to 600"
  fi
}
