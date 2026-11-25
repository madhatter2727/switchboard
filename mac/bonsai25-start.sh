#!/bin/bash
# Ternary Bonsai 2.5 27B (PrismML PQ2_0 GGUF) for Switchboard. Port 8126.
# Uses the Prism llama-server that came with the model (b12178). 4B/9B keep their older binary.
set -euo pipefail
DIR="$HOME/Models/switchboard-bonsai25"
BIN="$HOME/Models/prism-ml/llama-prism-b12178-macos-arm64"
MODEL="$HOME/Models/prism-ml/Ternary-Bonsai-2.5-27B-gguf/Ternary-Bonsai-2.5-27B-PQ2_0.gguf"
MMPROJ="$HOME/Models/prism-ml/Ternary-Bonsai-2.5-27B-gguf/Ternary-Bonsai-2.5-27B-mmproj-Q8_0.gguf"
PORT=8126
mkdir -p "$DIR"
VIS=()
[ -f "$MMPROJ" ] && VIS=(--mmproj "$MMPROJ")
# 16384 context: this is a ~7.3 GB model on a 16 GB Air (same window as the older Bonsai 2 27B).
DYLD_LIBRARY_PATH="$BIN" nohup /usr/bin/perl -e 'use POSIX;setsid();exec @ARGV' \
  "$BIN/llama-server" -m "$MODEL" -a bonsai-2.5-27b -ngl 99 -fa on -c 16384 -np 1 -ctk q8_0 -ctv q8_0 \
  --host 127.0.0.1 --port "$PORT" "${VIS[@]}" > "$DIR/server.log" 2>&1 &
echo $! > "$DIR/server.pid"
