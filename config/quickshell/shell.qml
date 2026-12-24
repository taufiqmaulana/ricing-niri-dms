import QtQuick
import QtWebEngine
import Quickshell
import Quickshell.Wayland

ShellRoot {
    PanelWindow {
        id: dockPanel

        // --- Bubble colors: index 0 stays WhatsApp, the rest are extra apps ---
        readonly property var bubbleColors: ["#111b21", "#229ED9", "#5865F2", "#ff5c57", "#ffbd2e"]

        readonly property int circleSize: 60
        readonly property int spacing: 14
        readonly property int panelWidth: 420
        readonly property int panelHeight: 600

        // -1 = nothing expanded, otherwise the index of the expanded bubble
        property int expandedIndex: -1
        property bool hovered: false

        // --- Position: bottom-left corner ---
        anchors {
            bottom: true
            left: true
        }

        // --- Size of the panel: grows to the full panel when expanded,
        // otherwise just tall enough for the spread-out stack ---
        implicitWidth: expandedIndex >= 0 ? panelWidth : circleSize
        implicitHeight: expandedIndex >= 0
            ? panelHeight
            : circleSize + (hovered ? (bubbleColors.length - 1) * (circleSize + spacing) : 0)

        // Drag moves the dock by pushing it away from its anchored bottom-left corner.
        margins {
            left: 0
            bottom: 0
        }

        Behavior on implicitWidth {
            NumberAnimation { duration: 300; easing.type: Easing.InOutQuad }
        }
        Behavior on implicitHeight {
            NumberAnimation { duration: 300; easing.type: Easing.InOutQuad }
        }

        color: "transparent"

        // WhatsApp Web needs to receive keyboard input (typing messages,
        // scanning QR, etc.), so this panel needs real keyboard focus —
        // not just "on hover" like a typical bar/widget.
        WlrLayershell.keyboardFocus: WlrKeyboardFocus.OnDemand
        WlrLayershell.layer: WlrLayer.Top

        // Detects hover over the dock area to trigger the spread animation.
        // Disabled while a bubble is expanded so it can't fight that state.
        MouseArea {
            anchors.fill: parent
            hoverEnabled: true
            enabled: dockPanel.expandedIndex === -1
            onEntered: dockPanel.hovered = true
            onExited: dockPanel.hovered = false
        }

        // Drags the whole dock around the screen. target: null keeps it from
        // moving any item itself — we drive the window's own margins instead,
        // using the handler's translation (a delta independent of the window's
        // own position) so moving the window doesn't feed back into the drag.
        DragHandler {
            id: dragHandler
            target: null

            property real startMarginLeft: 0
            property real startMarginBottom: 0

            onActiveChanged: {
                if (active) {
                    startMarginLeft = dockPanel.margins.left;
                    startMarginBottom = dockPanel.margins.bottom;
                }
            }

            onTranslationChanged: {
                dockPanel.margins.left = Math.max(0, startMarginLeft + translation.x);
                dockPanel.margins.bottom = Math.max(0, startMarginBottom - translation.y);
            }
        }

        Repeater {
            model: dockPanel.bubbleColors

            delegate: Rectangle {
                id: bubble

                readonly property bool isExpanded: dockPanel.expandedIndex === index

                visible: dockPanel.expandedIndex === -1 || isExpanded

                width: isExpanded ? dockPanel.panelWidth : dockPanel.circleSize
                height: isExpanded ? dockPanel.panelHeight : dockPanel.circleSize
                radius: isExpanded ? 12 : width / 2
                color: modelData
                border.color: "#2a3942"
                border.width: 1
                clip: true

                anchors.left: parent.left
                anchors.bottom: parent.bottom
                anchors.bottomMargin: isExpanded
                    ? 0
                    : (dockPanel.hovered ? index * (dockPanel.circleSize + dockPanel.spacing) : 0)

                Behavior on width {
                    NumberAnimation { duration: 300; easing.type: Easing.InOutQuad }
                }
                Behavior on height {
                    NumberAnimation { duration: 300; easing.type: Easing.InOutQuad }
                }
                Behavior on radius {
                    NumberAnimation { duration: 300; easing.type: Easing.InOutQuad }
                }
                Behavior on anchors.bottomMargin {
                    NumberAnimation { duration: 300; easing.type: Easing.OutBack }
                }

                // TapHandler (rather than MouseArea) so a real drag — recognized
                // by the DragHandler above once the pointer moves past its
                // threshold — cancels the tap instead of also toggling expand.
                TapHandler {
                    onTapped: {
                        dockPanel.hovered = false;
                        dockPanel.expandedIndex = bubble.isExpanded ? -1 : index;
                    }
                }
            }
        }
    }
}
