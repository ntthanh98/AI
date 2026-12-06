// Main window and lazily loaded settings window.
import QtQuick
import QtQuick.Window

import "windows"

MainWindow {
    id: mainWindow
    visible: false
    property string requestedSettingsTab: ""

    onSettingsTabRequested: function(section) {
        requestedSettingsTab = section
        if (settingsLoader.item && settingsLoader.item.visible)
            showSettings()
        else
            eventBridge.onOpenSettings()
    }

    function showSettings() {
        const window = settingsLoader.item
        if (requestedSettingsTab)
            window.selectSection(requestedSettingsTab)
        requestedSettingsTab = ""
        if (window.visibility === Window.Minimized)
            window.showNormal()
        else
            window.visible = true
        window.raise()
        window.requestActivate()
    }

    Loader {
        id: settingsLoader
        active: false
        sourceComponent: Component {
            SettingsWindow {
                talkLabel: mainWindow.talkLabel
                onTalkRequested: mainWindow.talk()
            }
        }
        onLoaded: mainWindow.showSettings()
    }

    Connections {
        target: eventBridge

        function onShowSettingsWindow() {
            if (settingsLoader.item)
                mainWindow.showSettings()
            else
                settingsLoader.active = true
        }
    }
}
