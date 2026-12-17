# Proyecto: SicOS Custom Bar (basada en QuickShell)

## 🎯 Objetivo del Proyecto
Crear una barra de sistema (panel superior) nativa y totalmente customizada para el entorno de escritorio **SicOS**, utilizando **QuickShell**. 

El objetivo es reemplazar (o tener como alternativa de primer nivel) a `waybar`, con un diseño estético moderno de islas flotantes, control total sobre el código fuente (QML) e integración completa con **Stylix** para el modo claro/oscuro.

## 🏗️ Arquitectura y Archivos Clave
La integración se realiza directamente en los módulos de NixOS y Home Manager de SicOS.

- **`modules/sicos/hyprland/default.nix`**: Define la nueva opción `cfg.shell == "sicos-bar"`. Cuando se selecciona, añade el paquete `quickshell` al entorno.
- **`modules/sicos/hyprland/hm-module.nix`**: Genera dinámicamente el archivo de configuración `~/.config/quickshell/shell.qml`. También modifica el script de arranque (`start-shell.sh`) para lanzar QuickShell mediante `uwsm app -- quickshell &`.
- **`home-manager/desktop/hyprland/scripts/theme-switcher.sh`**: Gestiona el cambio de tema claro/oscuro. Si QuickShell está en ejecución, este script lo reinicia (`pkill quickshell`) para que QML pueda recargar los nuevos colores generados por Stylix.
- **`modules/sicos/hyprland/config-files/quickshell/quickshell-bar.nix`**: La plantilla principal de Nix que genera el código QML de la barra. Aquí es donde se inyectan dinámicamente:
  - Las fuentes globales de Stylix (`config.stylix.fonts.monospace.name`).
  - Los colores de Stylix (`config.lib.stylix.colors.base00`, `base05`, etc.).

## 🚀 Progreso Actual
- [x] **Setup Inicial:** Configuración de `default.nix`, `hm-module.nix` y `theme-switcher.sh` completada.
- [x] **Maquetación Base (QML):** Diseño flotante y transparente, respetando los colores y la tipografía con bordes redondeados.
- [x] **Módulo Reloj:** Integrado usando `Qt.formatDateTime` con el mismo formato que DMS (`ddd MMM d hh:mm`).
- [x] **Módulo Lanzador y Apagado:** Botones funcionales con íconos, usando `Quickshell.Io (Process)` para invocar `walker` y `wlogout`.
- [x] **Módulo Workspaces:** Integración nativa con `Quickshell.Hyprland`. Detecta escritorios activos, permite clics para navegar entre ellos (`Hyprland.dispatch`) e incluye animaciones dinámicas.
- [x] **Módulo Batería:** Integración nativa con `Quickshell.Services.UPower`. Lee el estado y porcentaje real de la batería (multiplicando `percentage * 100` por ser un float 0.0-1.0). Se oculta en dispositivos de sobremesa.
- [x] **Módulo Escalado de Monitor (Control Center):** Integración en el centro de control (`controlcenter.nix`) de un pill desplegable con icono Nerdfont (`󰍹`), nombre/escala de monitores detectados, botones `-`/`+` y slider continuo. Ejecuta `sicos-monitor-scale.sh` para aplicar cambios en vivo en Hyprland/Kanshi y persistirlos dinámicamente en el repositorio sin requerir `nixos-rebuild switch`.
- [x] **Módulo de Sistema (CPU/RAM):** Lectura en tiempo real del uso de CPU y RAM con gráficos de anillos circulares (`Canvas`) y visualización de los 5 procesos que más recursos consumen con terminación interactiva.
- [x] **System Tray (Bandeja del sistema):** Integración nativa con `Quickshell.Services.SystemTray` soportando todas las aplicaciones (NetworkManager, Bluetooth, Insync, etc.).
- [x] **Control Multimedia (MPRIS):** Reproductor multimedia con carátula en blur (`FastBlur`), barra de progreso interactiva y controles completos.
- [x] **Control Center:** Hub centralizado con estadísticas de red en tiempo real (ping, packet loss, Rx/Tx speeds), sliders de audio y brillo, toggles de Caffeine y Night Mode, y botones de acción rápida.
- [x] **Window Switcher (Alt + Tab):** Selector visual de ventanas abiertas en todos los espacios de trabajo con thumbnails en vivo (`ScreencopyView`) y navegación por teclado/ratón.
- [x] **Window Killer (Forzar Cierre):** Modal interactivo para matar procesos rebeldes (`kill -9`) con previsualización en vivo.
- [x] **Monitor Manager (Super + K):** Modal interactivo para gestión y posicionamiento de monitores con drag & drop 2D (horizontal, vertical, matrices), selector de resolución/tasa de refresco dinámica, encendido/apagado, auto-generación de perfiles por defecto y sincronización bidireccional persistente con Kanshi.
- [x] **Selector de Wallpapers (Galería Visual):** Pill dedicado en la barra (`󰋩`) a la izquierda del de Power Management con selector visual en cuadrícula de wallpapers desde `~/.config/sicos/wallpapers` (incluyendo subcarpetas y symlinks), visor interactivo de ruta con enlace a Nautilus, buscador en vivo, filtrado por categorías de carpetas, cambio instantáneo mediante `awww` y soporte de wallpaper aleatorio con click central.
- [x] **OSD de Feedback Multi-Monitor (Target OSD):** Pill compartido grande abajo-centro (`targetosd.nix`) instanciado por pantalla que muestra el icono `󰍹` y el nombre del monitor (centrado respecto al icono) únicamente en el(s) output(s) objetivo de una acción: al seleccionar output en la galería de wallpapers, al cambiar/aplicar escala en el Control Center y al identificar pantallas desde el Display Manager (uno por pantalla). API global `mainScope.showTargetOsd(outputs, value, durationMs)` con auto-ocultado (2s por defecto, 3s en la identificación de pantallas); cualquier nuevo ajuste multi-monitor debe reutilizarla.
- [x] **Sistema Extensible de Widgets (`programs.sicos.hyprland.bar`):** Arquitectura modular que permite reordenar/eliminar widgets integrados (`bar.left`, `bar.center`, `bar.right`), añadir nuevos (`bar.extraLeft`, `bar.extraCenter`, `bar.extraRight`) y definir widgets personalizados (`bar.widgets.<name>`) con `{ widget, popup, scope, imports }` y acceso a Stylix (`c`, `fontName`). Todos los popups comparten la API unificada `root.activePopup`, `root.openPopup(id, needsKeyboard)`, `root.closePopup(id)`, `root.closePopups()` y `root.togglePopup(id, needsKeyboard)`. Consulta la guía completa en el [README principal](../../../../README.md#extending-sicos-bar-custom-widgets).
