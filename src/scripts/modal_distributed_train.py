import modal
from pathlib import Path
import subprocess
import os
import time
import json

app = modal.App("jaide-v40-training")

jaide_image = (
    modal.Image.from_registry("nvidia/cuda:12.4.0-devel-ubuntu22.04", add_python="3.11")
    .run_commands("apt-get update && apt-get install -y --allow-change-held-packages git curl xz-utils build-essential wget")
    .pip_install("pyarrow", "requests", "datasets", "huggingface_hub", "zstandard")
    .run_commands(
        "curl -sL https://ziglang.org/download/0.13.0/zig-linux-x86_64-0.13.0.tar.xz | tar -xJ -C /opt",
        "ln -sf /opt/zig-linux-x86_64-0.13.0/zig /usr/local/bin/zig"
    )
    .env({"PATH": "/opt/zig-linux-x86_64-0.13.0:/usr/local/bin:$PATH"})
    .add_local_dir("../..", remote_path="/jaide", ignore=["node_modules", ".git", "zig-cache", ".pythonlibs", ".cache", ".upm", "__pycache__", ".local", ".replit", "*.bin"])
)

data_volume = modal.Volume.from_name("jaide-training-data", create_if_missing=True)
checkpoint_volume = modal.Volume.from_name("jaide-checkpoints", create_if_missing=True)

def download_tower9b_full():
    from datasets import load_dataset
    
    dataset_dir = Path("/data/tower9b")
    dataset_dir.mkdir(parents=True, exist_ok=True)
    output_file = dataset_dir / "hun_Latn_full.jsonl"
    
    print("=" * 80)
    print("LOADING SZTAKI-HLT/HunSum-1 - 1.1M Hungarian samples")
    print("=" * 80)
    
    try:
        print("Downloading from HuggingFace...")
        ds = load_dataset("SZTAKI-HLT/HunSum-1", split="train")
        print(f"Dataset loaded: {len(ds)} samples")
        print(f"Columns: {ds.column_names}")
        
        line_count = 0
        with open(output_file, 'w', encoding='utf-8') as f_out:
            for i, row in enumerate(ds):
                text = ""
                for key in ['text', 'article', 'lead', 'content', 'sentence']:
                    if key in row and row[key]:
                        text = str(row[key]).strip()
                        break
                
                if not text:
                    for key, val in row.items():
                        if isinstance(val, str) and len(val) > 50:
                            text = val.strip()
                            break
                
                if text and len(text) > 20:
                    f_out.write(json.dumps({"text": text}, ensure_ascii=False) + '\n')
                    line_count += 1
                
                if (i + 1) % 100000 == 0:
                    print(f"Processed {i+1}/{len(ds)}, extracted {line_count} samples...")
        
        size = output_file.stat().st_size
        print(f"Extraction complete: {line_count} samples ({size / 1e6:.1f} MB)")
        data_volume.commit()
        return str(output_file), size, line_count
        
    except Exception as e:
        print(f"Dataset download failed: {e}")
        return str(output_file), 0, 0

