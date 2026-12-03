#!/bin/bash
#
# macOS Setup Script
# Bootstraps a macOS machine with development tools and AI coding assistants.
#
# Safe to run any number of times: every step checks what is already there
# and only changes what is missing. Run with --upgrade to also bring
# everything it installed up to date.
#
# Usage:
#   ./macos-setup.sh              # Full install
#   ./macos-setup.sh --upgrade    # Full install, then upgrade everything
#   ./macos-setup.sh --aliases    # Only update shell commands
#   ./macos-setup.sh --software   # Only install/update software
#   ./macos-setup.sh --help       # Show help
#   ./macos-setup.sh --locale=es_MX   # Set the terminal language without asking
#   ./macos-setup.sh --touch-id       # Use Touch ID for sudo without asking
#

set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
REPO_SLUG="${MACOS_BOOTSTRAP_REPO:-hpartidas/macos-bootstrap}"
REPO_REF="${MACOS_BOOTSTRAP_REF:-main}"
RAW_BASE="https://raw.githubusercontent.com/${REPO_SLUG}/${REPO_REF}"
CONFIG_DIR="$HOME/.config/macos-bootstrap"
APP_DIR="${MACOS_BOOTSTRAP_APP_DIR:-/Applications}"

ME="$(id -un)"
WORK_DIR="$(mktemp -d)"
SUDO_KEEPALIVE_PID=""
cleanup() {
    rm -rf "$WORK_DIR"
    if [ -n "$SUDO_KEEPALIVE_PID" ]; then
        kill "$SUDO_KEEPALIVE_PID" 2>/dev/null || true
    fi
}
trap cleanup EXIT

# npm packages installed globally. Edit to suit you.
NPM_GLOBALS=(
    "@anthropic-ai/claude-code"
    "vercel"
)

# Formulae from third-party taps in the Brewfile. Newer Homebrew ignores
# untrusted taps, so these are trusted explicitly before brew bundle runs.
TRUSTED_TAP_FORMULAE=(
    "supabase/tap/supabase"
)

# -----------------------------------------------------------------------------
# Arguments
# -----------------------------------------------------------------------------
INSTALL_SOFTWARE=false
INSTALL_ALIASES=false
UPGRADE=false
# Terminal language (LANG). Empty means ask, or keep the saved choice.
LOCALE_CHOICE="${MACOS_BOOTSTRAP_LOCALE:-}"
DEFAULT_LOCALE="en_US.UTF-8"
# Touch ID for sudo: "yes", "no", or empty to ask.
TOUCH_ID_CHOICE="${MACOS_BOOTSTRAP_TOUCH_ID:-}"

usage() {
    cat <<EOF
macOS Setup Script

Usage:
  ./macos-setup.sh              Full install
  ./macos-setup.sh --upgrade    Full install, then upgrade everything it manages
  ./macos-setup.sh --aliases    Only update shell commands
  ./macos-setup.sh --software   Only install/update software
  ./macos-setup.sh --all        Same as no arguments
  ./macos-setup.sh --help       Show this help

  --locale=LOCALE   Terminal language, e.g. en_US or es_MX (default en_US).
                    Without it you are asked, and Enter keeps the current one.
  --touch-id        Use Touch ID for sudo (and set iTerm2 up for it) without asking.
  --no-touch-id     Don't ask about Touch ID.

Short flags: -u (upgrade), -a (aliases), -s (software), -h (help)

Re-running is safe: anything already installed is left as it is,
unless --upgrade is given.
EOF
}

for arg in "$@"; do
    case $arg in
        --aliases|-a)  INSTALL_ALIASES=true ;;
        --software|-s) INSTALL_SOFTWARE=true ;;
        --upgrade|-u)  UPGRADE=true ;;
        --all) INSTALL_SOFTWARE=true; INSTALL_ALIASES=true ;;
        --locale=*) LOCALE_CHOICE="${arg#--locale=}" ;;
        --touch-id) TOUCH_ID_CHOICE=yes ;;
        --no-touch-id) TOUCH_ID_CHOICE=no ;;
        --help|-h) usage; exit 0 ;;
        *)
            echo "Unknown option: $arg"
            echo "Use --help for usage information"
            exit 1
            ;;
    esac
