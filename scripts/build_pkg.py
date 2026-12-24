#!/usr/bin/env python3
"""
1-Click Standalone PS4 PKG Builder for Assassin's Creed (Vanilla 60 FPS & Remastered HD 60 FPS).
Pure Python 3 stdlib (zero pip packages, zero compiler/SDK required).
Supports Linux, WSL, and Windows. Accepts an Xbox 360 .iso OR an already-extracted game folder.
"""
from __future__ import annotations

import argparse
import datetime
import hashlib
import json
import os
import pathlib
import platform
import re
import shutil
import stat
import struct
import subprocess
import sys
import tarfile
import time
import urllib.request
import zipfile
from xml.sax.saxutils import quoteattr

REPO = "samou00961-cyber/ac1-ps4"
RELEASE_TAG = "v1.0.0"

ROOT_DIR = pathlib.Path(__file__).resolve().parent.parent
GAME_DIR = ROOT_DIR / "game"
RUNTIME_DIR = ROOT_DIR / "runtime"
WORK_DIR = ROOT_DIR / "work"
OUTPUT_DIR = ROOT_DIR / "output"
CONFIG_DIR = ROOT_DIR / "config"
ASSETS_DIR = ROOT_DIR / "assets"


def ensure_release_asset(asset_name: str, extract_subdir: str, repo: str, tag: str) -> pathlib.Path:
    target_dir = RUNTIME_DIR / extract_subdir
    stamp = target_dir / f".ready_{tag}"
    if stamp.exists():
        print(f"[OK] Local cache ready: {extract_subdir}", flush=True)
        return target_dir

    RUNTIME_DIR.mkdir(parents=True, exist_ok=True)
    archive = RUNTIME_DIR / asset_name
    if not archive.exists():
        print(f"[DL] Downloading {asset_name} ({tag})...", flush=True)
        downloaded = False

        if shutil.which("gh"):
            res = subprocess.run(
                ["gh", "release", "download", tag, "-R", repo, "-p", asset_name, "-D", str(RUNTIME_DIR), "--clobber"],
                check=False,
            )
            downloaded = (res.returncode == 0 and archive.exists())

        token = os.environ.get("GITHUB_TOKEN") or os.environ.get("GH_TOKEN")
        if not downloaded and token:
            try:
                req = urllib.request.Request(
                    f"https://api.github.com/repos/{repo}/releases/tags/{tag}",
                    headers={
                        "Authorization": f"Bearer {token}",
                        "User-Agent": "ac1-ps4-builder",
                        "Accept": "application/vnd.github+json",
                    },
                )
                with urllib.request.urlopen(req) as resp:
                    rel = json.loads(resp.read().decode("utf-8"))
                asset = next((a for a in rel.get("assets", []) if a["name"] == asset_name), None)
                if asset:
                    dl_req = urllib.request.Request(
                        asset["url"],
                        headers={
                            "Authorization": f"Bearer {token}",
                            "User-Agent": "ac1-ps4-builder",
                            "Accept": "application/octet-stream",
                        },
                    )
                    with urllib.request.urlopen(dl_req) as r, archive.open("wb") as out:
                        shutil.copyfileobj(r, out, length=4 * 1024 * 1024)
                    downloaded = archive.exists()
            except Exception as exc:
                print(f"[WARN] GitHub API fallback failed: {exc}", flush=True)

        if not downloaded:
            try:
                url = f"https://github.com/{repo}/releases/download/{tag}/{asset_name}"
                with urllib.request.urlopen(url) as r, archive.open("wb") as out:
                    shutil.copyfileobj(r, out, length=4 * 1024 * 1024)
                downloaded = archive.exists()
            except Exception:
                downloaded = False

        if not downloaded:
            raise RuntimeError(
                f"Failed to download '{asset_name}' from {repo} ({tag}).\n"
                f"If this repo is private: install GitHub CLI ('gh auth login'), "
                f"export GITHUB_TOKEN, or manually place '{asset_name}' in {RUNTIME_DIR}."
            )

    print(f"[EXTRACT] Extracting {asset_name}...", flush=True)
    if target_dir.exists():
        shutil.rmtree(target_dir)
    target_dir.mkdir(parents=True, exist_ok=True)
    if asset_name.endswith(".zip"):
        with zipfile.ZipFile(archive, "r") as zf:
            zf.extractall(target_dir)
    elif asset_name.endswith(".tar.gz") or asset_name.endswith(".tgz"):
        with tarfile.open(archive, "r:gz") as tf:
            tf.extractall(target_dir)
    else:
        raise ValueError(f"Unsupported archive format: {asset_name}")

    stamp.write_text(tag + "\n", encoding="utf-8")
    archive.unlink(missing_ok=True)
    print(f"[OK] Ready: {extract_subdir}", flush=True)
    return target_dir


