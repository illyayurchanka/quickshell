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
    function mul3(a, b) {
        const r = [];
        for (let i = 0; i < 3; i++)
            for (let j = 0; j < 3; j++)
                r.push(a[i*3] * b[j] + a[i*3+1] * b[3+j] + a[i*3+2] * b[6+j]);
        return r;
    }
    function rotX(deg) { const a = deg * Math.PI / 180, c = Math.cos(a), s = Math.sin(a); return [1,0,0, 0,c,-s, 0,s,c]; }
    function rotY(deg) { const a = deg * Math.PI / 180, c = Math.cos(a), s = Math.sin(a); return [c,0,s, 0,1,0, -s,0,c]; }
    function rotZ(deg) { const a = deg * Math.PI / 180, c = Math.cos(a), s = Math.sin(a); return [c,-s,0, s,c,0, 0,0,1]; }
    // screen matrix for a size×size item drawn about its centre: inner (3x3, pre-offset),
    // then offset [x,y,z], then rotation R, perspective (focal f), flattened for the 2D renderer
    function proj(size, R, off, inner, f) {
        const h = size / 2, I = inner;
        const toC = Qt.matrix4x4(1,0,0,-h, 0,1,0,-h, 0,0,1,0, 0,0,0,1);
        const inn = Qt.matrix4x4(I[0],I[1],I[2],0, I[3],I[4],I[5],0, I[6],I[7],I[8],0, 0,0,0,1);
        const tr  = Qt.matrix4x4(1,0,0,off[0], 0,1,0,off[1], 0,0,1,off[2], 0,0,0,1);
        const rr  = Qt.matrix4x4(R[0],R[1],R[2],0, R[3],R[4],R[5],0, R[6],R[7],R[8],0, 0,0,0,1);
        const pr  = Qt.matrix4x4(1,0,0,0, 0,1,0,0, 0,0,1,0, 0,0,-1/f,1);
        const fl  = Qt.matrix4x4(1,0,0,0, 0,1,0,0, 0,0,0,0, 0,0,0,1);
        const back = Qt.matrix4x4(1,0,0,h, 0,1,0,h, 0,0,1,0, 0,0,0,1);
        return back.times(fl).times(pr).times(rr).times(tr).times(inn).times(toC);
    }
    readonly property var ident3: [1,0,0, 0,1,0, 0,0,1]
    readonly property var mirrorX3: [-1,0,0, 0,1,0, 0,0,1]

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

    // ================= UI building blocks (every rounded rect uses Theme.radius) =================
    // Inline components can't see this file's ids, so they only use Theme and their properties.
    component Label: Text {
        color: Theme.fg
        font.family: Theme.font
        font.pixelSize: Theme.fontSize
        font.features: { "tnum": 1 }
        verticalAlignment: Text.AlignVCenter
        elide: Text.ElideRight
    }
    component Caption: Label {        // uppercase letter-spaced lettering
        color: Theme.fgDim
        font.pixelSize: Theme.fontSize - 2
        font.bold: true
        font.letterSpacing: 1.5
        font.capitalization: Font.AllUppercase
    }
    component Icon: Text {
        color: Theme.fg
        font.family: Theme.iconFont
        font.pixelSize: Theme.fontSize + 2
        horizontalAlignment: Text.AlignHCenter
        verticalAlignment: Text.AlignVCenter
    }
    // L-shaped accent lines on the four corners of the parent
    component Brackets: Item {
        id: br
        property color color: Theme.accent
        property real len: 18
        property real thick: 2
        Rectangle { width: br.len; height: br.thick; color: br.color }
        Rectangle { width: br.thick; height: br.len; color: br.color }
        Rectangle { x: br.width - br.len; width: br.len; height: br.thick; color: br.color }
        Rectangle { x: br.width - br.thick; width: br.thick; height: br.len; color: br.color }
        Rectangle { y: br.height - br.thick; width: br.len; height: br.thick; color: br.color }
        Rectangle { y: br.height - br.len; width: br.thick; height: br.len; color: br.color }
        Rectangle { x: br.width - br.len; y: br.height - br.thick; width: br.len; height: br.thick; color: br.color }
        Rectangle { x: br.width - br.thick; y: br.height - br.len; width: br.thick; height: br.len; color: br.color }
    }
    // Title with chromatic (magenta / cyan) ghosts; `amount` widens them during the glitch
    component GlitchText: Item {
        id: gt
        property string text
        property real amount: 0
        property int pixelSize: Theme.fontSize + 2
        implicitWidth: gtMain.implicitWidth
        implicitHeight: gtMain.implicitHeight
        Label { x: -1 - gt.amount * 3; text: gt.text; color: Theme.neonMagenta; opacity: 0.30; font.pixelSize: gt.pixelSize; font.bold: true; font.letterSpacing: 1.5 }
        Label { x: 1 + gt.amount * 2; y: gt.amount * 1.5; text: gt.text; color: Theme.neonCyan; opacity: 0.26; font.pixelSize: gt.pixelSize; font.bold: true; font.letterSpacing: 1.5 }
        Label { id: gtMain; text: gt.text; color: Theme.fg; font.pixelSize: gt.pixelSize; font.bold: true; font.letterSpacing: 1.5 }
    }
    // [5] [9] [13]: "◢ AUDIO.MATRIX"
    component SectionHeader: RowLayout {
        id: sh
        property string mark
        property bool markIsIcon: false
        property string title
        property string code
        Layout.fillWidth: true
        spacing: 7
        Label { text: sh.mark; color: Theme.accent; font.pixelSize: Theme.fontSize + 2; font.family: sh.markIsIcon ? Theme.iconFont : Theme.font }
        Label { text: sh.title; color: Theme.fg; font.bold: true; font.letterSpacing: 1.8; font.pixelSize: Theme.fontSize - 1 }
        Item { Layout.fillWidth: true }
    }
    // small uppercase sub-heading with a trailing hairline
    component SubHeading: RowLayout {
        id: sub
        property string text
        property color color: Theme.fgDim
        Layout.fillWidth: true
        spacing: 6
        Caption { text: sub.text; color: sub.color }
        Item { Layout.fillWidth: true }
    }
    // [ TEXT ] button; primary = filled neon, danger = magenta on hover
    component CyberButton: Rectangle {
        id: cb
        property string text
        property bool primary: false
        property bool danger: false
        signal clicked()
        implicitWidth: cbLabel.implicitWidth + 12
        implicitHeight: 18
        radius: Theme.radius
        readonly property color hi: danger ? Theme.neonMagenta : Theme.accent
        color: primary ? (cbMouse.containsMouse ? Qt.lighter(Theme.accent, 1.12) : Theme.accent)
                       : (cbMouse.containsMouse ? Qt.alpha(hi, 0.16) : Theme.cyberInner)
        border.width: 1
        border.color: primary ? Qt.alpha(Qt.lighter(Theme.accent, 1.25), 0.9) : (cbMouse.containsMouse ? Qt.alpha(hi, 0.6) : Theme.cyberLine)
        Caption {
            id: cbLabel
            anchors.centerIn: parent
            text: cb.text
            font.pixelSize: Theme.fontSize - 4
            font.letterSpacing: 1
            color: cb.primary ? Theme.bg : (cbMouse.containsMouse ? cb.hi : Theme.fg)
        }
        MouseArea {
            id: cbMouse
            anchors.fill: parent
            hoverEnabled: true
            cursorShape: Qt.PointingHandCursor
            onClicked: cb.clicked()
        }
    }
    component GlyphButton: Rectangle {
        id: gb
        property string icon
        property color iconColor: Theme.fgDim
        property color hoverColor: Theme.accent
        signal clicked()
        implicitWidth: 22
        implicitHeight: 20
        radius: Theme.radius
        color: gbMouse.containsMouse ? Qt.rgba(1, 1, 1, 0.08) : "transparent"
        Icon { anchors.centerIn: parent; text: gb.icon; color: gbMouse.containsMouse ? gb.hoverColor : gb.iconColor; font.pixelSize: Theme.fontSize }
        MouseArea {
            id: gbMouse
            anchors.fill: parent
            hoverEnabled: true
            cursorShape: Qt.PointingHandCursor
            onClicked: gb.clicked()
        }
    }
    component Tag: Rectangle {
        id: tag
        property string text
        property color tagColor: Theme.fgDim
        implicitWidth: tagLabel.implicitWidth + 12
        implicitHeight: 18
        radius: Theme.radius
        color: Qt.alpha(tagColor, 0.10)
        border.width: 1
        border.color: Qt.alpha(tagColor, 0.55)
        Caption {
            id: tagLabel
            anchors.centerIn: parent
            text: tag.text
            color: tag.tagColor
            font.pixelSize: Theme.fontSize - 4
            font.letterSpacing: 1
        }
    }
    // KEY over value: one cell of the power card's telemetry strip
    component Metric: ColumnLayout {
        id: mt
        property string k
        property string v
        property color vColor: Theme.fg
        Layout.fillWidth: true
        spacing: 0
        Caption { Layout.alignment: Qt.AlignHCenter; text: mt.k; font.pixelSize: Theme.fontSize - 6; opacity: 0.7 }
        Label { Layout.alignment: Qt.AlignHCenter; text: mt.v; color: mt.vColor; font.pixelSize: Theme.fontSize - 1; font.bold: true }
    }
    // segmented bar; with `interactive` it is a slider (drag + wheel)
    component SegBar: Item {
        id: sb
        property real value: 0
        property int segments: 16              // unused: tick count follows the width
        property real tickW: 2
        property real gap: 2
        readonly property int count: Math.max(1, Math.floor((width + gap) / (tickW + gap)))
        property color fillColor: Theme.accent
        property bool headHighlight: true      // brightest segment at the tip
        property bool interactive: false
        property real dragValue: 0
        readonly property real shown: sbMouse.pressed ? dragValue : Math.max(0, Math.min(1, value))
        readonly property int lit: Math.round(shown * count)
        signal moved(real v)
        Layout.fillWidth: true
        implicitHeight: 12
        // many thin vertical lines: green = lit, grey = off
        Repeater {
            model: sb.count
            delegate: Rectangle {
                required property int index
                x: index * (sb.tickW + sb.gap)
                width: sb.tickW
                height: sb.height
                color: index >= sb.lit ? Theme.cyberSegOff
                     : (sb.headHighlight && index === sb.lit - 1) ? Qt.lighter(sb.fillColor, 1.35)
                     : sb.fillColor
            }
        }
        MouseArea {
            id: sbMouse
            anchors.fill: parent
            enabled: sb.interactive
            cursorShape: Qt.PointingHandCursor
            preventStealing: true
            function setFrom(mx) {
                sb.dragValue = Math.max(0, Math.min(1, mx / width));
                sb.moved(sb.dragValue);
            }
            onPressed: m => setFrom(m.x)
            onPositionChanged: m => setFrom(m.x)
            onWheel: w => sb.moved(Math.max(0, Math.min(1, sb.value + (w.angleDelta.y > 0 ? 0.05 : -0.05))))
        }
    }
    // Nous Research seal (nousresearch.com nous-stamp) as a 3D coin: dark body, white rim made
    // of stacked discs, white seal on both faces, perspective + a sheen that tracks the angle.
    // Idles in a slow spin; drag in any direction to tumble it about any axis, it coasts back to idle.
    component NousToken: Item {
        id: nt
        Layout.fillWidth: true
        Layout.fillHeight: true
        Layout.minimumHeight: 80
        // fixed white ring around the coin (as on nousresearch.com); the coin sits inside it
        readonly property real ring: Math.min(nt.width, nt.height) - 6   // fills the free space
        readonly property real coin: nt.ring * 0.8
        readonly property real thick: Math.max(8, nt.coin * 0.12)
        readonly property int rimLayers: 22
        readonly property real idleSpeed: 0.6      // deg per tick
        // orientation as a row-major 3x3 rotation matrix; trackball-style: drag in any
        // direction to turn it about the axis perpendicular to the drag
        property var rot: [1,0,0, 0,1,0, 0,0,1]
        property real velX: 0                      // deg per tick about the screen X axis
        property real velY: idleSpeed              // deg per tick about the screen Y axis
        property bool dragging: false
        property point last: Qt.point(0, 0)

        // face normal in screen space = third column of rot
        readonly property real nX: rot[2]
        readonly property real nY: rot[5]
        readonly property real nZ: rot[8]
        readonly property real edgeOn: Math.sqrt(Math.max(0, 1 - nZ * nZ))
        readonly property bool frontVisible: nZ >= 0

        // re-orthonormalise rows so float drift never skews the coin
        function ortho(m) {
            const n = v => { const l = Math.hypot(v[0], v[1], v[2]) || 1; return [v[0]/l, v[1]/l, v[2]/l]; };
            const x = n([m[0], m[1], m[2]]);
            let y = [m[3], m[4], m[5]];
            const d = x[0]*y[0] + x[1]*y[1] + x[2]*y[2];
            y = n([y[0] - d*x[0], y[1] - d*x[1], y[2] - d*x[2]]);
            const z = [x[1]*y[2] - x[2]*y[1], x[2]*y[0] - x[0]*y[2], x[0]*y[1] - x[1]*y[0]];
            return [...x, ...y, ...z];
        }
        // turn by ax degrees about screen X and ay about screen Y (applied in screen space)
        function turn(ax, ay) {
            const a = ax * Math.PI / 180, b = ay * Math.PI / 180;
            const rx = [1,0,0, 0,Math.cos(a),-Math.sin(a), 0,Math.sin(a),Math.cos(a)];
            const ry = [Math.cos(b),0,Math.sin(b), 0,1,0, -Math.sin(b),0,Math.cos(b)];
            nt.rot = ortho(root.mul3(root.mul3(rx, ry), nt.rot));
            const ga = a * root.globeSpeed, gb2 = b * root.globeSpeed;
            const gx = [1,0,0, 0,Math.cos(ga),-Math.sin(ga), 0,Math.sin(ga),Math.cos(ga)];
            const gy = [Math.cos(gb2),0,Math.sin(gb2), 0,1,0, -Math.sin(gb2),0,Math.cos(gb2)];
            root.globeRot = ortho(root.mul3(root.mul3(gx, gy), root.globeRot));
        }

        // screen matrix for a disc at depth d (+ = toward viewer before rotating), optionally mirrored
        function mat(d, mirror) { return root.proj(nt.coin, nt.rot, [0, 0, d], mirror ? root.mirrorX3 : root.ident3, 900) }
        onRotChanged: root.coinRot = nt.rot
        function publishCenter() {
            const p = nt.mapToItem(root, nt.width / 2, nt.height / 2);
            if (Math.abs(p.x - root.coinCenter.x) > 0.5 || Math.abs(p.y - root.coinCenter.y) > 0.5) root.coinCenter = p;
        }
        onWidthChanged: publishCenter()
        onHeightChanged: publishCenter()
        onVisibleChanged: publishCenter()

        Connections {
            target: root
            function onGlobeScrolled(steps) { nt.velY += steps * 3; }
            function onCoinKey(key) {
                if (key === Qt.Key_Left) nt.velY -= 4;
                else if (key === Qt.Key_Right) nt.velY += 4;
                else if (key === Qt.Key_Up) nt.velX += 4;
                else if (key === Qt.Key_Down) nt.velX -= 4;
                else if (key === Qt.Key_Home) { nt.rot = root.ident3; root.globeRot = root.ident3; nt.velX = 0; nt.velY = 0; }
            }
        }

        Timer {
            interval: 16
            repeat: true
            running: nt.visible && root.active
            onTriggered: {
                nt.publishCenter();   // cheap; catches layout moves (page switches, resizes)
                if (nt.dragging) return;
                nt.velX += (0 - nt.velX) * 0.025;             // friction back to idle
                nt.velY += (nt.idleSpeed - nt.velY) * 0.025;
                nt.turn(nt.velX, nt.velY);
            }
        }

        Rectangle {
            anchors.centerIn: parent
            width: nt.ring; height: nt.ring
            radius: width / 2
            antialiasing: true
            color: "transparent"
            border.width: 1.5
            border.color: Qt.rgba(1, 1, 1, 0.9)
        }

        Item {
            id: stage
            anchors.centerIn: parent
            width: nt.coin; height: nt.coin

            // rim: stacked discs from back to front face, brightest mid-edge so it reads rounded
            Repeater {
                model: nt.rimLayers
                delegate: Rectangle {
                    required property int index
                    readonly property real depth: -nt.thick / 2 + nt.thick * (index + 0.5) / nt.rimLayers
                    width: nt.coin; height: nt.coin
                    radius: width / 2
                    antialiasing: true
                    z: depth * nt.nZ
                    readonly property real bulge: 1 - Math.abs(index / (nt.rimLayers - 1) * 2 - 1)
                    color: Qt.darker("#f4f3ff", 1.28 - 0.2 * bulge - 0.12 * nt.edgeOn)
                    transform: Matrix4x4 { matrix: nt.mat(depth, false) }
                }
            }

            // front face
            Item {
                width: nt.coin; height: nt.coin
                visible: nt.frontVisible
                z: 1000
                transform: Matrix4x4 { matrix: nt.mat(nt.thick / 2, false) }
                Rectangle { anchors.fill: parent; radius: width / 2; antialiasing: true; color: "#0f0f24" }
                Image {
                    anchors.fill: parent
                    sourceSize: Qt.size(Math.ceil(nt.coin * 1.5), Math.ceil(nt.coin * 1.5))
                    source: Quickshell.shellPath("assets/nous-stamp.svg")
                    fillMode: Image.PreserveAspectFit
                    smooth: true; mipmap: true
                }
                Rectangle {   // sheen sliding across as it turns
                    anchors.fill: parent
                    radius: width / 2
                    antialiasing: true
                    readonly property real p: 0.5 - 0.6 * nt.nX
                    gradient: Gradient {
                        orientation: Gradient.Horizontal
                        GradientStop { position: Math.max(0, parent.p - 0.28); color: Qt.rgba(1, 1, 1, 0) }
                        GradientStop { position: Math.min(1, Math.max(0, parent.p)); color: Qt.rgba(0.8, 0.82, 1, 0.12) }
                        GradientStop { position: Math.min(1, parent.p + 0.28); color: Qt.rgba(1, 1, 1, 0) }
                    }
                }
            }
            // back face (pre-mirrored so the seal reads correctly from behind)
            Item {
                width: nt.coin; height: nt.coin
                visible: !nt.frontVisible
                z: 1000
                transform: Matrix4x4 { matrix: nt.mat(-nt.thick / 2, true) }
                Rectangle { anchors.fill: parent; radius: width / 2; antialiasing: true; color: "#0f0f24" }
                Image {
                    anchors.fill: parent
                    sourceSize: Qt.size(Math.ceil(nt.coin * 1.5), Math.ceil(nt.coin * 1.5))
                    source: Quickshell.shellPath("assets/nous-stamp.svg")
                    fillMode: Image.PreserveAspectFit
                    smooth: true; mipmap: true
                }
                Rectangle {
                    anchors.fill: parent
                    radius: width / 2
                    antialiasing: true
                    readonly property real p: 0.5 + 0.6 * nt.nX
                    gradient: Gradient {
                        orientation: Gradient.Horizontal
                        GradientStop { position: Math.max(0, parent.p - 0.28); color: Qt.rgba(1, 1, 1, 0) }
                        GradientStop { position: Math.min(1, Math.max(0, parent.p)); color: Qt.rgba(0.8, 0.82, 1, 0.12) }
                        GradientStop { position: Math.min(1, parent.p + 0.28); color: Qt.rgba(1, 1, 1, 0) }
                    }
                }
            }
        }

        // green sphere: great circles fixed to the coin, so they tumble with it (drawn over the face)
        Item {
            id: orbits
            anchors.centerIn: parent
            width: nt.coin * 1.14; height: width
            z: 2000
            Repeater {
                model: [ root.rotX(90), root.rotY(90), root.mul3(root.rotZ(45), root.rotX(90)), root.mul3(root.rotZ(-45), root.rotX(90)) ]
                delegate: Rectangle {
                    required property var modelData
                    width: orbits.width; height: orbits.height
                    radius: width / 2
                    antialiasing: true
                    color: "transparent"
                    border.width: 1.2
                    border.color: Qt.alpha(Theme.accent, 0.5)
                    transform: Matrix4x4 { matrix: root.proj(orbits.width, nt.rot, [0, 0, 0], modelData, 900) }
                }
            }
        }

        MouseArea {
            anchors.centerIn: parent
            width: nt.coin; height: nt.coin
            z: 3000
            cursorShape: pressed ? Qt.ClosedHandCursor : Qt.OpenHandCursor
            onPressed: m => { nt.dragging = true; nt.last = Qt.point(m.x, m.y); nt.velX = 0; nt.velY = 0; }
            onPositionChanged: m => {
                const dx = (m.x - nt.last.x) * 0.9, dy = (m.y - nt.last.y) * 0.9;
                nt.last = Qt.point(m.x, m.y);
                nt.turn(-dy, dx);                          // drag down tips the top toward you
                nt.velX = nt.velX * 0.5 - dy * 0.5;
                nt.velY = nt.velY * 0.5 + dx * 0.5;
            }
            onReleased: nt.dragging = false
            onCanceled: nt.dragging = false
        }
    }
    // faint green-gray wireframe globe behind the whole panel (as on nousresearch.com);
    // centred on the coin and locked to its orientation; scroll anywhere on the panel spins both
    component GlobeBackdrop: ClippingRectangle {   // clipped to the panel's rounded shape
        id: gb
        color: "transparent"
        radius: Theme.radius
        readonly property real f: r * 3
        // follows the coin's turns at root.globeSpeed (slower than the coin)
        readonly property var orient: root.globeRot
        // centred on the coin (falls back to the panel centre)
        readonly property point c: {
            const p = root.coinCenter;
            if (p.x < 0) return Qt.point(gb.width / 2, gb.height / 2);
            return gb.mapFromItem(root, p.x, p.y);
        }
        // radius reaches the farthest panel corner from the coin, so the globe covers the whole panel
        readonly property real r: Math.max(1, Math.hypot(Math.max(gb.c.x, gb.width - gb.c.x),
                                                         Math.max(gb.c.y, gb.height - gb.c.y)) * 1.04)
        readonly property color line: Qt.rgba(0.62, 0.74, 0.50, 0.17)

        WheelHandler {
            onWheel: e => {
                const steps = e.angleDelta.y !== 0 ? e.angleDelta.y / 120 : e.pixelDelta.y / 40;
                root.globeScrolled(steps);
            }
        }

        Repeater {   // meridians
            model: 6
            delegate: Rectangle {
                required property int index
                x: gb.c.x - gb.r; y: gb.c.y - gb.r
                width: 2 * gb.r; height: width
                radius: gb.r
                antialiasing: true
                color: "transparent"
                border.width: 1
                border.color: gb.line
                transform: Matrix4x4 { matrix: root.proj(2 * gb.r, root.mul3(gb.orient, root.rotY(index * 30)), [0, 0, 0], root.ident3, gb.f) }
            }
        }
        Repeater {   // parallels
            model: [-60, -30, 0, 30, 60]
            delegate: Rectangle {
                required property var modelData
                readonly property real rr: gb.r * Math.cos(modelData * Math.PI / 180)
                x: gb.c.x - rr; y: gb.c.y - rr
                width: 2 * rr; height: width
                radius: rr
                antialiasing: true
                color: "transparent"
                border.width: 1
                border.color: gb.line
                transform: Matrix4x4 { matrix: root.proj(2 * rr, gb.orient, [0, -gb.r * Math.sin(modelData * Math.PI / 180), 0], root.rotX(90), gb.f) }
            }
        }
        // crosshair through the centre
        Rectangle { x: gb.c.x; width: 1; height: parent.height; color: gb.line }
        Rectangle { y: gb.c.y; height: 1; width: parent.width; color: gb.line }
    }
    // audio spectrum: cava (assets/cava-raw.conf) as vertical bars rising from the bottom
    component WaveDeck: Item {
        id: md
        Layout.fillWidth: true
        Layout.fillHeight: true
        Layout.minimumHeight: 60

        readonly property int barCount: 36
        property var levels: []

        // one ';'-separated frame of 0..100 per line; silent output just idles low
        Process {
            running: md.visible && root.active
            command: ["cava", "-p", Quickshell.shellPath("assets/cava-raw.conf")]
            stdout: SplitParser {
                onRead: line => md.levels = line.split(";").slice(0, md.barCount).map(Number)
            }
            onRunningChanged: if (!running) md.levels = []
        }

        Row {
            id: bars
            anchors.fill: parent
            spacing: 2
            Repeater {
                model: md.barCount
                delegate: Rectangle {
                    required property int index
                    readonly property real lv: (md.levels[index] ?? 0) / 100
                    anchors.bottom: parent.bottom
                    width: (bars.width - bars.spacing * (md.barCount - 1)) / md.barCount
                    height: Math.max(2, bars.height * 0.95 * lv)
                    radius: 1
                    Behavior on height { NumberAnimation { duration: 70 } }
                    gradient: Gradient {
                        GradientStop { position: 0; color: Qt.alpha(Theme.accent, 0.5) }
                        GradientStop { position: 1; color: Qt.alpha(Theme.accent, 0.05) }
                    }
                }
            }
        }
    }
    // [M] mute toggle
    component MuteButton: Rectangle {
        id: mb
        property bool muted: false
        signal clicked()
        implicitWidth: 24
        implicitHeight: 18
        radius: Theme.radius
        color: muted ? Qt.alpha(Theme.neonMagenta, 0.22) : (mbMouse.containsMouse ? Theme.cyberInnerHi : Theme.cyberInner)
        border.width: 1
        border.color: muted ? Qt.alpha(Theme.neonMagenta, 0.7) : (mbMouse.containsMouse ? Theme.cyberEdge : Theme.cyberLine)
        Label {
            anchors.centerIn: parent
            text: "M"
            font.bold: true
            font.pixelSize: Theme.fontSize - 3
            color: mb.muted ? Theme.neonMagenta : Theme.fgDim
        }
        MouseArea {
            id: mbMouse
            anchors.fill: parent
            hoverEnabled: true
            cursorShape: Qt.PointingHandCursor
            onClicked: mb.clicked()
        }
    }
    // [10] OUT ▕▰▰▰▱▱▏ 59 [M]
    component SliderRow: RowLayout {
        id: sr
        property string label
        property real value: 0
        property bool muted: false
        property bool canMute: true
        property color fillColor: Theme.accent
        signal moved(real v)
        signal muteClicked()
        Layout.fillWidth: true
        spacing: 8
        Caption { text: sr.label; Layout.preferredWidth: 30; color: sr.muted ? Theme.neonMagenta : Theme.fgDim }
        SegBar {
            id: srBar
            implicitHeight: 13
            interactive: true
            segments: 18
            value: sr.value
            fillColor: sr.muted ? Qt.alpha(Theme.fgDim, 0.45) : sr.fillColor
            headHighlight: !sr.muted
            onMoved: v => sr.moved(v)
        }
        Label {
            Layout.preferredWidth: 26
            horizontalAlignment: Text.AlignRight
            text: Math.round(srBar.shown * 100)
            color: sr.muted ? Theme.fgDim : Theme.fg
            font.bold: true
            font.pixelSize: Theme.fontSize - 1
        }
        MuteButton { opacity: sr.canMute ? 1 : 0; enabled: sr.canMute; muted: sr.muted; onClicked: sr.muteClicked() }
    }
    // 4 rising bars
    component SignalBars: Item {
        id: sig
        property real strength: 0
        property color color: Theme.accent
        readonly property int level: Math.max(1, Math.min(4, Math.round(strength * 4)))
        implicitWidth: 15
        implicitHeight: 12
        Repeater {
            model: 4
            delegate: Rectangle {
                required property int index
                x: index * 4
                width: 3
                height: 3 + index * 3
                y: sig.height - height
                radius: Theme.radius
                color: index < sig.level ? sig.color : Theme.cyberSegOff
            }
        }
    }
    // [11] compact dropdown: SINK ▸ device ▾
    component Dropdown: Item {
        id: dd
        property string label
        property var options: []
        property int currentIndex: -1
        property bool expanded: false
        signal toggle()
        signal picked(int index)
        Layout.fillWidth: true
        implicitHeight: 22
        z: expanded ? 50 : 0
        Rectangle {
            anchors.fill: parent
            radius: Theme.radius
            color: ddMouse.containsMouse ? Theme.cyberInnerHi : Theme.cyberInner
            border.width: 1
            border.color: dd.expanded ? Qt.alpha(Theme.accent, 0.65) : (ddMouse.containsMouse ? Theme.cyberEdge : Theme.cyberLine)
            RowLayout {
                anchors { fill: parent; leftMargin: 8; rightMargin: 8 }
                spacing: 6
                Caption { text: dd.label; color: Theme.accent; Layout.preferredWidth: 30 }
                Label { text: "▸"; color: Theme.fgDim; font.pixelSize: Theme.fontSize - 2 }
                Label {
                    Layout.fillWidth: true
                    text: dd.options[dd.currentIndex] ?? "NONE"
                    font.pixelSize: Theme.fontSize - 1
                }
                Label { text: dd.expanded ? "▴" : "▾"; color: Theme.accent; font.pixelSize: Theme.fontSize - 1 }
            }
            MouseArea {
                id: ddMouse
                anchors.fill: parent
                hoverEnabled: true
                cursorShape: Qt.PointingHandCursor
                onClicked: dd.toggle()
            }
        }
        Rectangle {   // option list, drawn over the siblings below
            visible: dd.expanded
            y: dd.height + 2
            width: dd.width
            height: ddCol.implicitHeight + 6
            radius: Theme.radius
            color: Qt.rgba(0.07, 0.063, 0.115, 0.96)
            border.width: 1
            border.color: Qt.alpha(Theme.accent, 0.50)
            MouseArea { anchors.fill: parent }   // swallow
            Column {
                id: ddCol
                x: 3; y: 3
                width: parent.width - 6
                Repeater {
                    model: dd.options
                    delegate: Rectangle {
                        id: opt
                        required property var modelData
                        required property int index
                        readonly property bool current: index === dd.currentIndex
                        width: ddCol.width
                        height: 22
                        radius: Theme.radius
                        color: optMouse.containsMouse ? Qt.alpha(Theme.accent, 0.14) : "transparent"
                        Label {
                            anchors { fill: parent; leftMargin: 8; rightMargin: 8 }
                            text: (opt.current ? "▸ " : "  ") + opt.modelData
                            color: opt.current ? Theme.accent : Theme.fg
                            font.pixelSize: Theme.fontSize - 1
                        }
                        MouseArea {
                            id: optMouse
                            anchors.fill: parent
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onClicked: dd.picked(opt.index)
                        }
                    }
                }
            }
        }
    }
    // [14-16] connectivity tile: label + power toggle, status dot + status text
    component Tile: Rectangle {
        id: tl
        property string label
        property string status
        property color dotColor: Theme.fgDim
        property bool on: false
        property bool selected: false
        property bool toggleEnabled: true
        signal clicked()
        signal toggled()
        Layout.fillWidth: true
        Layout.preferredWidth: 1
        implicitHeight: 48
        radius: Theme.radius
        color: selected ? Qt.alpha(Theme.accent, 0.13) : (tlMouse.containsMouse ? Theme.cyberInnerHi : Theme.cyberInner)
        border.width: 1
        border.color: selected ? Qt.alpha(Theme.accent, 0.65) : Theme.cyberLine
        MouseArea {
            id: tlMouse
            anchors.fill: parent
            hoverEnabled: true
            cursorShape: Qt.PointingHandCursor
            onClicked: tl.clicked()
        }
        Caption {
            anchors { left: parent.left; top: parent.top; leftMargin: 8; topMargin: 6 }
            text: tl.label
            color: tl.selected ? Theme.accent : Theme.fg
        }
        Rectangle {   // power toggle
            id: pwr
            anchors { right: parent.right; top: parent.top; margins: 4 }
            width: 20; height: 18
            radius: Theme.radius
            opacity: tl.toggleEnabled ? 1 : 0.35
            color: pwrMouse.containsMouse ? Qt.alpha(Theme.accent, 0.16) : "transparent"
            Icon {
                anchors.centerIn: parent
                text: String.fromCodePoint(0xF0425)
                color: tl.on ? Theme.accent : Theme.fgDim
                font.pixelSize: Theme.fontSize
            }
            MouseArea {
                id: pwrMouse
                anchors.fill: parent
                enabled: tl.toggleEnabled
                hoverEnabled: true
                cursorShape: Qt.PointingHandCursor
                onClicked: tl.toggled()
            }
        }
        RowLayout {
            anchors { left: parent.left; right: parent.right; bottom: parent.bottom; leftMargin: 8; rightMargin: 6; bottomMargin: 6 }
            spacing: 5
            Rectangle { implicitWidth: 6; implicitHeight: 6; radius: Theme.radius; color: tl.dotColor }
            Label {
                Layout.fillWidth: true
                text: tl.status
                color: Theme.fgDim
                font.pixelSize: Theme.fontSize - 2
            }
        }
    }
    // [17] list row: signal bars or glyph, name, tags, trailing actions
    component NodeRow: Rectangle {
        id: nr
        property string icon
        property real strength: -1           // >= 0: draw signal bars instead of the glyph
        property string title
        property var tags: []                // [{ t: "LINK", c: color }]
        property bool leadSlot: false        // reserve a fixed column left of the title for `lead`
        property var lead: null              // { t: "LOCK", c: color } shown in that column
        property bool highlighted: false
        property real tailWidth: 0           // > 0: fixed column for tags + trailing buttons, right-aligned
        default property alias trailing: nrTrail.data
        signal clicked()
        implicitHeight: 26
        radius: Theme.radius
        color: nrMouse.containsMouse ? Qt.rgba(1, 1, 1, 0.07) : (highlighted ? Qt.alpha(Theme.accent, 0.10) : "transparent")
        MouseArea {
            id: nrMouse
            anchors.fill: parent
            hoverEnabled: true
            cursorShape: Qt.PointingHandCursor
            onClicked: nr.clicked()
        }
        Rectangle {
            visible: nr.highlighted
            anchors.verticalCenter: parent.verticalCenter
            width: 2; height: parent.height - 8
            color: Theme.accent
        }
        RowLayout {
            anchors { fill: parent; leftMargin: 8; rightMargin: 3 }
            spacing: 7
            Item {
                implicitWidth: 16; implicitHeight: 14
                SignalBars {
                    anchors.centerIn: parent
                    visible: nr.strength >= 0
                    strength: nr.strength
                    color: nr.highlighted ? Theme.accent : Theme.fg
                }
                Icon {
                    anchors.centerIn: parent
                    visible: nr.strength < 0
                    text: nr.icon
                    color: nr.highlighted ? Theme.accent : Theme.fgDim
                    font.pixelSize: Theme.fontSize
                }
            }
            Item {   // fixed-width security column so LOCK/ENT line up across rows
                visible: nr.leadSlot
                implicitWidth: leadProbe.implicitWidth
                implicitHeight: leadProbe.implicitHeight
                Tag { id: leadProbe; visible: false; text: "LOCK" }
                Tag {
                    anchors { left: parent.left; verticalCenter: parent.verticalCenter }
                    visible: nr.lead !== null
                    text: nr.lead?.t ?? ""
                    tagColor: nr.lead?.c ?? Theme.fgDim
                }
            }
            Label {
                Layout.fillWidth: true
                text: nr.title
                color: nr.highlighted ? Theme.fg : Qt.alpha(Theme.fg, 0.85)
                font.bold: nr.highlighted
                font.pixelSize: Theme.fontSize - 1
            }
            RowLayout {   // tags + trailing buttons, flush right (fixed width when tailWidth is set)
                spacing: 4   // same gap as inside nrTrail, so a tag and a button line up before the trash
                Layout.fillWidth: false   // the spacer below must not make the column greedy
                Layout.preferredWidth: nr.tailWidth > 0 ? nr.tailWidth : implicitWidth
                Layout.minimumWidth: Layout.preferredWidth
                Layout.maximumWidth: Layout.preferredWidth
                Item { Layout.fillWidth: true; visible: nr.tailWidth > 0 }   // push contents right
                Repeater {
                    model: nr.tags
                    delegate: Tag {
                        required property var modelData
                        text: modelData.t
                        tagColor: modelData.c
                    }
                }
                RowLayout { id: nrTrail; spacing: 4 }
            }
        }
    }
    // [12] one mixer row: icon, app (+ media title), segmented slider, value, mute
    component AppRow: Rectangle {
        id: ar
        required property var node
        property bool recording: false
        readonly property var props: node?.properties ?? ({})
        readonly property string iconSrc: {
            for (const k of [props["application.icon-name"], props["application.process.binary"], props["application.name"]?.toLowerCase()]) {
                if (!k) continue;
                const path = Quickshell.iconPath(k, true);
                if (path) return path;
            }
            return "";
        }
        readonly property string name: props["application.name"] || node?.description || node?.nickname || node?.name || "Unknown"
        readonly property string media: props["media.name"] ?? ""
        readonly property bool muted: node?.audio?.muted ?? false
        implicitHeight: 26
        radius: Theme.radius
        color: arHover.hovered ? Qt.rgba(1, 1, 1, 0.06) : "transparent"
        HoverHandler { id: arHover }
        RowLayout {
            anchors { fill: parent; leftMargin: 4; rightMargin: 0 }
            spacing: 7
            Item {
                implicitWidth: 16; implicitHeight: 16
                IconImage {
                    anchors.fill: parent
                    visible: ar.iconSrc !== ""
                    source: ar.iconSrc
                }
                Icon {
                    anchors.centerIn: parent
                    visible: ar.iconSrc === ""
                    text: ar.recording ? String.fromCodePoint(0xF036C) : String.fromCodePoint(0xF0387)
                    color: Theme.fgDim
                    font.pixelSize: Theme.fontSize
                }
            }
            Label {
                Layout.preferredWidth: 96
                text: ar.name + (ar.media ? `  ${ar.media}` : "")
                color: ar.muted ? Theme.fgDim : Theme.fg
                font.pixelSize: Theme.fontSize - 2
            }
            Tag { visible: ar.recording; text: "REC"; tagColor: Theme.neonCyan }
            SegBar {
                id: arBar
                implicitHeight: 10
                interactive: true
                segments: 12
                value: ar.node?.audio?.volume ?? 0
                fillColor: ar.muted ? Qt.alpha(Theme.fgDim, 0.45) : (ar.recording ? Theme.neonCyan : Theme.accent)
                headHighlight: !ar.muted
                onMoved: v => { if (ar.node?.audio) ar.node.audio.volume = v }
            }
            Label {
                Layout.preferredWidth: 26
                horizontalAlignment: Text.AlignRight
                text: Math.round(arBar.shown * 100)
                color: Theme.fgDim
                font.pixelSize: Theme.fontSize - 2
            }
            MuteButton {
                muted: ar.muted
                onClicked: if (ar.node?.audio) ar.node.audio.muted = !ar.node.audio.muted
            }
        }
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

        GlobeBackdrop { anchors { fill: parent; margins: 1 } }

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
                        WaveDeck { Layout.topMargin: 6 }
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

                        NousToken {}   // one coin for all pages, below the fixed-height page area
                    }
                }

            }
        }

    }
}
