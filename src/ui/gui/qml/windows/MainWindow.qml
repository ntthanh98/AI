pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import QtQuick.Shapes
import QtQuick.Window
import "../components"

Window {
    id: root

    width: Math.min(450, Math.round(Screen.desktopAvailableHeight * 0.49))
    height: Math.round(width * 16 / 9)
    minimumWidth: miniMode ? miniWidth : 300
    minimumHeight: miniMode ? miniHeight : 530
    title: "Đào • XiaoZhi"
    color: "black"
    flags: Qt.Window | Qt.FramelessWindowHint
           | (miniMode && miniPinned ? Qt.WindowStaysOnTopHint : 0)
    visible: false

    readonly property string phase: mainModel ? mainModel.facePhase : "idle"
    readonly property bool autoMode: mainModel ? mainModel.autoMode : false
    readonly property var nativeAudio: mochiDesktop ? mochiDesktop.youtubeAudio : null
    readonly property string nativeTrack: nativeAudio ? nativeAudio.title : ""
    readonly property bool musicVisuals: nativeAudio ? nativeAudio.visualActive : false
    readonly property string serverTrack: mainModel ? mainModel.serverTrack : ""
    readonly property var updates: mainModel ? mainModel.updates : null
    readonly property bool updateAvailable: updates !== null && updates.hasUpdate
    readonly property string updatePrompt: updates !== null && updates.awaitingReply
        ? "Có bản cập nhật mới. Bấm mic rồi nói “cập nhật” hoặc “để sau”." : ""
    readonly property var reminders: mochiDesktop ? mochiDesktop.reminders : null
    signal settingsTabRequested(string section)
    signal settingsToggleRequested()
    signal settingsCloseRequested()
    property bool settingsOpen: false
    readonly property bool updateScreen: updates !== null && ["download", "ready", "restart"].includes(updates.stage)
    property bool showUpdateResult: updates !== null && updates.result !== ""
    property bool presentedDownload: false
    property bool miniMode: false
    property bool miniPinned: false
    readonly property int miniWidth: 254
    readonly property int miniHeight: 266
    property rect fullGeometry
    readonly property string talkLabel: phase === "offline" ? "Thử lại"
        : phase === "listening" && !autoMode ? "Gửi lời nói"
        : autoMode ? (mainModel.buttonText || "Bắt đầu") : "Bấm để nói"

    onUpdateScreenChanged: {
        if (updateScreen) {
            presentedDownload = true
            setMiniMode(false)
            settingsCloseRequested()
            updatePanel.close()
            if (visibility === Window.Minimized)
                showNormal()
            else if (!visible)
                show()
            raise()
        } else if (presentedDownload) {
            presentedDownload = false
            updatePanel.open()
        }
    }
    readonly property color cyan: "#65f6ff"
    readonly property color ink: "#10121e"

    onClosing: function(close) {
        close.accepted = false
        eventBridge.onQuitRequest()
    }

    function setMiniMode(enabled: bool) {
        if (enabled === miniMode || (enabled && updateScreen))
            return
        if (enabled) {
            fullGeometry = Qt.rect(x, y, width, height)
            const corner = mochiDesktop.miniWindowPosition(miniWidth, miniHeight)
            miniMode = true
            width = miniWidth
            height = miniHeight
            x = corner.x
            y = corner.y
        } else {
            miniMode = false
            width = fullGeometry.width
            height = fullGeometry.height
            x = fullGeometry.x
            y = fullGeometry.y
        }
    }

    function openReminders() {
        if (!reminders || updateScreen)
            return
        setMiniMode(false)
        settingsTabRequested("reminders")
    }

    function stopPlayback() {
        if (nativeTrack)
            nativeAudio.stop()
        else
            eventBridge.onAbort()
    }

    function talk() {
        if (!mainModel || !eventBridge || updateScreen)
            return
        if (updatePrompt && mochiDesktop)
            mochiDesktop.beginUpdateReply()
        if (autoMode) {
            eventBridge.onAutoStart()
        } else {
            mainModel.finish_recording()
            eventBridge.onManualToggle()
        }
    }

    component NeonButton: Button {
        id: control
        property color inkColor: "#10121e"
        property color labelColor: "#e5f9ff"
        property real cornerRadius: 16
        property bool borderless: false
        font.pixelSize: 13
        font.weight: Font.DemiBold
        background: Rectangle {
            visible: !control.borderless
            radius: control.cornerRadius
            color: control.down ? "#273045" : control.inkColor
            border.color: control.activeFocus || control.hovered || control.checked ? "#80edff" : "#40445d"
        }
        contentItem: Text {
            text: control.text
            color: control.labelColor
            font: control.font
            horizontalAlignment: Text.AlignHCenter
            verticalAlignment: Text.AlignVCenter
        }
    }

    MochiFace {
        id: mochiFace
        anchors.fill: parent
        phase: root.phase
        emotion: mainModel ? mainModel.faceEmotion : "neutral"
        singing: root.musicVisuals && root.phase === "idle"
        mouthLevel: singing ? root.nativeAudio.mouthLevel : (mainModel ? mainModel.mouthLevel : 0)
    }

    Item {
        anchors.top: parent.top
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.margins: 24
        height: 30
        visible: !root.miniMode

        DragHandler {
            target: null
            onActiveChanged: if (active) root.startSystemMove()
        }

        Text {
            anchors.left: parent.left
            anchors.verticalCenter: parent.verticalCenter
            text: root.updates ? "Đào · " + root.updates.version : "Đào"
            color: "#98abb9"
            font.pixelSize: 11
        }

        Row {
            anchors.right: parent.right
            spacing: 5
            NeonButton {
                objectName: "openMiniButton"
                width: 45; height: 28
                text: "Mini"
                Accessible.name: "Mở Đào Mini"
                enabled: !root.updateScreen
                onClicked: root.setMiniMode(true)
            }
            NeonButton {
                id: downloadButton
                objectName: "updateDownloadButton"
                width: 30; height: 28
                labelColor: root.updateAvailable || hovered || activeFocus ? root.cyan : "#d7eaf5"
                inkColor: root.updateAvailable ? "#123740" : root.ink
                Accessible.name: root.updateAvailable ? "Có bản cập nhật mới" : i18n.s["main.updates.title"]
                enabled: !root.updateScreen
                onClicked: updatePanel.open()

                contentItem: Item {
                    Shape {
                        anchors.centerIn: parent
                        width: 16
                        height: 16

                        ShapePath {
                            fillColor: "transparent"
                            strokeColor: downloadButton.labelColor
                            strokeWidth: 1.5
                            capStyle: ShapePath.RoundCap
                            joinStyle: ShapePath.RoundJoin
                            startX: 8; startY: 1.5
                            PathLine { x: 8; y: 10.5 }
                            PathMove { x: 4.5; y: 7 }
                            PathLine { x: 8; y: 10.5 }
                            PathLine { x: 11.5; y: 7 }
                            PathMove { x: 2; y: 11 }
                            PathLine { x: 2; y: 14 }
                            PathLine { x: 14; y: 14 }
                            PathLine { x: 14; y: 11 }
                        }
                    }
                }
            }
            NeonButton {
                width: 30; height: 28
                text: "−"
                Accessible.name: "Thu nhỏ"
                onClicked: root.showMinimized()
            }
            NeonButton {
                width: 30; height: 28
                text: "×"
                Accessible.name: "Đóng Đào"
                onClicked: eventBridge.onQuitRequest()
            }
        }
    }

    Text {
        anchors.top: parent.top
        anchors.topMargin: parent.height * 0.15
        anchors.horizontalCenter: parent.horizontalCenter
        visible: !root.miniMode
        text: root.phase === "thinking" ? "Đang suy nghĩ…"
             : root.phase === "offline" ? "Mất kết nối"
             : root.nativeAudio && root.nativeAudio.reconnecting ? root.nativeAudio.message
             : (root.nativeTrack || root.serverTrack) ? "Nhạc đang mở"
             : root.phase === "speaking" ? "Đang nói" : (mainModel ? mainModel.statusText : "")
        color: root.phase === "offline" ? "#ff9bcb" : root.cyan
        font.pixelSize: 14
        font.weight: Font.Medium
    }

    Canvas {
        id: musicWave
        objectName: "musicWave"
        anchors.horizontalCenter: parent.horizontalCenter
        width: root.miniMode ? 133 : root.width * 0.76
        height: root.miniMode ? 18 : 36
        y: root.miniMode ? 166 : Math.round(root.height * 0.66 - height / 2)
        visible: root.musicVisuals && !root.updateScreen

        readonly property var samples: root.nativeAudio ? root.nativeAudio.waveform : []

        onSamplesChanged: if (visible) requestPaint()
        onVisibleChanged: if (visible) requestPaint()
        onWidthChanged: if (visible) requestPaint()
        onHeightChanged: if (visible) requestPaint()

        onPaint: {
            const ctx = getContext("2d")
            ctx.clearRect(0, 0, width, height)
            const middle = height / 2
            const count = samples.length
            ctx.beginPath()
            ctx.strokeStyle = "#f7f7f7"
            ctx.lineWidth = root.miniMode ? 1.45 : 1.7
            ctx.lineJoin = "round"
            ctx.lineCap = "round"
            if (count < 2) {
                ctx.moveTo(2, middle)
                ctx.lineTo(width - 2, middle)
            } else {
                for (let i = 0; i < count; ++i) {
                    const x = 2 + i * (width - 4) / (count - 1)
                    const sample = samples[i]
                    const y = middle - sample * Math.abs(sample) * (middle - 4)
                    if (i === 0)
                        ctx.moveTo(x, y)
                    else
                        ctx.lineTo(x, y)
                }
            }
            ctx.stroke()
        }
    }

    ColumnLayout {
        anchors.horizontalCenter: parent.horizontalCenter
        anchors.bottom: parent.bottom
        anchors.bottomMargin: parent.height * 0.076
        width: parent.width * 0.78
        visible: !root.miniMode
        spacing: 8

        Text {
            Layout.fillWidth: true
            visible: text.length > 0
            text: root.updatePrompt
            textFormat: Text.PlainText
            horizontalAlignment: Text.AlignHCenter
            wrapMode: Text.Wrap
            color: root.cyan
            font.pixelSize: 13
        }

        Text {
            Layout.fillWidth: true
            visible: text.length > 0
            text: root.nativeTrack || root.serverTrack || (root.nativeAudio ? root.nativeAudio.message : "") || (mainModel ? mainModel.ttsText : "")
            textFormat: Text.PlainText
            color: "#dbd9e9"
            horizontalAlignment: Text.AlignHCenter
            wrapMode: Text.Wrap
            maximumLineCount: 2
            elide: Text.ElideRight
            font.pixelSize: 14
        }

        RowLayout {
            Layout.alignment: Qt.AlignHCenter
            NeonButton {
                Layout.preferredWidth: 139
                Layout.preferredHeight: 40
                inkColor: "#123341"
                labelColor: root.cyan
                text: root.talkLabel
                onClicked: root.talk()
            }
            NeonButton {
                text: "Phát"
                visible: root.nativeAudio !== null && root.nativeAudio.pending
                onClicked: root.nativeAudio.confirm()
            }
            NeonButton {
                Layout.preferredWidth: 38
                Layout.preferredHeight: 40
                visible: root.nativeTrack !== "" || root.serverTrack !== "" || root.phase === "speaking" || root.phase === "thinking"
                text: "■"
                Accessible.name: (root.nativeTrack || root.serverTrack) ? "Dừng phát nhạc" : "Dừng cuộc trò chuyện"
                onClicked: root.stopPlayback()
            }
            NeonButton {
                Layout.preferredWidth: 38
                Layout.preferredHeight: 40
                objectName: "settingsGear"
                text: "⚙︎"
                font.pixelSize: 16
                borderless: true
                labelColor: root.settingsOpen || hovered || activeFocus ? root.cyan : "#b6c8d7"
                enabled: !root.updateScreen
                Accessible.name: root.settingsOpen ? "Đóng Cài đặt" : "Mở Cài đặt"
                onClicked: root.settingsToggleRequested()
            }
        }
    }

    component MiniButton: NeonButton {
        implicitWidth: implicitContentWidth + 16
        implicitHeight: 25
        font.pixelSize: 11
        cornerRadius: 8
    }

    Item {
        anchors.fill: parent
        visible: root.miniMode

        Item {
            x: 18
            y: 16
            width: parent.width - 36
            height: 25

            DragHandler {
                target: null
                onActiveChanged: if (active) root.startSystemMove()
            }

            Text {
                x: 2
                anchors.verticalCenter: parent.verticalCenter
                text: "Đào"
                color: "#e0faff"
                font.pixelSize: 12
                font.weight: Font.DemiBold
            }

            Row {
                anchors.right: parent.right
                spacing: 5

                MiniButton {
                    objectName: "miniPinButton"
                    text: "Ghim"
                    checkable: true
                    checked: root.miniPinned
                    inkColor: checked ? "#143b42" : root.ink
                    Accessible.name: "Ghim Đào Mini trên cùng"
                    onToggled: root.miniPinned = checked
                }

                MiniButton {
                    objectName: "expandMiniButton"
                    text: "Mở lớn"
                    Accessible.name: "Mở cửa sổ Đào đầy đủ"
                    onClicked: root.setMiniMode(false)
                }
            }
        }

        Column {
            anchors.bottom: parent.bottom
            anchors.bottomMargin: 23
            anchors.horizontalCenter: parent.horizontalCenter
            width: parent.width - 36
            spacing: 10

            Text {
                width: parent.width
                horizontalAlignment: Text.AlignHCenter
                text: root.updatePrompt || (root.nativeAudio && root.nativeAudio.reconnecting ? root.nativeAudio.message
                    : root.nativeTrack || root.serverTrack
                      || (root.nativeAudio ? root.nativeAudio.message : "")
                      || (mainModel && root.phase !== "idle" ? mainModel.statusText : "")
                      || "Sẵn sàng")
                color: root.nativeTrack || root.serverTrack ? "#e5f5ff" : "#87a7b7"
                textFormat: Text.PlainText
                elide: Text.ElideRight
                font.pixelSize: 12
            }

            Row {
                anchors.horizontalCenter: parent.horizontalCenter
                spacing: 7

                MiniButton {
                    objectName: "miniTalkButton"
                    text: root.talkLabel
                    inkColor: "#143b42"
                    labelColor: root.cyan
                    onClicked: root.talk()
                }

                MiniButton {
                    objectName: "miniPlayButton"
                    text: "Phát"
                    visible: root.nativeAudio !== null && root.nativeAudio.pending
                    onClicked: root.nativeAudio.confirm()
                }

                MiniButton {
                    objectName: "miniStopButton"
                    text: "■  Dừng"
                    Accessible.name: "Dừng phát nhạc"
                    visible: root.nativeTrack !== "" || root.serverTrack !== ""
                    onClicked: root.stopPlayback()
                }
            }
        }
    }

    NeonButton {
        anchors.horizontalCenter: parent.horizontalCenter
        y: root.miniMode ? 47 : 62
        height: 25
        visible: root.reminders !== null && root.reminders.dueCount > 0 && !root.updateScreen
        text: "Đến giờ nhắc · " + (root.reminders ? root.reminders.dueCount : 0)
        inkColor: "#23444d"
        onClicked: root.openReminders()
    }

    Connections {
        target: mochiDesktop
        function onShowYouTube() {
            if (!root.updateScreen)
                root.settingsTabRequested("youtube")
        }
    }

    Popup {
        id: updatePanel
        objectName: "updatePopup"
        anchors.centerIn: Overlay.overlay
        width: Math.min(root.width - 48, 335)
        padding: 18
        modal: true
        focus: true
        closePolicy: Popup.CloseOnEscape | Popup.CloseOnPressOutside

        background: Rectangle {
            radius: 18
            color: "#131625"
            border.color: "#526080"
        }

        contentItem: ColumnLayout {
            spacing: 11

            Label {
                text: i18n.s["main.updates.title"]
                color: root.cyan
                font.pixelSize: 18
                font.weight: Font.DemiBold
            }

            Label {
                Layout.fillWidth: true
                text: root.updates ? "Đang chạy  " + root.updates.version
                    + "\nBản trên GitHub  " + root.updates.latest
                    + "\nLần kiểm tra  " + root.updates.checkedAt : ""
                color: "#dce8f4"
                textFormat: Text.PlainText
                wrapMode: Text.Wrap
                lineHeight: 1.25
            }

            Label {
                Layout.fillWidth: true
                text: root.updates ? root.updates.status : ""
                textFormat: Text.PlainText
                color: "#dce8f4"
                wrapMode: Text.Wrap
            }

            RowLayout {
                NeonButton {
                    objectName: "applyUpdateButton"
                    text: root.updates && root.updates.busy ? "Đang xử lý…" : "Cập nhật ngay"
                    enabled: root.updates !== null && !root.updates.busy
                    onClicked: root.updates.updateNow()
                }

                NeonButton {
                    text: "Đóng"
                    onClicked: updatePanel.close()
                }
            }
        }
    }

    Connections {
        target: root.updates
        function onRestartRequested() {
            if (eventBridge)
                eventBridge.onQuitRequest()
        }
    }

    Rectangle {
        id: matrixScreen
        anchors.fill: parent
        z: 20
        color: "#020908"
        visible: root.updateScreen || opacity > 0
        opacity: root.updateScreen ? 1 : 0
        Behavior on opacity { NumberAnimation { duration: 270 } }

        MouseArea { anchors.fill: parent }

        Canvas {
            id: rain
            anchors.fill: parent
            opacity: revealMatrix.running ? 0 : 0.82
            Behavior on opacity { NumberAnimation { duration: 650 } }

            property var drops: []
            property string glyphs: "01アイウエオカキクケコ"

            Timer {
                interval: 48
                repeat: true
                running: root.updateScreen && !revealMatrix.running
                onTriggered: rain.requestPaint()
            }

            onWidthChanged: drops = []
            onHeightChanged: drops = []

            onPaint: {
                const context = getContext("2d")
                const size = 17
                const columns = Math.ceil(width / size)
                if (drops.length !== columns) {
                    drops = Array.from({length: columns}, () => -Math.random() * height)
                    context.fillStyle = "#020908"
                } else {
                    context.fillStyle = "rgba(2, 9, 8, 0.18)"
                }
                context.fillRect(0, 0, width, height)
                context.font = "13px monospace"
                for (let i = 0; i < columns; ++i) {
                    const y = drops[i]
                    context.fillStyle = i % 5 === 0 ? "#adffe5" : "#22bd81"
                    context.fillText(glyphs[Math.floor(Math.random() * glyphs.length)], i * size, y)
                    drops[i] = y > height + 25 ? -Math.random() * height * 0.35 : y + 6 + i % 8
                }
            }
        }

        Timer {
            id: revealMatrix
            interval: 520
        }

        Connections {
            target: root
            function onUpdateScreenChanged() {
                if (root.updateScreen)
                    revealMatrix.restart()
            }
        }

        Rectangle {
            width: Math.min(parent.width - 44, 345)
            height: matrixLabel.implicitHeight + 38
            anchors.centerIn: parent
            radius: 20
            color: "#ef071714"
            border.color: "#5cf2be"
            Text {
                id: matrixLabel
                anchors.centerIn: parent
                width: parent.width - 28
                horizontalAlignment: Text.AlignHCenter
                wrapMode: Text.Wrap
                text: root.updates ? root.updates.status : ""
                color: "#bcffec"
                font.pixelSize: 18
                font.bold: true
            }
        }
    }

    Rectangle {
        anchors.horizontalCenter: parent.horizontalCenter
        anchors.top: parent.top
        anchors.topMargin: 67
        width: Math.min(parent.width - 40, resultLabel.implicitWidth + 30)
        height: resultLabel.implicitHeight + 22
        radius: 15
        color: "#122b25"
        border.color: "#60e3b6"
        visible: root.showUpdateResult
        z: 10
        Text {
            id: resultLabel
            anchors.centerIn: parent
            width: parent.width - 24
            horizontalAlignment: Text.AlignHCenter
            wrapMode: Text.Wrap
            color: "#c8ffed"
            text: !root.updates ? "" : root.updates.result === "success"
                ? "Đã cập nhật Đào " + root.updates.version
                : "Không áp dụng được cập nhật. Đào đã mở lại."
        }
        Timer {
            interval: 4500
            running: root.showUpdateResult
            onTriggered: root.showUpdateResult = false
        }
    }

    Shortcut {
        sequence: "Ctrl+Space"
        onActivated: root.talk()
    }
}