def extract_xbox360_iso(iso_path: pathlib.Path, dest_dir: pathlib.Path) -> pathlib.Path:
    marker = dest_dir / ".iso_extracted"
    st = iso_path.stat()
    sig_text = f"{iso_path.resolve()}|{st.st_size}|{st.st_mtime_ns}"
    if marker.exists() and marker.read_text(encoding="utf-8").strip() == sig_text and (dest_dir / "Data360.forge").exists():
        print(f"[OK] Reusing previously extracted ISO: {dest_dir}", flush=True)
        return dest_dir

    print(f"[ISO] Extracting Xbox 360 ISO: {iso_path.name}", flush=True)
    if dest_dir.exists():
        shutil.rmtree(dest_dir)
    dest_dir.mkdir(parents=True, exist_ok=True)

    with iso_path.open("rb") as f:
        part_off = None
        root_sec = root_sz = 0
        for cand in (0, 0x02080000, 0x0FD90000, 0x18300000):
            if cand + 0x1001C > st.st_size:
                continue
            f.seek(cand + 0x10000)
            if f.read(20) == b"MICROSOFT*XBOX*MEDIA":
                root_sec, root_sz = struct.unpack("<II", f.read(8))
                part_off = cand
                break
        if part_off is None:
            raise RuntimeError("File does not appear to be a valid Xbox 360 ISO (MICROSOFT*XBOX*MEDIA signature not found).")

        entries: list[tuple[str, int, int]] = []

        def walk(sec: int, sz: int, prefix: str = "") -> None:
            if sec == 0 or sz == 0:
                return
            f.seek(part_off + sec * 2048)
            buf = f.read(sz)
            stack = [0]
            while stack:
                off = stack.pop()
                if off + 14 > len(buf):
                    continue
                l, r, fsec, fsz, attr, nlen = struct.unpack_from("<HHIIBB", buf, off)
                if l:
                    stack.append(l * 4)
                if r:
                    stack.append(r * 4)
                name = buf[off + 14 : off + 14 + nlen].decode("latin1")
                rel = f"{prefix}/{name}" if prefix else name
                if rel.startswith("$SystemUpdate"):
                    continue
                if attr & 0x10:
                    walk(fsec, fsz, rel)
                else:
                    entries.append((rel, fsec, fsz))

        walk(root_sec, root_sz)
        entries.sort(key=lambda x: x[1])
        total_bytes = sum(x[2] for x in entries)
        print(f"[ISO] Found {len(entries)} game files ({total_bytes / (1 << 30):.2f} GB) - extracting...", flush=True)

        buf_sz = 4 * 1024 * 1024
        for idx, (rel, fsec, fsz) in enumerate(entries, 1):
            out_p = dest_dir / rel
            out_p.parent.mkdir(parents=True, exist_ok=True)
            f.seek(part_off + fsec * 2048)
            rem = fsz
            with out_p.open("wb") as out:
                while rem > 0:
                    chunk = f.read(min(rem, buf_sz))
                    if not chunk:
                        raise RuntimeError(f"Unexpected EOF while extracting {rel}")
                    out.write(chunk)
                    rem -= len(chunk)
            if fsz >= 100 * 1024 * 1024 or idx == len(entries):
                print(f"  [{idx:2d}/{len(entries)}] {rel} ({fsz // (1 << 20)} MB)", flush=True)

    marker.write_text(sig_text + "\n", encoding="utf-8")
    print("[OK] ISO extraction complete!", flush=True)
    return dest_dir


