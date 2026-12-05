import QtQuick

Item {
    id: root

    property string phase: "idle"
    property string emotion: "neutral"
    property real mouthLevel: 0
    property bool blink: false
    readonly property url artwork: Qt.resolvedUrl("mochi-neon.png")
    readonly property bool speaking: phase === "speaking"
    readonly property bool happy: speaking && ["happy", "laughing", "loving", "excited"].includes(emotion)

    Image {
        id: backdrop
        anchors.fill: parent
        source: root.artwork
        fillMode: Image.PreserveAspectFit
        mipmap: true
    }

    Rectangle {
        id: eyes
        x: backdrop.x + (backdrop.width - backdrop.paintedWidth) / 2 + backdrop.paintedWidth * 0.053
        y: (backdrop.height - backdrop.paintedHeight) / 2 + backdrop.paintedHeight * 0.392
        width: backdrop.paintedWidth * 0.894
        height: backdrop.paintedHeight * 0.177
        color: "black"
        clip: true
        visible: root.blink || root.phase === "listening" || root.phase === "thinking"
                 || root.phase === "offline" || root.happy

        Image {
            x: -backdrop.paintedWidth * 0.053
            y: -backdrop.paintedHeight * 0.392
            width: backdrop.paintedWidth
            height: backdrop.paintedHeight
            source: root.artwork
            mipmap: true
            opacity: root.phase === "offline" ? 0.38 : 1.0
            transform: Scale {
                origin.y: backdrop.paintedHeight * 0.49
                yScale: root.blink ? 0.08 : root.phase === "listening" ? 1.22
                      : root.phase === "thinking" ? 0.62 : root.happy ? 0.82 : 1
                Behavior on yScale { NumberAnimation { duration: 95 } }
            }
        }
    }

    Rectangle {
        x: (backdrop.width - backdrop.paintedWidth) / 2 + backdrop.paintedWidth * 0.29
        y: (backdrop.height - backdrop.paintedHeight) / 2 + backdrop.paintedHeight * 0.563
        width: backdrop.paintedWidth * 0.42
        height: backdrop.paintedHeight * 0.103
        clip: true
        color: "black"
        visible: root.speaking && root.mouthLevel > 0

        Image {
            x: -backdrop.paintedWidth * 0.29
            y: -backdrop.paintedHeight * 0.563
            width: backdrop.paintedWidth
            height: backdrop.paintedHeight
            source: root.artwork
            mipmap: true
            transform: Scale {
                origin.y: backdrop.paintedHeight * 0.596
                yScale: 1 + root.mouthLevel * 1.15
                Behavior on yScale { NumberAnimation { duration: 42 } }
            }
        }
    }

    Timer {
        id: blinkTimer
        interval: 3900
        running: root.visible && root.phase !== "offline"
        repeat: true
        onTriggered: {
            root.blink = true
            reopen.restart()
        }
    }

    Timer {
        id: reopen
        interval: 125
        onTriggered: root.blink = false
    }
}
