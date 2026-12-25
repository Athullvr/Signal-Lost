#!/usr/bin/env bash
set -euo pipefail

OUT="${1:-/tmp/signal-lost-lan-bundle.tar.gz}"
if grep -q "McpBridge" project.godot; then
  echo "ERROR: McpBridge present in project.godot; remove MCP autoload before packaging." >&2
  exit 1
fi

tar --exclude=".git" \
    --exclude=".godot" \
    --exclude=".mcp" \
    --exclude="benchmarks/results" \
    --exclude="__pycache__" \
    --exclude="*.pyc" \
    -czf "$OUT" .

echo "Created portable project archive: $OUT ($(du -h "$OUT" | cut -f1))"
echo "Extract on another Linux host with Godot 4.7.2.stable installed:"
echo "  mkdir -p ~/signal-lost && tar -xzf $(basename "$OUT") -C ~/signal-lost && godot --path ~/signal-lost"
