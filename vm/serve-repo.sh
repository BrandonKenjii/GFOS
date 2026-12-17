#!/usr/bin/env bash
set -euo pipefail

# Optional HTTP fallback to share this repository with a VM that doesn't use 9p.
# Inside QEMU user-mode networking, the host is reachable at http://10.0.2.2:8000/.

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
REPO_ROOT="$(cd "$SCRIPT_DIR/.." && pwd)"
PORT="${1:-8000}"

echo "Serving ${REPO_ROOT} on http://127.0.0.1:${PORT} (QEMU guest: http://10.0.2.2:${PORT})"
echo "Press Ctrl+C to stop."
exec python3 -m http.server "$PORT" --bind 127.0.0.1 --directory "$REPO_ROOT"
