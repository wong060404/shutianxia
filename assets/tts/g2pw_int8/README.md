# Bundled `g2pW` INT8 Model Assets

Place the quantized `g2pW` INT8 ONNX model and accompanying tokenizer/label files
in this directory before building a release IPA/APK:

- `g2pW.int8.onnx` (required) — INT8 dynamic-quantized `g2pW` ONNX model
- `vocab.txt` (required) — `bert-base-chinese` WordPiece vocabulary
- `POLYPHONIC_CHARS.txt` (required) — polyphonic character to label table
- `bopomofo_to_pinyin_wo_tune_dict.json` (optional) — required when using Bopomofo-label checkpoints
- `bert-base-chinese_s2t_dict.txt` (optional) — required when using Traditional-trained checkpoints

You can automatically download and quantize these files via:

```bash
python3 tools/fetch_g2pw_int8.py
```

If these files are absent (e.g. during lightweight CI/unit tests),
`BundledG2pWModelManager` returns `null` and `KokoroMandarinFrontend`
automatically falls back to Kokoro's `lexicon-zh.txt` + curated novel polyphone
rules + full `MandarinToneSandhiEngine`.
