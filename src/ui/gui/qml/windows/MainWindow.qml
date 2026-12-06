pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import QtQuick.Window
import "../components"

Window {
    id: root

    width: Math.min(450, Math.round(Screen.desktopAvailableHeight * 0.49))
    height: Math.round(width * 16 / 9)
    minimumWidth: 300
    minimumHeight: 530
    title: "Đào • XiaoZhi"
    color: "black"
    flags: Qt.Window | Qt.FramelessWindowHint
    visible: false

    readonly property string phase: mainModel ? mainModel.facePhase : "idle"
    readonly property bool autoMode: mainModel ? mainModel.autoMode : false
    readonly property var nativeAudio: mochiDesktop ? mochiDesktop.youtubeAudio : null
    readonly property string nativeTrack: nativeAudio ? nativeAudio.title : ""
    readonly property bool musicVisuals: nativeAudio ? nativeAudio.visualActive : false
    readonly property string serverTrack: mainModel ? mainModel.serverTrack : ""
    readonly property var updates: mainModel ? mainModel.updates : null
    readonly property bool updateScreen: updates !== null && ["download", "ready", "restart"].includes(updates.stage)
    property bool showUpdateResult: updates !== null && updates.result !== ""
    property bool presentedDownload: false

    onUpdateScreenChanged: {
        if (updateScreen) {
            presentedDownload = true
            updatePanel.close()
        } else if (presentedDownload) {
            presentedDownload = false
            updatePanel.open()
        }
    }
    property int previewIndex: -1
    property bool panelOpen: false
    onPhaseChanged: previewIndex = -1
    readonly property color cyan: "#65f6ff"
    readonly property color ink: "#10121e"

    onClosing: function(close) {
        close.accepted = false
        eventBridge.onQuitRequest()
    }

    function talk() {
        if (!mainModel || !eventBridge || updateScreen)
            return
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
        font.pixelSize: 13
        font.weight: Font.DemiBold
        background: Rectangle {
            radius: 16
            color: control.down ? "#273045" : control.inkColor
            border.color: control.activeFocus || control.hovered ? "#80edff" : "#40445d"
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
        previewFace: root.previewIndex < 0 ? "" : faces[root.previewIndex][0]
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
        text: root.previewIndex >= 0 ? mochiFace.faces[root.previewIndex][1]
             : root.phase === "thinking" ? "Đang suy nghĩ…"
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
        width: root.width * 0.76
        height: 36
        y: Math.round(root.height * 0.66 - height / 2)
        visible: root.musicVisuals && !root.panelOpen && !root.updateScreen

        readonly property var samples: root.nativeAudio ? root.nativeAudio.waveform : []

        onSamplesChanged: if (visible) requestPaint()
        onVisibleChanged: if (visible) requestPaint()
        onWidthChanged: if (visible) requestPaint()

        onPaint: {
            const ctx = getContext("2d")
            ctx.clearRect(0, 0, width, height)
            const middle = height / 2
            const count = samples.length
            ctx.beginPath()
            ctx.strokeStyle = "#f7f7f7"
            ctx.lineWidth = 1.7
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
        spacing: 8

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

        TextField {
            id: chat
            Layout.fillWidth: true
            Layout.preferredHeight: 36
            visible: root.panelOpen
            placeholderText: "Nhập câu hỏi hoặc “Tìm bài…”"
            color: "#edfaff"
            placeholderTextColor: "#a1aec0"
            background: Rectangle {
                color: root.ink
                radius: 12
                border.color: chat.activeFocus ? root.cyan : "#40445d"
            }
            onAccepted: {
                const message = text.trim()
                if (message.length) {
                    eventBridge.onSendText(message)
                    clear()
                }
            }
        }

        RowLayout {
            Layout.alignment: Qt.AlignHCenter
            visible: root.panelOpen
            NeonButton {
                text: root.previewIndex < 0 ? "Xem mặt" : (root.previewIndex + 1) + "/12 · Tiếp"
                onClicked: root.previewIndex = root.previewIndex + 1 < mochiFace.faces.length
                           ? root.previewIndex + 1 : -1
            }
            NeonButton {
                text: mainModel ? mainModel.modeText : ""
                onClicked: eventBridge.onAutoToggle()
            }
            NeonButton {
                text: "Cài đặt"
                onClicked: eventBridge.onOpenSettings()
            }
        }

        RowLayout {
            Layout.alignment: Qt.AlignHCenter
            visible: root.panelOpen
            NeonButton {
                text: "YouTube"
                onClicked: youtubePanel.open()
            }
            NeonButton {
                text: "Cập nhật"
                onClicked: updatePanel.open()
            }
        }

        RowLayout {
            Layout.alignment: Qt.AlignHCenter
            NeonButton {
                Layout.preferredWidth: 139
                Layout.preferredHeight: 40
                inkColor: "#123341"
                labelColor: root.cyan
                text: root.phase === "offline" ? "Thử lại"
                     : root.phase === "listening" && !root.autoMode ? "Gửi lời nói"
                     : root.autoMode ? (mainModel.buttonText || "Bắt đầu")
                     : "Bấm để nói"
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
                onClicked: root.nativeTrack ? root.nativeAudio.stop() : eventBridge.onAbort()
            }
            NeonButton {
                Layout.preferredWidth: 38
                Layout.preferredHeight: 40
                text: root.panelOpen ? "⌄" : "⋯"
                Accessible.name: "Điều khiển khác"
                onClicked: {
                    root.panelOpen = !root.panelOpen
                    if (!root.panelOpen)
                        root.previewIndex = -1
                }
            }
        }
    }

    Popup {
        id: youtubePanel
        anchors.centerIn: Overlay.overlay
        width: root.width - 28
        height: root.height - 28
        padding: 9
        modal: true
        closePolicy: Popup.CloseOnEscape
        readonly property var player: mochiDesktop ? mochiDesktop.youtubePlayer : null
        property bool showApiKey: false

        onOpened: {
            externalBrowser.checked = mochiDesktop.youTubeInBrowser()
            serverMusic.checked = mochiDesktop.usesServerMusic()
            nativeAudioSwitch.checked = mochiDesktop.usesYouTubeAudio()
            showApiKey = player && !player.configured
        }
        onClosed: if (player) player.reset()

        background: Rectangle {
            color: "#10121e"
            radius: 18
            border.color: "#526080"
        }

        contentItem: ColumnLayout {
            spacing: 6
            RowLayout {
                Layout.fillWidth: true
                Text {
                    Layout.fillWidth: true
                    text: "YouTube"
                    font.pixelSize: 17
                    font.bold: true
                    color: root.cyan
                }
                NeonButton {
                    visible: !serverMusic.checked && !nativeAudioSwitch.checked
                    text: "Khóa API"
                    onClicked: youtubePanel.showApiKey = !youtubePanel.showApiKey
                }
                NeonButton {
                    text: "Đóng"
                    onClicked: youtubePanel.close()
                }
            }
            Switch {
                id: serverMusic
                text: "Phát qua server XiaoZhi"
                enabled: mochiDesktop && mochiDesktop.hasCustomXiaoZhiServer()
                onToggled: {
                    mochiDesktop.setServerMusic(checked)
                    if (checked && youtubePanel.player)
                        youtubePanel.player.reset()
                }
            }
            Text {
                Layout.fillWidth: true
                visible: serverMusic.checked || !serverMusic.enabled
                color: "#a9dce5"
                wrapMode: Text.Wrap
                text: serverMusic.checked
                    ? "Đóng bảng này, bấm mic và nói tên bài để server xử lý."
                    : "Cần cấu hình OTA của server riêng trong Cài đặt hệ thống để dùng chế độ này."
            }
            Switch {
                id: nativeAudioSwitch
                visible: !serverMusic.checked
                text: "Phát âm thanh YouTube (thử nghiệm)"
                onToggled: {
                    mochiDesktop.setYouTubeAudio(checked)
                    if (checked && youtubePanel.player)
                        youtubePanel.player.reset()
                }
            }
            NeonButton {
                text: "Cài bộ phát"
                visible: !serverMusic.checked && nativeAudioSwitch.checked && root.nativeAudio
                         && !root.nativeAudio.installed
                enabled: visible && !root.nativeAudio.busy
                onClicked: root.nativeAudio.install()
            }
            Text {
                Layout.fillWidth: true
                visible: !serverMusic.checked && nativeAudioSwitch.checked
                text: root.nativeAudio && root.nativeAudio.message ? root.nativeAudio.message
                    : "Đóng bảng này rồi thử nói hoặc gõ “Phát bài…” trong Đào."
                textFormat: Text.PlainText
                color: "#a9dce5"
                wrapMode: Text.Wrap
            }
            Switch {
                id: externalBrowser
                text: "Lệnh Đào mở trình duyệt (kiểu cũ)"
                visible: !serverMusic.checked && !nativeAudioSwitch.checked
                onToggled: mochiDesktop.setYouTubeInBrowser(checked)
            }
            RowLayout {
                Layout.fillWidth: true
                visible: youtubePanel.showApiKey && !serverMusic.checked && !nativeAudioSwitch.checked
                TextField {
                    id: apiKey
                    Layout.fillWidth: true
                    echoMode: TextInput.Password
                    placeholderText: "Khóa YouTube Data API"
                }
                NeonButton {
                    text: "Lưu"
                    enabled: youtubePanel.player !== null
                    onClicked: {
                        youtubePanel.player.saveKey(apiKey.text)
                        apiKey.clear()
                        youtubePanel.showApiKey = !youtubePanel.player.configured
                    }
                }
            }
            RowLayout {
                Layout.fillWidth: true
                visible: !serverMusic.checked && !nativeAudioSwitch.checked
                TextField {
                    id: youtubeQuery
                    Layout.fillWidth: true
                    placeholderText: "Tên bài hát hoặc ca sĩ"
                    onAccepted: if (youtubePanel.player) youtubePanel.player.search(text, false)
                }
                NeonButton {
                    text: "Tìm"
                    enabled: youtubePanel.player && !youtubePanel.player.busy
                             && youtubeQuery.text.trim().length > 0
                    onClicked: youtubePanel.player.search(youtubeQuery.text, false)
                }
            }
            Text {
                Layout.fillWidth: true
                visible: !serverMusic.checked && !nativeAudioSwitch.checked
                text: youtubeLoader.status === Loader.Error
                    ? "Không mở được trình phát trong Đào."
                    : (youtubePanel.player ? youtubePanel.player.status : "")
                textFormat: Text.PlainText
                color: "#a9dce5"
                wrapMode: Text.Wrap
            }
            RowLayout {
                visible: youtubePanel.player && youtubePanel.player.pending
                NeonButton {
                    text: "Phát"
                    onClicked: youtubePanel.player.confirm()
                }
                NeonButton {
                    text: root.phase === "listening" && !root.autoMode ? "Gửi lời nói" : "Bấm để nói"
                    onClicked: root.talk()
                }
            }
            Loader {
                id: youtubeLoader
                Layout.fillWidth: true
                Layout.fillHeight: true
                active: youtubePanel.opened && youtubePanel.player && youtubePanel.player.videoId !== ""
                source: "../components/YouTubeWebView.qml"
                onLoaded: item.videoId = Qt.binding(() => youtubePanel.player.videoId)
            }
            Item {
                Layout.fillHeight: true
                visible: !youtubeLoader.active
            }
        }
    }

    Connections {
        target: mochiDesktop
        function onShowYouTube() {
            youtubePanel.open()
        }
    }

    Popup {
        id: updatePanel
        anchors.centerIn: Overlay.overlay
        width: Math.min(root.width - 48, 335)
        padding: 18
        modal: true
        closePolicy: Popup.CloseOnEscape | Popup.CloseOnPressOutside

        background: Rectangle {
            radius: 18
            color: "#131625"
            border.color: "#526080"
        }

        contentItem: ColumnLayout {
            spacing: 11

            Text {
                text: "Cập nhật Đào"
                color: root.cyan
                font.pixelSize: 18
                font.bold: true
            }
            Text {
                Layout.fillWidth: true
                text: root.updates ? "Đang chạy  " + root.updates.version
                    + "\nBản trên GitHub  " + root.updates.latest
                    + "\nLần kiểm tra  " + root.updates.checkedAt : ""
                color: "#e0e4f4"
                lineHeight: 1.25
                wrapMode: Text.Wrap
            }
            Text {
                Layout.fillWidth: true
                text: root.updates ? root.updates.status : ""
                color: "#a9dce5"
                wrapMode: Text.Wrap
            }
            RowLayout {
                NeonButton {
                    text: root.updates && root.updates.busy ? "Đang xử lý…" : "Cập nhật ngay"
                    enabled: root.updates && !root.updates.busy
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
