import QtQuick
import QtQuick.Templates as T

T.Button {
    id: root
    implicitWidth: label.implicitWidth + 30
    padding: 4
    implicitHeight: 38
    hoverEnabled: true
    background: Rectangle {
        radius: height / 2
        color: root.checked ? "#2a5fd6" : root.down ? "#50ffffff" : root.hovered ? "#38ffffff" : "#24ffffff"
        border.width: root.visualFocus ? 2 : 0
        border.color: "#8fb2ff"
        opacity: root.enabled ? 1 : 0.4
        Behavior on color { ColorAnimation { duration: 120 } }
    }
    contentItem: Label {
        id: label
        text: root.text
        font.pixelSize: 14
        font.weight: Font.Medium
        horizontalAlignment: Text.AlignHCenter
        verticalAlignment: Text.AlignVCenter
        elide: Text.ElideRight
    }
}
