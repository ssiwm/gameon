#!/usr/bin/env python3
"""Rekwizyt 3D z obrazu przez Meshy API v2, na potrzeby prep_items3d.py.

    python prototype/tools/meshy_prop.py balance
    python prototype/tools/meshy_prop.py make obraz.png --name lathe
    python prototype/tools/meshy_prop.py remesh --name ammo_shelf --polycount 30000

Klucz pochodzi z MESHY_API_KEY lub --key-file. Domyślne wyjście to art_src/world/meshy.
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
)

REPO = Path(__file__).resolve().parents[2]
OUT_DIR = REPO / "art_src" / "world" / "meshy"
DEFAULT_KEY_FILE = REPO.parent / ".meshy_key"
IMAGE_MIME = {".png": "image/png", ".jpg": "image/jpeg", ".jpeg": "image/jpeg", ".webp": "image/webp"}

try:
    sys.stdout.reconfigure(encoding="utf-8", errors="replace")
    sys.stderr.reconfigure(encoding="utf-8", errors="replace")
except AttributeError:
    pass


def cost(geo: str, texture: str) -> int:
    return (35 if texture == "8k" else 30) + (5 if geo in {"2k", "4k"} else 0)


def make(image: Path, name: str, key: str, geo: str, texture: str, out: Path, dry: bool):
    mime = IMAGE_MIME.get(image.suffix.lower())
    if mime is None:
        raise MeshyError(0, "Obraz musi być w formacie PNG, JPEG albo WebP.")
    payload = {
        "image_url": data_uri(image, mime, 20 * 1024 * 1024),
        "ai_model": "latest",
        "geometry_resolution": geo,
        "should_texture": True,
        "texture_model": "meshy-7",
        "enable_pbr": True,
        "texture_resolution": texture,
        "target_formats": ["glb"],
    }
    estimate = cost(geo, texture)
    print(f"POST /openapi/v2/image-to-3d: {image.name} → {name}.glb, ok. {estimate} kredytów")
    if dry:
        return

    submission = create_task("image-to-3d", payload, key)
    print(f"  Zadanie {submission.id}", flush=True)
    task = poll_task(submission, key, "model", timeout_min=30)
    dest = download(glb_url(task), out / f"{name}.glb")
    source = out / f"{name}_source{image.suffix.lower()}"
    if image.resolve() != source.resolve():
        shutil.copyfile(image, source)
    meta = {
        "task": submission.id,
        "api_version": "v2",
        "ai_model": payload["ai_model"],
        "geometry_resolution": geo,
        "texture_model": payload["texture_model"],
        "texture_resolution": texture,
        "source_image": source.name,
        "credits": task.get("consumed_credits"),
    }
    (out / f"{name}.json").write_text(json.dumps(meta, indent=2), encoding="utf-8")
    print(f"OK {dest} ({dest.stat().st_size / 1e6:.1f} MB)")


def remesh(name: str, key: str, polycount: int, out: Path, dry: bool):
    if not 100 <= polycount <= 300000:
        raise MeshyError(0, "--polycount musi być w zakresie 100–300000.")
    meta_path = out / f"{name}.json"
    meta = json.loads(meta_path.read_text(encoding="utf-8-sig"))
    dest = out / f"{name}.glb"
    print(f"POST /openapi/v2/remesh: {name} → {polycount} trójkątów, ok. 5 kredytów")
    if dry:
        return

    payload = {"target_formats": ["glb"], "topology": "triangle", "target_polycount": polycount}
    submission, input_task_id = create_from_glb("remesh", payload, key, meta.get("task"), dest)

    print(f"  Zadanie {submission.id}", flush=True)
    task = poll_task(submission, key, "remesh", timeout_min=30)
    download(glb_url(task), dest)
    meta.pop("note", None)
    meta["remesh"] = {
        "task": submission.id,
        "api_version": "v2",
        "target_polycount": polycount,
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
    make_parser = commands.add_parser("make")
    make_parser.add_argument("image", type=Path)
    make_parser.add_argument("--geo", default="standard", choices=["standard", "2k", "4k"])
    make_parser.add_argument("--texture", default="2k", choices=["2k", "4k", "8k"])
    remesh_parser = commands.add_parser("remesh")
    remesh_parser.add_argument("--polycount", type=int, default=30000)
    for command in (make_parser, remesh_parser):
        command.add_argument("--name", required=True)
        command.add_argument("--out", type=Path, default=OUT_DIR)
        command.add_argument("--dry-run", action="store_true")
    args = parser.parse_args(argv)

    try:
        if args.cmd != "balance" and (args.name in {"", ".", ".."} or Path(args.name).name != args.name):
            raise MeshyError(0, "--name musi być samą nazwą pliku.")
        dry = getattr(args, "dry_run", False)
        key = "" if dry else resolve_key(key_files=(args.key_file,))
        if not dry and not key:
            raise MeshyError(0, "Ustaw MESHY_API_KEY albo podaj --key-file.")
        if args.cmd == "balance":
            print(f"Meshy v2: {api_request('GET', '/balance', key)['balance']} kredytów")
        elif args.cmd == "remesh":
            remesh(args.name, key, args.polycount, args.out, dry)
        else:
            make(args.image, args.name, key, args.geo, args.texture, args.out, dry)
    except (MeshyError, OSError, ValueError) as error:
        print(f"BŁĄD: {error}", file=sys.stderr)
        return 1
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
