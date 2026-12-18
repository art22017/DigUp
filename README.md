# DigUp NPU for Windows 11

Windows x64 fork of [DigUp](https://github.com/ARahim3/DigUp) for Intel Core Ultra 5 125H. The Swift engine still owns crawling, media extraction, SQLite indexing, ranking, and the JSON services used by the Tauri shell. Only model execution and preprocessing use a native OpenVINO bridge.

## First run

Launch DigUp NPU, select folders and choose a shortcut. The default is Ctrl+Shift+Space. The installer includes model files. Verification and compilation of six static graphs can take several minutes. Keep about 8 GB free for the app and compiled models. The index and OpenVINO cache live in %LOCALAPPDATA%\DigUpSwiftNPU. This fork does not install upstream updates.

## Model pipeline

- [Text and fusion](https://huggingface.co/arankays/embeddinggemma-2-text-int8-cw-onnx) use channel-wise INT8 weights, static batch 1, two independent text requests, 32 or 256 tokens and normalized 768-dimensional sentence embeddings. Long segments use overlapping windows and a normalized mean. The compact BPE table is generated at build time from the pinned tokenizer. Special-token strings in user documents are treated as ordinary text.
- [Vision](https://huggingface.co/arankays/embeddinggemma-2-vision-static-onnx) uses 70 soft tokens with host-side cell counts for photos, PDF renders and video frames. The 140-token encoder is excluded for driver stability on Meteor Lake.
- [Audio](https://huggingface.co/arankays/embeddinggemma-2-audio-static-onnx) takes 10-second windows with an 8-second hop. FFmpeg extracts the soundtrack separately from keyframes. Very short and silent audio may be skipped.
- Device selection is explicit. The helper releases unused model families. If a Level Zero device reset or queue allocation failure persists after one retry, indexing drops the affected requests and retries pending work with a delay of up to 60 seconds. See %LOCALAPPDATA%\io.github.art22017.digupswiftnpu\logs\index.log for details. DIGUP_DEVICE=cpu is for manual diagnostics. DIGUP_CACHE and DIGUP_MODELS override paths for isolated tests.

## Search latency

The search helper loads the index vectors and runs one short text prompt on startup. It keeps both in RAM while the tray app is running. There is no periodic inference. A longer query can still load the 256-token graph on first use. For CLI diagnostics, pass a positive `--encoder-idle` in seconds to opt into unloading and eventual helper exit. The Windows x64 search kernel requires F16C and AVX (available on the targeted Core Ultra 5 125H).

## Initial indexing

Settings → General → Use GPU and CPU for first indexing is enabled on a new install or the first upgrade from 0.7.0. It switches off after pending files, code and long document backfill are finished. Turn it off earlier for NPU-only inference or turn it back on for another large import. Search uses a separate NPU process throughout. Previously committed vectors stay in place.

In bulk mode Intel GPU handles text and vision. Vision and text use the FP32 inference hint because default precision produced invalid vectors for images and short documents on Meteor Lake. Audio runs on CPU. A GPU inference failure retries on CPU for the remainder of that helper session. NPU mode never falls back to CPU. OpenVINO compiles graphs as needed. Preprocessing, decoding, SQLite and UI still use CPU.

Run `python scripts/bench-batches.py shell/src-tauri/helper/models` with OpenVINO 2026.4.1, NumPy and tokenizers to compare synthetic eight-item groups with 1, 2, 4 and 8 concurrent static requests. Add `--default-precision` to test the GPU default. Check cosine similarity and ordering before comparing speed.

## Build

Use PowerShell 7, Visual Studio 2022 Community with C++ x64 tools, Swift 6.4.4, Git for Windows, Node 24, Rust MSVC and Python 3.13 for build tooling. Run `./scripts/package.ps1` from the repository. Models are pinned by revision and SHA-256 in scripts/models.json. No Python interpreter is shipped.

## Checks

- `./scripts/dev.cmd swift test` runs Swift Testing in Debug. Use a long-form TEMP and TMP path outside any project.
- Run `cargo test --release` in shell/src-tauri and `node --test shell/tests/*.cjs` at the root.
- `node scripts/compare.cjs sample.png tone.wav` compares NPU and CPU output through the Swift worker. Use a canonical 44-byte header, mono PCM16, 16 kHz WAV up to 10 seconds. Omit both arguments for text only.
- For a separate UI profile use the shell flags --index, --settings, --helper and --offer with test paths.

See LICENSE for the upstream MIT license. The installer includes third-party notices.
