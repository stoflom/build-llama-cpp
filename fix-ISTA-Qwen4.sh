#!/usr/bin/env bash
set -euo pipefail

MODEL="ISTA-DASLab/Qwen4-35B-A3B-GSQ-RCO-GGUF"
CACHE_DIR="$HOME/.cache/huggingface/hub/models--${MODEL//\//--}"

# This downloads the Q8_0 (8-bit) n-gram table from ngram/. The higher-precision
# BF16 table (checkpoint precision, recommended upstream) is also available in
# ngram/ as Qwen4-35B-A3B-ngram-BF16.gguf - to use it, change the --include
# pattern and symlink target below accordingly.
hf download "$MODEL" --include "*IQ3_XXS*" --include "ngram/Qwen4-35B-A3B-ngram-Q8_0.gguf"

snap="$(ls -1 "$CACHE_DIR/snapshots" | head -n1)"
if [ -z "$snap" ]; then
  echo "No snapshot found in $CACHE_DIR/snapshots" >&2
  exit 1
fi

target="$CACHE_DIR/snapshots/$snap/Qwen4-35B-A3B-GSQ-RCO-IQ3_XXS-00002-of-00002.gguf"
ln -sfn ngram/Qwen4-35B-A3B-ngram-Q8_0.gguf "$target"

echo "Linked: $target -> ngram/Qwen4-35B-A3B-ngram-Q8_0.gguf"
