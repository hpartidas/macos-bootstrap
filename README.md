# macos-bootstrap

One command to set up a new Mac for development, and the same command to keep it up to date.

## Quick start

```bash
curl -fsSL https://raw.githubusercontent.com/hpartidas/macos-bootstrap/main/bootstrap.sh | bash
```

This downloads the repo to a temporary folder and runs `macos-setup.sh`. On a brand-new Mac it first asks you to install the Xcode Command Line Tools; run the command again once that finishes.

## Re-running and upgrading

The setup is idempotent: run it as often as you like. Anything already installed is left alone, and only missing pieces are added. Every run fetches the latest version of this repo, so re-running is also how you pick up newly added tools.

To also upgrade everything the script manages (Homebrew, the packages and apps in the Brewfile, global npm packages and Oh My Zsh):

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
| `--help` | `-h` | Show usage |

Flags combine, for example `--software --upgrade`.

## What gets installed

| Category | What | Where it's defined |
|----------|------|--------------------|
| System | Xcode Command Line Tools, Homebrew | `macos-setup.sh` |
| Shell | zsh as the default shell, [Oh My Zsh](https://ohmyz.sh) | `macos-setup.sh` |
| CLI tools | git, gh (GitHub CLI), node (with npm) | `brew/Brewfile` |
| Apps | iTerm2, Brave Browser, Docker Desktop, Sublime Text, Slack, PyCharm, WebStorm | `brew/Brewfile` |
| AI assistants | Claude Code | `NPM_GLOBALS` in `macos-setup.sh` |
| Shell commands | `~/.dev-services.sh`, sourced from `~/.zshrc` (and `~/.bashrc` if present) | `dev-services.sh` |

The script also offers to sign in to the GitHub CLI (`gh auth login`) when it isn't signed in yet.

To change what gets installed, edit `brew/Brewfile` (one line per package or app) or `NPM_GLOBALS`. If you use a fork, point the bootstrap at it:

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
- **An app fails to install because it already exists.** It was installed outside Homebrew. Either keep it (the script carries on) or delete it from Applications and re-run.
- **`brew` not found in a new terminal.** Open a new terminal window; the script adds Homebrew to `~/.zprofile` on Apple Silicon Macs.
- **Port already in use.** `lsof -i :5432` (or `:6379`) shows what is using it.

## License

[MIT](LICENSE)
