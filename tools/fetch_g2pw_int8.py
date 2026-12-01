#!/usr/bin/env python3
"""Downloads and INT8-quantizes the official g2pW ONNX model into
assets/tts/g2pw_int8/ for bundling into the Flutter App Bundle.

Usage:
    pip install onnxruntime requests
    python3 tools/fetch_g2pw_int8.py
"""

from pathlib import Path
import shutil
import tempfile
import urllib.request
import zipfile

REPO_ROOT = Path(__file__).resolve().parent.parent
OUT_DIR = REPO_ROOT / "assets" / "tts" / "g2pw_int8"

G2PW_ZIP_URL = (
    "https://huggingface.co/YC-Chen/g2pW/resolve/main/G2PWModel-v2-onnx.zip"
)
VOCAB_URL = (
    "https://huggingface.co/google-bert/bert-base-chinese/resolve/main/vocab.txt"
)
BOPOMOFO_MAP_URL = (
    "https://raw.githubusercontent.com/GitYCC/g2pW/master/g2pw/"
    "bopomofo_to_pinyin_wo_tune_dict.json"
)
S2T_DICT_URL = (
    "https://raw.githubusercontent.com/GitYCC/g2pW/master/g2pw/"
    "bert-base-chinese_s2t_dict.txt"
)


def download(url: str, dest: Path) -> None:
    print(f"Downloading {url} -> {dest}")
    urllib.request.urlretrieve(url, dest)


def main() -> None:
    try:
        from onnxruntime.quantization import QuantType, quantize_dynamic
    except ImportError as exc:
        raise SystemExit(
            "Please install onnxruntime first: pip install onnxruntime"
        ) from exc

    OUT_DIR.mkdir(parents=True, exist_ok=True)

    with tempfile.TemporaryDirectory() as tmp:
        tmp_path = Path(tmp)
        zip_path = tmp_path / "G2PWModel-v2-onnx.zip"
        download(G2PW_ZIP_URL, zip_path)

        extract_dir = tmp_path / "extracted"
        with zipfile.ZipFile(zip_path, "r") as zf:
            zf.extractall(extract_dir)

        onnx_candidates = list(extract_dir.rglob("g2pW.onnx")) + list(
            extract_dir.rglob("g2pw.onnx")
        )
        if not onnx_candidates:
            raise SystemExit("Could not locate g2pW.onnx inside archive.")
        fp32_onnx = onnx_candidates[0]
        model_root = fp32_onnx.parent

        int8_onnx = OUT_DIR / "g2pW.int8.onnx"
        print(f"Quantizing {fp32_onnx} -> {int8_onnx} (QUInt8)...")
        quantize_dynamic(
            model_input=str(fp32_onnx),
            model_output=str(int8_onnx),
            weight_type=QuantType.QUInt8,
        )

        poly_src = model_root / "POLYPHONIC_CHARS.txt"
        shutil.copy2(poly_src, OUT_DIR / "POLYPHONIC_CHARS.txt")

    download(VOCAB_URL, OUT_DIR / "vocab.txt")
    download(BOPOMOFO_MAP_URL, OUT_DIR / "bopomofo_to_pinyin_wo_tune_dict.json")
    download(S2T_DICT_URL, OUT_DIR / "bert-base-chinese_s2t_dict.txt")
    print(f"Done! Bundled g2pW INT8 assets ready in {OUT_DIR}")


if __name__ == "__main__":
    main()
