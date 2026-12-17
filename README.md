# DigUp NPU for Windows 11

Windows x64 fork of [DigUp](https://github.com/ARahim3/DigUp) for Intel Core Ultra 5 125H. The Swift engine still owns crawling, media extraction, SQLite indexing, ranking, and the JSON services used by the Tauri shell. Only model execution and preprocessing use a native OpenVINO bridge.

## First run

Launch DigUp NPU, select folders and choose a shortcut. The default is Ctrl+Shift+Space. The installer includes model files. Verification and compilation of six static graphs can take several minutes. Keep about 4 GB free for the app and compiled models. The index and OpenVINO cache live in %LOCALAPPDATA%\DigUpSwiftNPU. This fork does not install upstream updates.

## Model pipeline

- [Text and fusion](https://huggingface.co/arankays/embeddinggemma-2-text-int8-cw-onnx) use channel-wise INT8 weights, static batch 1, two independent text requests, 32 or 256 tokens and normalized 768-dimensional sentence embeddings. Long segments use overlapping windows and a normalized mean. The compact BPE table is generated at build time from the pinned tokenizer. Special-token strings in user documents are treated as ordinary text.
- [Vision](https://huggingface.co/arankays/embeddinggemma-2-vision-static-onnx) uses 70 soft tokens with host-side cell counts for photos, PDF renders and video frames. The 140-token encoder is excluded for driver stability on Meteor Lake.
- [Audio](https://huggingface.co/arankays/embeddinggemma-2-audio-static-onnx) takes 10-second windows with an 8-second hop. FFmpeg extracts the soundtrack separately from keyframes. Very short and silent audio may be skipped.
- Device selection is explicit. A lost device triggers one retry on NPU. DIGUP_DEVICE=cpu is for manual diagnostics. DIGUP_CACHE and DIGUP_MODELS override paths for isolated tests.

## Build

Use PowerShell 7, Visual Studio 2022 Community with C++ x64 tools, Swift 6.4.4, Git for Windows, Node 24, Rust MSVC and Python 3.13 for build tooling. Run `./scripts/package.ps1` from the repository. Models are pinned by revision and SHA-256 in scripts/models.json. No Python interpreter is shipped.

## Checks

- `./scripts/dev.cmd swift test` runs Swift Testing in Debug. Use a long-form TEMP and TMP path outside any project.
- Run `cargo test --release` in shell/src-tauri and `node --test shell/tests/*.cjs` at the root.
- `node scripts/compare.cjs sample.png tone.wav` compares NPU and CPU output through the Swift worker. Use a canonical 44-byte header, mono PCM16, 16 kHz WAV up to 10 seconds. Omit both arguments for text only.
- For a separate UI profile use the shell flags --index, --settings, --helper and --offer with test paths.

See LICENSE for the upstream MIT license. The installer includes third-party notices.
