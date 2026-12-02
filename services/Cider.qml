pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io

// Thin client for Cider's local RPC API (Cider → Settings → Connectivity).
// The app token is read from ~/.config/quickshell/cider-token (keep it chmod 600).
Singleton {
    id: root

    readonly property string base: "http://127.0.0.1:10767/api/v1"
    readonly property string tokenPath: Quickshell.env("HOME") + "/.config/quickshell/cider-token"

    property string token: ""
    // "unknown" | "ok" | "offline" (no RPC server) | "unauthorized" (missing/wrong token)
    property string status: "unknown"
    property var nowPlaying: null          // Apple Music style attributes of the current track
    // Cider's own storefront setting (read-only), falls back to "us"
    readonly property string storefront: {
        const m = spaConfig.loaded ? spaConfig.text().match(/^\s*storefront:\s*"?([a-z]{2})"?\s*$/m) : null;
        return m ? m[1] : "us";
    }

    property int searchSeq: 0

    FileView {
        id: tokenFile
        path: root.tokenPath
        blockLoading: true
        printErrors: false
    }

    FileView {
        id: spaConfig
        path: Quickshell.env("HOME") + "/.config/sh.cider.genten/spa-config.yml"
        printErrors: false
    }

    Component.onCompleted: reloadToken()

    function reloadToken() {
        tokenFile.reload();
        root.token = (tokenFile.text() ?? "").trim();
    }

    // Re-read the token and check that Cider answers (also fetches now playing).
    function refresh() {
        reloadToken();
        request("GET", "/playback/now-playing", undefined, (ok, json) => {
            root.nowPlaying = ok ? (json?.info ?? null) : null;
        });
    }

    function request(method, path, body, cb) {
        const xhr = new XMLHttpRequest();
        xhr.onreadystatechange = () => {
            if (xhr.readyState !== XMLHttpRequest.DONE) return;
            let json = null;
            try { json = xhr.responseText ? JSON.parse(xhr.responseText) : null; } catch (e) {}
            if (xhr.status === 0) root.status = "offline";
            else if (xhr.status === 401 || xhr.status === 403 || json?.error === "UNAUTHORIZED_APP_TOKEN") root.status = "unauthorized";
            else root.status = "ok";
            const ok = xhr.status >= 200 && xhr.status < 300 && !json?.error;
            if (cb) cb(ok, json, xhr.status);
        };
        xhr.open(method, root.base + path);
        if (root.token) xhr.setRequestHeader("apptoken", root.token);
        if (body !== undefined) {
            xhr.setRequestHeader("Content-Type", "application/json");
            xhr.send(JSON.stringify(body));
        } else {
            xhr.send();
        }
    }

    // Proxy an Apple Music API call through Cider's own auth; cb(ok, appleResponse)
    function amapi(path, cb) {
        request("POST", "/amapi/run-v3", { path: path }, (ok, json) => cb(ok, json?.data ?? null));
    }

    function artworkUrl(art, size) {
        return art?.url ? art.url.replace("{w}", size).replace("{h}", size).replace("{f}", "jpg") : "";
    }

    // cb(ok, results) — songs and albums (best-matching albums first);
    // stale responses (superseded by a newer search) are dropped
    function search(term, cb) {
        const seq = ++root.searchSeq;
        const path = `/v1/catalog/${root.storefront}/search?term=${encodeURIComponent(term)}&types=songs,albums&limit=15`;
        amapi(path, (ok, data) => {
            if (seq !== root.searchSeq) return;
            const res = data?.results ?? data?.data?.results;
            const albums = (res?.albums?.data ?? []).map(a => ({
                kind: "album",
                id: String(a.id),
                title: a.attributes?.name ?? "",
                artist: a.attributes?.artistName ?? "",
                year: (a.attributes?.releaseDate ?? "").slice(0, 4),
                tracks: a.attributes?.trackCount ?? 0,
                explicit: a.attributes?.contentRating === "explicit",
                artwork: artworkUrl(a.attributes?.artwork, 96)
            }));
            // up to 4 albums that match by title or artist go above the songs, the rest below
            const q = term.toLowerCase().trim();
            const matches = a => { const t = a.title.toLowerCase(), ar = a.artist.toLowerCase();
                                   return t.includes(q) || q.includes(t) || ar.includes(q) || q.includes(ar); };
            const hit = albums.filter(matches).slice(0, 4);
            const rest = albums.filter(a => !hit.includes(a));
            const items = res?.songs?.data ?? [];
            cb(ok, hit.concat(items.map(s => ({
                kind: "song",
                id: String(s.id),
                title: s.attributes?.name ?? "",
                artist: s.attributes?.artistName ?? "",
                album: s.attributes?.albumName ?? "",
                explicit: s.attributes?.contentRating === "explicit",
                duration: s.attributes?.durationInMillis ?? 0,
                artwork: artworkUrl(s.attributes?.artwork, 96)
            })), rest));
        });
    }

    function notifyFailure(what, status) {
        const why = root.status === "offline" ? "Cider is not running"
                  : root.status === "unauthorized" ? "API token missing or rejected"
                  : `HTTP ${status}`;
        Quickshell.execDetached(["notify-send", "-a", "Cider", "Cider", `${what} failed: ${why}`]);
    }

    // type: "songs" | "albums" (an album plays from its first track)
    function play(id, type) {
        request("POST", "/playback/play-item", { type: type ?? "songs", id: String(id) },
                (ok, json, status) => { if (!ok) notifyFailure("Play", status); });
    }

    // cmd: play | pause | playpause | next | previous
    function command(cmd) {
        request("POST", "/playback/" + cmd, undefined,
                (ok, json, status) => { if (!ok) notifyFailure(cmd, status); });
    }

    function launch() {
        const entry = DesktopEntries.heuristicLookup("Cider");
        if (entry) entry.execute();
        else Quickshell.execDetached(["Cider"]);
    }
}