done

# No scope flag (or only --upgrade) means do everything.
if [ "$INSTALL_SOFTWARE" = false ] && [ "$INSTALL_ALIASES" = false ]; then
    INSTALL_SOFTWARE=true
    INSTALL_ALIASES=true
fi

# -----------------------------------------------------------------------------
# Helpers
# -----------------------------------------------------------------------------
# Decided once at startup: later checks can run inside loops whose stdin is
# redirected, where [ -t 0 ] would wrongly report no terminal.
if [ -t 0 ]; then INTERACTIVE=true; else INTERACTIVE=false; fi
is_interactive() {
    [ "$INTERACTIVE" = true ]
}

# Append a line to a file only if that exact line is not already there.
ensure_line() {
    local line="$1" file="$2"
    touch "$file"
    if ! grep -qxF "$line" "$file"; then
        printf '\n%s\n' "$line" >> "$file"
        echo "   Added to $file: $line"
    fi
}

# Copy a repo file to a destination, or download it when running without a
# local checkout. Only rewrites the destination when the content changed.
install_repo_file() {
    local rel="$1" dest="$2" tmp
    tmp="$WORK_DIR/$(basename "$rel").new"
    if [ -f "$SCRIPT_DIR/$rel" ]; then
        cp "$SCRIPT_DIR/$rel" "$tmp"
    elif ! curl -fsSL "$RAW_BASE/$rel" -o "$tmp"; then
        echo "⚠️  Could not download $rel, continuing..."
        return 0
    fi
    if [ -f "$dest" ] && cmp -s "$tmp" "$dest"; then
        rm -f "$tmp"
        echo "✅ $dest is up to date"
    else
        mv "$tmp" "$dest"
        echo "   Updated $dest"
    fi
}

# Turn "es_MX" or "es_MX.utf8" into "es_MX.UTF-8". Prints nothing when the
# value doesn't look like a locale.
normalize_locale() {
    local value="${1%%.*}"
    if [[ "$value" =~ ^[A-Za-z]{2,3}(_[A-Za-z]{2})?$ ]]; then
        echo "${value}.UTF-8"
    fi
}

# True when the system knows the locale (or can't tell us).
locale_available() {
    command -v locale &> /dev/null || return 0
    locale -a 2>/dev/null | tr '[:upper:]' '[:lower:]' | sed 's/utf-8$/utf8/' \
        | grep -qxF "$(echo "$1" | tr '[:upper:]' '[:lower:]' | sed 's/utf-8$/utf8/')"
}

# Get a Brewfile path, downloading it when there is no local checkout.
brewfile_path() {
    local name="$1" tmp
    if [ -f "$SCRIPT_DIR/brew/$name" ]; then
        echo "$SCRIPT_DIR/brew/$name"
        return 0
    fi
    tmp="$WORK_DIR/$name"
    if curl -fsSL "$RAW_BASE/brew/$name" -o "$tmp"; then
        echo "$tmp"
    else
        return 1
    fi
}

# Print the .app bundles a cask installs (e.g. "Obsidian.app").
cask_apps() {
    brew info --cask --json=v2 "$1" 2>/dev/null | tr -d '\n' |
        grep -o '"app": *\[[^]]*\]' | grep -o '"[^"]*\.app"' | tr -d '"'
}

# An app installed by another account can't update itself for this one, and
# Homebrew can't adopt it cleanly. Hand it to the current user first
# (root-owned apps are left alone: their installers update with admin rights).
fix_app_owner() {
    local path="$1" owner
    # shellcheck disable=SC2012  # owner of one known path
    owner="$(ls -ld "$path" | awk '{print $3}')"
    if [ "$owner" = "$ME" ] || [ "$owner" = "root" ]; then
        return 0
    fi
    if is_interactive && sudo chown -R "$ME" "$path"; then
        echo "   Changed owner of $(basename "$path") from $owner to $ME so it can update"
    else
        echo "⚠️  $(basename "$path") belongs to $owner, so it may fail to update. Fix with:"
        echo "     sudo chown -R $ME \"$path\""
    fi
}