def find_game_source(explicit: str | None) -> tuple[str, pathlib.Path]:
    if explicit:
        p = pathlib.Path(explicit).expanduser().resolve()
        if p.is_file():
            if p.suffix.lower() == ".iso":
                return ("iso", p)
            raise RuntimeError(f"Unsupported file (expected .iso or extracted folder): {p}")
        if (p / "Data360.forge").is_file():
            return ("dir", p)
        for cand in p.rglob("Data360.forge"):
            return ("dir", cand.parent)
        for cand in p.glob("*.iso"):
            return ("iso", cand)
        raise RuntimeError(f"Could not find Data360.forge or an Xbox 360 .iso inside: {p}")

    if (GAME_DIR / "Data360.forge").is_file():
        return ("dir", GAME_DIR)
    for cand in GAME_DIR.rglob("Data360.forge"):
        return ("dir", cand.parent)
    for cand in sorted(GAME_DIR.glob("*.iso")):
        return ("iso", cand)

    raw = input(f"Path to your Xbox 360 .iso or folder containing Data360.forge (or drop it in {GAME_DIR}): ").strip().strip('"').strip("'")
    if not raw:
        raise RuntimeError("No Xbox 360 dump provided.")
    return find_game_source(raw)


EXPECTED_XEX_TITLE_ID = 0x555307D4
EXPECTED_XEX_MEDIA_ID = 0x15C1FA47
EXPECTED_XEX_ENTRY = 0x828E4700
EXPECTED_XEX_SHA256 = "6C1D69D58E5FC0FEEF6D5E48E45EA8B6B529B75E1ECE996359B7A47616316FC3"


def read_xex2_info(xex_path: pathlib.Path) -> tuple[int | None, int | None, int | None]:
    raw = xex_path.read_bytes()
    if len(raw) < 24 or raw[:4] != b"XEX2":
        return (None, None, None)
    opt_cnt = struct.unpack_from(">I", raw, 20)[0]
    title_id = media_id = entry = None
    for i in range(opt_cnt):
        off = 24 + i * 8
        if off + 8 > len(raw):
            break
        key, val = struct.unpack_from(">II", raw, off)
        if key == 0x00010100:
            entry = val
        elif key == 0x00040006 and val + 16 <= len(raw):
            media_id, _ver, _base_ver, title_id = struct.unpack_from(">IIII", raw, val)
    return (title_id, media_id, entry)


def verify_extracted_game(game_dir: pathlib.Path, lang: str) -> None:
    required = (
        "Data360.forge",
        "Data360_Damascus.forge",
        "Data360_Jerusalem.forge",
        "Data360_Acre.forge",
        "Data360_Masyaf.forge",
        "Data360_Kingdom.forge",
        "Data360_StreamedSounds.forge",
        "Videos/DemoIntro.bik",
        "default.xex",
    )
    for r in required:
        if not (game_dir / r).is_file():
            raise RuntimeError(f"Missing Xbox 360 game file: {r} in {game_dir}")

    xex_path = game_dir / "default.xex"
    title_id, media_id, entry = read_xex2_info(xex_path)
    xex_sha = sha256_file(xex_path)
    tid_s = f"{title_id:08X}" if title_id is not None else "UNKNOWN"
    mid_s = f"{media_id:08X}" if media_id is not None else "UNKNOWN"
    ent_s = f"0x{entry:08X}" if entry is not None else "UNKNOWN"
    if xex_sha != EXPECTED_XEX_SHA256 or entry != EXPECTED_XEX_ENTRY or title_id != EXPECTED_XEX_TITLE_ID:
        raise RuntimeError(
            "Unsupported default.xex revision/region (would blackscreen on PS4)!\n"
            f"  Detected : Title ID={tid_s}  Media ID={mid_s}  Entry={ent_s}  SHA-256={xex_sha}\n"
            f"  Expected : Title ID={EXPECTED_XEX_TITLE_ID:08X}  Media ID={EXPECTED_XEX_MEDIA_ID:08X}  "
            f"Entry=0x{EXPECTED_XEX_ENTRY:08X}  SHA-256={EXPECTED_XEX_SHA256}\n"
            "  Required : Assassin's Creed (USA, Europe) (En,Fr,De,Es,It) (Rev 1)."
        )
    print(f"[OK] Verified default.xex: Title ID={tid_s}, Media ID={mid_s}, Entry={ent_s} (Rev 1)", flush=True)

    langs = [
        lbl
        for lbl, fn in (
            ("EN", "Data360_StreamedSoundsEng.forge"),
            ("FR", "Data360_StreamedSoundsFre.forge"),
            ("DE", "Data360_StreamedSoundsGer.forge"),
            ("IT", "Data360_StreamedSoundsIta.forge"),
            ("ES", "Data360_StreamedSoundsSpa.forge"),
        )
        if (game_dir / fn).is_file()
    ]
    print(f"[OK] Valid Xbox 360 dump! Detected voice packs: {', '.join(langs)}", flush=True)
    if lang == "fr" and "FR" not in langs:
        print("[WARNING] French voice pack not found in this dump: French subtitles will work, with English voices.", flush=True)


