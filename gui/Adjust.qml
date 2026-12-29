import QtQuick
import QtQuick.Templates as T

// Labelled slider for a camera control. While dragged it leads and sends at
// most ten values a second; otherwise it follows the camera.
Item {
    id: root
    property string text
    property int value: 0
    property int from: 0
    property int to: 100
    property string suffix: ""
    property int sent: value
    signal asked(int value)

    width: parent ? parent.width : 200
    implicitHeight: 44

    onValueChanged: if (!slider.pressed && !hold.running) slider.value = value
    Component.onCompleted: slider.value = value
    onFromChanged: slider.value = value
    onToChanged: slider.value = value

    function send() {
        const v = Math.round(slider.value)
        if (v !== sent) { sent = v; asked(v) }
    }

    Label { text: root.text; font.pixelSize: 14 }
    Label { anchors.right: parent.right; dim: true; text: Math.round(slider.value) + root.suffix }

    T.Slider {
        id: slider
        y: 20
        width: parent.width
        height: 24
        from: root.from
        to: root.to
        stepSize: 1
        onMoved: { if (!throttle.running) { root.send(); throttle.start() } hold.restart() }
        onPressedChanged: if (!pressed) root.send()
        background: Rectangle {
            y: 10
            width: slider.width; height: 4; radius: 2
            color: "#4a5168"
            Rectangle { width: slider.visualPosition * parent.width; height: 4; radius: 2; color: "#3d7bff" }
        }
        handle: Rectangle {
            x: slider.visualPosition * (slider.width - width)
            y: 4
            width: 16; height: 16; radius: 8
            color: "#ffffff"
            border.width: slider.visualFocus ? 3 : 0
            border.color: "#8fb2ff"
        }
    }
    Timer { id: throttle; interval: 100; onTriggered: root.send() }
    // Gives the camera time to report the new value before following it again.
    Timer { id: hold; interval: 700; onTriggered: { slider.value = root.value; root.sent = root.value } }
}
