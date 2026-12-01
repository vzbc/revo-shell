import QtQuick
import QtQuick.Layouts
import QtQuick.Effects
import Quickshell
import Quickshell.Wayland
import Quickshell.Hyprland
import Quickshell.Io
import qs.services
import "../common"

PanelWindow {
        id: root

    // ── 1. الخصائص العادية والمخصصة (يجب أن تكون في البداية معاً) ──
    screen: Quickshell.screens[0]
    anchors {
        bottom: !root.dockVertical
        top: root.dockVertical
        left: root.dockVertical ? root.dockLeft : true
        right: root.dockVertical ? !root.dockLeft : true
    }

    height: root.dockVertical ? root.capsuleWidth + 2 * root.fishPad : root.winThick
    width: root.winThick
    property bool isTrashFull: false

    // ── 2. العناصر المستقلة (تأتي بعد الخصائص مباشرة) ──
    Process {
        id: trashChecker
        command: ["sh", "-c", "ls -A ~/.local/share/Trash/files"]
        running: false
        stdout: StdioCollector {
            onStreamFinished: { root.isTrashFull = text.trim().length > 0; }
        }
    }

    Process {
        id: trashOpener
        command: ["/home/revo/.local/bin/nautilus", "trash:///"]
        running: false
    }

    Process {
        id: minRestoreProc
        running: false
        stdout: StdioCollector {}
    }

    Timer {
        id: trashTimer
        interval: 1500
        running: true
        repeat: true
        triggeredOnStart: true
        onTriggered: { if (!trashChecker.running) trashChecker.running = true; }
    }

    // ── Downloads stack + screenshot items ──
    property bool downloadsOpen: DockApps.downloadsOpen
    property bool fanSuppressNextClick: false
    property var dlItems: []
    property var shotItems: []
    property var seenShots: ({})
    property bool shotsSeeded: false
    property real shotSeedMax: 0
    property bool shotDragging: false
    property bool shotOverTrash: false

    property real fanRowH: 68
    property real fanListH: 220
    property real fanPadX: 24
    property real fanOriginX: 230
    property real fanOriginY: 0

    readonly property var fanModel: root.dlItems.slice(0, 60).map(p => ({ path: p }))

    function refreshDownloads() {
        if (!dlScan.running) dlScan.running = true;
    }

    function setDownloadsOpen(open) {
        DockApps.downloadsOpen = open;
    }

    function isThumb(p) {
        return /\.(png|jpe?g|webp|gif|bmp|svg|avif)$/i.test(p);
    }

    function dlIconFor(p) {
        const e = (p.split(".").pop() || "").toLowerCase();
        if (["mp4", "mkv", "webm", "mov", "avi"].includes(e)) return "video-player.png";
        if (["mp3", "flac", "wav", "ogg", "m4a"].includes(e)) return "elisa.png";
        if (["deb", "rpm", "appimage"].includes(e)) return "app-store.png";
        return "file-doc.svg";
    }

    // PopupWindow.anchor.rect is relative to the Dock window. Keep the stack
    // in those local coordinates so it opens at the folder, not at screen x/y.
    function layoutDownloads() {
        const screen = Quickshell.screens[0];
        const pos = dlSlot.mapToItem(capsule, dlSlot.width / 2, dlSlot.height / 2);
        const n = Math.max(1, root.fanModel.length);
        const w = Math.max(360, Math.min(540, screen.width - 16));
        const headH = 64;
        const padB = 18;
        const listNeed = n * root.fanRowH;
        const visibleRows = 7;
        const maxH = Math.min(screen.height - 28, headH + visibleRows * root.fanRowH + padB);
        const h = Math.min(headH + listNeed + padB, maxH);
        let x, y;
        if (root.dockVertical) {
            x = root.dockLeft ? root.width + 12 : -w - 12;
            y = Math.round(pos.y - h / 2);
            root.fanOriginX = root.dockLeft ? w * 0.46 : w * 0.75;
        } else {
            x = Math.max(8, Math.min(root.width - w - 8, Math.round(pos.x - w / 2)));
            // Keep the stack entirely above the dock capsule. Its last row
            // should never cover the magnification/launch animation below.
            y = Math.round(capsuleBg.y - h - 8);
            root.fanOriginX = Math.max(180, Math.min(w - 105, Math.round(pos.x - x)));
        }
        downloadsFan.implicitWidth = w;
        downloadsFan.implicitHeight = h;
        downloadsFan.anchor.rect.x = x;
        downloadsFan.anchor.rect.y = y;
        root.fanOriginY = pos.y - y;
        root.fanListH = Math.max(72, h - headH - padB);
        return { n: n, w: w, h: h, x: x, y: y };
    }

    // Spread the upper items away from the folder; the lowest item stays
    // closest to the Dock stack icon, like DockCore's fan layout.
    function fanRowX(yInView) {
        const t = Math.max(0, Math.min(1, yInView / Math.max(1, root.fanListH)));
        return 36 * Math.sin(t * Math.PI / 2);
    }

    function openDownloads() {
        const g = root.layoutDownloads();
        root.setDownloadsOpen(true);
        // Ignore a duplicate release delivered while the PopupWindow maps.
        root.fanSuppressNextClick = true;
        root.refreshDownloads();
        DockApps.stackState = "n=" + g.n
            + " panel=" + g.w + "x" + Math.round(g.h)
            + " listH=" + Math.round(root.fanListH)
            + " contentH=" + (g.n * root.fanRowH)
            + " scroll=" + (g.n * root.fanRowH > root.fanListH)
            + " slant=" + Math.round(0.25 * root.fanListH) + "px"
            + " pos=" + g.x + "," + g.y;
        console.log("[DownloadsStack]", DockApps.stackState);
    }

    onDlItemsChanged: {
        if (root.downloadsOpen) root.layoutDownloads();
    }

    onDownloadsOpenChanged: {
        if (root.downloadsOpen) root.refreshDownloads();
    }

    onFanSuppressNextClickChanged: {
        if (root.fanSuppressNextClick) suppressTimer.restart();
    }

    Timer {
        id: suppressTimer
        interval: 400
        onTriggered: root.fanSuppressNextClick = false
    }

    Component.onCompleted: {
        dlScan.running = true;
        DockApps.stackOpen = function() {
            if (root.downloadsOpen) root.setDownloadsOpen(false);
            else root.openDownloads();
        };
        DockApps.iconLocalPos = root.iconLocalPos;
        DockApps.minimizeLocalPos = root.minimizedLocalPos;
    }

    // local centre "x,y" of the Dock icon for a window class (genie target)
    function iconLocalPos(cls) {
        var q = (cls || "").toLowerCase().trim();
        if (!q || !dockRow) return "";
        var kids = dockRow.children;
        for (var i = 0; i < kids.length; i++) {
            var c = kids[i];
            var app = c.app;
            if (!app) continue;
            var pos = root.dockVertical
                ? ((root.dockLeft
                    ? c.x + root.dockIconPad + root.iconBase / 2
                    : c.x + c.width - root.dockIconPad - root.iconBase / 2)
                    + "," + (c.y + c.height / 2))
                : (c.x + c.width / 2) + "," + (c.y + c.height - 14 - root.iconBase / 2);
            var ids = app.appIds || [];
            for (var j = 0; j < ids.length; j++) {
                var id = (ids[j] || "").toLowerCase();
                if (id && (id === q || id.indexOf(q) !== -1 || q.indexOf(id) !== -1))
                    return pos;
            }
            var nm = (app.name || "").toLowerCase();
            var ex = (app.exec || "").toLowerCase();
            if ((nm && (q.indexOf(nm) !== -1 || nm.indexOf(q) !== -1)) ||
                (ex && q.indexOf(ex) !== -1))
                return pos;
        }
        return "";
    }

    function minimizedLocalPos(index) {
        const cfg = (Appearance.userCfg || {}).dock || ({});
        if (cfg.minimizeIntoIcon === true) return "";
        const i = Math.max(0, Math.floor(Number(index) || 0));
        const span = root.slotWidth + root.minSlotExtra;
        const start = root.minStart + i * span;
        const axis = (root.fx(start) + root.fx(start + span)) / 2;
        if (root.dockVertical) {
            const cross = root.dockLeft
                ? 14 + (root.capsuleHeight - 18) / 2
                : root.width - 14 - (root.capsuleHeight - 18) / 2;
            return cross + "," + axis;
        }
        const cross = root.capsuleHeight - 14 - (root.iconBase - 8) / 2;
        return axis + "," + cross;
    }

    Process {
        id: dlScan
        running: false
        command: ["sh", "-c", "find \"$HOME/Downloads\" -mindepth 1 -maxdepth 1 -printf '%T@|%p\\n' 2>/dev/null | sort -rn | head -60"]
        stdout: StdioCollector {
            onStreamFinished: {
                const out = [];
                for (const line of text.trim().split("\n")) {
                    const i = line.indexOf("|");
                    if (i > 0) out.push(line.slice(i + 1));
                }
                // ما نعيد الإنشاء إذا المحتوى ما تغيّر (حتى ما ينحفظ الانميشن)
                const cur = root.dlItems;
                let same = cur.length === out.length;
                if (same) {
                    for (let i = 0; i < out.length; i++) {
                        if (cur[i] !== out[i]) { same = false; break; }
                    }
                }
                if (same) return;
                root.dlItems = out;
            }
        }
    }

    Timer {
        interval: 2500
        running: root.downloadsOpen
        repeat: true
        onTriggered: root.refreshDownloads()
    }

    Process {
        id: shotScan
        running: false
        command: ["sh", "-c", "find \"$HOME/Pictures\" -maxdepth 1 -type f \\( -iname '*hyprshot*' -o -iname 'screenshot*' \\) -printf '%T@|%p\\n' 2>/dev/null | sort -rn | head -15"]
        stdout: StdioCollector {
            onStreamFinished: {
                const entries = [];
                for (const line of text.trim().split("\n")) {
                    const i = line.indexOf("|");
                    if (i > 0) entries.push({ t: parseFloat(line.slice(0, i)), p: line.slice(i + 1) });
                }
                if (!root.shotsSeeded) {
                    const seen = {};
                    for (const e of entries) seen[e.p] = true;
                    root.seenShots = seen;
                    root.shotSeedMax = entries.length > 0 ? entries[0].t : 0;
                    root.shotsSeeded = true;
                    return;
                }
                const fresh = [];
                for (const e of entries) {
                    if (!root.seenShots[e.p] && e.t > root.shotSeedMax) {
                        fresh.push(e.p);
                        root.seenShots[e.p] = true;
                    }
                }
                if (fresh.length === 0) return;
                let items = root.shotItems.slice();
                for (const p of fresh) {
                    items = items.filter(x => x.path !== p);
                    items.unshift({ path: p, name: p.split("/").pop() });
                }
                root.shotItems = items.slice(0, 5);
            }
        }
    }

    Timer {
        id: shotTimer
        interval: 1500
        running: true
        repeat: true
        triggeredOnStart: true
        onTriggered: { if (!shotScan.running) shotScan.running = true; }
    }

    Process {
        id: dlOpener
        running: false
        stdout: StdioCollector {}
    }

    Process {
        id: shotTrash
        running: false
        stdout: StdioCollector {}
        onExited: { if (!trashChecker.running) trashChecker.running = true; }
    }


    // ── الألوان وتصميم الزجاج ──
    readonly property color glassBorder: Qt.rgba(255, 255, 255, 0.25)
    readonly property color glassHighlight: Qt.rgba(255, 255, 255, 0.45)
    readonly property color selectionBg: Qt.rgba(255, 255, 255, 0.22)
    readonly property color hoverBg: Qt.rgba(255, 255, 255, 0.15)
    readonly property color divider: Qt.rgba(255, 255, 255, 0.18)
    readonly property color headerFg: Qt.rgba(255, 255, 255, 0.65)
    readonly property color sFg: "#ffffff"
    readonly property color sFgDim: Qt.rgba(255, 255, 255, 0.85)
    readonly property color accent: "#0c84ff"

    readonly property int slotWidth: Appearance.dockIconSize + 12
    // DockBar: distanceTop 6 + tileSize + distanceBottom 10 (Dock.app init)
    readonly property int capsuleHeight: root.slotWidth + 16
    readonly property int totalSlots: DockApps.dockItems.length + root.shotItems.length + DockApps.minimizedItems.length + 2
    readonly property int sepCount: 1
    readonly property int minSlotExtra: 10
    // DockBar.distanceSides = 8 on each end
    readonly property int capsuleWidth: root.totalSlots * root.slotWidth + root.sepCount * 9 + 16
        + DockApps.minimizedItems.length * root.minSlotExtra
    readonly property string dockPos: Appearance.dockPosition
    readonly property bool dockVertical: root.dockPos !== "bottom"
    readonly property bool dockLeft: root.dockPos === "left"
    readonly property int winThick: root.capsuleHeight + root.iconZoomFactor + root.revealStrip
    // icon sits distanceBottom (10) + tile padding above the platter edge
    readonly property int dockIconPad: 10 + Math.round((root.slotWidth - root.iconBase) / 2)
    property string tipText: ""
    property var tipOwner: null
    property real tipCX: 0
    property real tipCY: 0

    margins {
        bottom: root.dockVertical
            ? Math.max(0, Math.round((Quickshell.screens[0].height - root.capsuleWidth) / 2) - root.fishPad)
            : Math.round(8 + root.hideOffset)
        top: root.dockVertical
            ? Math.max(0, Math.round((Quickshell.screens[0].height - root.capsuleWidth) / 2) - root.fishPad)
            : 0
        left: root.dockVertical
            ? (root.dockLeft ? Math.round(8 + root.hideOffset) : 0)
            : Math.max(0, Math.round((Quickshell.screens[0].width - root.capsuleWidth) / 2) - root.fishPad)
        right: root.dockVertical
            ? (root.dockLeft ? 0 : Math.round(8 + root.hideOffset))
            : Math.max(0, Math.round((Quickshell.screens[0].width - root.capsuleWidth) / 2) - root.fishPad)
    }
   color: "transparent"
    WlrLayershell.namespace: "macos:dock"

    readonly property int iconZoomFactor: Appearance.dockMagnification ? Math.round(Appearance.dockZoom) : 0
    readonly property int revealStrip: 6

    // ── macOS 27 Dock magnification ("fish"), decoded from Dock.app ─────────
    //   -[DockBar fSize]     = 3.0   -> fishSize  R = 3 × tileSize
    //   -[DockBar fishSpeed] = 42.0  -> ramp ms  = floor(42·ln(1 + |Δ|/2) + 1)
    //   -[DockBar moveSpeed] = 350   -> ramp ms while dragging
    //   realScale M = ((largeSize − tileSize)/2) / sin(π·tileSize / 4R) × fish
    //   every tile edge x maps to  x + M·sin(π·(x − fishCenter) / 2R)  (|d| < R)
    //                          or  x ± M                                (|d| ≥ R)
    //   fishCenter = pointer position clamped to [barLeft, barRight]
    readonly property real fishFSize: 3.0
    readonly property real fishSpeed: 42.0
    readonly property real fishMoveSpeed: 350.0
    readonly property bool fishEnabled: Appearance.dockMagnification && root.iconZoomFactor > 0
    readonly property real fishPitch: root.slotWidth
    readonly property real fishLargePitch: root.slotWidth * (root.iconBase + root.iconZoomFactor) / root.iconBase
    readonly property real fishSizeR: root.fishFSize * root.fishPitch
    readonly property real fishMaxScale: root.fishEnabled
        ? ((root.fishLargePitch - root.fishPitch) * 0.5) / Math.sin(Math.PI * root.fishPitch / (4 * root.fishSizeR))
        : 0
    readonly property int fishPad: Math.ceil(root.fishMaxScale) + 2
    property real fish: 0
    readonly property real realScale: root.fishMaxScale * root.fish
    readonly property real currentFish: (root.fishLargePitch - root.fishPitch) * root.fish
    property real fishCenter: 0
    readonly property real barStart: root.fishPad                       // unmagnified platter start
    readonly property real barEnd: root.fishPad + root.capsuleWidth
    readonly property real rowBase: root.fishPad + 8                     // first tile edge

    function fx(x) {
        if (root.realScale <= 0) return x;
        const d = x - root.fishCenter;
        if (d <= -root.fishSizeR) return x - root.realScale;
        if (d >= root.fishSizeR) return x + root.realScale;
        return x + root.realScale * Math.sin(Math.PI * d / (2 * root.fishSizeR));
    }
    function magLen(start, len) { return root.fx(start + len) - root.fx(start); }

    // unmagnified tile starts along the dock axis (row order of dockRow)
    readonly property real sepStart: root.rowBase + DockApps.dockItems.length * root.slotWidth
    readonly property real dlStart: root.sepStart + 9
    readonly property real minStart: root.dlStart + root.slotWidth
    readonly property real shotStart: root.minStart + DockApps.minimizedItems.length * (root.slotWidth + root.minSlotExtra)
    readonly property real trashStart: root.shotStart + root.shotItems.length * root.slotWidth

    NumberAnimation {
        id: fishAnim
        target: root
        property: "fish"
        easing.type: Easing.Linear          // DockFloatAnimatedProperty easing 0
    }
    function setFishing(on) {
        const to = (on && root.fishEnabled) ? 1 : 0;
        if (fishAnim.running && fishAnim.to === to) return;
        if (!fishAnim.running && root.fish === to) return;
        const target = to === 1 ? root.fishLargePitch : root.fishPitch;
        const delta = Math.abs(target - (root.fishPitch + root.currentFish));
        fishAnim.stop();
        fishAnim.from = root.fish;
        fishAnim.to = to;
        fishAnim.duration = root.dragSourceIndex !== -1
            ? root.fishMoveSpeed
            : Math.floor(root.fishSpeed * Math.log(1 + delta * 0.5) + 1);
        fishAnim.start();
    }

    function updateFishCenter(position) {
        const p = root.dockVertical ? position.y : position.x;
        root.fishCenter = Math.max(root.barStart, Math.min(root.barEnd, p));
    }

    HoverHandler {
        id: fishHover
        onPointChanged: {
            if (!fishHover.hovered) return;
            root.updateFishCenter(fishHover.point.position);
        }
        onHoveredChanged: {
            // Seed the fisheye from the actual entry point before beginning
            // the scale animation. Otherwise it starts at the stale/default
            // center (the first Dock icon) and visibly sweeps in one direction.
            if (fishHover.hovered)
                root.updateFishCenter(fishHover.point.position);
            root.setFishing(fishHover.hovered);
        }
    }

    // input only where the Dock is (platter, plus the magnified band while fishing)
    Item {
        id: dockHitArea
        readonly property bool full: (Appearance.dockAutohide && root.hideOffset < 0)
            || root.dragSourceIndex !== -1 || root.shotDragging || root.menuOpen
        // thickness across the dock: platter, plus the magnified band while fishing
        readonly property real thick: root.capsuleHeight + (root.fish > 0 ? root.iconZoomFactor : 0)
        readonly property real a0: root.fx(root.barStart)
        readonly property real a1: root.fx(root.barEnd)
        x: full ? 0 : root.dockVertical ? (root.dockLeft ? 0 : parent.width - thick) : a0
        y: full ? 0 : root.dockVertical ? a0 : parent.height - thick
        width: full ? parent.width : root.dockVertical ? thick : a1 - a0
        height: full ? parent.height : root.dockVertical ? a1 - a0 : thick
    }
    mask: Region { item: dockHitArea }
    property real hideOffset: Appearance.dockAutohide && !rootReveal.hovered
        ? -(root.winThick - root.revealStrip) - 8 : 0
    Behavior on hideOffset {
        enabled: Appearance.dockAnimateHide
        NumberAnimation { duration: 260; easing.type: Easing.OutCubic }
    }
    HoverHandler { id: rootReveal }
    readonly property int iconBase: Appearance.dockIconSize
    property int instantHoveredIndex: -1
    property real instantHoveredFraction: 0.5
    property bool menuOpen: false
    property int menuSlotIndex: -1
    property var menuTarget: null
    readonly property var menuSlot: root.menuSlotIndex >= 0 && root.menuSlotIndex < DockApps.dockItems.length
        ? DockApps.dockItems[root.menuSlotIndex] : null

    property int dragSourceIndex: -1
    property int dragTargetIndex: -1

    readonly property string activeAppId: ToplevelManager.activeToplevel?.appId ?? ""
    function isActiveApp(slot) {
        return root.activeAppId !== "" && slot.app.appIds.includes(root.activeAppId);
    }

    function tipShow(iconItem, text) {
        if (root.dragSourceIndex !== -1 || !iconItem) return;
        root.tipOwner = iconItem;
        root.tipText = text;
        const c = iconItem.mapToItem(null, iconItem.width / 2, iconItem.height / 2);
        if (root.dockVertical) {
            const est = Math.max(48, text.length * 6 + 16);
            root.tipCX = root.dockLeft ? root.width + 6 + est / 2 : -6 - est / 2;
            root.tipCY = c.y;
        } else {
            const top = iconItem.mapToItem(null, 0, 0);
            root.tipCX = c.x;
            root.tipCY = top.y - 19;
        }
    }
    function tipHide(iconItem) {
        if (root.tipOwner === iconItem) {
            root.tipText = "";
            root.tipOwner = null;
        }
    }

    function openSlotMenu(slot) {
        if (!DockApps.isRunning(slot.app.appIds)) return;
        root.menuSlotIndex = slot.index;
        root.menuTarget = slot.app;
        if (root.dockVertical) {
            const g = slot.mapToItem(null, 0, slot.height / 2);
            const side = Math.max(0, (Quickshell.screens[0].height - root.capsuleWidth) / 2);
            slotMenu.relativeX = root.dockLeft ? root.width + 8 : -slotMenu.width - 8;
            slotMenu.relativeY = Math.max(6 - side,
                Math.min(root.height + side - slotMenu.height - 6, g.y - slotMenu.height / 2));
        } else {
            const pos = slot.mapToItem(null, slot.width / 2, 0);
            slotMenu.relativeX = Math.max(6, Math.min(root.width - slotMenu.width - 6, pos.x - slotMenu.width / 2));
            slotMenu.relativeY = -(slotMenu.height + 12);
        }
        ShellController.closeAll();
            root.setDownloadsOpen(false);
        root.menuOpen = true;
    }

    onMenuOpenChanged: {
        if (root.menuOpen) {
            GlobalFocusGrab.addDismissable(slotMenu);
        } else {
            GlobalFocusGrab.removeDismissable(slotMenu);
            root.menuSlotIndex = -1;
        }
    }

    Connections {
        target: GlobalFocusGrab
        function onDismissed() {
            root.menuOpen = false;
        }
    }

    // ── مكون الزجاج المعدل ليتناسب مع Quickshell ──
    component ShaderLiquidGlass: Item {
        id: glass

        property real radius: 26
        property real roundness: 7.5
        property color tint: "#1e1e24" // لون داكن شفاف افتراضي متناسق
        property real tintAlpha: 0.65
        property bool solidMode: false
        // true => follow the Appearance "Liquid Glass" setting (Clear / Tinted + intensity)
        property bool followSetting: true
        property real alphaBoost: 0
        // Glass rendered by the compositor (hyprliquid "apple_glass"): keep
        // only a near-invisible fill so the surface alpha still defines the
        // glass shape, and let the compositor draw rim/refraction.
        property bool compositorGlass: false

        readonly property color effTint: followSetting ? Appearance.liquidGlassTint : tint
        readonly property real effAlpha: followSetting
            ? Math.min(0.95, Appearance.liquidGlassAlpha + alphaBoost)
            : tintAlpha

        property real _mouseU: -1
        property real _mouseV: -1
        property real _mouseFade: 0

        Behavior on _mouseFade {
            NumberAnimation { duration: 180; easing.type: Easing.OutQuad }
        }

        readonly property var wallpaperItem: null
        readonly property bool active: false

      Rectangle {
            id: capsuleBg
            anchors.fill: parent
            radius: glass.radius
            color: glass.compositorGlass ? Qt.rgba(1, 1, 1, 0.012)
                 : Qt.rgba(glass.effTint.r, glass.effTint.g, glass.effTint.b, glass.effAlpha)
        }
        // Liquid Glass highlight: light falls from the top edge and fades
        // down the sides (SwiftUI Material.Layer.SDFLayer.GlassHighlight)
        Rectangle {
            visible: !glass.compositorGlass
            anchors.fill: parent
            radius: glass.radius
            color: "transparent"
            border.width: 1
            border.color: Qt.rgba(1, 1, 1, 0.42)
            layer.enabled: true
            layer.effect: MultiEffect {
                maskEnabled: true
                maskSource: rimFade
            }
        }
        Item {
            id: rimFade
            anchors.fill: parent
            visible: false
            layer.enabled: true
            Rectangle {
                anchors.fill: parent
                gradient: Gradient {
                    GradientStop { position: 0.0; color: Qt.rgba(1, 1, 1, 1.0) }
                    GradientStop { position: 0.45; color: Qt.rgba(1, 1, 1, 0.30) }
                    GradientStop { position: 1.0; color: Qt.rgba(1, 1, 1, 0.55) }
                }
            }
        }
        // soft inner sheen across the upper half
        Rectangle {
            visible: !glass.compositorGlass
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.top: parent.top
            anchors.margins: 1
            height: parent.height * 0.5
            radius: glass.radius - 1
            gradient: Gradient {
                GradientStop { position: 0.0; color: Qt.rgba(1, 1, 1, 0.10) }
                GradientStop { position: 1.0; color: Qt.rgba(1, 1, 1, 0.0) }
            }
        }
    }

    PopupWindow {
        id: nameTip
        parentWindow: root
        screen: Quickshell.screens[0]
        color: "transparent"
        implicitWidth: tipLabel.width + 16
        implicitHeight: 22
        visible: root.tipText !== "" && root.dragSourceIndex === -1 && !root.shotDragging
        anchor.rect.x: root.tipCX - width / 2
        anchor.rect.y: root.tipCY - height / 2

        Rectangle {
            anchors.fill: parent
            radius: 6
            color: Qt.rgba(0, 0, 0, 0.9)
            border.color: Qt.rgba(255, 255, 255, 0.15)
            border.width: 1
            Text {
                id: tipLabel
                anchors.centerIn: parent
                text: root.tipText
                font { family: "SF Pro Display"; pixelSize: 11; weight: Font.Medium }
                color: "#ffffff"
            }
        }
    }

    PopupWindow {
        id: slotMenu
        parentWindow: root
        screen: Quickshell.screens[0]
        width: 220
        height: menuCol.implicitHeight + 12
        visible: root.menuOpen
        color: "transparent"

        ShaderLiquidGlass {
            id: popupGlass
            anchors.fill: parent
            radius: 14
            followSetting: false
            tint: Appearance.menuBg
            tintAlpha: 0.76

            MouseArea {
                anchors.fill: parent
                hoverEnabled: true
                acceptedButtons: Qt.NoButton
                propagateComposedEvents: true
                onPositionChanged: (mouse) => {
                    popupGlass._mouseU = mouse.x / Math.max(1, popupGlass.width)
                    popupGlass._mouseV = mouse.y / Math.max(1, popupGlass.height)
                    popupGlass._mouseFade = 1
                }
                onEntered: popupGlass._mouseFade = 1
                onExited: { popupGlass._mouseFade = 0; popupGlass._mouseU = -1; popupGlass._mouseV = -1; }
            }

            ColumnLayout {
                id: menuCol
                anchors.fill: parent
                anchors.margins: 6
                spacing: 2

                component MenuLabel: Rectangle {
                    id: label
                    property string text: ""
                    Layout.fillWidth: true
                    Layout.preferredHeight: 24
                    radius: 6
                    color: "transparent"
                    Text {
                        anchors.left: parent.left
                        anchors.leftMargin: 10
                        anchors.verticalCenter: parent.verticalCenter
                        text: label.text
                        font { family: Appearance.fontFamily; pixelSize: 11; weight: Font.DemiBold }
                        color: root.headerFg
                        elide: Text.ElideRight
                        width: parent.width - 20
                    }
                }

                component MenuItem: Rectangle {
                    id: item
                    property string label: ""
                    property var onClick: null
                    Layout.fillWidth: true
                    Layout.preferredHeight: 26
                    radius: 6
                    color: "transparent"
                    Text {
                        anchors.left: parent.left
                        anchors.leftMargin: 10
                        anchors.verticalCenter: parent.verticalCenter
                        text: item.label
                        font { family: Appearance.fontFamily; pixelSize: 13 }
                        color: root.sFg
                    }
                    MouseArea {
                        anchors.fill: parent
                        hoverEnabled: true
                        onEntered: item.color = root.hoverBg
                        onExited: item.color = "transparent"
                        onClicked: {
                            root.menuOpen = false;
                            if (item.onClick) item.onClick();
                        }
                    }
                }

                component MenuSeparator: Rectangle {
                    Layout.fillWidth: true
                    Layout.preferredHeight: 1
                    Layout.topMargin: 3
                    Layout.bottomMargin: 3
                    color: root.divider
                }

                MenuLabel { text: root.menuSlot ? root.menuSlot.name : "" }
                MenuSeparator {}

                MenuItem {
                    label: "Open"
                    visible: !root.menuTarget || !DockApps.isRunning(root.menuTarget.appIds)
                    onClick: () => {
                        if (root.menuTarget) {
                            if (typeof root.menuTarget.launch === "function") root.menuTarget.launch();
                            else if (root.menuTarget.exec) Apps.launch(root.menuTarget.exec);
                        }
                    }
                }
                MenuItem {
                    label: "Quit"
                    visible: root.menuTarget && DockApps.isRunning(root.menuTarget.appIds)
                    onClick: () => { if (root.menuTarget) DockApps.quitApp(root.menuTarget.appIds); }
                }
                MenuItem {
                    label: "Force Quit…"
                    visible: root.menuTarget && DockApps.isRunning(root.menuTarget.appIds)
                    onClick: () => { if (root.menuTarget) DockApps.forceKillApp(root.menuTarget.appIds); }
                }

                MenuSeparator {}

                MenuItem {
                    readonly property bool pinned: root.menuTarget ? DockApps.isPinned(root.menuTarget.appIds[0]) : false
                    label: pinned ? "✓ Keep in Dock" : "Keep in Dock"
                    onClick: () => {
                        if (!root.menuTarget) return;
                        if (pinned) {
                            DockApps.unpinApp(root.menuTarget);
                        } else {
                            DockApps.pinApp(root.menuTarget);
                        }
                    }
                }
                MenuItem { label: "Open at Login"; onClick: () => {} }
                MenuItem { label: "Show in Finder"; onClick: () => {} }
            }
        }
    }

  Item {
    id: capsule
    anchors.fill: parent

    PopupWindow {
        id: downloadsFan
        anchor.window: root
        implicitWidth: 360
        implicitHeight: 300
        visible: root.downloadsOpen || fanStage.t > 0.01
        color: "transparent"

        Item {
            id: fanStage
            anchors.fill: parent
            property real t: root.downloadsOpen ? 1 : 0
            opacity: t
            scale: 0.9 + 0.1 * t
            transformOrigin: Item.Bottom
            Behavior on t {
                NumberAnimation { duration: root.downloadsOpen ? 260 : 420; easing.type: Easing.OutCubic }
            }

            // ── زر Open in Finder الدائري (سهم داخل مربع) ──
            Rectangle {
                id: fanFinderBtn
                anchors.top: parent.top
                anchors.topMargin: 12
                x: root.fanOriginX
                    + (root.dockVertical && !root.dockLeft ? -36 : 36)
                    - width / 2
                width: 56
                height: 56
                radius: 28
                color: fanFinderHover.hovered
                    ? Qt.rgba(0.56, 0.58, 0.61, 0.84)
                    : Qt.rgba(0.34, 0.36, 0.39, 0.72)
                border.color: Qt.rgba(1, 1, 1, 0.35)
                border.width: 1

                HoverHandler { id: fanFinderHover }

                Canvas {
                    anchors.centerIn: parent
                    width: 30
                    height: 30
                    onPaint: {
                        const c = getContext("2d");
                        c.reset();
                        c.fillStyle = "#f4f4f4";
                        c.beginPath();
                        c.moveTo(5, 20);
                        c.bezierCurveTo(5, 12, 10, 8, 19, 8);
                        c.lineTo(16, 4);
                        c.lineTo(26, 9);
                        c.lineTo(18, 17);
                        c.lineTo(19, 12);
                        c.bezierCurveTo(13, 12, 10, 15, 10, 21);
                        c.closePath();
                        c.fill();
                    }
                }

                MouseArea {
                    anchors.fill: parent
                    onClicked: {
                        dlOpener.command = ["/home/revo/.local/bin/nautilus", "--new-window", "file:///home/revo/Downloads"];
                        dlOpener.running = true;
                        root.setDownloadsOpen(false);
                    }
                }
            }

            Rectangle {
                id: fanFinderLabel
                x: fanFinderBtn.x - width - 12
                anchors.verticalCenter: fanFinderBtn.verticalCenter
                width: 138
                height: 30
                radius: 15
                color: Qt.rgba(0, 0, 0, 0.24)
                border.color: Qt.rgba(1, 1, 1, 0.14)
                border.width: 1

                Text {
                    anchors.left: parent.left
                    anchors.leftMargin: 14
                    anchors.verticalCenter: parent.verticalCenter
                    text: "Open in Finder"
                    font { family: Appearance.fontFamily; pixelSize: 12; weight: Font.Medium }
                    color: "#ffffff"
                }

                MouseArea {
                    anchors.fill: parent
                    onClicked: {
                        dlOpener.command = ["/home/revo/.local/bin/nautilus", "--new-window", "file:///home/revo/Downloads"];
                        dlOpener.running = true;
                        root.setDownloadsOpen(false);
                    }
                }
            }

            Flickable {
                id: fanFlick
                anchors.top: fanFinderBtn.bottom
                anchors.topMargin: 14
                anchors.bottom: parent.bottom
                anchors.bottomMargin: 14
                anchors.left: parent.left
                anchors.leftMargin: root.fanPadX
                anchors.right: parent.right
                anchors.rightMargin: root.fanPadX + 18
                contentWidth: width
                contentHeight: fanCol.implicitHeight
                clip: true
                boundsBehavior: Flickable.StopAtBounds
                flickableDirection: Flickable.VerticalFlick

                HoverHandler { id: fanFlickHover }

                Column {
                    id: fanCol
                    width: fanFlick.width

                    Repeater {
                        model: root.fanModel
                        delegate: Item {
                            id: fanItem
                            required property int index
                            required property var modelData
                            width: fanCol.width
                            height: root.fanRowH
                            x: 0
                            readonly property real fanSpread:
                                36 - root.fanRowX(fanItem.y - fanFlick.contentY)

                            // ── انميشن الظهور: يطلع من الدوك بالتتابع (الأسفل أولاً) ──
                            property real appearT: root.downloadsOpen ? 1 : 0
                            opacity: Math.min(1, fanItem.appearT * 2.5)
                            transform: [
                                Translate {
                                    x: (1 - fanItem.appearT)
                                        * (root.fanOriginX - fanFlick.x - fanIcon.x - fanIcon.width / 2)
                                    y: (1 - fanItem.appearT)
                                        * (root.fanOriginY - fanFlick.y
                                            - (fanItem.y - fanFlick.contentY) - fanItem.height / 2)
                                },
                                Scale {
                                    origin.x: fanItem.width / 2
                                    origin.y: fanItem.height
                                    xScale: 0.6 + 0.4 * fanItem.appearT
                                    yScale: 0.6 + 0.4 * fanItem.appearT
                                }
                            ]
                            Behavior on appearT {
                                SequentialAnimation {
                                    PauseAnimation {
                                        duration: root.downloadsOpen
                                            ? 40 + Math.max(0, 6 - Math.min(fanItem.index, 6)) * 48
                                            : 0
                                    }
                                    NumberAnimation { duration: 420; easing.type: Easing.OutQuint }
                                }
                            }

                            HoverHandler { id: rowHover }

                            Image {
                                anchors.centerIn: fanIcon
                                width: fanIcon.width + 24
                                height: fanIcon.height + 24
                                source: DockApps.iconsDir + "downloads/macos27/stackitemshadow.png"
                                fillMode: Image.PreserveAspectFit
                                opacity: 0.48
                                asynchronous: true
                            }

                            Rectangle {
                                id: fanIcon
                                readonly property bool thumbBg: root.isThumb(fanItem.modelData.path)
                                anchors.verticalCenter: parent.verticalCenter
                            x: root.dockVertical
                                    ? (root.dockLeft
                                        ? root.fanOriginX - fanFlick.x - width / 2 + fanItem.fanSpread
                                        : root.fanOriginX - fanFlick.x - width / 2 - fanItem.fanSpread)
                                    : root.fanOriginX - fanFlick.x - width / 2 + fanItem.fanSpread
                                width: 58
                                height: 64
                                radius: 8
                                color: fanIcon.thumbBg ? "#1c1c1e" : "transparent"
                                border.color: Qt.rgba(1, 1, 1, 0.18)
                                border.width: fanIcon.thumbBg ? 1 : 0
                                clip: true

                                Image {
                                    anchors.fill: parent
                                    anchors.margins: fanIcon.thumbBg ? 2 : 0
                                    source: fanIcon.thumbBg
                                        ? "file://" + encodeURI(fanItem.modelData.path)
                                        : DockApps.iconSource(root.dlIconFor(fanItem.modelData.path))
                                    fillMode: fanIcon.thumbBg ? Image.PreserveAspectCrop : Image.PreserveAspectFit
                                    asynchronous: true
                                    mipmap: true
                                }
                            }

                            Rectangle {
                                id: fanPill
                                anchors.right: fanIcon.left
                                anchors.rightMargin: 8
                                anchors.verticalCenter: parent.verticalCenter
                                height: 26
                                width: Math.min(fanPillText.implicitWidth + 20, fanCol.width - 160)
                                radius: 13
                                color: rowHover.hovered ? Qt.rgba(0.70, 0.80, 0.94, 0.32)
                                    : Qt.rgba(0.08, 0.09, 0.11, 0.62)
                                border.color: Qt.rgba(1, 1, 1, 0.14)
                                border.width: 1

                                Text {
                                    id: fanPillText
                                    anchors.centerIn: parent
                                    width: parent.width - 16
                                    horizontalAlignment: Text.AlignHCenter
                                    elide: Text.ElideRight
                                    text: fanItem.modelData.path.split("/").pop()
                                    font { family: Appearance.fontFamily; pixelSize: 11; weight: Font.Medium }
                                    color: "#ffffff"
                                }
                            }

                            MouseArea {
                                anchors.fill: parent
                                onClicked: {
                                    dlOpener.command = ["/usr/bin/xdg-open", fanItem.modelData.path];
                                    dlOpener.running = true;
                                    root.setDownloadsOpen(false);
                                }
                            }
                        }
                    }
                }
            }

            Rectangle {
                id: fanScrollBar
                visible: fanCol.implicitHeight > fanFlick.height + 4
                x: fanFlick.x + fanFlick.width + 6
                y: fanFlick.y + (fanFlick.height - height)
                   * (fanFlick.contentY / Math.max(1, fanCol.implicitHeight - fanFlick.height))
                width: 3
                height: Math.max(28, fanFlick.height * fanFlick.height / fanCol.implicitHeight)
                radius: 1.5
                color: Qt.rgba(0, 0, 0, 0.4)
                opacity: (fanFlick.moving || fanFlickHover.hovered) ? 1 : 0
                Behavior on opacity { NumberAnimation { duration: 150 } }
            }
        }
    }

    DockGlass {
        id: capsuleBg
        anchors.bottom: root.dockVertical ? undefined : parent.bottom
        anchors.left: root.dockVertical && root.dockLeft ? parent.left : undefined
        anchors.right: root.dockVertical && !root.dockLeft ? parent.right : undefined
        x: root.dockVertical ? 0 : root.fx(root.barStart)
        y: root.dockVertical ? root.fx(root.barStart) : 0
        height: root.dockVertical ? root.fx(root.barEnd) - root.fx(root.barStart) : root.capsuleHeight
        width: root.dockVertical ? root.capsuleHeight : root.fx(root.barEnd) - root.fx(root.barStart)
        radius: 24      // -[DockGlassMaterialLayerController] setCornerRadius: 24
    }


        MouseArea {
            id: capsuleMouse
            anchors.fill: parent
            hoverEnabled: true
            acceptedButtons: Qt.NoButton
            propagateComposedEvents: true
        }

        GridLayout {
            id: dockRow
            x: root.dockVertical ? 0 : root.fx(root.rowBase)
            y: root.dockVertical ? root.fx(root.rowBase) : 0
            width: root.dockVertical ? parent.width : implicitWidth
            height: root.dockVertical ? implicitHeight : parent.height
            columns: root.dockVertical ? 1 : 256
            rowSpacing: 0
            columnSpacing: 0
            z: 2

                        component DockSeparator: Rectangle {
                Layout.preferredWidth: root.dockVertical ? root.capsuleHeight - 30 : 1
                Layout.preferredHeight: root.dockVertical ? 1 : root.capsuleHeight - 30
                readonly property real k: root.magLen(root.sepStart, 9) / 9
                Layout.leftMargin: root.dockVertical ? (root.dockLeft ? 15 : 0) : 4 * k
                Layout.rightMargin: root.dockVertical ? (root.dockLeft ? 0 : 15) : 4 * k
                Layout.topMargin: root.dockVertical ? 4 * k : 0
                Layout.bottomMargin: root.dockVertical ? 4 * k : 15
                Layout.alignment: root.dockVertical
                    ? (root.dockLeft ? Qt.AlignLeft : Qt.AlignRight)
                    : Qt.AlignBottom
                color: root.divider
                radius: 0.5
            }

            // نافذة مصغّرة بالجيني: مصغّرة آخر حالة مرئية + شارة التطبيق
            component MinSlot: Item {
                required property var modelData
                required property int index
                readonly property real magLen: root.magLen(root.minStart + index * (root.slotWidth + root.minSlotExtra), root.slotWidth + root.minSlotExtra)
                Layout.preferredWidth: root.dockVertical ? parent.width : magLen
                Layout.preferredHeight: root.dockVertical ? magLen : root.capsuleHeight
                Layout.alignment: Qt.AlignBottom

                Rectangle {
                    id: thumbFrame
                    anchors.horizontalCenter: root.dockVertical ? null : parent.horizontalCenter
                    anchors.bottom: root.dockVertical ? null : parent.bottom
                    anchors.bottomMargin: root.dockVertical ? 0 : 14
                    anchors.verticalCenter: root.dockVertical ? parent.verticalCenter : null
                    anchors.left: root.dockVertical && root.dockLeft ? parent.left : null
                    anchors.right: root.dockVertical && !root.dockLeft ? parent.right : null
                    anchors.leftMargin: root.dockVertical && root.dockLeft ? 14 : 0
                    anchors.rightMargin: root.dockVertical && !root.dockLeft ? 14 : 0
                    width: root.dockVertical ? root.capsuleHeight - 18 : root.iconBase + 14
                    height: root.dockVertical ? root.iconBase - 8 : root.iconBase - 8
                    radius: 6
                    color: "#1c1c1e"
                    border.color: Qt.rgba(255, 255, 255, 0.28)
                    border.width: 1
                    clip: true

                    Image {
                        anchors.fill: parent
                        source: modelData.thumb ? "file://" + modelData.thumb : ""
                        fillMode: Image.PreserveAspectCrop
                        asynchronous: true
                        mipmap: true
                        smooth: true
                    }
                }

                Image {
                    id: appBadge
                    anchors.right: thumbFrame.right
                    anchors.bottom: thumbFrame.bottom
                    width: 16
                    height: 16
                    source: DockApps.iconSource(DockApps.iconForClass(modelData.cls) || "Placeholder.png")
                    asynchronous: true
                    mipmap: true
                    smooth: true
                }

                HoverHandler {
                    id: minHover
                    onHoveredChanged: {
                        if (minHover.hovered) root.tipShow(thumbFrame, modelData.title || modelData.cls);
                        else root.tipHide(thumbFrame);
                    }
                }

                MouseArea {
                    anchors.fill: parent
                    onClicked: {
                        minRestoreProc.running = false;
                        minRestoreProc.command = ["python3", DockApps.minScript, "restore", modelData.addr];
                        minRestoreProc.running = true;
                    }
                }
            }


            component DockSlot: Item {
                id: slot
                required property var modelData
                required property int index
                readonly property real magLen: root.magLen(root.rowBase + slot.index * root.slotWidth, root.slotWidth)
                Layout.preferredWidth: root.dockVertical ? parent.width : slot.magLen
                Layout.preferredHeight: root.dockVertical ? slot.magLen : parent.height

                property real dragXOffset: 0
                property real shiftOffset: {
                    if (root.dragSourceIndex === -1 || root.dragTargetIndex === -1) return 0;
                    if (slot.index === root.dragSourceIndex) return 0;
                    if (root.dragSourceIndex < root.dragTargetIndex) {
                        if (slot.index > root.dragSourceIndex && slot.index <= root.dragTargetIndex) {
                            return -root.slotWidth;
                        }
                    } else if (root.dragSourceIndex > root.dragTargetIndex) {
                        if (slot.index >= root.dragTargetIndex && slot.index < root.dragSourceIndex) {
                            return root.slotWidth;
                        }
                    }
                    return 0;
                }

                Behavior on shiftOffset {
                    NumberAnimation { duration: 150; easing.type: Easing.OutQuad }
                }

                transform: Translate {
                    x: root.dockVertical ? 0
                        : (slot.index === root.dragSourceIndex ? slot.dragXOffset : slot.shiftOffset)
                    y: root.dockVertical
                        ? (slot.index === root.dragSourceIndex ? slot.dragXOffset : slot.shiftOffset)
                        : 0
                }

                z: slot.index === root.dragSourceIndex ? 100 : (slot.magScale > 1.001 ? 10 : 0)

                readonly property var app: slot.modelData

                // magnified tile length / tile length (Dock fisheye)
                readonly property real magScale: slot.magLen / root.slotWidth
                property real bounceScale: 1.0
                property real bounceLift: 0.0
                property bool launching: false


                onLaunchingChanged: {
                    if (launching) {
                        launchBounce.start();
                    } else {
                        launchBounce.stop();
                        bounceScale = 1.0;
                        bounceLift = 0.0;
                    }
                }

                onIsRunningChanged: {
                    if (slot.launching && DockApps.isRunning(slot.app.appIds)) {
                        slot.launching = false;
                    }
                }

                property bool isRunning: DockApps.isRunning(slot.app.appIds)

                ParallelAnimation {
                    id: launchBounce
                    loops: Animation.Infinite
                    running: false
                    SequentialAnimation {
                        NumberAnimation {
                            target: slot; property: "bounceScale"
                            to: 1.22; duration: 90; easing.type: Easing.OutQuad
                        }
                        NumberAnimation {
                            target: slot; property: "bounceScale"
                            to: 1.0; duration: 340; easing.type: Easing.OutBounce
                        }
                    }
                    SequentialAnimation {
                        NumberAnimation {
                            target: slot; property: "bounceLift"
                            to: 12; duration: 90; easing.type: Easing.OutQuad
                        }
                        NumberAnimation {
                            target: slot; property: "bounceLift"
                            to: 0; duration: 340; easing.type: Easing.OutBounce
                        }
                    }
                }

                function bounce() {
                    bounceAnim.restart();
                }

                ParallelAnimation {
                    id: bounceAnim
                    running: false
                    onFinished: { slot.bounceScale = 1.0; slot.bounceLift = 0.0; }
                    SequentialAnimation {
                        NumberAnimation {
                            target: slot; property: "bounceScale"
                            to: 1.22; duration: 90; easing.type: Easing.OutQuad
                        }
                        NumberAnimation {
                            target: slot; property: "bounceScale"
                            to: 1.0; duration: 340; easing.type: Easing.OutBounce
                        }
                    }
                    SequentialAnimation {
                        NumberAnimation {
                            target: slot; property: "bounceLift"
                            to: 12; duration: 90; easing.type: Easing.OutQuad
                        }
                        NumberAnimation {
                            target: slot; property: "bounceLift"
                            to: 0; duration: 340; easing.type: Easing.OutBounce
                        }
                    }
                }

                Rectangle {
                    id: activeGlow
                    x: icon.x - 8
                    y: icon.y - 7
                    width: icon.width + 16
                    height: icon.height + 10
                    radius: 13
                    color: root.selectionBg
                    visible: opacity > 0
                    opacity: root.isActiveApp(slot) ? 1 : 0
                    Behavior on opacity { NumberAnimation { duration: 150 } }
                }

                Image {
                    id: icon
                    anchors.horizontalCenter: root.dockVertical ? null : parent.horizontalCenter
                    anchors.bottom: root.dockVertical ? null : parent.bottom
                    anchors.bottomMargin: root.dockVertical ? 0 : root.dockIconPad + slot.bounceLift
                    anchors.verticalCenter: root.dockVertical ? parent.verticalCenter : null
                    anchors.left: root.dockVertical && root.dockLeft ? parent.left : null
                    anchors.right: root.dockVertical && !root.dockLeft ? parent.right : null
                    anchors.leftMargin: root.dockVertical && root.dockLeft ? root.dockIconPad + slot.bounceLift : 0
                    anchors.rightMargin: root.dockVertical && !root.dockLeft ? root.dockIconPad + slot.bounceLift : 0
                    width: root.iconBase * slot.magScale
                    height: root.iconBase * slot.magScale
                    scale: slot.bounceScale
                    transformOrigin: root.dockVertical ? (root.dockLeft ? Item.Left : Item.Right) : Item.Bottom
                    source: DockApps.iconSource(DockApps.iconFor(slot.app.appIds[0]))
                    asynchronous: true
                    mipmap: true
                    smooth: true

                    // Clear and Tinted share the wallpaper-derived glass tint;
                    // Liquid Glass intensity controls how much artwork shows through.
                    opacity: Appearance.iconOpacity

                    Rectangle {
                        id: runningDot
                        anchors.horizontalCenter: root.dockVertical ? null : parent.horizontalCenter
                        anchors.bottom: root.dockVertical ? null : parent.bottom
                        anchors.bottomMargin: root.dockVertical ? 0 : -7
                        anchors.verticalCenter: root.dockVertical ? parent.verticalCenter : null
                        anchors.right: root.dockVertical && root.dockLeft ? parent.left : null
                        anchors.rightMargin: root.dockVertical && root.dockLeft ? -7 : 0
                        anchors.left: root.dockVertical && !root.dockLeft ? parent.right : null
                        anchors.leftMargin: root.dockVertical && !root.dockLeft ? -7 : 0
                        width: 5
                        height: 5
                        radius: 2.5
                        color: root.accent
                        visible: Appearance.dockIndicators && DockApps.isRunning(slot.app.appIds)
                    }
                }

                Rectangle {
                    id: badge
                    visible: DockApps.badgeFor(slot.app.appIds[0]) > 0
                    anchors.horizontalCenter: icon.horizontalCenter
                    anchors.verticalCenter: icon.top
                    anchors.verticalCenterOffset: 6
                    width: Math.max(20, badgeText.width + 14)
                    height: 20
                    radius: 10
                    color: "#ff3b30"

                    Text {
                        id: badgeText
                        anchors.centerIn: parent
                        text: {
                            var count = DockApps.badgeFor(slot.app.appIds[0]);
                            return count > 0 ? count.toString() : "";
                        }
                        color: "#ffffff"
                        font { family: Appearance.fontFamily; pixelSize: 11; weight: Font.Bold }
                    }
                }

                HoverHandler {
                    id: hoverHandler
                    enabled: root.dragSourceIndex === -1
                    onPointChanged: {
                        if (hoverHandler.hovered && root.instantHoveredIndex === slot.index) {
                            root.instantHoveredFraction = Math.max(0.0, Math.min(1.0,
                                (root.dockVertical ? hoverHandler.point.position.y
                                    : hoverHandler.point.position.x)
                                / (root.dockVertical ? slot.height : slot.width)));
                        }
                    }
                    onHoveredChanged: {
                        if (hoverHandler.hovered) {
                            root.instantHoveredIndex = slot.index;
                            root.instantHoveredFraction = 0.5;
                            root.tipShow(icon, slot.app.name);
                        } else if (root.instantHoveredIndex === slot.index) {
                            root.instantHoveredIndex = -1;
                            root.instantHoveredFraction = 0.5;
                            root.tipHide(icon);
                        }
                    }
                }

                MouseArea {
                    id: _ma
                    anchors.fill: parent
                    acceptedButtons: Qt.LeftButton | Qt.RightButton
                    preventStealing: true

                    property point pressPos: Qt.point(0, 0)
                    property real grabX: 0
                    property bool isDragging: false
                    property bool dragOccurred: false

                    onPressed: (mouse) => {
                        if (mouse.button === Qt.LeftButton) {
                            pressPos = Qt.point(mouse.x, mouse.y);
                            grabX = root.dockVertical ? mouse.y : mouse.x;
                            isDragging = false;
                            dragOccurred = false;
                        }
                    }

                    onPositionChanged: (mouse) => {
                        if (mouse.buttons & Qt.LeftButton) {
                            const dist = Math.hypot(mouse.x - pressPos.x, mouse.y - pressPos.y);

                            if (!isDragging && dist > 8) {
                                isDragging = true;
                                dragOccurred = true;

                                if (slot.index >= DockApps.pinned.length && typeof DockApps.pinApp === "function") {
                                    DockApps.pinApp(slot.app);
                                }

                                root.dragSourceIndex = slot.index;
                                root.dragTargetIndex = slot.index;
                            }

                            if (isDragging && root.dragSourceIndex === slot.index) {
                                const mp = slot.mapToItem(dockRow, mouse.x, mouse.y);
                                const cursorDockP = root.dockVertical ? mp.y : mp.x;
                                const slotP = root.dockVertical ? slot.y : slot.x;
                                slot.dragXOffset = cursorDockP - slotP - grabX;

                                let targetIdx = Math.floor(cursorDockP / root.slotWidth);
                                const maxPinnedIdx = Math.max(0, (DockApps.pinned ? DockApps.pinned.length : DockApps.dockItems.length) - 1);
                                targetIdx = Math.max(0, Math.min(maxPinnedIdx, targetIdx));
                                root.dragTargetIndex = targetIdx;
                            }
                        }
                    }

                    onReleased: (mouse) => {
                        if (mouse.button === Qt.LeftButton) {
                            if (isDragging && root.dragSourceIndex === slot.index) {
                                const src = root.dragSourceIndex;
                                const tgt = root.dragTargetIndex;

                                slot.dragXOffset = 0;
                                root.dragSourceIndex = -1;
                                root.dragTargetIndex = -1;

                                if (tgt !== -1 && tgt !== src) {
                                    if (typeof DockApps.movePinned === "function") {
                                        DockApps.movePinned(src, tgt);
                                    } else if (typeof DockApps.moveItem === "function") {
                                        DockApps.moveItem(src, tgt);
                                    }
                                }
                            }
                            isDragging = false;
                        }
                    }

                    onCanceled: {
                        slot.dragXOffset = 0;
                        root.dragSourceIndex = -1;
                        root.dragTargetIndex = -1;
                        isDragging = false;
                        dragOccurred = false;
                    }

                    onClicked: (mouse) => {
                        if (dragOccurred) {
                            dragOccurred = false;
                            return;
                        }

                        if (mouse.button === Qt.RightButton) {
                            root.openSlotMenu(slot);
                        } else {
                            if (DockApps.isRunning(slot.app.appIds)) {
                                slot.bounce();
                                DockApps.focusApp(slot.app.appIds);
                            } else {
                                slot.launching = true;
                                
                                if (typeof slot.app.launch === "function") {
                                    slot.app.launch();
                                } else if (slot.app.exec) {
                                    Apps.launch(slot.app.exec);
                                } else if (typeof DockApps.launchApp === "function") {
                                    DockApps.launchApp(slot.app);
                                } else if (slot.app.desktopEntry) {
                                    Apps.launch(slot.app.desktopEntry);
                                }
                            }
                        }
                    }
                }
            }

            component ShotSlot: Item {
                id: sslot
                required property var modelData
                required property int index
                readonly property real magLen: root.magLen(root.shotStart + index * root.slotWidth, root.slotWidth)
                Layout.preferredWidth: root.dockVertical ? parent.width : magLen
                Layout.preferredHeight: root.dockVertical ? magLen : root.capsuleHeight
                Layout.alignment: Qt.AlignBottom

                opacity: 0
                scale: 0.3
                transformOrigin: root.dockVertical ? (root.dockLeft ? Item.Left : Item.Right) : Item.Bottom

                readonly property real homeX: root.dockVertical
                    ? (root.dockLeft ? 14 : sslot.width - 14 - root.iconBase)
                    : (sslot.width - root.iconBase) / 2
                readonly property real homeY: root.dockVertical
                    ? (sslot.height - Math.round(root.iconBase * 0.72)) / 2
                    : sslot.height - 14 - Math.round(root.iconBase * 0.72)

                Component.onCompleted: popIn.start()

                ParallelAnimation {
                    id: popIn
                    NumberAnimation { target: sslot; property: "opacity"; to: 1; duration: 200 }
                    NumberAnimation { target: sslot; property: "scale"; to: 1; duration: 420; easing.type: Easing.OutBack }
                }

                Rectangle {
                    id: sIcon
                    width: root.iconBase
                    height: Math.round(root.iconBase * 0.72)
                    x: sslot.homeX
                    y: sslot.homeY
                    radius: 9
                    color: "#18181c"
                    border.color: Qt.rgba(255, 255, 255, 0.22)
                    border.width: 1
                    clip: true
                    opacity: (root.shotOverTrash && sMouse.overTrash) ? 0.35 : 1

                    Behavior on x { enabled: !sMouse.pressed; NumberAnimation { duration: 220; easing.type: Easing.OutBack } }
                    Behavior on y { enabled: !sMouse.pressed; NumberAnimation { duration: 220; easing.type: Easing.OutBack } }
                    Behavior on scale { NumberAnimation { duration: 140 } }
                    scale: sMouse.pressed ? 1.15 : 1

                    Image {
                        anchors.fill: parent
                        anchors.margins: 1.5
                        source: "file://" + encodeURI(sslot.modelData.path)
                        fillMode: Image.PreserveAspectCrop
                        asynchronous: true
                        mipmap: true
                        smooth: true
                    }
                }

                HoverHandler {
                    id: sHover
                    onHoveredChanged: {
                        if (sHover.hovered && !sMouse.pressed) root.tipShow(sIcon, sslot.modelData.name);
                        else root.tipHide(sIcon);
                    }
                }

                MouseArea {
                    id: sMouse
                    anchors.fill: parent
                    property bool dragged: false
                    property bool overTrash: false
                    property real startX: 0
                    property real startY: 0
                    drag.target: sIcon
                    drag.axis: Drag.XAndYAxis
                    drag.threshold: 8

                    onPressed: (mouse) => {
                        sMouse.dragged = false;
                        sMouse.startX = mouse.x;
                        sMouse.startY = mouse.y;
                        root.shotDragging = true;
                        sslot.z = 80;
                    }

                    onPositionChanged: (mouse) => {
                        if (!pressed) return;
                        if (Math.abs(mouse.x - sMouse.startX) > 8 || Math.abs(mouse.y - sMouse.startY) > 8)
                            sMouse.dragged = true;
                        if (!sMouse.dragged) return;
                        const p = sIcon.mapToItem(capsule, sIcon.width / 2, sIcon.height / 2);
                        const t = trashSlot.mapToItem(capsule, trashSlot.width / 2, trashSlot.height / 2);
                        sMouse.overTrash = Math.abs(p.x - t.x) < 65 && Math.abs(p.y - t.y) < 75;
                        root.shotOverTrash = sMouse.overTrash;
                    }

                    onReleased: {
                        root.shotDragging = false;
                        root.shotOverTrash = false;
                        sslot.z = 0;
                        if (sMouse.dragged && sMouse.overTrash) {
                            const p = sslot.modelData.path;
                            shotTrash.command = ["/usr/bin/gio", "trash", p];
                            shotTrash.running = true;
                            root.seenShots[p] = true;
                            root.shotItems = root.shotItems.filter(x => x.path !== p);
                            return;
                        }
                        sIcon.x = sslot.homeX;
                        sIcon.y = sslot.homeY;
                        sMouse.overTrash = false;
                    }

                    onClicked: {
                        if (sMouse.dragged) return;
                        dlOpener.command = ["/usr/bin/xdg-open", sslot.modelData.path];
                        dlOpener.running = true;
                    }
                }
            }

            Repeater {
                model: DockApps.dockItems
                delegate: DockSlot {}
            }

            DockSeparator {}

                        // ── فولدر الداون لودس (ستاك ماك) ──
            Item {
                id: dlSlot
                readonly property real magLen: root.magLen(root.dlStart, root.slotWidth)
                Layout.preferredWidth: root.dockVertical ? parent.width : magLen
                Layout.preferredHeight: root.dockVertical ? magLen : root.capsuleHeight
                Layout.alignment: Qt.AlignBottom

                Image {
                    id: dlIcon
                    anchors.horizontalCenter: root.dockVertical ? null : parent.horizontalCenter
                    anchors.bottom: root.dockVertical ? null : parent.bottom
                    anchors.bottomMargin: root.dockVertical ? 0 : root.dockIconPad
                    anchors.verticalCenter: root.dockVertical ? parent.verticalCenter : null
                    anchors.left: root.dockVertical && root.dockLeft ? parent.left : null
                    anchors.right: root.dockVertical && !root.dockLeft ? parent.right : null
                    anchors.leftMargin: root.dockVertical && root.dockLeft ? root.dockIconPad : 0
                    anchors.rightMargin: root.dockVertical && !root.dockLeft ? root.dockIconPad : 0
                    width: root.iconBase * parent.magLen / root.slotWidth
                    height: root.iconBase * parent.magLen / root.slotWidth
                    source: (root.downloadsOpen || fanStage.t > 0.01)
                        ? DockApps.iconsDir + "downloads/macos27/s-pileArrow2@2x.png"
                        : DockApps.folderSource()
                    asynchronous: true
                    mipmap: true
                    smooth: true

                    opacity: Appearance.iconOpacity
                }

                HoverHandler {
                    id: dlHover
                    onHoveredChanged: {
                        if (dlHover.hovered) root.tipShow(dlIcon, "Downloads");
                        else root.tipHide(dlIcon);
                    }
                }

                MouseArea {
                    anchors.fill: parent
                    onClicked: {
                        if (root.fanSuppressNextClick) {
                            root.fanSuppressNextClick = false;
                            return;
                        }
                        if (root.downloadsOpen) {
                            root.setDownloadsOpen(false);
                            return;
                        }
                        root.openDownloads();
                    }
                }
            }

            // ── النوافذ المصغّرة بالجيني (مصغّرة مستطيلة جنب فولدر الداون لودس) ──
            Repeater {
                model: DockApps.minimizedItems
                delegate: MinSlot {}
            }

            // ── عناصر السكرين شوت (أيقونة التطبيق + شارة) ──
            Repeater {
                model: root.shotItems
                delegate: ShotSlot {}
            }
                        // ── كود سلة المهملات المطوّر ──
            Item {
                id: trashSlot
                readonly property real magLen: root.magLen(root.trashStart, root.slotWidth)
                Layout.preferredWidth: root.dockVertical ? parent.width : magLen
                Layout.preferredHeight: root.dockVertical ? magLen : root.capsuleHeight
                Layout.alignment: Qt.AlignBottom

                Image {
                    id: trashIcon
                    anchors.horizontalCenter: root.dockVertical ? null : parent.horizontalCenter
                    anchors.bottom: root.dockVertical ? null : parent.bottom
                    anchors.bottomMargin: root.dockVertical ? 0 : root.dockIconPad
                    anchors.verticalCenter: root.dockVertical ? parent.verticalCenter : null
                    anchors.left: root.dockVertical && root.dockLeft ? parent.left : null
                    anchors.right: root.dockVertical && !root.dockLeft ? parent.right : null
                    anchors.leftMargin: root.dockVertical && root.dockLeft ? root.dockIconPad : 0
                    anchors.rightMargin: root.dockVertical && !root.dockLeft ? root.dockIconPad : 0
                    width: root.iconBase * parent.magLen / root.slotWidth
                    height: root.iconBase * parent.magLen / root.slotWidth
                    source: DockApps.iconSource(root.isTrashFull ? "user-trash-full.png" : "Trash.png")
                    asynchronous: true
                    mipmap: true
                    smooth: true
                    scale: root.shotOverTrash ? 1.25 : 1
                    Behavior on scale { NumberAnimation { duration: 140; easing.type: Easing.OutBack } }
                }

                Rectangle {
                    visible: root.shotOverTrash
                    anchors.centerIn: trashIcon
                    width: root.iconBase + 16
                    height: root.iconBase + 16
                    radius: 14
                    color: "transparent"
                    border.color: Qt.rgba(0.12, 0.52, 1, 0.9)
                    border.width: 2
                    Behavior on opacity { NumberAnimation { duration: 120 } }
                    opacity: root.shotOverTrash ? 1 : 0
                }

                HoverHandler {
                    id: trashHover
                    onHoveredChanged: {
                        if (trashHover.hovered) root.tipShow(trashIcon, root.isTrashFull ? "Trash (full)" : "Trash");
                        else root.tipHide(trashIcon);
                    }
                }

                MouseArea {
                    anchors.fill: parent
                    onClicked: {
                        if (!trashOpener.running) trashOpener.running = true;
                    }
                }
            } // إغلاق حاوية الـ Item لسلة المهملات
        } // إغلاق الـ RowLayout (dockRow)
    } // إغلاق الـ Item الأساسي (capsule)
} // إغلاق الحاوية الكلية للملف (PanelWindow)
