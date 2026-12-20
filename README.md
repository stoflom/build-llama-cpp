# Llama.cpp on Fedora with AMD Hardware

My Configuration:

- Fedora 45 (latest workstation edition)
- AMD Ryzen 9 PRO 8945HS (Radeon 780M iGPU, gfx1103)
- 64GB RAM, VRAM configured to AUTO in BIOS
- 44GB GTT memory limit for the iGPU via kernel boot parameters (see below)
- AMD ROCm etc. see the llama.cpp documentation for the current HIP/ROCm build requirements.

By default the script builds GPU support on Vulkan rather than ROCm/HIP. On my setup, performance is similar but Vulkan seems more stable.

## BIOS

I find that setting `PERFORMANCE` mode in bios, and GPU VRAM to `auto` causes the GPU to run better as well
as cooler!

## GTT Memory (iGPU shared memory)

Since the Radeon 780M is an iGPU, model memory comes from shared system RAM managed by the TTM GPU memory manager. On Fedora 45 the kernel uses the standard `ttm` module (not `amdttm`), and I limit the GPU-visible pool to **44GB** via kernel boot parameters:

```
ttm.pages_limit=11534336 ttm.page_pool_size=11534336
```

(11534336 pages × 4KB = 44 GiB; the limit is only a ceiling, not a preallocation.)

Apply and verify (see `set_pages_limit.sh` for alternatives such as 34GB/40GB):

```bash
sudo grubby --update-kernel=ALL --args="ttm.pages_limit=11534336 ttm.page_pool_size=11534336"
# or:
source set_pages_limit.sh
# reboot, then check:
cat /sys/module/ttm/parameters/pages_limit
```

## Overview

Local LLM inference using llama.cpp on AMD Radeon iGPU, text, code generation and visual modes e.g. OCR.

## Available Scripts

- `build_llamacpp.sh` - Build llama.cpp with Vulkan (default) or ROCm/HIP support
- `start_server.sh` - Start llama-server with model selection from `models.json`
- `ocr-ai.py` - Perform OCR on PDF, TIFF (`.tiff`/`.tif`), PNG and JPG/JPEG files with the bundled LightOnOCR model (`LightOnOCR-2-1B`, hard-coded model name; see the OCR section)
- `benchmark.sh` - Run `llama-bench` against the model/parameters hard-coded in the script (currently `Qwen3.6-35B-A3B-MTP-GGUF:UD-Q4_K_M` - not one of the configured profiles; edit the script to match your current setup)
- `set_pages_limit.sh` - Set the TTM/GTT memory ceiling for the iGPU via `grubby` kernel boot arguments (see the GTT Memory section)

## Configuration Files

