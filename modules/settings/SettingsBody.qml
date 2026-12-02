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
import qs.common
import qs.modules.settings.parts

// Control-center body ("cyberpunk" console). Hosted by SettingsPanel.qml in a layer-shell
// overlay; also loadable on its own in a FloatingWindow for testing.
//
//   frame (glass slab + dot grid + globe backdrop), workspace chips top right, coin on the right.
//   Left: three ghost words with their controls laid over them (design canvas
//   "Control panel", pages 3 / 4 / 5, drawn at 2x; coordinates here are halved):
//     CONNECTION  wifi / bt radios (glyph toggles, label picks the list) + networks / devices
//     AUDIO       SPK / MIC 32-segment level bars, mute, OUT / IN device pickers
//     BATTERY     ECO / BAL / OVR power profiles + LEFT / RATE / HLTH
Item {
    id: root

    // ---------------- host API ----------------
    property bool active: false          // shown: drives scanning, timers and the open glitch
    property bool allowDiscovery: true   // BT discovery while active (the test instance turns it off)
    property string page: "wifi"         // list [17]: wifi | bt
    onPageChanged: if (page !== "wifi" && page !== "bt") page = "wifi"   // audio devices live in the SINK/SRC dropdowns
    // open section (its controls show over its word): "" (page 2: words only) | connection | audio | battery
    property string section: ""
    function toggleSection(k) { section = section === k ? "" : k; openDropdown = ""; }
    signal closeRequested()
    function focusKeys() { keys.forceActiveFocus() }
    function playGlitch() { glitchAnim.restart() }

    implicitWidth: 600
    implicitHeight: 380

    // ---------------- glyphs (Symbols Nerd Font, Material Design range) ----------------
    QtObject {
        id: glyph
        readonly property string trash:       String.fromCodePoint(0xF01B4)
        readonly property string eye:         String.fromCodePoint(0xF0208)
        readonly property string eyeOff:      String.fromCodePoint(0xF0209)
        readonly property string power:       String.fromCodePoint(0xF0425)
        readonly property string bt:          String.fromCodePoint(0xF00AF)
        readonly property string btOff:       String.fromCodePoint(0xF00B2)
        readonly property string wifi:        String.fromCodePoint(0xF05A9)
        readonly property string wifiOff:     String.fromCodePoint(0xF05AA)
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
    // LINK.GRID pages: 3 rows reserved; they hug content within that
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
        .filter(w => w.id > 0)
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

    function activated() {
        refreshBatInfo();
        refreshSinkPort();
        Hyprland.refreshWorkspaces();
        Hyprland.refreshToplevels();
        playGlitch();
    }
    onActiveChanged: {
        syncScanning();
        if (active) {
            activated();
        } else {
            pwNet = null; wifiMsg = ""; btMsg = ""; openDropdown = ""; section = "";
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

    function nodeName(n) { return n ? (n.description || n.nickname || n.name) : "None" }

    // SPK / HDP: is the default output headphones? Node properties first (Bluetooth sets
    // the form factor, names like "… Headphones"), then devices known to be headphone DACs,
    // then the sound card's active port (the built-in jack switches to analog-output-headphones).
    readonly property var headphoneNames: [/CX31993/i]   // USB-C headphone dongle(s)
    readonly property bool sinkPropsHeadphones: {
        const p = sink?.properties ?? {};
        if (/^(headphone|headset|hands-free|handsfree)$/i.test(p["device.form-factor"] ?? "")) return true;
        if (/headphone|headset/i.test(p["device.icon-name"] ?? "")) return true;
        const name = `${nodeName(sink)} ${p["device.description"] ?? ""} ${p["alsa.card_name"] ?? ""}`;
        return /headphone|headset|earbud|earphone|buds|airpods/i.test(name)
            || headphoneNames.some(re => re.test(name));
    }
    property bool sinkPortHeadphones: false
    readonly property bool sinkIsHeadphones: sinkPropsHeadphones || sinkPortHeadphones
    function refreshSinkPort() {
        const id = sink?.properties?.["device.id"];
        if (!id) { sinkPortHeadphones = false; return; }
        sinkPortRead.command = ["sh", "-c", 'pw-cli enum-params "$1" Route 2>/dev/null | grep -o \'String "[a-z0-9-]*output[a-z0-9-]*"\'', "sh", String(id)];
        sinkPortRead.running = true;
    }
    Process {
        id: sinkPortRead
        stdout: StdioCollector { onStreamFinished: root.sinkPortHeadphones = /headphone|headset/i.test(text) }
    }
    Timer {   // headphones plugged into the jack while the panel is open
        interval: 3000; repeat: true
        running: root.active && root.section === "audio"
        onTriggered: root.refreshSinkPort()
    }

    Component.onCompleted: {
        refreshBatInfo();
        if (active) { syncScanning(); activated(); }   // hosts that start out shown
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
    onSinkChanged: { refreshSinkPort(); if (sink) logEvent(`audio.out ▸ ${nodeName(sink)}`); }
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

    // ---------------- section building blocks (design canvas p3–p5, at 1x) ----------------
    // small text button: LINK (primary, outlined accent) / DROP (plain)
    component Pill: Rectangle {
        id: pill
        property string text
        property bool primary: false
        signal clicked()
        y: parent ? (parent.height - height) / 2 : 0
        implicitWidth: pillLabel.implicitWidth + 12
        implicitHeight: 17
        radius: 3.5
        color: pill.primary ? Qt.alpha(Theme.accent, pillMouse.containsMouse ? 0.18 : 0.10)
                            : (pillMouse.containsMouse ? "#383a44" : "#2c2e36")
        border.width: pill.primary ? 1 : 0
        border.color: Qt.darker(Theme.accent, 1.3)
        Text {
            id: pillLabel
            anchors.centerIn: parent
            text: pill.text
            color: pill.primary ? Theme.accent : "#c9cad3"
            font.family: Theme.font
            font.pixelSize: 8
            font.letterSpacing: 1
        }
        MouseArea {
            id: pillMouse
            anchors.fill: parent
            hoverEnabled: true
            cursorShape: Qt.PointingHandCursor
            onClicked: pill.clicked()
        }
    }
    component RowTag: Text {
        y: parent ? (parent.height - height) / 2 : 0
        font.family: Theme.font
        font.pixelSize: 8
        font.letterSpacing: 1
    }
    component TrashButton: Text {
        id: tb
        signal clicked()
        y: parent ? (parent.height - height) / 2 : 0
        text: String.fromCodePoint(0xF01B4)
        color: tbMouse.containsMouse ? Theme.neonMagenta : "#a3a5b2"
        font.family: Theme.iconFont
        font.pixelSize: 10
        MouseArea {
            id: tbMouse
            anchors { fill: parent; margins: -3 }
            hoverEnabled: true
            cursorShape: Qt.PointingHandCursor
            onClicked: tb.clicked()
        }
    }

    // one network / device: signal bars (or a device glyph), lock, name, actions
    component NetRow: Item {
        id: nr
        property bool active: false
        property real strength: -1          // < 0: show `glyph` instead of bars
        property string glyph: ""
        property bool locked: false
        property string title
        default property alias actions: actRow.data
        signal clicked()
        width: parent ? parent.width : 0
        height: 25
        Rectangle {
            anchors.fill: parent
            radius: 3
            color: nr.active ? Qt.alpha(Theme.accent, 0.09)
                 : rowMouse.containsMouse ? Qt.rgba(1, 1, 1, 0.04) : "transparent"
        }
        Rectangle {   // active marker
            visible: nr.active
            y: 4
            width: 1.5
            height: parent.height - 8
            radius: 1
            color: Theme.accent
        }
        MouseArea {
            id: rowMouse
            anchors.fill: parent
            hoverEnabled: true
            cursorShape: Qt.PointingHandCursor
            onClicked: nr.clicked()
        }
        Row {
            x: 7
            height: parent.height
            spacing: 4
            Item {
                width: 11
                height: parent.height
                Repeater {
                    model: nr.strength >= 0 ? 4 : 0
                    delegate: Rectangle {
                        required property int index
                        readonly property int level: Math.max(1, Math.min(4, Math.round(nr.strength * 4)))
                        x: index * 3
                        width: 2
                        height: 3 + index * 2
                        y: (parent.height + 9) / 2 - height
                        radius: 0.5
                        color: index < level ? (nr.active ? Theme.accent : "#e6e6ea") : "#3a3c45"
                    }
                }
                Text {
                    visible: nr.strength < 0
                    anchors.centerIn: parent
                    text: nr.glyph
                    color: nr.active ? Theme.accent : "#e6e6ea"
                    font.family: Theme.iconFont
                    font.pixelSize: 11
                }
            }
            Text {
                width: 11
                height: parent.height
                text: nr.locked ? String.fromCodePoint(0xF033E) : ""
                color: "#b9bac4"
                font.family: Theme.iconFont
                font.pixelSize: 10
                horizontalAlignment: Text.AlignHCenter
                verticalAlignment: Text.AlignVCenter
            }
            Text {
                height: parent.height
                width: Math.min(implicitWidth, nr.width - 7 - 2 * (11 + 4) - 4 - actRow.width - 4)
                text: nr.title
                color: nr.active ? "#ffffff" : "#d4d5dc"
                font.family: Theme.font
                font.pixelSize: 10
                font.bold: nr.active
                elide: Text.ElideRight
                verticalAlignment: Text.AlignVCenter
            }
            Row {
                id: actRow
                height: parent.height
                leftPadding: 5
                spacing: 4
            }
        }
    }

    // SPK / MIC: label, 32 segments (click / drag / wheel), value, mute
    component ChannelRow: Row {
        id: ch
        property string label
        property real level: 0
        property bool muted: false
        signal moved(real v)
        signal muteClicked()
        height: 18
        Text {
            width: 50
            height: 18
            text: ch.label
            color: "#c9cad3"
            font.family: Theme.font
            font.pixelSize: 15
            font.letterSpacing: 1
            verticalAlignment: Text.AlignVCenter
        }
        Item {
            id: segBar
            // whole-pixel pitch (3 px segment + 2 px gap) so every gap is the same
            readonly property int pitch: 5
            width: n * pitch - 2
            height: 18
            readonly property int n: 32
            readonly property int filled: Math.round(Math.max(0, Math.min(1, ch.level)) * n)
            Repeater {
                model: segBar.n
                delegate: Rectangle {
                    required property int index
                    x: index * segBar.pitch
                    y: 2
                    width: 3
                    radius: 0.5
                    height: 14
                    color: index >= segBar.filled ? "#2a2c33"
                         : ch.muted ? "#5a5d52"
                         : index === segBar.filled - 1 ? "#f3f7e4" : Theme.accent
                }
            }
            MouseArea {
                anchors.fill: parent
                cursorShape: Qt.PointingHandCursor
                function set(mx) { ch.moved(Math.max(0, Math.min(1, mx / width))) }
                onPressed: m => set(m.x)
                onPositionChanged: m => { if (pressed) set(m.x) }
                onWheel: w => ch.moved(Math.max(0, Math.min(1, ch.level + (w.angleDelta.y > 0 ? 0.02 : -0.02))))
            }
        }
        Text {
            width: 44   // 35 + what the bar gave up (167 -> 158), keeps the row 283 wide
            height: 18
            text: Math.round(ch.level * 100)
            color: ch.muted ? "#6b6d78" : "#f0f0f3"
            font.family: Theme.font
            font.pixelSize: 15
            font.bold: true
            font.features: { "tnum": 1 }
            horizontalAlignment: Text.AlignRight
            verticalAlignment: Text.AlignVCenter
        }
        Item { width: 8; height: 1 }
        Rectangle {
            width: 23
            height: 18
            radius: 3
            color: ch.muted ? Theme.accent : (muteMouse.containsMouse ? "#23242c" : "#1a1b22")
            border.width: 1
            border.color: ch.muted ? Theme.accent : "#2f313b"
            Text {
                anchors.centerIn: parent
                text: "M"
                color: ch.muted ? "#121319" : "#c9cad3"
                font.family: Theme.font
                font.pixelSize: 8
                font.bold: true
            }
            MouseArea {
                id: muteMouse
                anchors.fill: parent
                hoverEnabled: true
                cursorShape: Qt.PointingHandCursor
                onClicked: ch.muteClicked()
            }
        }
    }

    // device picker: OUT ▶ Built-in… ▼ with a list that drops over the siblings below
    component DevPicker: Item {
        id: dp
        property string label
        property var options: []
        property int currentIndex: -1
        property bool expanded: false
        signal toggle()
        signal picked(int index)
        implicitHeight: 22
        z: expanded ? 50 : 0
        opacity: enabled ? 1 : 0.4
        Rectangle {
            anchors.fill: parent
            radius: 4
            color: dpMouse.containsMouse ? "#20212a" : "#1a1b22"
            border.width: 1
            border.color: dp.expanded ? Qt.alpha(Theme.accent, 0.65) : "#2c2e37"
            RowLayout {
                anchors { fill: parent; leftMargin: 7; rightMargin: 7 }
                spacing: 7
                Text {
                    text: dp.label
                    color: Theme.accent
                    font.family: Theme.font
                    font.pixelSize: 9
                    font.bold: true
                    font.letterSpacing: 1
                }
                Text { text: "▶"; color: "#c9cad3"; font.pixelSize: 5 }
                Text {
                    Layout.fillWidth: true
                    text: dp.options[dp.currentIndex] ?? "NONE"
                    color: "#e6e6ea"
                    font.family: Theme.font
                    font.pixelSize: 9
                    elide: Text.ElideRight
                }
                Text { text: dp.expanded ? "▲" : "▼"; color: Theme.accent; font.pixelSize: 6 }
            }
            MouseArea {
                id: dpMouse
                anchors.fill: parent
                hoverEnabled: true
                cursorShape: Qt.PointingHandCursor
                onClicked: dp.toggle()
            }
        }
        Rectangle {
            visible: dp.expanded
            y: dp.height + 2
            width: Math.max(dp.width, 200)
            height: dpCol.implicitHeight + 6
            radius: 4
            color: Qt.rgba(0.07, 0.063, 0.115, 0.97)
            border.width: 1
            border.color: Qt.alpha(Theme.accent, 0.5)
            MouseArea { anchors.fill: parent }   // swallow
            Column {
                id: dpCol
                x: 3; y: 3
                width: parent.width - 6
                Repeater {
                    model: dp.options
                    delegate: Rectangle {
                        id: opt
                        required property var modelData
                        required property int index
                        readonly property bool current: index === dp.currentIndex
                        width: dpCol.width
                        height: 20
                        radius: 3
                        color: optMouse.containsMouse ? Qt.alpha(Theme.accent, 0.14) : "transparent"
                        Text {
                            anchors { fill: parent; leftMargin: 7; rightMargin: 7 }
                            text: (opt.current ? "▸ " : "  ") + opt.modelData
                            color: opt.current ? Theme.accent : "#e6e6ea"
                            font.family: Theme.font
                            font.pixelSize: 9
                            elide: Text.ElideRight
                            verticalAlignment: Text.AlignVCenter
                        }
                        MouseArea {
                            id: optMouse
                            anchors.fill: parent
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onClicked: dp.picked(opt.index)
                        }
                    }
                }
            }
        }
    }

    // ---------------- section state (labels / colours used by the sections) ----------------
    readonly property color wifiColor: !Networking.wifiEnabled || !Networking.wifiHardwareEnabled ? Theme.neonMagenta
        : wifiActive ? Theme.accent : Theme.fgDim
    readonly property string wifiLabel: !Networking.wifiHardwareEnabled ? "HW KILL"
        : !Networking.wifiEnabled ? "OFF"
        : wifiActive ? wifiActive.name
        : wifiDev ? "IDLE" : "NO DEV"
    readonly property color btColor: !btOn ? Theme.neonMagenta : btConnected.length ? Theme.accent : Theme.fgDim
    readonly property string btLabel: {
        const a = btAdapter;
        if (!a) return "NO ADAPTER";
        if (a.state === BluetoothAdapterState.Blocked) return "BLOCKED";
        if (!a.enabled) return "OFF";
        return btConnected.length ? btConnected.join(", ") : "ON";
    }
    readonly property string listMsg: page === "wifi" ? wifiMsg : btMsg
    readonly property string listEmptyText: page === "wifi"
        ? (!Networking.wifiHardwareEnabled ? "WIFI.RADIO // HW KILL"
           : !Networking.wifiEnabled ? "WIFI.RADIO // OFFLINE"
           : !wifiDev ? "NO WIFI DEVICE" : "SCANNING…")
        : (!btAdapter ? "BT // NO ADAPTER"
           : !btOn ? "BT.RADIO // OFFLINE"
           : btAdapter.discovering ? "SCANNING…" : "NO DEVICES")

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
                else if (root.section !== "") root.section = "";
                else root.closeRequested();
            }

                // section words, behind the controls and the coin; click one to open its controls
                Item {
                    anchors.fill: parent
                    Repeater {
                        model: [{ k: "connection", t: "CONNECTION", y: 51.5 },
                                { k: "audio", t: "AUDIO", y: 156.75 },
                                { k: "battery", t: "BATTERY", y: 262 }]
                        delegate: Text {
                            id: word
                            required property var modelData
                            readonly property bool open: root.section === modelData.k
                            x: 15
                            y: modelData.y
                            height: 57
                            text: modelData.t
                            // page 2: plain words; open: a ghost under its controls (pages 3–5)
                            color: open ? Qt.rgba(0.62, 0.62, 0.86, 0.075)
                                 : wordMouse.containsMouse ? Theme.accent : "#e6e6ea"
                            Behavior on color { ColorAnimation { duration: 160 } }
                            MouseArea {
                                id: wordMouse
                                anchors.fill: parent
                                hoverEnabled: true
                                cursorShape: Qt.PointingHandCursor
                                onClicked: root.toggleSection(word.modelData.k)
                            }
                            font.family: Theme.font
                            font.pixelSize: 57
                            lineHeightMode: Text.FixedHeight
                            lineHeight: 57
                            verticalAlignment: Text.AlignVCenter
                        }
                    }
                }
            ColumnLayout {
                anchors { fill: parent; leftMargin: 16; rightMargin: 16; topMargin: 12; bottomMargin: 10 }
                spacing: 0

                // ---------- header: power (left) + workspace chips (right) ----------
                RowLayout {
                    Layout.fillWidth: true
                    spacing: 14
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
                    readonly property real colW: (root.width - 32 - 2) / 2

                    // left column: the CONNECTION / AUDIO / BATTERY sections are laid out
                    // absolutely over the panel (see `sections` below)
                    Item {
                        Layout.preferredWidth: cols.colW - 14
                        Layout.fillHeight: true
                        Layout.rightMargin: 14
                    }

                    Item { implicitWidth: 1; Layout.fillHeight: true }   // column gap (no divider line)

                    // ===== [13] coin (one for all pages) =====
                    ColumnLayout {
                        Layout.preferredWidth: cols.colW - 14
                        Layout.fillHeight: true
                        Layout.topMargin: 10
                        Layout.leftMargin: 14

                        NousToken { body: root }
                    }
                }

            }

                // ================= sections (design canvas p3 / p4 / p5, at 1x) =================
                // Controls laid over the ghost words; x/y are the design's coordinates / 2.
                Item {
                    id: sections
                    anchors.fill: parent
                    readonly property real colX: 29
                    readonly property real colW: 283

                    // ---------- CONNECTION: radios + network / device list ----------
                    Column {
                        x: sections.colX; y: 31
                        opacity: root.section === "connection" ? 1 : 0
                        visible: opacity > 0
                        Behavior on opacity { NumberAnimation { duration: 160 } }
                        width: sections.colW
                        spacing: 5

                        // glyph toggles the radio, the label picks which list shows below
                        Row {
                            height: 17
                            spacing: 6
                            Icon {
                                height: 17
                                text: Networking.wifiEnabled ? glyph.wifi : glyph.wifiOff
                                color: root.wifiColor
                                font.pixelSize: 15
                                opacity: Networking.wifiHardwareEnabled ? 1 : 0.35
                                MouseArea {
                                    anchors.fill: parent
                                    enabled: Networking.wifiHardwareEnabled
                                    cursorShape: Qt.PointingHandCursor
                                    onClicked: Networking.wifiEnabled = !Networking.wifiEnabled
                                }
                            }
                            Label {
                                height: 17
                                width: Math.min(implicitWidth, 120)
                                text: root.wifiLabel
                                color: root.wifiColor
                                font.pixelSize: 15
                                opacity: root.page === "wifi" ? 1 : 0.5
                                MouseArea {
                                    anchors.fill: parent
                                    cursorShape: Qt.PointingHandCursor
                                    onClicked: root.page = "wifi"
                                }
                            }
                            Item { width: 3; height: 1 }
                            Icon {
                                height: 17
                                text: root.btOn ? glyph.bt : glyph.btOff
                                color: root.btColor
                                font.pixelSize: 15
                                opacity: root.btAdapter !== null ? 1 : 0.35
                                MouseArea {
                                    anchors.fill: parent
                                    enabled: root.btAdapter !== null
                                    cursorShape: Qt.PointingHandCursor
                                    onClicked: root.btToggle()
                                }
                            }
                            Label {
                                height: 17
                                width: Math.min(implicitWidth, 110)
                                text: root.btLabel
                                color: root.btColor
                                font.pixelSize: 15
                                opacity: root.page === "bt" ? 1 : 0.5
                                MouseArea {
                                    anchors.fill: parent
                                    cursorShape: Qt.PointingHandCursor
                                    onClicked: root.page = "bt"
                                }
                            }
                        }

                        Flickable {
                            id: netFlick
                            // 3 rows; 2 while the password prompt or an error line needs the room
                            readonly property int rows: root.pwNet !== null || root.listMsg !== "" ? 2 : 3
                            width: parent.width
                            height: Math.min(contentHeight, rows * 25 + (rows - 1) * 5)
                            visible: contentHeight > 0
                            contentHeight: netCol.implicitHeight
                            interactive: contentHeight > height
                            clip: true
                            boundsBehavior: Flickable.StopAtBounds
                            Column {
                                id: netCol
                                width: netFlick.width
                                spacing: 5
                                Repeater {
                                    model: root.page === "wifi" && Networking.wifiEnabled ? root.wifiList : []
                                    delegate: NetRow {
                                        id: wr
                                        required property var modelData
                                        readonly property bool busy: modelData.state === ConnectionState.Connecting
                                                                  || modelData.state === ConnectionState.Disconnecting
                                        active: modelData.connected
                                        strength: modelData.signalStrength
                                        locked: root.isSecured(modelData)
                                        title: modelData.name
                                        onClicked: root.wifiClick(modelData)
                                        RowTag {
                                            visible: wr.busy
                                            text: wr.modelData.state === ConnectionState.Connecting ? "SYNC…" : "DROP…"
                                            color: wr.modelData.state === ConnectionState.Connecting ? Theme.neonCyan : Theme.neonMagenta
                                        }
                                        Pill { visible: wr.modelData.connected && !wr.busy; text: "LINK"; primary: true }
                                        Pill { visible: wr.modelData.connected && !wr.busy; text: "DROP"; onClicked: wr.modelData.disconnect() }
                                        TrashButton { visible: wr.modelData.known && !wr.busy; onClicked: wr.modelData.forget() }
                                    }
                                }
                                Repeater {
                                    model: root.page === "bt" && root.btOn ? root.btPaired.concat(root.btFound) : []
                                    delegate: NetRow {
                                        id: br
                                        required property var modelData
                                        readonly property bool paired: modelData.paired || modelData.bonded
                                        readonly property bool busy: modelData.state === BluetoothDeviceState.Connecting
                                                                  || modelData.state === BluetoothDeviceState.Disconnecting
                                        active: modelData.connected
                                        glyph: root.btGlyph(modelData.icon)
                                        title: modelData.name
                                        onClicked: {
                                            const d = modelData;
                                            if (!paired) { if (!d.pairing) root.btPair(d); }
                                            else if (!busy) d.connected ? d.disconnect() : d.connect();
                                        }
                                        RowTag {
                                            visible: br.busy || br.modelData.pairing
                                            text: br.modelData.pairing ? "PAIR…"
                                                : br.modelData.state === BluetoothDeviceState.Connecting ? "SYNC…" : "DROP…"
                                            color: br.modelData.state === BluetoothDeviceState.Disconnecting ? Theme.neonMagenta : Theme.neonCyan
                                        }
                                        RowTag {
                                            visible: br.modelData.connected && br.modelData.batteryAvailable
                                            text: root.pct(br.modelData.battery)
                                            color: br.modelData.battery <= 0.15 ? Theme.neonMagenta : "#a3a5b2"
                                        }
                                        Pill {
                                            visible: br.paired && !br.busy
                                            text: br.modelData.connected ? "UNLINK" : "LINK"
                                            primary: !br.modelData.connected
                                            onClicked: br.modelData.connected ? br.modelData.disconnect() : br.modelData.connect()
                                        }
                                        Pill {
                                            visible: !br.paired && !br.modelData.pairing
                                            text: "PAIR"
                                            primary: true
                                            onClicked: root.btPair(br.modelData)
                                        }
                                    }
                                }
                            }
                        }

                        // empty / off state of the selected list
                        Label {
                            visible: !netFlick.visible
                            height: 25
                            leftPadding: 7
                            text: root.listEmptyText
                            color: root.listEmptyText.includes("//") ? Theme.neonMagenta : Theme.fgDim
                            font.pixelSize: 10
                            font.letterSpacing: 1
                        }

                        // password prompt (outside the list so rebuilding rows can't eat the input)
                        RowLayout {
                            width: parent.width
                            height: 20
                            visible: root.pwNet !== null
                            spacing: 5
                            Label { text: "KEY ▸"; color: Theme.accent; font.pixelSize: 9; font.letterSpacing: 1 }
                            Rectangle {
                                Layout.fillWidth: true
                                implicitHeight: 20
                                radius: 3.5
                                color: "#1a1b22"
                                border.width: 1
                                border.color: pwInput.activeFocus ? Theme.accent : "#2c2e37"
                                TextInput {
                                    id: pwInput
                                    anchors { fill: parent; leftMargin: 7; rightMargin: 7 }
                                    verticalAlignment: TextInput.AlignVCenter
                                    echoMode: root.pwVisible ? TextInput.Normal : TextInput.Password
                                    color: Theme.fg
                                    selectionColor: Theme.hover
                                    font.family: Theme.font
                                    font.pixelSize: 10
                                    clip: true
                                    onAccepted: root.submitPassword()
                                    Label {
                                        anchors.fill: parent
                                        visible: !pwInput.text
                                        text: `passphrase: ${root.pwNet?.name ?? ""}`
                                        color: Theme.fgDim
                                        font.pixelSize: 10
                                    }
                                }
                            }
                            Icon {
                                text: root.pwVisible ? glyph.eyeOff : glyph.eye
                                color: "#a3a5b2"
                                font.pixelSize: 11
                                MouseArea {
                                    anchors.fill: parent
                                    cursorShape: Qt.PointingHandCursor
                                    onClicked: root.pwVisible = !root.pwVisible
                                }
                            }
                            Pill { text: "CONNECT"; primary: true; onClicked: root.submitPassword() }
                        }
                        Label {
                            width: parent.width
                            visible: root.listMsg !== ""
                            text: "! " + root.listMsg
                            color: Theme.neonMagenta
                            wrapMode: Text.Wrap
                            maximumLineCount: 2
                            elide: Text.ElideRight
                            font.pixelSize: 9
                        }
                    }

                    // ---------- AUDIO: OUT / MIC level bars + device pickers ----------
                    Column {
                        x: sections.colX; y: 151.25
                        opacity: root.section === "audio" ? 1 : 0
                        visible: opacity > 0
                        Behavior on opacity { NumberAnimation { duration: 160 } }
                        width: sections.colW
                        spacing: 9
                        z: root.openDropdown !== "" ? 50 : 0   // the open list overlaps BATTERY

                        ChannelRow {
                            label: root.sinkIsHeadphones ? "HDP" : "SPK"
                            level: root.sink?.audio?.volume ?? 0
                            muted: root.sink?.audio?.muted ?? false
                            onMoved: v => { if (root.sink?.audio) root.sink.audio.volume = v }
                            onMuteClicked: if (root.sink?.audio) root.sink.audio.muted = !root.sink.audio.muted
                        }
                        ChannelRow {
                            label: "MIC"
                            enabled: root.source?.audio != null
                            opacity: enabled ? 1 : 0.4
                            level: root.source?.audio?.volume ?? 0
                            muted: root.source?.audio?.muted ?? false
                            onMoved: v => { if (root.source?.audio) root.source.audio.volume = v }
                            onMuteClicked: if (root.source?.audio) root.source.audio.muted = !root.source.audio.muted
                        }
                        Item {
                            width: parent.width
                            height: 25
                            RowLayout {
                                y: 3
                                width: parent.width
                                spacing: 8
                                DevPicker {
                                    Layout.fillWidth: true
                                    Layout.preferredWidth: 1
                                    label: "OUT"
                                    options: root.sinks.map(n => root.nodeName(n))
                                    currentIndex: root.sinks.indexOf(root.sink)
                                    expanded: root.openDropdown === "sink"
                                    onToggle: root.openDropdown = expanded ? "" : "sink"
                                    onPicked: i => { Pipewire.preferredDefaultAudioSink = root.sinks[i]; root.openDropdown = "" }
                                }
                                DevPicker {
                                    Layout.fillWidth: true
                                    Layout.preferredWidth: 1
                                    label: "IN"
                                    enabled: root.sources.length > 0
                                    options: root.sources.map(n => root.nodeName(n))
                                    currentIndex: root.sources.indexOf(root.source)
                                    expanded: root.openDropdown === "source"
                                    onToggle: root.openDropdown = expanded ? "" : "source"
                                    onPicked: i => { Pipewire.preferredDefaultAudioSource = root.sources[i]; root.openDropdown = "" }
                                }
                            }
                        }
                    }

                    // ---------- BATTERY: power profiles + stats ----------
                    Column {
                        x: sections.colX; y: 256.5
                        opacity: root.section === "battery" ? 1 : 0
                        visible: opacity > 0
                        Behavior on opacity { NumberAnimation { duration: 160 } }
                        spacing: 7

                        Item {   // ECO / BAL / OVR spread across the stats' width
                            width: metrics.width
                            height: 24
                            Repeater {
                                model: [
                                    { p: PowerProfile.PowerSaver,  label: "ECO" },
                                    { p: PowerProfile.Balanced,    label: "BAL" },
                                    { p: PowerProfile.Performance, label: "OVR" },
                                ]
                                delegate: Text {
                                    id: prof
                                    required property var modelData
                                    required property int index
                                    readonly property bool current: PowerProfiles.profile === modelData.p
                                    readonly property bool usable: modelData.p !== PowerProfile.Performance
                                                                   || PowerProfiles.hasPerformanceProfile
                                    x: index === 0 ? 0 : index === 1 ? (parent.width - width) / 2 : parent.width - width
                                    height: 24
                                    text: modelData.label
                                    color: current ? Theme.accent : (profMouse.containsMouse ? "#ffffff" : "#e6e6ea")
                                    opacity: usable ? 1 : 0.35
                                    font.family: Theme.font
                                    font.pixelSize: 24
                                    verticalAlignment: Text.AlignVCenter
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
                        Row {
                            id: metrics
                            spacing: 20
                            Repeater {
                                model: [
                                    { k: root.charging ? "TO FULL" : "LEFT", v: root.rangeText, c: "#e6e6ea" },
                                    { k: "RATE", v: `${Math.abs(root.bat?.changeRate ?? 0).toFixed(1)} W`,
                                      c: root.charging ? Theme.neonCyan : "#e6e6ea" },
                                    { k: "HLTH", v: isNaN(root.batHealth) ? "--" : `${root.batHealth.toFixed(0)}%`,
                                      c: root.batHealth < 80 ? Theme.warn : "#e6e6ea" }
                                ]
                                delegate: Column {
                                    required property var modelData
                                    spacing: 1
                                    Label { text: modelData.k; color: "#8d8f9b"; font.pixelSize: 8; font.letterSpacing: 2 }
                                    Label { text: modelData.v; color: modelData.c; font.pixelSize: 16; font.bold: true }
                                }
                            }
                        }
                    }
                }
        }

    }
}
