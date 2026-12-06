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
    title: "Mochi • XiaoZhi"
    color: "black"
    flags: Qt.Window | Qt.FramelessWindowHint
    visible: false

    readonly property string phase: mainModel ? mainModel.facePhase : "idle"
    readonly property bool autoMode: mainModel ? mainModel.autoMode : false
    readonly property var updates: mainModel ? mainModel.updates : null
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
        if (!mainModel || !eventBridge)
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
        mouthLevel: mainModel ? mainModel.mouthLevel : 0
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
            text: root.updates ? "Mochi · " + root.updates.version : "Mochi"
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
                Accessible.name: "Đóng Mochi"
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
             : root.phase === "speaking" ? "Đang nói" : (mainModel ? mainModel.statusText : "")
        color: root.phase === "offline" ? "#ff9bcb" : root.cyan
        font.pixelSize: 14
        font.weight: Font.Medium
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
            text: mainModel ? mainModel.ttsText : ""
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

        NeonButton {
            Layout.alignment: Qt.AlignHCenter
            visible: root.panelOpen
            text: "Cập nhật"
            onClicked: updatePanel.open()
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
                Layout.preferredWidth: 38
                Layout.preferredHeight: 40
                visible: root.phase === "speaking" || root.phase === "thinking"
                text: "■"
                Accessible.name: "Dừng cuộc trò chuyện"
                onClicked: eventBridge.onAbort()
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
                text: "Cập nhật Mochi"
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
                    text: root.updates && root.updates.busy ? "Đang kiểm tra…" : "Kiểm tra ngay"
                    enabled: root.updates && !root.updates.busy
                    onClicked: root.updates.check()
                }
                NeonButton {
                    text: "Đóng"
                    onClicked: updatePanel.close()
                }
            }
        }
    }

    Shortcut {
        sequence: "Ctrl+Space"
        onActivated: root.talk()
    }
}
