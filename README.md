# AutoClick Mac — Autoclic para macOS

**AutoClick Mac** es una aplicación gratuita y nativa de **autoclic para macOS** (auto clicker para Mac), desarrollada en **Swift / SwiftUI / CoreGraphics**, con una interfaz simple, liviana y sin dependencias externas.

Permite elegir cualquier punto de la pantalla y programar clics automáticos por tiempo, por cantidad o cada cierto intervalo de milisegundos, segundos o minutos.

## Funcionalidades

- **Selección visual en pantalla:** elegí cualquier coordenada `(X, Y)` en uno o varios monitores con una mira interactiva en vivo que no activa los elementos que haya debajo (`ESC` para cancelar).
- **Dos modos de posición:**
  - **Punto fijo:** repite el clic siempre en la coordenada elegida, con una mira visual no interactiva opcional que pulsa en cada clic.
  - **Cursor actual:** hace clic donde esté el puntero en cada intervalo.
- **Intervalo configurable:** en milisegundos (`ms`), segundos (`seg`) o minutos (`min`), con mínimo de seguridad de `20 ms` y accesos rápidos (`0.2s`, `1s`, `5s`, `30s`).
- **Tipos de clic:** izquierdo, doble clic y derecho.
- **Límite flexible:**
  - **Por tiempo:** en segundos (`seg`), minutos (`min`) u horas (`hs`), con barra de progreso y contador regresivo.
  - **Por cantidad de clics:** número exacto de repeticiones.
  - **Hasta detener:** ejecución continua hasta frenarlo manualmente.
- **Espera inicial opcional:** cuenta regresiva de `0s`, `3s` o `5s` antes de comenzar.
- **Atajos globales y seguridad:**
  - `⌘ ⇧ S` — iniciar o detener desde cualquier aplicación.
  - `ESC` — freno de emergencia inmediato mientras está activo.
- **Ventana flotante:** opción para mantener el panel siempre visible y persistencia automática de la última configuración.

## Requisitos

- macOS 14.0 o superior (Apple Silicon / Intel)
- Xcode Command Line Tools (`swiftc`, `iconutil`, `codesign`)

## Compilar y ejecutar

```bash
git clone https://github.com/RanuK12/autoclick-mac.git
cd autoclick-mac
./build.sh
open AutoClick.app
```

El script `build.sh` compila los archivos Swift, genera el ícono nativo `.icns`, empaqueta `AutoClick.app` y lo firma localmente (*ad-hoc*).

## Permiso de Accesibilidad en macOS

Para simular clics de forma segura, macOS requiere habilitar **AutoClick** una sola vez en:

**Ajustes del Sistema → Privacidad y seguridad → Accesibilidad** *(en macOS 27+: Control de dispositivos y acceso a los datos)*.

La propia app detecta automáticamente el estado del permiso y muestra un botón **Dar permiso** cuando falta activarlo.

> **Nota si recompilás el código:** al usar firma local (*ad-hoc*), macOS asocia el permiso al hash de la compilación anterior. Si volvés a ejecutar `./build.sh`, borrá la entrada vieja de **AutoClick** con el botón `−` en Accesibilidad y volvé a agregar `AutoClick.app` con `+`.

## Estructura del proyecto

```text
autoclick-mac/
├── Sources/
│   ├── AutoClickApp.swift      # Entrada de la app, ventana principal y menú
│   ├── AutoClickModel.swift    # Motor de clics (CGEvent), temporizador y atajos globales
│   ├── ContentView.swift       # Interfaz SwiftUI
│   └── OverlayWindows.swift    # Selector de coordenadas en pantalla y mira flotante
├── Resources/
│   └── Info.plist              # Metadatos del bundle macOS
└── build.sh                    # Compilación, generación de ícono y empaquetado .app
```
