#!/usr/bin/env bash
# Build environment for Project Boot Camp (iMac21,2 / J457).
# Usage:  source scripts/env.sh
# Pins the exact toolchain the upstream checkpoint was validated with, without
# changing the user's shell profile or global Docker configuration.

_bc_root="$(cd "$(dirname "${BASH_SOURCE[0]:-$0}")/.." && pwd)"

# Homebrew clang exactly 22.1.8 (upstream VALIDATED_DARWIN_CLANG).
export PATH="$(brew --prefix llvm@22)/bin:$(brew --prefix rustup)/bin:$(brew --prefix python@3.12)/libexec/bin:$PATH"

# Docker via colima, using a project-local config so a stale Docker Desktop
# credsStore in ~/.docker/config.json is not consulted.
export DOCKER_CONFIG="$_bc_root/.docker-config"
export DOCKER_HOST="unix://$HOME/.colima/default/docker.sock"
mkdir -p "$DOCKER_CONFIG"
[ -f "$DOCKER_CONFIG/config.json" ] || echo '{}' > "$DOCKER_CONFIG/config.json"

_bc_clang="$(clang --version | head -1)"
if [ "$_bc_clang" != "Homebrew clang version 22.1.8" ]; then
    echo "WARNING: expected 'Homebrew clang version 22.1.8', got '$_bc_clang'" >&2
fi
echo "clang:  $_bc_clang"
echo "rustc:  $(rustc --version 2>/dev/null || echo missing)"
echo "python: $(python3 --version 2>&1)"
echo "docker: $(docker info --format '{{.OperatingSystem}} {{.Architecture}}' 2>/dev/null || echo 'not reachable (run: colima start)')"
unset _bc_root _bc_clang
