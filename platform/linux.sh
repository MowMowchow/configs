#!/usr/bin/env bash
# Linux platform layer. Sourced by install.sh after platform/common.sh.
#
# Supported: Ubuntu 24.04 LTS and newer (24.04 is the primary target and must
# work; 26.04 is supported best-effort). Debian is handled by the same layer.
#
# Known differences across that range, all handled below:
#   24.04  no `fastfetch` in the archive (apt has it from 25.04) -> upstream .deb
#   both   PEP 668 blocks `pip3 --user` (24.04 and newer)   -> pipx throughout
#   both   apt's neovim/kitty/node are too old              -> see the table
#
# Most of this file is not architecture — it is version archaeology. Ubuntu's
# apt ships versions too old for this config, so several tools come from
# elsewhere. Each of those blocks records WHY in a comment; do not "simplify"
# one back to apt without checking the version it ships.
#
#   neovim  apt 0.9.5  -> snap        (nvim-treesitter main needs 0.12+)
#   kitty   apt 0.32.2 -> tarball     (need >= 0.36 for *.auto.conf switching)
#   node    apt 18.x   -> NodeSource  (Mason servers + prettier want >= 20)
#   fonts   apt subset -> tarball     (Nerd Font glyphs)
#   sapling none       -> tarball     (upstream dropped .debs in May 2025)
#
# Two apt packages install under different names: fd-find provides `fdfind`
# and bat provides `batcat`, so both are shimmed into ~/.local/bin.

SYSTEMD_USER_DIR="$HOME/.config/systemd/user"

APT_PACKAGES=(
  tmux git curl wget zsh unzip
  ripgrep fd-find bat fzf zoxide fastfetch chafa
  build-essential pkg-config clang-format
  python3 python3-pip python3-venv pipx
  golang-go luarocks
  zsh-syntax-highlighting
  fonts-jetbrains-mono
  # kitty from apt is too old for auto-switching (0.32.2 on noble; the
  # *-theme.auto.conf convention needs >= 0.36 and `geninclude` >= 0.35), but
  # the package still provides mime associations and the hicolor icon. The
  # tarball below overrides the binary — NOT via PATH, which only ever
  # governed shells: GNOME launches from the .desktop entry with the systemd
  # user PATH, where ~/.local/bin does not appear. _install_kitty_desktop_entry
  # writes a user-level entry with an absolute Exec, which is what actually
  # decides which binary a GUI launch gets.
  kitty
  # gsettings + schemas: theme-manager's Linux appearance backend shells out
  # to them, and neither is guaranteed inside a container.
  libglib2.0-bin gsettings-desktop-schemas
  # Clipboard CLI tools for local Wayland/X11 scripts and editors (tmux itself
  # uses OSC 52 so copying works both locally and over SSH).
  wl-clipboard xclip
)

# Not in apt, or apt's version is too old.
CARGO_PACKAGES=(eza stylua)
PIPX_PACKAGES=(sqlfluff black isort)

KITTY_VERSION="${KITTY_VERSION:-0.46.2}"
SAPLING_VERSION="${SAPLING_VERSION:-0.2.20260317-201835+0234c21f}"
XREMAP_VERSION="${XREMAP_VERSION:-0.15.5}"

# UUID of the companion GNOME Shell extension, and where `gnome-extensions
# install` puts it. The gnome build of xremap is useless without this: it is
# what answers "which window has focus" over D-Bus (com.k0kubun.Xremap at
# /com/k0kubun/Xremap), because a Wayland compositor exposes no equivalent of
# X11's WM_CLASS query to an ordinary client.
XREMAP_EXT_UUID="xremap@k0kubun.com"
XREMAP_EXT_DIR="$HOME/.local/share/gnome-shell/extensions/$XREMAP_EXT_UUID"
XREMAP_EXT_INSTALL_HINT="https://extensions.gnome.org/extension/5060/xremap/"

# Which release asset to fetch. xremap ships one build per display server and
# they are not interchangeable — see platform_install_keybinds for what the
# wrong one does.
_xremap_flavour() {
  if [ "${XDG_SESSION_TYPE:-}" = "wayland" ] || [ -n "${WAYLAND_DISPLAY:-}" ]; then
    echo gnome
  else
    echo x11
  fi
}

# Checked on disk rather than via `gnome-extensions info`, which answers from
# the running gnome-shell over D-Bus: a freshly installed extension is absent
# there until the shell rescans, and on Wayland the shell cannot be restarted
# without ending the session. Disk is the honest source of truth here.
_xremap_gnome_ext_present() {
  [ -f "$XREMAP_EXT_DIR/metadata.json" ]
}
FASTFETCH_VERSION="${FASTFETCH_VERSION:-2.66.0}"
# Only used for the no-snap tarball fallback; the snap tracks stable itself.
#
# 0.12+, not 0.11: nvim-treesitter's main branch — which nvim/lua/jhou/lazy/
# treesitter.lua uses — requires it. 0.12 is a normal stable release, not a
# nightly, so there is no stability cost to meeting that floor.
NVIM_VERSION="${NVIM_VERSION:-v0.12.4}"

