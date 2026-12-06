pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Controls
import QtQuick.Layouts

Popup {
    id: panel
    required property var reminders
    property string editingId: ""
    property string feedback: ""
    property bool failed: false

    modal: true
    padding: 15
    closePolicy: Popup.CloseOnEscape | Popup.CloseOnPressOutside
    onOpened: resetEditor(false)

    function resetEditor(schedule: bool) {
        editingId = ""
        kind.currentIndex = schedule ? 1 : 0
        reminderText.clear()
        minutes.text = "5"
        date.text = Qt.formatDate(new Date(), "dd/MM/yyyy")
        clock.clear()
        feedback = ""
        failed = false
    }

    function edit(item: var) {
        resetEditor(true)
        editingId = item.id
        reminderText.text = item.title
        date.text = item.date
        clock.text = item.time
        reminderText.forceActiveFocus()
    }

    function save() {
        const scheduled = kind.currentIndex === 1
        const failure = scheduled
            ? reminders.saveSchedule(editingId, reminderText.text, date.text, clock.text)
            : reminders.saveTimer(reminderText.text, Number(minutes.text))
        if (failure) {
            feedback = failure
            failed = true
        } else {
            resetEditor(scheduled)
            feedback = scheduled ? "Đã lưu lịch nhắc." : "Đã đặt hẹn giờ."
        }
    }

    background: Rectangle {
        radius: 18
        color: "#10121e"
        border.color: "#526080"
    }

    component PanelButton: Button {
        id: button
        font.pixelSize: 12
        font.weight: Font.DemiBold
        implicitWidth: implicitContentWidth + 18
        implicitHeight: 31
        contentItem: Text {
            text: button.text
            font: button.font
            color: button.enabled ? "#e5f9ff" : "#8b93a5"
            horizontalAlignment: Text.AlignHCenter
            verticalAlignment: Text.AlignVCenter
        }
        background: Rectangle {
            radius: 10
            color: button.down ? "#283b50" : "#182533"
            border.color: button.activeFocus || button.hovered ? "#65f6ff" : "#3a5165"
        }
    }

    component PanelField: TextField {
        id: field
        implicitHeight: 33
        color: "#e5f9ff"
        placeholderTextColor: "#a9bbca"
        font.pixelSize: 12
        background: Rectangle {
            radius: 9
            color: "#191d2b"
            border.color: field.activeFocus ? "#65f6ff" : "#424c61"
        }
    }

    contentItem: ColumnLayout {
        spacing: 8

        RowLayout {
            Layout.fillWidth: true
            Label {
                Layout.fillWidth: true
                text: "Nhắc việc"
                color: "#65f6ff"
                font.pixelSize: 18
                font.weight: Font.DemiBold
            }
            PanelButton {
                text: "Đóng"
                onClicked: panel.close()
            }
        }

        ComboBox {
            id: kind
            Layout.fillWidth: true
            implicitHeight: 33
            enabled: !panel.editingId
            model: ["Hẹn giờ", "Nhắc theo ngày giờ"]
            Accessible.name: "Loại lịch"
            background: Rectangle {
                radius: 9
                color: "#191d2b"
                border.color: kind.activeFocus ? "#65f6ff" : "#424c61"
            }
            contentItem: Text {
                leftPadding: 9
                rightPadding: 24
                text: kind.displayText
                color: "#e5f9ff"
                verticalAlignment: Text.AlignVCenter
                font.pixelSize: 12
            }
        }

        PanelField {
            id: reminderText
            objectName: "reminderTitle"
            Layout.fillWidth: true
            placeholderText: "Nội dung"
            Accessible.name: placeholderText
            maximumLength: 100
        }

        RowLayout {
            Layout.fillWidth: true
            visible: kind.currentIndex === 0
            PanelField {
                id: minutes
                objectName: "reminderMinutes"
                Layout.fillWidth: true
                text: "5"
                placeholderText: "Số phút"
                Accessible.name: placeholderText
                inputMethodHints: Qt.ImhDigitsOnly
                validator: IntValidator { bottom: 1; top: 525600 }
                onAccepted: panel.save()
            }
            Label {
                text: "phút"
                color: "#c6d6e2"
            }
        }

        RowLayout {
            Layout.fillWidth: true
            visible: kind.currentIndex === 1
            PanelField {
                id: date
                Layout.fillWidth: true
                Layout.minimumWidth: 110
                placeholderText: "dd/mm/yyyy"
                Accessible.name: "Ngày dạng dd/mm/yyyy"
                maximumLength: 10
                onAccepted: panel.save()
            }
            PanelField {
                id: clock
                Layout.fillWidth: true
                placeholderText: "hh:mm"
                Accessible.name: "Giờ dạng hh:mm, 24 giờ"
                maximumLength: 5
                onAccepted: panel.save()
            }
        }

        RowLayout {
            Layout.fillWidth: true
            PanelButton {
                objectName: "saveReminder"
                text: panel.editingId ? "Lưu thay đổi" : kind.currentIndex === 0 ? "Đặt giờ" : "Lưu lịch"
                onClicked: panel.save()
            }
            PanelButton {
                text: "Hủy sửa"
                visible: !!panel.editingId
                onClicked: panel.resetEditor(true)
            }
        }

        Label {
            Layout.fillWidth: true
            visible: !!panel.feedback
            text: panel.feedback
            color: panel.failed ? "#ffabbd" : "#a9ecd9"
            wrapMode: Text.Wrap
            font.pixelSize: 12
        }

        Rectangle {
            Layout.fillWidth: true
            Layout.preferredHeight: 1
            color: "#394558"
        }

        ListView {
            id: entries
            Layout.fillWidth: true
            Layout.fillHeight: true
            clip: true
            spacing: 5
            model: panel.reminders ? panel.reminders.items : []
            ScrollBar.vertical: ScrollBar { }

            Label {
                anchors.centerIn: parent
                visible: entries.count === 0
                color: "#aebed1"
                text: "Chưa có lịch."
            }

            delegate: Rectangle {
                id: entry
                required property var modelData
                width: entries.width
                height: 54
                radius: 8
                color: modelData.alerted ? "#253949" : "#191d2b"

                RowLayout {
                    anchors.fill: parent
                    anchors.margins: 6
                    spacing: 4

                    ColumnLayout {
                        Layout.fillWidth: true
                        spacing: 2
                        Label {
                            Layout.fillWidth: true
                            color: "#e5f9ff"
                            text: entry.modelData.title
                            textFormat: Text.PlainText
                            elide: Text.ElideRight
                            font.pixelSize: 12
                        }
                        Label {
                            Layout.fillWidth: true
                            color: "#a6bcd0"
                            text: entry.modelData.alerted ? "Đến giờ" :
                                  entry.modelData.time + " · " + entry.modelData.date
                            font.pixelSize: 11
                        }
                    }

                    PanelButton {
                        text: "Sửa"
                        visible: !entry.modelData.alerted
                        onClicked: panel.edit(entry.modelData)
                    }
                    PanelButton {
                        text: entry.modelData.alerted ? "Đã xem" : "Hủy"
                        onClicked: {
                            const itemId = entry.modelData.id
                            const failure = panel.reminders.remove(itemId)
                            if (itemId === panel.editingId && !failure)
                                panel.resetEditor(true)
                            panel.feedback = failure
                            panel.failed = !!failure
                        }
                    }
                }
            }
        }
    }
}
