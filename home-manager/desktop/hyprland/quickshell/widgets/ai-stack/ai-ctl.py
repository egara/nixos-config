#!/usr/bin/env python3
"""Backend controller for the SicOS-Bar AI Stack widget."""

import copy
import json
import os
import re
import shlex
import subprocess
import sys
import time
from pathlib import Path

CONFIG_DIR = Path.home() / ".config" / "sicos" / "ai"
CONFIG_PATH = CONFIG_DIR / "config.json"
MODELS_CACHE_PATH = CONFIG_DIR / "models_cache.json"

ASR_NONE = "none"
ASR_WHISPER = "whisper-v3:turbo"
ASR_R2T2 = "r2t2:1.7b"
ASR_COHERE = "cohere-transcribe2:nano"
ASR_ONLY_MODEL = "__asr_only__"
NON_LLM_PREFIXES = ("d3:", "whisper", "r2t2", "cohere-transcribe")

DECISION_NONE = "none"
DECISION_DEFAULT = "d3:edge"

DEFAULT_CONFIG = {
    "preset": {
        "flm": True,
        "scayle": False,
        "docker": True,
    },
    "flm": {
        "execMethod": "Distrobox",
        "model": "",
        "ctxMode": "auto",
        "customCtx": 32768,
        "decision": DECISION_NONE,
        "asr": ASR_NONE,
    },
    "docker": {
        "services": [],
    },
    "scayleDir": "~/scripts/scayle-llms-scripts",
    "dockerDir": "~/Development/git/local-frontend-ai-stack",
}

FLM_PATTERN = "kitty --class flm"
SCAYLE_PATTERN = "kitty --class scayle"
AI_BOX_CMD = ["distrobox", "enter", "ai-box-ubuntu", "--"]


def deep_merge(base: dict, override: dict) -> dict:
    """Recursively merge override into a copy of base."""
    result = copy.deepcopy(base)
    for k, v in override.items():
        if isinstance(v, dict) and isinstance(result.get(k), dict):
            result[k] = deep_merge(result[k], v)
        else:
            result[k] = v
    return result


def normalize_asr(value: object) -> str:
    """Normalize ASR config values (including legacy booleans) to model ID or 'none'."""
    if value is True:
        return ASR_WHISPER
    if not value or value == ASR_NONE:
        return ASR_NONE
    return str(value)


def normalize_decision(value: object) -> str:
    """Normalize decision model config values (including legacy booleans) to model ID or 'none'."""
    if value is True:
        return DECISION_DEFAULT
    if not value or value == DECISION_NONE:
        return DECISION_NONE
    return str(value)


def load_config() -> dict:
    """Load persisted configuration from ~/.config/sicos/ai/config.json."""
    CONFIG_DIR.mkdir(parents=True, exist_ok=True)
    if CONFIG_PATH.exists():
        try:
            with CONFIG_PATH.open("r", encoding="utf-8") as f:
                data = json.load(f)
            if isinstance(data, dict):
                merged = deep_merge(DEFAULT_CONFIG, data)
                merged["flm"]["decision"] = normalize_decision(merged["flm"].get("decision"))
                merged["flm"]["asr"] = normalize_asr(merged["flm"].get("asr"))
                return merged
        except Exception:
            pass
    save_config(DEFAULT_CONFIG)
    return copy.deepcopy(DEFAULT_CONFIG)


def save_config(cfg: dict) -> None:
    """Atomically write configuration to ~/.config/sicos/ai/config.json."""
    CONFIG_DIR.mkdir(parents=True, exist_ok=True)
    tmp_path = CONFIG_PATH.with_suffix(".json.tmp")
    with tmp_path.open("w", encoding="utf-8") as f:
        json.dump(cfg, f, indent=2)
        f.write("\n")
    os.replace(tmp_path, CONFIG_PATH)


def expand_path(path_str: str) -> Path:
    """Expand ~ and environment variables in a path string."""
    return Path(os.path.expandvars(os.path.expanduser(path_str)))


