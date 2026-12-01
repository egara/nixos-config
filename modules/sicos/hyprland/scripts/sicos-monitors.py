#!/usr/bin/env python3

# sicos-monitors.py - Monitor and Kanshi profile manager backend for SicOS-Bar
#
# Usage:
#   sicos-monitors.py --status
#   sicos-monitors.py --toggle <MONITOR_NAME>
#   sicos-monitors.py --set <MONITOR_NAME> <enable|disable>
#   sicos-monitors.py --display-mode <clone|extend>

import sys
import os
import json
import subprocess
import re
import socket
import time
from pathlib import Path

KANSHI_REPO_CONFIG = Path.home() / "Zero/nixos-config/home-manager/desktop/hyprland/programs/kanshi/config"
KANSHI_MODULE_CONFIG = Path.home() / "Zero/nixos-config/modules/sicos/hyprland/config-files/kanshi/config"
KANSHI_LOCAL_CONFIG = Path.home() / ".config/kanshi/config"


def sync_local_kanshi_config():
    """Ensure ~/.config/kanshi/config points directly to the repository config if it points to /nix/store."""
    try:
        if KANSHI_LOCAL_CONFIG.is_symlink():
            target = str(KANSHI_LOCAL_CONFIG.resolve())
            if "/nix/store/" in target:
                KANSHI_LOCAL_CONFIG.unlink()
                KANSHI_LOCAL_CONFIG.symlink_to(KANSHI_REPO_CONFIG)
        elif not KANSHI_LOCAL_CONFIG.exists():
            KANSHI_LOCAL_CONFIG.parent.mkdir(parents=True, exist_ok=True)
            KANSHI_LOCAL_CONFIG.symlink_to(KANSHI_REPO_CONFIG)
    except Exception as e:
        sys.stderr.write(f"Warning: Could not sync local Kanshi config symlink: {e}\n")


def is_kanshi_available():
    """Check if Kanshi is installed and if configuration files exist."""
    # Check binary
    kanshi_bin = subprocess.run(["which", "kanshi"], capture_output=True, text=True)
    has_bin = (kanshi_bin.returncode == 0)

    # Check config
    has_config = (
        KANSHI_LOCAL_CONFIG.exists()
        or KANSHI_REPO_CONFIG.exists()
        or KANSHI_MODULE_CONFIG.exists()
    )

    # Check daemon running
    pgrep = subprocess.run(["pgrep", "-x", "kanshi"], capture_output=True)
    is_running = (pgrep.returncode == 0)

    return {
        "installed": has_bin,
        "config_exists": has_config,
        "running": is_running,
        "enabled": (has_bin and has_config)
    }


def get_hyprland_monitors():
    """Fetch all monitors from hyprctl monitors all -j (including inactive/disabled)."""
    try:
        res = subprocess.run(["hyprctl", "monitors", "all", "-j"], capture_output=True, text=True, check=True)
        return json.loads(res.stdout)
    except Exception:
        # Fallback to active monitors if 'all' fails
        try:
            res = subprocess.run(["hyprctl", "monitors", "-j"], capture_output=True, text=True, check=True)
            return json.loads(res.stdout)
        except Exception:
            return []


def get_kanshi_config_file():
    """Get the active writable Kanshi config file."""
    for p in [KANSHI_REPO_CONFIG, KANSHI_LOCAL_CONFIG, KANSHI_MODULE_CONFIG]:
        if p.exists() and os.access(p, os.R_OK):
            return p
    return None


def parse_kanshi_profiles():
    """Parse profiles from Kanshi config for the current host and all hosts."""
    cfg_file = get_kanshi_config_file()
    if not cfg_file:
        return {}

    hostname = socket.gethostname().lower()
    profiles = {}
    current_profile = None

    try:
        with open(cfg_file, "r", encoding="utf-8") as f:
            for line in f:
                stripped = line.strip()
                if not stripped or stripped.startswith("#"):
                    continue

                if stripped.startswith("profile ") and stripped.endswith("{"):
                    prof_name = stripped.split()[1]
                    current_profile = prof_name
                    profiles[current_profile] = {
                        "name": prof_name,
                        "matches_host": (hostname in prof_name.lower()),
                        "outputs": []
                    }
                elif stripped == "}":
                    current_profile = None
                elif current_profile and stripped.startswith("output "):
                    # output "criteria" status [mode WxH] [position X,Y] [scale S]
                    rest = stripped[7:].strip()
                    criteria = None
                    if rest.startswith('"'):
                        end_idx = rest.find('"', 1)
                        if end_idx != -1:
                            criteria = rest[1:end_idx]
                            rest = rest[end_idx + 1:].strip()
                    elif rest.startswith("'"):
                        end_idx = rest.find("'", 1)
                        if end_idx != -1:
                            criteria = rest[1:end_idx]
                            rest = rest[end_idx + 1:].strip()
                    else:
                        parts = rest.split(None, 1)
                        criteria = parts[0]
                        rest = parts[1] if len(parts) > 1 else ""

                    status = "enable" if "enable" in rest.split() else ("disable" if "disable" in rest.split() else "enable")

                    mode_match = re.search(r'mode\s+([0-9x@.]+)', rest)
                    mode = mode_match.group(1) if mode_match else ""

                    scale_match = re.search(r'scale\s+([0-9.]+)', rest)
                    scale = float(scale_match.group(1)) if scale_match else 1.0

                    pos_match = re.search(r'position\s+([0-9,-]+)', rest)
                    position = pos_match.group(1) if pos_match else "0,0"

                    profiles[current_profile]["outputs"].append({
                        "criteria": criteria,
                        "status": status,
                        "mode": mode,
                        "scale": scale,
                        "position": position,
                        "raw": stripped
                    })
    except Exception as e:
        sys.stderr.write(f"Error parsing Kanshi profiles: {e}\n")

    return profiles


