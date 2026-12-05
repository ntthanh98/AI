pragma ComponentBehavior: Bound
import QtQuick

Item {
    id: root

    property string phase: "idle"
    property string emotion: "neutral"
    property real mouthLevel: 0
    property bool blink: false
    property real sweep: 0

    readonly property bool speaking: phase === "speaking"
    readonly property bool happy: speaking && ["happy", "laughing", "loving", "excited"].includes(emotion)
    readonly property color accent: phase === "offline" ? "#ff927a"
                                   : speaking ? "#c8a2ff" : "#9dffe8"
    readonly property real inset: 10
    readonly property real corner: 24

    Rectangle {
        anchors.fill: parent
        color: "#000000"
    }

    Rectangle {
        anchors.fill: parent
        anchors.margins: root.inset
        radius: root.corner
        color: "transparent"
        border.width: 2
        border.color: "#6731ac"

        Rectangle {
            anchors.fill: parent
            anchors.margins: -3
            radius: parent.radius + 3
            color: "transparent"
            border.color: "#3430357b"
            border.width: 4
        }
    }

    Path {
        id: perimeter
        startX: root.inset + root.corner
        startY: root.inset
        PathLine { x: root.width - root.inset - root.corner; y: root.inset }
        PathQuad { controlX: root.width - root.inset; controlY: root.inset; x: controlX; y: root.inset + root.corner }
        PathLine { x: root.width - root.inset; y: root.height - root.inset - root.corner }
        PathQuad { controlX: root.width - root.inset; controlY: root.height - root.inset; x: root.width - root.inset - root.corner; y: controlY }
        PathLine { x: root.inset + root.corner; y: root.height - root.inset }
        PathQuad { controlX: root.inset; controlY: root.height - root.inset; x: controlX; y: root.height - root.inset - root.corner }
        PathLine { x: root.inset; y: root.inset + root.corner }
        PathQuad { controlX: root.inset; controlY: root.inset; x: root.inset + root.corner; y: controlY }
    }

    NumberAnimation on sweep {
        from: 0
        to: 1
        duration: 4400
        loops: Animation.Infinite
        running: root.visible
    }

    Repeater {
        model: 34

        Item {
            id: spark
            required property int index
            readonly property real intensity: 1 - index / 34

            PathInterpolator {
                id: position
                path: perimeter
                progress: (root.sweep - spark.index * 0.0028 + 1) % 1
            }

            x: position.x
            y: position.y
            opacity: intensity
            Rectangle {
                width: 14; height: width; radius: width / 2
                anchors.centerIn: parent
                color: "#2548eaff"
            }
            Rectangle {
                width: 4; height: width; radius: width / 2
                anchors.centerIn: parent
                color: "#98faff"
            }
        }
    }

    Item {
        id: face
        width: Math.min(root.width * 0.70, root.height * 0.52)
        height: width * 0.58
        anchors.centerIn: parent

        Repeater {
            model: 2

            Rectangle {
                id: eye
                required property int index
                width: face.width * (root.phase === "listening" ? 0.24 : 0.20)
                height: root.blink ? width * 0.12 : root.happy ? width * 0.58 : width * 1.1
                x: face.width * (index ? 0.72 : 0.28) - width / 2
                   + (root.phase === "thinking" ? face.width * 0.06 : 0)
                y: face.height * 0.31 - height / 2
                radius: Math.min(width, height) / 2
                rotation: root.phase === "offline" ? (index ? 15 : -15) : 0
                color: root.accent

                Behavior on height { NumberAnimation { duration: 95 } }
                Behavior on width { NumberAnimation { duration: 140 } }
                Behavior on x { NumberAnimation { duration: 150 } }
                Behavior on color { ColorAnimation { duration: 140 } }

                Rectangle {
                    anchors.fill: eye
                    anchors.margins: -6
                    radius: eye.radius + 6
                    color: eye.color
                    opacity: 0.12
                }
            }
        }

        Rectangle {
            width: face.width * (root.happy ? 0.27 : 0.21)
            height: face.height * (0.055 + (root.speaking ? root.mouthLevel * 0.22 : 0))
            radius: height / 2
            anchors.horizontalCenter: parent.horizontalCenter
            y: face.height * 0.70 - height / 2
            color: root.accent
            Behavior on height { NumberAnimation { duration: 42 } }
        }
    }

    Timer {
        interval: 3800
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
