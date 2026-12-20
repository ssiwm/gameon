#!/usr/bin/env python3
"""Generator postaci 3D AAA (A-poza, PBR 4K, remesh, auto-rig Mixamo z palcami) przez Meshy API v2.

    python prototype/tools/meshy_char.py balance
    python prototype/tools/meshy_char.py make obraz.png --name female_scav --polycount 20000 --height 1.70
    python prototype/tools/meshy_char.py rig --name female_scav --height 1.70

Domyślne wyjście to art_src/characters/meshy_aaa.
"""

from __future__ import annotations

import argparse
import json
import shutil
import sys
from pathlib import Path

from meshy_api import (
    MeshyError,
    api_request,
    create_from_glb,
    create_task,
    data_uri,
    download,
    glb_url,
    poll_task,
    resolve_key,
    task_output,
)

REPO = Path(__file__).resolve().parents[2]
OUT_DIR = REPO / "art_src" / "characters" / "meshy_aaa"
DEFAULT_KEY_FILE = REPO.parent / ".meshy_key"
IMAGE_MIME = {".png": "image/png", ".jpg": "image/jpeg", ".jpeg": "image/jpeg", ".webp": "image/webp"}

try:
    sys.stdout.reconfigure(encoding="utf-8", errors="replace")
    sys.stderr.reconfigure(encoding="utf-8", errors="replace")
except AttributeError:
    pass


def _rig_glb_url(task: dict) -> str:
    out = task_output(task)
    url = out.get("rigged_character_glb_url") or (out.get("model_urls") or {}).get("glb")
    if not url:
        raise MeshyError(0, f"Meshy rigging: brak URL GLB w output ({list(out.keys())}).")
    return url


def make(image: Path, name: str, key: str, geo: str, texture: str, pose_mode: str, out: Path, dry: bool):
    mime = IMAGE_MIME.get(image.suffix.lower())
    if mime is None:
        raise MeshyError(0, "Obraz musi być w formacie PNG, JPEG albo WebP.")
    payload = {
        "image_url": data_uri(image, mime, 20 * 1024 * 1024),
        "ai_model": "latest",
        "geometry_resolution": geo,
        "pose_mode": pose_mode,
        "should_texture": True,
        "texture_model": "meshy-7",
        "enable_pbr": True,
        "texture_resolution": texture,
        "target_formats": ["glb"],
    }
    print(f"POST /openapi/v2/image-to-3d ({pose_mode}): {image.name} → {name}.glb")
    if dry:
        return
    submission = create_task("image-to-3d", payload, key)
    print(f"  Zadanie {submission.id}", flush=True)
    task = poll_task(submission, key, "model", timeout_min=30)
    dest = download(glb_url(task), out / f"{name}_raw.glb")
    source = out / f"{name}_source{image.suffix.lower()}"
    if image.resolve() != source.resolve():
        out.mkdir(parents=True, exist_ok=True)
        shutil.copyfile(image, source)
    meta = {
        "task": submission.id,
        "api_version": "v2",
        "ai_model": payload["ai_model"],
        "pose_mode": pose_mode,
        "geometry_resolution": geo,
        "texture_model": payload["texture_model"],
        "texture_resolution": texture,
        "source_image": source.name,
        "credits": task.get("consumed_credits"),
    }
    (out / f"{name}.json").write_text(json.dumps(meta, indent=2, ensure_ascii=False), encoding="utf-8")
    print(f"OK {dest} ({dest.stat().st_size / 1e6:.1f} MB, {task.get('consumed_credits')} kredytów)")


def remesh(name: str, key: str, polycount: int, out: Path, dry: bool):
    meta_path = out / f"{name}.json"
    meta = json.loads(meta_path.read_text(encoding="utf-8-sig"))
    src = out / f"{name}_raw.glb"
    dest = out / f"{name}.glb"
    print(f"POST /openapi/v2/remesh: {name} → {polycount} trójkątów")
    if dry:
        return
    payload = {"target_formats": ["glb"], "topology": "triangle", "target_polycount": polycount}
    submission, input_task_id = create_from_glb("remesh", payload, key, meta.get("task"), src)
    print(f"  Zadanie {submission.id}", flush=True)
    task = poll_task(submission, key, "remesh", timeout_min=30)
    download(glb_url(task), dest)
    meta["remesh"] = {
        "task": submission.id,
        "api_version": "v2",
        "target_polycount": polycount,
        "input_task_id": input_task_id,
        "credits": task.get("consumed_credits"),
    }
    meta_path.write_text(json.dumps(meta, indent=2, ensure_ascii=False), encoding="utf-8")
    print(f"OK {dest} ({dest.stat().st_size / 1e6:.1f} MB, {task.get('consumed_credits')} kredytów)")