def match_criteria(criteria, mon):
    """Check if criteria string matches monitor details."""
    if not criteria or not mon:
        return False

    clean_criteria = re.sub(r'(\s+Unknown|\*)+$', '', criteria, flags=re.IGNORECASE).strip()
    mon_name = mon.get("name", "")
    mon_desc = mon.get("description", "")
    clean_desc = re.sub(r'(\s+Unknown|\*)+$', '', mon_desc, flags=re.IGNORECASE).strip()
    make_model = f"{mon.get('make', '')} {mon.get('model', '')}".strip()

    if criteria == mon_name or clean_criteria == mon_name:
        return True
    if clean_criteria and clean_desc and (clean_criteria == clean_desc):
        return True
    if clean_criteria and clean_desc and len(clean_criteria) >= 3 and len(clean_desc) >= 3:
        if clean_criteria in clean_desc or clean_desc in clean_criteria:
            return True
    if make_model and (clean_criteria in make_model or make_model in clean_criteria):
        return True

    return False


def get_monitor_criteria(m, monitors=None):
    """Determine best Kanshi output criteria string for a monitor."""
    desc = m.get("description", "").strip()
    if not desc:
        return m.get("name") or "unknown"
    # Identical panels share the same description, so a description criteria cannot tell
    # them apart and the connector name (DP-1, HDMI-A-1...) must be used instead
    if monitors is not None:
        same_desc = [o for o in monitors if o.get("description", "").strip() == desc]
        if len(same_desc) > 1:
            return m.get("name") or desc
    if desc.startswith("BOE ") and not desc.endswith("Unknown"):
        return desc + " Unknown"
    return desc


def upsert_profile_block(path, profile_name, block_str, monitors=None):
    """Append a profile block to a Kanshi config file, replacing in place an existing block with the same name."""
    try:
        lines = path.read_text(encoding="utf-8").splitlines(keepends=True)
    except Exception:
        return False

    start = None
    for i, line in enumerate(lines):
        stripped = line.strip()
        parts = stripped.split()
        if len(parts) >= 2 and parts[0] == "profile" and parts[1] == profile_name and stripped.endswith("{"):
            start = i
            break

    if start is not None:
        # The auto-generated profile belongs to this script, so refreshing its block in place is safe
        end = None
        for j in range(start + 1, len(lines)):
            if lines[j].strip() == "}":
                end = j
                break
        if end is None:
            return False
        # Consume the auto-generation comment above the block to avoid duplicating it
        while start > 0 and lines[start - 1].strip().startswith("# Auto-generated"):
            start -= 1
        lines[start:end + 1] = block_str.splitlines(keepends=True)
    else:
        # Kanshi applies the first profile whose outputs all match the connected heads, so
        # the block must be declared before any subset profile (e.g. a single-screen one)
        # that would otherwise shadow it
        insert_at = len(lines)
        if monitors:
            insert_at = find_profile_insert_index(lines, monitors)
        lines = lines[:insert_at] + [block_str] + lines[insert_at:]

    try:
        path.write_text("".join(lines), encoding="utf-8")
        return True
    except Exception:
        return False


def find_profile_insert_index(lines, monitors):
    """Find the line index where a new profile block must be inserted to not be shadowed.

    Kanshi applies the first profile in file order whose outputs all match the connected
    heads. A profile whose outputs all match the current layout (a subset of it) would be
    picked first, so the new block must be inserted before the first such profile.
    """
    block_start = None
    for i, line in enumerate(lines):
        stripped = line.strip()
        if block_start is None:
            if stripped.startswith("profile ") and stripped.endswith("{"):
                block_start = i
        elif stripped == "}":
            if profile_block_shadows(lines, block_start, i, monitors):
                return block_start
            block_start = None
    return len(lines)


def profile_block_shadows(lines, start, end, monitors):
    """Check whether every output line of a profile block matches a currently connected monitor."""
    has_output = False
    for line in lines[start + 1: end]:
        stripped = line.strip()
        if not stripped.startswith("output "):
            continue
        has_output = True
        rest = stripped[7:].strip()
        if rest.startswith('"'):
            end_idx = rest.find('"', 1)
            criteria = rest[1:end_idx] if end_idx != -1 else None
        elif rest.startswith("'"):
            end_idx = rest.find("'", 1)
            criteria = rest[1:end_idx] if end_idx != -1 else None
        else:
            parts = rest.split(None, 1)
            criteria = parts[0]
        if not any(match_criteria(criteria, m) for m in monitors):
            return False
    return has_output


def ensure_default_kanshi_profile(monitors):
    """Create (or refresh) the auto-generated Kanshi profile capturing the current layout."""
    sync_local_kanshi_config()
    hostname = socket.gethostname().lower()
    profile_name = f"default-{hostname}"

    # Generate profile block
    lines = [f"\n# Auto-generated default profile for {hostname}\n", f"profile {profile_name} {{\n"]
    for m in monitors:
        crit = get_monitor_criteria(m, monitors)
        is_disabled = m.get("disabled", False)
        if is_disabled:
            lines.append(f'  output "{crit}" disable\n')
        else:
            w = m.get("width") or 1920
            h = m.get("height") or 1080
            x = m.get("x") or 0
            y = m.get("y") or 0
            scale = m.get("scale") or 1.0
            scale_str = f"{scale:.6f}".rstrip("0").rstrip(".")
            lines.append(f'  output "{crit}" enable mode {w}x{h} position {x},{y} scale {scale_str}\n')
    lines.append("}\n")
    block_str = "".join(lines)

    # Upsert into all accessible Kanshi config files
    written = set()
    for p in [KANSHI_REPO_CONFIG, KANSHI_LOCAL_CONFIG, KANSHI_MODULE_CONFIG]:
        try:
            resolved = str(p.resolve())
        except Exception:
            resolved = str(p)
        # ~/.config/kanshi/config usually symlinks to the repo file: writing both paths
        # would append the same profile block twice
        if resolved in written:
            continue
        written.add(resolved)
        try:
            if p.exists() and os.access(p, os.W_OK):
                upsert_profile_block(p, profile_name, block_str, monitors)
            elif not p.exists():
                p.parent.mkdir(parents=True, exist_ok=True)
                p.write_text(block_str, encoding="utf-8")
        except Exception:
            pass

    reload_kanshi()
    return profile_name


