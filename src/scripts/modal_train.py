import json
import os
import shutil
import subprocess
import time
from pathlib import Path
from typing import Any, Dict, List

import modal  # type: ignore[import-not-found]

app = modal.App("jaide-v40-training")

volume = modal.Volume.from_name("jaide-training-data", create_if_missing=True)

image = (
    modal.Image.debian_slim(python_version="3.11")
    .apt_install(
        "build-essential",
        "wget",
        "curl",
        "git",
        "ca-certificates",
        "xz-utils",
    )
    .run_commands(
        "rm -rf /usr/local/zig-linux-x86_64-0.11.0",
        "wget -q https://ziglang.org/download/0.11.0/zig-linux-x86_64-0.11.0.tar.xz -O /tmp/zig.tar.xz",
        "tar -xJf /tmp/zig.tar.xz -C /usr/local",
        "ln -sf /usr/local/zig-linux-x86_64-0.11.0/zig /usr/local/bin/zig",
        "rm -f /tmp/zig.tar.xz",
        "zig version",
    )
    .add_local_dir("src", remote_path="/jaide_src", copy=False)
    .add_local_file(
        "arxiv_hungarian_dataset_2.jsonl",
        remote_path="/dataset/arxiv_hungarian_dataset_2.jsonl",
        copy=False,
    )
)

def _safe_int_timestamp() -> int:
    return int(time.time())

def _copy_dir_files(src_root: Path, dst_root: Path) -> None:
    for item in src_root.rglob("*"):
        if item.is_file():
            rel_path = item.relative_to(src_root)
            target_path = dst_root / rel_path
            target_path.parent.mkdir(parents=True, exist_ok=True)
            shutil.copy2(item, target_path)

def _ensure_positive(name: str, value: float) -> None:
    if value <= 0:
        raise ValueError(f"{name} must be > 0, got {value}")

def _ensure_non_negative(name: str, value: float) -> None:
    if value < 0:
        raise ValueError(f"{name} must be >= 0, got {value}")