def is_process_running(pattern: str) -> bool:
    """Return True if any process matches pgrep -f pattern."""
    res = subprocess.run(
        ["pgrep", "-f", pattern],
        stdout=subprocess.DEVNULL,
        stderr=subprocess.DEVNULL,
    )
    return res.returncode == 0


def get_total_ram_gb() -> int:
    """Return total system RAM in GiB (matching `free -g`)."""
    try:
        with open("/proc/meminfo", "r", encoding="utf-8") as f:
            for line in f:
                if line.startswith("MemTotal:"):
                    kb = int(line.split()[1])
                    return kb // (1024 * 1024)
    except Exception:
        pass
    return 16


def calculate_auto_ctx(model: str, total_ram_gb: int) -> int:
    """Calculate optimal context length from model parameter count and RAM."""
    if not model:
        return 8192
    match = re.search(r":e?(\d+)b", model)
    if not match:
        return 8192
    params = int(match.group(1))
    model_ram = int(params * 0.7)
    avail_ctx_ram = total_ram_gb - model_ram - 4
    if avail_ctx_ram < 1:
        return 2048
    ctx_len = avail_ctx_ram * 8192
    return max(2048, min(131072, ctx_len))


def resolve_ctx_len(flm_cfg: dict, total_ram_gb: int) -> int:
    """Resolve effective context length from config."""
    mode = str(flm_cfg.get("ctxMode", "auto"))
    if mode == "auto":
        return calculate_auto_ctx(flm_cfg.get("model", ""), total_ram_gb)
    if mode == "custom":
        try:
            val = int(flm_cfg.get("customCtx", 32768))
            return val if val >= 512 else 8192
        except Exception:
            return 8192
    try:
        return int(mode)
    except Exception:
        return 8192


def fetch_flm_models(exec_method: str) -> list[str]:
    """Query installed FastFlowLM models."""
    cmd = ["flm", "list", "--filter", "installed"]
    if exec_method == "Distrobox":
        cmd = AI_BOX_CMD + cmd
    try:
        res = subprocess.run(cmd, capture_output=True, text=True, timeout=15)
        if res.returncode != 0:
            return []
        models = []
        for line in res.stdout.splitlines():
            if line.startswith("  - "):
                name = line[4:].replace(" ✅", "").strip()
                # Strip trailing dependency notes like " (requires ...)"
                name = re.sub(r"\s+\(requires .*\)$", "", name).strip()
                if name:
                    models.append(name)
        return models
    except Exception:
        return []


def get_flm_models(exec_method: str, refresh: bool = False) -> list[str]:
    """Return installed FLM models using cache unless refresh is requested."""
    cache = {}
    if MODELS_CACHE_PATH.exists():
        try:
            with MODELS_CACHE_PATH.open("r", encoding="utf-8") as f:
                loaded = json.load(f)
            if isinstance(loaded, dict):
                cache = loaded
        except Exception:
            cache = {}

    if not refresh and exec_method in cache and isinstance(cache[exec_method], list):
        return cache[exec_method]

    models = fetch_flm_models(exec_method)
    if models or refresh:
        cache[exec_method] = models
        CONFIG_DIR.mkdir(parents=True, exist_ok=True)
        with MODELS_CACHE_PATH.open("w", encoding="utf-8") as f:
            json.dump(cache, f, indent=2)
    return models


def get_docker_services(docker_dir: Path) -> tuple[list[str], list[str]]:
    """Return (available_services, running_services) for the Docker Compose stack."""
    if not docker_dir.is_dir():
        return [], []

    available = []
    running = []
    try:
        res_avail = subprocess.run(
            ["docker", "compose", "config", "--services"],
            cwd=docker_dir,
            capture_output=True,
            text=True,
            timeout=5,
        )
        if res_avail.returncode == 0:
            available = [s.strip() for s in res_avail.stdout.splitlines() if s.strip()]
    except Exception:
        pass

    try:
        res_run = subprocess.run(
            ["docker", "compose", "ps", "--services", "--filter", "status=running"],
            cwd=docker_dir,
            capture_output=True,
            text=True,
            timeout=5,
        )
        if res_run.returncode == 0:
            running = [s.strip() for s in res_run.stdout.splitlines() if s.strip()]
    except Exception:
        pass

    return available, running