def profile_covers_layout(prof, monitors):
    """Check whether a profile declares output rules for exactly the connected monitors.

    Status, mode, scale and positions may differ (they are edited in place when the layout
    changes); the set of monitors is what identifies the profile for a layout.
    """
    outputs = prof["outputs"]
    if not outputs:
        return False

    # 1:1 correspondence: every connected monitor must be matched by exactly one output
    # line and every line must match at most one monitor, so identical panels described
    # by a shared description criteria are rejected
    for o in outputs:
        matched_mons = [m for m in monitors if match_criteria(o["criteria"], m)]
        if len(matched_mons) > 1:
            return False

    for m in monitors:
        matched_outputs = [o for o in outputs if match_criteria(o["criteria"], m)]
        if len(matched_outputs) != 1:
            return False

    # Enabled outputs referencing absent monitors mean the profile expects other hardware
    for o in outputs:
        if o["status"] == "enable" and not any(match_criteria(o["criteria"], m) for m in monitors):
            return False

    return True


def get_or_create_active_profile(profiles, monitors):
    """Get the profile covering the current layout, or persist the layout as a new profile."""
    # Only a profile covering every connected monitor may be edited in place; looser
    # matches would pollute profiles belonging to other layouts (e.g. the undocked one)
    covering = [p for p in profiles.values() if profile_covers_layout(p, monitors)]
    if covering:
        # Kanshi picks the first matching profile, so keep the file order here too
        host_matched = [p for p in covering if p["matches_host"]]
        chosen = (host_matched or covering)[0]
        return chosen["name"], profiles

    # No existing profile represents this layout, so persist it as a new profile
    new_profile_name = ensure_default_kanshi_profile(monitors)
    updated_profiles = parse_kanshi_profiles()
    return new_profile_name, updated_profiles


def reload_kanshi():
    """Reload Kanshi daemon if active, restarting it when its IPC socket is unresponsive."""
    try:
        pgrep = subprocess.run(["pgrep", "-x", "kanshi"], capture_output=True)
        if pgrep.returncode == 0:
            res = subprocess.run(["kanshictl", "reload"], capture_output=True)
            if res.returncode == 0:
                return True
            # Kanshi is running but its IPC socket is not accepting connections (stale socket).
            # Restarting the daemon re-applies the active profile and rebuilds the socket.
            sys.stderr.write("Warning: kanshictl reload failed, restarting kanshi daemon\n")
            subprocess.run(["pkill", "-x", "kanshi"], capture_output=True)
            time.sleep(0.3)
            subprocess.Popen(
                ["kanshi"],
                stdout=subprocess.DEVNULL,
                stderr=subprocess.DEVNULL,
                start_new_session=True
            )
            return True

        systemctl = subprocess.run(["systemctl", "--user", "is-active", "--quiet", "kanshi.service"])
        if systemctl.returncode == 0:
            subprocess.run(["systemctl", "--user", "reload", "kanshi.service"], capture_output=True)
            return True
    except Exception:
        pass
    return False


def get_status():
    """Generate comprehensive JSON status for QuickShell."""
    # The symlink may have been restored to the read-only Nix store by a rebuild,
    # so make sure kanshi reads the repo config before inspecting anything
    sync_local_kanshi_config()
    kanshi_info = is_kanshi_available()
    monitors_raw = get_hyprland_monitors()
    profiles = parse_kanshi_profiles() if kanshi_info["enabled"] else {}
    if kanshi_info["enabled"]:
        # Same detection as the persistence path, so the UI shows the profile that is
        # really going to be edited and unknown layouts get persisted on inspection
        active_profile, profiles = get_or_create_active_profile(profiles, monitors_raw)
    else:
        active_profile = ""

    host_profiles_list = [p["name"] for p in profiles.values() if p["matches_host"]]
    if not host_profiles_list and profiles:
        host_profiles_list = list(profiles.keys())

    monitors_processed = []
    for m in monitors_raw:
        is_disabled = m.get("disabled", False)

        # Check if Kanshi profile has rules for this monitor
        kanshi_status = "unknown"
        if active_profile and active_profile in profiles:
            for out in profiles[active_profile]["outputs"]:
                if match_criteria(out["criteria"], m):
                    kanshi_status = out["status"]
                    break

        monitors_processed.append({
            "id": m.get("id"),
            "name": m.get("name"),
            "description": m.get("description", ""),
            "make": m.get("make", ""),
            "model": m.get("model", ""),
            "enabled": not is_disabled,
            "width": m.get("width", 0),
            "height": m.get("height", 0),
            "refreshRate": round(m.get("refreshRate", 0), 1),
            "scale": round(m.get("scale", 1.0), 3),
            "x": m.get("x", 0),
            "y": m.get("y", 0),
            "focused": m.get("focused", False),
            "kanshi_status": kanshi_status,
            "availableModes": m.get("availableModes", [])
        })

    result = {
        "kanshi_enabled": kanshi_info["enabled"],
        "kanshi_running": kanshi_info["running"],
        "active_profile": active_profile,
        "profiles": host_profiles_list,
        "monitors": monitors_processed,
        "hostname": socket.gethostname()
    }
    print(json.dumps(result, indent=2))
    return result


