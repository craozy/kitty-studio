import QtQuick
import QtQuick.Templates as T

// Labelled switch. It shows `on`, which comes from the program, and only
// asks for a change through `asked`.
T.AbstractButton {
    id: root
    property bool on: false
    property string note: ""
    signal asked(bool value)

    width: parent ? parent.width : implicitWidth
    implicitHeight: 38
    onClicked: asked(!on)
    contentItem: Item {
        Column {
            anchors.verticalCenter: parent.verticalCenter
            width: parent.width - 54
            Label { width: parent.width; text: root.text; elide: Text.ElideRight }
            Label { width: parent.width; text: root.note; dim: true; visible: text !== ""; elide: Text.ElideRight }
        }
        Rectangle {
            anchors.right: parent.right
            anchors.verticalCenter: parent.verticalCenter
            width: 42; height: 24; radius: 12
            color: root.on ? "#3d7bff" : "#4a5168"
            border.width: root.visualFocus ? 2 : 0
            border.color: "#ffffff"
            Behavior on color { ColorAnimation { duration: 140 } }
            Rectangle {
                x: root.on ? 21 : 3
                y: 3
                width: 18; height: 18; radius: 9
                Behavior on x { NumberAnimation { duration: 140; easing.type: Easing.OutCubic } }
            }
        }
    }
}