def ensure_magic_window_rule() -> None:
    """Register Hyprland dynamic window rule for AI terminals in special:magic without stealing focus."""
    rule = 'sicos_ai_rule1 = hl.window_rule({ match = { class = "^(sicos-ai|flm|scayle)$" }, workspace = "special:magic silent", no_initial_focus = true })'
    subprocess.run(
        ["hyprctl", "eval", rule],
        stdout=subprocess.DEVNULL,
        stderr=subprocess.DEVNULL,
    )


def is_preset_active(cfg: dict, flm_running: bool, scayle_running: bool, docker_running: list[str]) -> bool:
    """Return True when all enabled targets in the saved preset are currently running."""
    preset = cfg.get("preset", DEFAULT_CONFIG["preset"])
    selected_docker = cfg.get("docker", {}).get("services", [])
    docker_preset_ok = (not preset.get("docker")) or (
        len(selected_docker) > 0 and all(s in docker_running for s in selected_docker)
    )
    has_any_target = bool(
        preset.get("flm") or preset.get("scayle") or (preset.get("docker") and len(selected_docker) > 0)
    )
    return bool(
        has_any_target
        and (not preset.get("flm") or flm_running)
        and (not preset.get("scayle") or scayle_running)
        and docker_preset_ok
    )


def build_state(refresh_models: bool = False) -> dict:
    """Collect full configuration and live runtime state."""
    cfg = load_config()
    flm_cfg = cfg["flm"]
    exec_method = flm_cfg.get("execMethod", "Distrobox")
    total_ram = get_total_ram_gb()
    models = get_flm_models(exec_method, refresh=refresh_models)

    # Auto-select first installed LLM if none is configured yet
    if not flm_cfg.get("model") and models:
        preferred = [m for m in models if not m.startswith(NON_LLM_PREFIXES)]
        flm_cfg["model"] = preferred[0] if preferred else models[0]
        save_config(cfg)

    docker_dir = expand_path(cfg.get("dockerDir", DEFAULT_CONFIG["dockerDir"]))
    docker_avail, docker_running = get_docker_services(docker_dir)

    flm_running = is_process_running(FLM_PATTERN)
    scayle_running = is_process_running(SCAYLE_PATTERN)
    preset_active = is_preset_active(cfg, flm_running, scayle_running, docker_running)
    decision_models = [m for m in models if m.startswith("d3:")]

    return {
        "config": cfg,
        "status": {
            "flmRunning": flm_running,
            "scayleRunning": scayle_running,
            "dockerRunning": len(docker_running) > 0,
            "presetActive": bool(preset_active),
            "dockerRunningServices": docker_running,
            "dockerAvailableServices": docker_avail,
            "flmModels": models,
            "flmDecisionModels": decision_models,
            "totalRamGb": total_ram,
            "autoCtx": calculate_auto_ctx(flm_cfg.get("model", ""), total_ram),
            "effectiveCtx": resolve_ctx_len(flm_cfg, total_ram),
        },
    }