def _render_dir_tree(tree: dict, indent: int = 2) -> list[str]:
    lines: list[str] = []
    pad = "\t" * indent
    for name in sorted(tree.keys()):
        children = tree[name]
        if children:
            lines.append(f"{pad}<dir targ_name={quoteattr(name)}>")
            lines.extend(_render_dir_tree(children, indent + 1))
            lines.append(f"{pad}</dir>")
        else:
            lines.append(f"{pad}<dir targ_name={quoteattr(name)} />")
    return lines


def write_gp4(gp4_path: pathlib.Path, content_id: str, files: list[tuple[str, str]]) -> None:
    ts = datetime.datetime.now().strftime("%Y-%m-%d %H:%M:%S")
    files_sorted = sorted(files, key=lambda x: x[0])
    tree: dict = {}
    for tp, _ in files_sorted:
        cur = tree
        for d in tp.split("/")[:-1]:
            cur = cur.setdefault(d, {})

    out = [
        '<?xml version="1.0"?>',
        '<psproject xmlns:xsd="http://www.w3.org/2001/XMLSchema" xmlns:xsi="http://www.w3.org/2001/XMLSchema-instance" fmt="gp4" version="1000">',
        "\t<volume>",
        "\t\t<volume_type>pkg_ps4_app</volume_type>",
        "\t\t<volume_id>PS4VOLUME</volume_id>",
        f"\t\t<volume_ts>{ts}</volume_ts>",
        f'\t\t<package content_id={quoteattr(content_id)} passcode="00000000000000000000000000000000"',
        '\t\t\tstorage_type="digital50" app_type="full" />',
        '\t\t<chunk_info chunk_count="1" scenario_count="1">',
        "\t\t\t<chunks>",
        '\t\t\t\t<chunk id="0" layer_no="0" label="Chunk #0" />',
        "\t\t\t</chunks>",
        '\t\t\t<scenarios default_id="0">',
        '\t\t\t\t<scenario id="0" type="sp" initial_chunk_count="1" label="Scenario #0">0</scenario>',
        "\t\t\t</scenarios>",
        "\t\t</chunk_info>",
        "\t</volume>",
        '\t<files img_no="0">',
    ]
    for targ, orig in files_sorted:
        out.append(f"\t\t<file targ_path={quoteattr(targ)} orig_path={quoteattr(orig)} />")
    out.append("\t</files>")
    out.append("\t<rootdir>")
    out.extend(_render_dir_tree(tree, indent=2))
    out.append("\t</rootdir>")
    out.append("</psproject>")
    gp4_path.write_text("\n".join(out) + "\n", encoding="utf-8", newline="\n")


def sha256_file(p: pathlib.Path) -> str:
    h = hashlib.sha256()
    with p.open("rb") as f:
        for chunk in iter(lambda: f.read(4 * 1024 * 1024), b""):
            h.update(chunk)
    return h.hexdigest().upper()