def get_max_available_mode(modes):
    """Find the highest resolution and refresh rate mode from a list of available modes."""
    if not modes:
        return ""
    def parse_mode_tuple(m_str):
        clean = re.sub(r'Hz$', '', m_str.strip(), flags=re.IGNORECASE)
        match = re.match(r'^(\d+)x(\d+)(?:@([\d.]+))?$', clean)
        if match:
            w, h = int(match.group(1)), int(match.group(2))
            r = float(match.group(3)) if match.group(3) else 60.0
            return (w * h, w, h, r, clean)
        return (0, 0, 0, 0.0, clean)
    best_mode = max(modes, key=parse_mode_tuple)
    return parse_mode_tuple(best_mode)[4]


def resolve_monitor_defaults(profiles, target_mon):
    """Search all profiles for this machine to find configured mode, scale, and position, falling back to max resolution and scale 1.0."""
    hostname = socket.gethostname().lower()
    default_mode = ""
    default_scale = None
    default_pos = None

    # First search matching host profiles
    host_profs = [p for p in profiles.values() if p.get("matches_host")]
    if not host_profs:
        host_profs = list(profiles.values())

    for prof in host_profs:
        for out in prof["outputs"]:
            if match_criteria(out["criteria"], target_mon):
                if out.get("mode") and not default_mode:
                    default_mode = out["mode"]
                if out.get("scale") and default_scale is None:
                    default_scale = out["scale"]
                if out.get("position") and out["position"] != "0,0" and default_pos is None:
                    default_pos = out["position"]

    # Fallback to maximum supported mode if no mode configured
    if not default_mode:
        avail = target_mon.get("availableModes", [])
        if avail:
            default_mode = get_max_available_mode(avail)

    # Fallback scale to 1.0 if not specified
    if default_scale is None:
        default_scale = 1.0

    return {
        "mode": default_mode,
        "scale": default_scale,
        "position": default_pos
    }


def calculate_non_overlapping_position(active_monitors, target_mon, fallback_pos=None):
    """Calculate an adjacent, non-overlapping (X, Y) coordinate next to existing active monitors."""
    if fallback_pos and fallback_pos != "0,0":
        try:
            fx, fy = map(int, fallback_pos.replace("x", ",").split(","))
            return fx, fy
        except Exception:
            pass

    if not active_monitors:
        return 0, 0

    # Place to the right of the rightmost monitor: X = max(X_i + Width_i / Scale_i)
    max_right = 0
    for m in active_monitors:
        mx = m.get("x", 0)
        mw = m.get("width") or 1920
        mscale = m.get("scale") or 1.0
        effective_w = int(round(mw / mscale))
        right_edge = mx + effective_w
        if right_edge > max_right:
            max_right = right_edge

    return max_right, 0


def layouts_overlap(monitors):
    """Check whether any two active monitors share screen space (cloned layout)."""
    boxes = []
    for m in monitors:
        scale = m.get("scale") or 1.0
        w = (m.get("width") or 1920) / scale
        h = (m.get("height") or 1080) / scale
        boxes.append((m.get("x", 0), m.get("y", 0), w, h))

    for i in range(len(boxes)):
        for j in range(i + 1, len(boxes)):
            ax, ay, aw, ah = boxes[i]
            bx, by, bw, bh = boxes[j]
            if ax < bx + bw and bx < ax + aw and ay < by + bh and by < ay + ah:
                return True
    return False


def rename_kanshi_profile(old_name, new_name):
    """Rename a Kanshi profile in every writable config file and reload the daemon.

    Kanshi itself matches profiles by output criteria, so renaming is a safe live
    operation that never changes the applied layout.
    """
    sync_local_kanshi_config()
    old_name = old_name.strip()
    new_name = new_name.strip()

    if not new_name or not re.fullmatch(r'[A-Za-z0-9_-]+', new_name):
        sys.stderr.write("Error: Invalid profile name. Use only letters, digits, dashes or underscores.\n")
        sys.exit(1)

    profiles = parse_kanshi_profiles()
    if new_name == old_name:
        print(f"Profile '{old_name}' name unchanged.")
        return
    if old_name not in profiles:
        sys.stderr.write(f"Error: Profile '{old_name}' not found.\n")
        sys.exit(1)
    if new_name in profiles:
        sys.stderr.write(f"Error: Profile '{new_name}' already exists.\n")
        sys.exit(1)

    renamed = False
    written = set()
    for p in [KANSHI_REPO_CONFIG, KANSHI_LOCAL_CONFIG, KANSHI_MODULE_CONFIG]:
        try:
            resolved = str(p.resolve())
        except Exception:
            resolved = str(p)
        # ~/.config/kanshi/config usually symlinks to the repo file: writing both paths
        # would rename the same profile twice
        if resolved in written:
            continue
        written.add(resolved)

        if not p.exists() or not os.access(p, os.W_OK):
            continue

        try:
            lines = p.read_text(encoding="utf-8").splitlines(keepends=True)
        except Exception:
            continue

        changed = False
        for i, line in enumerate(lines):
            stripped = line.strip()
            # Commented profiles keep their name: they are disabled history the user
            # may re-enable later and must not be silently renamed
            if stripped.startswith("#"):
                continue
            parts = stripped.split()
            if len(parts) >= 2 and parts[0] == "profile" and parts[1] == old_name and stripped.endswith("{"):
                lines[i] = line.replace(f"profile {old_name}", f"profile {new_name}", 1)
                changed = True

        if changed:
            try:
                p.write_text("".join(lines), encoding="utf-8")
                renamed = True
            except Exception:
                pass

    if not renamed:
        sys.stderr.write(f"Error: Could not rename profile '{old_name}'.\n")
        sys.exit(1)

    reload_kanshi()
    print(f"Profile '{old_name}' renamed to '{new_name}' successfully.")


