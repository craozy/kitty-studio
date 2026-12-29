import QtQuick
import QtQuick.Window
import QtQuick.Dialogs
import QtMultimedia
import KittyLive

// Desktop window of kitty-studio. All the work happens in the Blood program
// that opened it: this polls its state, shows its video and sends requests.
Window {
    id: win
    width: 1360
    height: 860
    minimumWidth: 860
    minimumHeight: 480
    visible: true
    title: "kitty-studio"
    onClosing: Qt.quit()
    color: "#1b2136"

    readonly property string server: "http://127.0.0.1:" + (Qt.application.arguments[Qt.application.arguments.length - 1])
    property var s: ({ devices: [], scripts: [], lines: [], presets: [], ranges: [], microphones: [], microphone: "", picture: {}, feedId: 0, feedFile: "", feedError: "" })
    property bool ready: false
    property bool panels: true
    property bool frozen: true

    function call(method, params, done) {
        const x = new XMLHttpRequest()
        x.onreadystatechange = () => {
            if (x.readyState !== XMLHttpRequest.DONE) return
            let r = null
            try { r = JSON.parse(x.responseText) } catch (e) {}
            if (r && r.error) toast.show(explain(r.error.message))
            if (done) done(r && r.result ? r.result : null)
        }
        x.open("POST", server + "/rpc")
        x.send(JSON.stringify({ jsonrpc: "2.0", id: 1, method: method, params: params || {} }))
    }
    function explain(m) {
        const known = { storage_full: I18n.t("Disk space is running low"), invalid_value: I18n.t("Invalid value"), already_recording: I18n.t("Already recording"), not_recording: I18n.t("There is no recording in progress") }
        return known[m] || m
    }
    function range(name) {
        for (const r of s.ranges) if (r.name === name) return r
        return null
    }
    function microphoneChoices(list, chosen) {
        const all = [{ id: "", name: I18n.t("No sound") }, { id: "default", name: I18n.t("System default") }].concat(list)
        // Keeps showing a saved microphone that is not plugged in now.
        if (!all.some((m) => m.id === chosen)) all.push({ id: chosen, name: chosen + I18n.t(" (disconnected)") })
        return all
    }
    function two(n) { return String(n).padStart(2, "0") }
    function clock(t) { return (t >= 3600 ? Math.floor(t / 3600) + ":" : "") + two(Math.floor(t / 60) % 60) + ":" + two(t % 60) }
    function size(b) { return b >= 1e9 ? (b / 1e9).toFixed(1) + " GB" : Math.round(b / 1e6) + " MB" }
    function record() { call("setIsRecording", { isRecording: !s.recording }) }
    function photo() { flash.restart(); call("takeSnapshot", {}) }
    function toggleVoice() { call("prompter.toggleVoiceSync") }
    function edit(id) {
        if (id === "") { editor.open("", "", ""); return }
        call("scripts.text", { id: id }, (r) => { if (r) editor.open(id, r.name, r.text) })
    }

    // --- program state
    property bool waiting: false
    property int misses: 0
    Timer {
        interval: 150
        running: true
        repeat: true
        triggeredOnStart: true
        onTriggered: {
            if (win.waiting && ++win.misses < 40) return
            win.waiting = true
            win.misses = 0
            win.call("gui.state", {}, (r) => {
                win.waiting = false
                if (!r) return
                const last = win.s.lastItem
                const lastError = win.s.recordError
                win.s = r
                I18n.chosen = r.language
                if (win.ready && r.lastItem !== last && r.lastItem !== "") toast.show(I18n.t("Saved: ") + r.lastItem)
                if (r.recordError && r.recordError !== lastError) toast.show(I18n.t("The recording stopped: ") + r.recordError)
                win.ready = true
            })
        }
    }

    // --- video
    // Keeps the last picture on screen while the camera changes hands.
    VideoOutput {
        id: video
        anchors.fill: parent
        fillMode: VideoOutput.PreserveAspectCrop
    }
    LiveView {
        file: win.s.feedFile
        videoSink: video.videoSink
        maxWidth: Math.ceil(win.width * Screen.devicePixelRatio)
        onFrameShown: { win.frozen = false; silence.restart() }
    }
    Timer { id: silence; interval: 6000; onTriggered: win.frozen = true }
    Column {
        anchors.centerIn: parent
        visible: win.frozen
        spacing: 6
        Label { anchors.horizontalCenter: parent.horizontalCenter; font.pixelSize: 22; font.weight: Font.DemiBold; text: win.s.feedError !== "" ? I18n.t("The camera cannot be shown") : I18n.t("Opening the camera") }
        Label { anchors.horizontalCenter: parent.horizontalCenter; dim: true; text: win.s.feedError; visible: text !== "" }
    }
    Rectangle {
        id: white
        anchors.fill: parent
        opacity: 0
        NumberAnimation on opacity { id: flash; running: false; from: 0.7; to: 0; duration: 260 }
    }
    MouseArea { anchors.fill: parent; onDoubleClicked: win.panels = !win.panels; onClicked: keys.forceActiveFocus() }

    // --- keyboard
    Item {
        id: keys
        focus: true
        Keys.onPressed: (e) => {
            if (editor.visible || e.isAutoRepeat && e.key !== Qt.Key_Up && e.key !== Qt.Key_Down) return
            switch (e.key) {
            case Qt.Key_R: win.record(); break
            case Qt.Key_F: win.photo(); break
            case Qt.Key_V: win.toggleVoice(); break
            case Qt.Key_H: win.panels = !win.panels; break
            case Qt.Key_Down: win.call("prompter.jumpToNextParagraph"); break
            case Qt.Key_Up: win.call("prompter.jumpToPreviousParagraph"); break
            case Qt.Key_F11: win.visibility = win.visibility === Window.FullScreen ? Window.Windowed : Window.FullScreen; break
            default: return
            }
            e.accepted = true
        }
    }

    // --- panels
    Item {
        anchors { fill: parent; margins: 20 }
        opacity: win.panels ? 1 : 0
        visible: opacity > 0
        Behavior on opacity { NumberAnimation { duration: 160 } }

        Panel {
            width: 250
            padding: 14
            maxHeight: parent.height - voice.height - 14
            spacing: 4
            Item {
                width: parent.width
                height: 34
                Label { anchors.verticalCenter: parent.verticalCenter; text: "kitty-studio"; font.pixelSize: 18; font.weight: Font.DemiBold; leftPadding: 8 }
                Pill {
                    // Names the language it changes to, in that language.
                    readonly property string other: I18n.spanish ? "en" : "es"
                    anchors { right: parent.right; verticalCenter: parent.verticalCenter }
                    implicitHeight: 28
                    implicitWidth: 44
                    text: other.toUpperCase()
                    Accessible.name: other === "en" ? "English" : "Español"
                    onClicked: win.call("settings.setLanguage", { language: other })
                }
            }
            Repeater {
                model: win.s.devices
                Choice { text: modelData.name; note: modelData.note; current: modelData.id === win.s.device; onClicked: win.call("gui.selectDevice", { id: modelData.id }) }
            }
            Label { text: I18n.t("Scripts"); dim: true; leftPadding: 8; topPadding: 10 }
            ListView {
                width: parent.width
                height: contentHeight
                interactive: false
                model: win.s.scripts
                delegate: Choice { text: modelData.name; current: modelData.id === win.s.script; onClicked: win.call("scripts.open", { id: modelData.id }) }
            }
            Row {
                topPadding: 6
                spacing: 8
                Pill { text: I18n.t("New"); onClicked: win.edit("") }
                Pill { text: I18n.t("Edit"); enabled: win.s.script !== "" && win.s.script !== undefined; onClicked: win.edit(win.s.script) }
            }
        }

        Panel {
            anchors.right: parent.right
            width: 310
            maxHeight: parent.height - pill.height - 14
            visible: win.ready && win.s.connected
            spacing: 9
            Label { text: I18n.t("Picture settings"); font.pixelSize: 18; font.weight: Font.DemiBold }
            Repeater {
                model: [
                    { key: "zoom", control: "zoom_absolute", label: I18n.t("Zoom"), suffix: " %" },
                    { key: "brightness", control: "brightness", label: I18n.t("Brightness"), suffix: "" },
                    { key: "contrast", control: "contrast", label: I18n.t("Contrast"), suffix: "" },
                    { key: "saturation", control: "saturation", label: I18n.t("Saturation"), suffix: "" },
                    { key: "sharpness", control: "sharpness", label: I18n.t("Sharpness"), suffix: "" }
                ]
                Adjust {
                    readonly property var limits: win.range(modelData.control)
                    visible: limits !== null
                    text: modelData.label
                    suffix: modelData.suffix
                    from: limits ? limits.min : 0
                    to: limits ? limits.max : 100
                    value: win.s.picture[modelData.key] || 0
                    onAsked: (v) => modelData.key === "zoom" ? win.call("camera.setFraming", { zoom: v }) : win.call("camera.setPicture", { name: modelData.key, value: v })
                }
            }
            Toggle { text: I18n.t("Lock exposure"); on: win.s.picture.exposureLocked === true; onAsked: (v) => win.call("camera.setLock", { name: "exposure", locked: v }) }
            Toggle { text: I18n.t("Lock white balance"); on: win.s.picture.whiteBalanceLocked === true; onAsked: (v) => win.call("camera.setLock", { name: "whiteBalance", locked: v }) }
            Label { text: I18n.t("Background"); dim: true; visible: win.s.effects === true }
            Row {
                spacing: 6
                visible: win.s.effects === true
                Repeater {
                    model: [{ id: "none", name: I18n.t("Normal") }, { id: "blur", name: I18n.t("Blur") }, { id: "image", name: I18n.t("Picture") }]
                    Pill {
                        width: 87
                        text: modelData.name
                        checked: win.s.effect === modelData.id
                        onClicked: modelData.id === "image" && !win.s.backgroundImage ? picture.open() : win.call("background.set", { effect: modelData.id })
                    }
                }
            }
            Adjust { visible: win.s.effects === true && win.s.effect === "blur"; text: I18n.t("Strength"); suffix: " %"; value: win.s.blur || 0; onAsked: (v) => win.call("background.set", { strength: v }) }
            Pill { visible: win.s.effects === true && win.s.effect === "image"; text: I18n.t("Change picture"); onClicked: picture.open() }
            Label { text: I18n.t("Framings"); dim: true }
            Flow {
                width: parent.width
                spacing: 8
                Repeater {
                    model: win.s.presets
                    Pill {
                        text: modelData.name
                        checked: modelData.zoom === win.s.picture.zoom && modelData.pan === win.s.picture.pan && modelData.tilt === win.s.picture.tilt
                        onClicked: win.call("camera.applyFramingPreset", { name: modelData.name })
                    }
                }
                Pill { text: I18n.t("Save framing"); onClicked: win.call("camera.saveFramingPreset", { name: I18n.t("Framing ") + (win.s.presets.length + 1) }) }
            }
            Label { text: win.s.recording ? I18n.t("Resolution (after recording)") : I18n.t("Resolution"); dim: true }
            Row {
                spacing: 6
                Repeater {
                    model: ["720p", "1080p", "1440p", "2160p"]
                    Pill { text: modelData === "2160p" ? "4K" : modelData; width: 64; enabled: !win.s.recording; checked: win.s.resolution === modelData; onClicked: win.call("settings.setMaxResolution", { resolution: modelData }) }
                }
            }
            Label { text: win.s.recording ? I18n.t("Microphone (after recording)") : I18n.t("Microphone"); dim: true }
            Picker {
                enabled: !win.s.recording
                current: win.s.microphone
                choices: win.microphoneChoices(win.s.microphones, win.s.microphone)
                onAsked: (id) => win.call("settings.setMicrophone", { id: id })
            }
        }

        Panel {
            id: voice
            anchors { bottom: parent.bottom; left: parent.left }
            width: Math.min(520, parent.width - pill.width - 20)
            spacing: 6
            Toggle {
                text: "Voice Sync"
                note: win.s.voiceError ? win.s.voiceError : win.s.voiceStatus === "loading" ? I18n.t("Loading the speech model") : win.s.voice ? (win.s.heard || I18n.t("Listening")) : I18n.t("Follows your reading with the microphone")
                implicitHeight: 44
                on: win.s.voice === true
                onAsked: win.toggleVoice()
            }
            ListView {
                id: lines
                width: parent.width
                // Short windows keep only the current line in view.
                height: win.height < 700 ? 56 : 132
                clip: true
                spacing: 6
                model: win.s.lines
                currentIndex: win.s.line || 0
                highlightRangeMode: ListView.ApplyRange
                preferredHighlightBegin: 0
                preferredHighlightEnd: Math.min(70, height)
                highlightMoveDuration: 260
                delegate: Label {
                    width: lines.width
                    wrapMode: Text.Wrap
                    text: modelData
                    font.pixelSize: index === lines.currentIndex ? 19 : 16
                    font.weight: index === lines.currentIndex ? Font.DemiBold : Font.Normal
                    color: index === lines.currentIndex ? "#ffffff" : index < lines.currentIndex ? "#8f9ab5" : "#d3d9e8"
                    TapHandler { onTapped: win.call("prompter.jumpTo", { block: index }) }
                }
            }
        }

        Panel {
            id: pill
            anchors { bottom: parent.bottom; right: parent.right }
            width: controls.implicitWidth + 38
            radius: 40
            padding: 12
            Row {
                id: controls
                spacing: 18
                RecordButton { recording: win.s.recording === true; enabled: win.ready && win.s.connected; onClicked: win.record() }
                Column {
                    anchors.verticalCenter: parent.verticalCenter
                    width: 118
                    Label { text: win.clock(win.s.recording ? win.s.seconds : 0); font.pixelSize: 24; font.weight: Font.DemiBold; font.features: { "tnum": 1 } }
                    Label { dim: true; text: win.s.recording ? I18n.t("Recording, ") + win.size(win.s.bytes) : win.size((win.s.freeMb || 0) * 1048576) + I18n.t(" free") }
                }
                Pill { anchors.verticalCenter: parent.verticalCenter; implicitHeight: 44; text: I18n.t("Photo"); enabled: win.ready && win.s.connected; onClicked: win.photo() }
            }
        }
    }

    // With the panels hidden a recording must still be obvious.
    Rectangle {
        anchors { top: parent.top; right: parent.right; margins: 20 }
        visible: !win.panels && win.s.recording === true
        width: 92; height: 34; radius: 17
        color: "#e0121624"
        Rectangle { x: 13; anchors.verticalCenter: parent.verticalCenter; width: 10; height: 10; radius: 5; color: "#ff4b55" }
        Label { x: 31; anchors.verticalCenter: parent.verticalCenter; font.pixelSize: 14; text: win.clock(win.s.seconds || 0) }
    }

    Rectangle {
        id: toast
        function show(t) { message.text = t; opacity = 1; gone.restart() }
        anchors { horizontalCenter: parent.horizontalCenter; top: parent.top; topMargin: 24 }
        width: Math.min(message.implicitWidth + 36, win.width - 80)
        height: 42
        radius: 21
        color: "#f0121624"
        border.color: "#40ffffff"
        opacity: 0
        visible: opacity > 0
        Behavior on opacity { NumberAnimation { duration: 160 } }
        Label { id: message; anchors.centerIn: parent; width: Math.min(implicitWidth, win.width - 116); elide: Text.ElideMiddle }
        Timer { id: gone; interval: 3500; onTriggered: toast.opacity = 0 }
    }

    FileDialog {
        id: picture
        title: I18n.t("Background picture")
        nameFilters: [I18n.t("Pictures") + " (*.jpg *.jpeg *.png *.webp *.bmp *.avif)"]
        onAccepted: win.call("background.set", { effect: "image", image: decodeURIComponent(selectedFile.toString().replace(/^file:\/\//, "")) })
    }

    ScriptEditor {
        id: editor
        anchors.fill: parent
        onSaved: (id, name, text) => win.call("scripts.save", { id: id, name: name, text: text }, (r) => { if (r) { editor.close(); keys.forceActiveFocus(); toast.show(I18n.t("Script saved")) } })
    }
}
