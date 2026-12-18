#!/usr/bin/env python3

# sicos-wallpapers.py - Wallpaper backend for SicOS-Bar
#
# Scans ~/.config/sicos/wallpapers (including nested dirs/symlinks)
# Generates thumbnails and manages current wallpaper via awww.
# Supports querying available outputs, targeting specific outputs or all outputs,
# and choosing image resize modes (fit, crop, stretch, no).

import sys
import os
import json
import subprocess
import re
import hashlib
import random
from pathlib import Path

WALLPAPERS_DIR = Path.home() / ".config/sicos/wallpapers"
CACHE_DIR = Path.home() / ".cache/sicos-wallpaper-thumbs"
VALID_EXTENSIONS = {".jpg", ".jpeg", ".png", ".webp"}

def get_outputs_and_wallpapers():
    """Query currently displayed wallpapers and available outputs via awww query and hyprctl."""
    outputs = []
    output_wallpapers = {}
    current = ""
    try:
        res = subprocess.run(["awww", "query"], capture_output=True, text=True, timeout=2)
        if res.returncode == 0:
            for line in res.stdout.strip().splitlines():
                m = re.match(r"^:?\s*([^:]+):\s*([^,]+),\s*scale:\s*([^,]+),\s*currently displaying:\s*(?:image:\s*)?(.+)$", line)
                if m:
                    out_name, res_str, scale_str, img_path = m.groups()
                    out_name = out_name.strip()
                    img_path = img_path.strip()
                    if out_name not in outputs:
                        outputs.append(out_name)
                    output_wallpapers[out_name] = img_path
                    if not current:
                        current = img_path
    except Exception:
        pass

    # Fallback / supplement with hyprctl monitors if needed
    try:
        h_res = subprocess.run(["hyprctl", "monitors", "-j"], capture_output=True, text=True, timeout=2)
        if h_res.returncode == 0:
            mon_data = json.loads(h_res.stdout)
            for m in mon_data:
                m_name = m.get("name")
                if m_name and m_name not in outputs:
                    outputs.append(m_name)
    except Exception:
        pass

    return outputs, output_wallpapers, current

def get_thumb_path(image_path):
    """Compute deterministic thumbnail path based on sha256 of file path."""
    h = hashlib.sha256(image_path.encode('utf-8')).hexdigest()[:16]
    return str(CACHE_DIR / f"{h}.jpg")

def cmd_list(filter_query=None):
    CACHE_DIR.mkdir(parents=True, exist_ok=True)
    outputs, output_wallpapers, current = get_outputs_and_wallpapers()
    items = []
    folders = set(["All", "Root"])
    
    if WALLPAPERS_DIR.exists():
        for root, dirs, files in os.walk(WALLPAPERS_DIR, followlinks=True):
            for f in files:
                ext = os.path.splitext(f)[1].lower()
                if ext in VALID_EXTENSIONS:
                    full_path = os.path.join(root, f)
                    rel_path = os.path.relpath(full_path, WALLPAPERS_DIR)
                    folder_name = os.path.dirname(rel_path)
                    folder_label = folder_name if folder_name and folder_name != "." else "Root"
                    folders.add(folder_label)
                    
                    if filter_query and filter_query.lower() not in f.lower():
                        continue

                    thumb_path = get_thumb_path(full_path)
                    has_thumb = os.path.exists(thumb_path)
                    
                    items.append({
                        "name": f,
                        "path": full_path,
                        "thumb": thumb_path if has_thumb else full_path,
                        "hasThumb": has_thumb,
                        "folder": folder_label,
                        "isCurrent": (full_path == current)
                    })
    
    # Sort alphabetically by name
    items.sort(key=lambda x: x["name"].lower())
    
    result = {
        "wallpapersDir": str(WALLPAPERS_DIR),
        "current": current,
        "outputs": outputs,
        "outputWallpapers": output_wallpapers,
        "count": len(items),
        "folders": sorted(list(folders)),
        "items": items
    }
    print(json.dumps(result))

