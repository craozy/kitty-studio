import QtQuick
import QtQuick.Templates as T

// Drop-down of { id, name } choices. It shows `current`, which comes from the
// program, and only asks for a change through `asked`.
T.AbstractButton {
    id: root
    property var choices: []
    property string current: ""
    signal asked(string id)

    // The list is rebuilt on every poll; replace the model only on a change so
    // that an open menu keeps its place.
    property string key: JSON.stringify(choices)
    property var stable: []
    onKeyChanged: stable = choices
    Component.onCompleted: stable = choices

    width: parent ? parent.width : 200
    implicitHeight: 40
    hoverEnabled: true
    opacity: enabled ? 1 : 0.5
    text: { for (const c of stable) if (c.id === current) return c.name; return "" }
    Accessible.role: Accessible.ComboBox
    onClicked: menu.visible ? menu.close() : menu.open()
    onEnabledChanged: if (!enabled) menu.close()

    background: Rectangle {
        radius: 20
        color: root.hovered || menu.visible ? "#38ffffff" : "#24ffffff"
        border.width: root.visualFocus ? 2 : 0
        border.color: "#8fb2ff"
    }
    contentItem: Item {
        Label { x: 15; width: parent.width - 46; anchors.verticalCenter: parent.verticalCenter; text: root.text; font.pixelSize: 14; elide: Text.ElideRight }
        Canvas {
            anchors { right: parent.right; rightMargin: 15; verticalCenter: parent.verticalCenter }
            width: 12; height: 8
            onPaint: { const c = getContext("2d"); c.strokeStyle = "#ffffff"; c.lineWidth = 2; c.lineCap = "round"; c.moveTo(1.5, 1.5); c.lineTo(6, 6); c.lineTo(10.5, 1.5); c.stroke() }
        }
    }

    T.Popup {
        id: menu
        // Opens upwards when there is no room below.
        property real below: 0
        onAboutToShow: below = root.Window.height - root.mapToItem(null, 0, root.height).y
        y: below < height + 10 ? -height - 6 : root.height + 6
        width: root.width
        height: Math.min(list.contentHeight + 12, 280)
        padding: 6
        closePolicy: T.Popup.CloseOnEscape | T.Popup.CloseOnPressOutsideParent
        background: Rectangle { radius: 14; color: "#fa1a2033"; border.color: "#40ffffff" }
        contentItem: ListView {
            id: list
            clip: true
            model: root.stable
            boundsBehavior: Flickable.StopAtBounds
            delegate: Choice {
                width: list.width
                text: modelData.name
                current: modelData.id === root.current
                onClicked: { root.asked(modelData.id); menu.close() }
            }
        }
    }
}
