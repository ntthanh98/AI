pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Shapes

Item {
    id: root

    property string phase: "idle"
    property string emotion: "neutral"
    property real mouthLevel: 0
    property bool singing: false
    property bool blink: false
    property real sweep: 0

    property bool sleepy: false
    property string previewFace: ""
    readonly property var faces: [
        ["idle", "Chờ"], ["listening", "Đang nghe"], ["thinking", "Suy nghĩ"],
        ["speaking", "Đang nói"], ["happy", "Vui"], ["sleepy", "Buồn ngủ"],
        ["wink", "Nháy mắt"], ["surprised", "Ngạc nhiên"], ["confused", "Bối rối"],
        ["shy", "Ngại"], ["sad", "Buồn"], ["laughing", "Cười lớn"]
    ]
    readonly property var emotions: ({
        happy: "happy", loving: "happy", excited: "happy", relaxed: "happy",
        sleepy: "sleepy", winking: "wink", surprised: "surprised", shocked: "surprised",
        confused: "confused", embarrassed: "shy", sad: "sad", crying: "sad",
        laughing: "laughing", funny: "laughing", silly: "laughing", thinking: "thinking"
    })
    readonly property string expression: previewFace || (
        phase === "offline" ? "sad"
        : phase === "speaking" ? (emotions[emotion] || "speaking")
        : singing ? "speaking"
        : phase === "idle" && sleepy ? "sleepy" : phase)
    readonly property bool talking: (phase === "speaking" || singing) && !previewFace
    readonly property bool smile: expression === "happy" || expression === "laughing"
    readonly property bool openMouth: talking || expression === "speaking"
                                     || expression === "surprised" || expression === "laughing"
    readonly property color accent: "#cafff4"
    readonly property real lapsPerSecond: phase === "thinking" ? 0.45
        : phase === "listening" ? 0.33 : phase === "speaking" ? 0.30
        : phase === "offline" ? 0.10 : 0.17
    readonly property color frameLight: phase === "thinking" ? "#b88cff"
        : phase === "listening" ? "#6affdb"
        : phase === "offline" ? "#ff91a9" : "#98faff"

    onPhaseChanged: {
        sleepy = false
        if (phase === "idle")
            sleepDelay.restart()
        else
            sleepDelay.stop()
    }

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

    FrameAnimation {
        running: root.visible
        onTriggered: root.sweep = (root.sweep + Math.min(frameTime, 0.05) * root.lapsPerSecond) % 1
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
            opacity: intensity * (root.talking ? 0.73 + root.mouthLevel * 0.27 : 1)
            Rectangle {
                width: 14; height: width; radius: width / 2
                anchors.centerIn: parent
                color: Qt.alpha(root.frameLight, 0.15)
            }
            Rectangle {
                width: 4; height: width; radius: width / 2
                anchors.centerIn: parent
                color: root.frameLight
            }
        }
    }

    Timer {
        id: sleepDelay
        interval: 75000
        running: root.phase === "idle"
        onTriggered: root.sleepy = true
    }

    component GlowPill: Rectangle {
        id: light
        radius: Math.min(width, height) / 2
        gradient: Gradient {
            GradientStop { position: 0; color: "#f1fffc" }
            GradientStop { position: 0.60; color: "#c5fff4" }
            GradientStop { position: 1; color: "#89f8df" }
        }
        Rectangle {
            z: -1
            anchors.fill: parent
            anchors.margins: -7
            radius: light.radius + 7
            color: "#1154ffdc"
        }
        Rectangle {
            z: -1
            anchors.fill: parent
            anchors.margins: -3
            radius: light.radius + 3
            color: "#244dffdc"
        }
    }

    Item {
        id: face
        width: Math.min(root.width * 0.77, root.height * 0.52)
        height: width * 0.63
        anchors.centerIn: parent

        Repeater {
            model: 2

            Item {
                id: eye
                required property int index
                readonly property bool squint: root.expression === "thinking" && index === 1
                    || root.expression === "wink" && index === 0
                    || root.expression === "confused" && index === 1
                width: face.width * (root.expression === "listening" || root.expression === "surprised" ? 0.27 : 0.24)
                height: root.blink && !root.previewFace ? width * 0.13
                    : root.expression === "sleepy" ? width * 0.17
                    : squint ? width * 0.36
                    : root.expression === "shy" ? width * 0.72
                    : root.expression === "listening" ? width * 1.16 : width
                x: face.width * (index ? 0.77 : 0.23) - width / 2
                    + (root.expression === "thinking" ? face.width * 0.055 : 0)
                y: face.height * (root.expression === "thinking" && index === 0 ? 0.265 : 0.30) - height / 2
                rotation: root.expression === "sad" ? (index ? 13 : -13)
                        : root.expression === "confused" ? (index ? -14 : 7) : 0

                Behavior on height {
                    NumberAnimation { duration: root.blink ? 88 : 170; easing.type: Easing.OutCubic }
                }
                Behavior on x { NumberAnimation { duration: 180; easing.type: Easing.OutCubic } }
                Behavior on y { NumberAnimation { duration: 180; easing.type: Easing.OutCubic } }
                Behavior on width { NumberAnimation { duration: 140 } }
                Behavior on rotation { NumberAnimation { duration: 140 } }

                GlowPill {
                    anchors.fill: parent
                    visible: !root.smile || (root.blink && !root.previewFace)
                }

                Shape {
                    width: parent.width
                    height: parent.height * 0.48
                    anchors.centerIn: parent
                    visible: root.smile && (!root.blink || root.previewFace !== "")
                    ShapePath {
                        fillColor: "transparent"
                        strokeColor: root.accent
                        strokeWidth: eye.width * 0.16
                        capStyle: ShapePath.RoundCap
                        startX: eye.width * 0.12
                        startY: eye.height * 0.42
                        PathQuad {
                            x: eye.width * 0.88
                            y: eye.height * 0.42
                            controlX: eye.width * 0.5
                            controlY: -eye.height * 0.4
                        }
                    }
                }
            }
        }

        GlowPill {
            id: mouth
            readonly property bool dot: root.expression === "listening" || root.expression === "shy"
            width: face.width * (dot ? 0.057 : root.openMouth ? 0.16
                : root.expression === "sleepy" || root.expression === "thinking" ? 0.11 : 0.23)
            height: root.talking ? face.width * (0.03 + root.mouthLevel * 0.16)
                : root.openMouth ? face.width * 0.12 : dot ? width : face.width * 0.034
            anchors.horizontalCenter: parent.horizontalCenter
            anchors.horizontalCenterOffset: root.expression === "thinking" || root.expression === "confused" ? face.width * 0.09 : 0
            y: face.height * 0.76 - height / 2
            visible: root.openMouth || (!root.smile && root.expression !== "sad")
            Behavior on height { NumberAnimation { duration: 58; easing.type: Easing.OutQuad } }
            Behavior on width { NumberAnimation { duration: 120 } }

            Rectangle {
                anchors.fill: parent
                anchors.margins: Math.min(mouth.width, mouth.height) * 0.23
                radius: Math.min(width, height) / 2
                color: "black"
                visible: root.openMouth && mouth.height > face.width * 0.065
            }
        }

        Shape {
            id: curvedMouth
            width: face.width * 0.24
            height: face.height * 0.15
            anchors.horizontalCenter: parent.horizontalCenter
            y: face.height * 0.70
            visible: !root.openMouth && (root.smile || root.expression === "sad")
            ShapePath {
                fillColor: "transparent"
                strokeColor: root.accent
                strokeWidth: face.width * 0.032
                capStyle: ShapePath.RoundCap
                startX: curvedMouth.width * 0.08
                startY: curvedMouth.height * 0.4
                PathQuad {
                    x: curvedMouth.width * 0.92
                    y: curvedMouth.height * 0.4
                    controlX: curvedMouth.width * 0.5
                    controlY: root.smile ? curvedMouth.height * 1.2 : -curvedMouth.height * 0.45
                }
            }
        }
    }

    Timer {
        id: blinkClock
        interval: 3600
        property bool enabled: root.visible && root.phase !== "offline" && !root.previewFace && !root.sleepy
        onEnabledChanged: enabled ? restart() : stop()
        Component.onCompleted: if (enabled) restart()
        onTriggered: {
            root.blink = true
            reopen.restart()
        }
    }
    Timer {
        id: reopen
        interval: 125
        onTriggered: {
            root.blink = false
            blinkClock.interval = 2700 + Math.round(Math.random() * 2300)
            if (blinkClock.enabled)
                blinkClock.restart()
        }
    }
}
