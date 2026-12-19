#!/usr/bin/env python3
"""Backend controller for the SicOS-Bar SicVPN widget."""

import json
import os
import re
import subprocess
import sys
import time
from pathlib import Path

CONFIG_DIR = Path.home() / ".config" / "sicos" / "vpn"
CONFIG_PATH = CONFIG_DIR / "config.json"

DEFAULT_CONFIG = {
    "certPath": "~/Certificates/certificado_fnmt_eloy.p12",
    "server": "extranet.unileon.es",
    "protocol": "nc",
    "authGroup": "FNMT",
    "pkcs12Pass": "",
    "username": "",
    "password": "",
    "serverCert": "",
}

OPENCONNECT_BIN = "/run/current-system/sw/bin/openconnect"
OPENCONNECT_PROC_PATTERN = "openconnect"
SERVER_CERT_PATTERN = re.compile(r"pin-sha256:([A-Za-z0-9+/=]+)")


def load_config() -> dict:
    """Load persisted configuration from ~/.config/sicos/vpn/config.json."""
    CONFIG_DIR.mkdir(parents=True, exist_ok=True)
    if CONFIG_PATH.exists():
        try:
            with CONFIG_PATH.open("r", encoding="utf-8") as f:
                data = json.load(f)
            if isinstance(data, dict):
                cfg = dict(DEFAULT_CONFIG)
                cfg.update(data)
                return cfg
        except Exception:
            pass
    save_config(DEFAULT_CONFIG)
    return dict(DEFAULT_CONFIG)


def save_config(cfg: dict) -> None:
    """Atomically write configuration to ~/.config/sicos/vpn/config.json with chmod 600."""
    CONFIG_DIR.mkdir(parents=True, exist_ok=True)
    os.chmod(CONFIG_DIR, 0o700)
    tmp_path = CONFIG_PATH.with_suffix(".json.tmp")
    with tmp_path.open("w", encoding="utf-8") as f:
        os.chmod(tmp_path, 0o600)
        json.dump(cfg, f, indent=2)
        f.write("\n")
    os.replace(tmp_path, CONFIG_PATH)


def is_connected() -> bool:
    """Return True if an openconnect process is currently running."""
    res = subprocess.run(
        ["pgrep", "-f", OPENCONNECT_PROC_PATTERN],
        stdout=subprocess.DEVNULL,
        stderr=subprocess.DEVNULL,
    )
    return res.returncode == 0


def get_vpn_ip() -> str:
    """Return the IPv4 address of the active VPN tunnel interface (tun*), or ""."""
    try:
        res = subprocess.run(
            ["ip", "-4", "addr", "show"],
            capture_output=True,
            text=True,
            timeout=5,
        )
        if res.returncode != 0:
            return ""
        current_if = ""
        for line in res.stdout.splitlines():
            header = re.match(r"^\d+:\s+(\S+)", line)
            if header:
                current_if = header.group(1).split("@")[0]
            elif current_if.startswith("tun") and "inet " in line:
                return line.split("inet ")[1].split()[0].split("/")[0]
    except Exception:
        pass
    return ""


def build_state() -> dict:
    """Collect full configuration and live runtime state."""
    cfg = load_config()
    connected = is_connected()
    ip = get_vpn_ip() if connected else ""
    return {
        "config": cfg,
        "status": {
            "connected": connected,
            "ip": ip,
        },
    }