def rig(name: str, key: str, height: float, fingers: bool, out: Path, dry: bool):
    meta_path = out / f"{name}.json"
    meta = json.loads(meta_path.read_text(encoding="utf-8-sig"))
    src = out / f"{name}.glb"
    if not src.is_file():
        src = out / f"{name}_raw.glb"
    dest = out / f"{name}_rig.glb"
    src_task = (meta.get("remesh") or {}).get("task") or meta.get("task")
    print(f"POST /openapi/v2/rigging: {name} (height={height}m, mixamo, fingers={fingers})")
    if dry:
        return
    payload = {
        "height_meters": height,
        "skeleton_template": "mixamo",
        "include_fingers": fingers,
    }
    submission, input_task_id = create_from_glb("rigging", payload, key, src_task, src)
    print(f"  Zadanie {submission.id}", flush=True)
    task = poll_task(submission, key, "rigging", timeout_min=20)
    download(_rig_glb_url(task), dest)
    meta["rigging"] = {
        "task": submission.id,
        "api_version": "v2",
        "height_meters": height,
        "skeleton_template": "mixamo",
        "include_fingers": fingers,
        "input_task_id": input_task_id,
        "credits": task.get("consumed_credits"),
    }
    meta_path.write_text(json.dumps(meta, indent=2, ensure_ascii=False), encoding="utf-8")
    print(f"OK {dest} ({dest.stat().st_size / 1e6:.1f} MB, {task.get('consumed_credits')} kredytów)")


def main(argv: list[str] | None = None) -> int:
    parser = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    parser.add_argument("--key-file", type=Path, default=DEFAULT_KEY_FILE)
    commands = parser.add_subparsers(dest="cmd", required=True)
    commands.add_parser("balance")

    p_full = commands.add_parser("full")
    p_full.add_argument("image", type=Path)
    p_full.add_argument("--name", required=True)
    p_full.add_argument("--geo", default="2k", choices=("1k", "2k", "4k"))
    p_full.add_argument("--texture", default="4k", choices=("1k", "2k", "4k", "8k"))
    p_full.add_argument("--pose", default="a-pose", choices=("a-pose", "t-pose", ""))
    p_full.add_argument("--polycount", type=int, default=20000)
    p_full.add_argument("--height", type=float, default=1.75)
    p_full.add_argument("--no-fingers", action="store_true")

    p_make = commands.add_parser("make")
    p_make.add_argument("image", type=Path)
    p_make.add_argument("--name", required=True)
    p_make.add_argument("--geo", default="2k", choices=("1k", "2k", "4k"))
    p_make.add_argument("--texture", default="4k", choices=("1k", "2k", "4k", "8k"))
    p_make.add_argument("--pose", default="a-pose", choices=("a-pose", "t-pose", ""))

    p_remesh = commands.add_parser("remesh")
    p_remesh.add_argument("--name", required=True)
    p_remesh.add_argument("--polycount", type=int, default=20000)

    p_rig = commands.add_parser("rig")
    p_rig.add_argument("--name", required=True)
    p_rig.add_argument("--height", type=float, default=1.75)
    p_rig.add_argument("--no-fingers", action="store_true")

    for sub in (p_full, p_make, p_remesh, p_rig):
        sub.add_argument("--out", type=Path, default=OUT_DIR)
        sub.add_argument("--dry-run", action="store_true")

    args = parser.parse_args(argv)
    key = resolve_key(key_files=(args.key_file,))
    if not key:
        print("Brak MESHY_API_KEY.", file=sys.stderr)
        return 2
    try:
        if args.cmd == "balance":
            print(f"Meshy v2: {api_request('GET', '/balance', key).get('balance')} kredytów")
        elif args.cmd == "make":
            make(args.image, args.name, key, args.geo, args.texture, args.pose, args.out, args.dry_run)
        elif args.cmd == "remesh":
            remesh(args.name, key, args.polycount, args.out, args.dry_run)
        elif args.cmd == "rig":
            rig(args.name, key, args.height, not args.no_fingers, args.out, args.dry_run)
        elif args.cmd == "full":
            make(args.image, args.name, key, args.geo, args.texture, args.pose, args.out, args.dry_run)
            remesh(args.name, key, args.polycount, args.out, args.dry_run)
            rig(args.name, key, args.height, not args.no_fingers, args.out, args.dry_run)
    except MeshyError as err:
        print(err, file=sys.stderr)
        return 1
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