# ── Preflight ────────────────────────────────────────────────────

platform_preflight() {
  if [ "${EUID:-$(id -u)}" -eq 0 ]; then
    fail "do not run as root — this script sudos only where needed"
    fail "running as root would chown ~/.local and ~/.cargo to root"
    return 1
  fi

  # Prime the sudo cache and keep it warm: the tarball downloads below can
  # outlast the default timeout, and a re-prompt mid-run is easy to miss.
  sudo -v || { fail "sudo is required"; return 1; }
  ( while true; do sudo -n true; sleep 60; kill -0 "$$" 2>/dev/null || exit; done ) 2>/dev/null &
  SUDO_KEEPALIVE_PID=$!
  trap 'kill "$SUDO_KEEPALIVE_PID" 2>/dev/null || true' EXIT
}

# ── Packages ─────────────────────────────────────────────────────

platform_install_packages() {
  platform_preflight || return 1

  info "Packages (apt)"
  if ! need apt-get; then
    warn "no apt-get — install these yourself: ${APT_PACKAGES[*]}"
    return 0
  fi
  sudo apt-get update -qq || warn "apt-get update failed; using the current index"
  _apt_install_resilient "${APT_PACKAGES[@]}"

  mkdir -p "$LOCAL_BIN"
  need fdfind && [ ! -e "$LOCAL_BIN/fd" ]  && ln -s "$(command -v fdfind)" "$LOCAL_BIN/fd"  && ok "fd  -> fdfind"
  need batcat && [ ! -e "$LOCAL_BIN/bat" ] && ln -s "$(command -v batcat)" "$LOCAL_BIN/bat" && ok "bat -> batcat"

  _install_nerd_font
  _install_neovim
  _install_kitty
  _install_node
  _install_sapling
  _install_cargo_tools
  _install_pipx_tools

  if ! need spicetify; then
    warn "spicetify not installed — Linux Spotify is usually a snap, which blocks"
    warn "  the writable Spotify dir spicetify needs. See https://spicetify.app/docs"
  fi
  warn "aerospace is macOS-only — see sway / i3 / hyprland for Linux tiling"
}

# Batch-install, but never let one unavailable package sink the rest.
#
# `apt-get install a b c` is all-or-nothing: if any name is unknown to the
# archive the whole transaction aborts. Package availability genuinely varies
# across our supported range — `fastfetch`, for one, is absent from 24.04 and
# present from 25.04 — so a plain batch install would fail wholesale on the
# release we care most about. Batch first for speed, then fall back to
# one-at-a-time so we install everything that IS available and report the rest.
_apt_install_resilient() {
  if sudo apt-get install -y -qq "$@" 2>/dev/null; then
    ok "$# apt packages"
    return 0
  fi

  warn "batch install failed — retrying individually to isolate the gaps"
  local p unavailable=""
  for p in "$@"; do
    if dpkg -s "$p" >/dev/null 2>&1; then continue; fi
    sudo apt-get install -y -qq "$p" >/dev/null 2>&1 || unavailable="$unavailable $p"
  done

  if [ -n "$unavailable" ]; then
    warn "not available on this release:$unavailable"
    _apt_fallback_for $unavailable
  else
    ok "$# apt packages (installed individually)"
  fi
  return 0
}

# Best-effort alternatives for packages missing on older releases. Anything
# without an alternative degrades gracefully on its own — zshrc guards the
# fastfetch call with `command -v`, for instance.
_apt_fallback_for() {
  local p
  for p in "$@"; do
    case "$p" in
      fastfetch) _install_fastfetch_deb ;;
      pipx)
        # 24.04 has pipx, but if it is ever missing the python formatters
        # still need a home.
        # --break-system-packages is required from 24.04 on: PEP 668 marks
        # the interpreter externally-managed (/usr/lib/python3.12/EXTERNALLY-
        # MANAGED) and pip refuses outright without it. --user still keeps
        # this out of /usr/lib/python3/dist-packages, so nothing system-wide
        # is actually broken. Not normally reached: noble does ship pipx.
        python3 -m pip install --user --break-system-packages pipx >/dev/null 2>&1 \
          && ok "pipx (pip --user fallback)" \
          || warn "  pipx unavailable — black/isort/sqlfluff will be skipped"
        ;;
      *) : ;;
    esac
  done
}