def connect(cfg: dict) -> None:
    """Start the VPN connection, automating the openconnect prompts."""
    cert_path = Path(os.path.expandvars(os.path.expanduser(cfg.get("certPath", DEFAULT_CONFIG["certPath"]))))
    server = cfg.get("server", DEFAULT_CONFIG["server"])
    protocol = cfg.get("protocol", DEFAULT_CONFIG["protocol"])
    auth_group = cfg.get("authGroup", DEFAULT_CONFIG["authGroup"])
    username = cfg.get("username", DEFAULT_CONFIG["username"])
    pkcs12_pass = cfg.get("pkcs12Pass", DEFAULT_CONFIG["pkcs12Pass"])
    password = cfg.get("password", DEFAULT_CONFIG["password"])
    server_cert = cfg.get("serverCert", DEFAULT_CONFIG["serverCert"])

    log_path = CONFIG_DIR / "openconnect.log"

    def launch(pinned: bool):
        cmd = ["sudo", OPENCONNECT_BIN, "--protocol", protocol]
        if auth_group:
            cmd += ["--authgroup", auth_group]
        cmd += ["-c", str(cert_path), "--passwd-on-stdin"]
        if pinned:
            cmd += ["--servercert", server_cert]
        if username:
            cmd += ["--user", username]
        cmd += [server]

        # Answer the interactive prompts: PKCS#12 pass phrase, server trust
        # ('yes', only needed while the server cert is not pinned yet) and
        # the login password.
        stdin_data = pkcs12_pass + "\n"
        if not pinned:
            stdin_data += "yes\n"
        stdin_data += password + "\n"

        # Log to a file, never to a pipe: openconnect stays alive after this
        # script exits and would keep any pipe open, dead-locking the reader.
        log = log_path.open("w", encoding="utf-8")
        proc = subprocess.Popen(
            cmd,
            stdin=subprocess.PIPE,
            stdout=log,
            stderr=log,
            text=True,
            start_new_session=True,
        )
        try:
            proc.stdin.write(stdin_data)
            proc.stdin.close()
        except Exception:
            pass
        return proc

    def wait_for_tunnel(seconds: int) -> bool:
        deadline = time.time() + seconds
        while time.time() < deadline:
            if get_vpn_ip():
                return True
            time.sleep(1)
        return False

    def read_log() -> str:
        try:
            return log_path.read_text(encoding="utf-8", errors="ignore")
        except Exception:
            return ""

    try:
        proc = launch(bool(server_cert))
        connected = wait_for_tunnel(30)

        if not connected:
            # Connection failed. If the server certificate is not pinned yet
            # (or it changed), pin the advertised fingerprint and retry once.
            match = SERVER_CERT_PATTERN.search(read_log())
            if match and match.group(1) != server_cert:
                cfg["serverCert"] = match.group(1)
                save_config(cfg)
                disconnect()
                time.sleep(1)
                proc = launch(True)
                connected = wait_for_tunnel(30)
        else:
            # Persist a newly seen server fingerprint so future runs skip the trust prompt
            match = SERVER_CERT_PATTERN.search(read_log())
            if match and match.group(1) != server_cert:
                cfg["serverCert"] = match.group(1)
                save_config(cfg)

        # Detach: openconnect (root) keeps running in its own session. Kill the
        # sudo wrapper if it is still alive so nothing blocks on this script.
        if proc.poll() is None:
            try:
                proc.kill()
            except Exception:
                pass
    except Exception:
        pass


def disconnect() -> None:
    """Stop the running VPN connection (openconnect runs as root, so sudo kill is needed)."""
    pids = []
    try:
        res = subprocess.run(
            ["pgrep", "-f", OPENCONNECT_PROC_PATTERN],
            capture_output=True,
            text=True,
            timeout=5,
        )
        pids = [p for p in res.stdout.split() if p.isdigit()]
    except Exception:
        pass
    for pid in pids:
        subprocess.run(
            ["sudo", "/run/current-system/sw/bin/kill", "-TERM", pid],
            stderr=subprocess.DEVNULL,
        )


def main() -> int:
    args = sys.argv[1:]
    if not args:
        print(json.dumps(build_state()))
        return 0

    cmd = args[0]
    if cmd == "state":
        print(json.dumps(build_state()))
        return 0

    if cmd == "set-config":
        if len(args) < 2:
            return 1
        patch = json.loads(args[1])
        cfg = load_config()
        cfg.update(patch)
        save_config(cfg)
        print(json.dumps(build_state()))
        return 0

    if cmd == "connect":
        cfg = load_config()
        connect(cfg)
        print(json.dumps(build_state()))
        return 0

    if cmd == "disconnect":
        disconnect()
        print(json.dumps(build_state()))
        return 0

    if cmd == "apply":
        cfg = load_config()
        if is_connected():
            disconnect()
        else:
            connect(cfg)
        print(json.dumps(build_state()))
        return 0

    return 1


if __name__ == "__main__":
    sys.exit(main())