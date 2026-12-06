pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import "../../theme"

ColumnLayout {
    id: tab
    objectName: "updatesSettingsTab"
    required property var updates
    spacing: 12

    Label {
        text: i18n.s["settings.tab.updates"]
        color: Theme.primary
        font.pixelSize: 18
        font.weight: Font.DemiBold
    }

    Label {
        Layout.fillWidth: true
        text: tab.updates ? "Đang chạy  " + tab.updates.version
            + "\nBản trên GitHub  " + tab.updates.latest
            + "\nLần kiểm tra  " + tab.updates.checkedAt : ""
        color: Theme.textSecondary
        textFormat: Text.PlainText
        wrapMode: Text.Wrap
        lineHeight: 1.25
    }

    Label {
        Layout.fillWidth: true
        text: tab.updates ? tab.updates.status : ""
        textFormat: Text.PlainText
        color: Theme.textSecondary
        wrapMode: Text.Wrap
    }

    Button {
        objectName: "applyUpdateButton"
        text: tab.updates && tab.updates.busy ? "Đang xử lý…" : "Cập nhật ngay"
        enabled: tab.updates !== null && !tab.updates.busy
        onClicked: tab.updates.updateNow()
    }

    Item { Layout.fillHeight: true }
}