# fastfetch is only in the Ubuntu archive from 25.04, but we target 24.04 LTS.
# Upstream publishes .deb packages that cover "Ubuntu 20.04 or newer", so use
# those rather than a third-party apt source.
#
# Chosen over the alternatives on purpose:
#   ppa:zhangsongcui3371/fastfetch  works on 22.04+ and auto-updates, but adds
#                                   a third-party apt source, which is often
#                                   unwanted (or blocked) on a managed machine.
#                                   Set FASTFETCH_USE_PPA=1 to prefer it.
#   snap                            actively wrong here: fastfetch's whole job
#                                   is host introspection, and snap confinement
#                                   restricts exactly that.
#   linuxbrew / build from source   far too heavy for one banner.
#
# The plain .deb targets current glibc; there is also a `-polyfilled` build for
# older systems, which 24.04 (glibc 2.39) does not need.
_install_fastfetch_deb() {
  if need fastfetch; then
    ok "fastfetch $(fastfetch --version 2>/dev/null | awk '{print $2}')"
    return 0
  fi

  if [ "${FASTFETCH_USE_PPA:-0}" = 1 ]; then
    if sudo add-apt-repository -y ppa:zhangsongcui3371/fastfetch >/dev/null 2>&1 \
        && sudo apt-get update -qq && sudo apt-get install -y -qq fastfetch; then
      ok "fastfetch (PPA)"
      return 0
    fi
    warn "  PPA install failed — falling back to the upstream .deb"
  fi

  local arch
  case "$(uname -m)" in
    x86_64)          arch=amd64 ;;
    aarch64 | arm64) arch=aarch64 ;;
    armv7l)          arch=armv7l ;;
    *) warn "  no fastfetch .deb for $(uname -m) — banner will be skipped"; return 0 ;;
  esac

  local tmp; tmp="$(mktemp -d)"
  local url="https://github.com/fastfetch-cli/fastfetch/releases/download/${FASTFETCH_VERSION}/fastfetch-linux-${arch}.deb"
  if curl -fsSL "$url" -o "$tmp/fastfetch.deb" \
      && sudo apt-get install -y -qq "$tmp/fastfetch.deb" >/dev/null 2>&1; then
    # apt-get install of a local .deb resolves dependencies, unlike dpkg -i.
    ok "fastfetch $FASTFETCH_VERSION (upstream .deb)"
  else
    warn "  fastfetch .deb install failed — the shell banner will be skipped"
    warn "  alternative: FASTFETCH_USE_PPA=1 ./install.sh --only packages"
  fi
  rm -rf "$tmp"
}

_install_nerd_font() {
  local dir="$HOME/.local/share/fonts/JetBrainsMono-NerdFont"
  if [ -d "$dir" ] && find "$dir" -name '*.ttf' -print -quit | grep -q .; then
    ok "JetBrainsMono Nerd Font"
    return
  fi
  mkdir -p "$dir"
  local tmp; tmp="$(mktemp -d)"
  if curl -fsSL -o "$tmp/f.tar.xz" \
      https://github.com/ryanoasis/nerd-fonts/releases/latest/download/JetBrainsMono.tar.xz; then
    tar -xf "$tmp/f.tar.xz" -C "$dir"
    fc-cache -f "$dir" >/dev/null 2>&1
    ok "JetBrainsMono Nerd Font (tarball)"
  else
    warn "Nerd Font download failed — icons will render as boxes"
  fi
  rm -rf "$tmp"
}

# apt ships 0.9.5. blink.cmp needs 0.10; lsp.lua uses vim.lsp.config and
# vim.lsp.enable, which are 0.11. Without this the plugin set will not load.
_install_neovim() {
  if snap list nvim >/dev/null 2>&1; then
    ok "nvim $(snap list nvim | awk 'NR==2 {print $2}') (snap)"
    return
  fi
  if need snap; then
    # Remove apt's copy first so PATH resolves to /snap/bin/nvim.
    dpkg -l neovim 2>/dev/null | grep -q '^ii' && sudo apt-get remove -y -qq neovim
    if sudo snap install nvim --classic; then
      ok "nvim $(snap list nvim | awk 'NR==2 {print $2}') (snap)"
      return
    fi
    warn "snap install nvim failed — falling back to the upstream tarball"
  fi
  _install_neovim_tarball
}