# For casks not yet managed by Homebrew whose app already exists (installed
# by hand), fix the app's owner. Homebrew then adopts the existing app.
prepare_existing_apps() {
    local file="$1" installed cask app
    installed=" $(brew list --cask -1 2>/dev/null | tr '\n' ' ') "
    while IFS= read -r cask; do
        [[ "$installed" == *" $cask "* ]] && continue
        while IFS= read -r app; do
            if [ -n "$app" ] && [ -e "$APP_DIR/$app" ]; then
                fix_app_owner "$APP_DIR/$app"
            fi
        done < <(cask_apps "$cask")
    done < <(sed -n 's/^[[:space:]]*cask[[:space:]]*"\([^"]*\)".*/\1/p' "$file")
}

# Tap and trust the third-party formulae listed in TRUSTED_TAP_FORMULAE.
trust_tap_formulae() {
    local formula tap
    for formula in "${TRUSTED_TAP_FORMULAE[@]}"; do
        tap="${formula%/*}"
        brew tap "$tap" > /dev/null 2>&1 || echo "⚠️  Could not tap $tap, continuing..."
        # 'brew trust' only exists on Homebrew versions that require it.
        if brew help trust > /dev/null 2>&1; then
            brew trust --formula "$formula" > /dev/null 2>&1 || echo "⚠️  Could not trust $formula, continuing..."
        fi
    done
}

run_brewfile() {
    local name="$1" file
    if ! file="$(brewfile_path "$name")"; then
        echo "⚠️  Could not find $name, continuing..."
        return 0
    fi
    prepare_existing_apps "$file"
    trust_tap_formulae
    echo "   Applying $name..."
    local args=(bundle install --file="$file")
    [ "$UPGRADE" = true ] || args+=(--no-upgrade)
    if ! brew "${args[@]}"; then
        echo "⚠️  Some items in $name failed, continuing..."
        echo "   If an app was installed by hand and Homebrew couldn't adopt it (often an"
        echo "   older version), update it or delete it from $APP_DIR, then re-run."
    fi
}

# Clone a git repo, or update it with --upgrade when it is already there.
clone_or_update() {
    local url="$1" dir="$2" name
    name="$(basename "$dir")"
    if [ -d "$dir/.git" ]; then
        if [ "$UPGRADE" = true ]; then
            echo "   Updating $name..."
            git -C "$dir" pull --ff-only --quiet || echo "⚠️  Could not update $name, continuing..."
        else
            echo "✅ $name installed"
        fi
    else
        echo "   Installing $name..."
        mkdir -p "$(dirname "$dir")"
        git clone --depth 1 --quiet "$url" "$dir" || echo "⚠️  Could not install $name, continuing..."
    fi
}

# -----------------------------------------------------------------------------
# Start
# -----------------------------------------------------------------------------
if [ "$UPGRADE" = true ]; then
    echo "🚀 Setting up and upgrading macOS development environment..."
else
    echo "🚀 Setting up macOS development environment..."
fi
echo ""