@app.function(
    image=image,
    gpu=["B200:8", "H200:8", "H100:8"],
    timeout=86400,
    volumes={"/models": volume},
    cpu=64.0,
    memory=512 * 1024,
    secrets=[modal.Secret.from_name("jaide-secrets")],
)
def train_jaide_rsf(
    epochs: int,
    batch_size: int,
    learning_rate: float,
    dim: int,
    layers: int,
    sample_limit: int,
    noise_level: float,
    gradient_clip: float,
) -> Dict[str, Any]:
    start_wall = time.time()
    gpu_config = "8x B200 (fallback: H200/H100)"

    try:
        if not isinstance(epochs, int) or epochs <= 0:
            raise ValueError(f"epochs must be a positive int, got {epochs!r}")
        if not isinstance(batch_size, int) or batch_size <= 0:
            raise ValueError(f"batch_size must be a positive int, got {batch_size!r}")
        if not isinstance(dim, int) or dim <= 0:
            raise ValueError(f"dim must be a positive int, got {dim!r}")
        if not isinstance(layers, int) or layers <= 0:
            raise ValueError(f"layers must be a positive int, got {layers!r}")
        if not isinstance(sample_limit, int) or sample_limit <= 0:
            raise ValueError(f"sample_limit must be a positive int, got {sample_limit!r}")
        _ensure_positive("learning_rate", float(learning_rate))
        _ensure_non_negative("noise_level", float(noise_level))
        _ensure_non_negative("gradient_clip", float(gradient_clip))

        work_dir = Path("/workspace")
        work_dir.mkdir(parents=True, exist_ok=True)

        src_mount = Path("/jaide_src")
        if not src_mount.exists():
            raise FileNotFoundError(f"Source directory not found: {src_mount}")

        src_target = work_dir / "jaide40" / "jaide" / "src"
        if src_target.exists():
            shutil.rmtree(src_target)
        src_target.mkdir(parents=True, exist_ok=True)
        _copy_dir_files(src_mount, src_target)

        main_zig = src_target / "main.zig"
        if not main_zig.is_file():
            raise FileNotFoundError(f"main.zig not found at: {main_zig}")

        dataset_path = Path("/dataset/arxiv_hungarian_dataset_2.jsonl")
        if not dataset_path.is_file():
            raise FileNotFoundError(f"Dataset not found at: {dataset_path}")

        os.chdir(work_dir)

        build_cmd = [
            "zig",
            "build-exe",
            str(main_zig),
            "-O",
            "ReleaseFast",
            "-fstrip",
            "-target",
            "x86_64-linux-gnu",
        ]

        build_result = subprocess.run(
            build_cmd,
            capture_output=True,
            text=True,
            cwd=work_dir,
        )

        if build_result.returncode != 0:
            end_wall = time.time()
            return {
                "status": "build_failed",
                "exit_code": build_result.returncode,
                "duration_seconds": end_wall - start_wall,
                "gpu_config": gpu_config,
                "model_path": None,
                "stdout": build_result.stdout,
                "stderr": build_result.stderr,
                "timestamp": end_wall,
            }

        binary_path = work_dir / "main"
        if not binary_path.is_file():
            end_wall = time.time()
            return {
                "status": "binary_not_found",
                "exit_code": 127,
                "duration_seconds": end_wall - start_wall,
                "gpu_config": gpu_config,
                "model_path": None,
                "stdout": "",
                "stderr": "Compiled binary not found after build",
                "timestamp": end_wall,
            }

        models_dir = Path("/models")
        models_dir.mkdir(parents=True, exist_ok=True)

        model_output = models_dir / f"rsf_trained_8x_{_safe_int_timestamp()}.bin"

        train_args = [
            str(binary_path),
            "--mode",
            "train",
            "--dataset",
            str(dataset_path),
            "--epochs",
            str(epochs),
            "--batch-size",
            str(batch_size),
            "--learning-rate",
            str(learning_rate),
            "--dim",
            str(dim),
            "--layers",
            str(layers),
            "--sample-limit",
            str(sample_limit),
            "--noise-level",
            str(noise_level),
            "--gradient-clip",
            str(gradient_clip),
            "--model-output",
            str(model_output),
        ]

        env = os.environ.copy()
        env["JAIDE_GPU_COUNT"] = "8"
        env["JAIDE_GPU_TYPE"] = "B200"

        train_start = time.time()
        train_result = subprocess.run(
            train_args,
            capture_output=True,
            text=True,
            env=env,
            cwd=work_dir,
        )
        train_end = time.time()

        training_log: Dict[str, Any] = {
            "status": "completed" if train_result.returncode == 0 else "failed",
            "exit_code": train_result.returncode,
            "duration_seconds": train_end - train_start,
            "gpu_config": gpu_config,
            "parameters": {
                "epochs": epochs,
                "batch_size": batch_size,
                "learning_rate": learning_rate,
                "dim": dim,
                "layers": layers,
                "sample_limit": sample_limit,
                "noise_level": noise_level,
                "gradient_clip": gradient_clip,
            },
            "model_path": str(model_output) if train_result.returncode == 0 and model_output.is_file() else None,
            "stdout": train_result.stdout,
            "stderr": train_result.stderr,
            "timestamp": train_end,
        }

        log_path = models_dir / f"training_log_{int(train_end)}.json"
        with open(log_path, "w", encoding="utf-8") as f:
            json.dump(training_log, f, indent=2, ensure_ascii=False)

        volume.commit()

        return training_log

    except Exception as e:
        end_wall = time.time()
        err = f"{type(e).__name__}: {e}"
        return {
            "status": "exception",
            "exit_code": 1,
            "duration_seconds": end_wall - start_wall,
            "gpu_config": gpu_config,
            "model_path": None,
            "stdout": "",
            "stderr": err,
            "timestamp": end_wall,
        }