- `models.json` - Named model profiles (HF model, context, options) used by `start_server.sh`
- `models.ini` - Per-model parameters for router mode (HF repo, drafter, context size, sampling); see [ROUTER_MODE.md](ROUTER_MODE.md)
- `fix-ISTA-Qwen4.sh` - Download helper for the ISTA Qwen4 IQ3_XXS model and its n-gram table
- `pi-models.json` - Ready-made Pi provider config for the router (copy to `~/.pi/agent/models.json`); see [Configuring Pi](#configuring-pi)

## Model Comparison

- **glimmer15** (Muse-Glimmer-1.5-30B, dense, UD-Q4_K_XL) - Coding model with thinking and DFlash2 speculative decoding; 262144 context
- **Inkling2m** (Inkling 2 Mini, MoE, UD-Q4_K_XL) - Fast general purpose MoE model with thinking and DSpark speculative decoding; the Q8_0 DSpark drafter is loaded from the same HF repo
- **qwen4** (Qwen4 35B-A3B, MoE, UD-Q4_K_XL) - Fast general purpose MoE model with thinking and MTP speculative decoding; runs with mmap/lazy loading and token embeddings offloaded to CPU (`-ot per_layer_token_embd=CPU`) to save GPU memory
- **qwen4-ista** (ISTA Qwen4 35B-A3B GSQ-RCO, IQ3_XXS) - Smaller ISTA-DASLab quant of Qwen4 for tighter VRAM; uses the same runtime options as `qwen4` and MTP speculative decoding, but needs a manual n-gram table setup (see [ISTA Qwen4 setup](#ista-qwen4-setup))
- **LightOn** (LightOnOCR 2 1B) - OCR specialist for scanned documents
- **routing** (default) - Router mode for Pi/agents, loads models on demand (see [ROUTER_MODE.md](ROUTER_MODE.md))

## Getting Started

### Requirements

- llama.cpp (auto-cloned by `build_llamacpp.sh` into `./llama.cpp`, or clone manually first)
- jq (for parsing `models.json`)
- Internet connection (for automatic model downloads from Hugging Face)
- cmake, git, make, and a C++ toolchain
- Python 3 with `pymupdf` and `requests` for `ocr-ai.py` (e.g. `pip install pymupdf requests`)
- Optional: the `hf` (huggingface-hub) CLI for inspecting and managing the local model cache

**Note:** Default backend is Vulkan. Use `./build_llamacpp.sh hip` for AMD ROCm/HIP support. For NVIDIA or pre-built binaries, see llama.cpp documentation.

#### Build Script Options

```
Usage: build_llamacpp.sh [OPTIONS] [BACKEND]

Build llama.cpp with GPU acceleration support.

Arguments:
  BACKEND     Build backend to use (default: vulkan)
               hip      - Build with ROCm/HIP support
               vulkan   - Build with Vulkan support

Options:
  -h, --help              Show this help message and exit
  -o, --output DIR        Set the build output directory
                          (default: ./llama.cpp/build)
  -k, --no-pull           Skip git fetch/pull and recompile the existing
                          source as-is (no update to latest master)

Examples:
  ./build_llamacpp.sh                  # Vulkan (default)
  ./build_llamacpp.sh hip              # ROCm/HIP
  ./build_llamacpp.sh -o build-vulkan  # Custom output dir
  ./build_llamacpp.sh --no-pull        # Rebuild without updating source
```
### Dependencies

#### HIP / ROCm (AMD GPU)

```bash
sudo dnf install rocm-hip rocm-opencl rocm-runtime rocm-smi rocminfo rocm-devel
```

- `rocwmma-devel` is **not** supported on `gfx1103` (Ryzen 8945HS).
- Ensure your user has access to the graphics hardware:
  ```bash
  sudo usermod -aG video,render $USER
  ```
  (Log out and back in for group changes to take effect.)
- Optional: set `HSA_OVERRIDE_GFX_VERSION=11.0.2` in your shell profile if the GPU is not recognized by ROCm (may not be needed on newer setups).

### Vulkan (any GPU)

```bash
sudo dnf install vulkan-headers vulkan-loader-devel vulkan-tools spirv-tools glslc glslang mesa-vulkan-drivers virglrenderer
```

- Supports AMD, Intel, and NVIDIA GPUs — no proprietary drivers required.
- On Fedora, `libglvnd` libraries are included by default, so no extra setup is needed.

The script clones llama.cpp into `./llama.cpp` if not present, then fetches and builds the latest master. Re-run to update and rebuild, or use `--no-pull` to recompile the existing source without updating it.

## Starting the Server

### Models Configuration

The `models.json` config file defines named profiles with their own parameters. Each profile has a unique identifier to be used with `-m`. The default profile is marked with `"default": true`. Current profiles:

- **routing** (default) - Router mode, no model loaded, Pi requests models on demand; its `options` must include `--models-preset <ini>` pointing at the INI preset (see [ROUTER_MODE.md](ROUTER_MODE.md))
- **glimmer15** - Muse-Glimmer-1.5-30B UD-Q4_K_XL (Coding, dense, thinking, DFlash2 speculative decoding)
- **Inkling2m** - Inkling 2 Mini UD-Q4_K_XL (General purpose, MoE, faster, thinking, DSpark speculative decoding)
- **qwen4** - Qwen4 35B-A3B UD-Q4_K_XL (General purpose, MoE, faster, thinking, MTP speculative decoding, embeddings on CPU)
- **qwen4-ista** - ISTA Qwen4 35B-A3B IQ3_XXS (Smaller Qwen4 quant for tighter VRAM; same options as qwen4, requires n-gram table setup)
- **LightOn** - LightOnOCR 2 1B (OCR specialist, text and image)

### Model Loading

Models are configured via the `model` field in `models.json` using HuggingFace format `org/repo:quant`. All model and drafter files are loaded through the Hugging Face cache: llama-server resolves the file from the cache and downloads or updates it as needed. Do not use hardcoded `-m` or `-md` file paths.

#### Local HF Cache
If the model is not in the local hf cache it will be downloaded or updated. The local cache is managed with the `hf` (huggingface-hub) tool from Huggingface, see (https://huggingface.co/docs/huggingface_hub/en/guides/cli) and `hf cache --help`. To list contents of cache

```
hf cache ls --format json | jq .
```

#### Speculative Decoding

Speculative decoding is configured per model profile, and the same settings are used in `models.json` and `models.ini`:

| Profile | Type | Drafter | Settings |
|---|---|---|---|
| Inkling2m | DSpark | `dspark-Inkling-2-Mini-Q8_0.gguf` from `unsloth/Inkling-2-Mini-GGUF:Q8_0` | `spec-type = draft-dspark`, `spec-draft-n-max = 3` |
| qwen4 | MTP | Heads built into the main GGUF | `spec-type = draft-mtp`, `spec-draft-n-max = 2` |
| qwen4-ista | MTP | Heads built into the main GGUF (same as qwen4) | `spec-type = draft-mtp`, `spec-draft-n-max = 2` |
| glimmer15 | DFlash2 | No separate drafter repo (`--hf-repo-draft` not used) | `spec-type = draft-dflash2`, `spec-draft-n-max = 7` |

In `models.json`, the Inkling2m drafter is selected with `--hf-repo-draft unsloth/Inkling-2-Mini-GGUF:Q8_0`. In `models.ini`, the equivalent is `hf-repo-draft = unsloth/Inkling-2-Mini-GGUF:Q8_0`. llama-server finds the matching drafter in the HF cache automatically, so no local `.gguf` path is needed.

`--spec-draft-n-max` is clamped to the drafter's trained block size. Inkling 2 Mini uses a block size of 8, so values up to 7 are accepted; the configs use 3.

### ISTA Qwen4 setup

`qwen4-ista` uses the `ISTA-DASLab/Qwen4-35B-A3B-GSQ-RCO-GGUF` IQ3_XXS quant. Unlike the unsloth Qwen4 profile, it also requires the n-gram lookup table file to be present in the local HF cache and linked into the expected location.

Use the helper script (it downloads the required files and creates the `00002-of-00002` symlink in the HF snapshot):

```bash
./fix-ISTA-Qwen4.sh
```

**Note:** The script downloads the Q8_0 (8-bit) n-gram table (`ngram/Qwen4-35B-A3B-ngram-Q8_0.gguf`, 21.76 GB). The higher-precision variant is **BF16**, not FP16: `ngram/Qwen4-35B-A3B-ngram-BF16.gguf` (40.96 GB), which the model card recommends and used for all reported results. To use it, change the `--include` pattern and symlink target in `fix-ISTA-Qwen4.sh` accordingly.

Then start the model as usual:

```bash
./start_server.sh -m qwen4-ista
```

### Launching the Server

To start the server use one of the models configured in models.json.

```bash
# Start server (default profile: routing/router mode; see ROUTER_MODE.md)
./start_server.sh

# Start server with a specific model (non-router mode)
./start_server.sh -m qwen4

#or list available model profiles
./start_server.sh --list

# Or select a model interactively
./start_server.sh --select
```

## Options

Usage: `start_server.sh [-m|--model PROFILE] [-c|--context SIZE] [-s|--select] [-l|--list] [-p|--print] [-n|--new] [-r|--routing] [--host HOST] [--port PORT] [extra_flags...]`

- `-m, --model <profile>` - Model profile key (e.g. glimmer15, Inkling2m, qwen4, qwen4-ista, LightOn)
- `-c, --context <num>` - Override context size from profile
- `-s, --select` - Interactive model selection menu
- `-l, --list` - Validate `models.json` and list available profiles
- `-p, --print` - Print command without executing
- `-n, --new` - Add a new model profile interactively (prompts for name, HF model ID, context, comment, options)
- `-r, --routing` - Start in router mode (no model loaded, Pi requests on demand). The profile's `options` must include `--models-preset <ini>`; per-model settings (including context size) then come from that INI file, so `-c` is ignored
- `--host <addr>` - Override host binding address (default: 0.0.0.0)
- `--port <port>` - Override listening port (default: 8080)
- `-h, --help` - Display this help message

Any extra flags are passed through to llama-server.

## Adding Models to models.json

Use the `--new` flag to add a profile interactively:

```bash
./start_server.sh --new
```

This will prompt for the profile name, HuggingFace model ID, context size, comment, options, and whether to set it as default.

Alternatively, edit `models.json` manually to add a new profile e.g.:

```json
{
  "models": {
    "your-model": {
      "default": false,
      "model": "org/repo:quant",
      "context": 32768,
      "comment": "General purpose, text and image",
      "options": ["-fa on"]
    }
  }
}
```

**Fields:**

- `your-model` - Unique identifier used with `-m` flag
- `default` - Set `true` for one model only (used when no flags provided)
- `model` - HuggingFace repo and quant tag in format `org/repo:quant` (the tag is matched against the file names in the repo, e.g. `UD-Q4_K_XL` matches `Qwen4-35B-A3B-UD-Q4_K_XL.gguf`); omit the tag to auto-pick a file from the repo
- `context` - Context window size in tokens
- `comment` - Short description of model capabilities (displayed in listings and menus)
- `options` - Additional llama-server flags

## Examples

## Router Mode (for Pi)

The models and their per-model parameters (including context size via `ctx-size`) are defined in the `models.ini` preset, referenced by the routing profile's `--models-preset` option in `models.json`. See [ROUTER_MODE.md](ROUTER_MODE.md) for the INI format.

```bash
# Start in routing mode (routing is the default profile)
./start_server.sh

# Or explicitly with the -r flag
./start_server.sh -r

# Or with a specific routing profile
./start_server.sh -r -m routing
```

In router mode, no model is loaded initially. Pi uses `/llama` to load and unload models on demand.

### Configuring Pi

Define the router as a custom provider in `~/.pi/agent/models.json`. Pi retrieves the available model IDs from the router's `/v1/models` endpoint:

```bash
curl http://localhost:8080/v1/models | jq .
```

For models defined in `models.ini`, the router ID is the **INI section name** (e.g. `glimmer15`, `Inkling2m`, `qwen4`, `qwen4-ista`, `LightOn`). Use the exact name returned by `/v1/models` in the `id` field of the Pi config. The example below is the repo's `pi-models.json` (copy it to `~/.pi/agent/models.json`):

```json
{
  "providers": {
    "llama.cpp": {
      "baseUrl": "http://127.0.0.1:8080/v1",
      "api": "openai-completions",
      "apiKey": "llama",
      "models": [
        {
          "id": "glimmer15",
          "contextWindow": 262144,
          "maxTokens": 16384,
          "reasoning": true,
          "thinkingLevelMap": {
            "off": "off",
            "minimal": null,
            "low": "low",
            "medium": "medium",
            "high": "high",
            "xhigh": "xhigh",
            "max": null
          }
        },
        {
          "id": "Inkling2m",
          "contextWindow": 163840,
          "maxTokens": 16384,
          "reasoning": true,
          "thinkingLevelMap": {
            "off": "minimal",
            "minimal": "minimal",
            "low": "low",
            "medium": "medium",
            "high": "high",
            "xhigh": "xhigh",
            "max": null
          }
        },
        {
          "id": "qwen4",
          "contextWindow": 196608,
          "maxTokens": 16384,
          "reasoning": true,
          "thinkingLevelMap": {
            "off": "off",
            "minimal": null,
            "low": "low",
            "medium": null,
            "high": "high",
            "xhigh": "xhigh",
            "max": null
          }
        },
        {
          "id": "qwen4-ista",
          "contextWindow": 196608,
          "maxTokens": 16384,
          "reasoning": true,
          "thinkingLevelMap": {
            "off": "off",
            "minimal": null,
            "low": "low",
            "medium": null,
            "high": "high",
            "xhigh": "xhigh",
            "max": null
          }
        }
      ]
    }
  }
}
```

- `apiKey` is a placeholder — llama-server runs locally without auth, but Pi requires one for the models to appear in `/model`.
- Keep `contextWindow` at or below the model's `ctx-size` in `models.ini` (per-model overrides included).
- `models.ini` sets `dedup-cache-models = 1`, which hides Hugging Face cache entries that duplicate a preset; this is why the preset section names are the IDs you see. If you disable deduplication, cached models also appear under their full `org/repo:quant` names.
- Optional per-model fields: `input: ["text", "image"]` for vision models, `thinkingLevelMap` for models with selectable thinking levels, `samplingParams` for server-specific sampling knobs.
- The file reloads each time you open `/model`, so no Pi restart is needed when editing.

Then, inside Pi:

1. `/login llama.cpp` — enter the router URL (default `http://127.0.0.1:8080`) and the placeholder API key.
2. `/llama` — load or unload models on demand (can also download straight from Hugging Face). Only loaded models are selectable.
3. `/model` — select a loaded model for the current session.

## Text or Coding

```bash
# No flags loads the default profile (routing/router mode; see above)
./start_server.sh

# Start with a specific model profile (non-router mode)
./start_server.sh -m glimmer15
./start_server.sh --model qwen4

# Add a new model profile interactively
./start_server.sh --new

# List available profiles (default marked)
./start_server.sh --list

# Interactive selection (Enter loads default)
./start_server.sh --select

# Combine with other options
./start_server.sh --model qwen4 --context 32768
./start_server.sh -m Inkling2m -c 16384

# Pass extra flags to llama-server
./start_server.sh -m glimmer15 --port 9090

# Start on a different host and port
./start_server.sh --host 127.0.0.1 --port 9090
```

## For OCR with LightOnOCR model

```bash
#using the LightOnOCR model (https://arxiv.org/pdf/2601.14251) configured in models.json
./start_server.sh -m LightOn

#then to convert scanned document in pdf format using a python script:
./ocr-ai.py input.pdf output.md

# optional: specify individual pages or page ranges (comma-separated), retries and backoff, page markers, or custom URL
./ocr-ai.py --pages "1,3,5-10" --dpi 200 --retries 3 --backoff 2 --page-marker input.pdf output.md

# if no --pages is specified, all pages are processed
./ocr-ai.py input.pdf output.md

# or see help
./ocr-ai.py -h
```

**NOTE: the LightOnOCR model is optimized for scans at 200dpi using normal fonts. For small fonts, math or handwritten text use 300dpi. This applies to the scanner as well as the `--dpi` parameter of the script.**

Note: the request payload is hard-coded to `LightOnOCR-2-1B`, so the script only works against a server that exposes that model name (i.e. the LightOn profile). In the default router mode the router ID is the INI section name (e.g. `LightOn`), so use `./start_server.sh -m LightOn` rather than the default routing profile, or point the script at a single-model server. The OCR script is not a generic vision-model tool.

## Troubleshooting

If the model fails to load the problem is normally insufficient GPU RAM. On my setup I have 64GB shared RAM, of which 44GB is made available to the iGPU via the TTM pages limit (see the GTT Memory section). This means I can load models with 30G parameters but may need a smaller context, e.g. `-c 8192`, or use a smaller model with a larger context. You can also try reducing the llama-server memory usage by harsher quantization. I find a smaller batch size (the configs use `-b 4096`) e.g. `-b 512` works better.

## Working with coding agents (Pi, OpenCode)

`glimmer15` is the coding-focused dense option (DFlash2 speculative decoding, 262144 context). `Inkling2m` and `qwen4` are fast MoE options for general-purpose and lighter coding work; `qwen4` offloads token embeddings to CPU, which keeps more of the model in GPU memory. On ROCm/HIP, GPU hangs can occur after extended use — this appears to be driver instability rather than memory pressure. Smaller models and OCR workloads are very stable.

For Pi integration, use router mode (see [ROUTER_MODE.md](ROUTER_MODE.md) and [Router Mode (for Pi)](#router-mode-for-pi)): start the server with `./start_server.sh` (routing is the default profile) or `./start_server.sh -r`, define the provider in `~/.pi/agent/models.json`, configure Pi with `/login llama.cpp`, and use `/llama` to load models on demand.
