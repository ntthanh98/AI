pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Controls
import QtQuick.Layouts

Popup {
    id: panel
    required property var service
    property string feedback: ""
    padding: 14
    modal: true
    closePolicy: Popup.CloseOnEscape | Popup.CloseOnPressOutside

    onOpened: {
        feedback = ""
        const hours = service.quietHours.split("–")
        quietStart.text = hours[0] || ""
        quietEnd.text = hours[1] || ""
    }

    background: Rectangle {
        radius: 18
        color: "#10121e"
        border.color: "#526080"
    }

    component PanelLabel: Label {
        color: "#dce9f8"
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
            color: button.enabled ? "#e5f9ff" : "#a1aaba"
            horizontalAlignment: Text.AlignHCenter
            verticalAlignment: Text.AlignVCenter
        }
        background: Rectangle {
            radius: 8
            color: button.down ? "#2c4556" : "#182533"
            border.color: button.hovered || button.activeFocus ? "#65f6ff" : "#3a5165"
        }
    }

    component PanelSwitch: Switch {
        id: control
        contentItem: Text {
            leftPadding: control.indicator.width + 8
            text: control.text
            textFormat: Text.PlainText
            color: "#e5f9ff"
            font: control.font
            verticalAlignment: Text.AlignVCenter
        }
    }

    component TimeField: TextField {
        id: field
        color: "#e5f9ff"
        placeholderTextColor: "#a4b5c7"
        maximumLength: 5
        implicitWidth: 56
        implicitHeight: 32
        background: Rectangle {
            radius: 8
            color: "#191d2b"
            border.color: field.activeFocus ? "#65f6ff" : "#424c61"
        }
    }

    contentItem: ColumnLayout {
        spacing: 8

        RowLayout {
            Layout.fillWidth: true
            PanelLabel {
                Layout.fillWidth: true
                text: "Thông báo Windows"
                color: "#65f6ff"
                font.pixelSize: 17
                font.weight: Font.DemiBold
            }
            PanelButton {
                text: "Đóng"
                onClicked: panel.close()
            }
        }

        ScrollView {
            id: scroll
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
                        color: "#a9ecd9"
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
                        color: "#a9b9cf"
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
                                color: "#dce9f8"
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
                    color: "#a9b9cf"
                    font.pixelSize: 12
                }

                Repeater {
                    model: panel.service ? panel.service.inbox : []
                    delegate: Rectangle {
                        id: card
                        required property var modelData
                        Layout.fillWidth: true
                        implicitHeight: message.implicitHeight + 16
                        color: "#1b2433"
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
                                color: "#83dfdf"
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