if [ "$INSTALL_SOFTWARE" = true ]; then

    # Ask for sudo upfront (some cask installs need it) and keep it alive.
    if is_interactive; then
        echo "🔐 Some installations may require administrator privileges."
        echo "   You may be prompted for your password."
        echo ""
        sudo -v
        (while true; do sudo -n true; sleep 60; kill -0 "$$" || exit; done) 2>/dev/null &
        SUDO_KEEPALIVE_PID=$!
    fi

    # -------------------------------------------------------------------------
    # Xcode Command Line Tools
    # -------------------------------------------------------------------------
    echo "📦 Checking Xcode Command Line Tools..."
    if ! xcode-select -p &> /dev/null; then
        echo "   Installing Xcode Command Line Tools..."
        xcode-select --install || true
        echo ""
        echo "⚠️  Please complete the Xcode installation dialog and re-run this script"
        exit 1
    fi
    echo "✅ Xcode Command Line Tools installed"
    if [ "$UPGRADE" = true ]; then
        echo "ℹ️  Command Line Tools updates come from System Settings > General > Software Update"
    fi

    # -------------------------------------------------------------------------
    # Homebrew
    # -------------------------------------------------------------------------
    echo ""
    echo "📦 Checking Homebrew..."
    if ! command -v brew &> /dev/null; then
        for candidate in /opt/homebrew/bin/brew /usr/local/bin/brew; do
            if [ -x "$candidate" ]; then
                eval "$("$candidate" shellenv)"
                break
            fi
        done
    fi
    if ! command -v brew &> /dev/null; then
        echo "   Installing Homebrew..."
        NONINTERACTIVE=1 /bin/bash -c "$(curl -fsSL https://raw.githubusercontent.com/Homebrew/install/HEAD/install.sh)"
        for candidate in /opt/homebrew/bin/brew /usr/local/bin/brew; do
            if [ -x "$candidate" ]; then
                eval "$("$candidate" shellenv)"
                break
            fi
        done
    else
        echo "✅ Homebrew installed"
    fi

    # Make sure login shells can find brew (Apple Silicon installs to /opt/homebrew).
    BREW_BIN="$(command -v brew)"
    if [ "$BREW_BIN" = "/opt/homebrew/bin/brew" ]; then
        # shellcheck disable=SC2016  # written literally into .zprofile
        ensure_line 'eval "$(/opt/homebrew/bin/brew shellenv)"' "$HOME/.zprofile"
    fi

    # Homebrew only works for the user who owns its folders. Catch a prefix
    # owned by another account (or by root after a 'sudo brew') before every
    # install fails with "Permission denied".
    BREW_PREFIX="$(brew --prefix)"

    for dir in "$BREW_PREFIX/var/homebrew/locks" "$BREW_PREFIX/Cellar" "$BREW_PREFIX/bin"; do
        [ -e "$dir" ] || continue
        BAD="$(find "$dir" -maxdepth 1 ! -user "$ME" -print -quit 2>/dev/null)"
        if [ -n "$BAD" ] || [ ! -w "$dir" ]; then
            # shellcheck disable=SC2012  # owner of one known path, works on macOS and Linux
            OWNER="$(ls -ld "${BAD:-$dir}" | awk '{print $3}')"
            echo ""
            echo "❌ Homebrew at $BREW_PREFIX is not writable by $ME."
            echo "   ${BAD:-$dir} is owned by '$OWNER'."
            echo "   Homebrew must be owned by the user who runs it. This usually means another"
            echo "   account on this Mac installed it, or brew was once run with sudo."
            echo ""
            echo "   If you are the only one who uses Homebrew here, take ownership and re-run:"
            echo "     sudo chown -R $ME $BREW_PREFIX"
            echo "   (This stops the other account from using brew. Its installed apps keep working.)"
            exit 1
        fi
    done

    if [ "$UPGRADE" = true ]; then
        echo "   Updating Homebrew..."
        brew update || echo "⚠️  brew update failed, continuing..."
    fi

    # -------------------------------------------------------------------------
    # Homebrew packages and apps
    # -------------------------------------------------------------------------
    echo ""
    echo "📦 Installing CLI tools and applications..."
    run_brewfile Brewfile
    echo "ℹ️  Open Docker Desktop once from Applications to finish its setup"

    # -------------------------------------------------------------------------
    # Global npm packages
    # -------------------------------------------------------------------------
    echo ""
    echo "📦 Checking global npm packages..."
    if command -v npm &> /dev/null; then
        for pkg in "${NPM_GLOBALS[@]}"; do
            if npm ls -g --depth=0 "$pkg" &> /dev/null; then
                if [ "$UPGRADE" = true ]; then
                    echo "   Upgrading $pkg..."
                    npm install -g "$pkg@latest" || echo "⚠️  Failed to upgrade $pkg, continuing..."
                else
                    echo "✅ $pkg installed"
                fi
            else
                echo "   Installing $pkg..."
                npm install -g "$pkg" || echo "⚠️  Failed to install $pkg, continuing..."
            fi
        done
    else
        echo "⚠️  npm not found; skipping global npm packages (is node installed?)"
    fi

    # -------------------------------------------------------------------------
    # GitHub CLI authentication
    # -------------------------------------------------------------------------
    echo ""
    echo "📦 Checking GitHub CLI authentication..."
    if ! command -v gh &> /dev/null; then
        echo "⚠️  gh not found; skipping authentication"
    elif gh auth status &> /dev/null; then
        echo "✅ GitHub CLI authenticated"
    elif is_interactive; then
        echo "   Please authenticate with GitHub:"
        gh auth login || echo "⚠️  GitHub authentication skipped, run 'gh auth login' later"
    else
        echo "ℹ️  Run 'gh auth login' later to authenticate the GitHub CLI"
    fi

    # -------------------------------------------------------------------------
    # zsh as the default shell
    # -------------------------------------------------------------------------
    echo ""
    echo "📦 Checking default shell..."
    CURRENT_SHELL="$(dscl . -read "/Users/$ME" UserShell 2>/dev/null | awk '{print $2}')"
    if [ "$CURRENT_SHELL" = "/bin/zsh" ]; then
        echo "✅ zsh is the default shell"
    elif is_interactive; then
        echo "   Changing default shell from ${CURRENT_SHELL:-unknown} to /bin/zsh..."
        sudo chsh -s /bin/zsh "$ME" || echo "⚠️  Could not change the shell; run 'chsh -s /bin/zsh' later"
    else
        echo "ℹ️  Default shell is ${CURRENT_SHELL:-unknown}; run 'chsh -s /bin/zsh' to switch to zsh"
    fi

    # -------------------------------------------------------------------------
    # Oh My Zsh
    # -------------------------------------------------------------------------
    echo ""
    echo "📦 Checking Oh My Zsh..."
    OMZ_DIR="${ZSH:-$HOME/.oh-my-zsh}"
    if [ -f "$OMZ_DIR/oh-my-zsh.sh" ]; then
        if [ "$UPGRADE" = true ]; then
            echo "   Upgrading Oh My Zsh..."
            ZSH="$OMZ_DIR" zsh -f "$OMZ_DIR/tools/upgrade.sh" || echo "⚠️  Oh My Zsh upgrade failed, continuing..."
        else
            echo "✅ Oh My Zsh installed"
        fi
    else
        echo "   Installing Oh My Zsh..."
        if [ -f "$HOME/.zshrc" ]; then
            echo "   Your current ~/.zshrc will be saved as ~/.zshrc.pre-oh-my-zsh"
        fi
        # --unattended: no prompts, no shell change, don't start a new zsh.
        if curl -fsSL https://raw.githubusercontent.com/ohmyzsh/ohmyzsh/master/tools/install.sh -o "$WORK_DIR/omz-install.sh"; then
            ZSH="$OMZ_DIR" sh "$WORK_DIR/omz-install.sh" --unattended || echo "⚠️  Oh My Zsh install failed, continuing..."
        else
            echo "⚠️  Could not download the Oh My Zsh installer, continuing..."
        fi
    fi

    # -------------------------------------------------------------------------
    # zsh theme, plugins, completions and font
    # -------------------------------------------------------------------------
    echo ""
    echo "📦 Configuring zsh (theme, plugins, completions)..."
    ZSH_CUSTOM_DIR="${ZSH_CUSTOM:-$OMZ_DIR/custom}"
    clone_or_update https://github.com/marlonrichert/zsh-autocomplete.git "$ZSH_CUSTOM_DIR/plugins/zsh-autocomplete"
    clone_or_update https://github.com/zsh-users/zsh-syntax-highlighting.git "$ZSH_CUSTOM_DIR/plugins/zsh-syntax-highlighting"

    mkdir -p "$CONFIG_DIR"
    OMZ_SETTINGS_BEFORE="$(cat "$CONFIG_DIR/omz.zsh" 2>/dev/null || true)"
    install_repo_file zsh/omz.zsh "$CONFIG_DIR/omz.zsh"
    if [ "$OMZ_SETTINGS_BEFORE" != "$(cat "$CONFIG_DIR/omz.zsh")" ]; then
        # Completion settings changed: drop zsh's cached completion list.
        rm -f "$HOME"/.zcompdump*
    fi

    # Load our settings just before Oh My Zsh starts, so they take effect.
    # shellcheck disable=SC2016  # written literally into .zshrc
    OMZ_INCLUDE='[ -f "$HOME/.config/macos-bootstrap/omz.zsh" ] && source "$HOME/.config/macos-bootstrap/omz.zsh"'
    ZSHRC="$HOME/.zshrc"
    # shellcheck disable=SC2016  # matches the literal text: source $ZSH/oh-my-zsh.sh
    OMZ_SOURCE_RE='^[[:space:]]*source[[:space:]]+"?\$ZSH/oh-my-zsh\.sh"?'
    if grep -qxF "$OMZ_INCLUDE" "$ZSHRC" 2>/dev/null; then
        echo "✅ ~/.zshrc loads the macos-bootstrap zsh settings"
    elif grep -qE "$OMZ_SOURCE_RE" "$ZSHRC" 2>/dev/null; then
        INC="$OMZ_INCLUDE" RE="$OMZ_SOURCE_RE" awk '
            !done && $0 ~ ENVIRON["RE"] { print ENVIRON["INC"]; done = 1 }
            { print }
        ' "$ZSHRC" > "$WORK_DIR/zshrc.new" && cat "$WORK_DIR/zshrc.new" > "$ZSHRC"
        echo "   Added the macos-bootstrap zsh settings to ~/.zshrc"
    else
        echo "⚠️  ~/.zshrc does not load Oh My Zsh; skipping theme and plugin settings"
    fi

    # Oh My Zsh's template sets ZSH_THEME="robbyrussell" and plugins=(git).
    # The settings file overrides both, so mark those default lines to avoid
    # confusion. Lines you changed yourself are left alone.
    if grep -qxE 'ZSH_THEME="robbyrussell"|plugins=\(git\)' "$ZSHRC" 2>/dev/null; then
        sed -e 's|^ZSH_THEME="robbyrussell"$|# ZSH_THEME is set in ~/.config/macos-bootstrap/omz.zsh|' \
            -e 's|^plugins=(git)$|# plugins are set in ~/.config/macos-bootstrap/omz.zsh|' \
            "$ZSHRC" > "$WORK_DIR/zshrc.defaults" && cat "$WORK_DIR/zshrc.defaults" > "$ZSHRC"
        echo "   Pointed ~/.zshrc's default theme and plugin lines to the settings file"
    fi

    # Terminal language. iTerm2 and Terminal take it from the Mac's region,
    # and Homebrew's git (unlike Apple's) follows it, so pin it explicitly.
    echo ""
    echo "📦 Setting the terminal language..."
    LOCALE_FILE="$CONFIG_DIR/locale.zsh"
    SAVED_LOCALE="$(sed -n 's/^export LANG="\(.*\)"$/\1/p' "$LOCALE_FILE" 2>/dev/null || true)"
    CURRENT_LOCALE="${SAVED_LOCALE:-$DEFAULT_LOCALE}"
    NEW_LOCALE=""
    if [ -n "$LOCALE_CHOICE" ]; then
        NEW_LOCALE="$(normalize_locale "$LOCALE_CHOICE")"
        if [ -z "$NEW_LOCALE" ] || ! locale_available "$NEW_LOCALE"; then
            echo "⚠️  Unknown locale '$LOCALE_CHOICE'; keeping $CURRENT_LOCALE"
            NEW_LOCALE=""
        fi
    elif is_interactive; then
        echo "   Examples: en_US (English), es_MX (Spanish, Mexico), pt_BR, fr_FR"
        while [ -z "$NEW_LOCALE" ]; do
            read -r -p "   Terminal language [${CURRENT_LOCALE%.UTF-8}]: " answer || answer=""
            if [ -z "$answer" ]; then
                NEW_LOCALE="$CURRENT_LOCALE"
            else
                NEW_LOCALE="$(normalize_locale "$answer")"
                if [ -z "$NEW_LOCALE" ] || ! locale_available "$NEW_LOCALE"; then
                    echo "   '$answer' isn't a locale this Mac knows. Run 'locale -a' to list them."
                    NEW_LOCALE=""
                fi
            fi
        done
    fi
    NEW_LOCALE="${NEW_LOCALE:-$CURRENT_LOCALE}"
    if [ "$NEW_LOCALE" = "$SAVED_LOCALE" ]; then
        echo "✅ Terminal language is $NEW_LOCALE"
    else
        printf '# Written by macos-bootstrap. Re-run the setup (or edit this) to change it.\nexport LANG="%s"\n' \
            "$NEW_LOCALE" > "$LOCALE_FILE"
        echo "   Set the terminal language to $NEW_LOCALE"
    fi
    # shellcheck disable=SC2016  # written literally into .zshrc
    ensure_line '[ -f "$HOME/.config/macos-bootstrap/locale.zsh" ] && source "$HOME/.config/macos-bootstrap/locale.zsh"' "$ZSHRC"

    # iTerm2: a profile that uses the Powerline font, set as the default.
    ITERM_PROFILES="$HOME/Library/Application Support/iTerm2/DynamicProfiles"
    mkdir -p "$ITERM_PROFILES"
    install_repo_file iterm2/macos-bootstrap.json "$ITERM_PROFILES/macos-bootstrap.json"
    if command -v defaults &> /dev/null; then
        if [ "$(defaults read com.googlecode.iterm2 "Default Bookmark Guid" 2>/dev/null)" = "macos-bootstrap-default" ]; then
            echo "✅ iTerm2 uses the macos-bootstrap profile"
        else
            defaults write com.googlecode.iterm2 "Default Bookmark Guid" -string "macos-bootstrap-default"
            echo "   Set iTerm2's default profile to macos-bootstrap (MesloLGS NF font)"
        fi
    fi

    # Touch ID for sudo, so admin commands in the terminal take a fingerprint
    # instead of a password. macOS 14+ reads /etc/pam.d/sudo_local, which
    # system updates leave alone. iTerm2 must not run sessions through its
    # background daemon, or Touch ID can't show its prompt.
    echo ""
    echo "📦 Checking Touch ID for sudo..."
    PAM_DIR="${MACOS_BOOTSTRAP_PAM_DIR:-/etc/pam.d}"
    SUDO_LOCAL="$PAM_DIR/sudo_local"
    TOUCH_ID_DECLINED="$CONFIG_DIR/touch-id-declined"
    TOUCH_ID_LINE="auth       sufficient     pam_tid.so"
    TOUCH_ID_ON=false
    if grep -qE '^[[:space:]]*auth[[:space:]]+sufficient[[:space:]]+pam_tid\.so' "$SUDO_LOCAL" 2>/dev/null; then
        echo "✅ sudo accepts Touch ID"
        TOUCH_ID_ON=true
    elif [ ! -f "$SUDO_LOCAL" ] && [ ! -f "$PAM_DIR/sudo_local.template" ]; then
        echo "ℹ️  Touch ID for sudo needs macOS 14 (Sonoma) or later; skipping"
    else
        if [ -z "$TOUCH_ID_CHOICE" ]; then
            if [ -f "$TOUCH_ID_DECLINED" ]; then
                echo "ℹ️  Touch ID for sudo is off (you chose that earlier; re-run with --touch-id to turn it on)"
                TOUCH_ID_CHOICE=no
            elif is_interactive; then
                read -r -p "   Use Touch ID for sudo in iTerm2 and other terminals? [y/N]: " answer || answer=""
                case "$answer" in
                    [Yy]*) TOUCH_ID_CHOICE=yes ;;
                    *) TOUCH_ID_CHOICE=no; mkdir -p "$CONFIG_DIR"; touch "$TOUCH_ID_DECLINED"
                       echo "   Skipped. Re-run with --touch-id to turn it on later." ;;
                esac
            else
                echo "ℹ️  Re-run with --touch-id to use Touch ID for sudo"
                TOUCH_ID_CHOICE=no
            fi
        fi
        if [ "$TOUCH_ID_CHOICE" = yes ]; then
            if is_interactive || sudo -n true 2>/dev/null; then
                { cat "$SUDO_LOCAL" 2>/dev/null || printf '# sudo_local: local config file which survives system update and is included for sudo\n'
                  echo "$TOUCH_ID_LINE"; } > "$WORK_DIR/sudo_local"
                if sudo install -m 444 "$WORK_DIR/sudo_local" "$SUDO_LOCAL"; then
                    rm -f "$TOUCH_ID_DECLINED"
                    echo "   sudo now accepts Touch ID (it falls back to your password)"
                    TOUCH_ID_ON=true
                else
                    echo "⚠️  Could not write $SUDO_LOCAL, continuing..."
                fi
            else
                echo "⚠️  Turning on Touch ID for sudo needs your password; run the setup in a terminal"
            fi
        fi
    fi
    if [ "$TOUCH_ID_ON" = true ] && command -v defaults &> /dev/null; then
        if [ "$(defaults read com.googlecode.iterm2 BootstrapDaemon 2>/dev/null)" = "0" ]; then
            echo "✅ iTerm2 is set up for Touch ID"
        else
            defaults write com.googlecode.iterm2 BootstrapDaemon -bool false
            echo "   Turned off iTerm2's \"Allow sessions to survive logging out and back in\" so Touch ID works"
            echo "   Quit and reopen iTerm2 for this to take effect"
        fi
    fi

