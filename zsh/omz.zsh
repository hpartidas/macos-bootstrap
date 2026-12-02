# Managed by macos-bootstrap: re-running the setup overwrites this file.
# ~/.zshrc loads it just before Oh My Zsh. To customize, set ZSH_THEME or
# plugins again in ~/.zshrc after the line that sources this file.

# Theme: agnoster (ships with Oh My Zsh; needs a Powerline font, which the
# setup installs and sets in iTerm2). DEFAULT_USER hides user@host locally.
ZSH_THEME="agnoster"
DEFAULT_USER="$USER"

# Completions and helpers for the tools the setup installs.
# zsh-syntax-highlighting must stay last.
plugins=(
    git
    gh
    brew
    docker
    docker-compose
    node
    npm
    zsh-autosuggestions
    zsh-syntax-highlighting
)

# Completions shipped by Homebrew packages; Oh My Zsh runs compinit afterwards.
if [ -d "${HOMEBREW_PREFIX:-/opt/homebrew}/share/zsh/site-functions" ]; then
    FPATH="${HOMEBREW_PREFIX:-/opt/homebrew}/share/zsh/site-functions:${FPATH}"
fi
