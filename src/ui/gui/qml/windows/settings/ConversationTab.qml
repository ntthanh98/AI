pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import "../../theme"

ColumnLayout {
    id: tab
    objectName: "conversationSettingsTab"
    required property string talkLabel
    signal talkRequested()
    spacing: 10

    function send() {
        const message = entry.text.trim()
        if (message && eventBridge) {
            eventBridge.onSendText(message)
            entry.clear()
        }
    }

    Label {
        text: i18n.s["settings.tab.conversation"]
        color: Theme.primary
        font.pixelSize: 18
        font.weight: Font.DemiBold
    }

    Switch {
        text: "Tự động trò chuyện"
        checked: mainModel ? mainModel.autoMode : false
        onToggled: eventBridge.onAutoToggle()
    }

    Button {
        text: tab.talkLabel
        onClicked: tab.talkRequested()
    }

    RowLayout {
        Layout.fillWidth: true

        TextField {
            id: entry
            Layout.fillWidth: true
            placeholderText: "Nhập câu hỏi hoặc “Tìm bài…”"
            Accessible.name: placeholderText
            onAccepted: tab.send()
        }

        Button {
            text: "Gửi"
            enabled: entry.text.trim().length > 0
            onClicked: tab.send()
        }
    }

    Label {
        Layout.fillWidth: true
        visible: !!text
        text: mainModel ? mainModel.ttsText : ""
        textFormat: Text.PlainText
        color: Theme.textSecondary
        wrapMode: Text.Wrap
    }

    Item { Layout.fillHeight: true }
}
