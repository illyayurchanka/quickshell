import QtQuick
import qs.common
import qs.services

// Minimal Gmail card: unread count + latest unread (data: GmailFeed).
DashMini {
    mode: "gmail"
    title: "Gmail"
    glyph: Icons.gmail
    // General mail only (notifications are counted in the full view)
    readonly property var latest: GmailFeed.messages.find(m => (m.category ?? "general") === "general") ?? null
    number: GmailFeed.loaded ? (GmailFeed.generalUnread > 999 ? "999+" : String(GmailFeed.generalUnread)) : "–"
    muted: !GmailFeed.loaded || GmailFeed.generalUnread === 0
    caption: GmailFeed.multi ? `unread · ${GmailFeed.accounts.length} accounts` : "unread"
    line: GmailFeed.needsSetup ? "Not connected · open to set up"
        : latest ? (GmailFeed.multi ? `${GmailFeed.shortName(latest.account)} · ` : "") + `${latest.from} · ${latest.subject}`
        : GmailFeed.error !== "" ? GmailFeed.error
        : GmailFeed.loaded ? "Inbox zero" : "Checking mail…"
}
