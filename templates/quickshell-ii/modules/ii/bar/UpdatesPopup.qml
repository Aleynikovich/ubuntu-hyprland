import qs.modules.common
import qs.modules.common.widgets
import qs.services
import QtQuick
import QtQuick.Layouts

StyledPopup {
    id: root
    readonly property var info: Updates.info

    ColumnLayout {
        anchors.centerIn: parent
        spacing: 4

        StyledPopupHeaderRow {
            icon: "system_update_alt"
            label: Updates.count === 1 ? "1 update available" : Updates.count > 1 ? `${Updates.count} updates available` : "Up to date"
        }

        StyledPopupValueRow {
            visible: Updates.bootUnsafe
            icon: "warning"
            label: "Do not restart: the last update's boot check failed"
            value: ""
        }
        StyledPopupValueRow {
            visible: Updates.restart !== "" && !Updates.bootUnsafe
            icon: "restart_alt"
            label: "Restart to load:"
            value: Updates.restart
        }
        StyledPopupValueRow {
            visible: (root.info.kernel ?? "") !== ""
            icon: "memory"
            label: "Kernel:"
            value: root.info.kernel ?? ""
        }
        StyledPopupValueRow {
            visible: (root.info.nvidia ?? "") !== ""
            icon: "developer_board"
            label: "NVIDIA driver:"
            value: root.info.nvidia ?? ""
        }
        Repeater {
            model: (root.info.apps ?? []).slice(0, 8)
            delegate: StyledPopupValueRow {
                required property var modelData
                icon: "apps"
                label: modelData.name + ":"
                value: modelData.version
            }
        }
        StyledPopupValueRow {
            visible: (root.info.apps ?? []).length > 8
            icon: "apps"
            label: "More apps:"
            value: `${(root.info.apps ?? []).length - 8}`
        }
        StyledPopupValueRow {
            visible: (root.info.ros ?? 0) > 0
            icon: "smart_toy"
            label: "ROS packages:"
            value: `${root.info.ros ?? 0}`
        }
        StyledPopupValueRow {
            visible: (root.info.other ?? 0) > 0
            icon: "package_2"
            label: "Ubuntu packages:"
            value: `${root.info.other ?? 0}`
        }
        StyledPopupValueRow {
            visible: (root.info.security ?? 0) > 0
            icon: "security"
            label: "Security updates among them:"
            value: `${root.info.security ?? 0}`
        }
        Repeater {
            model: root.info.removals ?? []
            delegate: StyledPopupValueRow {
                required property string modelData
                icon: "delete"
                label: "Removes:"
                value: modelData
            }
        }
        StyledText {
            Layout.topMargin: 4
            font.pixelSize: Appearance.font.pixelSize.smaller
            color: Appearance.colors.colSubtext
            text: Updates.checking ? "Checking..." : Updates.count > 0 ? "Click: update   Right-click: check again" : "Right-click: check again"
        }
    }
}
