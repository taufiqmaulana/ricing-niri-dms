import QtQuick
import QtQuick.Effects
import Quickshell
import qs.Common
import qs.Modules.Plugins

// The digits fill the widget, so resizing it resizes the clock.
DesktopPluginComponent {
    id: root

    minWidth: 120
    minHeight: 70
    widgetWidth: 408
    widgetHeight: 236

    readonly property string family: "Inter"
    readonly property int weight: Font.Medium
    readonly property var features: ({
            "tnum": 1
        })
    readonly property real narrow: 0.5  // digit width compared to the font's own
    readonly property real margin: 8    // room for the shadow

    SystemClock {
        id: clock
        precision: SystemClock.Minutes
    }

    // Ink size of the widest time at 100px, so the digits keep one size all day.
    TextMetrics {
        id: ink
        font.family: root.family
        font.weight: root.weight
        font.features: root.features
        font.pixelSize: 100
        text: "00:00"
    }

    // The layer is drawn at twice the screen's resolution and averaged down, for smooth curves.
    // It sits on this wrapper because a layer on the narrowed text would squeeze pixels, not outlines.
    Item {
        anchors.fill: parent
        layer.enabled: true
        layer.smooth: true
        layer.textureSize: Qt.size(Math.ceil(width * Screen.devicePixelRatio) * 2, Math.ceil(height * Screen.devicePixelRatio) * 2)
        layer.effect: MultiEffect {
            shadowEnabled: true
            shadowVerticalOffset: 2
            shadowBlur: 0.5
            blurMax: 24
            shadowColor: Qt.rgba(0, 0, 0, 0.35)
        }

        Text {
            id: digits

            readonly property rect box: ink.tightBoundingRect
            readonly property real fit: Math.min((root.height - root.margin * 2) / box.height, (root.width - root.margin * 2) / (box.width * root.narrow))

            text: Qt.formatTime(clock.date, SettingsData.use24HourClock ? "HH:mm" : "h:mm AP").replace(/ .*/, "")
            font.family: root.family
            font.weight: root.weight
            font.features: root.features
            font.pixelSize: Math.max(1, Math.floor(fit * 100))
            color: Theme.primary
            renderType: Text.CurveRendering

            // Center the ink itself, not the line box with its empty space above and below.
            x: (root.width - width) / 2
            y: (root.height + box.height * fit) / 2 - box.bottom * fit - baselineOffset
            transform: Scale {
                origin.x: digits.width / 2
                xScale: root.narrow
            }
        }
    }
}
