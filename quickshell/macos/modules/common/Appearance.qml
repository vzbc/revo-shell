pragma Singleton
pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import Quickshell.Io

Singleton {
    id: root

    // ---- live user preferences (read from userconfig.json; shell reloads on change) ----
    property var userCfg: ({})
    FileView {
        id: cfgFile
        path: "file:///home/revo/.config/quickshell/macos/userconfig.json"
        watchChanges: true
        onLoaded: {
            try {
                var raw = cfgFile.text()
                userCfg = JSON.parse(raw)
            } catch (e) {
                console.warn("Appearance: userconfig parse failed:", e, "len=", cfgFile.text().length)
                userCfg = {}
            }
        }
        onFileChanged: reload()
    }
    property var wallpaperColors: ({})
    FileView {
        id: wallpaperColorFile
        path: "file:///home/revo/.config/hypr/scripts/quickshell/qs_colors.json"
        watchChanges: true
        onLoaded: {
            try { root.wallpaperColors = JSON.parse(wallpaperColorFile.text()) }
            catch (e) { root.wallpaperColors = ({}) }
        }
        onFileChanged: reload()
    }
    function cfgGet(k, d) {
        if (!userCfg || typeof userCfg[k] === "undefined") return d
        return userCfg[k]
    }
    Process { id: cfgWriter; running: false }
    function set(k, v) {
        cfgWriter.command = ["python3", "/home/revo/.config/quickshell/macos/scripts/setcfg.py", k, JSON.stringify(v)]
        cfgWriter.running = true
    }

    readonly property color accent: (userCfg && userCfg.accentColor) ? userCfg.accentColor : "#315bdc"
    readonly property color accentPressed: "#2647ad"
    readonly property color green: "#30d158"
    readonly property color red: "#ff453a"
    readonly property color yellow: "#ffd60a"
    readonly property color orange: "#ff9f0a"

    readonly property color bg: "#1b1b1e"
    readonly property color panelBg: Qt.rgba(0.11, 0.11, 0.13, 0.25)
    readonly property color panelBgGlass: Qt.rgba(0.10, 0.10, 0.12, 0.45)
    readonly property color barGlass: Qt.rgba(0.15, 0.15, 0.18, 0.42)
    readonly property color barHover: Qt.rgba(1, 1, 1, 0.18)
    readonly property color dockGlass: Qt.rgba(0.055, 0.055, 0.065, 0.52)
    readonly property color fieldBg: Qt.rgba(255, 255, 255, 0.08)
    readonly property color fieldHover: Qt.rgba(255, 255, 255, 0.12)
    readonly property color border: Qt.rgba(255, 255, 255, 0.10)

    // ---- macOS Liquid Glass material tokens (faithful to Tahoe) ----
    // Shared material for menubar and Dock context menus.
    readonly property color menuBg: Qt.rgba(0.10, 0.10, 0.12, 0.84)
    readonly property color menuBorder: Qt.rgba(255, 255, 255, 0.24)
    readonly property color menuHighlight: "#315bdc"
    readonly property color popoverBg: Qt.rgba(0.10, 0.10, 0.12, 0.92)
    readonly property color ccBg: Qt.rgba(0.10, 0.10, 0.12, 0.38)
    readonly property color ccBorder: Qt.rgba(255, 255, 255, 0.16)
    readonly property int ccRadius: 28
    readonly property color glassSheen: Qt.rgba(255, 255, 255, 0.14)
    readonly property color glassSheenEdge: Qt.rgba(255, 255, 255, 0.0)

    readonly property color fg: "#f5f5f7"
    readonly property color fgDim: "#b8b8bd"
    readonly property color fgFaint: "#7d7d85"

    readonly property string fontFamily: "SF Pro Display"
    readonly property string fontFamilyHeavy: "SF Pro Display"

    readonly property int barHeight: 24
    readonly property int barRadius: 10
    readonly property int cornerRadius: 18

    // user-controllable shell prefs (consumed by Dock / TopBar / elsewhere)
    property int dockIconSize: cfgGet("dockIconSize", 52)
    property bool dockMagnification: cfgGet("dockMagnification", true)
    property int dockZoom: cfgGet("dockZoom", 55)
    property bool dockAutohide: cfgGet("dockAutohide", false)
    property bool dockIndicators: cfgGet("dockIndicators", true)
    property bool dockShowAnimation: cfgGet("dockShowAnimation", true)
    property bool dockAnimateHide: cfgGet("dockAnimateHide", true)
    property string dockPosition: cfgGet("dockPosition", "bottom")
    property bool menubarWifi: cfgGet("menubarWifi", true)
    property bool menubarBluetooth: cfgGet("menubarBluetooth", true)
    property bool menubarBattery: cfgGet("menubarBattery", true)
    property bool menubarSound: cfgGet("menubarSound", true)
    property bool menubarControlCenter: cfgGet("menubarControlCenter", true)
    property bool menubarSpotlight: cfgGet("menubarSpotlight", true)
    property bool menubarClock: cfgGet("menubarClock", true)
    property bool menubarTray: cfgGet("menubarTray", true)
    property bool darkMode: cfgGet("darkMode", false)
    property bool clock24h: cfgGet("clock24h", false)
    property bool clockSeconds: cfgGet("clockSeconds", false)
    property bool clockDate: cfgGet("clockDate", false)

    // ---- macOS Tahoe Appearance: Liquid Glass + Icon & widget style ----
    property string liquidGlass: cfgGet("liquidGlass", "Clear")
    property real liquidGlassIntensity: {
        var v = Number(cfgGet("liquidGlassIntensity", 0.30))
        if (isNaN(v)) v = 0.30
        return Math.max(0, Math.min(1, v))
    }
    property string iconStyle: cfgGet("iconStyle", "Default")
    property string iconStyleMode: cfgGet("iconStyleMode", "Always")
    property string iconTint: String(cfgGet("iconTint", "#8E8E93"))
    property string iconTintMode: String(cfgGet("iconTintMode", "Wallpaper"))
    property string folderColor: String(cfgGet("folderColor", ""))
    readonly property string wallpaperIconTint: {
        const p = wallpaperColors || ({})
        return String(p.mauve || p.blue || p.teal || "#8E8E93")
    }
    readonly property string activeIconTint: iconTintMode === "Wallpaper" ? wallpaperIconTint : iconTint

    readonly property string effectiveIconStyle: {
        if (iconStyleMode === "Auto") {
            if (iconStyle === "Dark") return darkMode ? "Dark" : "Default"
            if (iconStyle === "Clear") return darkMode ? "Clear" : "Clear"
        }
        return iconStyle
    }

    readonly property bool iconTintActive: effectiveIconStyle === "Tinted" || effectiveIconStyle === "Clear"
    readonly property bool iconClearActive: effectiveIconStyle === "Clear"
    readonly property real iconOpacity: {
        if (effectiveIconStyle === "Clear") return 0.68 + liquidGlassIntensity * 0.24
        if (effectiveIconStyle === "Tinted") return 0.84 + liquidGlassIntensity * 0.14
        return 1.0
    }

    // baked (Python-generated) monochrome icon tint, read by DockApps
    readonly property bool iconTintReady: iconTintActive
    readonly property url iconTintedDir: Qt.resolvedUrl("../../assets/icons/tinted/")

    // ---- Liquid Glass material: Clear = neutral glass, Tinted = accent glass ----
    readonly property bool liquidGlassTinted: liquidGlass === "Tinted"
    readonly property color liquidGlassTint: liquidGlassTinted ? accent : "#121217"
    readonly property real liquidGlassAlpha: liquidGlassTinted
        ? Math.min(0.9, 0.34 + liquidGlassIntensity * 0.50)
        : Math.min(0.85, 0.06 + liquidGlassIntensity * 0.70)

    readonly property url iconsDir: Qt.resolvedUrl("../../assets/icons/")
}