def toggle_flm(cfg: dict) -> None:
    """Start or stop FastFlowLM in a kitty terminal on special:magic."""
    if is_process_running(FLM_PATTERN):
        subprocess.run(["pkill", "-f", "flm serve"], stderr=subprocess.DEVNULL)
        subprocess.run(["pkill", "-f", FLM_PATTERN], stderr=subprocess.DEVNULL)
        time.sleep(0.15)
        return

    flm_cfg = cfg["flm"]
    exec_method = flm_cfg.get("execMethod", "Distrobox")
    model = flm_cfg.get("model", "")
    asr_model = normalize_asr(flm_cfg.get("asr"))

    if model == ASR_ONLY_MODEL:
        if asr_model == ASR_NONE:
            asr_model = ASR_R2T2
        base_cmd = ["flm", "serve", "--pmode", "turbo", "--host", "0.0.0.0", "--asr", asr_model]
    else:
        if not model:
            models = get_flm_models(exec_method, refresh=True)
            if not models:
                return
            preferred = [m for m in models if not m.startswith(NON_LLM_PREFIXES)]
            model = preferred[0] if preferred else models[0]
            flm_cfg["model"] = model
            save_config(cfg)

        ctx_len = resolve_ctx_len(flm_cfg, get_total_ram_gb())
        extra_flags = []
        decision_model = normalize_decision(flm_cfg.get("decision"))
        if decision_model != DECISION_NONE:
            extra_flags.extend(["--decision", decision_model])
        if asr_model != ASR_NONE:
            extra_flags.extend(["--asr", asr_model])

        base_cmd = ["flm", "serve", model, "--ctx-len", str(ctx_len), "--pmode", "turbo", "--host", "0.0.0.0"] + extra_flags
    if exec_method == "Distrobox":
        full_cmd = AI_BOX_CMD + base_cmd
    else:
        full_cmd = base_cmd

    ensure_magic_window_rule()
    cmd_str = " ".join(shlex.quote(arg) for arg in full_cmd)
    subprocess.Popen(
        ["kitty", "--class", "flm", "--hold", "sh", "-c", cmd_str],
        stdout=subprocess.DEVNULL,
        stderr=subprocess.DEVNULL,
        start_new_session=True,
    )
    time.sleep(0.15)


def toggle_scayle(cfg: dict) -> None:
    """Start or stop SCAYLE proxy in a kitty terminal on special:magic."""
    scayle_dir = expand_path(cfg.get("scayleDir", DEFAULT_CONFIG["scayleDir"]))
    if is_process_running(SCAYLE_PATTERN):
        if scayle_dir.is_dir():
            subprocess.run(["make", "stop"], cwd=scayle_dir, stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)
        subprocess.run(["pkill", "-f", "opencode_proxy.py"], stderr=subprocess.DEVNULL)
        subprocess.run(["pkill", "-f", SCAYLE_PATTERN], stderr=subprocess.DEVNULL)
        time.sleep(0.15)
        return

    if not scayle_dir.is_dir():
        return

    ensure_magic_window_rule()
    quoted_dir = shlex.quote(str(scayle_dir))
    subprocess.Popen(
        ["kitty", "--class", "scayle", "--hold", "sh", "-c", f"cd {quoted_dir} && make start"],
        stdout=subprocess.DEVNULL,
        stderr=subprocess.DEVNULL,
        start_new_session=True,
    )
    time.sleep(0.15)


def toggle_docker(cfg: dict) -> None:
    """Start selected Docker services or bring down the Docker Compose stack."""
    docker_dir = expand_path(cfg.get("dockerDir", DEFAULT_CONFIG["dockerDir"]))
    if not docker_dir.is_dir():
        return

    _, running = get_docker_services(docker_dir)
    if running:
        subprocess.run(["docker", "compose", "down"], cwd=docker_dir, stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)
        return

    selected = cfg.get("docker", {}).get("services", [])
    if not selected:
        return

    subprocess.run(
        ["docker", "compose", "up", "-d"] + selected,
        cwd=docker_dir,
        stdout=subprocess.DEVNULL,
        stderr=subprocess.DEVNULL,
    )


