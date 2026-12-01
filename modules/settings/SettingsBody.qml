import QtQuick
import QtQuick.Layouts
import QtQuick.Effects
import Quickshell
import Quickshell.Io
import Quickshell.Widgets
import Quickshell.Hyprland
import Quickshell.Networking
import Quickshell.Bluetooth
import Quickshell.Services.UPower
import Quickshell.Services.Pipewire
import "../../assets/ascii-cat.js" as AsciiCat
import qs.common
import qs.modules.settings.parts

// Control-center body ("cyberpunk" console). Hosted by SettingsPanel.qml in a layer-shell
// overlay; also loadable on its own in a FloatingWindow for testing.
//
//   [1] frame: neon edge, corner brackets, notches   [2] glitch title + workspace chips
//   [3] status ticker   [4] close
//   [5] POWER.CORE  [6] ascii cat (text, no bg)  [7] battery stats  [8] power profiles
//   [9] AUDIO.MATRIX  [10] OUT/MIC/LUX sliders  [11] sink/source dropdowns  [12] per-app mixer
//   [13] LINK.GRID  [14-16] WIFI/BT/AUD tiles  [17] networks / devices list
//   [18] sys.log line
Item {
    id: root

    // ---------------- host API ----------------
    property bool active: false          // shown: drives scanning, timers and the open glitch
    property bool allowDiscovery: true   // BT discovery while active (the test instance turns it off)
    property string page: "wifi"         // list [17]: wifi | bt
    onPageChanged: if (page !== "wifi" && page !== "bt") page = "wifi"   // audio devices live in the SINK/SRC dropdowns
    signal closeRequested()
    function focusKeys() { keys.forceActiveFocus() }
    function playGlitch() { glitchAnim.restart() }

    implicitWidth: 1080
    implicitHeight: 460

    // ---------------- glyphs (Symbols Nerd Font, Material Design range) ----------------
    QtObject {
        id: glyph
        readonly property string trash:       String.fromCodePoint(0xF01B4)
        readonly property string eye:         String.fromCodePoint(0xF0208)
        readonly property string eyeOff:      String.fromCodePoint(0xF0209)
        readonly property string power:       String.fromCodePoint(0xF0425)
        readonly property string bt:          String.fromCodePoint(0xF00AF)
        readonly property string speaker:     String.fromCodePoint(0xF04C3)
        readonly property string mic:         String.fromCodePoint(0xF036C)
        readonly property string headphones:  String.fromCodePoint(0xF02CB)
        readonly property string keyboard:    String.fromCodePoint(0xF030C)
        readonly property string mouse:       String.fromCodePoint(0xF037D)
        readonly property string phone:       String.fromCodePoint(0xF011C)
        readonly property string monitor:     String.fromCodePoint(0xF0379)
        readonly property string gamepad:     String.fromCodePoint(0xF02B4)
        readonly property string laptop:      String.fromCodePoint(0xF0322)
    }

    // ---------------- helpers ----------------
    function sameList(a, b) {
        if (!a || !b || a.length !== b.length) return false;
        for (let i = 0; i < a.length; i++) if (a[i] !== b[i]) return false;
        return true;
    }
    // height of n list rows (26px rows, 1px spacing); longer lists scroll
    // ---- 3D helpers (coin + globe backdrop) ----
    signal globeScrolled(real steps)   // wheel anywhere on the panel
    property var coinRot: [1,0,0, 0,1,0, 0,0,1]   // coin orientation
    property var globeRot: [1,0,0, 0,1,0, 0,0,1]  // backdrop globe: follows the coin's turns at a fraction of the speed
    readonly property real globeSpeed: 0.3
    property point coinCenter: Qt.point(-1, -1)   // coin centre in root coords (-1 = unknown)
    signal coinKey(int key)            // arrows turn the coin, Home resets
    // the 3D maths lives in parts/geo3d.js

    function listCap(n) { return n * 26 + (n - 1) }
    // LINK.GRID page area (wifi / bt / audio): 3 rows + two headings, fixed so nothing below jumps
    readonly property int pageH: listCap(3) + 2 * 22 + 4
    function pct(v) { return Math.round((v ?? 0) * 100) + "%" }

    // ---------------- Wi-Fi (Quickshell.Networking / NetworkManager) ----------------
    readonly property var wifiDev: Networking.devices.values.find(d => d.type === DeviceType.Wifi) ?? null
    readonly property var wifiActive: wifiDev?.networks.values.find(n => n.connected) ?? null
    readonly property bool netUp: Networking.devices.values.some(d => d.connected)
    readonly property string netState: !netUp ? (Networking.wifiEnabled ? "DOWN" : "OFF")
        : Networking.connectivity === NetworkConnectivity.Portal ? "PORTAL"
        : Networking.connectivity === NetworkConnectivity.Limited ? "LTD" : "OK"

    // Rebuild the list model only when membership/order changes, so delegates aren't
    // recreated on every signal-strength tick.
    readonly property var wifiSorted: {
        if (!wifiDev) return [];
        const bucket = n => Math.round(n.signalStrength * 4);
        return wifiDev.networks.values.filter(n => n.name !== "")
            .sort((a, b) => (b.connected - a.connected) || (b.known - a.known)
                         || (bucket(b) - bucket(a)) || a.name.localeCompare(b.name));
    }
    property var wifiList: []
    onWifiSortedChanged: if (!sameList(wifiSorted, wifiList)) wifiList = wifiSorted

    property var pwNet: null        // network waiting for a password
    property bool pwVisible: false
    property string wifiMsg: ""

    function needsPsk(n) {
        return [WifiSecurityType.Wpa2Psk, WifiSecurityType.WpaPsk, WifiSecurityType.Sae, WifiSecurityType.StaticWep].includes(n.security);
    }
    function isEnterprise(n) {
        return [WifiSecurityType.Wpa2Eap, WifiSecurityType.WpaEap, WifiSecurityType.Wpa3SuiteB192,
                WifiSecurityType.DynamicWep, WifiSecurityType.Leap].includes(n.security);
    }
    function isSecured(n) { return n.security !== WifiSecurityType.Open && n.security !== WifiSecurityType.Owe }

    function wifiClick(n) {
        wifiMsg = "";
        if (n.connected) return;
        if (n.known || (!needsPsk(n) && !isEnterprise(n))) { pwNet = null; n.connect(); return; }
        if (isEnterprise(n)) {
            pwNet = null;
            wifiMsg = `${n.name}: enterprise (802.1X) network, set it up once with nmcli`;
            return;
        }
        pwNet = (pwNet === n) ? null : n;
    }
    function submitPassword() {
        if (!pwNet || pwInput.text === "") return;
        pwNet.connectWithPsk(pwInput.text);
        pwNet = null;
    }
    onPwNetChanged: {
        pwInput.text = "";
        pwVisible = false;
        if (pwNet) Qt.callLater(() => pwInput.forceActiveFocus());
    }

    // Report failures for whichever network is connecting.
    Instantiator {
        model: root.wifiDev?.networks ?? null
        delegate: Connections {
            required property var modelData
            target: modelData
            function onConnectionFailed(reason) {
                const n = modelData;
                if (reason === ConnectionFailReason.NoSecrets && root.needsPsk(n)) {
                    root.pwNet = n;
                    root.wifiMsg = `${n.name}: password required or wrong`;
                } else {
                    root.wifiMsg = `${n.name}: ${ConnectionFailReason.toString(reason)}`;
                }
            }
        }
    }

    // ---------------- Bluetooth (Quickshell.Bluetooth / BlueZ) ----------------
    readonly property var btAdapter: Bluetooth.defaultAdapter
    readonly property bool btOn: btAdapter?.enabled ?? false
    readonly property var btDevices: btAdapter?.devices.values ?? []
    readonly property var btPairedSorted: btDevices.filter(d => d.paired || d.bonded)
        .sort((a, b) => (b.connected - a.connected) || a.name.localeCompare(b.name))
    readonly property var btFoundSorted: btDevices.filter(d => !d.paired && !d.bonded && d.deviceName !== "")
        .sort((a, b) => a.name.localeCompare(b.name))
    property var btPaired: []
    property var btFound: []
    onBtPairedSortedChanged: if (!sameList(btPairedSorted, btPaired)) btPaired = btPairedSorted
    onBtFoundSortedChanged: if (!sameList(btFoundSorted, btFound)) btFound = btFoundSorted
    readonly property var btConnected: btPaired.filter(d => d.connected).map(d => d.name)
    property bool btScanStarted: false
    property var btPairing: null
    property string btMsg: ""

    function btGlyph(icon) {
        if (/headset|headphone/.test(icon)) return glyph.headphones;
        if (/audio|speaker/.test(icon)) return glyph.speaker;
        if (/keyboard/.test(icon)) return glyph.keyboard;
        if (/mouse|tablet/.test(icon)) return glyph.mouse;
        if (/phone/.test(icon)) return glyph.phone;
        if (/gaming|joystick/.test(icon)) return glyph.gamepad;
        if (/video|display/.test(icon)) return glyph.monitor;
        if (/computer/.test(icon)) return glyph.laptop;
        return glyph.bt;
    }
    function btToggle() {
        const a = btAdapter;
        if (!a) return;
        if (a.state === BluetoothAdapterState.Blocked) { rfkillUnblock.running = true; return; }
        a.enabled = !a.enabled;
    }
    function btPair(d) {
        btMsg = "";
        btPairing = d;
        d.pair();
    }
    Connections {
        target: root.btPairing
        function onPairedChanged() {
            const d = root.btPairing;
            if (!d?.paired) return;
            d.trusted = true;
            d.connect();
            root.btPairing = null;
        }
        function onPairingChanged() {
            const d = root.btPairing;
            if (d && !d.pairing && !d.paired) {
                root.btMsg = `Pairing with ${d.name} failed`;
                root.btPairing = null;
            }
        }
    }
    // soft-blocked adapter: Bluez can't power it, unblock via rfkill first (/dev/rfkill is user-writable)
    Process {
        id: rfkillUnblock
        command: ["rfkill", "unblock", "bluetooth"]
        onExited: Qt.callLater(() => { if (root.btAdapter) root.btAdapter.enabled = true })
    }

    // ---------------- scanning only while open ----------------
    function syncScanning() {
        if (wifiDev) wifiDev.scannerEnabled = active && Networking.wifiEnabled;
        const a = btAdapter;
        if (!a) return;
        const want = active && allowDiscovery;
        // only stop discovery we started ourselves (BlueZ errors otherwise)
        if (want && a.enabled && !btScanStarted && !a.discovering) { a.discovering = true; btScanStarted = true; }
        else if (!want && btScanStarted) { if (a.enabled && a.discovering) a.discovering = false; btScanStarted = false; }
    }
    // config reloads keep the process alive, so don't leave scanners running
    Component.onDestruction: {
        if (wifiDev) wifiDev.scannerEnabled = false;
        if (btScanStarted && btAdapter?.enabled && btAdapter.discovering) btAdapter.discovering = false;
    }

    // ---------------- Workspaces strip (Quickshell.Hyprland) ----------------
    readonly property var workspaces: Hyprland.workspaces.values
        .map(w => ({ id: Globals.wsId(w), name: w.name, toplevels: w.toplevels }))
        .filter(w => w.id > 0 && w.id !== Globals.widgetsWorkspace)
        .sort((a, b) => a.id - b.id)
    readonly property int focusedWs: Globals.wsId(Hyprland.focusedWorkspace)
    function appIcon(tl) {
        const id = tl?.wayland?.appId || tl?.lastIpcObject?.class || "";
        if (!id) return "";
        const e = DesktopEntries.byId(id) ?? DesktopEntries.heuristicLookup(id);
        return Quickshell.iconPath(e?.icon ?? id, true);
    }
    function gotoWorkspace(id) {
        Hyprland.dispatch(`hl.dsp.focus({workspace=${id}})`);   // Hyprland 0.57 Lua dispatch
        closeRequested();
    }
    function gotoWidgets() {
        Globals.dashboardRequest("open");   // Dashboard.qml re-maps its window if needed
        closeRequested();
    }

    function activated() {
        refreshBrightness();
        refreshBatInfo();
        Hyprland.refreshWorkspaces();
        Hyprland.refreshToplevels();
        playGlitch();
    }
    onActiveChanged: {
        syncScanning();
        if (active) {
            activated();
        } else {
            pwNet = null; wifiMsg = ""; btMsg = ""; openDropdown = "";
        }
    }
    onAllowDiscoveryChanged: syncScanning()
    onWifiDevChanged: syncScanning()
    onBtAdapterChanged: { btScanStarted = false; syncScanning(); }
    Connections {
        target: Networking
        function onWifiEnabledChanged() {
            root.syncScanning();
            root.logEvent(Networking.wifiEnabled ? "wifi.radio ▸ on" : "wifi.radio ▸ off", Networking.wifiEnabled ? "ok" : "warn");
        }
    }
    Connections {
        target: root.btAdapter
        function onEnabledChanged() {
            root.btScanStarted = false;
            root.syncScanning();
            root.logEvent(root.btOn ? "bt.radio ▸ on" : "bt.radio ▸ off", root.btOn ? "ok" : "warn");
        }
    }

    // ---------------- Audio (Quickshell.Services.Pipewire) ----------------
    readonly property var sink: Pipewire.defaultAudioSink
    readonly property var source: Pipewire.defaultAudioSource
    PwObjectTracker { objects: [root.sink, root.source] }
    readonly property var sinks: Pipewire.nodes.values.filter(n => n.audio && n.isSink && !n.isStream)
    readonly property var sources: Pipewire.nodes.values.filter(n => n.audio && !n.isSink && !n.isStream)
    property string openDropdown: ""   // "" | sink | source

    // Per-app mixer: playback (AudioOutStream) and recording (AudioInStream) streams.
    // Note: playback streams report isSink=true in 0.3.2, so filter on the node type.
    readonly property var appStreams: Pipewire.nodes.values.filter(n => n.type === PwNodeType.AudioOutStream && !root.isMonitorStream(n))
    readonly property var recStreams: Pipewire.nodes.values.filter(n => n.type === PwNodeType.AudioInStream && !root.isMonitorStream(n) && !root.isOwnVisualiser(n))
    // bind streams only while the panel is open (properties + live volume/mute)
    PwObjectTracker { objects: root.active ? root.appStreams.concat(root.recStreams) : [] }
    // the wave deck's own cava capture shouldn't show up as a recording app
    function isOwnVisualiser(n) {
        const p = n.properties ?? {};
        return /^cava\b/i.test(n.name ?? "") || /^cava\b/i.test(n.description ?? "")
            || p["application.process.binary"] === "cava" || p["application.name"] === "cava";
    }
    function isMonitorStream(n) { return n.properties?.["stream.monitor"] === "true" }
    function nodeName(n) { return n ? (n.description || n.nickname || n.name) : "None" }

    // ---------------- Brightness (brightnessctl, hidden if absent) ----------------
    property bool hasBrightness: false
    property real brightness: 0
    property real brightPending: -1
    function refreshBrightness() { if (!brightRead.running) brightRead.running = true }
    function setBrightness(v) {
        brightness = Math.max(0.01, v);
        brightPending = brightness;
        if (!brightSet.running) flushBrightness();
    }
    function flushBrightness() {
        if (brightPending < 0) return;
        brightSet.command = ["brightnessctl", "--class=backlight", "-q", "set", Math.round(brightPending * 100) + "%"];
        brightPending = -1;
        brightSet.running = true;
    }
    Process {
        id: brightRead
        command: ["sh", "-c", "command -v brightnessctl >/dev/null && brightnessctl --class=backlight -m info"]
        stdout: StdioCollector {
            onStreamFinished: {
                // intel_backlight,backlight,76800,40%,192000
                const f = (text.trim().split("\n")[0] ?? "").split(",");
                const cur = Number(f[2]), max = Number(f[4]);
                root.hasBrightness = f.length >= 5 && max > 0;
                if (root.hasBrightness && root.brightPending < 0 && !brightSet.running) root.brightness = cur / max;
            }
        }
    }
    Process { id: brightSet; onExited: Qt.callLater(root.flushBrightness) }
    Component.onCompleted: {
        refreshBrightness();
        refreshBatInfo();
        if (active) { syncScanning(); activated(); }   // hosts that start out shown
    }
    Timer {   // pick up brightness-key changes while open
        interval: 2000; repeat: true
        running: root.active && root.hasBrightness
        onTriggered: root.refreshBrightness()
    }

    // ---------------- Battery / power (Quickshell.Services.UPower) ----------------
    readonly property var bat: UPower.displayDevice
    readonly property bool hasBattery: bat?.isLaptopBattery ?? false
    readonly property real batPct: (bat?.percentage ?? 0) * ((bat?.percentage ?? 0) > 1 ? 1 : 100)
    readonly property bool charging: bat?.state === UPowerDeviceState.Charging
    readonly property bool batFull: bat?.state === UPowerDeviceState.FullyCharged
    readonly property bool batLow: hasBattery && !charging && batPct <= 15
    readonly property string rangeText: {
        const t = charging ? bat?.timeToFull : bat?.timeToEmpty;
        if (!t || t <= 0) return batFull ? "FULL" : "--:--";
        const h = Math.floor(t / 3600), m = Math.floor((t % 3600) / 60);
        return `${h}:${String(m).padStart(2, "0")} H`;
    }
    readonly property string pwrState: !hasBattery ? "AC" : charging ? "CHG" : UPower.onBattery ? "BAT" : "AC"
    readonly property string batStateText: !hasBattery ? "NO BATTERY"
        : charging ? "CHARGING" : batFull ? "FULLY CHARGED"
        : UPower.onBattery ? "DISCHARGING" : "PLUGGED · IDLE"
    // UPower's QML device type has no voltage / cycle-count / design-health: read them from
    // `upower -i` while the panel is up (one cheap CLI query, refreshed on open and every 10 s).
    property real batVolt: NaN
    property int batCycles: -1
    property real batHealth: NaN
    function refreshBatInfo() { if (!batInfoRead.running) batInfoRead.running = true }
    function parseBatInfo(txt) {
        const grab = re => { const m = txt.match(re); return m ? Number(m[1]) : NaN; };
        root.batVolt = grab(/voltage:\s+([\d.]+)\s*V/);
        root.batCycles = grab(/charge-cycles:\s+(\d+)/);
        root.batHealth = grab(/^\s+capacity:\s+([\d.]+)%/m);
    }
    Process {
        id: batInfoRead
        command: ["sh", "-c", "upower -i $(upower -e | grep -i bat | head -n1) 2>/dev/null"]
        stdout: StdioCollector { onStreamFinished: root.parseBatInfo(text) }
    }
    Timer {
        interval: 10000; repeat: true
        running: root.active && root.hasBattery
        triggeredOnStart: true
        onTriggered: root.refreshBatInfo()
    }
    function profName(p) {
        return p === PowerProfile.PowerSaver ? "ECO" : p === PowerProfile.Performance ? "OVR" : "BAL";
    }

    // ---------------- event log [18] ----------------
    property bool logArmed: false        // skip the burst of initial "changes" while services load
    Timer { interval: 2500; running: true; onTriggered: root.logArmed = true }
    property var events: [{ t: Qt.formatTime(new Date(), "hh:mm:ss"), msg: "sys.ctrl ▸ online", kind: "ok" }]
    function logEvent(msg, kind) {
        if (!logArmed) return;
        events = events.concat([{ t: Qt.formatTime(new Date(), "hh:mm:ss"), msg: msg, kind: kind ?? "info" }]).slice(-4);
    }
    property string lastWifi: ""
    onWifiActiveChanged: {
        const n = wifiActive?.name ?? "";
        if (n === lastWifi) return;
        if (n) logEvent(`wifi.link ▸ ${n}`, "ok");
        else logEvent(`wifi.drop ▸ ${lastWifi}`, "warn");
        lastWifi = n;
    }
    property var lastBt: []
    onBtConnectedChanged: {
        for (const n of btConnected) if (!lastBt.includes(n)) logEvent(`bt.link ▸ ${n}`, "ok");
        for (const n of lastBt) if (!btConnected.includes(n)) logEvent(`bt.drop ▸ ${n}`, "warn");
        lastBt = btConnected;
    }
    onSinkChanged: if (sink) logEvent(`audio.out ▸ ${nodeName(sink)}`)
    onSourceChanged: if (source) logEvent(`audio.in ▸ ${nodeName(source)}`)
    onWifiMsgChanged: if (wifiMsg) logEvent(`wifi.err ▸ ${wifiMsg}`, "err")
    onBtMsgChanged: if (btMsg) logEvent(`bt.err ▸ ${btMsg}`, "err")
    onBatLowChanged: if (batLow) logEvent(`pwr.warn ▸ battery ${Math.round(batPct)}%`, "err")
    Connections {
        target: PowerProfiles
        function onProfileChanged() { root.logEvent(`pwr.profile ▸ ${root.profName(PowerProfiles.profile)}`) }
    }
    Connections {
        target: UPower
        function onOnBatteryChanged() { root.logEvent(UPower.onBattery ? "pwr.src ▸ battery" : "pwr.src ▸ ac adapter", UPower.onBattery ? "warn" : "ok") }
    }

    // ================= frame [1] =================
    property real glitchAmt: 0
    SequentialAnimation {
        id: glitchAnim
        // ~180 ms: 3 flicker frames with horizontal jitter, then settle
        PropertyAction { target: jit; property: "x"; value: 9 }
        PropertyAction { target: frame; property: "opacity"; value: 0.35 }
        PropertyAction { target: root; property: "glitchAmt"; value: 1 }
        PauseAnimation { duration: 35 }
        PropertyAction { target: jit; property: "x"; value: -6 }
        PropertyAction { target: frame; property: "opacity"; value: 1 }
        PauseAnimation { duration: 35 }
        PropertyAction { target: jit; property: "x"; value: 4 }
        PropertyAction { target: frame; property: "opacity"; value: 0.55 }
        PropertyAction { target: root; property: "glitchAmt"; value: 0.6 }
        PauseAnimation { duration: 35 }
        PropertyAction { target: frame; property: "opacity"; value: 1 }
        ParallelAnimation {
            NumberAnimation { target: jit; property: "x"; to: 0; duration: 75; easing.type: Easing.OutCubic }
            NumberAnimation { target: root; property: "glitchAmt"; to: 0; duration: 75 }
        }
    }

    Item {
        id: frame
        anchors.fill: parent
        transform: Translate { id: jit }

        RectangularShadow {   // soft drop shadow under the glass slab
            anchors.fill: parent
            radius: Theme.radius
            blur: 26
            spread: 0
            color: Theme.cyberGlow
            cached: true
        }
        Rectangle {           // glass body: blurred desktop behind + a lighter sheen at the top
            anchors.fill: parent
            radius: Theme.radius
            gradient: Gradient {
                GradientStop { position: 0.0; color: Theme.cyberFillTop }
                GradientStop { position: 0.30; color: Theme.cyberFill }
                GradientStop { position: 1.0; color: Theme.cyberFill }
            }
            border.width: 1
            border.color: Theme.cyberEdge
        }
        // inner sheen: light falling from the top-left, fading out before the panel's middle
        Rectangle {
            anchors { left: parent.left; right: parent.right; top: parent.top; margins: 1 }
            height: parent.height * 0.46
            radius: Theme.radius
            gradient: Gradient {
                GradientStop { position: 0.0;  color: Theme.cyberSheen }
                GradientStop { position: 0.55; color: Qt.rgba(1, 1, 1, 0.03) }
                GradientStop { position: 1.0;  color: Qt.rgba(1, 1, 1, 0.0) }
            }
        }
        // bottom vignette: reads as the thickness of the slab
        Rectangle {
            anchors { left: parent.left; right: parent.right; bottom: parent.bottom; margins: 1 }
            height: parent.height * 0.24
            radius: Theme.radius
            gradient: Gradient {
                GradientStop { position: 0.0; color: Qt.rgba(0, 0, 0, 0.0) }
                GradientStop { position: 1.0; color: Theme.cyberVignette }
            }
        }
        // 1px bright lip along the top edge (inset by the radius so it follows the curve)
        Rectangle {
            anchors { top: parent.top; left: parent.left; right: parent.right
                      topMargin: 1; leftMargin: Theme.radius + 2; rightMargin: Theme.radius + 2 }
            implicitHeight: 1
            color: Theme.cyberLip
        }
        // thin specular line down the left edge
        Rectangle {
            anchors { left: parent.left; top: parent.top; bottom: parent.bottom
                      leftMargin: 1; topMargin: Theme.radius + 2; bottomMargin: Theme.radius + 2 }
            implicitWidth: 1
            color: Qt.rgba(1, 1, 1, 0.10)
        }
        // faint HUD dot grid over the glass (kept inside the rounded corners)
        Canvas {
            anchors { fill: parent; margins: 3 }
            renderTarget: Canvas.Image
            onWidthChanged: requestPaint()
            onHeightChanged: requestPaint()
            onPaint: {
                const c = getContext("2d");
                c.reset();
                c.fillStyle = "rgba(255,255,255,0.055)";
                for (let y = 0; y < height; y += 16)
                    for (let x = 0; x < width; x += 16) c.fillRect(x, y, 1, 1);
            }
        }

        GlobeBackdrop { body: root; anchors { fill: parent; margins: 1 } }

        MouseArea { anchors.fill: parent; onClicked: root.openDropdown = "" }   // swallow clicks, close dropdowns

        FocusScope {
            id: keys
            anchors.fill: parent
            Keys.onPressed: e => {
                if ([Qt.Key_Left, Qt.Key_Right, Qt.Key_Up, Qt.Key_Down, Qt.Key_Home].includes(e.key)) {
                    root.coinKey(e.key);
                    e.accepted = true;
                }
            }
            Keys.onEscapePressed: {
                if (root.openDropdown !== "") root.openDropdown = "";
                else root.closeRequested();
            }

            ColumnLayout {
                anchors { fill: parent; leftMargin: 16; rightMargin: 16; topMargin: 12; bottomMargin: 10 }
                spacing: 0

                // ---------- header: workspace chips ----------
                RowLayout {
                    Layout.fillWidth: true
                    Layout.preferredHeight: 28
                    spacing: 14
                    // [7] battery stats, top-left
                    GridLayout {   // TO FULL · RATE · HLTH
                        Layout.alignment: Qt.AlignVCenter
                        columns: 3
                        columnSpacing: 16
                        rowSpacing: 0
                        Metric {
                            Layout.fillWidth: false
                            k: root.charging ? "TO FULL" : "LEFT"
                            v: root.rangeText
                        }
                        Metric {
                            Layout.fillWidth: false
                            k: "RATE"
                            v: `${Math.abs(root.bat?.changeRate ?? 0).toFixed(1)} W`
                            vColor: root.charging ? Theme.neonCyan : Theme.fg
                        }
                        Metric {
                            Layout.fillWidth: false
                            k: "HLTH"
                            v: isNaN(root.batHealth) ? "--" : `${root.batHealth.toFixed(0)}%`
                            vColor: root.batHealth < 80 ? Theme.warn : Theme.fg
                        }
                    }
                    Item {
                        Layout.fillWidth: true
                        implicitHeight: 24
                        clip: true
                        RowLayout {
                            anchors { right: parent.right; verticalCenter: parent.verticalCenter }
                            spacing: 5
                            Repeater {
                                model: root.workspaces
                                delegate: Item {
                                    id: chip
                                    required property var modelData
                                    readonly property bool current: modelData.id === root.focusedWs
                                    readonly property var wins: modelData.toplevels?.values ?? []
                                    implicitWidth: chipRow.implicitWidth + 12
                                    implicitHeight: 22
                                    RowLayout {
                                        id: chipRow
                                        anchors.centerIn: parent
                                        spacing: 4
                                        Label {
                                            text: String(chip.modelData.id).padStart(2, "0")
                                            color: chip.current ? Theme.accent : Theme.fg
                                            font.bold: chip.current
                                            font.pixelSize: Theme.fontSize - 1
                                        }
                                        Repeater {
                                            model: chip.wins.slice(0, 3)
                                            delegate: Item {
                                                id: winIcon
                                                required property var modelData
                                                readonly property string src: root.appIcon(modelData)
                                                implicitWidth: 13; implicitHeight: 13
                                                IconImage {
                                                    anchors.fill: parent
                                                    visible: winIcon.src !== ""
                                                    source: winIcon.src
                                                    opacity: chip.current ? 1 : 0.75
                                                }
                                                Icon {
                                                    anchors.centerIn: parent
                                                    visible: winIcon.src === ""
                                                    text: Icons.app
                                                    color: Theme.fgDim
                                                    font.pixelSize: Theme.fontSize - 2
                                                }
                                            }
                                        }
                                        Label {
                                            visible: chip.wins.length > 3
                                            text: "+" + (chip.wins.length - 3)
                                            color: Theme.fgDim
                                            font.pixelSize: Theme.fontSize - 3
                                        }
                                    }
                                    MouseArea {
                                        id: chipMouse
                                        anchors.fill: parent
                                        hoverEnabled: true
                                        cursorShape: Qt.PointingHandCursor
                                        onClicked: root.gotoWorkspace(chip.modelData.id)
                                    }
                                    Rectangle {   // active line
                                        anchors { left: parent.left; right: parent.right; bottom: parent.bottom }
                                        height: 2
                                        radius: 1
                                        color: chip.current ? Theme.accent
                                             : chipMouse.containsMouse ? Theme.cyberLine : "transparent"
                                    }
                                }
                            }
                            Item {   // widgets workspace
                                id: widgetsChip
                                readonly property bool current: root.focusedWs === Globals.widgetsWorkspace
                                implicitWidth: wLabel.implicitWidth + 12
                                implicitHeight: 22
                                Label {
                                    id: wLabel
                                    anchors.centerIn: parent
                                    text: "W"
                                    color: Theme.neonCyan
                                    font.bold: widgetsChip.current
                                    font.pixelSize: Theme.fontSize - 1
                                }
                                MouseArea {
                                    id: widgetsMouse
                                    anchors.fill: parent
                                    hoverEnabled: true
                                    cursorShape: Qt.PointingHandCursor
                                    onClicked: root.gotoWidgets()
                                }
                                Rectangle {   // active line
                                    anchors { left: parent.left; right: parent.right; bottom: parent.bottom }
                                    height: 2
                                    radius: 1
                                    color: widgetsChip.current ? Theme.neonCyan : (widgetsMouse.containsMouse ? Theme.neonCyan : "transparent")
                                    opacity: widgetsChip.current ? 1 : 0.4
                                }
                            }
                        }
                    }
                }

                // ---------- three columns ----------
                RowLayout {
                    id: cols
                    Layout.fillWidth: true
                    Layout.fillHeight: true
                    spacing: 0
                    // from the root, not cols.width: that feeds back into the layout (recursive rearrange)
                    readonly property real colW: (root.width - 32 - 2) / 3

                    // ===== [5] POWER.CORE =====
                    ColumnLayout {
                        Layout.preferredWidth: cols.colW - 14
                        Layout.fillHeight: true
                        Layout.topMargin: 10
                        Layout.rightMargin: 14
                        spacing: 8


                        // [6] core visualiser: the ASCII cat dancing straight on the glass (assets/ascii-cat.js)
                        Item {
                            id: coreVis
                            Layout.fillWidth: true
                            Layout.fillHeight: true
                            Layout.minimumHeight: 110
                            Layout.topMargin: 2
                            clip: true

                            property int frame: 0
                            // vertical squash of the glyph grid: lower = wider cat
                            // (0.80 = terminal-true proportions, 0.42 = spans the full column width)
                            property real artLineHeight: 0.82

                            // Iosevka is monospace, so one glyph advance sizes the whole grid
                            TextMetrics {
                                id: glyphM
                                font.family: Theme.font
                                font.pixelSize: 100
                                text: "X"
                            }
                            readonly property real glyphEm: Math.max(0.1, glyphM.advanceWidth / 100)
                            readonly property real byWidth: width / (AsciiCat.cols * glyphEm)
                            readonly property real lineEm: Math.max(0.5, glyphM.height / 100)   // font's natural line height per px
                            readonly property real byHeight: height / (AsciiCat.rows * artLineHeight * lineEm)
                            // fraction of the available box the cat may fill
                            property real artScale: 0.92
                            readonly property real artSize: Math.max(1, Math.min(byWidth, byHeight) * artScale)

                            Text {
                                anchors.fill: parent
                                text: AsciiCat.frames[coreVis.frame % AsciiCat.frames.length]
                                color: Qt.alpha(Theme.accent, 0.92)
                                font.family: Theme.font
                                font.pixelSize: coreVis.artSize
                                lineHeight: coreVis.artLineHeight
                                lineHeightMode: Text.ProportionalHeight
                                wrapMode: Text.NoWrap
                                horizontalAlignment: Text.AlignHCenter
                                verticalAlignment: Text.AlignVCenter
                            }
                            Timer {
                                interval: AsciiCat.delay
                                running: root.active
                                repeat: true
                                onTriggered: coreVis.frame++
                            }
                        }

                        // [8] power profiles
                        SubHeading { text: "PWR.PROFILE" }
                        RowLayout {
                            Layout.fillWidth: true
                            spacing: 6
                            Repeater {
                                model: [
                                    { p: PowerProfile.PowerSaver,  label: "ECO" },
                                    { p: PowerProfile.Balanced,    label: "BAL" },
                                    { p: PowerProfile.Performance, label: "OVR" },
                                ]
                                delegate: Rectangle {
                                    id: prof
                                    required property var modelData
                                    readonly property bool current: PowerProfiles.profile === modelData.p
                                    readonly property bool usable: modelData.p !== PowerProfile.Performance
                                                                   || PowerProfiles.hasPerformanceProfile
                                    Layout.fillWidth: true
                                    implicitHeight: 34
                                    radius: Theme.radius
                                    opacity: usable ? 1 : 0.35
                                    color: current ? Qt.alpha(Theme.accent, 0.12) : (profMouse.containsMouse ? Qt.alpha(Theme.accent, 0.07) : Theme.cyberInner)
                                    border.width: 1
                                    border.color: current ? Qt.alpha(Theme.accent, 0.7) : Theme.cyberLine
                                    Label {
                                        anchors.centerIn: parent
                                        text: prof.modelData.label
                                        color: prof.current ? Theme.accent : Theme.fg
                                        font.bold: true
                                        font.letterSpacing: 2
                                    }
                                    MouseArea {
                                        id: profMouse
                                        anchors.fill: parent
                                        hoverEnabled: true
                                        enabled: prof.usable
                                        cursorShape: Qt.PointingHandCursor
                                        onClicked: PowerProfiles.profile = prof.modelData.p
                                    }
                                }
                            }
                        }
                        Item { implicitHeight: 2 }
                    }

                    Item { implicitWidth: 1; Layout.fillHeight: true }   // column gap (no divider line)

                    // ===== [9] AUDIO.MATRIX =====
                    ColumnLayout {
                        Layout.preferredWidth: cols.colW - 28
                        Layout.fillHeight: true
                        Layout.topMargin: 10
                        Layout.leftMargin: 14
                        Layout.rightMargin: 14
                        spacing: 7


                        // [10] sliders
                        SliderRow {
                            Layout.topMargin: 4
                            label: "OUT"
                            value: root.sink?.audio?.volume ?? 0
                            muted: root.sink?.audio?.muted ?? false
                            onMoved: v => { if (root.sink?.audio) root.sink.audio.volume = v }
                            onMuteClicked: if (root.sink?.audio) root.sink.audio.muted = !root.sink.audio.muted
                        }
                        SliderRow {
                            visible: root.source?.audio != null
                            label: "MIC"
                            value: root.source?.audio?.volume ?? 0
                            muted: root.source?.audio?.muted ?? false
                            onMoved: v => { if (root.source?.audio) root.source.audio.volume = v }
                            onMuteClicked: if (root.source?.audio) root.source.audio.muted = !root.source.audio.muted
                        }
                        SliderRow {
                            visible: root.hasBrightness
                            label: "LUX"
                            value: root.brightness
                            canMute: false
                            fillColor: Theme.neonCyan
                            onMoved: v => root.setBrightness(v)
                        }

                        // [11] device pickers (z: the open list draws over the mixer)
                        Dropdown {
                            Layout.topMargin: 3
                            label: "SINK"
                            options: root.sinks.map(n => root.nodeName(n))
                            currentIndex: root.sinks.indexOf(root.sink)
                            expanded: root.openDropdown === "sink"
                            onToggle: root.openDropdown = expanded ? "" : "sink"
                            onPicked: i => { Pipewire.preferredDefaultAudioSink = root.sinks[i]; root.openDropdown = "" }
                        }
                        Dropdown {
                            visible: root.sources.length > 0
                            label: "SRC"
                            options: root.sources.map(n => root.nodeName(n))
                            currentIndex: root.sources.indexOf(root.source)
                            expanded: root.openDropdown === "source"
                            onToggle: root.openDropdown = expanded ? "" : "source"
                            onPicked: i => { Pipewire.preferredDefaultAudioSource = root.sources[i]; root.openDropdown = "" }
                        }

                        // [12] per-app mixer
                        SubHeading {
                            Layout.topMargin: 3
                            text: `PROC.MIXER · ${root.appStreams.length + root.recStreams.length}`
                        }
                        Flickable {
                            id: mixFlick
                            visible: root.appStreams.length + root.recStreams.length > 0
                            Layout.fillWidth: true
                            Layout.preferredHeight: Math.min(mixCol.implicitHeight, root.listCap(3))
                            contentHeight: mixCol.implicitHeight
                            interactive: contentHeight > height
                            clip: true
                            boundsBehavior: Flickable.StopAtBounds
                            ColumnLayout {
                                id: mixCol
                                width: mixFlick.width
                                spacing: 1
                                Repeater {
                                    model: root.appStreams
                                    delegate: AppRow {
                                        required property var modelData
                                        Layout.fillWidth: true
                                        node: modelData
                                    }
                                }
                                Repeater {
                                    model: root.recStreams
                                    delegate: AppRow {
                                        required property var modelData
                                        Layout.fillWidth: true
                                        node: modelData
                                        recording: true
                                    }
                                }
                            }
                        }
                        WaveDeck { body: root; Layout.topMargin: 6 }
                    }

                    Item { implicitWidth: 1; Layout.fillHeight: true }   // column gap (no divider line)

                    // ===== [13] LINK.GRID =====
                    ColumnLayout {
                        Layout.preferredWidth: cols.colW - 14
                        Layout.fillHeight: true
                        Layout.topMargin: 10
                        Layout.leftMargin: 14
                        spacing: 8


                        // [14-16] tiles
                        RowLayout {
                            Layout.fillWidth: true
                            Layout.topMargin: 4
                            spacing: 6
                            Tile {
                                label: "WIFI"
                                status: !Networking.wifiHardwareEnabled ? "HW KILL"
                                      : !Networking.wifiEnabled ? "OFF"
                                      : root.wifiActive ? root.wifiActive.name
                                      : root.wifiDev ? "IDLE" : "NO DEV"
                                dotColor: !Networking.wifiEnabled || !Networking.wifiHardwareEnabled ? Theme.neonMagenta
                                        : root.wifiActive ? Theme.accent : Theme.neonCyan
                                on: Networking.wifiEnabled
                                toggleEnabled: Networking.wifiHardwareEnabled
                                selected: root.page === "wifi"
                                onClicked: root.page = "wifi"
                                onToggled: Networking.wifiEnabled = !Networking.wifiEnabled
                            }
                            Tile {
                                label: "BT"
                                status: {
                                    const a = root.btAdapter;
                                    if (!a) return "NO ADAPTER";
                                    if (a.state === BluetoothAdapterState.Blocked) return "BLOCKED";
                                    if (!a.enabled) return "OFF";
                                    return root.btConnected.length ? root.btConnected.join(", ") : "ON";
                                }
                                dotColor: !root.btOn ? Theme.neonMagenta : root.btConnected.length ? Theme.accent : Theme.neonCyan
                                on: root.btOn
                                toggleEnabled: root.btAdapter !== null
                                selected: root.page === "bt"
                                onClicked: root.page = "bt"
                                onToggled: root.btToggle()
                            }
                        }

                        // [17] list for the selected tile
                        // ----- Wi-Fi -----
                        ColumnLayout {
                            Layout.fillWidth: true
                            Layout.preferredHeight: root.pageH   // same on every page: the coin stays put
                            Layout.maximumHeight: root.pageH
                            clip: true
                            visible: root.page === "wifi"
                            spacing: 4
                            SubHeading {
                                text: !Networking.wifiEnabled ? "WIFI.RADIO // OFFLINE"
                                    : root.wifiDev === null ? "NO WIFI DEVICE"
                                    : root.wifiList.length ? `NET.SCAN · ${root.wifiList.length} NODE${root.wifiList.length === 1 ? "" : "S"}` : "NET.SCAN · SCANNING…"
                                color: Networking.wifiEnabled ? Theme.fgDim : Theme.neonMagenta
                            }
                            Flickable {
                                id: wifiFlick
                                visible: Networking.wifiEnabled && root.wifiList.length > 0
                                Layout.fillWidth: true
                                Layout.preferredHeight: Math.min(wifiCol.implicitHeight, root.listCap(3))
                                contentHeight: wifiCol.implicitHeight
                                interactive: contentHeight > height
                                clip: true
                                boundsBehavior: Flickable.StopAtBounds
                                ColumnLayout {
                                    id: wifiCol
                                    width: wifiFlick.width
                                    spacing: 1
                                    RowLayout {   // width probe for the tag column (never shown)
                                        id: wifiTailProbe
                                        visible: false
                                        spacing: 4
                                        Tag { text: "SAVED" }
                                        RowLayout { spacing: 4; CyberButton { text: "DROP" } GlyphButton { icon: glyph.trash } }
                                    }
                                    Repeater {
                                        model: root.wifiList
                                        delegate: NodeRow {
                                            id: netRow
                                            required property var modelData
                                            readonly property bool busy: modelData.state === ConnectionState.Connecting
                                                                      || modelData.state === ConnectionState.Disconnecting
                                            Layout.fillWidth: true
                                            strength: modelData.signalStrength
                                            tailWidth: wifiTailProbe.implicitWidth
                                            title: modelData.name
                                            highlighted: modelData.connected
                                            tags: {
                                                const n = modelData, t = [];
                                                if (n.state === ConnectionState.Connecting) t.push({ t: "SYNC…", c: Theme.neonCyan });
                                                else if (n.state === ConnectionState.Disconnecting) t.push({ t: "DROP…", c: Theme.neonMagenta });
                                                else if (n.connected) t.push({ t: "LINK", c: Theme.accent });
                                                else if (n.known) t.push({ t: "SAVED", c: Theme.fgDim });
                                                return t;
                                            }
                                            leadSlot: true
                                            lead: root.isEnterprise(modelData) ? { t: "ENT", c: Theme.neonCyan }
                                                : root.isSecured(modelData) ? { t: "LOCK", c: Theme.fgDim } : null
                                            onClicked: root.wifiClick(modelData)
                                            CyberButton {
                                                visible: netRow.modelData.connected
                                                text: "DROP"
                                                danger: true
                                                onClicked: netRow.modelData.disconnect()
                                            }
                                            GlyphButton {
                                                visible: netRow.modelData.known && !netRow.busy
                                                icon: glyph.trash
                                                hoverColor: Theme.neonMagenta
                                                onClicked: netRow.modelData.forget()
                                            }
                                        }
                                    }
                                }
                            }
                            Item { Layout.fillWidth: true; Layout.fillHeight: true }

                            // password prompt (outside the list so rebuilding rows can't eat the input)
                            RowLayout {
                                Layout.fillWidth: true
                                visible: root.pwNet !== null
                                spacing: 5
                                Caption { text: "KEY ▸"; color: Theme.accent }
                                Rectangle {
                                    Layout.fillWidth: true
                                    implicitHeight: 24
                                    radius: Theme.radius
                                    color: Qt.alpha(Theme.bg, 0.6)
                                    border.width: 1
                                    border.color: pwInput.activeFocus ? Theme.accent : Theme.cyberLine
                                    TextInput {
                                        id: pwInput
                                        anchors { fill: parent; leftMargin: 7; rightMargin: 7 }
                                        verticalAlignment: TextInput.AlignVCenter
                                        echoMode: root.pwVisible ? TextInput.Normal : TextInput.Password
                                        color: Theme.fg
                                        selectionColor: Theme.hover
                                        font.family: Theme.font
                                        font.pixelSize: Theme.fontSize - 1
                                        clip: true
                                        onAccepted: root.submitPassword()
                                        Label {
                                            anchors.fill: parent
                                            visible: !pwInput.text
                                            text: `passphrase: ${root.pwNet?.name ?? ""}`
                                            color: Theme.fgDim
                                            font.pixelSize: Theme.fontSize - 1
                                        }
                                    }
                                }
                                GlyphButton {
                                    icon: root.pwVisible ? glyph.eyeOff : glyph.eye
                                    onClicked: root.pwVisible = !root.pwVisible
                                }
                                CyberButton {
                                    text: "CONNECT"
                                    primary: true
                                    onClicked: root.submitPassword()
                                }
                            }
                            Label {
                                Layout.fillWidth: true
                                visible: root.wifiMsg !== ""
                                text: "! " + root.wifiMsg
                                color: Theme.neonMagenta
                                wrapMode: Text.Wrap
                                elide: Text.ElideNone
                                font.pixelSize: Theme.fontSize - 2
                            }
                        }

                        // ----- Bluetooth (paired + available in one scroller) -----
                        ColumnLayout {
                            Layout.fillWidth: true
                            Layout.preferredHeight: root.pageH   // same on every page: the coin stays put
                            Layout.maximumHeight: root.pageH
                            clip: true
                            visible: root.page === "bt"
                            spacing: 4
                            SubHeading {
                                visible: !root.btOn
                                text: root.btAdapter ? "BT.RADIO // OFFLINE" : "NO BT ADAPTER"
                                color: Theme.neonMagenta
                            }
                            Flickable {
                                id: btFlick
                                visible: root.btOn
                                Layout.fillWidth: true
                                Layout.preferredHeight: Math.min(btCol.implicitHeight, root.listCap(3))
                                contentHeight: btCol.implicitHeight
                                interactive: contentHeight > height
                                clip: true
                                boundsBehavior: Flickable.StopAtBounds
                                ColumnLayout {
                                    id: btCol
                                    width: btFlick.width
                                    spacing: 1
                                    SubHeading {
                                        visible: root.btPaired.length > 0
                                        text: `BT.PAIRED · ${root.btPaired.length}`
                                    }
                                    Repeater {
                                        model: root.btOn ? root.btPaired : []
                                        delegate: NodeRow {
                                            id: btRow
                                            required property var modelData
                                            readonly property bool busy: modelData.state === BluetoothDeviceState.Connecting
                                                                      || modelData.state === BluetoothDeviceState.Disconnecting
                                            Layout.fillWidth: true
                                            icon: root.btGlyph(modelData.icon)
                                            title: modelData.name
                                            highlighted: modelData.connected
                                            tags: {
                                                const d = modelData, t = [];
                                                if (d.state === BluetoothDeviceState.Connecting) t.push({ t: "SYNC…", c: Theme.neonCyan });
                                                else if (d.state === BluetoothDeviceState.Disconnecting) t.push({ t: "DROP…", c: Theme.neonMagenta });
                                                else if (d.connected) t.push({ t: "LINK", c: Theme.accent });
                                                else if (d.pairing) t.push({ t: "PAIR…", c: Theme.neonCyan });
                                                if (d.connected && d.batteryAvailable) t.push({ t: root.pct(d.battery), c: d.battery <= 0.15 ? Theme.neonMagenta : Theme.fgDim });
                                                return t;
                                            }
                                            onClicked: if (!busy) { modelData.connected ? modelData.disconnect() : modelData.connect() }
                                            CyberButton {
                                                visible: !btRow.busy
                                                text: btRow.modelData.connected ? "UNLINK" : "LINK"
                                                danger: btRow.modelData.connected
                                                onClicked: btRow.modelData.connected ? btRow.modelData.disconnect() : btRow.modelData.connect()
                                            }
                                        }
                                    }
                                    SubHeading {
                                        Layout.topMargin: 4
                                        text: root.btAdapter?.discovering ? `BT.SCAN · ${root.btFound.length} · SCANNING…` : `BT.SCAN · ${root.btFound.length}`
                                    }
                                    Repeater {
                                        model: root.btOn ? root.btFound : []
                                        delegate: NodeRow {
                                            id: foundRow
                                            required property var modelData
                                            Layout.fillWidth: true
                                            icon: root.btGlyph(modelData.icon)
                                            title: modelData.name
                                            tags: modelData.pairing ? [{ t: "PAIR…", c: Theme.neonCyan }] : []
                                            onClicked: if (!modelData.pairing) root.btPair(modelData)
                                            CyberButton {
                                                visible: !foundRow.modelData.pairing
                                                text: "PAIR"
                                                onClicked: root.btPair(foundRow.modelData)
                                            }
                                        }
                                    }
                                }
                            }
                            Item { Layout.fillWidth: true; Layout.fillHeight: true }
                            Label {
                                Layout.fillWidth: true
                                visible: root.btMsg !== ""
                                text: "! " + root.btMsg
                                color: Theme.neonMagenta
                                wrapMode: Text.Wrap
                                elide: Text.ElideNone
                                font.pixelSize: Theme.fontSize - 2
                            }
                        }

                        NousToken { body: root }   // one coin for all pages, below the fixed-height page area
                    }
                }

            }
        }

    }
}