fi  # End INSTALL_SOFTWARE

# -----------------------------------------------------------------------------
# Shell commands
# -----------------------------------------------------------------------------
if [ "$INSTALL_ALIASES" = true ]; then
    echo ""
    echo "📦 Installing shell commands..."

    DEV_SERVICES_DEST="$HOME/.dev-services.sh"
    install_repo_file dev-services.sh "$DEV_SERVICES_DEST"

    # macOS uses zsh by default; also wire up bash if the user has a .bashrc.
    if [ -f "$DEV_SERVICES_DEST" ]; then
        # shellcheck disable=SC2016  # written literally into the rc file
        SOURCE_LINE='[ -f "$HOME/.dev-services.sh" ] && source "$HOME/.dev-services.sh"'
        SHELL_CONFIGS=("$HOME/.zshrc")
        if [ -f "$HOME/.bashrc" ]; then
            SHELL_CONFIGS+=("$HOME/.bashrc")
        fi
        for rc in "${SHELL_CONFIGS[@]}"; do
            if grep -q 'source.*\.dev-services\.sh' "$rc" 2>/dev/null; then
                echo "✅ $rc already sources dev-services.sh"
            else
                ensure_line "$SOURCE_LINE" "$rc"
            fi
        done
    fi

    echo "✅ Shell commands installed (run 'services_help' for commands)"