def cmd_thumb(image_path):
    if not os.path.exists(image_path):
        return
    CACHE_DIR.mkdir(parents=True, exist_ok=True)
    out_path = get_thumb_path(image_path)
    if os.path.exists(out_path):
        print(out_path)
        return
    
    # Generate 320x180 thumbnail with magick
    try:
        subprocess.run(
            ["magick", image_path, "-thumbnail", "320x180^", "-gravity", "center", "-extent", "320x180", "-quality", "80", out_path],
            check=True,
            capture_output=True,
            timeout=10
        )
        print(out_path)
    except Exception as e:
        sys.stderr.write(f"Error generating thumbnail for {image_path}: {e}\n")

def cmd_batch_thumbs(limit=60):
    """Generate thumbnails for images that don't have one yet, up to limit."""
    CACHE_DIR.mkdir(parents=True, exist_ok=True)
    count = 0
    if WALLPAPERS_DIR.exists():
        for root, dirs, files in os.walk(WALLPAPERS_DIR, followlinks=True):
            for f in files:
                if os.path.splitext(f)[1].lower() in VALID_EXTENSIONS:
                    full_path = os.path.join(root, f)
                    thumb_path = get_thumb_path(full_path)
                    if not os.path.exists(thumb_path):
                        try:
                            subprocess.run(
                                ["magick", full_path, "-thumbnail", "320x180^", "-gravity", "center", "-extent", "320x180", "-quality", "80", thumb_path],
                                check=True,
                                capture_output=True,
                                timeout=10
                            )
                            count += 1
                            if count >= limit:
                                print(f"Generated {count} thumbs")
                                return
                        except Exception:
                            pass
    print(f"Generated {count} thumbs")

def cmd_set(image_path, target_output=None, resize_mode="fit"):
    if not os.path.exists(image_path):
        # Broken symlink or missing file: report instead of exiting silently
        sys.stderr.write(f"Wallpaper file not found or broken symlink: {image_path}\n")
        return False
    
    valid_resizes = {"fit", "crop", "stretch", "no"}
    if resize_mode not in valid_resizes:
        resize_mode = "fit"

    cmd = ["awww", "img"]
    
    # Target output specification (if specified and not "all" or empty)
    if target_output and target_output.lower() not in ("all", "*", ""):
        cmd.extend(["-o", target_output])
        
    cmd.extend([
        "--resize", resize_mode,
        "--transition-type", "grow",
        "--transition-pos", "0,0",
        "--transition-step", "90",
        image_path
    ])
    try:
        res = subprocess.run(cmd, capture_output=True, text=True, timeout=10)
        if res.returncode != 0:
            # Surface awww failures so callers (and the user) can see why nothing changed
            sys.stderr.write(f"awww failed (exit {res.returncode}) for {image_path}: {res.stderr.strip()}\n")
            return False
    except subprocess.TimeoutExpired:
        sys.stderr.write(f"awww timed out applying {image_path}\n")
        return False
    return True

def cmd_delete(image_path):
    """Delete a wallpaper file from the gallery.

    Symlinks are resolved first so the original file is removed together
    with the link; regular files are deleted directly. The cached thumbnail
    (if any) is always purged to avoid stale previews in the UI.

    On success the removed paths are printed as JSON so the gallery UI can
    drop exactly those entries in place (a symlink delete also removes its
    resolved target) without rescanning the whole collection.
    """
    resolved_path = image_path
    try:
        resolved_path = os.path.realpath(image_path)
    except Exception:
        # Unresolvable path: fall back to removing the link/file itself
        resolved_path = image_path

    deleted_paths = []

    # Remove the cached thumbnail for the requested path
    thumb_path = get_thumb_path(image_path)
    try:
        if os.path.exists(thumb_path):
            os.remove(thumb_path)
    except Exception as e:
        sys.stderr.write(f"Could not remove cached thumbnail for {image_path}: {e}\n")

    # Remove the symlink itself (never follows it) so the original stays safe
    if os.path.islink(image_path):
        try:
            os.remove(image_path)
            deleted_paths.append(image_path)
        except Exception as e:
            sys.stderr.write(f"Could not remove symlink {image_path}: {e}\n")

    # Remove the original file. For a regular wallpaper this is the file
    # itself; for a symlink it is the resolved target (link + original).
    # os.path.exists() returns False for broken symlinks, so the broken
    # link itself is removed in the step above.
    if not os.path.islink(image_path) or resolved_path != image_path:
        try:
            if os.path.exists(resolved_path) and not os.path.islink(resolved_path):
                os.remove(resolved_path)
                # Report the path exactly as the gallery listed it
                # (image_path), not the resolved target. The UI matches grid
                # rows by model.path, which is the walked path handed to
                # --delete. When a parent directory is a symlink (e.g.
                # wallpaperdownloader/ -> Insync/Google Drive), realpath
                # differs from the walked path; reporting the realpath left
                # the card on screen after a successful delete, forcing a
                # second attempt (which hit "file not found" and fell back
                # to a full rescan) before the card disappeared.
                if image_path not in deleted_paths:
                    deleted_paths.append(image_path)
        except Exception as e:
            sys.stderr.write(f"Could not remove resolved file {resolved_path}: {e}\n")

    if not deleted_paths and not os.path.islink(image_path):
        # Nothing was removed: the file may be missing or already gone
        sys.stderr.write(f"Wallpaper file not found: {image_path}\n")
        return False

    # Report the removed paths so the UI can update the grid in place
    if deleted_paths:
        print(json.dumps({"deleted": deleted_paths}))

    return True

