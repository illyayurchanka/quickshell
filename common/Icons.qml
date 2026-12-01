pragma Singleton
import QtQuick
import Quickshell

// Nerd Font (Material Design range) glyphs shared by the bar, dashboard and toasts.
// Use with font.family: Theme.iconFont.
Singleton {
    function g(cp) { return String.fromCodePoint(cp) }

    readonly property string arrowLeft:   g(0xF004D)
    readonly property string play:        g(0xF040A)
    readonly property string pause:       g(0xF03E4)
    readonly property string next:        g(0xF04AD)
    readonly property string prev:        g(0xF04AE)
    readonly property string musicNote:   g(0xF0387)
    readonly property string musicOff:    g(0xF0F73)
    readonly property string bell:        g(0xF009A)
    readonly property string bellOff:     g(0xF009B)
    readonly property string bellSleep:   g(0xF00A0)
    readonly property string bellOutline: g(0xF009C)
    readonly property string clearAll:    g(0xF039F)
    readonly property string close:       g(0xF0156)
    readonly property string chevLeft:    g(0xF0141)
    readonly property string chevRight:   g(0xF0142)
    readonly property string calendar:    g(0xF0E17)
    readonly property string chip:        g(0xF061A)
    readonly property string memory:      g(0xF035B)
    readonly property string disk:        g(0xF02CA)
    readonly property string uptime:      g(0xF0996)
    readonly property string workspaces:  g(0xF11D9)
    readonly property string widgets:     g(0xF072C)
    readonly property string tray:        g(0xF1294)
    readonly property string app:         g(0xF08C6)
    readonly property string volume:      g(0xF057E)
    readonly property string volumeMute:  g(0xF0581)
    readonly property string brightness:  g(0xF00DF)
    // OSD (Osd.qml)
    readonly property string volumeLow:        g(0xF057F)
    readonly property string volumeMedium:     g(0xF0580)
    readonly property string mic:              g(0xF036C)
    readonly property string micOff:           g(0xF036D)
    readonly property string brightnessLow:    g(0xF00DE)   // brightness-5
    readonly property string brightnessMedium: g(0xF00DF)   // brightness-6
    readonly property string brightnessHigh:   g(0xF00E0)   // brightness-7
    readonly property string keyboard:         g(0xF030C)
    readonly property string plug:        g(0xF06A5)
    readonly property string bolt:        g(0xF140B)
    readonly property string alert:       g(0xF05D6)
    readonly property string robot:        g(0xF06A9)
    readonly property string robotOutline: g(0xF167A)
    readonly property string batCharging: g(0xF0084)
    readonly property string batAlert:    g(0xF0083)
    readonly property string gmail:       g(0xF02AB)
    readonly property string emailCheck:  g(0xF0AB2)   // email-check-outline
    readonly property string emailAlert:  g(0xF06CF)
    readonly property string key:         g(0xF0306)
    readonly property string refresh:     g(0xF0450)
    readonly property string openInNew:   g(0xF03CC)
    readonly property string copy:        g(0xF018F)
    readonly property string check:       g(0xF012C)
    // widgets layout editor
    readonly property string pencil:      g(0xF03EB)
    readonly property string plus:        g(0xF0415)
    readonly property string restore:     g(0xF099B)
    readonly property string move:        g(0xF01BE)   // cursor-move
    readonly property string resize:      g(0xF045D)   // resize-bottom-right
    readonly property string gridEdit:    g(0xF1947)   // view-dashboard-edit
    // processes card (DashProcs.qml)
    readonly property string processes:   g(0xF0279)   // format-list-bulleted
    readonly property string dotsVertical: g(0xF01D9)
    readonly property string skull:       g(0xF068C)
    readonly property string stop:        g(0xF04DB)
    readonly property string magnify:     g(0xF0349)
    readonly property string menuUp:      g(0xF0360)
    readonly property string menuDown:    g(0xF035D)
    readonly property string terminal:    g(0xF018D)   // console
    readonly property string closeCircle: g(0xF0159)
    // stage + to-dos (DashStage.qml, DashTodo.qml)
    readonly property string todo:          g(0xF0756)   // format-list-checks
    readonly property string checkboxBlank: g(0xF0131)   // checkbox-blank-outline
    readonly property string checkboxDone:  g(0xF0135)   // checkbox-marked-outline
    readonly property string checkboxDoing: g(0xF0856)   // checkbox-intermediate
    readonly property string deleteOutline: g(0xF09E7)
    readonly property string calendarToday: g(0xF00F6)
    readonly property string enter:         g(0xF0311)   // keyboard-return
    readonly property string notebook:      g(0xF0EBF)   // notebook-outline (Logseq)
    readonly property string cloudOff:      g(0xF0164)   // cloud-off-outline
    readonly property string sparkle:       g(0xF0AE3)   // star-four-points-outline
    // battery-10 .. battery-90, battery (full)
    readonly property var batLevels: [0xF007A, 0xF007B, 0xF007C, 0xF007D, 0xF007E,
                                      0xF007F, 0xF0080, 0xF0081, 0xF0082, 0xF0079].map(c => g(c))
    // battery-charging-10 .. -90, -100
    readonly property var batChargingLevels: [0xF089C, 0xF0086, 0xF0087, 0xF0088, 0xF089D,
                                              0xF0089, 0xF089E, 0xF008A, 0xF008B, 0xF0085].map(c => g(c))

    function battery(pct, charging) {
        const i = Math.max(0, Math.min(9, Math.ceil(pct / 10) - 1));
        return charging ? batChargingLevels[i] : batLevels[i];
    }
}
