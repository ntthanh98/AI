pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import "../../theme"

Item {
    id: panel
    objectName: "windowsNotificationsSettingsTab"
    required property bool windowOpen
    required property var service
    property string feedback: ""

    function syncQuietHours() {
        if (!visible || !windowOpen || !service)
            return
        feedback = ""
        const hours = service.quietHours.split("–")
        quietStart.text = hours[0] || ""
        quietEnd.text = hours[1] || ""
    }

    onVisibleChanged: syncQuietHours()
    onWindowOpenChanged: syncQuietHours()

    component PanelLabel: Label {
        color: Theme.textPrimary
        textFormat: Text.PlainText
        wrapMode: Text.Wrap
    }

    component PanelButton: Button {
        id: button
        font.pixelSize: 12
        implicitHeight: 30
        implicitWidth: implicitContentWidth + 18
        contentItem: Text {
            text: button.text
            font: button.font
            color: button.enabled ? Theme.textPrimary : Theme.textPlaceholder
            horizontalAlignment: Text.AlignHCenter
            verticalAlignment: Text.AlignVCenter
        }
        background: Rectangle {
            radius: 8
            color: button.down ? Theme.primaryLight : Theme.backgroundSecondary
            border.color: button.hovered || button.activeFocus ? Theme.primary : Theme.border
        }
    }

    component PanelSwitch: Switch {
        id: control
        contentItem: Text {
            leftPadding: control.indicator.width + 8
            text: control.text
            textFormat: Text.PlainText
            color: Theme.textPrimary
            font: control.font
            verticalAlignment: Text.AlignVCenter
        }
    }

    component TimeField: TextField {
        id: field
        color: Theme.textPrimary
        placeholderTextColor: Theme.textPlaceholder
        maximumLength: 5
        implicitWidth: 56
        implicitHeight: 32
        background: Rectangle {
            radius: 8
            color: Theme.backgroundSecondary
            border.color: field.activeFocus ? Theme.primary : Theme.border
        }
    }

    ColumnLayout {
        anchors.fill: parent
        spacing: 8

        RowLayout {
            Layout.fillWidth: true
            PanelLabel {
                Layout.fillWidth: true
                text: "Thông báo Windows"
                color: Theme.primary
                font.pixelSize: 18
                font.weight: Font.DemiBold
            }
        }

        PanelLabel {
            Layout.fillWidth: true
            visible: panel.service !== null && !panel.service.supported
            text: "Tính năng này dùng trên Windows."
        }

        ScrollView {
            id: scroll
            visible: panel.service !== null && panel.service.supported
            Layout.fillHeight: true
            Layout.fillWidth: true
            contentWidth: availableWidth
            clip: true
            ScrollBar.horizontal.policy: ScrollBar.AlwaysOff

            ColumnLayout {
                width: scroll.availableWidth - 8
                spacing: 8

                PanelLabel {
                    Layout.fillWidth: true
                    text: panel.service ? panel.service.status : ""
                    font.pixelSize: 12
                }

                PanelButton {
                    visible: panel.service && !panel.service.installed
                    enabled: panel.service && !panel.service.installing
                    text: enabled ? "Cài bộ kết nối" : "Đang cài…"
                    onClicked: panel.service.install()
                }

                PanelSwitch {
                    visible: panel.service && panel.service.installed
                    checked: panel.service ? panel.service.enabled : false
                    text: "Theo dõi thông báo mới"
                    onToggled: panel.service.setEnabled(checked)
                }

                Flow {
                    Layout.fillWidth: true
                    visible: panel.service && panel.service.installed && panel.service.enabled
                    spacing: 5
                    PanelButton {
                        text: "Cấp quyền"
                        onClicked: panel.service.requestAccess()
                    }
                    PanelButton {
                        text: "Quyền Windows"
                        onClicked: panel.service.openPrivacySettings()
                    }
                }

                PanelSwitch {
                    visible: panel.service && panel.service.installed
                    checked: panel.service ? panel.service.readAloud : false
                    text: "Đọc thành tiếng"
                    onToggled: panel.service.setReadAloud(checked)
                }

                ColumnLayout {
                    Layout.fillWidth: true
                    visible: panel.service && panel.service.installed
                    spacing: 6

                    PanelLabel { text: "Giờ yên lặng" }
                    RowLayout {
                        Layout.fillWidth: true
                        TimeField {
                            id: quietStart
                            placeholderText: "22:00"
                            Accessible.name: "Giờ bắt đầu yên lặng"
                        }
                        TimeField {
                            id: quietEnd
                            placeholderText: "07:00"
                            Accessible.name: "Giờ kết thúc yên lặng"
                        }
                        PanelButton {
                            text: "Lưu"
                            onClicked: {
                                panel.feedback = panel.service.setQuietHours(quietStart.text, quietEnd.text)
                                if (!panel.feedback)
                                    panel.feedback = "Đã lưu giờ yên lặng."
                            }
                        }
                        PanelButton {
                            text: "Tắt"
                            onClicked: {
                                panel.service.setQuietHours("", "")
                                quietStart.clear()
                                quietEnd.clear()
                                panel.feedback = ""
                            }
                        }
                    }
                    PanelLabel {
                        Layout.fillWidth: true
                        visible: !!panel.feedback
                        text: panel.feedback
                        color: Theme.success
                        font.pixelSize: 12
                    }

                    PanelLabel {
                        text: "Ứng dụng được đọc"
                        font.weight: Font.DemiBold
                    }
                    PanelLabel {
                        Layout.fillWidth: true
                        visible: panel.service && panel.service.apps.length === 0
                        text: "Ứng dụng xuất hiện khi có thông báo trong Trung tâm thông báo Windows."
                        color: Theme.textSecondary
                        font.pixelSize: 12
                    }

                    Repeater {
                        model: panel.service ? panel.service.apps : []
                        delegate: CheckBox {
                            id: choice
                            required property var modelData
                            Layout.fillWidth: true
                            text: modelData.name
                            checked: modelData.selected
                            contentItem: Text {
                                leftPadding: choice.indicator.width + 8
                                text: choice.text
                                textFormat: Text.PlainText
                                color: Theme.textPrimary
                                font: choice.font
                                elide: Text.ElideRight
                                verticalAlignment: Text.AlignVCenter
                            }
                            onToggled: panel.service.selectApp(modelData.id, checked)
                        }
                    }
                }

                RowLayout {
                    Layout.fillWidth: true
                    PanelLabel {
                        Layout.fillWidth: true
                        text: "Thông báo mới"
                        font.weight: Font.DemiBold
                    }
                    PanelButton {
                        visible: panel.service && panel.service.inbox.length > 0
                        text: "Xóa danh sách"
                        onClicked: panel.service.clearInbox()
                    }
                }

                PanelLabel {
                    Layout.fillWidth: true
                    visible: panel.service && panel.service.inbox.length === 0
                    text: "Chưa có thông báo từ ứng dụng đã chọn."
                    color: Theme.textSecondary
                    font.pixelSize: 12
                }

                Repeater {
                    model: panel.service ? panel.service.inbox : []
                    delegate: Rectangle {
                        id: card
                        required property var modelData
                        Layout.fillWidth: true
                        implicitHeight: message.implicitHeight + 16
                        color: Theme.backgroundSecondary
                        radius: 8
                        ColumnLayout {
                            id: message
                            anchors.left: parent.left
                            anchors.right: parent.right
                            anchors.top: parent.top
                            anchors.margins: 8
                            spacing: 3
                            PanelLabel {
                                Layout.fillWidth: true
                                text: card.modelData.app + " · " + card.modelData.time
                                color: Theme.primary
                                font.pixelSize: 11
                            }
                            PanelLabel {
                                Layout.fillWidth: true
                                visible: !!card.modelData.title
                                text: card.modelData.title
                                font.weight: Font.DemiBold
                            }
                            PanelLabel {
                                Layout.fillWidth: true
                                visible: !!card.modelData.body
                                text: card.modelData.body
                                font.pixelSize: 12
                            }
                        }
                    }
                }
            }
        }
    }
}
