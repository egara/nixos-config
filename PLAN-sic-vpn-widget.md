# Plan: Widget "SicVPN" para SicOS-Bar

Wrapper del script `~/scripts/nixos/extranet.sh` (VPN de trabajo via openconnect) como
widget third-party de SicOS-Bar, con la misma estructura y esquema de colores que
`widgets/ai-stack.nix`.

## 1. Nuevos archivos (prefijo `sic-vpn`)

### `home-manager/desktop/hyprland/quickshell/widgets/sic-vpn-stack.nix`
Módulo del widget (mismo contrato que `ai-stack.nix`):

- **`scope`**: propiedades `sicVpnConnected`, `sicVpnIp`, `sicVpnBusy`, `sicVpnActiveTab`,
  campos de config; funciones `setSicVpnConfig(patch)` / `connectSicVpn()` /
  `disconnectSicVpn()`; `Process` de estado y `Timer` de polling (~5s).
- **`widget`**: pill 34×32 px, icono maletín `󰗊`, con el mismo esquema de colores y
  comportamiento que la pill de AI:
  - Fondo normal `"#CC${c.base01}"`, popup abierto `"#E6${c.base02}"`.
  - Icono: `"#${c.base0A}"` mientras conecta, `"#${c.base0D}"` cuando conectado,
    `"#${c.base05}"` en reposo. `font.pixelSize: 20`, `font.bold`,
    `cursorShape: PointingHandCursor`, `onClicked: root.togglePopup("sicVpn", true)`.
- **`popupContent`** (`needsKeyboard = true`):
  - **Header**: título "Work VPN" + botón **Apply** (estilo idéntico al Apply de AI:
    altura 28, radius 8, `"#${c.base02}"` → hover `"#${c.base03}"` → activo
    `"#33${c.base0D}"` + borde `"#${c.base0D}"` + texto `"#${c.base0D}"`).
  - **Tab bar segmentada Control / Config**: igual que AI (fondo `"#${c.base00}"`,
    tab activo `"#${c.base02}"` texto `"#${c.base05}"`, inactivo `"#${c.base04}"`).
  - **Control**: tarjeta con punto de estado (conectado `"#${c.base0D}"`,
    inactivo `"#${c.base04}"`), botón "Enable" estilo Caffeine de AI, y la IP
    asignada de la interfaz `tun*` debajo.
  - **Config**: *PKCS#12 Pass Phrase* (password), *Username* (texto), *Password*
    (password), con botón Save (`"${c.base0D}"` fondo, texto `"#${c.base00}"`).

### `home-manager/desktop/hyprland/quickshell/widgets/sic-vpn-stack/sic-vpn-ctl.py`
Backend Python (patrón de `ai-ctl.py`):

- Config en `~/.config/sicos/vpn/config.json` (chmod 600, escritura atómica):
  `pkcs12Pass`, `username`, `password`, `serverCert`.
- Comandos: `state`, `set-config`, `connect`, `disconnect`, `apply`.
- **connect**: `sudo openconnect --protocol=nc --authgroup=FNMT -c <cert.p12>
  --user=<username> --passwd-on-stdin extranet.unileon.es` con credenciales por
  stdin; captura el fingerprint del servidor en el primer uso y lo guarda
  (`--servercert`) para no volver a pedir el "yes".
- **disconnect**: `pkill -f openconnect`.
- **state**: `pgrep -f openconnect` + IP de la interfaz VPN vía `ip -4 addr`.

## 2. Cambios en hosts

**`hosts/strange/configuration.nix`** y **`hosts/taskmaster/configuration.nix`**:

```nix
programs.sicos.hyprland.bar.widgets.sicVpn.module = ../../home-manager/desktop/hyprland/quickshell/widgets/sic-vpn-stack.nix;
programs.sicos.hyprland.bar.right = [ "tray" "sicVpn" "wallpaper" "battery" "misc" "controlcenter" ];
security.sudo.extraRules = [{ users = [ "egarcia" ]; commands = [{ command = "/run/current-system/sw/bin/openconnect"; options = [ "NOPASSWD" ]; }]; }];
```

Nombre registrado del widget: **`sicVpn`** (consistente con el prefijo).

## 3. Verificación

1. `git add` de los dos archivos nuevos (los flakes ignoran untracked).
2. `nix eval` del `shell.qml` en ambos hosts.
3. `sudo nixos-rebuild switch --flake .#<host>-hyprland`, reiniciar QuickShell y
   revisar `quickshell log`.

## Notas

- Ruta del certificado `~/Certificates/certificado_fnmt_eloy.p12` como default en
  la config del backend.
- Icono `󰗊` (briefcase): verificar en la primera prueba; si falta en la fuente se
  sustituye por otro de maletín disponible.
- `openconnect` debe estar en `environment.systemPackages` (o se usa
  `/run/current-system/sw/bin/openconnect`, que requiere el paquete instalado).