def build_variant(
    variant: str,
    extracted_game: pathlib.Path,
    pkgtool: pathlib.Path,
    lang: str,
    repo: str,
    tag: str,
    smoke: bool,
) -> None:
    if variant == "vanilla":
        cfg = {
            "title_id": "ACRE00001",
            "content_id": "IV0000-ACRE00001_00-AC1RECOMPPS40000",
            "title": "Assassin's Creed",
            "runtime_zip": f"ac1-ps4-vanilla-runtime-{tag}.zip",
            "runtime_sub": "vanilla",
            "icon": ASSETS_DIR / "icon0_vanilla.png",
            "toml": CONFIG_DIR / "ac1_vanilla.toml",
            "out_pkg": "AC1-PS4-VANILLA-60FPS-COMPLETE.pkg",
            "need_hd": False,
        }
    else:
        cfg = {
            "title_id": "ACRE00002",
            "content_id": "IV0000-ACRE00002_00-AC1REMASTERED000",
            "title": "Assassin's Creed Remastered",
            "runtime_zip": f"ac1-ps4-remastered-runtime-{tag}.zip",
            "runtime_sub": "remastered",
            "icon": ASSETS_DIR / "icon0_remastered.png",
            "toml": CONFIG_DIR / "ac1_remastered.toml",
            "out_pkg": "AC1-PS4-HD-REMASTERED-COMPLETE.pkg",
            "need_hd": True,
        }

    print(f"\n=== Building: {cfg['title']} ({cfg['title_id']}) ===", flush=True)
    rt_dir = ensure_release_asset(cfg["runtime_zip"], cfg["runtime_sub"], repo, tag)
    hd_dir = ensure_release_asset(f"ac1-ps4-hd-textures-pack-{tag}.zip", "hd_world", repo, tag) if (cfg["need_hd"] and not smoke) else None

    stage = WORK_DIR / f"stage_{variant}"
    if stage.exists():
        shutil.rmtree(stage)
    (stage / "sce_sys").mkdir(parents=True, exist_ok=True)

    env = os.environ.copy()
    env["PKG_USE_FILESTREAM"] = "1"
    env["DOTNET_SYSTEM_GLOBALIZATION_INVARIANT"] = "1"

    sfo = stage / "sce_sys/param.sfo"
    subprocess.run([str(pkgtool), "sfo_new", str(sfo)], env=env, check=True, stdout=subprocess.DEVNULL)
    for k, typ, msz, val in (
        ("APP_TYPE", "Integer", "4", "1"),
        ("APP_VER", "Utf8", "8", "01.00"),
        ("ATTRIBUTE", "Integer", "4", "0"),
        ("CATEGORY", "Utf8", "4", "gd"),
        ("CONTENT_ID", "Utf8", "48", cfg["content_id"]),
        ("DOWNLOAD_DATA_SIZE", "Integer", "4", "0"),
        ("SYSTEM_VER", "Integer", "4", "0"),
        ("TITLE", "Utf8", "128", cfg["title"]),
        ("TITLE_ID", "Utf8", "12", cfg["title_id"]),
        ("VERSION", "Utf8", "8", "01.00"),
    ):
        subprocess.run(
            [str(pkgtool), "sfo_setentry", str(sfo), k, "--type", typ, "--maxsize", msz, "--value", val],
            env=env,
            check=True,
            stdout=subprocess.DEVNULL,
        )

    lang_num = "4" if lang == "fr" else "1"
    toml_txt = cfg["toml"].read_text(encoding="utf-8").replace("\r\n", "\n")
    toml_txt = re.sub(r"(?m)^user_language\s*=\s*\d+", f"user_language = {lang_num}", toml_txt)
    toml_out = stage / "ac1.toml"
    toml_out.write_text(toml_txt, encoding="utf-8", newline="\n")

    files: list[tuple[str, str]] = [
        ("eboot.bin", str(rt_dir / "eboot.bin")),
        ("sce_sys/param.sfo", str(sfo)),
        ("sce_sys/about/right.sprx", str(rt_dir / "sce_sys/about/right.sprx")),
        ("sce_sys/icon0.png", str(cfg["icon"])),
        ("ac1.toml", str(toml_out)),
        ("pipeline_list.bin", str(rt_dir / "cache/pipeline_list.bin")),
        ("cache/renut_pipelines.bin", str(rt_dir / "cache/renut_pipelines.bin")),
    ]
    for f in sorted((rt_dir / "sce_module").iterdir()):
        if f.is_file():
            files.append((f"sce_module/{f.name}", str(f)))
    for f in sorted((rt_dir / "mods/subtitles").iterdir()):
        if f.is_file():
            files.append((f"mods/subtitles/{f.name}", str(f)))
    for f in sorted((rt_dir / "mods/textures/ui_ps4").glob("*.dds")):
        files.append((f"mods/textures/ui_ps4/{f.name}", str(f)))
    if hd_dir:
        for f in sorted(hd_dir.rglob("*.dds")):
            files.append((f"mods/textures/hd_world/{f.name}", str(f)))

    if smoke:
        files.append(("game/Videos/FR/Warning_Disclaimer.bik", str(extracted_game / "Videos/FR/Warning_Disclaimer.bik")))
    else:
        for f in sorted(extracted_game.rglob("*")):
            if not f.is_file() or f.name == ".iso_extracted":
                continue
            rel = f.relative_to(extracted_game)
            if "$SystemUpdate" in rel.parts:
                continue
            files.append((f"game/{rel.as_posix()}", str(f)))

    gp4 = stage / "pkg.gp4"
    write_gp4(gp4, cfg["content_id"], files)
    print(f"[PKG] Packaging {len(files)} files via PkgTool.Core...", flush=True)
    t0 = time.monotonic()
    subprocess.run([str(pkgtool), "pkg_build", str(gp4), str(stage)], cwd=str(stage), env=env, check=True)

    built_pkg = stage / f"{cfg['content_id']}.pkg"
    print("[VAL] Verifying PS4 package integrity (pkg_validate --verbose)...", flush=True)
    val = subprocess.run([str(pkgtool), "pkg_validate", "--verbose", str(built_pkg)], env=env, text=True, capture_output=True, check=True)
    ok_cnt = val.stdout.count("[OK]")
    fails = [l for l in val.stdout.splitlines() if "[FAIL]" in l or "[ERROR]" in l]
    if fails or ok_cnt < 28:
        print(val.stdout)
        raise RuntimeError(f"pkg_validate failed: ok={ok_cnt}, fails={fails}")

    OUTPUT_DIR.mkdir(parents=True, exist_ok=True)
    dest_name = f"SMOKE-{cfg['out_pkg']}" if smoke else cfg["out_pkg"]
    final_pkg = OUTPUT_DIR / dest_name
    if final_pkg.exists():
        final_pkg.unlink()
    shutil.move(str(built_pkg), str(final_pkg))
    shutil.rmtree(stage, ignore_errors=True)

    sz = final_pkg.stat().st_size
    sha = sha256_file(final_pkg)
    print(f"\n[SUCCESS] {dest_name} is ready!")
    print(f"  File    : {final_pkg}")
    print(f"  Size    : {sz / (1 << 30):.3f} GB ({sz:,} bytes)")
    print(f"  Check   : {ok_cnt}/{ok_cnt} [OK] | Time: {time.monotonic() - t0:.1f} s")
    print(f"  SHA-256 : {sha}", flush=True)


