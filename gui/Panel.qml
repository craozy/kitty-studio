import QtQuick

// Floating glass panel. Children go in a column, which scrolls when it is
// taller than `maxHeight`.
Rectangle {
    id: root
    default property alias content: column.data
    property alias spacing: column.spacing
    property int padding: 18
    property real maxHeight: Infinity

    height: Math.max(0, Math.min(column.implicitHeight + padding * 2, maxHeight))
    radius: 18
    color: "#e0121624"
    border.color: "#24ffffff"

    // Clicks on a panel stay on it.
    MouseArea { anchors.fill: parent }

    Flickable {
        id: view
        anchors { fill: parent; topMargin: root.padding; bottomMargin: root.padding }
        contentHeight: column.implicitHeight
        interactive: contentHeight > height + 1
        boundsBehavior: Flickable.StopAtBounds
        clip: interactive

        Column {
            id: column
            x: root.padding
            width: root.width - root.padding * 2
            spacing: 12
        }
    }
    Rectangle {
        visible: view.interactive
        anchors.right: parent.right
        anchors.rightMargin: 5
        y: root.padding + view.visibleArea.yPosition * view.height
        width: 4
        height: view.visibleArea.heightRatio * view.height
        radius: 2
        color: "#66ffffff"
    }
}