def apply_preset(cfg: dict) -> None:
    """Toggle the saved preset: stop all active services if already active, otherwise apply it."""
    docker_dir = expand_path(cfg.get("dockerDir", DEFAULT_CONFIG["dockerDir"]))
    _, running = get_docker_services(docker_dir) if docker_dir.is_dir() else ([], [])
    flm_running = is_process_running(FLM_PATTERN)
    scayle_running = is_process_running(SCAYLE_PATTERN)

    if is_preset_active(cfg, flm_running, scayle_running, running):
        if flm_running:
            toggle_flm(cfg)
        if scayle_running:
            toggle_scayle(cfg)
        if running and docker_dir.is_dir():
            subprocess.run(
                ["docker", "compose", "down"],
                cwd=docker_dir,
                stdout=subprocess.DEVNULL,
                stderr=subprocess.DEVNULL,
            )
        # Also close the AI Desktop Assistant if running (GUI or headless)
        subprocess.run(["pkill", "-f", "lib/assistant/"], stderr=subprocess.DEVNULL)
        subprocess.run(["pkill", "-f", "assistant-unwrapped"], stderr=subprocess.DEVNULL)
        return

    preset = cfg.get("preset", DEFAULT_CONFIG["preset"])

    want_flm = bool(preset.get("flm"))
    if want_flm != flm_running:
        toggle_flm(cfg)

    want_scayle = bool(preset.get("scayle"))
    if want_scayle != scayle_running:
        toggle_scayle(cfg)

    if docker_dir.is_dir():
        selected = cfg.get("docker", {}).get("services", [])
        want_docker = bool(preset.get("docker")) and len(selected) > 0
        if want_docker:
            missing = [s for s in selected if s not in running]
            if missing:
                subprocess.run(
                    ["docker", "compose", "up", "-d"] + selected,
                    cwd=docker_dir,
                    stdout=subprocess.DEVNULL,
                    stderr=subprocess.DEVNULL,
                )
        elif running:
            subprocess.run(
                ["docker", "compose", "down"],
                cwd=docker_dir,
                stdout=subprocess.DEVNULL,
                stderr=subprocess.DEVNULL,
            )


def main() -> int:
    args = sys.argv[1:]
    if not args:
        print(json.dumps(build_state()))
        return 0

    cmd = args[0]
    if cmd == "state":
        refresh = "--refresh-models" in args[1:]
        print(json.dumps(build_state(refresh_models=refresh)))
        return 0

    if cmd == "set-config":
        if len(args) < 2:
            return 1
        patch = json.loads(args[1])
        cfg = load_config()
        updated = deep_merge(cfg, patch)
        updated["flm"]["decision"] = normalize_decision(updated["flm"].get("decision"))
        updated["flm"]["asr"] = normalize_asr(updated["flm"].get("asr"))
        save_config(updated)
        print(json.dumps(build_state(refresh_models=False)))
        return 0

    if cmd == "toggle":
        if len(args) < 2:
            return 1
        target = args[1]
        cfg = load_config()
        if target == "flm":
            toggle_flm(cfg)
        elif target == "scayle":
            toggle_scayle(cfg)
        elif target == "docker":
            toggle_docker(cfg)
        print(json.dumps(build_state(refresh_models=False)))
        return 0

    if cmd == "apply":
        cfg = load_config()
        apply_preset(cfg)
        print(json.dumps(build_state(refresh_models=False)))
        return 0

    if cmd == "docker-select":
        if len(args) < 3:
            return 1
        svc = args[1]
        enable = args[2] == "on"
        cfg = load_config()
        selected = list(cfg.get("docker", {}).get("services", []))
        if enable and svc not in selected:
            selected.append(svc)
        elif not enable and svc in selected:
            selected.remove(svc)
        cfg.setdefault("docker", {})["services"] = selected
        save_config(cfg)

        # If Docker stack is already running, apply the change live
        docker_dir = expand_path(cfg.get("dockerDir", DEFAULT_CONFIG["dockerDir"]))
        if docker_dir.is_dir():
            _, running = get_docker_services(docker_dir)
            if running:
                if enable:
                    subprocess.run(
                        ["docker", "compose", "up", "-d", svc],
                        cwd=docker_dir,
                        stdout=subprocess.DEVNULL,
                        stderr=subprocess.DEVNULL,
                    )
                elif svc in running:
                    subprocess.run(
                        ["docker", "compose", "stop", svc],
                        cwd=docker_dir,
                        stdout=subprocess.DEVNULL,
                        stderr=subprocess.DEVNULL,
                    )
                    subprocess.run(
                        ["docker", "compose", "rm", "-f", svc],
                        cwd=docker_dir,
                        stdout=subprocess.DEVNULL,
                        stderr=subprocess.DEVNULL,
                    )
        print(json.dumps(build_state(refresh_models=False)))
        return 0

    if cmd == "magic":
        subprocess.run(
            ["hyprctl", "dispatch", "togglespecialworkspace", "magic"],
            stdout=subprocess.DEVNULL,
            stderr=subprocess.DEVNULL,
        )
        return 0

    return 1


if __name__ == "__main__":
    sys.exit(main())