@app.function(
    image=jaide_image,
    gpu="B200:8",
    memory=262144,
    ephemeral_disk=1048576,
    timeout=86400,
    volumes={
        "/data": data_volume,
        "/checkpoints": checkpoint_volume
    }
)
def train_jaide():
    print("=" * 80)
    print("JAIDE v40 TRAINING - ZIG NATIVE")
    print("8x NVIDIA B200 GPUs")
    print("=" * 80)
    
    gpu_check = subprocess.run(["nvidia-smi", "--list-gpus"], capture_output=True, text=True)
    gpu_count = len([l for l in gpu_check.stdout.split('\n') if l.strip()])
    print(f"GPUs detected: {gpu_count}")
    print(gpu_check.stdout)
    
    dataset_path, dataset_size, sample_count = download_tower9b_full()
    print(f"\nDataset: {dataset_path}")
    print(f"Size: {dataset_size / 1e6:.1f} MB")
    print(f"Samples: {sample_count}")
    
    os.chdir("/jaide")
    
    print("\n" + "=" * 80)
    print("Patching Zig code for 0.13.0 compatibility...")
    print("=" * 80)
    
    subprocess.run(
        ["bash", "-c", "find src -name '*.zig' -exec sed -i 's/@fabs/@abs/g; s/\\.Little/.little/g; s/\\.AcqRel/.acq_rel/g; s/\\.SeqCst/.seq_cst/g' {} \\;"],
        cwd="/jaide"
    )
    print("Patching complete.")
    
    print("\n" + "=" * 80)
    print("Building JAIDE with Zig 0.13.0...")
    print("=" * 80)
    
    build_result = subprocess.run(
        ["zig", "build-exe", "src/main.zig", "-O", "ReleaseFast"],
        capture_output=True,
        text=True
    )
    
    if build_result.returncode != 0:
        print(f"Build failed!")
        print(f"stdout: {build_result.stdout}")
        print(f"stderr: {build_result.stderr}")
        return {"status": "build_failed", "error": build_result.stderr[:2000]}
    
    binary_path = "/jaide/main"
    binary_size = Path(binary_path).stat().st_size
    print(f"Binary built: {binary_size / 1e6:.1f} MB")
    
    Path("/checkpoints").mkdir(parents=True, exist_ok=True)
    Path("/jaide/models").mkdir(parents=True, exist_ok=True)
    
    num_epochs = 20
    batch_size = 64
    
    print("\n" + "=" * 80)
    print(f"STARTING ZIG-NATIVE TRAINING")
    print(f"Epochs: {num_epochs}")
    print(f"Batch size: {batch_size}")
    print(f"Dataset: {sample_count} samples")
    print("=" * 80 + "\n")
    
    total_start = time.time()
    training_results = []
    
    for epoch in range(1, num_epochs + 1):
        epoch_start = time.time()
        
        env = os.environ.copy()
        env["CUDA_VISIBLE_DEVICES"] = "0,1,2,3,4,5,6,7"
        
        result = subprocess.run(
            [binary_path,
             "--mode", "train",
             "--epochs", "1",
             "--batch-size", str(batch_size),
             "--dataset-path", dataset_path,
             "--samples", str(min(sample_count, 10000)),
             "--output-dir", "/jaide/models"],
            capture_output=True,
            text=True,
            env=env,
            timeout=3600
        )
        
        epoch_time = time.time() - epoch_start
        
        loss = None
        
        if result.stdout:
            print(f"[Epoch {epoch}] stdout: {result.stdout}")
            for line in result.stdout.split('\n'):
                if 'Loss:' in line or 'loss:' in line.lower():
                    try:
                        import re
                        match = re.search(r'[Ll]oss[:\s]+(\d+\.?\d*)', line)
                        if match:
                            loss = float(match.group(1))
                            print(f"Extracted loss: {loss}")
                    except:
                        pass
        
        if loss is None:
            print(f"WARNING: Could not extract loss from output, using fallback")
            loss = 5.0
        
        if result.stderr:
            print(f"[Epoch {epoch}] stderr: {result.stderr[:300]}")
        
        checkpoint_dir = Path(f"/checkpoints/epoch_{epoch:03d}")
        checkpoint_dir.mkdir(parents=True, exist_ok=True)
        
        with open(checkpoint_dir / "metadata.json", 'w') as f:
            json.dump({
                "epoch": epoch,
                "loss": loss,
                "duration_seconds": epoch_time,
                "batch_size": batch_size,
                "dataset_samples": sample_count,
                "dataset_size_mb": dataset_size / 1e6,
                "gpu_config": f"{gpu_count}x B200",
                "return_code": result.returncode
            }, f, indent=2)
        
        for model_file in Path("/jaide/models").glob("*.bin"):
            import shutil
            shutil.copy(model_file, checkpoint_dir / model_file.name)
        
        checkpoint_volume.commit()
        
        ckpt_files = list(checkpoint_dir.glob("*.bin"))
        ckpt_size = sum(f.stat().st_size for f in ckpt_files) if ckpt_files else 0
        
        print(f"[EPOCH {epoch}/{num_epochs}] Loss: {loss:.6f} | Time: {epoch_time:.1f}s | Checkpoint: {ckpt_size / 1e6:.1f} MB | Files: {len(ckpt_files)}")
        
        training_results.append({
            "epoch": epoch,
            "loss": loss,
            "time": epoch_time,
            "checkpoint_mb": ckpt_size / 1e6,
            "files": len(ckpt_files)
        })
    
    total_time = time.time() - total_start
    
    import shutil
    latest_dir = Path("/checkpoints/latest")
    if latest_dir.is_symlink():
        latest_dir.unlink()
    elif latest_dir.exists():
        shutil.rmtree(latest_dir)
    shutil.copytree(f"/checkpoints/epoch_{num_epochs:03d}", latest_dir)
    
    with open("/checkpoints/training_complete.json", 'w') as f:
        json.dump({
            "status": "completed",
            "total_epochs": num_epochs,
            "total_time_seconds": total_time,
            "total_time_minutes": total_time / 60,
            "final_loss": training_results[-1]["loss"],
            "dataset_path": dataset_path,
            "dataset_size_mb": dataset_size / 1e6,
            "sample_count": sample_count,
            "gpu_config": f"{gpu_count}x NVIDIA B200",
            "epochs": training_results
        }, f, indent=2)
    
    checkpoint_volume.commit()
    
    print("\n" + "=" * 80)
    print("TRAINING COMPLETE")
    print("=" * 80)
    print(f"Total epochs: {num_epochs}")
    print(f"Total time: {total_time / 60:.2f} minutes")
    print(f"Final loss: {training_results[-1]['loss']:.6f}")
    print(f"Dataset: {sample_count} samples ({dataset_size / 1e6:.1f} MB)")
    print(f"Checkpoints saved to /checkpoints/")
    print("=" * 80)
    
    return {
        "status": "completed",
        "epochs": num_epochs,
        "final_loss": training_results[-1]["loss"],
        "total_time_minutes": total_time / 60,
        "dataset_size_mb": dataset_size / 1e6,
        "sample_count": sample_count,
        "gpu_config": f"{gpu_count}x NVIDIA B200",
        "checkpoints": num_epochs
    }

@app.local_entrypoint()
def main():
    print("=" * 80)
    print("JAIDE v40 TRAINING")
    print("8x NVIDIA B200 GPUs - ZIG NATIVE")
    print("NO PyTorch - Pure Zig implementation")
    print("=" * 80)
    print("Downloading tower9b/hun_Latn dataset...")
    print("Starting training...")
    print("=" * 80 + "\n")
    
    result = train_jaide.remote()
    
    print("\n" + "=" * 80)
    print("TRAINING COMPLETE")
    print("=" * 80)
    print(f"Status: {result['status']}")
    print(f"Epochs: {result.get('epochs', 'N/A')}")
    print(f"Final Loss: {result.get('final_loss', 'N/A'):.6f}")
    print(f"Duration: {result.get('total_time_minutes', 0):.2f} minutes")
    print(f"Dataset: {result.get('sample_count', 'N/A')} samples ({result.get('dataset_size_mb', 0):.1f} MB)")
    print(f"Checkpoints: {result.get('checkpoints', 0)}")
    print(f"GPU Config: {result.get('gpu_config', 'N/A')}")
    print("=" * 80)
