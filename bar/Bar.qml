import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Wayland
import qs
import qs.services

// One bar window per screen. The window itself is transparent: only the
// floating pills are visible, so the desktop shows through the gaps.
PanelWindow {
    id: bar

    required property var modelData
    screen: modelData

    anchors {
        top: true
        left: true
        right: true
    }

    implicitHeight: Theme.barHeight + Theme.barMargin * 2
    exclusiveZone: Theme.barHeight + Theme.barMargin
    color: "transparent"

    WlrLayershell.namespace: "bar"

    // left group
    RowLayout {
        anchors {
            left: parent.left
            leftMargin: Theme.barMargin
            verticalCenter: parent.verticalCenter
        }
        spacing: Theme.pillGap

        Workspaces {
            Layout.alignment: Qt.AlignVCenter
            hostScreen: bar.screen
        }

        ActiveWindow {
            Layout.alignment: Qt.AlignVCenter
            hostScreen: bar.screen
        }
    }

    // centre group: the split clock + player pill
    RowLayout {
        anchors {
            horizontalCenter: parent.horizontalCenter
            verticalCenter: parent.verticalCenter
        }
        spacing: Theme.pillGap

        ClockMedia {
            Layout.alignment: Qt.AlignVCenter
            onClockClicked: Popups.toggle("calendar")
            onMediaClicked: Popups.toggle("media")
        }
    }

    // right group: recording indicator, tray, volume, hub button
    RowLayout {
        anchors {
            right: parent.right
            rightMargin: Theme.barMargin
            verticalCenter: parent.verticalCenter
        }
        spacing: Theme.pillGap

        RecordingPill {
            Layout.alignment: Qt.AlignVCenter
        }

        Tray {
            Layout.alignment: Qt.AlignVCenter
            hostScreen: bar.screen
        }

        Volume {
            Layout.alignment: Qt.AlignVCenter
        }

        HubButton {
            Layout.alignment: Qt.AlignVCenter
        }
    }
}