# Fallback for hosts with no snapd: Docker/LXC, WSL, minimal cloud images,
# managed images that strip it, and Debian (which common.sh routes here too).
#
# Without this the run finished with NO neovim at all — `neovim` is
# deliberately absent from APT_PACKAGES because apt's 0.9.5 is too old, so the
# snapless path installed nothing and only warned. packages_verify does notice
# the missing nvim, but that downgrades the stage to UNVERIFIED rather than
# failing, and the installer still exits 0.
_install_neovim_tarball() {
  local dir="$HOME/.local/nvim"
  local arch; arch="$(uname -m)"
  case "$arch" in
    aarch64 | arm64) arch=arm64 ;;
    *) arch=x86_64 ;;
  esac
  info "  installing neovim $NVIM_VERSION ($arch) — apt's 0.9.5 is far below the 0.12 floor"
  local tmp; tmp="$(mktemp -d)"
  if curl -fsSL "https://github.com/neovim/neovim/releases/download/${NVIM_VERSION}/nvim-linux-${arch}.tar.gz" -o "$tmp/nvim.tgz" \
      && rm -rf "$dir" && mkdir -p "$dir" \
      && tar -xzf "$tmp/nvim.tgz" -C "$dir" --strip-components=1; then
    ln -sf "$dir/bin/nvim" "$LOCAL_BIN/nvim"
    ok "nvim $NVIM_VERSION -> $LOCAL_BIN (tarball)"
  else
    warn "neovim tarball failed — no nvim >= 0.12; treesitter will not work"
  fi
  rm -rf "$tmp"
}

# apt ships 0.32.2; the *.auto.conf dark/light switching this whole theme
# system relies on needs >= 0.36. No usable PPA or snap, so: upstream tarball.
_install_kitty() {
  local dir="$HOME/.local/kitty.app"
  local have=""
  [ -x "$dir/bin/kitty" ] && have="$("$dir/bin/kitty" --version 2>/dev/null | awk '{print $2}')"
  if [ "$have" = "$KITTY_VERSION" ]; then
    ok "kitty $KITTY_VERSION (tarball)"
    _install_kitty_desktop_entry
    return
  fi
  # Upstream publishes x86_64 and arm64 builds under different suffixes.
  local arch; arch="$(uname -m)"
  case "$arch" in
    aarch64 | arm64) arch=arm64 ;;
    *) arch=x86_64 ;;
  esac
  info "  installing kitty $KITTY_VERSION ($arch) — apt's 0.32.2 cannot auto-switch"
  local tmp; tmp="$(mktemp -d)"
  if curl -fsSL "https://github.com/kovidgoyal/kitty/releases/download/v${KITTY_VERSION}/kitty-${KITTY_VERSION}-${arch}.txz" -o "$tmp/k.txz" \
      && mkdir -p "$dir" && tar -xJf "$tmp/k.txz" -C "$dir"; then
    ln -sf "$dir/bin/kitty"  "$LOCAL_BIN/kitty"
    ln -sf "$dir/bin/kitten" "$LOCAL_BIN/kitten"
    ok "kitty $KITTY_VERSION -> $LOCAL_BIN (shells) + desktop entry (GUI)"
    _install_kitty_desktop_entry
  else
    warn "kitty tarball failed — apt 0.32.2 remains; auto-switching unavailable"
  fi
  rm -rf "$tmp"
}

# The $LOCAL_BIN symlinks above only fix *shells*. GNOME launches apps from
# /usr/share/applications using the systemd user PATH, which does not contain
# ~/.local/bin — that is added by zshrc, and an interactive shell rc is never
# sourced for a graphical session. So /usr/share/applications/kitty.desktop's
# bare `Exec=kitty` resolves to apt's /usr/bin/kitty on every GUI launch, no
# matter what a terminal's PATH says.
#
# That is not cosmetic: 0.32.2 predates `geninclude` (0.35) and the
# *-theme.auto.conf convention (0.36), so it silently ignores both and logs
# only "Ignoring unknown config key: geninclude". The whole theme system, the
# Linux keybindings and the font spec all quietly do nothing.
#
# Fix it where the launcher actually looks: a user-level entry, which XDG
# precedence puts ahead of /usr/share, with Exec/TryExec/Icon written as
# absolute paths so nothing depends on PATH at all. Icon must be absolute too
# — `Icon=kitty` currently resolves only because the apt package supplies the
# hicolor icon, so it would break the day that package is removed.
_install_kitty_desktop_entry() {
  local dir="$HOME/.local/kitty.app"
  local src="$dir/share/applications"
  local apps="$HOME/.local/share/applications"
  local icon="$dir/share/icons/hicolor/256x256/apps/kitty.png"
  local base out

  [ -x "$dir/bin/kitty" ] || return 0
  mkdir -p "$apps" || return 0

  for base in kitty kitty-open; do
    [ -r "$src/$base.desktop" ] || continue
    out="$apps/$base.desktop"
    sed -e "s|^TryExec=kitty\$|TryExec=$dir/bin/kitty|" \
        -e "s|^Exec=kitty\$|Exec=$dir/bin/kitty|" \
        -e "s|^Exec=kitty |Exec=$dir/bin/kitty |" \
        -e "s|^Icon=kitty\$|Icon=$icon|" \
        "$src/$base.desktop" > "$out" || continue
  done

  if command -v update-desktop-database >/dev/null 2>&1; then
    update-desktop-database "$apps" >/dev/null 2>&1
  fi
  ok "  kitty desktop entry -> $dir/bin/kitty (GUI bypasses PATH)"
}

