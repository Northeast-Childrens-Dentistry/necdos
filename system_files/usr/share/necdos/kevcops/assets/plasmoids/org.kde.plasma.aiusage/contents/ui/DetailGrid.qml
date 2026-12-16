import QtQuick
import QtQuick.Layouts
import org.kde.plasma.components as PlasmaComponents
import org.kde.kirigami as Kirigami

// The big-meter table, shared by the hover tooltip and the click popup so the
// two are identical. The grid is centred in whatever space its host gives it.
Item {
    id: detail
    required property var host   // the PlasmoidItem: providers, pct(), win(), resetText()
    property bool outlined: false   // text outline, for the see-through hover popup

    readonly property int ringSize: Kirigami.Units.iconSizes.huge
    readonly property int colWidth: Kirigami.Units.gridUnit * 9
    readonly property int pad: Kirigami.Units.largeSpacing

    implicitWidth: grid.implicitWidth + pad * 2
    implicitHeight: grid.implicitHeight + pad * 2
    Layout.minimumWidth: implicitWidth
    Layout.minimumHeight: implicitHeight
    Layout.preferredWidth: implicitWidth
    Layout.preferredHeight: implicitHeight

    GridLayout {
        id: grid
        anchors.centerIn: parent
        columns: 3
        columnSpacing: Kirigami.Units.largeSpacing
        rowSpacing: 0

        // Header row
        Item { Layout.preferredWidth: Kirigami.Units.iconSizes.large; Layout.preferredHeight: 1 }
        Repeater {
            model: ["5 hour", "Week"]
            PlasmaComponents.Label {
                required property string modelData
                Layout.preferredWidth: detail.colWidth
                Layout.bottomMargin: Kirigami.Units.smallSpacing
                horizontalAlignment: Text.AlignHCenter
                text: modelData
                font.bold: true
                style: detail.outlined ? Text.Outline : Text.Normal
                styleColor: Kirigami.Theme.backgroundColor
            }
        }

        // Per provider: a meter row (logo centred on the rings), then a reset row.
        Repeater {
            model: detail.host.providers.length * 6
            delegate: Loader {
                required property int index
                readonly property int prov: Math.floor(index / 6)
                readonly property var p: detail.host.providers[prov]
                readonly property int cell: index % 6          // 0 logo, 1-2 rings, 3 blank, 4-5 resets
                readonly property string w: (cell % 3) === 2 ? "week" : "session"
                Layout.row: 1 + prov * 2 + (cell >= 3 ? 1 : 0)
                Layout.column: cell % 3
                Layout.alignment: Qt.AlignHCenter | Qt.AlignVCenter
                Layout.preferredWidth: cell % 3 === 0 ? Kirigami.Units.iconSizes.large : detail.colWidth
                Layout.bottomMargin: cell >= 3 && prov < detail.host.providers.length - 1 ? Kirigami.Units.largeSpacing : 0
                sourceComponent: cell === 0 ? logo : cell === 3 ? null : cell < 3 ? ring : reset
            }
        }
    }

    Component {
        id: logo
        Kirigami.Icon {
            implicitWidth: Kirigami.Units.iconSizes.large
            implicitHeight: implicitWidth
            source: Qt.resolvedUrl(parent.p.logo)
            isMask: parent.p.mask
            color: Kirigami.Theme.textColor
        }
    }
    Component {
        id: ring
        Item {
            implicitWidth: detail.colWidth
            implicitHeight: detail.ringSize
            UsageRing {
                anchors.centerIn: parent
                width: detail.ringSize; height: width
                lineWidth: 6
                showPercentSign: true
                outlined: detail.outlined
                fontScale: 0.27
                percent: detail.host.pct(parent.parent.p.key, parent.parent.w)
                ringColor: percent >= 90 ? Kirigami.Theme.negativeTextColor : parent.parent.p.color
                centerText: detail.host.win(parent.parent.p.key, parent.parent.w) ? "" : "–"
            }
        }
    }
    Component {
        id: reset
        PlasmaComponents.Label {
            horizontalAlignment: Text.AlignHCenter
            topPadding: 2
            text: detail.host.resetText(parent.p.key, parent.w)
            opacity: detail.outlined ? 0.9 : 0.7
            font: Kirigami.Theme.smallFont
            style: detail.outlined ? Text.Outline : Text.Normal
            styleColor: Kirigami.Theme.backgroundColor
            elide: Text.ElideRight
        }
    }
}
