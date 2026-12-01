// Chess board overlay for Quickshell.
// shell.qml:  ChessBoard {}   Toggle: qs ipc call chessboard toggle (SUPER+SHIFT+P)
// Puzzle: qs ipc call chessboard setPuzzle "<FEN>" "<uci moves space separated>"
import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Wayland

PanelWindow {
    id: root
    visible: false
    color: "transparent"
    WlrLayershell.layer: WlrLayer.Overlay
    anchors { left: true; right: true; top: true; bottom: true }

    property string fen: "rnbqkbnr/pppppppp/8/8/8/8/PPPPPPPP/RNBQKBNR w KQkq - 0 1"
    property var pieces: ({})
    property int boardSize: 560
    property real margin: 10
    property real cell: (boardSize - 2 * margin) / 8
    property string selected: ""

    property var solution: []
    property int solTurn: 0
    property bool puzzleMode: false
    property string flashSquare: ""
    property color flashColor: "#d65a50"

    Component.onCompleted: pieces = parseFen(fen)

    function parseFen(f) {
        var map = {}
        var rows = f.split(" ")[0].split("/")
        for (var r = 0; r < 8; r++) {
            var file = 0
            for (var c = 0; c < rows[r].length; c++) {
                var ch = rows[r][c]
                if (ch >= "1" && ch <= "8") file += parseInt(ch)
                else { map[file + "," + r] = ch; file++ }   // r=0 is rank 8 (top row)
            }
        }
        return map
    }

    function pieceFile(p) {
        var c = p === p.toUpperCase() ? "w" : "b"
        return c + p.toUpperCase() + ".png"
    }

    // pseudo-legal targets for the selected piece (occupancy-based; castling/en-passant ignored)
    function legalTargets(key) {
        var pk = key.split(","), px = +pk[0], py = +pk[1]
        var pc = root.pieces[key]
        var white = pc === pc.toUpperCase()
        var out = []
        function emptyOrEnemy(k) {
            if (root.pieces[k] === undefined) return 1
            var ep = root.pieces[k]
            return (ep === ep.toUpperCase()) !== white ? 2 : 0
        }
        function add(x, y) {
            if (x < 0 || x > 7 || y < 0 || y > 7) return false
            var k = x + "," + y, st = emptyOrEnemy(k)
            if (st === 0) return false
            out.push(k)
            return st === 1   // can continue sliding only through empty squares
        }
        var dirs = []
        var pl = pc.toLowerCase()
        if (pl === "p") {
            var fwd = white ? -1 : 1
            if (px >= 0 && px <= 7) {
                if (emptyOrEnemy(px + "," + (py + fwd)) === 1) {
                    out.push(px + "," + (py + fwd))
                    var startRow = white ? 6 : 1
                    if (py === startRow && emptyOrEnemy(px + "," + (py + 2 * fwd)) === 1)
                        out.push(px + "," + (py + 2 * fwd))
                }
                for (var dx = -1; dx <= 1; dx += 2)
                    if (px + dx >= 0 && px + dx <= 7 && emptyOrEnemy((px + dx) + "," + (py + fwd)) === 2)
                        out.push((px + dx) + "," + (py + fwd))
            }
        } else if (pl === "n") {
            var kn = [[1,2],[2,1],[-1,2],[-2,1],[1,-2],[2,-1],[-1,-2],[-2,-1]]
            for (var i = 0; i < 8; i++) add(px + kn[i][0], py + kn[i][1])
        } else if (pl === "k") {
            for (var kx = -1; kx <= 1; kx++) for (var ky = -1; ky <= 1; ky++)
                if (kx || ky) add(px + kx, py + ky)
        } else {
            if (pl === "b") dirs = [[1,1],[1,-1],[-1,1],[-1,-1]]
            else if (pl === "r") dirs = [[1,0],[-1,0],[0,1],[0,-1]]
            else dirs = [[1,1],[1,-1],[-1,1],[-1,-1],[1,0],[-1,0],[0,1],[0,-1]]
            for (var d = 0; d < dirs.length; d++) {
                var x = px + dirs[d][0], y = py + dirs[d][1]
                while (x >= 0 && x <= 7 && y >= 0 && y <= 7) {
                    if (!add(x, y)) break
                    x += dirs[d][0]; y += dirs[d][1]
                }
            }
        }
        return out
    }
    function isWhite(x, y) { return (x + y) % 2 === 0 }
    function sqName(x, y) { return "abcdefgh"[x] + (8 - y) }
    function uciToSq(u) { return (u.charCodeAt(0) - 97) + "," + (8 - parseInt(u[1])) }

    function movePiece(fromKey, toKey) {
        var np = {}
        for (var k in root.pieces) np[k] = root.pieces[k]
        np[toKey] = np[fromKey]
        delete np[fromKey]
        root.pieces = np
    }

    function tryMove(fromKey, toKey) {
        var fk = fromKey.split(","), tk = toKey.split(",")
        var uci = sqName(+fk[0], +fk[1]) + sqName(+tk[0], +tk[1])
        if (root.puzzleMode && uci !== root.solution[root.solTurn]) {
            root.flashSquare = toKey
            flashTimer.restart()
            return
        }
        movePiece(fromKey, toKey)
        root.selected = ""
        if (root.puzzleMode) {
            root.solTurn++
            if (root.solTurn < root.solution.length) {
                var rep = root.solution[root.solTurn]
                movePiece(uciToSq(rep.slice(0, 2)), uciToSq(rep.slice(2, 4)))
                root.solTurn++
            } else root.puzzleMode = false
        }
    }

    function clickBackdropAt(mx, my) {
        var bx = (root.width - boardRect.width) / 2
        var by = (root.height - boardRect.height) / 2
        if (mx < bx || my < by || mx > bx + boardRect.width || my > by + boardRect.height)
            root.visible = false
    }

    Timer { id: flashTimer; interval: 600; onTriggered: root.flashSquare = "" }

    MouseArea {
        id: backdrop
        anchors.fill: parent
        onClicked: root.clickBackdropAt(backdrop.mouseX, backdrop.mouseY)
    }

    Rectangle {
        id: boardRect
        anchors.centerIn: parent
        width: root.boardSize; height: root.boardSize
        radius: 8; color: "#302e2c"; border.color: "#262421"; border.width: 2

        Repeater {
            model: 64
            delegate: Item {
                required property int index
                property int sx: index % 8
                property int sy: Math.floor(index / 8)   // sy=0 -> rank 8 (top row)
                property string key: sx + "," + sy
                x: root.margin + sx * root.cell
                y: root.margin + sy * root.cell
                width: root.cell; height: root.cell

                Rectangle {
                    anchors.fill: parent
                    color: root.isWhite(sx, sy) ? "#f0d9b5" : "#b58863"
                    border.width: root.selected === key ? 3 : (root.flashSquare === key ? 4 : 0)
                    border.color: root.flashSquare === key ? root.flashColor : "#b1d95b"
                    Rectangle {
                        anchors.fill: parent; visible: root.flashSquare === key
                        color: Qt.alpha(root.flashColor, 0.45); radius: 4
                    }
                }

                Image {
                    anchors.centerIn: parent
                    visible: root.pieces[key] !== undefined
                    width: root.cell * 0.85; height: root.cell * 0.85
                    source: root.pieces[key] !== undefined
                            ? "file:///home/kuwe/.config/quickshell/assets/pieces/" + pieceFile(root.pieces[key])
                            : ""
                    fillMode: Image.PreserveAspectFit
                    smooth: true
                }
                // legal-move dots / capture rings
                Repeater {
                    model: root.selected === key ? root.legalTargets(key) : []
                    delegate: Rectangle {
                        property string tkey: modelData
                        property int tx: parseInt(tkey.split(",")[0])
                        property int ty: parseInt(tkey.split(",")[1])
                        x: root.margin + tx * root.cell + root.cell / 2
                        y: root.margin + ty * root.cell + root.cell / 2
                        width: root.pieces[tkey] !== undefined ? root.cell * 0.9 : root.cell * 0.3
                        height: width
                        radius: width / 2
                        color: root.pieces[tkey] !== undefined ? "transparent" : Qt.alpha("#262421", 0.25)
                        border.width: root.pieces[tkey] !== undefined ? 4 : 0
                        border.color: Qt.alpha("#262421", 0.35)
                        z: 5
                    }
                }

                MouseArea {
                    anchors.fill: parent
                    onClicked: {
                        if (root.selected === "" && root.pieces[key] !== undefined)
                            root.selected = key
                        else if (root.selected === key)
                            root.selected = ""
                        else if (root.selected !== "")
                            root.tryMove(root.selected, key)
                    }
                }
            }
        }
    }

    // bottom bar: always shows "Puzzle" button; in puzzle mode also Next/Hint
    Row {
        anchors.horizontalCenter: parent.horizontalCenter
        anchors.top: boardRect.bottom
        anchors.topMargin: 8
        spacing: 8
        Rectangle {
            width: 90; height: 32; radius: 6
            color: "#b1d95b"
            Text { anchors.centerIn: parent; text: "Puzzle"; color: "#171526"; font.bold: true }
            MouseArea { anchors.fill: parent; onClicked: root.nextPuzzle() }
        }
        Rectangle {
            width: 110; height: 32; radius: 6
            color: "#9973bf"
            visible: root.puzzleMode
            Text { anchors.centerIn: parent; text: "Next puzzle"; color: "#171526"; font.bold: true }
            MouseArea { anchors.fill: parent; onClicked: root.nextPuzzle() }
        }
        Rectangle {
            width: 90; height: 32; radius: 6
            color: "#3a3454"
            visible: root.puzzleMode
            Text { anchors.centerIn: parent; text: "Hint"; color: "#ece9f5" }
            MouseArea { anchors.fill: parent; onClicked: root.showHint() }
        }
    }

    function nextPuzzle() {
        puzzleProc.running = true
    }

    function showHint() {
        if (root.puzzleMode && root.solTurn < root.solution.length) {
            var m = root.solution[root.solTurn]
            root.flashSquare = uciToSq(m.slice(0, 2))
            flashTimer.restart()
        }
    }

    Process {
        id: puzzleProc
        command: ["python3", "/home/kuwe/chess/chess_puzzle.py", "-r", root.puzzleRating]
        property string puzzleRating: "1400-1600"
        onExited: { root.puzzleMode = root.visible }  // setPuzzle re-opens board
    }

    IpcHandler {
        target: "chessboard"
        function toggle(): void { root.visible = !root.visible }
        function open(): void { root.visible = true }
        function close(): void { root.visible = false }
        function setFen(f: string): void {
            root.fen = f; root.pieces = root.parseFen(f)
            root.selected = ""; root.puzzleMode = false; root.solution = []; root.solTurn = 0
        }
        function setPuzzle(f: string, moves: string): void {
            root.fen = f; root.pieces = root.parseFen(f)
            root.selected = ""; root.puzzleMode = true
            root.solution = moves.split(" ").filter(function(m) { return m.length > 0 })
            root.solTurn = 0
            root.visible = true
        }
    }
}
