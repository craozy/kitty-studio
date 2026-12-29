import QtQuick
import QtQuick.Controls.Basic as C

// Full-window editor for one script in Markdown.
Rectangle {
    id: root
    property string scriptId: ""
    property bool dirty: false
    signal saved(string id, string name, string text)

    visible: false
    color: "#d90a0d18"

    function open(id, name, text) {
        scriptId = id
        title.text = name
        body.text = text
        dirty = false
        visible = true
        if (id === "") title.forceActiveFocus(); else body.forceActiveFocus()
    }
    function close() { visible = false }
    function save() {
        if (title.text.trim() !== "") saved(scriptId, title.text, body.text)
    }

    MouseArea { anchors.fill: parent }
    Keys.onEscapePressed: if (!dirty) close()

    Panel {
        id: panel
        anchors.centerIn: parent
        width: Math.min(parent.width - 60, 760)

        C.TextField {
            id: title
            width: parent.width
            placeholderText: I18n.t("Script title")
            placeholderTextColor: "#a4aec6"
            color: "#ffffff"
            font { family: "Inter"; pixelSize: 20; weight: Font.DemiBold }
            background: Item {}
            onTextEdited: root.dirty = true
        }
        C.ScrollView {
            width: parent.width
            height: Math.max(160, root.height - 260)
            C.TextArea {
                id: body
                wrapMode: TextEdit.Wrap
                textFormat: TextEdit.PlainText
                placeholderText: I18n.t("One paragraph per line. Use # for headings.")
                placeholderTextColor: "#a4aec6"
                color: "#ffffff"
                selectionColor: "#2a5fd6"
                font { family: "Inter"; pixelSize: 17 }
                background: Rectangle { radius: 11; color: "#30000000" }
                onTextChanged: if (activeFocus) root.dirty = true
                Keys.onPressed: (e) => {
                    if (e.key === Qt.Key_S && (e.modifiers & Qt.ControlModifier)) { root.save(); e.accepted = true }
                }
            }
        }
        Row {
            spacing: 10
            Pill { text: I18n.t("Save"); checked: true; enabled: title.text.trim() !== ""; onClicked: root.save() }
            Pill { text: root.dirty ? I18n.t("Discard changes") : I18n.t("Close"); onClicked: root.close() }
        }
    }
}