fi

# -----------------------------------------------------------------------------
# Summary
# -----------------------------------------------------------------------------
echo ""
echo "=============================================="
echo "✨ Setup complete!"
echo "=============================================="
echo ""

if [ "$INSTALL_SOFTWARE" = true ]; then
    echo "Managed software (see brew/Brewfile*):"
    echo "  • Xcode Command Line Tools, Homebrew"
    echo "  • zsh as the default shell, Oh My Zsh with the agnoster theme,"
    echo "    zsh-autocomplete and zsh-syntax-highlighting"
    echo "  • CLI tools: git, gh, node, codex, supabase"
    echo "  • Apps: iTerm2, Brave, Docker Desktop, Sublime Text, Slack, PyCharm, WebStorm, Obsidian, Google Drive, Claude, ChatGPT"
    echo "  • npm globals: ${NPM_GLOBALS[*]}"
    echo "  • Terminal language: ${NEW_LOCALE:-$DEFAULT_LOCALE} (change it by re-running, or with --locale=)"
    if [ "${TOUCH_ID_ON:-false}" = true ]; then
        echo "  • Touch ID for sudo: on"
    else
        echo "  • Touch ID for sudo: off (turn it on with --touch-id)"
    fi
    echo ""
fi

echo "Manual download (no Homebrew package):"
echo "  • Muse (Meta AI agent): https://ai.meta.com/muse/download/"
echo ""
echo "Next steps:"
echo "  1. Restart your terminal to load new commands"
echo "  2. Run 'claude' to start using Claude Code"
echo "  3. Open iTerm2 to get the agnoster prompt with the MesloLGS NF font"
echo "  4. To upgrade everything later, re-run with --upgrade"
echo ""