def main() -> int:
    ap = argparse.ArgumentParser(description="1-Click Standalone PS4 PKG Builder for Assassin's Creed (Vanilla & Remastered)")
    ap.add_argument("--edition", choices=("vanilla", "remastered", "both"), default=None)
    ap.add_argument("--game", default=None, help="Path to Xbox 360 .iso or extracted folder")
    ap.add_argument("--lang", choices=("en", "fr"), default=None, help="Default launch language")
    ap.add_argument("--repo", default=REPO)
    ap.add_argument("--tag", default=RELEASE_TAG)
    ap.add_argument("--smoke-test", action="store_true")
    args = ap.parse_args()

    edition = args.edition
    if not edition:
        print("Which edition do you want to build?")
        print("  [1] Assassin's Creed - Vanilla 60 FPS (ACRE00001, ~6.65 GB)")
        print("  [2] Assassin's Creed Remastered - HD 60 FPS (ACRE00002, ~7.89 GB)")
        print("  [3] Both editions")
        ch = input("Your choice [1/2/3, default 3]: ").strip()
        edition = {"1": "vanilla", "2": "remastered"}.get(ch, "both")

    lang = args.lang
    if not lang:
        print("\nDefault launch language:")
        print("  [1] English (EN voices + menus + subtitles)")
        print("  [2] French  (FR voices + menus + subtitles)")
        lch = input("Your choice [1/2, default 1]: ").strip()
        lang = "fr" if lch == "2" else "en"

    kind, src = find_game_source(args.game)
    extracted = extract_xbox360_iso(src, WORK_DIR / "extracted_game") if kind == "iso" else src
    verify_extracted_game(extracted, lang)

    if platform.system() == "Windows":
        pt_dir = ensure_release_asset(f"pkgtool-win-x64-{args.tag}.zip", "pkgtool-win", args.repo, args.tag)
        pkgtool = pt_dir / "PkgTool.Core.exe"
    else:
        pt_dir = ensure_release_asset(f"pkgtool-linux-x64-{args.tag}.tar.gz", "pkgtool-linux", args.repo, args.tag)
        pkgtool = pt_dir / "PkgTool.Core"
        pkgtool.chmod(pkgtool.stat().st_mode | stat.S_IXUSR | stat.S_IXGRP | stat.S_IXOTH)

    targets = ["vanilla", "remastered"] if edition == "both" else [edition]
    for t in targets:
        build_variant(t, extracted, pkgtool, lang, args.repo, args.tag, args.smoke_test)

    print(f"\nDone! Copy your .pkg file(s) from '{OUTPUT_DIR}' to an exFAT USB drive and install via GoldHEN.")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
