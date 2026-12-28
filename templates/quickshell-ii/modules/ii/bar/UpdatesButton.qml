import qs.modules.common
import qs.modules.common.widgets
import qs.services
import QtQuick
import QtQuick.Layouts

/*
 * Pending system updates: icon + count, hidden when there is nothing to do. Hover: what they are. Click: update (in a terminal).
 * Right-click: check again.
 */
RippleButton {
    id: root
    readonly property bool restartOnly: Updates.count === 0
    readonly property bool containsMouse: hovered // for StyledPopup
    readonly property color colText: Updates.bootUnsafe ? Appearance.colors.colError : Appearance.colors.colOnLayer2

    visible: Updates.count > 0 || Updates.restart !== "" || Updates.bootUnsafe
    implicitHeight: 26
    implicitWidth: Math.max(26, row.implicitWidth + 12)
    buttonRadius: Appearance.rounding.full

    releaseAction: () => {
        if (!root.restartOnly) Updates.run();
    }
    altAction: () => Updates.refresh()

    contentItem: Item {
        Row {
            id: row
            anchors.centerIn: parent
            spacing: 3

            MaterialSymbol {
                anchors.verticalCenter: parent.verticalCenter
                text: Updates.bootUnsafe ? "warning" : root.restartOnly ? "restart_alt" : "system_update_alt"
                iconSize: Appearance.font.pixelSize.large
                color: root.colText
            }
            StyledText {
                anchors.verticalCenter: parent.verticalCenter
                visible: !root.restartOnly
                text: Updates.count
                font.pixelSize: Appearance.font.pixelSize.small
                color: root.colText
            }
        }
    }

    UpdatesPopup {
        hoverTarget: root
    }
}