def update_kanshi_output_status(config_path, active_profile, monitor_name, new_status, new_pos_str=None, new_mode_str=None, new_scale_val=None):
    """Update enable/disable status for monitor in target Kanshi config file with correct position and mode."""
    if not config_path.exists() or not os.access(config_path, os.W_OK):
        return False

    monitors = get_hyprland_monitors()
    target_mon = next((m for m in monitors if m.get("name") == monitor_name), {})

    try:
        with open(config_path, "r", encoding="utf-8") as f:
            lines = f.readlines()
    except Exception:
        return False

    updated = False
    new_lines = []
    in_profile = False

    for line in lines:
        stripped = line.strip()
        if stripped.startswith("profile "):
            pname = stripped.split()[1]
            in_profile = (pname == active_profile)
        elif stripped == "}":
            in_profile = False
        elif in_profile and stripped.startswith("output "):
            criteria = None
            rest = stripped[7:].strip()
            if rest.startswith('"'):
                end_idx = rest.find('"', 1)
                if end_idx != -1:
                    criteria = rest[1:end_idx]
            elif rest.startswith("'"):
                end_idx = rest.find("'", 1)
                if end_idx != -1:
                    criteria = rest[1:end_idx]
            else:
                criteria = rest.split()[0]

            if match_criteria(criteria, target_mon):
                # Preserve existing mode/position/scale; only toggle the status flag
                if new_status == "disable":
                    if re.search(r'\benable\b', line):
                        line = re.sub(r'\benable\b', 'disable', line, count=1)
                        updated = True
                elif new_status == "enable":
                    if re.search(r'\bdisable\b', line):
                        line = re.sub(r'\bdisable\b', 'enable', line, count=1)
                        updated = True

        new_lines.append(line)

    if updated:
        try:
            with open(config_path, "w", encoding="utf-8") as f:
                f.writelines(new_lines)
            return True
        except Exception:
            return False

    return False


def resolve_non_overlapping_position(active_monitors, target_mon, fallback_pos=None):
    """Use the fallback position only when it does not collide with currently active monitors; otherwise compute an adjacent one."""
    pos_x, pos_y = calculate_non_overlapping_position(active_monitors, target_mon, fallback_pos)

    scale = target_mon.get("scale") or 1.0
    width = (target_mon.get("width") or 1920) / scale
    height = (target_mon.get("height") or 1080) / scale

    for other in active_monitors:
        o_scale = other.get("scale") or 1.0
        o_w = (other.get("width") or 1920) / o_scale
        o_h = (other.get("height") or 1080) / o_scale
        o_x, o_y = other.get("x", 0), other.get("y", 0)
        if pos_x < o_x + o_w and o_x < pos_x + width and pos_y < o_y + o_h and o_y < pos_y + height:
            return calculate_non_overlapping_position(active_monitors, target_mon)

    return pos_x, pos_y


def set_monitor_status(monitor_name, target_status):
    """Enable or disable monitor live in Hyprland and persist in Kanshi config with auto-positioning."""
    sync_local_kanshi_config()
    monitors = get_hyprland_monitors()
    target_mon = next((m for m in monitors if m.get("name") == monitor_name), None)

    if not target_mon:
        sys.stderr.write(f"Error: Monitor '{monitor_name}' not found.\n")
        sys.exit(1)

    profiles = parse_kanshi_profiles()
    active_profile, profiles = get_or_create_active_profile(profiles, monitors)

    if target_status == "disable":
        if active_profile:
            for p in [KANSHI_REPO_CONFIG, KANSHI_LOCAL_CONFIG, KANSHI_MODULE_CONFIG]:
                update_kanshi_output_status(p, active_profile, monitor_name, "disable")

        cmd = f'hl.monitor({{ output = "{monitor_name}", mode = "disable" }})'
        subprocess.run(["hyprctl", "eval", cmd], capture_output=True, text=True)
    else:
        # Resolving non-overlapping position & defaults
        defaults = resolve_monitor_defaults(profiles, target_mon)
        active_monitors = [m for m in monitors if not m.get("disabled", False) and m.get("name") != monitor_name]

        pos_x, pos_y = resolve_non_overlapping_position(active_monitors, target_mon, defaults.get("position"))

        width = target_mon.get("width") or 1920
        height = target_mon.get("height") or 1080
        rate = target_mon.get("refreshRate") or 60
        mode_str = defaults.get("mode") or f"{width}x{height}@{rate}"
        scale_val = defaults.get("scale") if defaults.get("scale") is not None else (target_mon.get("scale") or 1.0)

        # 1. Update Kanshi files (status flip plus the recomputed collision-free position)
        if active_profile:
            for p in [KANSHI_REPO_CONFIG, KANSHI_LOCAL_CONFIG, KANSHI_MODULE_CONFIG]:
                update_kanshi_output_status(p, active_profile, monitor_name, "enable")
                update_kanshi_output_position(p, active_profile, monitor_name, pos_x, pos_y)

        # 2. Apply live state in Hyprland
        cmd = f'hl.monitor({{ output = "{monitor_name}", mode = "{mode_str}", position = "{pos_x}x{pos_y}", scale = {scale_val} }})'
        res = subprocess.run(["hyprctl", "eval", cmd], capture_output=True, text=True)
        if res.returncode != 0:
            cmd2 = f'hl.monitor({{ output = "{monitor_name}", mode = "preferred", position = "{pos_x}x{pos_y}", scale = {scale_val} }})'
            subprocess.run(["hyprctl", "eval", cmd2], capture_output=True, text=True)

    reload_kanshi()
    time.sleep(0.1)
    print(f"Monitor '{monitor_name}' set to {target_status} successfully.")


