import QtQuick
import QtQuick.Templates as T

T.AbstractButton {
    id: root
    property bool recording: false
    implicitWidth: 56
    implicitHeight: 56
    opacity: enabled ? 1 : 0.4
    Accessible.name: recording ? I18n.t("Stop") : I18n.t("Record")
    background: Rectangle {
        radius: 28
        color: "transparent"
        border.width: 3
        border.color: root.visualFocus ? "#8fb2ff" : "#ffffff"
    }
    contentItem: Item {
        Rectangle {
            anchors.centerIn: parent
            width: root.recording ? 22 : root.down ? 38 : 42
            height: width
            radius: root.recording ? 5 : width / 2
            color: "#ff4b55"
            Behavior on width { NumberAnimation { duration: 160; easing.type: Easing.OutCubic } }
            Behavior on radius { NumberAnimation { duration: 160 } }
        }
    }
}
