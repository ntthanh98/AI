pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import "../../components"
import "../../theme"

ColumnLayout {
    id: tab
    objectName: "faceSettingsTab"
    property int selectedIndex: 0
    spacing: 10

    Label {
        text: i18n.s["settings.tab.face"]
        color: Theme.primary
        font.pixelSize: 18
        font.weight: Font.DemiBold
    }

    MochiFace {
        id: preview
        objectName: "settingsFacePreview"
        Layout.alignment: Qt.AlignHCenter
        Layout.minimumWidth: 200
        Layout.preferredWidth: 260
        Layout.minimumHeight: 140
        Layout.preferredHeight: 210
        Layout.fillHeight: true
        Layout.maximumHeight: 300
        previewFace: faces[tab.selectedIndex][0]
    }

    GridLayout {
        Layout.fillWidth: true
        columns: 3
        rowSpacing: 5
        columnSpacing: 7

        Repeater {
            model: preview.faces

            delegate: Button {
                required property var modelData
                required property int index
                Layout.fillWidth: true
                Layout.preferredHeight: 32
                text: modelData[1]
                highlighted: index === tab.selectedIndex
                onClicked: tab.selectedIndex = index
            }
        }
    }
}
