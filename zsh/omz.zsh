# Managed by macos-bootstrap: re-running the setup overwrites this file.
# ~/.zshrc loads it just before Oh My Zsh. To customize, set ZSH_THEME or
# plugins again in ~/.zshrc after the line that sources this file.

# Theme: agnoster (ships with Oh My Zsh; needs a Powerline font, which the
# setup installs and sets in iTerm2). DEFAULT_USER hides user@host locally.
ZSH_THEME="agnoster"
DEFAULT_USER="$USER"

# Docker Desktop links its completions into Homebrew's folder from inside
# Docker.app, whose files macOS won't let you re-permission, so Oh My Zsh
# warns about "insecure completion-dependent directories" on every new
# terminal. Skip that check (fine on a Mac only you administer).
ZSH_DISABLE_COMPFIX=true

# Completions shipped by Homebrew packages. Must be on FPATH before
# zsh-autocomplete loads.
if [ -d "${HOMEBREW_PREFIX:-/opt/homebrew}/share/zsh/site-functions" ]; then
    FPATH="${HOMEBREW_PREFIX:-/opt/homebrew}/share/zsh/site-functions:${FPATH}"
fi

# zsh-autocomplete has to load before anything runs compinit. Oh My Zsh runs
# compinit before it sources its plugins, so this one is sourced here
# instead of being listed in plugins below.
_mb_autocomplete="${ZSH_CUSTOM:-${ZSH:-$HOME/.oh-my-zsh}/custom}/plugins/zsh-autocomplete/zsh-autocomplete.plugin.zsh"
if [ -f "$_mb_autocomplete" ]; then
    source "$_mb_autocomplete"
fi
unset _mb_autocomplete

# Plugins. zsh-syntax-highlighting must stay last.
plugins=(
    git
    zsh-syntax-highlighting
)
