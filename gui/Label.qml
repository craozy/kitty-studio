import QtQuick

Text {
    property bool dim: false
    color: dim ? "#c3cbde" : "#ffffff"
    font.family: "Inter"
    font.pixelSize: dim ? 13 : 15
    textFormat: Text.PlainText
}
