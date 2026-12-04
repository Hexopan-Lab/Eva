#!/bin/bash
# Downloads the pieces Eva ships inside its app bundle and caches them in .cache/.
#   - llama.cpp's model server (pinned release, checked against its SHA-256)
#   - Linux kernel for Eva's computer (Kata Containers arm64 build, same one apple/container uses)
#   - Inter and JetBrains Mono fonts used by the design
# Safe to re-run: anything already cached is skipped.
set -euo pipefail

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
CACHE="$ROOT/.cache"
mkdir -p "$CACHE/downloads" "$CACHE/runtime" "$CACHE/fonts" "$CACHE/models"

MODEL_FILE="gemma-4-E2B-it-Q4_0.gguf"
MODEL_BYTES="2841481184"
MODEL_SHA256="8e30dff3ac4c8434c49a7036fa15564bdbb6044e42bf04550bf1a096ad7e6a52"
MODEL_URL="https://huggingface.co/ggml-org/gemma-4-E2B-it-GGUF/resolve/2a8538c2e2d4687953a86c422c7c623cfd022880/${MODEL_FILE}"

LLAMA_BUILD="b12000"
LLAMA_SHA256="7f8faf4eef5db291477311cb38bb4b819bc3837a76b40f513a1f722777653f25"
KATA_VERSION="3.32.0"
KATA_URL="https://github.com/kata-containers/kata-containers/releases/download/${KATA_VERSION}/kata-static-${KATA_VERSION}-arm64.tar.zst"
KATA_KERNEL_DIR="opt/kata/share/kata-containers"

LLAMA_URL="https://github.com/ggml-org/llama.cpp/releases/download/${LLAMA_BUILD}/llama-${LLAMA_BUILD}-bin-macos-arm64.tar.gz"

say() { printf '\033[1m==>\033[0m %s\n' "$*"; }

fetch() { # url dest
  curl -fL --retry 3 --retry-delay 2 --progress-bar -o "$2.part" "$1"
  mv "$2.part" "$2"
}

# Local model server ---------------------------------------------------------
if [ "$(cat "$CACHE/llama/BUILD" 2>/dev/null)" != "$LLAMA_BUILD" ]; then
  TARBALL="$CACHE/downloads/llama-${LLAMA_BUILD}-macos-arm64.tar.gz"
  if [ ! -s "$TARBALL" ]; then
    say "Downloading llama.cpp ${LLAMA_BUILD}"
    fetch "$LLAMA_URL" "$TARBALL"
  fi
  echo "$LLAMA_SHA256  $TARBALL" | shasum -a 256 -c - >/dev/null || { echo "llama.cpp download does not match its checksum" >&2; rm -f "$TARBALL"; exit 1; }
  say "Unpacking the model server"
  rm -rf "$CACHE/downloads/llama-x" "$CACHE/llama" && mkdir -p "$CACHE/downloads/llama-x" "$CACHE/llama"
  tar -xzf "$TARBALL" -C "$CACHE/downloads/llama-x"
  SRC="$CACHE/downloads/llama-x/llama-${LLAMA_BUILD}"
  # The server and the libraries it loads from its own folder (@loader_path); symlinks kept.
  cp -a "$SRC/llama-server" "$SRC"/lib*.dylib "$SRC/LICENSE" "$CACHE/llama/"
  # The other tools' code (benchmarks, quantizer…) isn't needed.
  find "$CACHE/llama" -name 'libllama-*-impl.dylib' ! -name 'libllama-server-impl.dylib' -delete
  echo "$LLAMA_BUILD" > "$CACHE/llama/BUILD"
  rm -rf "$CACHE/downloads/llama-x"
fi

# Kernel ---------------------------------------------------------------------
if [ ! -s "$CACHE/runtime/vmlinux" ]; then
  TARBALL="$CACHE/downloads/kata-static-${KATA_VERSION}-arm64.tar.zst"
  if [ ! -s "$TARBALL" ]; then
    say "Downloading Linux kernel (Kata ${KATA_VERSION}, large one-time download)"
    fetch "$KATA_URL" "$TARBALL"
  fi
  say "Extracting kernel"
  rm -rf "$CACHE/downloads/kata-x" && mkdir -p "$CACHE/downloads/kata-x"
  zstd -dc "$TARBALL" | tar -x -C "$CACHE/downloads/kata-x" "./$KATA_KERNEL_DIR" 2>/dev/null \
    || zstd -dc "$TARBALL" | tar -x -C "$CACHE/downloads/kata-x" "$KATA_KERNEL_DIR"
  KDIR="$CACHE/downloads/kata-x/$KATA_KERNEL_DIR"
  # vmlinux.container is a symlink to the actual container kernel binary.
  TARGET="$(readlink "$KDIR/vmlinux.container" || true)"
  [ -n "$TARGET" ] || TARGET="vmlinux.container"
  cp "$KDIR/$TARGET" "$CACHE/runtime/vmlinux"
  echo "$TARGET" > "$CACHE/runtime/vmlinux.source"
  rm -rf "$CACHE/downloads/kata-x"
fi

# Fonts ----------------------------------------------------------------------
if [ ! -s "$CACHE/fonts/Inter.ttf" ]; then
  say "Downloading Inter"
  fetch "https://github.com/google/fonts/raw/main/ofl/inter/Inter%5Bopsz,wght%5D.ttf" "$CACHE/fonts/Inter.ttf"
fi
if [ ! -s "$CACHE/fonts/JetBrainsMono.ttf" ]; then
  say "Downloading JetBrains Mono"
  fetch "https://github.com/google/fonts/raw/main/ofl/jetbrainsmono/JetBrainsMono%5Bwght%5D.ttf" "$CACHE/fonts/JetBrainsMono.ttf"
fi

# Built-in model -------------------------------------------------------------
CACHED_MODEL="$CACHE/models/$MODEL_FILE"
LOCAL_DOWNLOADED="$HOME/Library/Application Support/Eva/models/$MODEL_FILE"
if [ "$(stat -f%z "$CACHED_MODEL" 2>/dev/null || echo 0)" != "$MODEL_BYTES" ]; then
  if [ "$(stat -f%z "$LOCAL_DOWNLOADED" 2>/dev/null || echo 0)" = "$MODEL_BYTES" ]; then
    say "Copying already-downloaded built-in model into .cache/models"
    cp -c "$LOCAL_DOWNLOADED" "$CACHED_MODEL" 2>/dev/null || cp "$LOCAL_DOWNLOADED" "$CACHED_MODEL"
  else
    say "Downloading built-in model"
    fetch "$MODEL_URL" "$CACHED_MODEL"
    echo "$MODEL_SHA256  $CACHED_MODEL" | shasum -a 256 -c - >/dev/null || { echo "model download does not match its checksum" >&2; rm -f "$CACHED_MODEL"; exit 1; }
  fi
fi

say "Assets ready:"
ls -lh "$CACHE/llama/llama-server" "$CACHE/runtime/vmlinux" "$CACHE/fonts" "$CACHED_MODEL"
