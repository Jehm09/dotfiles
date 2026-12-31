pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Shapes
import Quickshell
import qs.common
import qs.common.widgets
import qs.services
import qs.modules.settings.widgets

// System monitor: summary cards on top and the details of CPU, memory (RAM, zram, swap),
// GPU (both cards; the bar ring follows the chosen one), disks, network and processes grouped by app.
// Measures only while the page is open (services/SysMonitor.qml); the history lives in memory.
Page {
    id: page
    title: "System monitor"
    description: "Live usage of every resource, with history while this page is open. Click a tile to jump to its detail."

    Component.onCompleted: SysMonitor.watchers++
    Component.onDestruction: { SysMonitor.watchers--; SysMonitor.paused = false; }

    readonly property var s: SysMonitor.last
    property int range: 300                 // seconds of history in view
    property string sortKey: "cpu"
    property bool allProcs: false
    property string confirmEnd: ""

    // ---------- derived data ----------
    readonly property var cpu: s?.cpu ?? null
    readonly property var mem: s?.mem ?? null
    readonly property var zram: mem?.zram?.[0] ?? null
    readonly property var diskSwap: (mem?.swaps ?? []).find(w => !w.zram) ?? null
    readonly property var gpus: s?.gpus ?? []
    readonly property string barGpu: Resources.gpuSource
    readonly property var mainGpu: gpus.find(g => g.id === barGpu) ?? gpus[0] ?? null
    readonly property real swapped: (zram?.orig ?? 0) + (diskSwap?.used ?? 0)
    readonly property real swapSize: (mem?.swaps ?? []).reduce((a, w) => a + w.size, 0)
    readonly property real swapUsed: (mem?.swaps ?? []).reduce((a, w) => a + w.used, 0)
    readonly property real zramRatio: zram && zram.compr > 0 && zram.orig > 64 * 1048576 ?     // with almost nothing in it the ratio means nothing
        zram.orig / zram.compr : 0
    readonly property real diskRate: (s?.disks ?? []).reduce((a, d) => a + d.read + d.write, 0)
    readonly property var net: s?.net ?? null

    function gb(b, dec) { return (b / 1073741824).toFixed(dec ?? 1); }
    function bytes(b) { return b >= 1099511627776 ? (b / 1099511627776).toFixed(2) + " TB" : b >= 1073741824 ? gb(b) + " GB" : Math.round(b / 1048576) + " MB"; }
    function rate(b) { return b >= 1048576 ? (b / 1048576).toFixed(1) + " MB/s" : b >= 1024 ? Math.round(b / 1024) + " KB/s" : Math.round(b) + " B/s"; }
    function uptime(sec) { const h = Math.floor(sec / 3600), m = Math.floor(sec % 3600 / 60); return h >= 24 ? `${Math.floor(h / 24)} d ${h % 24} h` : `${h} h ${m} m`; }
    function thousands(n) { return String(n).replace(/\B(?=(\d{3})+(?!\d))/g, " "); }
    function last(list) { return list.length ? list[list.length - 1] : 0; }
    function peak(list) { return list.slice(-range).reduce((a, v) => Math.max(a, v), 0); }

    headerActions: [
        Segmented {
            options: [{ value: 60, label: "1 min" }, { value: 300, label: "5 min" }, { value: 900, label: "15 min" }]
            value: page.range; onPicked: v => page.range = v },
        ActionButton { icon: SysMonitor.paused ? "play_arrow" : "pause"; text: SysMonitor.paused ? "Resume" : "Pause"
            onClicked: SysMonitor.paused = !SysMonitor.paused }
    ]

    // ---------- pieces ----------
    // Line chart with area: series = [{ values, color, max }]; the newest sample is on the right
    component Chart: Item {
        id: ch
        property var series: []
        property int count: 60
        property bool grid: true
        Repeater {
            model: ch.grid ? 3 : 0
            Rectangle { required property int index; y: ch.height * (index + 1) / 4; width: ch.width; height: 1; color: Theme.line }
        }
        Repeater {
            model: ch.series
            Shape {
                id: sh
                required property var modelData
                anchors.fill: parent
                readonly property var vals: (modelData.values ?? []).slice(-ch.count)
                readonly property real ceil: modelData.max ?? 100
                readonly property real step: ch.width / Math.max(1, ch.count - 1)
                readonly property var pts: vals.map((v, i) => Qt.point(ch.width - (vals.length - 1 - i) * step, ch.height - Math.min(1, v / Math.max(ceil, 0.0001)) * ch.height * 0.92))
                ShapePath {
                    strokeColor: "transparent"
                    fillColor: Qt.rgba(sh.modelData.color.r, sh.modelData.color.g, sh.modelData.color.b, 0.14)
                    PathPolyline { path: sh.pts.length > 1 ? [...sh.pts, Qt.point(ch.width, ch.height), Qt.point(sh.pts[0].x, ch.height)] : [] }
                }
                ShapePath {
                    strokeColor: sh.modelData.color; strokeWidth: Theme.s(1.8); fillColor: "transparent"
                    joinStyle: ShapePath.RoundJoin; capStyle: ShapePath.RoundCap
                    PathPolyline { path: sh.pts }
                }
            }
        }
    }
    component Card: Rectangle {
        default property alias content: cardBody.data
        property real pad: Theme.s(14)
        implicitHeight: cardBody.implicitHeight + pad * 2
        radius: Theme.radiusCard
        color: Theme.layer1
        border.width: 1; border.color: Theme.line
        Column { id: cardBody; x: parent.pad; y: parent.pad; width: parent.width - parent.pad * 2; spacing: Theme.s(8) }
    }
    component Legend: Row {
        property color swatch
        property string text
        property string value
        spacing: Theme.s(5)
        Rectangle { visible: parent.swatch.a > 0; width: Theme.s(9); height: width; radius: Theme.s(3); color: parent.swatch; anchors.verticalCenter: parent.verticalCenter }
        Label { text: parent.text; color: Theme.textDim; font.pixelSize: Theme.s(11.5); anchors.verticalCenter: parent.verticalCenter }
        Label { visible: parent.value !== ""; text: parent.value; color: Theme.textHi; font.pixelSize: Theme.s(11.5); font.weight: Font.Medium; anchors.verticalCenter: parent.verticalCenter }
    }
    component KV: Item {
        property string k
        property string v
        property color tone: Theme.textHi
        width: parent?.width ?? 0; height: Theme.s(19)
        Label { text: parent.k; color: Theme.textDim; font.pixelSize: Theme.s(12.5); anchors.verticalCenter: parent.verticalCenter }
        Label { anchors { right: parent.right; verticalCenter: parent.verticalCenter } text: parent.v; color: parent.tone; font.pixelSize: Theme.s(12.5); font.weight: Font.Medium }
    }
    component Bar4: Rectangle {
        property real value: 0          // 0–1
        property color fill: Theme.primary
        width: parent?.width ?? 0; height: Theme.s(6); radius: Theme.s(3); color: Theme.layer4
        Rectangle { width: parent.width * Math.min(1, Math.max(0, parent.value)); height: parent.height; radius: parent.radius; color: parent.fill
            Behavior on width { Anim { duration: 600 } } }
    }
    component Gauge: Rectangle {
        id: gauge
        property real value: 0          // 0–100
        property color tone: Theme.primary
        property string label
        property string sub
        height: Theme.s(96); radius: Theme.radiusControl; color: Theme.layer2
        Item {
            id: dial
            width: Theme.s(58); height: width
            anchors { horizontalCenter: parent.horizontalCenter; top: parent.top; topMargin: Theme.s(8) }
            property real shown: gauge.value
            Behavior on shown { Anim { duration: 600 } }
            Shape {
                anchors.fill: parent
                preferredRendererType: Shape.CurveRenderer
                ShapePath { strokeColor: Theme.layer4; strokeWidth: Theme.s(5); fillColor: "transparent"
                    PathAngleArc { centerX: dial.width / 2; centerY: dial.height / 2; radiusX: Theme.s(24); radiusY: Theme.s(24); startAngle: 0; sweepAngle: 360 } }
                ShapePath { strokeColor: gauge.tone; strokeWidth: Theme.s(5); fillColor: "transparent"; capStyle: ShapePath.RoundCap
                    PathAngleArc { centerX: dial.width / 2; centerY: dial.height / 2; radiusX: Theme.s(24); radiusY: Theme.s(24); startAngle: -90; sweepAngle: 3.6 * Math.max(0.5, Math.min(100, dial.shown)) } }
            }
            Label { anchors.centerIn: parent; text: gauge.label; color: Theme.textHi; font.pixelSize: Theme.s(13); font.weight: Font.Medium }
        }
        Label { anchors { horizontalCenter: parent.horizontalCenter; top: dial.bottom; topMargin: Theme.s(4) } text: gauge.sub; color: Theme.textDim; font.pixelSize: Theme.s(11) }
    }
    component Tile: Rectangle {
        id: tile
        property string icon
        property string label
        property string big
        property string unit
        property string sub
        property bool hot: false
        property real temp: 0           // °C next to the big number; 0 = no sensor
        property real tempWarn: 90
        property var values: []
        property color tone: Theme.primary
        property real maxValue: 100
        signal picked()
        height: Theme.s(118)
        radius: Theme.radiusCard
        color: Theme.layer1
        border.width: 1; border.color: tileHover.hovered ? Theme.outlineDim : Theme.line
        Behavior on border.color { ColorAnim { duration: 200 } }
        HoverHandler { id: tileHover; cursorShape: Qt.PointingHandCursor }
        TapHandler { onTapped: tile.picked() }
        Rectangle { anchors.fill: parent; radius: parent.radius; color: Theme.text; opacity: tileHover.hovered ? 0.04 : 0; Behavior on opacity { NumberAnimation { duration: 120 } } }
        Column {
            x: Theme.s(12); y: Theme.s(12); width: parent.width - Theme.s(24)
            spacing: Theme.s(2)
            Row { spacing: Theme.s(6)
                Icon { text: tile.icon; size: Theme.s(16); color: Theme.textDim; anchors.verticalCenter: parent.verticalCenter }
                Label { text: tile.label; color: Theme.textDim; font.pixelSize: Theme.s(12); anchors.verticalCenter: parent.verticalCenter } }
            Row { topPadding: Theme.s(4); spacing: Theme.s(3)
                Label { text: tile.big; color: tile.hot ? Theme.error : Theme.textHi; font.pixelSize: Theme.s(24); font.weight: Font.DemiBold }
                Label { text: tile.unit; color: Theme.textDim; font.pixelSize: Theme.s(12); topPadding: Theme.s(11) }
                Label { visible: tile.temp > 0; leftPadding: Theme.s(10); text: Math.round(tile.temp); color: tile.temp >= tile.tempWarn ? Theme.error : Theme.textHi; font.pixelSize: Theme.s(24); font.weight: Font.DemiBold }
                Label { visible: tile.temp > 0; text: "°C"; color: Theme.textDim; font.pixelSize: Theme.s(12); topPadding: Theme.s(11) } }
            Label { width: parent.width; text: tile.sub; color: Theme.textDim; font.pixelSize: Theme.s(11.5); elide: Text.ElideRight }
        }
        Chart { x: Theme.s(12); width: parent.width - Theme.s(24); y: parent.height - height - Theme.s(8); height: Theme.s(34); grid: false; count: 30
            series: [{ values: tile.values, color: tile.tone, max: tile.maxValue }] }
    }
    component TwoCols: Item {
        id: two
        default property alias content: twoRow.data
        property real ratio: 1.35 / 2.35        // left side width
        width: parent?.width ?? 0
        implicitHeight: twoRow.childrenRect.height
        readonly property real gap: Theme.s(12)
        readonly property real leftW: (width - gap) * ratio
        readonly property real rightW: width - gap - leftW
        Row { id: twoRow; spacing: two.gap }
    }

    // ---------- summary ----------
    Grid {
        id: tiles
        width: parent.width
        columns: 6
        columnSpacing: Theme.s(10)
        readonly property real tileW: (width - columnSpacing * 5) / 6
        Tile { width: tiles.tileW; icon: "memory"; label: "CPU"; big: Math.round(page.cpu?.total ?? 0); unit: "%"; temp: page.cpu?.temp ?? 0; tempWarn: 85
            sub: page.cpu?.freq ? `${page.cpu.freq.toFixed(1)} GHz` : ""
            hot: (page.cpu?.total ?? 0) >= Config.options.performance.warnCpu; values: SysMonitor.hCpu; tone: Theme.primary; onPicked: page.scrollTo(cpuSec) }
        Tile { width: tiles.tileW; icon: "memory_alt"; label: "Memory"; big: page.mem?.total ? Math.round(page.mem.used / page.mem.total * 100) : 0; unit: "%"
            temp: page.mem?.temp ?? 0; tempWarn: 70; sub: `${page.gb(page.mem?.used ?? 0)} of ${page.gb(page.mem?.total ?? 0)} GB`
            hot: !!page.mem && page.mem.used / page.mem.total * 100 >= Config.options.performance.warnRam; values: SysMonitor.hRam; tone: Theme.secondary; onPicked: page.scrollTo(memSec) }
        Tile { width: tiles.tileW; icon: "compress"; label: "zram + swap"; big: page.swapSize > 0 ? Math.round(page.swapUsed / page.swapSize * 100) : 0; unit: "%"
            sub: `${page.gb(page.swapUsed)} of ${page.gb(page.swapSize, 0)} GB` + (page.zramRatio > 0 ? ` · ${page.zramRatio.toFixed(1)}×` : "")
            values: SysMonitor.hSwap; tone: Theme.secondary; onPicked: page.scrollTo(memSec) }
        Tile { width: tiles.tileW; icon: "developer_board"; label: "GPU"; big: Math.round(page.mainGpu?.util ?? 0); unit: "%"; temp: page.mainGpu?.temp ?? 0; tempWarn: 83
            sub: page.mainGpu?.name ?? ""
            hot: (page.mainGpu?.util ?? 0) >= Config.options.performance.warnGpu; values: SysMonitor.hGpu[page.mainGpu?.id] ?? []; tone: Theme.ok; onPicked: page.scrollTo(gpuSec) }
        Tile { width: tiles.tileW; icon: "hard_drive"; label: "Disk"; big: page.diskRate >= 1048576 ? (page.diskRate / 1048576).toFixed(0) : (page.diskRate / 1024).toFixed(0)
            unit: page.diskRate >= 1048576 ? "MB/s" : "KB/s"; sub: "read + write"
            values: SysMonitor.hDiskTotal; maxValue: Math.max(1048576, page.peak(SysMonitor.hDiskTotal) * 1.1); tone: Theme.warn; onPicked: page.scrollTo(diskSec) }
        Tile { width: tiles.tileW; icon: "lan"; label: "Network"; big: (page.net?.down ?? 0) >= 1048576 ? ((page.net?.down ?? 0) / 1048576).toFixed(1) : Math.round((page.net?.down ?? 0) / 1024)
            unit: (page.net?.down ?? 0) >= 1048576 ? "MB/s" : "KB/s"; sub: `↑ ${page.rate(page.net?.up ?? 0)}`
            values: SysMonitor.hDown; maxValue: Math.max(102400, page.peak(SysMonitor.hDown) * 1.1); tone: Theme.tertiary; onPicked: page.scrollTo(netSec) }
    }

    // ---------- CPU ----------
    Section {
        id: cpuSec
        bare: true
        icon: "memory"; title: "CPU"; subtitle: SysMonitor.cpuModel ? `${SysMonitor.cpuModel} · ${SysMonitor.cpuThreads} threads` : ""
        TwoCols {
            Card {
                width: parent.parent.leftW
                Chart { width: parent.width; height: Theme.s(150); count: page.range
                    series: [{ values: SysMonitor.hCpu, color: Theme.primary }, { values: SysMonitor.hSys, color: Theme.secondary }] }
                Item { width: parent.width; height: Theme.s(18)
                    Row { spacing: Theme.s(14); anchors.verticalCenter: parent.verticalCenter
                        Legend { swatch: Theme.primary; text: "Total" } Legend { swatch: Theme.secondary; text: "System" } }
                    Legend { anchors { right: parent.right; verticalCenter: parent.verticalCenter } swatch: "transparent"; text: "Per thread ↓" } }
                Grid {
                    id: cores
                    width: parent.width; columns: 8; spacing: Theme.s(5)
                    readonly property real cw: (width - spacing * 7) / 8
                    Repeater {
                        model: page.cpu?.cores ?? []
                        Rectangle {
                            required property var modelData
                            required property int index
                            width: cores.cw; height: Theme.s(34); radius: Theme.s(5); color: Theme.layer2; clip: true
                            Rectangle { anchors.bottom: parent.bottom; width: parent.width; height: parent.height * Math.min(100, parent.modelData) / 100
                                color: parent.modelData > 85 ? Theme.error : Theme.primary; opacity: 0.75
                                Behavior on height { Anim { duration: 600 } } }
                            Label { x: Theme.s(5); y: Theme.s(3); text: parent.index; color: Theme.textDim; font.pixelSize: Theme.s(10) }
                        }
                    }
                }
            }
            Card {
                width: parent.parent.rightW
                Column {
                    width: parent.width; spacing: Theme.s(6)
                    KV { k: "Usage"; v: `${Math.round(page.cpu?.total ?? 0)}%` }
                    KV { k: "Frequency"; v: page.cpu?.freq ? `${page.cpu.freq.toFixed(2)} GHz avg` : "—" }
                    KV { k: "Temperature"; v: page.cpu?.temp ? `${Math.round(page.cpu.temp)} °C` : "—" }
                    KV { k: "Load average"; v: (page.cpu?.load ?? []).map(x => x.toFixed(2)).join(" · ") }
                    KV { k: "Processes"; v: page.cpu ? `${page.thousands(page.cpu.procs)} · ${page.thousands(page.cpu.threads)} threads` : "—" }
                    KV { k: "Uptime"; v: page.cpu ? page.uptime(page.cpu.uptime) : "—" }
                    KV { k: "Governor"; v: [page.cpu?.governor, page.cpu?.epp ? `EPP ${page.cpu.epp}` : ""].filter(x => x).join(" · ") }
                }
            }
        }
    }

    // ---------- memory ----------
    Section {
        id: memSec
        bare: true
        icon: "memory_alt"; title: "Memory"
        // RAM speed: above the module's base = EXPO/XMP profile active
        subtitle: { const r = SysMonitor.ramModules;
            if (!r?.speed) return "RAM, zram and swap";
            const profile = r.base && r.speed > r.base ? ` · ${r.profile} on (base ${r.base})` : r.base && r.speed === r.base ? ` · ${r.profile} off` : "";
            return `${r.count} × ${Math.round(r.size / 1073741824)} GB ${r.type} · ${r.speed} MT/s${profile}`; }
        TwoCols {
            Card {
                width: parent.parent.leftW
                Row { spacing: Theme.s(8)
                    Label { text: `${page.gb(page.mem?.used ?? 0)} GB`; color: Theme.textHi; font.pixelSize: Theme.s(20); font.weight: Font.DemiBold }
                    Label { text: `of ${page.gb(page.mem?.total ?? 0)} GB in use`; color: Theme.textDim; topPadding: Theme.s(7) } }
                Rectangle {
                    width: parent.width; height: Theme.s(14); radius: Theme.s(7); color: Theme.layer3; clip: true
                    readonly property real total: page.mem?.total || 1
                    Row {
                        Rectangle { height: Theme.s(14); width: parent.parent.width * (page.mem?.apps ?? 0) / parent.parent.total; color: Theme.primary; Behavior on width { Anim { duration: 600 } } }
                        Rectangle { height: Theme.s(14); width: parent.parent.width * (page.mem?.shared ?? 0) / parent.parent.total; color: Theme.secondary; Behavior on width { Anim { duration: 600 } } }
                        Rectangle { height: Theme.s(14); width: parent.parent.width * (page.mem?.cache ?? 0) / parent.parent.total; color: Qt.rgba(Theme.tertiary.r, Theme.tertiary.g, Theme.tertiary.b, 0.55); Behavior on width { Anim { duration: 600 } } }
                    }
                }
                Flow {
                    width: parent.width; spacing: Theme.s(14)
                    Legend { swatch: Theme.primary; text: `Apps ${page.gb(page.mem?.apps ?? 0)} GB` }
                    Legend { swatch: Theme.secondary; text: `Shared / GPU ${page.gb(page.mem?.shared ?? 0)} GB` }
                    Legend { swatch: Qt.rgba(Theme.tertiary.r, Theme.tertiary.g, Theme.tertiary.b, 0.55); text: `Cache ${page.gb(page.mem?.cache ?? 0)} GB (freed when needed)` }
                    Legend { swatch: Theme.layer3; text: `Free ${page.gb(page.mem?.free ?? 0)} GB` }
                }
                Chart { width: parent.width; height: Theme.s(110); count: page.range; series: [{ values: SysMonitor.hRam, color: Theme.secondary }] }
            }
            Card {
                width: parent.parent.rightW
                Item { visible: !!page.zram; width: parent.width; height: Theme.s(24)
                    Row { spacing: Theme.s(8); anchors.verticalCenter: parent.verticalCenter
                        Icon { text: "compress"; color: Theme.secondary; anchors.verticalCenter: parent.verticalCenter }
                        Label { text: "zram"; color: Theme.textHi; font.weight: Font.Medium; anchors.verticalCenter: parent.verticalCenter }
                        Rectangle { width: algo.implicitWidth + Theme.s(14); height: Theme.s(18); radius: height / 2; color: Theme.primaryContainer; anchors.verticalCenter: parent.verticalCenter
                            Label { id: algo; anchors.centerIn: parent; text: page.zram?.algo ?? ""; color: Theme.textOnPrimaryContainer; font.pixelSize: Theme.s(10.5) } } }
                    Label { anchors { right: parent.right; verticalCenter: parent.verticalCenter } text: `/dev/${page.zram?.name ?? ""} · ${page.gb(page.zram?.disksize ?? 0)} GB`; color: Theme.textDim; font.pixelSize: Theme.s(11.5) } }
                Column {
                    visible: !!page.zram; width: parent.width; spacing: Theme.s(6); topPadding: Theme.s(2)
                    KV { k: "Holding"; v: `${page.gb(page.zram?.orig ?? 0)} GB of pages` }
                    KV { k: "Takes in RAM"; v: `${page.gb(page.zram?.memUsed ?? 0, 2)} GB` }
                    KV { k: "Compression"; tone: Theme.ok; v: page.zramRatio > 0 ? `${page.zramRatio.toFixed(1)} × · saves ${page.gb(Math.max(0, (page.zram?.orig ?? 0) - (page.zram?.memUsed ?? 0)))} GB` : "—" }
                    Bar4 { value: (page.zram?.orig ?? 0) / Math.max(1, page.zram?.disksize ?? 1); fill: Theme.secondary }
                }
                Label { visible: !page.zram && !!page.mem; text: "No zram"; color: Theme.textDim }
                Item { visible: !!page.diskSwap; width: parent.width; height: Theme.s(24 + 8)
                    Row { spacing: Theme.s(8); anchors.bottom: parent.bottom; height: Theme.s(24)
                        Icon { text: "swap_horiz"; color: Theme.textDim; anchors.verticalCenter: parent.verticalCenter }
                        Label { text: "Disk swap"; color: Theme.textHi; font.weight: Font.Medium; anchors.verticalCenter: parent.verticalCenter } }
                    Label { anchors { right: parent.right; bottom: parent.bottom; bottomMargin: Theme.s(4) }
                        text: `${page.diskSwap?.name ?? ""} · ${Math.round((page.diskSwap?.size ?? 0) / 1073741824)} GB · priority ${page.diskSwap?.prio ?? 0}`; color: Theme.textDim; font.pixelSize: Theme.s(11.5) } }
                Column {
                    visible: !!page.diskSwap; width: parent.width; spacing: Theme.s(6); topPadding: Theme.s(2)
                    KV { k: "In use"; v: page.bytes(page.diskSwap?.used ?? 0) }
                    KV { k: "Activity"; v: `${page.rate(page.mem?.swapIn ?? 0)} in · ${page.rate(page.mem?.swapOut ?? 0)} out` }
                    Bar4 { value: (page.diskSwap?.used ?? 0) / Math.max(1, page.diskSwap?.size ?? 1) }
                }
            }
        }
    }

    // ---------- GPU ----------
    Section {
        id: gpuSec
        bare: true
        icon: "developer_board"; title: "GPU"; subtitle: page.gpus.length > 1 ? "Both cards; the bar ring follows the one you choose" : ""
        Label { visible: page.s && page.gpus.length === 0; text: "No supported GPU found"; color: Theme.textDim }
        Grid {
            id: gpuGrid
            width: parent.width
            columns: Math.max(1, Math.min(2, page.gpus.length))
            columnSpacing: Theme.s(12); rowSpacing: Theme.s(12)
            Repeater {
                model: page.gpus
                Card {
                    id: gcard
                    required property var modelData
                    readonly property var g: modelData
                    readonly property bool inBar: g.id === page.barGpu
                    width: (gpuGrid.width - gpuGrid.columnSpacing * (gpuGrid.columns - 1)) / gpuGrid.columns
                    Item {
                        width: parent.width; height: Theme.s(30)
                        Row { spacing: Theme.s(8); anchors.verticalCenter: parent.verticalCenter
                            Icon { text: "developer_board"; fill: gcard.inBar; color: gcard.inBar ? Theme.ok : Theme.textDim; anchors.verticalCenter: parent.verticalCenter }
                            Label { text: gcard.g.name; color: Theme.textHi; font.pixelSize: Theme.s(13.5); font.weight: Font.Medium; anchors.verticalCenter: parent.verticalCenter }
                            Label { text: [gcard.g.vendor, gcard.g.driver ? `driver ${gcard.g.driver}` : (gcard.g.vendor === "amdgpu" ? "integrated" : "")].filter(x => x).join(" · ")
                                color: Theme.textDim; font.pixelSize: Theme.s(11.5); anchors.verticalCenter: parent.verticalCenter } }
                        Rectangle { visible: gcard.inBar; anchors { right: parent.right; verticalCenter: parent.verticalCenter }
                            width: inBarLbl.implicitWidth + Theme.s(14); height: Theme.s(18); radius: height / 2; color: Theme.primaryContainer
                            Label { id: inBarLbl; anchors.centerIn: parent; text: "In the bar"; color: Theme.textOnPrimaryContainer; font.pixelSize: Theme.s(10.5) } }
                        ActionButton { visible: !gcard.inBar; anchors { right: parent.right; verticalCenter: parent.verticalCenter }
                            implicitHeight: Theme.s(26); text: "Use in the bar"; onClicked: Config.options.performance.barGpu = gcard.g.id }
                    }
                    Grid {
                        id: gauges
                        width: parent.width; columns: 4; spacing: Theme.s(8)
                        readonly property real gw: (width - spacing * 3) / 4
                        Gauge { width: gauges.gw; value: gcard.g.util ?? 0; tone: Theme.ok; label: `${Math.round(gcard.g.util ?? 0)}%`; sub: "Usage" }
                        Gauge { width: gauges.gw; value: gcard.g.vramTotal > 0 ? gcard.g.vramUsed / gcard.g.vramTotal * 100 : 0; tone: Theme.tertiary
                            label: page.gb(gcard.g.vramUsed); sub: `VRAM GB / ${Math.round(gcard.g.vramTotal / 1073741824)}` }
                        Gauge { width: gauges.gw; value: gcard.g.temp ?? 0; tone: Theme.warn; label: gcard.g.temp ? `${Math.round(gcard.g.temp)}°` : "—"; sub: "Temp" }
                        Gauge { width: gauges.gw; value: gcard.g.powerLimit ? (gcard.g.power ?? 0) / gcard.g.powerLimit * 100 : Math.min(100, (gcard.g.power ?? 0) / 0.3)
                            tone: Theme.primary; label: gcard.g.power !== null && gcard.g.power !== undefined ? `${Math.round(gcard.g.power)} W` : "—"
                            sub: gcard.g.powerLimit ? `Power / ${Math.round(gcard.g.powerLimit)}` : "Power" }
                    }
                    Chart { visible: gcard.inBar; width: parent.width; height: Theme.s(90); count: page.range
                        series: [{ values: SysMonitor.hGpu[gcard.g.id] ?? [], color: Theme.ok }, { values: SysMonitor.hVram[gcard.g.id] ?? [], color: Theme.tertiary }] }
                    Item {
                        visible: gcard.inBar
                        width: parent.width; height: Theme.s(18)
                        Row { spacing: Theme.s(14); anchors.verticalCenter: parent.verticalCenter
                            Legend { swatch: Theme.ok; text: "Usage" } Legend { swatch: Theme.tertiary; text: "VRAM" } }
                        Legend { anchors { right: parent.right; verticalCenter: parent.verticalCenter } swatch: "transparent"
                            text: [gcard.g.clockCore ? `Core ${page.thousands(Math.round(gcard.g.clockCore))} MHz` : "", gcard.g.clockMem ? `Mem ${page.thousands(Math.round(gcard.g.clockMem))} MHz` : "",
                                   gcard.g.fan !== null && gcard.g.fan !== undefined ? `Fan ${Math.round(gcard.g.fan)}%` : ""].filter(x => x).join(" · ") }
                    }
                    Legend {
                        visible: !gcard.inBar
                        swatch: "transparent"
                        text: (gcard.g.util ?? 0) < 5
                            ? (gcard.g.outputs === 0 ? `Mostly idle: the monitors are on the ${page.gpus.find(o => o.id !== gcard.g.id)?.name ?? "other card"}.` : "Mostly idle.")
                            : `Busy at ${Math.round(gcard.g.util)}%.`
                    }
                }
            }
        }
    }

    // ---------- disks ----------
    // Space per volume (a btrfs can span several disks) and, below, activity per disk
    readonly property var volumes: s?.volumes ?? []
    readonly property var drives: s?.disks ?? []
    function storage(b) {       // decimal, like the disk's label ("2TB")
        const t = b >= 1e12 ? [b / 1e12, "TB"] : b >= 1e9 ? [b / 1e9, "GB"] : [b / 1e6, "MB"];
        return `${t[0] >= 100 ? Math.round(t[0]) : parseFloat(t[0].toFixed(2))} ${t[1]}`;
    }
    function driveName(dev) { return page.drives.find(d => d.dev === dev)?.model ?? dev; }
    // Linux = disks with something mounted or swap; the rest (Windows, unused) only shows below
    readonly property var linuxDrives: drives.filter(d => (d.mounts ?? []).length > 0)
    readonly property var otherDrives: drives.filter(d => (d.mounts ?? []).length === 0)
    // Linux spaces: the mounted volumes and on-disk swap
    readonly property var spaces: [
        ...volumes.map(v => ({ icon: v.drives.length > 1 ? "stacks" : "folder", title: v.mounts.join(" · "),
            kind: v.drives.length > 1 ? `${v.fs} · ${v.drives.length} drives joined into one space` : `${v.fs} · on ${driveName(v.drives[0])}`,
            drives: v.drives.length > 1 ? v.drives.map(d => `${driveName(d)} (${storage(drives.find(x => x.dev === d)?.size ?? 0)})`).join(" + ") : "",
            used: v.used, size: v.size })),
        ...(mem?.swaps ?? []).filter(w => !w.zram).map(w => ({ icon: "swap_horiz", title: "swap", kind: `on ${driveName(drives.find(d => (d.swap ?? []).includes(w.name))?.dev ?? w.name)}`,
            drives: "", used: w.used, size: w.size }))
    ]
    function roles(d) {
        const out = [];
        for (const m of d.mounts ?? []) out.push(m === "/" && d.volume ? "/ (joined)" : m);
        if (!out.length) out.push((d.fs ?? []).includes("ntfs") ? "Windows" : "Not used");
        return out;
    }
    Section {
        id: diskSec
        bare: true
        icon: "hard_drive"; title: "Disks"; subtitle: "Space for Linux and live read / write per drive"
        Column {
            width: parent.width
            spacing: Theme.s(12)
            Card {
                width: parent.width
                pad: Theme.s(10)
                Item {
                    width: parent.width; height: Theme.s(44)
                    Row {
                        x: Theme.s(4); anchors.verticalCenter: parent.verticalCenter; spacing: Theme.s(8)
                        Label { text: page.storage(page.linuxDrives.reduce((a, d) => a + d.size, 0)); color: Theme.textHi; font.pixelSize: Theme.s(20); font.weight: Font.DemiBold }
                        Label { text: `for Linux in ${page.linuxDrives.length} drive${page.linuxDrives.length === 1 ? "" : "s"}`; color: Theme.textDim; topPadding: Theme.s(7) }
                    }
                    Label {
                        visible: page.otherDrives.length > 0
                        anchors { right: parent.right; rightMargin: Theme.s(4); verticalCenter: parent.verticalCenter }
                        text: "Not counted: " + page.otherDrives.map(d => `${d.model} (${page.storage(d.size)}${(d.fs ?? []).includes("ntfs") ? ", Windows" : ""})`).join(", ")
                        color: Theme.textDim; font.pixelSize: Theme.s(12)
                    }
                }
                Repeater {
                    model: page.spaces
                    Item {
                        id: vrow
                        required property var modelData
                        readonly property var v: modelData
                        readonly property real pct: v.size > 0 ? v.used / v.size * 100 : 0
                        width: parent.width; height: vrow.v.drives ? Theme.s(76) : Theme.s(62)
                        Rectangle { width: parent.width; height: 1; color: Theme.line }
                        Icon { x: Theme.s(4); anchors.verticalCenter: parent.verticalCenter; text: vrow.v.icon; fill: true; color: Theme.secondary; width: Theme.s(28) }
                        Column {
                            x: Theme.s(44); width: parent.width - Theme.s(44) - Theme.s(70)
                            anchors.verticalCenter: parent.verticalCenter
                            spacing: Theme.s(3)
                            Row { spacing: Theme.s(8)
                                Label { text: vrow.v.title; color: Theme.textHi; font.weight: Font.Medium }
                                Label { text: vrow.v.kind; color: Theme.textDim; font.pixelSize: Theme.s(11.5); topPadding: Theme.s(1.5) } }
                            Bar4 { value: vrow.pct / 100; height: Theme.s(8); radius: Theme.s(4); fill: vrow.pct > 80 ? Theme.warn : Theme.secondary }
                            Label { width: parent.width; color: Theme.textDim; font.pixelSize: Theme.s(11.5)
                                text: `${page.storage(vrow.v.used)} used · ${page.storage(Math.max(0, vrow.v.size - vrow.v.used))} free of ${page.storage(vrow.v.size)}` }
                            Label { visible: vrow.v.drives !== ""; width: parent.width; elide: Text.ElideRight; color: Theme.textDim; font.pixelSize: Theme.s(11.5)
                                text: vrow.v.drives }
                        }
                        Label { anchors { right: parent.right; rightMargin: Theme.s(4); verticalCenter: parent.verticalCenter }
                            text: `${Math.round(vrow.pct)}%`; color: Theme.textHi; font.pixelSize: Theme.s(16); font.weight: Font.Medium }
                    }
                }
            }
            Card {
                width: parent.width
                pad: Theme.s(10)
                Repeater {
                    model: page.drives
                    Item {
                        id: drow
                        required property var modelData
                        required property int index
                        readonly property var d: modelData
                        readonly property bool linux: (d.mounts ?? []).length > 0
                        width: parent.width; height: Theme.s(56)
                        Rectangle { visible: drow.index > 0; width: parent.width; height: 1; color: Theme.line }
                        Icon { x: Theme.s(4); anchors.verticalCenter: parent.verticalCenter; text: "hard_drive"; color: Theme.textDim; width: Theme.s(28) }
                        Column {
                            x: Theme.s(44); width: parent.width - Theme.s(44) - Theme.s(170) - Theme.s(90) - Theme.s(36)
                            anchors.verticalCenter: parent.verticalCenter
                            spacing: Theme.s(5)
                            Row { spacing: Theme.s(6)
                                Label { text: drow.d.model; color: Theme.textHi; font.weight: Font.Medium }
                                Label { text: [drow.d.dev, page.storage(drow.d.size), drow.d.temp ? `${Math.round(drow.d.temp)} °C` : ""].filter(x => x).join(" · ")
                                    color: Theme.textDim; font.pixelSize: Theme.s(11.5); topPadding: Theme.s(1.5) } }
                            // What the disk is used for (no percentages: space is above)
                            Row {
                                spacing: Theme.s(4)
                                Repeater {
                                    model: page.roles(drow.d)
                                    Rectangle {
                                        required property string modelData
                                        width: roleLbl.implicitWidth + Theme.s(12); height: Theme.s(18); radius: Theme.s(4)
                                        color: drow.linux ? Theme.secondaryContainer : Theme.layer3
                                        Label { id: roleLbl; anchors.centerIn: parent; text: parent.modelData; font.pixelSize: Theme.s(10.5); font.weight: Font.Medium
                                            color: drow.linux ? Theme.textOnSecondaryContainer : Theme.textDim }
                                    }
                                }
                            }
                        }
                        Chart { anchors { right: io.left; rightMargin: Theme.s(12); verticalCenter: parent.verticalCenter } width: Theme.s(170); height: Theme.s(30); grid: false; count: 30
                            series: [{ values: SysMonitor.hDisk[drow.d.dev] ?? [], color: drow.index === 0 ? Theme.warn : Theme.tertiary,
                                       max: Math.max(1048576, page.peak(SysMonitor.hDisk[drow.d.dev] ?? []) * 1.1) }] }
                        Column { id: io; anchors { right: parent.right; rightMargin: Theme.s(4); verticalCenter: parent.verticalCenter } width: Theme.s(90)
                            Label { anchors.right: parent.right; text: `R ${page.rate(drow.d.read)}`; color: Theme.textDim; font.pixelSize: Theme.s(11.5) }
                            Label { anchors.right: parent.right; text: `W ${page.rate(drow.d.write)}`; color: Theme.textDim; font.pixelSize: Theme.s(11.5) } }
                    }
                }
            }
        }
    }

    // ---------- network ----------
    Section {
        id: netSec
        bare: true
        icon: "lan"; title: "Network"
        subtitle: [page.net?.iface ?? "", page.net?.speed ? (page.net.speed >= 1000 ? `${(page.net.speed / 1000).toFixed(page.net.speed % 1000 ? 1 : 0)} Gb/s` : `${page.net.speed} Mb/s`) : ""].filter(x => x).join(" · ")
        TwoCols {
            Card {
                id: netCard
                width: parent.parent.leftW
                readonly property real peakTop: Math.max(102400, page.peak(SysMonitor.hDown), page.peak(SysMonitor.hUp)) * 1.1
                Chart { width: parent.width; height: Theme.s(130); count: page.range
                    series: [{ values: SysMonitor.hDown, color: Theme.primary, max: netCard.peakTop }, { values: SysMonitor.hUp, color: Theme.tertiary, max: netCard.peakTop }] }
                Row { spacing: Theme.s(14)
                    Legend { swatch: Theme.primary; text: "Download"; value: page.rate(page.net?.down ?? 0) }
                    Legend { swatch: Theme.tertiary; text: "Upload"; value: page.rate(page.net?.up ?? 0) } }
            }
            Card {
                width: parent.parent.rightW
                Column {
                    width: parent.width; spacing: Theme.s(6)
                    KV { k: "Since boot"; v: `↓ ${page.bytes(page.net?.rxTotal ?? 0)} · ↑ ${page.bytes(page.net?.txTotal ?? 0)}` }
                    KV { k: `Peak (${page.range / 60} min)`; v: `↓ ${page.rate(page.peak(SysMonitor.hDown))} · ↑ ${page.rate(page.peak(SysMonitor.hUp))}` }
                    KV { k: "Local IP"; v: page.net?.ip || "—" }
                    KV { k: "Interfaces"; v: (page.net?.ifaces ?? []).join(" · ") }
                }
            }
        }
    }

    // ---------- processes ----------
    Section {
        id: procSec
        bare: true
        icon: "list"; title: "Processes"
        // Like Task Manager: 100% is the whole processor, not one core
        subtitle: (page.allProcs ? "Top 8" : "Grouped by app · top 8") + (SysMonitor.cpuThreads ? ` · CPU is the share of all ${SysMonitor.cpuThreads} threads` : "")
        actions: Segmented { options: [{ value: false, label: "Apps" }, { value: true, label: "All processes" }]; value: page.allProcs; onPicked: v => page.allProcs = v }
        Card {
            id: procCard
            width: parent.width
            pad: Theme.s(8)
            readonly property var rows: {
                const src = page.allProcs ? (SysMonitor.procs?.all ?? []) : (SysMonitor.procs?.apps ?? []);
                if (SysMonitor.procSamples < 2) return [];       // usage is the difference between two samples: the first one is all zeros
                const k = page.sortKey;
                return [...src].sort((a, b) => (b[k] ?? -1) - (a[k] ?? -1)).slice(0, 8);
            }
            readonly property real numW: Theme.s(90)
            // Header: click to sort
            Item {
                id: thead
                width: parent.width; height: Theme.s(30)
                readonly property var cols: [["cpu", "CPU"], ["mem", "Memory"], ["gpu", "GPU"], ["disk", "Disk"]]
                Label { x: Theme.s(8); anchors.verticalCenter: parent.verticalCenter; text: page.allProcs ? "Process" : "App"; color: Theme.textDim; font.pixelSize: Theme.s(11.5); font.weight: Font.Medium }
                Row {
                    anchors { right: parent.right; rightMargin: Theme.s(70); verticalCenter: parent.verticalCenter }
                    Repeater {
                        model: thead.cols
                        Item {
                            required property var modelData
                            width: procCard.numW; height: Theme.s(30)
                            Label { anchors { right: parent.right; rightMargin: Theme.s(8); verticalCenter: parent.verticalCenter }
                                text: parent.modelData[1] + (page.sortKey === parent.modelData[0] ? " ▾" : "")
                                color: page.sortKey === parent.modelData[0] ? Theme.primary : Theme.textDim; font.pixelSize: Theme.s(11.5); font.weight: Font.Medium }
                            MouseArea { anchors.fill: parent; cursorShape: Qt.PointingHandCursor; onClicked: page.sortKey = parent.modelData[0] }
                        }
                    }
                }
                Rectangle { anchors.bottom: parent.bottom; width: parent.width; height: 1; color: Theme.line }
            }
            Label { visible: SysMonitor.procSamples < 2; text: "Measuring…"; color: Theme.textDim; topPadding: Theme.s(8); bottomPadding: Theme.s(8); x: Theme.s(8) }
            Repeater {
                model: procCard.rows
                Rectangle {
                    id: prow
                    required property var modelData
                    readonly property var p: modelData
                    readonly property string key: page.allProcs ? `p${p.pid}` : `a${p.name}`
                    width: parent.width; height: Theme.s(34)
                    color: rowHover.hovered ? Theme.layer2 : "transparent"
                    HoverHandler { id: rowHover }
                    Rectangle { anchors.bottom: parent.bottom; width: parent.width; height: 1; color: Theme.line }
                    Row {
                        x: Theme.s(8); anchors.verticalCenter: parent.verticalCenter
                        spacing: Theme.s(8)
                        AppIcon { size: Theme.s(18); source: AppIcons.forApp(prow.p.name); fallback: "deployed_code"; anchors.verticalCenter: parent.verticalCenter }
                        Label { text: (AppIcons.nameFor(prow.p.name) || prow.p.name) + (page.allProcs ? `  ${prow.p.pid}` : prow.p.pids?.length > 1 ? `  (${prow.p.pids.length})` : "")
                            color: Theme.textHi; font.pixelSize: Theme.s(12.5); anchors.verticalCenter: parent.verticalCenter }
                    }
                    Row {
                        anchors { right: parent.right; rightMargin: Theme.s(70); verticalCenter: parent.verticalCenter }
                        Repeater {
                            model: [`${(prow.p.cpu ?? 0).toFixed(1)}%`, page.bytes(prow.p.mem ?? 0), prow.p.gpu !== null && prow.p.gpu !== undefined ? `${Math.round(prow.p.gpu)}%` : "—",
                                    prow.p.disk ? page.rate(prow.p.disk) : "—"]
                            Label { required property var modelData; width: procCard.numW; horizontalAlignment: Text.AlignRight; rightPadding: Theme.s(8)
                                text: modelData; font.pixelSize: Theme.s(12.5) }
                        }
                    }
                    // Kill: asks for a second click (SIGTERM to all its processes)
                    ActionButton {
                        anchors { right: parent.right; rightMargin: Theme.s(6); verticalCenter: parent.verticalCenter }
                        implicitHeight: Theme.s(24)
                        opacity: rowHover.hovered || page.confirmEnd === prow.key ? 1 : 0
                        Behavior on opacity { NumberAnimation { duration: 120 } }
                        text: page.confirmEnd === prow.key ? "End?" : "End"
                        onClicked: {
                            if (page.confirmEnd !== prow.key) { page.confirmEnd = prow.key; return; }
                            page.confirmEnd = "";
                            Quickshell.execDetached(["kill", "-TERM", ...(page.allProcs ? [prow.p.pid] : prow.p.pids).map(String)]);
                        }
                    }
                }
            }
        }
    }
}
