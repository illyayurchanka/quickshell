pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io
import qs.common

// Unread Gmail (INBOX) of one or more accounts through ~/.local/bin/qs-gmail, shared by the full Gmail view
// (DashGmail.qml) and the minimal card (DashMiniGmail.qml) so there is only one poller.
// qs-gmail uses IMAP with an app password, read-only (BODY.PEEK, nothing gets marked
// read). Credentials: GNOME keyring (service qs-gmail account gmail, secret
// "address:app-password") or ~/.config/quickshell/gmail.json (chmod 600).
// Polls every 2 min while the widgets workspace is shown, and on showing it when the
// last fetch is older than 60s.
Singleton {
    id: root

    property string script: Quickshell.shellPath("scripts/qs-gmail")
    // links carry ?authuser=<account> (from the script) so the right one of several
    // signed-in Google accounts opens
    property string account: ""
    readonly property string inboxUrl: "https://mail.google.com/mail/"
        + (account !== "" ? "?authuser=" + encodeURIComponent(account) : "") + "#inbox"

    // default browser's desktop entry (e.g. "helium.desktop"): mail links focus its window
    property string browserEntry: ""
    Process {
        running: true
        command: ["xdg-settings", "get", "default-web-browser"]
        stdout: StdioCollector { onStreamFinished: root.browserEntry = text.trim() }
    }

    property bool loaded: false          // had at least one successful fetch
    property int unread: 0               // total over all accounts
    property var messages: []            // newest first, all accounts; each has .account
    property var accounts: []            // [{ account, inbox_url, unread, ok, error }]
    readonly property bool multi: accounts.length > 1
    // the inbox shown in the full view (several accounts: picked with the account chips)
    property string selected: ""
    readonly property string current: accounts.some(a => a.account === selected) ? selected
                                    : (accounts[0]?.account ?? account)
    readonly property var currentInfo: accounts.find(a => a.account === current) ?? null
    // Gmail category shown: "general" (Primary + uncategorised) or "notifications" (Updates);
    // promotions / social / forums are filtered out by qs-gmail
    property string category: "general"
    readonly property var currentMessages: messages.filter(m => (!multi || m.account === current)
                                                                && (m.category ?? "general") === category)
    function catUnread(info, cat) { return info ? (cat === "general" ? info.unread_general : info.unread_notifications) ?? 0 : 0 }
    readonly property int currentUnread: currentInfo ? catUnread(currentInfo, category) : unread
    // General mail over all accounts (the minimal card's number)
    readonly property int generalUnread: accounts.length ? accounts.reduce((n, a) => n + catUnread(a, "general"), 0) : unread
    readonly property string currentInboxUrl: currentInfo?.inbox_url ?? inboxUrl
    function shortName(addr) { return String(addr ?? "").split("@")[0] }
    property string error: ""            // "" | "no-credentials" | message from the script
    property real lastFetch: 0           // ms timestamp of the last finished run
    property bool gotOutput: false       // current run printed something

    readonly property bool needsSetup: error === "no-credentials"
    readonly property bool busy: proc.running

    function refresh() {
        if (proc.running) return;        // never overlap runs
        root.gotOutput = false;
        proc.running = true;
    }

    function handle(text) {
        const out = text.trim();
        if (out === "") return;
        root.gotOutput = true;
        let res;
        try { res = JSON.parse(out); }
        catch (e) {
            try { res = JSON.parse(out.split("\n").pop()); }      // stray lines before the JSON
            catch (e2) { root.error = "qs-gmail printed invalid JSON"; return; }
        }
        if (res.ok) {
            root.account = res.account ?? "";
            root.unread = res.unread ?? 0;
            root.messages = res.messages ?? [];
            root.accounts = res.accounts ?? [];
            // some accounts may have failed while others worked
            root.error = root.accounts.filter(a => !a.ok)
                             .map(a => `${root.shortName(a.account)}: ${a.error}`).join("; ");
            root.loaded = true;
        } else {
            root.error = res.error || "unknown error";
            if (root.needsSetup) {       // credentials removed: drop stale mail
                root.loaded = false;
                root.messages = [];
                root.accounts = [];
                root.unread = 0;
            }
        }
    }

    // ---- reader: one message in full (qs-gmail --read, read-only: it stays unread)
    property var reading: null           // the list entry being read (null = list view)
    property var readResult: null        // { from, address, to, subject, date, text, truncated, thread_url }
    property string readError: ""
    readonly property bool readBusy: readProc.running
    function openMessage(m) {
        root.reading = m;
        root.readResult = null;
        root.readError = "";
        readProc.running = false;        // a newer click wins
        readProc.key = `${m.account || root.account}#${m.uid}`;
        readProc.command = [root.script, "--read", m.account || root.account, String(m.uid)];
        readProc.running = true;
    }
    function closeMessage() {
        readProc.running = false;
        root.reading = null;
        root.readResult = null;
        root.readError = "";
    }
    Process {
        id: readProc
        property string key: ""
        stdout: StdioCollector {
            onStreamFinished: {
                const out = text.trim();
                if (out === "" || root.reading === null) return;
                let res;
                try { res = JSON.parse(out.split("\n").pop()); }
                catch (e) { root.readError = "qs-gmail printed invalid JSON"; return; }
                if (`${res.account}#${res.uid}` !== readProc.key && res.ok) return;   // stale
                if (res.ok) root.readResult = res;
                else root.readError = res.error || "could not load the message";
            }
        }
    }

    Process {
        id: proc
        command: [root.script]
        stdout: StdioCollector {
            onStreamFinished: root.handle(text)
        }
        onRunningChanged: {
            if (running) return;
            root.lastFetch = Date.now();
            noOutputCheck.restart();
        }
    }
    // the script could not start (missing / not executable) or died without output
    Timer {
        id: noOutputCheck
        interval: 500
        onTriggered: if (!proc.running && !root.gotOutput) root.error = "could not run scripts/qs-gmail"
    }
    // the script has its own 20s network timeout; this is a last resort
    Timer {
        interval: 60000
        running: proc.running
        onTriggered: { proc.running = false; root.error = "timed out"; }
    }

    Component.onCompleted: refresh()

    // every 2 minutes while the widgets workspace is shown
    Timer {
        interval: 120000
        repeat: true
        running: Globals.widgetsVisible
        onTriggered: root.refresh()
    }
    Connections {
        target: Globals
        function onDashboardOpenChanged() {
            if (Globals.widgetsVisible && Date.now() - root.lastFetch > 60000) root.refresh();
        }
    }
}