def toggle_monitor(monitor_name):
    """Toggle monitor enabled/disabled state."""
    monitors = get_hyprland_monitors()
    target_mon = next((m for m in monitors if m.get("name") == monitor_name), None)

    if not target_mon:
        sys.stderr.write(f"Error: Monitor '{monitor_name}' not found.\n")
        sys.exit(1)

    is_disabled = target_mon.get("disabled", False)
    new_status = "enable" if is_disabled else "disable"
    set_monitor_status(monitor_name, new_status)


def update_kanshi_output_mode(config_path, active_profile, monitor_name, new_mode):
    """Update mode (resolution) for monitor in target Kanshi config file."""
    if not config_path.exists() or not os.access(config_path, os.W_OK):
        return False

    monitors = get_hyprland_monitors()
    target_mon = next((m for m in monitors if m.get("name") == monitor_name), {})

    try:
        with open(config_path, "r", encoding="utf-8") as f:
            lines = f.readlines()
    except Exception:
        return False

    updated = False
    new_lines = []
    in_profile = False

    for line in lines:
        stripped = line.strip()
        if stripped.startswith("profile "):
            pname = stripped.split()[1]
            in_profile = (pname == active_profile)
        elif stripped == "}":
            in_profile = False
        elif in_profile and stripped.startswith("output "):
            criteria = None
            rest = stripped[7:].strip()
            if rest.startswith('"'):
                end_idx = rest.find('"', 1)
                if end_idx != -1:
                    criteria = rest[1:end_idx]
            elif rest.startswith("'"):
                end_idx = rest.find("'", 1)
                if end_idx != -1:
                    criteria = rest[1:end_idx]
            else:
                criteria = rest.split()[0]

            if match_criteria(criteria, target_mon):
                clean_mode = re.sub(r'Hz$', '', new_mode.strip(), flags=re.IGNORECASE)
                m_match = re.match(r'^(\d+x\d+)(?:@([\d.]+))?$', clean_mode)
                if m_match:
                    res_part, rate_part = m_match.group(1), m_match.group(2)
                    if rate_part:
                        rf = float(rate_part)
                        rate_str = f"{rf:.2f}" if rf % 1 else f"{int(rf)}"
                        clean_mode = f"{res_part}@{rate_str}"
                    else:
                        clean_mode = res_part

                if "mode " in line:
                    line = re.sub(r'(mode\s+)[0-9a-zA-Z@.]+', r'\g<1>' + clean_mode, line)
                    updated = True
                elif "enable" in line:
                    line = line.replace("enable", f"enable mode {clean_mode}", 1)
                    updated = True

        new_lines.append(line)

    if updated:
        try:
            with open(config_path, "w", encoding="utf-8") as f:
                f.writelines(new_lines)
            return True
        except Exception:
            return False

    return False


def update_kanshi_output_position(config_path, active_profile, monitor_name, new_x, new_y):
    """Update position for monitor in target Kanshi config file."""
    if not config_path.exists() or not os.access(config_path, os.W_OK):
        return False

    monitors = get_hyprland_monitors()
    target_mon = next((m for m in monitors if m.get("name") == monitor_name), {})

    try:
        with open(config_path, "r", encoding="utf-8") as f:
            lines = f.readlines()
    except Exception:
        return False

    updated = False
    new_lines = []
    in_profile = False
    pos_str = f"{new_x},{new_y}"

    for line in lines:
        stripped = line.strip()
        if stripped.startswith("profile "):
            pname = stripped.split()[1]
            in_profile = (pname == active_profile)
        elif stripped == "}":
            in_profile = False
        elif in_profile and stripped.startswith("output "):
            criteria = None
            rest = stripped[7:].strip()
            if rest.startswith('"'):
                end_idx = rest.find('"', 1)
                if end_idx != -1:
                    criteria = rest[1:end_idx]
            elif rest.startswith("'"):
                end_idx = rest.find("'", 1)
                if end_idx != -1:
                    criteria = rest[1:end_idx]
            else:
                criteria = rest.split()[0]

            if match_criteria(criteria, target_mon):
                if "position " in line:
                    line = re.sub(r'(position\s+)[0-9,-]+', r'\g<1>' + pos_str, line)
                    updated = True
                else:
                    # Append position before scale or at end
                    if "scale " in line:
                        line = line.replace("scale ", f"position {pos_str} scale ", 1)
                    else:
                        line = line.rstrip() + f" position {pos_str}\n"
                    updated = True

        new_lines.append(line)

    if updated:
        try:
            with open(config_path, "w", encoding="utf-8") as f:
                f.writelines(new_lines)
            return True
        except Exception:
            return False

    return False


def set_monitor_position(monitor_name, pos_x, pos_y):
    """Set monitor position live and in Kanshi."""
    sync_local_kanshi_config()
    monitors = get_hyprland_monitors()
    target_mon = next((m for m in monitors if m.get("name") == monitor_name), None)

    if not target_mon:
        sys.stderr.write(f"Error: Monitor '{monitor_name}' not found.\n")
        sys.exit(1)

    profiles = parse_kanshi_profiles()
    active_profile, profiles = get_or_create_active_profile(profiles, monitors)

    if active_profile:
        for p in [KANSHI_REPO_CONFIG, KANSHI_LOCAL_CONFIG, KANSHI_MODULE_CONFIG]:
            update_kanshi_output_position(p, active_profile, monitor_name, pos_x, pos_y)

    width = target_mon.get("width") or 1920
    height = target_mon.get("height") or 1080
    rate = target_mon.get("refreshRate") or 60
    scale = target_mon.get("scale") or 1.0

    cmd = f'hl.monitor({{ output = "{monitor_name}", mode = "{width}x{height}@{rate}", position = "{pos_x}x{pos_y}", scale = {scale} }})'
    subprocess.run(["hyprctl", "eval", cmd], capture_output=True, text=True)

    reload_kanshi()
    time.sleep(0.1)
    print(f"Monitor '{monitor_name}' position set to '{pos_x},{pos_y}' successfully.")