_install_node() {
  if need node && [ "$(node --version 2>/dev/null | sed 's/v//' | cut -d. -f1)" -ge 20 ] 2>/dev/null; then
    ok "node $(node --version)"
    return
  fi
  info "  installing Node.js LTS via NodeSource (apt's is too old for Mason)"
  if curl -fsSL https://deb.nodesource.com/setup_lts.x | sudo -E bash - >/dev/null 2>&1 \
      && sudo apt-get install -y -qq nodejs; then
    ok "node $(node --version)"
  else
    warn "NodeSource install failed — Mason servers and prettier may not work"
  fi
}

# Upstream stopped shipping .debs in May 2025; the tarball is the canonical
# Linux install. zshrc adds ~/.local/share/sapling to PATH.
_install_sapling() {
  local dir="$HOME/.local/share/sapling"
  local have=""
  [ -x "$dir/sl" ] && have="$("$dir/sl" --version 2>/dev/null | head -1 | awk '{print $2}')"
  if [ "$have" = "$SAPLING_VERSION" ]; then
    ok "sapling $SAPLING_VERSION"
    return
  fi
  local arch; arch="$(uname -m | sed 's/x86_64/x64/;s/aarch64/arm64/')"
  # The version contains a literal '+', URL-encoded in the tag path segment
  # but left as-is in the filename — that asymmetry matches upstream's URLs.
  local tag="${SAPLING_VERSION//+/%2B}"
  mkdir -p "$dir"
  if curl -fsSL "https://github.com/facebook/sapling/releases/download/${tag}/sapling-${SAPLING_VERSION}-linux-${arch}.tar.xz" | tar -xJf - -C "$dir"; then
    ln -sf "$dir/sl" "$LOCAL_BIN/sl"
    ok "sapling $SAPLING_VERSION -> $LOCAL_BIN/sl"
  else
    warn "sapling download failed — sl unavailable"
  fi
}

_install_cargo_tools() {
  if ! need cargo; then
    warn "cargo not found — skipping: ${CARGO_PACKAGES[*]} tree-sitter-cli"
    return
  fi
  for p in "${CARGO_PACKAGES[@]}"; do
    if need "$p"; then ok "$p"; else
      cargo install --quiet "$p" && ok "$p (cargo)" || warn "cargo install $p failed"
    fi
  done

  # nvim-treesitter v1.0 (main branch) requires tree-sitter-cli >= 0.26.1;
  # apt has 0.20.8. --no-default-features skips the wasm feature, whose
  # rquickjs-sys dependency needs libclang's stdbool.h path and fails to
  # build on a vanilla Ubuntu box. That flag encodes a real debugging session.
  if need tree-sitter && [ "$(tree-sitter --version 2>/dev/null | awk '{print $2}' | cut -d. -f2)" -ge 26 ] 2>/dev/null; then
    ok "tree-sitter $(tree-sitter --version | awk '{print $2}')"
  else
    cargo install tree-sitter-cli --no-default-features --quiet \
      && ok "tree-sitter-cli (cargo, no wasm)" || warn "tree-sitter-cli failed"
  fi
}

# Ubuntu 24.04 and newer enforce PEP 668, so `pip3 install --user` is blocked
# outright.
_install_pipx_tools() {
  if ! need pipx; then
    warn "pipx not found — skipping: ${PIPX_PACKAGES[*]}"
    return
  fi
  for p in "${PIPX_PACKAGES[@]}"; do
    if need "$p"; then ok "$p"; else
      pipx install "$p" >/dev/null 2>&1 && ok "$p (pipx)" || warn "pipx install $p failed"
    fi
  done
}

# ── Service ──────────────────────────────────────────────────────

platform_install_daemon() {
  info "theme-manager service (systemd user unit)"
  if ! need systemctl; then
    warn "no systemd — start 'theme-manager watch' however this system does it"
    return 0
  fi

  mkdir -p "$SYSTEMD_USER_DIR"
  cat > "$SYSTEMD_USER_DIR/theme-manager.service" <<EOF
[Unit]
Description=theme-manager — follow the desktop light/dark setting
After=graphical-session.target
PartOf=graphical-session.target

[Service]
Type=simple
ExecStart=$LOCAL_BIN/theme-manager watch
Restart=on-failure
RestartSec=5s
StandardOutput=journal
StandardError=journal

[Install]
WantedBy=default.target
EOF
  ok "theme-manager.service written"

  systemctl --user daemon-reload 2>/dev/null || true
  if systemctl --user enable --now theme-manager.service 2>/dev/null; then
    ok "enabled and started"
  else
    warn "could not enable (no user session bus?)"
    warn "  over plain SSH try: loginctl enable-linger $USER"
  fi
}

