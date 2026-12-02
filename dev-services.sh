#!/bin/bash
#
# Development Services Control Script
# Source this file in your .zshrc or .bashrc:
#   source ~/.dev-services.sh
#

# Docker controls
docker_start() {
    echo "Starting Docker Desktop..."
    open -a Docker
}

docker_stop() {
    echo "Stopping Docker Desktop..."
    osascript -e 'quit app "Docker"'
}

docker_status() {
    docker info &> /dev/null && echo "Docker is running" || echo "Docker is not running"
}

# Re-run the bootstrap to pick up new tools and upgrade everything it manages
dev_upgrade() {
    curl -fsSL "https://raw.githubusercontent.com/${MACOS_BOOTSTRAP_REPO:-hpartidas/macos-bootstrap}/${MACOS_BOOTSTRAP_REF:-main}/bootstrap.sh" | bash -s -- --upgrade "$@"
}

# Help
services_help() {
    echo "Development Commands:"
    echo ""
    echo "  Maintenance:"
    echo "    dev_upgrade  - Re-run the bootstrap and upgrade everything"
    echo ""
    echo "  Docker:"
    echo "    docker_start  - Start Docker Desktop"
    echo "    docker_stop   - Stop Docker Desktop"
    echo "    docker_status - Check whether Docker is running"
    echo ""
    echo "    services_help - Show this help"
}
