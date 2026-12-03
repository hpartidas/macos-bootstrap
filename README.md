# macos-bootstrap

One command to set up a new Mac for development, and the same command to keep it up to date.

`bootstrap.sh` downloads this repo and runs `macos-setup.sh`, which installs Homebrew, the command-line tools and apps listed below, Claude Code, zsh with Oh My Zsh, and a few shell shortcuts. It is safe to run again at any time: it only adds what is missing, and with `--upgrade` it also updates everything it installed.

## What it installs

**System and shell**
- Xcode Command Line Tools
- [Homebrew](https://brew.sh)
- zsh as the default shell, with [Oh My Zsh](https://ohmyz.sh)
- Oh My Zsh's agnoster theme, with the MesloLGS NF Powerline font set as the iTerm2 font
- Oh My Zsh plugins: git, [zsh-autocomplete](https://github.com/marlonrichert/zsh-autocomplete) and [zsh-syntax-highlighting](https://github.com/zsh-users/zsh-syntax-highlighting), plus the tab completions that Homebrew packages ship
- Terminal language (`LANG`): the setup asks, defaulting to English (`en_US`)

**Command-line tools**
- git
- [GitHub CLI](https://cli.github.com) (`gh`), plus a prompt to sign in
- Node.js (with npm)
- [Claude Code](https://claude.com/claude-code)
- [Supabase CLI](https://supabase.com/docs/guides/local-development/cli/getting-started) (`supabase`)
- [Vercel CLI](https://vercel.com/docs/cli) (`vercel`)
- [OpenAI Codex CLI](https://github.com/openai/codex) (`codex`; `codex app` opens the Codex desktop app)

**Apps**
- [iTerm2](https://iterm2.com)
- [Brave Browser](https://brave.com)
- [Docker Desktop](https://www.docker.com/products/docker-desktop/)
- [Sublime Text](https://www.sublimetext.com)
- [Slack](https://slack.com)
- [PyCharm](https://www.jetbrains.com/pycharm/)
- [WebStorm](https://www.jetbrains.com/webstorm/)
- [Obsidian](https://obsidian.md)
- [Google Drive](https://www.google.com/drive/download/)
- [Claude Desktop](https://claude.ai/download)
- [ChatGPT](https://chatgpt.com/download)

**Manual download** (no Homebrew package yet; the script reminds you at the end)
- [Muse](https://ai.meta.com/muse/download/), Meta's AI agent

**Shell shortcuts** (`~/.dev-services.sh`)
- `docker_start`, `docker_stop`, `docker_status`, `dev_upgrade`, `services_help`

Homebrew packages and apps are listed in [`brew/Brewfile`](brew/Brewfile); Claude Code and the Vercel CLI are global npm packages listed in `NPM_GLOBALS` at the top of [`macos-setup.sh`](macos-setup.sh). Edit either to change what gets installed.

## zsh setup

The theme and plugins live in [`zsh/omz.zsh`](zsh/omz.zsh), which the setup copies to `~/.config/macos-bootstrap/omz.zsh` and loads from `~/.zshrc` just before Oh My Zsh starts. Re-running the setup updates that file, so put personal changes in `~/.zshrc` after that line instead (for example, set `ZSH_THEME` again). iTerm2 gets a `macos-bootstrap` profile using the MesloLGS NF font, made the default profile.

### Terminal language

The setup asks which language terminal programs should use and defaults to English (`en_US`). Without this, the terminal follows your Mac's region, so on a Mac set to Mexico Homebrew's git prints Spanish. Your choice is saved in `~/.config/macos-bootstrap/locale.zsh` and loaded from `~/.zshrc`. Later runs show it as the default, so pressing Enter keeps it. To set it without the question, pass `--locale=es_MX` (or set `MACOS_BOOTSTRAP_LOCALE`). Run `locale -a` to list the locales your Mac supports.

## Quick start

```bash
curl -fsSL https://raw.githubusercontent.com/hpartidas/macos-bootstrap/main/bootstrap.sh | bash
```

This downloads the repo to a temporary folder and runs `macos-setup.sh`. On a brand-new Mac it first asks you to install the Xcode Command Line Tools; run the command again once that finishes.

## Re-running and upgrading

The setup is idempotent: run it as often as you like. Anything already installed is left alone, and only missing pieces are added. Every run fetches the latest version of this repo, so re-running is also how you pick up newly added tools.

To also upgrade everything the script manages (Homebrew, the packages and apps in the Brewfile, global npm packages, Oh My Zsh and its plugins):

```bash
curl -fsSL https://raw.githubusercontent.com/hpartidas/macos-bootstrap/main/bootstrap.sh | bash -s -- --upgrade
```

After the first run, the shortcut `dev_upgrade` does the same thing.

Apps that update themselves (browsers, JetBrains IDEs, Docker Desktop and similar) keep doing so; Homebrew leaves them to their own updater.

## Options

| Flag | Short | Description |
|------|-------|-------------|
| (none) | | Full install |
| `--upgrade` | `-u` | Also upgrade everything already installed |
| `--software` | `-s` | Only install or upgrade software |
| `--aliases` | `-a` | Only install or update shell commands |
| `--all` | | Same as no flags |
| `--locale=LOCALE` | | Set the terminal language without asking, e.g. `es_MX` (default `en_US`) |
| `--help` | `-h` | Show usage |

Flags combine, for example `--software --upgrade`.

## Using a fork

To install from your own fork, point the bootstrap at it:

```bash
curl -fsSL https://raw.githubusercontent.com/<you>/macos-bootstrap/main/bootstrap.sh | MACOS_BOOTSTRAP_REPO=<you>/macos-bootstrap bash
```

## Shell commands

```bash
docker_start     # Start Docker Desktop
docker_stop      # Quit Docker Desktop
docker_status    # Check whether Docker is running
dev_upgrade      # Re-run the bootstrap with --upgrade
services_help    # List these commands
```

## Local databases with Docker

`sample-docker-compose.yml` starts PostgreSQL 16 and Redis 7 in containers. Copy it into a project as `docker-compose.yml` and run `docker compose up -d`.

## Troubleshooting

- **My old `~/.zshrc` disappeared.** Installing Oh My Zsh replaces it with its own template and keeps yours as `~/.zshrc.pre-oh-my-zsh`. Copy anything you need back in.
- **"Homebrew is not writable" / "Permission denied" on a lock file.** Another account on the Mac owns Homebrew (or brew was once run with `sudo`). The script stops and prints the `sudo chown` command that hands it to you.
- **"Insecure completion-dependent directories" warning.** Docker Desktop links its completion files from inside Docker.app, which macOS won't let you re-permission. The zsh settings set `ZSH_DISABLE_COMPFIX=true` so Oh My Zsh skips that check; open a new terminal after re-running the setup.
- **The prompt shows boxes or question marks.** Your terminal isn't using the Powerline font. In iTerm2, pick the `macos-bootstrap` profile; elsewhere, set the font to MesloLGS NF.
- **An app was already installed without Homebrew.** Homebrew adopts it, so later `--upgrade` runs manage it. If another account installed it, the script first makes you the owner (`sudo chown`). If adoption fails (usually an older version of the app), update the app or delete it from Applications, then re-run.
- **`brew` not found in a new terminal.** Open a new terminal window; the script adds Homebrew to `~/.zprofile` on Apple Silicon Macs.
- **Terminal output is in another language.** Re-run the setup and answer `en_US` at the terminal language question, or edit `~/.config/macos-bootstrap/locale.zsh`, then open a new terminal.
- **Port already in use.** `lsof -i :5432` (or `:6379`) shows what is using it.

## License

[MIT](LICENSE)
