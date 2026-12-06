pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import "../../theme"

Item {
    id: youtubePanel
    objectName: "youtubeSettingsTab"
    required property bool windowOpen
    required property string talkLabel
    signal talkRequested()

    readonly property var player: mochiDesktop ? mochiDesktop.youtubePlayer : null
    readonly property var nativeAudio: mochiDesktop ? mochiDesktop.youtubeAudio : null
    property bool showApiKey: false

    function syncSettings() {
        if (!windowOpen || !visible || !mochiDesktop)
            return
        externalBrowser.checked = mochiDesktop.youTubeInBrowser()
        serverMusic.checked = mochiDesktop.usesServerMusic()
        nativeAudioSwitch.checked = mochiDesktop.usesYouTubeAudio()
        showApiKey = player && !player.configured
    }

    onWindowOpenChanged: {
        if (windowOpen) {
            syncSettings()
        } else {
            apiKey.clear()
            if (player)
                player.reset()
        }
    }
    onVisibleChanged: {
        if (visible)
            syncSettings()
        else
            apiKey.clear()
    }

    ColumnLayout {
        anchors.fill: parent
        spacing: 6
        RowLayout {
            Layout.fillWidth: true
            Text {
                Layout.fillWidth: true
                text: "YouTube"
                font.pixelSize: 17
                font.bold: true
                color: Theme.primary
            }
            Button {
                visible: !serverMusic.checked && !nativeAudioSwitch.checked
                text: "Khóa API"
                onClicked: youtubePanel.showApiKey = !youtubePanel.showApiKey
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
            color: Theme.textSecondary
            wrapMode: Text.Wrap
            text: serverMusic.checked
                ? "Bấm mic trong cửa sổ Đào và nói tên bài để server xử lý."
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
        Button {
            text: "Cài bộ phát"
            visible: !serverMusic.checked && nativeAudioSwitch.checked && youtubePanel.nativeAudio
                     && !youtubePanel.nativeAudio.installed
            enabled: visible && !youtubePanel.nativeAudio.busy
            onClicked: youtubePanel.nativeAudio.install()
        }
        Text {
            Layout.fillWidth: true
            visible: !serverMusic.checked && nativeAudioSwitch.checked
            text: youtubePanel.nativeAudio && youtubePanel.nativeAudio.message ? youtubePanel.nativeAudio.message
                : "Nói hoặc gõ “Phát bài…” trong cửa sổ Đào."
            textFormat: Text.PlainText
            color: Theme.textSecondary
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
            Button {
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
            Button {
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
            color: Theme.textSecondary
            wrapMode: Text.Wrap
        }
        RowLayout {
            visible: youtubePanel.player && youtubePanel.player.pending
            Button {
                text: "Phát"
                onClicked: youtubePanel.player.confirm()
            }
            Button {
                text: youtubePanel.talkLabel
                onClicked: youtubePanel.talkRequested()
            }
        }
        Loader {
            id: youtubeLoader
            Layout.fillWidth: true
            Layout.fillHeight: true
            active: youtubePanel.windowOpen && youtubePanel.player && youtubePanel.player.videoId !== ""
            source: "../../components/YouTubeWebView.qml"
            onLoaded: item.videoId = Qt.binding(() => youtubePanel.player.videoId)
        }
        Item {
            Layout.fillHeight: true
            visible: !youtubeLoader.active
        }
    }
}