# ── macOS-style Super shortcuts (xremap) ─────────────────────────
# Optional; GNOME/X11 only. See docs/keybinds-linux.md for the design
# and the rollback procedure.

platform_install_keybinds() {
  info "macOS-style Super shortcuts (xremap)"

  # No graphical session: nothing here can ever work, and doing it anyway is
  # not free. `systemctl --user enable --now` blocks for the full 90s start
  # timeout on an ExecStartPre that waits for a DISPLAY which never arrives,
  # then the unit churns on Restart=on-failure for the rest of the session.
  # It also adds the user to the `input` group and installs a uinput udev
  # rule — real keystroke-capture privilege — on a box that will never use it.
  if [ -z "${DISPLAY:-}" ] && [ -z "${WAYLAND_DISPLAY:-}" ]; then
    warn "no graphical session — skipping xremap (headless/SSH host)"
    return 0
  fi

  # xremap needs a different build per display server, and the x11 one does
  # not degrade gracefully under Wayland: it starts fine (GNOME exports
  # DISPLAY via XWayland) but cannot read WM_CLASS for Wayland-native
  # windows, so the `application: only:` terminal layer silently stops
  # matching and every binding falls through to the global block. That turns
  # Super+C into SIGINT and Super+S into XOFF inside the terminal — worse
  # than not running at all. Ubuntu 24.04 defaults to Wayland.
  #
  # The gnome build needs the companion Xremap GNOME Shell extension, which
  # cannot be installed non-interactively, so refuse rather than pretend.
  if [ "${XDG_SESSION_TYPE:-}" = "wayland" ] || [ -n "${WAYLAND_DISPLAY:-}" ]; then
    # Skipping the install is not enough when a unit from a previous X11
    # session is still enabled: it keeps starting, keeps reporting
    # "application-client: X11 (supported: true)" because XWayland exports
    # DISPLAY, and keeps failing to read WM_CLASS for every Wayland-native
    # window. Tear it down rather than leaving it to misfire.
    # The gnome build asks the Xremap GNOME Shell extension for the focused
    # window over D-Bus, which is the only way to get WM_CLASS for a
    # Wayland-native client. Without the extension it is no better than the
    # x11 build, so the extension — not the session — is the real gate.
    if ! _xremap_gnome_ext_present; then
      if systemctl --user is-active --quiet xremap.service 2>/dev/null \
         || systemctl --user is-enabled --quiet xremap.service 2>/dev/null; then
        warn "Wayland session, no Xremap extension — disabling the stale unit"
        echo "      Left running here it cannot scope the terminal layer, so"
        echo "      Super+C sends SIGINT and Super+S sends XOFF in the terminal."
        systemctl --user disable --now xremap.service >/dev/null 2>&1 \
          && ok "  xremap.service stopped and disabled" \
          || warn "  could not disable xremap.service — do it by hand"
      else
        warn "Wayland session — skipping xremap (needs the Xremap extension)"
      fi
      echo "      Install it, then re-run this stage:"
      echo "      $XREMAP_EXT_INSTALL_HINT"
      return 0
    fi
    ok "Xremap GNOME extension present — using the gnome build"
  fi

  local dir="$HOME/.local/xremap.app"
  local have=""
  [ -x "$dir/xremap" ] && have="$("$dir/xremap" --version 2>/dev/null | awk '{print $2}')"
  # `xremap --version` reports only the version, never which display-server
  # build it is, so a version match alone would happily keep an x11 binary
  # after an X11 -> Wayland switch. Stamp the flavour beside the binary and
  # compare that too.
  local want_flavour; want_flavour="$(_xremap_flavour)"
  local have_flavour; have_flavour="$(cat "$dir/.flavour" 2>/dev/null || echo unknown)"
  if [ "$have" = "$XREMAP_VERSION" ] && [ "$have_flavour" = "$want_flavour" ]; then
    ok "xremap $XREMAP_VERSION ($want_flavour)"
  else
    local tmp; tmp="$(mktemp -d)"
    if curl -fsSL "https://github.com/xremap/xremap/releases/download/v${XREMAP_VERSION}/xremap-linux-$(uname -m)-$(_xremap_flavour).zip" -o "$tmp/x.zip" \
        && mkdir -p "$dir" && unzip -o "$tmp/x.zip" -d "$dir" >/dev/null; then
      chmod +x "$dir/xremap"
      printf '%s\n' "$want_flavour" > "$dir/.flavour"
      ln -sf "$dir/xremap" "$LOCAL_BIN/xremap"
      ok "xremap $XREMAP_VERSION ($(_xremap_flavour)) -> $LOCAL_BIN/xremap"
    else
      warn "xremap install failed — Super shortcuts unavailable"
      rm -rf "$tmp"; return 0
    fi
    rm -rf "$tmp"
  fi

  # uinput access so xremap runs as the user rather than root.
  if grep -q 'KERNEL=="uinput"' /etc/udev/rules.d/99-input.rules 2>/dev/null; then
    ok "uinput udev rule present"
  else
    echo 'KERNEL=="uinput", GROUP="input", TAG+="uaccess", MODE:="0660", OPTIONS+="static_node=uinput"' \
      | sudo tee /etc/udev/rules.d/99-input.rules >/dev/null
    echo uinput | sudo tee /etc/modules-load.d/uinput.conf >/dev/null
    sudo modprobe uinput 2>/dev/null || true
    sudo udevadm control --reload-rules 2>/dev/null || true
    sudo udevadm trigger 2>/dev/null || true
    ok "uinput rule installed (group=input)"
  fi

  if id -nG "$USER" | tr ' ' '\n' | grep -qx input; then
    ok "$USER in input group"
  else
    sudo gpasswd -a "$USER" input >/dev/null
    warn "added $USER to the input group — LOG OUT AND BACK IN before xremap works"
  fi

  # GNOME grabs several Super chords itself; free them first.
  case "${XDG_CURRENT_DESKTOP:-}" in
    *GNOME*)
      if need gsettings; then
        gsettings set org.gnome.mutter overlay-key '' 2>/dev/null || true
        gsettings set org.gnome.desktop.wm.keybindings switch-input-source "[]" 2>/dev/null || true
        gsettings set org.gnome.desktop.wm.keybindings switch-input-source-backward "[]" 2>/dev/null || true
        gsettings set org.gnome.shell.keybindings toggle-overview "['<Super>space']" 2>/dev/null || true
        gsettings set org.gnome.shell.keybindings toggle-message-tray "[]" 2>/dev/null || true
        gsettings set org.gnome.shell.keybindings toggle-application-view "[]" 2>/dev/null || true
        gsettings set org.gnome.settings-daemon.plugins.media-keys screensaver "['<Control><Alt>l']" 2>/dev/null || true
        # Free Super+LeftClick from Mutter's window-drag grab so Super+click
        # reaches kitty (open links) and browsers, keeping Alt+drag for moving windows.
        gsettings set org.gnome.desktop.wm.preferences mouse-button-modifier '<Alt>' 2>/dev/null || true
        ok "GNOME shortcuts rebound (lock screen is now Ctrl+Alt+L, window drag is Alt)"
      fi
      ;;
    *) warn "not GNOME — skipped desktop shortcut rebinds" ;;
  esac

  mkdir -p "$SYSTEMD_USER_DIR"
  cat > "$SYSTEMD_USER_DIR/xremap.service" <<'UNIT'