def cmd_random(target_output=None, resize_mode="stretch"):
    CACHE_DIR.mkdir(parents=True, exist_ok=True)
    candidates = []
    if WALLPAPERS_DIR.exists():
        for root, dirs, files in os.walk(WALLPAPERS_DIR, followlinks=True):
            for f in files:
                if os.path.splitext(f)[1].lower() in VALID_EXTENSIONS:
                    full_path = os.path.join(root, f)
                    # Skip broken symlinks so a dead pick never fails silently
                    if os.path.exists(full_path):
                        candidates.append(full_path)
    if not candidates:
        return

    # When targeting every output, apply a different random wallpaper to each
    # monitor; a single shared image would defeat the purpose of randomness
    if target_output and target_output.lower() not in ("all", "*", ""):
        outputs = [target_output]
    else:
        outputs, _, _ = get_outputs_and_wallpapers()
        if not outputs:
            outputs = [None]

    picked = {}
    pool = candidates[:]
    for out in outputs:
        if not pool:
            # Reuse the pool (reshuffled) when there are fewer candidates than outputs
            pool = candidates[:]
        pick = random.choice(pool)
        pool.remove(pick)
        # Keep applying to the remaining monitors even if one output fails
        if cmd_set(pick, target_output=out, resize_mode=resize_mode):
            picked[out if out else "all"] = pick

    # Report what was applied where, as JSON, so the UI can refresh its indicators
    if picked:
        print(json.dumps(picked))

if __name__ == "__main__":
    import argparse
    parser = argparse.ArgumentParser(description="SicOS wallpaper manager backend")
    parser.add_argument("--list", action="store_true", help="List wallpapers and outputs")
    parser.add_argument("--thumb", type=str, help="Generate thumbnail for single image")
    parser.add_argument("--batch-thumbs", type=int, nargs="?", const=60, help="Batch generate thumbnails")
    parser.add_argument("--set", type=str, help="Set wallpaper image path")
    parser.add_argument("--delete", type=str, help="Delete wallpaper image path (resolves symlinks, removes cached thumb)")
    parser.add_argument("--random", action="store_true", help="Pick and set random wallpaper")
    parser.add_argument("-o", "--output", type=str, default=None, help="Target output (e.g. eDP-1, DP-1, or 'all')")
    parser.add_argument("-r", "--resize", type=str, default="stretch", help="Resize mode (fit, crop, stretch, no)")
    parser.add_argument("query", nargs="?", default=None, help="Optional search query filter for --list")

    args = parser.parse_args()

    if args.set:
        if not cmd_set(args.set, target_output=args.output, resize_mode=args.resize):
            sys.exit(1)
    elif args.delete:
        if not cmd_delete(args.delete):
            sys.exit(1)
    elif args.random:
        cmd_random(target_output=args.output, resize_mode=args.resize)
    elif args.thumb:
        cmd_thumb(args.thumb)
    elif args.batch_thumbs is not None:
        cmd_batch_thumbs(args.batch_thumbs)
    elif args.list:
        cmd_list(args.query)
    else:
        cmd_list(args.query)