def set_monitor_layout(layout_str):
    """Set multiple monitor positions at once. Format: 'MON1:X,Y MON2:X,Y'."""
    sync_local_kanshi_config()
    monitors = get_hyprland_monitors()
    profiles = parse_kanshi_profiles()
    active_profile, profiles = get_or_create_active_profile(profiles, monitors)

    pairs = layout_str.strip().split()
    for pair in pairs:
        if ":" not in pair:
            continue
        m_name, coords = pair.split(":", 1)
        if "," not in coords:
            continue
        try:
            x_str, y_str = coords.split(",")
            px, py = int(x_str), int(y_str)
        except ValueError:
            continue

        target_mon = next((m for m in monitors if m.get("name") == m_name), None)
        if not target_mon:
            continue

        if active_profile:
            for p in [KANSHI_REPO_CONFIG, KANSHI_LOCAL_CONFIG, KANSHI_MODULE_CONFIG]:
                update_kanshi_output_position(p, active_profile, m_name, px, py)

        width = target_mon.get("width") or 1920
        height = target_mon.get("height") or 1080
        rate = target_mon.get("refreshRate") or 60
        scale = target_mon.get("scale") or 1.0

        cmd = f'hl.monitor({{ output = "{m_name}", mode = "{width}x{height}@{rate}", position = "{px}x{py}", scale = {scale} }})'
        subprocess.run(["hyprctl", "eval", cmd], capture_output=True, text=True)

    reload_kanshi()
    time.sleep(0.1)
    print(f"Monitor layout '{layout_str}' applied successfully.")


def set_display_mode(display_mode):
    """Apply a global display mode: 'clone' mirrors the main screen on every active output, 'extend' lays them out side by side."""
    if display_mode not in ("clone", "extend"):
        sys.stderr.write(f"Error: Unknown display mode '{display_mode}'. Use 'clone' or 'extend'.\n")
        sys.exit(1)

    sync_local_kanshi_config()
    monitors = get_hyprland_monitors()
    active_monitors = [m for m in monitors if not m.get("disabled", False)]

    if len(active_monitors) < 2:
        sys.stderr.write("Error: At least two active monitors are required to change the display mode.\n")
        sys.exit(1)

    profiles = parse_kanshi_profiles()
    active_profile, profiles = get_or_create_active_profile(profiles, monitors)

    # The main screen is the focused monitor, falling back to the first active one
    primary = next((m for m in active_monitors if m.get("focused", False)), active_monitors[0])

    # Tuples of (monitor, mode_str, scale_val, pos_x, pos_y, mirror_target)
    updates = []

    if display_mode == "clone":
        # Cloning is done with Hyprland's 'mirror' keyword: the mirrored output is excluded
        # from the layout, so no positions overlap. Kanshi cannot represent mirrors, so this
        # mode is applied live only and the persisted profile keeps the extended arrangement.
        for m in active_monitors:
            if m.get("name") == primary.get("name"):
                continue
            mode_str = f"{m.get('width') or 1920}x{m.get('height') or 1080}@{m.get('refreshRate') or 60}"
            scale_val = m.get("scale") or 1.0
            updates.append((m, mode_str, scale_val, None, None, primary.get("name")))
    else:
        # Overlapping screens mean the layout is currently cloned and must be re-laid out;
        # otherwise the current arrangement is kept untouched
        needs_layout = layouts_overlap(active_monitors)
        placed = []
        ordered = [primary] + [m for m in active_monitors if m.get("name") != primary.get("name")]

        for m in ordered:
            mode_str = f"{m.get('width') or 1920}x{m.get('height') or 1080}@{m.get('refreshRate') or 60}"
            scale_val = m.get("scale") or 1.0

            if needs_layout:
                pos_x, pos_y = calculate_non_overlapping_position(placed, m)
                placed.append({
                    "x": pos_x,
                    "y": pos_y,
                    "width": m.get("width"),
                    "scale": scale_val
                })
            else:
                pos_x = m.get("x", 0)
                pos_y = m.get("y", 0)

            updates.append((m, mode_str, scale_val, pos_x, pos_y, None))

    for m, mode_str, scale_val, pos_x, pos_y, mirror_target in updates:
        name = m.get("name")

        if mirror_target:
            # Mirrored outputs are excluded from the layout, so their position stays on auto
            cmd = f'hl.monitor({{ output = "{name}", mode = "{mode_str}", position = "auto", scale = {scale_val}, mirror = "{mirror_target}" }})'
            subprocess.run(["hyprctl", "eval", cmd], capture_output=True, text=True)
            continue

        # 1. Persist in the Kanshi config files
        if active_profile:
            for p in [KANSHI_REPO_CONFIG, KANSHI_LOCAL_CONFIG, KANSHI_MODULE_CONFIG]:
                update_kanshi_output_position(p, active_profile, name, pos_x, pos_y)
                update_kanshi_output_mode(p, active_profile, name, mode_str)

        # 2. Apply live state in Hyprland. The explicit empty 'mirror' is required because
        # Hyprland's runtime rule replacement does not clear an existing mirroring by itself
        cmd = f'hl.monitor({{ output = "{name}", mode = "{mode_str}", position = "{pos_x}x{pos_y}", scale = {scale_val}, mirror = "" }})'
        subprocess.run(["hyprctl", "eval", cmd], capture_output=True, text=True)

    # Only reload Kanshi when the persisted profile changed; reloading while cloned would
    # make Kanshi re-apply its stored (extended) positions and fight the live mirror state
    if display_mode == "extend":
        reload_kanshi()
    time.sleep(0.1)

    if display_mode == "clone":
        print(f"Display mode 'clone' applied: main screen mirrored on {len(updates)} other monitor(s).")
    else:
        print(f"Display mode 'extend' applied across {len(updates)} monitor(s).")