[Unit]
Description=xremap macOS-style keyboard remapping
After=graphical-session.target
PartOf=graphical-session.target

[Service]
# Wait until window information is actually answerable, then start. xremap
# probes this once at startup and silently falls back to "no window info" if
# it is not ready — and in that mode every `application:`-scoped rule stops
# matching, so the terminal layer vanishes and its bindings fall through to
# the global block. It never retries and never logs a warning.
#
# The right readiness signal differs per session, so this probes for the one
# that matters here rather than for DISPLAY, which on Wayland is exported by
# XWayland long before (and independently of) anything that can answer:
#   Wayland -> the Xremap GNOME Shell extension's D-Bus method
#   X11     -> DISPLAY in the systemd user environment
#
# Bounded at ~60s. The original loop was unbounded, which on a session that
# never satisfies it burns the full 90s unit start timeout and then churns
# on Restart=on-failure for the rest of the login.
ExecStartPre=/bin/sh -c 'n=0; while [ $n -lt 300 ]; do \
  if systemctl --user show-environment | grep -q "^WAYLAND_DISPLAY="; then \
    gdbus call --session --dest org.gnome.Shell \
      --object-path /com/k0kubun/Xremap \
      --method com.k0kubun.Xremap.ActiveWindow >/dev/null 2>&1 && exit 0; \
  elif systemctl --user show-environment | grep -q "^DISPLAY="; then \
    exit 0; \
  fi; \
  n=$((n+1)); sleep 0.2; \
done; exit 1'
ExecStart=%h/.local/bin/xremap --watch %h/.config/xremap/config.yml
Restart=on-failure
RestartSec=2
StandardOutput=journal
StandardError=journal