@app.function(image=image, volumes={"/models": volume})
def list_models() -> Dict[str, Any]:
    volume.reload()
    models_dir = Path("/models")
    models: List[Dict[str, Any]] = []
    for f in models_dir.glob("rsf_trained_*.bin"):
        try:
            stat = f.stat()
            models.append(
                {
                    "filename": f.name,
                    "size_bytes": stat.st_size,
                    "size_mb": stat.st_size / (1024 * 1024),
                    "modified": stat.st_mtime,
                    "path": str(f),
                }
            )
        except Exception:
            continue

    logs: List[Dict[str, Any]] = []
    for f in models_dir.glob("training_log_*.json"):
        try:
            with open(f, "r", encoding="utf-8") as log_file:
                log_data = json.load(log_file)
            if isinstance(log_data, dict):
                logs.append(log_data)
        except Exception:
            continue

    def _ts(x: Dict[str, Any]) -> float:
        t = x.get("timestamp")
        if t is None:
            return 0.0
        try:
            return float(t)
        except Exception:
            return 0.0

    return {
        "models": sorted(models, key=lambda x: float(x.get("modified", 0.0)), reverse=True),
        "training_logs": sorted(logs, key=_ts, reverse=True),
    }

@app.function(image=image, volumes={"/models": volume})
def get_model_bytes(model_filename: str) -> bytes:
    volume.reload()
    name = Path(model_filename).name
    model_path = Path("/models") / name
    if not model_path.is_file():
        raise FileNotFoundError(f"Model not found: {name}")
    return model_path.read_bytes()

@app.local_entrypoint()
def main(
    epochs: int = 10,
    batch_size: int = 16,
    learning_rate: float = 0.001,
    dim: int = 128,
    layers: int = 4,
    sample_limit: int = 100,
    noise_level: float = 0.05,
    gradient_clip: float = 5.0,
):
    print("=" * 70)
    print("JAIDE v40 - Root-Level AGI Training on 8x GPUs")
    print("=" * 70)
    print("Configuration:")
    print(f"  Epochs: {epochs}")
    print(f"  Batch Size: {batch_size}")
    print(f"  Learning Rate: {learning_rate}")
    print(f"  Embedding Dimension: {dim}")
    print(f"  RSF Layers: {layers}")
    print(f"  Sample Limit: {sample_limit}")
    print(f"  Noise Level: {noise_level}")
    print(f"  Gradient Clip: {gradient_clip}")
    print("=" * 70)

    result = train_jaide_rsf.remote(  # type: ignore[attr-defined]
        epochs=epochs,
        batch_size=batch_size,
        learning_rate=learning_rate,
        dim=dim,
        layers=layers,
        sample_limit=sample_limit,
        noise_level=noise_level,
        gradient_clip=gradient_clip,
    )

    print("\n" + "=" * 70)
    print("TRAINING RESULTS")
    print("=" * 70)
    print(f"Status: {result.get('status')}")
    if "duration_seconds" in result:
        ds = float(result.get("duration_seconds") or 0.0)
        print(f"Duration: {ds:.2f} seconds ({ds/60.0:.2f} minutes)")
    if "gpu_config" in result:
        print(f"GPU Configuration: {result.get('gpu_config')}")

    model_path = result.get("model_path")
    if model_path:
        print(f"Model saved to: {model_path}")

    out = result.get("stdout") or ""
    err = result.get("stderr") or ""

    if out:
        print("\n--- Training Output ---")
        print(out)

    if err:
        print("\n--- Errors/Warnings ---")
        print(err)

    print("=" * 70)

    if result.get("status") == "completed":
        print("\nListing all trained models...")
        models_info = list_models.remote()  # type: ignore[attr-defined]
        models_list = models_info.get("models") or []
        print(f"\nAvailable models: {len(models_list)}")
        for model in models_list[:5]:
            fn = model.get("filename")
            mb = model.get("size_mb")
            try:
                mb_f = float(mb)
                print(f"  - {fn} ({mb_f:.2f} MB)")
            except Exception:
                print(f"  - {fn}")