def set_monitor_mode(monitor_name, target_mode):
    """Change monitor resolution/mode live in Hyprland and persist in Kanshi config."""
    sync_local_kanshi_config()
    monitors = get_hyprland_monitors()
    target_mon = next((m for m in monitors if m.get("name") == monitor_name), None)

    if not target_mon:
        sys.stderr.write(f"Error: Monitor '{monitor_name}' not found.\n")
        sys.exit(1)

    # Standardize mode for Hyprland and Kanshi
    clean_mode = re.sub(r'Hz$', '', target_mode.strip(), flags=re.IGNORECASE)
    m_match = re.match(r'^(\d+x\d+)(?:@([\d.]+))?$', clean_mode)
    if m_match:
        res_part, rate_part = m_match.group(1), m_match.group(2)
        if rate_part:
            rf = float(rate_part)
            rate_str = f"{rf:.2f}" if rf % 1 else f"{int(rf)}"
            clean_mode = f"{res_part}@{rate_str}"
        else:
            clean_mode = res_part

    profiles = parse_kanshi_profiles()
    active_profile, profiles = get_or_create_active_profile(profiles, monitors)

    # 1. Update Kanshi files on disk
    if active_profile:
        for p in [KANSHI_REPO_CONFIG, KANSHI_LOCAL_CONFIG, KANSHI_MODULE_CONFIG]:
            update_kanshi_output_mode(p, active_profile, monitor_name, clean_mode)

    # 2. Apply live state in Hyprland
    pos_x = target_mon.get("x", 0)
    pos_y = target_mon.get("y", 0)
    scale = target_mon.get("scale") or 1.0

    cmd = f'hl.monitor({{ output = "{monitor_name}", mode = "{clean_mode}", position = "{pos_x}x{pos_y}", scale = {scale} }})'
    res = subprocess.run(["hyprctl", "eval", cmd], capture_output=True, text=True)
    if res.returncode != 0:
        cmd2 = f'hl.monitor({{ output = "{monitor_name}", mode = "{clean_mode}", position = "auto", scale = {scale} }})'
        subprocess.run(["hyprctl", "eval", cmd2], capture_output=True, text=True)

    # 3. Reload Kanshi if running
    reload_kanshi()
    time.sleep(0.1)

    print(f"Monitor '{monitor_name}' mode set to '{clean_mode}' successfully.")


def main():
    if len(sys.argv) < 2 or sys.argv[1] in ["-h", "--help"]:
        print("Usage: sicos-monitors.py {--status|--toggle <MONITOR_NAME>|--set <MONITOR_NAME> <enable|disable>|--mode <MONITOR_NAME> <MODE>|--position <MONITOR_NAME> <X> <Y>|--layout <LAYOUT_STRING>|--display-mode <clone|extend>|--rename-profile <OLD_PROFILE_NAME> <NEW_PROFILE_NAME>}")
        sys.exit(0)

    cmd = sys.argv[1]
    if cmd == "--status":
        get_status()
    elif cmd == "--toggle":
        if len(sys.argv) < 3:
            sys.stderr.write("Usage: sicos-monitors.py --toggle <MONITOR_NAME>\n")
            sys.exit(1)
        toggle_monitor(sys.argv[2])
    elif cmd == "--set":
        if len(sys.argv) < 4:
            sys.stderr.write("Usage: sicos-monitors.py --set <MONITOR_NAME> <enable|disable>\n")
            sys.exit(1)
        set_monitor_status(sys.argv[2], sys.argv[3])
    elif cmd == "--mode":
        if len(sys.argv) < 4:
            sys.stderr.write("Usage: sicos-monitors.py --mode <MONITOR_NAME> <MODE>\n")
            sys.exit(1)
        set_monitor_mode(sys.argv[2], sys.argv[3])
    elif cmd == "--position":
        if len(sys.argv) < 5:
            sys.stderr.write("Usage: sicos-monitors.py --position <MONITOR_NAME> <X> <Y>\n")
            sys.exit(1)
        set_monitor_position(sys.argv[2], int(sys.argv[3]), int(sys.argv[4]))
    elif cmd == "--layout":
        if len(sys.argv) < 3:
            sys.stderr.write("Usage: sicos-monitors.py --layout '<MON1:X,Y MON2:X,Y>'\n")
            sys.exit(1)
        set_monitor_layout(sys.argv[2])
    elif cmd == "--display-mode":
        if len(sys.argv) < 3:
            sys.stderr.write("Usage: sicos-monitors.py --display-mode <clone|extend>\n")
            sys.exit(1)
        set_display_mode(sys.argv[2])
    elif cmd == "--rename-profile":
        if len(sys.argv) < 4:
            sys.stderr.write("Usage: sicos-monitors.py --rename-profile <OLD_PROFILE_NAME> <NEW_PROFILE_NAME>\n")
            sys.exit(1)
        rename_kanshi_profile(sys.argv[2], sys.argv[3])
    else:
        sys.stderr.write(f"Unknown command: {cmd}\n")
        sys.exit(1)


if __name__ == "__main__":
    main()