[Install]
WantedBy=graphical-session.target
UNIT
  ok "xremap.service written"

  systemctl --user daemon-reload 2>/dev/null || true
  systemctl --user enable --now xremap.service 2>/dev/null \
    && ok "xremap enabled + started" \
    || warn "xremap could not start — usually needs a logout/login first"
}

platform_notes() {
  echo "  - Ensure ~/.local/bin precedes /usr/bin in PATH (zshrc does this)."
  echo "  - Appearance follows org.gnome.desktop.interface color-scheme."
  echo "    On Ubuntu, light mode reports 'default', not 'prefer-light'."
  echo "  - Headless/SSH hosts have no OS appearance; the terminal drives the"
  echo "    theme there. 'theme-manager doctor' will tell you which applies."
  echo "  - xremap needs a logout/login the first time (input group membership)."
  echo "  - Linux support is less battle-tested than macOS; report anything odd."
}

# ── Platform helpers used by the shared stages ───────────────────

platform_fonts_present() {
  local d="$HOME/.local/share/fonts/JetBrainsMono-NerdFont"
  [ -d "$d" ] && find "$d" -name '*.ttf' -print -quit 2>/dev/null | grep -q .
}
platform_install_fonts() { _install_nerd_font; }

platform_install_pyformatters() {
  need pipx || { warn "pipx missing — black/isort unavailable"; return 0; }
  for p in black isort; do
    need "$p" || pipx install "$p" >/dev/null 2>&1 || warn "pipx install $p failed"
  done
  return 0
}

platform_service_running() {
  need systemctl || return 1
  systemctl --user is-active --quiet theme-manager.service 2>/dev/null
}

# "Present" has to mean "correct for the session we are actually in", not
# just "installed". The x11 build left enabled across an X11 -> Wayland switch
# is the case this exists to catch: everything below was still true, the stage
# reported satisfied on every run, and meanwhile the unit was live and
# mis-scoping every binding (see platform_install_keybinds for why that is
# actively worse than not running). Ubuntu 24.04 defaults to Wayland, so an
# upgrade flips this silently on a machine that was fine the day before.
platform_keybinds_present() {
  # On Wayland without the extension the goal state is the opposite of the
  # usual one: nothing installed and nothing running. Running the x11 build
  # here is worse than not running at all (see platform_install_keybinds), so
  # "satisfied" means the unit is stopped and disabled.
  if { [ "${XDG_SESSION_TYPE:-}" = "wayland" ] || [ -n "${WAYLAND_DISPLAY:-}" ]; } \
     && ! _xremap_gnome_ext_present; then
    ! systemctl --user is-active --quiet xremap.service 2>/dev/null \
      && ! systemctl --user is-enabled --quiet xremap.service 2>/dev/null
    return
  fi

  # Otherwise the normal goal: installed, unit written, uinput reachable —
  # and crucially the build must match the session. A version check alone
  # would call an x11 binary satisfied on a Wayland session, which is the
  # silent misconfiguration this whole stage exists to avoid.
  [ -x "$HOME/.local/xremap.app/xremap" ] \
    && [ "$(cat "$HOME/.local/xremap.app/.flavour" 2>/dev/null)" = "$(_xremap_flavour)" ] \
    && [ -f "$SYSTEMD_USER_DIR/xremap.service" ] \
    && id -nG "$USER" | tr ' ' '\n' | grep -qx input
}

# ── Stage registration ───────────────────────────────────────────
# Order matters: packages before anything that needs a compiler or git,
# rust before theme_manager, site_bootstrap early enough that a corporate
# proxy is configured before the network-heavy stages run.

stage site_bootstrap work

# curlrc first: a ~/.curlrc pointing at an unreachable proxy breaks every
# download below, and does it in a way that names no cause. Warn before the
# network-heavy stages rather than after they fail mysteriously.
stage curlrc
# rust BEFORE packages: the packages stage calls _install_cargo_tools, which
# needs cargo. With packages first, `need cargo` was false on a clean box and
# eza, stylua and tree-sitter-cli were skipped with only a warning — and since
# nothing persisted ~/.cargo/bin onto the login PATH, every later run skipped
# them again. `alias ls` is eza, so `ls` was broken in every new shell.
stage rust
stage packages
stage fonts
stage ohmyzsh
stage symlinks
stage tmux_plugins
stage formatters
stage theme_manager
stage service
stage keybinds
stage login_shell
# Same as macos.sh: no tracked definition exists, so only register it where one
# was loaded, rather than reporting BROKEN on every run.
if declare -f secrets_check >/dev/null; then stage secrets; fi
