import QtQuick
import QtQuick.Layouts
import org.kde.plasma.plasmoid
import org.kde.plasma.components as PlasmaComponents
import org.kde.kirigami as Kirigami
import org.kde.plasma.plasma5support as Plasma5Support
import org.kde.plasma.core as PlasmaCore

PlasmoidItem {
    id: root

    property var usage: ({})
    readonly property var providers: [
        { key: "claude", name: "Claude",  logo: "../icons/claude.svg", mask: false, color: "#D97757" },
        { key: "openai", name: "ChatGPT", logo: "../icons/openai.svg", mask: true,  color: "#10A37F" }
    ]
    readonly property string fetchCmd: "python3 -I '" + Qt.resolvedUrl("../scripts/fetch.py").toString().replace("file://", "") + "'"

    function win(key, w) { const p = usage[key]; return p && p[w] ? p[w] : null }
    function pct(key, w) { const x = win(key, w); return x ? x.pct : 0 }
    function ringColor(p, key) { return pct(key, "session") >= 90 ? Kirigami.Theme.negativeTextColor : p.color }
    function resetText(key, w) {
        const x = win(key, w)
        if (!x) return usage[key] && usage[key].error ? "error" : "…"
        let s = Math.max(0, x.reset - Date.now() / 1000)
        const d = Math.floor(s / 86400), h = Math.floor(s % 86400 / 3600), m = Math.floor(s % 3600 / 60)
        return "resets " + (d ? d + "d " + h + "h" : h ? h + "h " + m + "m" : m + "m") + (usage[key].stale ? " · stale" : "")
    }

    Plasma5Support.DataSource {
        id: runner
        engine: "executable"
        onNewData: function(source, data) {
            disconnectSource(source)
            try { root.usage = JSON.parse(data.stdout) } catch (e) { console.warn("aiusage:", data.stderr) }
        }
    }
    function refresh() { runner.connectSource(fetchCmd) }

    // ponytail: 5 min poll; Anthropic's usage endpoint rate-limits faster polling.
    Timer { interval: 5 * 60 * 1000; running: true; repeat: true; triggeredOnStart: true; onTriggered: root.refresh() }

    preferredRepresentation: compactRepresentation
    compactRepresentation: MouseArea {
        id: compact
        Layout.minimumWidth: row.implicitWidth
        Layout.preferredWidth: row.implicitWidth
        hoverEnabled: true
        // Click pins the same popup open (near-solid); click again to close.
        onClicked: { root.pinned = !root.pinned; hover.visible = root.pinned || containsMouse; if (root.pinned) root.refresh() }
        onContainsMouseChanged: hoverDelay.restart()

        // Our own hover popup instead of Plasma's tooltip, whose frame the
        // theme draws opaque. Hover and click show this one popup.
        Timer {
            id: hoverDelay
            interval: compact.containsMouse ? 400 : 100
            onTriggered: hover.visible = root.pinned || compact.containsMouse
        }
        PlasmaCore.Dialog {
            id: hover
            visualParent: compact
            location: Plasmoid.location
            type: PlasmaCore.Dialog.Tooltip
            flags: Qt.WindowDoesNotAcceptFocus | Qt.WindowTransparentForInput
            backgroundHints: PlasmaCore.Dialog.NoBackground
            mainItem: Rectangle {
                width: hoverGrid.implicitWidth
                height: hoverGrid.implicitHeight
                radius: Kirigami.Units.cornerRadius * 2
                color: Qt.alpha(Kirigami.Theme.backgroundColor, root.pinned ? root.clickOpacity : root.hoverOpacity)
                border.color: Qt.alpha(Kirigami.Theme.textColor, 0.15)
                DetailGrid { id: hoverGrid; host: root; anchors.fill: parent; outlined: true }
            }
        }
        Row {
            id: row
            anchors.centerIn: parent
            spacing: Kirigami.Units.smallSpacing
            Repeater {
                model: root.providers
                UsageRing {
                    required property var modelData
                    height: Math.max(16, Math.min(compact.height, Kirigami.Units.iconSizes.medium) - 2)
                    width: height
                    lineWidth: Math.max(2, height / 10)
                    fontScale: 0.46
                    percent: root.pct(modelData.key, "session")
                    ringColor: root.ringColor(modelData, modelData.key)
                    centerText: root.win(modelData.key, "session") ? "" : "–"
                }
            }
        }
    }

    // Calibration knob: hover background opacity (0 = clear, 1 = solid).
    readonly property real hoverOpacity: 0.68
    readonly property real clickOpacity: 0.99
    property bool pinned: false
    // Empty texts switch Plasma's own tooltip off; the hover Dialog replaces it.
    toolTipMainText: ""
    toolTipSubText: ""
    fullRepresentation: DetailGrid { host: root }
}
