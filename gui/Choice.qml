import QtQuick
import QtQuick.Templates as T

// One row of a list, highlighted when it is the current one.
T.AbstractButton {
    id: root
    property string note: ""
    property bool current: false
    width: parent ? parent.width : 200
    implicitHeight: note === "" ? 38 : 50
    hoverEnabled: true
    background: Rectangle {
        radius: 11
        color: root.current ? "#24ffffff" : root.hovered ? "#14ffffff" : "transparent"
        border.width: root.visualFocus ? 2 : 0
        border.color: "#8fb2ff"
    }
    contentItem: Item {
        Column {
            x: 10
            width: parent.width - 20
            anchors.verticalCenter: parent.verticalCenter
            Label { width: parent.width; text: root.text; elide: Text.ElideRight; font.weight: root.current ? Font.Medium : Font.Normal }
            Label { width: parent.width; text: root.note; dim: true; visible: text !== ""; elide: Text.ElideRight }
        }
    }
}
