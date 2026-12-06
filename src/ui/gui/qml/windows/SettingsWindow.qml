// 设置窗口 - 参照旧 PyQt5 实现
import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import "../theme"
import "../components"
import "settings"

AppWindow {
    id: root
    objectName: "settingsWindow"
    required property string talkLabel
    signal talkRequested()

    width: 740
    height: 560
    minimumWidth: 640
    minimumHeight: 460
    title: i18n.s["settings.title"]
    visible: false
    onClosing: settingsModel.discard()

    readonly property var tabConfig: [
        { key: "settings.tab.system", section: "system", page: systemPage },
        { key: "settings.tab.face", section: "face", page: facePage, feature: true },
        { key: "settings.tab.conversation", section: "conversation", page: conversationPage, feature: true },
        { key: "settings.tab.youtube", section: "youtube", page: youtubePage, feature: true },
        { key: "settings.tab.reminders", section: "reminders", page: remindersPage, feature: true },
        { key: "settings.tab.windows_notifications", section: "notifications", page: notificationsPage, feature: true },
        { key: "settings.tab.updates", section: "updates", page: updatesPage, feature: true },
        { key: "settings.tab.audio", section: "audio", page: audioPage },
        { key: "settings.tab.wake_word", section: "wakeWord", page: wakeWordPage },
        { key: "settings.tab.shortcuts", section: "shortcuts", page: shortcutsPage },
        { key: "settings.tab.mcp", section: "mcp", page: mcpPage },
        { key: "settings.tab.camera", section: "camera", page: cameraPage }
    ]
    readonly property var currentTab: tabBar.currentIndex >= 0 ? tabConfig[tabBar.currentIndex] : null
    readonly property string currentSection: currentTab ? currentTab.section : ""
    readonly property bool featureSection: currentTab ? currentTab.feature === true : false

    Component { id: systemPage; SystemOptionsTab {} }
    Component { id: facePage; FaceTab {} }
    Component { id: audioPage; AudioDeviceTab {} }
    Component { id: wakeWordPage; WakeWordTab {} }
    Component { id: shortcutsPage; ShortcutsTab {} }
    Component { id: mcpPage; McpToolsTab {} }
    Component { id: cameraPage; CameraTab {} }

    Component {
        id: conversationPage
        ConversationTab {
            talkLabel: root.talkLabel
            onTalkRequested: root.talkRequested()
        }
    }
    Component {
        id: youtubePage
        YouTubeTab {
            windowOpen: root.visible
            talkLabel: root.talkLabel
            onTalkRequested: root.talkRequested()
        }
    }
    Component {
        id: remindersPage
        RemindersTab {
            windowOpen: root.visible
            reminders: mochiDesktop ? mochiDesktop.reminders : null
        }
    }
    Component {
        id: notificationsPage
        WindowsNotificationsTab {
            windowOpen: root.visible
            service: mochiDesktop ? mochiDesktop.windowsNotifications : null
        }
    }
    Component {
        id: updatesPage
        UpdatesTab {
            updates: mainModel ? mainModel.updates : null
        }
    }

    function selectSection(section: string) {
        const index = tabConfig.findIndex(tab => tab.section === section)
        tabBar.currentIndex = index >= 0 ? index : 0
    }

    // 直接使用 ColumnLayout，不需要额外的 Rectangle 层
    ColumnLayout {
        anchors.fill: parent
        spacing: 0

            // 自定义标题栏 - 平台自适应
            TitleBar {
                Layout.fillWidth: true
                title: i18n.s["settings.title"]
                showMaximize: true
                onMinimizeClicked: root.showMinimized()
                onMaximizeClicked: {
                    if (root.visibility === Window.FullScreen || root.visibility === Window.Maximized) {
                        root.showNormal()
                    } else {
                        root.showMaximized()
                    }
                }
                onCloseClicked: root.close()
            }

            // 内容区域
            Rectangle {
                Layout.fillWidth: true
                Layout.fillHeight: true
                color: Theme.background

                RowLayout {
                    anchors.fill: parent
                    anchors.margins: 0
                    spacing: 0

                    // 左侧导航栏
                    Rectangle {
                        Layout.preferredWidth: 168
                        Layout.fillHeight: true
                        color: Theme.backgroundSecondary

                        ScrollView {
                            id: sidebar
                            anchors.fill: parent
                            anchors.margins: Theme.spacingMd
                            contentWidth: availableWidth
                            clip: true
                            ScrollBar.horizontal.policy: ScrollBar.AlwaysOff

                            ColumnLayout {
                                width: sidebar.availableWidth
                                spacing: Theme.spacingXs

                                Repeater {
                                    model: tabConfig

                                    delegate: Rectangle {
                                        Layout.fillWidth: true
                                        Layout.preferredHeight: 40
                                        radius: Theme.radiusMd
                                        color: tabBar.currentIndex === index ? Theme.primaryLight : (navMouse.containsMouse ? Theme.backgroundHover : "transparent")

                                        RowLayout {
                                            anchors.fill: parent
                                            anchors.leftMargin: Theme.spacingMd
                                            anchors.rightMargin: Theme.spacingMd
                                            spacing: Theme.spacingSm

                                            // 图标区域（可选）
                                            Rectangle {
                                                width: 4
                                                height: 20
                                                radius: 2
                                                color: tabBar.currentIndex === index ? Theme.primary : "transparent"
                                            }

                                            Text {
                                                Layout.fillWidth: true
                                                text: i18n.s[modelData.key]
                                                font.pixelSize: Theme.fontSizeMd
                                                color: tabBar.currentIndex === index ? Theme.primary : Theme.textSecondary
                                                elide: Text.ElideRight
                                            }
                                        }

                                        MouseArea {
                                            id: navMouse
                                            anchors.fill: parent
                                            hoverEnabled: true
                                            cursorShape: Qt.PointingHandCursor
                                            onClicked: tabBar.currentIndex = index
                                        }
                                    }
                                }

                            }
                        }
                    }

                    // 分隔线
                    Rectangle {
                        Layout.preferredWidth: 1
                        Layout.fillHeight: true
                        color: Theme.border
                    }

                    // 右侧内容区
                    Rectangle {
                        Layout.fillWidth: true
                        Layout.fillHeight: true
                        color: Theme.background

                        StackLayout {
                            id: tabBar
                            anchors.fill: parent
                            anchors.margins: Theme.spacingXl
                            currentIndex: 0

                            Repeater {
                                model: root.tabConfig
                                delegate: Loader {
                                    required property var modelData
                                    sourceComponent: modelData.page
                                }
                            }
                        }
                    }
                }
            }

            // 底部按钮栏
            Rectangle {
                Layout.fillWidth: true
                Layout.preferredHeight: Math.max(60, statusText.implicitHeight + 24)
                visible: !root.featureSection
                color: Theme.backgroundSecondary

                // 顶部分隔线
                Rectangle {
                    anchors.top: parent.top
                    anchors.left: parent.left
                    anchors.right: parent.right
                    height: 1
                    color: Theme.border
                }

                RowLayout {
                    anchors.fill: parent
                    anchors.leftMargin: Theme.spacingXl
                    anchors.rightMargin: Theme.spacingXl
                    spacing: Theme.spacingMd

                    // 状态消息
                    Text {
                        id: statusText
                        Layout.fillWidth: true
                        property bool isError: false
                        font.pixelSize: Theme.fontSizeSm
                        color: isError ? Theme.error : Theme.textPlaceholder
                        wrapMode: Text.Wrap

                        Connections {
                            target: settingsModel
                            function onStatusReset() {
                                statusText.isError = false
                                statusText.text = ""
                                statusTimer.stop()
                            }
                            function onStatusMessage(msg) {
                                if (!statusText.isError) {
                                    statusText.text = msg
                                    statusTimer.restart()
                                }
                            }
                            function onErrorOccurred(msg) {
                                statusText.isError = true
                                statusText.text = msg
                                statusTimer.stop()
                            }
                        }

                        Timer {
                            id: statusTimer
                            interval: 5000
                            onTriggered: statusText.text = ""
                        }
                    }

                    // 重置按钮
                    Button {
                        id: resetBtn
                        Layout.preferredWidth: Math.max(84, resetText.implicitWidth + 24)
                        Layout.preferredHeight: 34
                        text: i18n.s["common.reset"]

                        background: Rectangle {
                            color: resetBtn.pressed ? Theme.errorLight : (resetBtn.hovered ? Theme.errorLight : "transparent")
                            border.color: Theme.error
                            border.width: 1
                            radius: Theme.radiusSm
                        }

                        contentItem: Text {
                            id: resetText
                            text: resetBtn.text
                            font.pixelSize: Theme.fontSizeSm
                            color: Theme.error
                            horizontalAlignment: Text.AlignHCenter
                            verticalAlignment: Text.AlignVCenter
                        }

                        onClicked: {
                            settingsModel.reload()
                        }
                    }

                    // 取消按钮
                    Button {
                        id: cancelBtn
                        Layout.preferredWidth: Math.max(84, cancelText.implicitWidth + 24)
                        Layout.preferredHeight: 34
                        text: i18n.s["common.cancel"]

                        background: Rectangle {
                            color: cancelBtn.pressed ? Theme.divider : (cancelBtn.hovered ? Theme.backgroundHover : Theme.backgroundSecondary)
                            radius: Theme.radiusSm
                            border.width: 1
                            border.color: Theme.border
                        }

                        contentItem: Text {
                            id: cancelText
                            text: cancelBtn.text
                            font.pixelSize: Theme.fontSizeSm
                            color: Theme.textSecondary
                            horizontalAlignment: Text.AlignHCenter
                            verticalAlignment: Text.AlignVCenter
                        }

                        onClicked: root.close()
                    }

                    // 保存按钮
                    Button {
                        id: saveBtn
                        Layout.preferredWidth: Math.max(84, saveText.implicitWidth + 24)
                        Layout.preferredHeight: 34
                        text: i18n.s["common.save"]

                        background: Rectangle {
                            color: saveBtn.pressed ? Theme.primaryPressed : (saveBtn.hovered ? Theme.primaryHover : Theme.primary)
                            radius: Theme.radiusSm
                        }

                        contentItem: Text {
                            id: saveText
                            text: saveBtn.text
                            font.pixelSize: Theme.fontSizeSm
                            color: "white"
                            horizontalAlignment: Text.AlignHCenter
                            verticalAlignment: Text.AlignVCenter
                        }

                        onClicked: {
                            // 先抢焦点，让当前 TextField 触发 editingFinished 写回模型
                            saveBtn.forceActiveFocus()
                            if (settingsModel.save()) {
                                root.close()
                            }
                        }
                    }
            }
        }
    }
}
