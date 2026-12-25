import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Io
import qs.Common
import qs.Services
import qs.Widgets
import qs.DCommon.Widgets
import qs.Modules.Plugins

// Tasks live in DMS's own planner (CalendarService), so they also show in its calendar.
DesktopPluginComponent {
    id: root

    minWidth: 280
    minHeight: 300
    widgetWidth: 340
    widgetHeight: 380

    // Take the keyboard only while in use; asking for it all the time would steal focus from windows.
    readonly property bool acceptsKeyboardFocus: hover.hovered || input.activeFocus

    readonly property real backgroundOpacity: (pluginData?.backgroundOpacity ?? 88) / 100
    readonly property bool showWeather: pluginData?.showWeather ?? true
    readonly property bool showSystem: pluginData?.showSystem ?? true
    readonly property bool showClaude: pluginData?.showClaude ?? true

    // Claude Code tokens for the last seven days, today last. Empty when Claude Code isn't used here.
    property var claudeDays: []
    readonly property real claudeWeek: claudeDays.reduce((sum, n) => sum + n, 0)

    function shortCount(n) {
        if (n >= 999500)
            return (n / 1e6).toFixed(1) + "M";
        return n >= 1000 ? Math.round(n / 1000) + "K" : String(n);
    }

    Process {
        id: claudeUsage
        command: ["nice", "python3", Qt.resolvedUrl("claude_usage.py").toString().replace("file://", "")]
        stdout: StdioCollector {
            onStreamFinished: root.claudeDays = text.trim() ? JSON.parse(text).days : []
        }
    }
    Timer {
        interval: 5 * 60 * 1000
        running: root.showClaude
        repeat: true
        triggeredOnStart: true
        onTriggered: claudeUsage.running = true
    }

    readonly property date now: clock.date
    readonly property string todayKey: Qt.formatDate(now, "yyyy-MM-dd")

    // Unfinished tasks from earlier days first, then today's: open ones before finished ones.
    readonly property var tasks: {
        const isTask = e => /^(task|vtodo)_/.test(e.id);
        const byDate = CalendarService.eventsByDate;
        const late = [];
        for (const key of Object.keys(byDate).sort()) {
            if (key >= todayKey)
                break;
            for (const e of byDate[key])
                if (isTask(e) && !e.completed)
                    late.push({
                        id: e.id,
                        title: e.title,
                        done: false,
                        due: Qt.formatDate(new Date(key + "T00:00"), "d MMM")
                    });
        }
        const today = (byDate[todayKey] ?? []).filter(isTask).map(e => ({
                    id: e.id,
                    title: e.title,
                    done: !!e.completed,
                    due: ""
                }));
        return late.concat(today.filter(t => !t.done), today.filter(t => t.done));
    }
    readonly property int openCount: tasks.filter(t => !t.done).length

    readonly property real diskPercent: parseFloat((DgopService.diskMounts ?? []).find(m => m.mount === "/")?.percent) || 0
    readonly property var vitals: {
        const load = v => v >= 90 ? Theme.error : v >= 75 ? Theme.warning : Theme.primary;
        const list = [
            {
                label: "CPU",
                value: DgopService.cpuUsage,
                color: load(DgopService.cpuUsage)
            },
            {
                label: "Memory",
                value: DgopService.memoryUsage,
                color: load(DgopService.memoryUsage)
            },
            {
                label: "Disk",
                value: diskPercent,
                color: load(diskPercent)
            }
        ];
        if (BatteryService.batteryAvailable)
            list.push({
                label: BatteryService.isCharging ? "Charging" : "Battery",
                value: BatteryService.batteryLevel,
                color: BatteryService.isLowBattery && !BatteryService.isCharging ? Theme.error : Theme.primary
            });
        return list;
    }

    function addTask() {
        const text = input.text.trim();
        if (text === "")
            return;
        CalendarService.addTaskForDate(new Date(), text);
        input.clear();
    }

    // Poll system data only while the vitals are shown.
    property bool polling: false
    function syncPolling() {
        if (polling === showSystem)
            return;
        polling = showSystem;
        const modules = ["cpu", "memory", "diskmounts"];
        if (polling)
            DgopService.addRef(modules);
        else
            DgopService.removeRef(modules);
    }
    onShowSystemChanged: syncPolling()
    Component.onCompleted: {
        WeatherService.addRef();
        syncPolling();
    }
    Component.onDestruction: {
        WeatherService.removeRef();
        if (polling)
            DgopService.removeRef(["cpu", "memory", "diskmounts"]);
    }

    SystemClock {
        id: clock
        precision: SystemClock.Minutes
    }

    HoverHandler {
        id: hover
    }

    component Divider: Rectangle {
        Layout.fillWidth: true
        implicitHeight: 1
        color: Theme.withAlpha(Theme.outline, 0.2)
    }

    Rectangle {
        anchors.fill: parent
        radius: Theme.cornerRadiusL
        color: Theme.withAlpha(Theme.surfaceContainer, root.backgroundOpacity)
        border.width: 1
        border.color: Theme.withAlpha(Theme.outline, 0.2)
    }

    ColumnLayout {
        anchors.fill: parent
        anchors.margins: Theme.spacingL
        spacing: Theme.spacingM

        RowLayout {
            Layout.fillWidth: true
            spacing: Theme.spacingS

            Column {
                Layout.fillWidth: true

                StyledText {
                    width: parent.width
                    text: root.now.toLocaleDateString(I18n.locale(), "dddd")
                    font.pixelSize: Theme.fontSizeXLarge
                    font.weight: Font.DemiBold
                    color: Theme.surfaceText
                }
                StyledText {
                    width: parent.width
                    text: root.now.toLocaleDateString(I18n.locale(), "d MMMM yyyy")
                    font.pixelSize: Theme.fontSizeSmall
                    color: Theme.surfaceVariantText
                }
            }

            DIcon {
                visible: weather.visible
                name: WeatherService.getWeatherIcon(WeatherService.weather.wCode, WeatherService.weather.isDay)
                size: 28
                color: Theme.surfaceText
            }
            Column {
                id: weather
                visible: root.showWeather && WeatherService.weather.available

                StyledText {
                    text: WeatherService.currentTempText()
                    font.pixelSize: Theme.fontSizeXLarge
                    font.weight: Font.DemiBold
                    color: Theme.surfaceText
                }
                StyledText {
                    text: WeatherService.getWeatherCondition(WeatherService.weather.wCode)
                    font.pixelSize: Theme.fontSizeSmall
                    color: Theme.surfaceVariantText
                }
            }
        }

        Divider {}

        RowLayout {
            Layout.fillWidth: true

            StyledText {
                Layout.fillWidth: true
                text: "Tasks"
                font.pixelSize: Theme.fontSizeSmall
                font.weight: Font.DemiBold
                color: Theme.surfaceVariantText
            }
            StyledText {
                visible: root.tasks.length > 0
                text: root.openCount === 0 ? "All done" : root.openCount + " open"
                font.pixelSize: Theme.fontSizeSmall
                color: Theme.surfaceVariantText
            }
        }

        ListView {
            id: list
            Layout.fillWidth: true
            Layout.fillHeight: true
            Layout.topMargin: -Theme.spacingXS
            clip: true
            boundsBehavior: Flickable.StopAtBounds
            model: root.tasks

            StyledText {
                anchors.centerIn: parent
                visible: list.count === 0
                text: "Nothing to do today"
                font.pixelSize: Theme.fontSizeMedium
                color: Theme.surfaceVariantText
            }

            delegate: Item {
                id: row

                required property var modelData

                width: list.width
                height: 32

                HoverHandler {
                    id: rowHover
                }
                MouseArea {
                    anchors.fill: parent
                    cursorShape: Qt.PointingHandCursor
                    onClicked: CalendarService.toggleTask(row.modelData.id)
                }

                RowLayout {
                    anchors.fill: parent
                    spacing: Theme.spacingS

                    DIcon {
                        name: row.modelData.done ? "check_box" : "check_box_outline_blank"
                        filled: row.modelData.done
                        size: 20
                        color: row.modelData.done || rowHover.hovered ? Theme.primary : Theme.surfaceVariantText
                    }
                    StyledText {
                        Layout.fillWidth: true
                        text: row.modelData.title
                        font.pixelSize: Theme.fontSizeMedium
                        font.strikeout: row.modelData.done
                        color: row.modelData.done ? Theme.surfaceVariantText : Theme.surfaceText
                        wrapMode: Text.NoWrap
                    }
                    StyledText {
                        visible: row.modelData.due !== "" && !rowHover.hovered
                        text: row.modelData.due
                        font.pixelSize: Theme.fontSizeSmall
                        color: Theme.warning
                    }
                    DActionButton {
                        visible: rowHover.hovered
                        iconName: "close"
                        iconSize: 16
                        buttonSize: 24
                        Accessible.name: "Delete task"
                        onClicked: CalendarService.removeTask(row.modelData.id)
                    }
                }
            }
        }

        Rectangle {
            Layout.fillWidth: true
            implicitHeight: 36
            radius: Theme.cornerRadiusM
            color: Theme.withAlpha(Theme.surfaceText, 0.06)
            border.width: 1
            border.color: input.activeFocus ? Theme.primary : "transparent"

            DIcon {
                id: plus
                anchors.left: parent.left
                anchors.leftMargin: Theme.spacingS
                anchors.verticalCenter: parent.verticalCenter
                name: "add"
                size: 20
                color: Theme.surfaceVariantText
            }
            TextInput {
                id: input
                anchors.fill: parent
                anchors.leftMargin: plus.width + Theme.spacingS * 2
                anchors.rightMargin: Theme.spacingS
                verticalAlignment: TextInput.AlignVCenter
                clip: true
                maximumLength: 200
                font.family: Theme.fontFamily
                font.pixelSize: Theme.fontSizeMedium
                color: Theme.surfaceText
                selectionColor: Theme.primary
                selectedTextColor: Theme.primaryText
                selectByMouse: true
                Accessible.name: "Add a task"
                onAccepted: root.addTask()
                Keys.onEscapePressed: {
                    clear();
                    focus = false;
                }

                StyledText {
                    anchors.fill: parent
                    visible: input.text === ""
                    text: "Add a task"
                    font.pixelSize: Theme.fontSizeMedium
                    color: Theme.surfaceVariantText
                }
            }
            HoverHandler {
                cursorShape: Qt.IBeamCursor
            }
        }

        Divider {
            visible: claude.visible
        }

        RowLayout {
            id: claude
            Layout.fillWidth: true
            visible: root.showClaude && root.claudeWeek > 0
            spacing: Theme.spacingM

            Column {
                Layout.fillWidth: true
                spacing: Theme.spacingXXS

                StyledText {
                    text: "Claude tokens"
                    font.pixelSize: Theme.fontSizeSmall
                    color: Theme.surfaceVariantText
                }
                StyledText {
                    text: root.shortCount(root.claudeDays[6] ?? 0) + " today"
                    font.pixelSize: Theme.fontSizeMedium
                    font.weight: Font.DemiBold
                    color: Theme.surfaceText
                }
            }
            Column {
                spacing: Theme.spacingXXS

                StyledText {
                    anchors.right: parent.right
                    text: "7 days"
                    font.pixelSize: Theme.fontSizeSmall
                    color: Theme.surfaceVariantText
                }
                StyledText {
                    anchors.right: parent.right
                    text: root.shortCount(root.claudeWeek)
                    font.pixelSize: Theme.fontSizeMedium
                    font.weight: Font.DemiBold
                    color: Theme.surfaceText
                }
            }
            Row {
                Layout.preferredHeight: 32
                spacing: 4

                Repeater {
                    model: 7

                    Item {
                        id: day
                        required property int index
                        width: 6
                        height: parent.height

                        Rectangle {
                            anchors.bottom: parent.bottom
                            width: parent.width
                            height: Math.max(2, parent.height * (root.claudeDays[day.index] ?? 0) / Math.max(1, ...root.claudeDays))
                            radius: 1
                            color: day.index === 6 ? Theme.primary : Theme.withAlpha(Theme.surfaceText, 0.3)
                        }
                    }
                }
            }
        }

        Divider {
            visible: root.showSystem
        }

        Item {
            Layout.fillWidth: true
            implicitHeight: vitalsRow.implicitHeight
            visible: root.showSystem

            RowLayout {
                id: vitalsRow
                anchors.fill: parent
                spacing: Theme.spacingM

                Repeater {
                    // A count keeps the bars alive between readings, so they animate.
                    model: root.vitals.length

                    ColumnLayout {
                        id: vital

                        required property int index
                        readonly property var info: root.vitals[index] ?? ({})

                        Layout.fillWidth: true
                        Layout.preferredWidth: 1
                        spacing: Theme.spacingXS

                        StyledText {
                            Layout.fillWidth: true
                            text: vital.info.label ?? ""
                            font.pixelSize: Theme.fontSizeSmall
                            color: Theme.surfaceVariantText
                        }
                        StyledText {
                            Layout.fillWidth: true
                            text: Math.round(vital.info.value ?? 0) + "%"
                            font.pixelSize: Theme.fontSizeMedium
                            font.weight: Font.DemiBold
                            font.features: ({
                                    "tnum": 1
                                })
                            color: Theme.surfaceText
                        }
                        Rectangle {
                            Layout.fillWidth: true
                            implicitHeight: 3
                            radius: 1.5
                            color: Theme.withAlpha(Theme.surfaceText, 0.12)

                            Rectangle {
                                width: parent.width * Math.min(1, (vital.info.value ?? 0) / 100)
                                height: parent.height
                                radius: parent.radius
                                color: vital.info.color ?? Theme.primary

                                Behavior on width {
                                    enabled: !Theme.reduceMotion
                                    NumberAnimation {
                                        duration: 300
                                        easing.type: Easing.OutCubic
                                    }
                                }
                            }
                        }
                    }
                }
            }
            MouseArea {
                anchors.fill: parent
                cursorShape: Qt.PointingHandCursor
                onClicked: PopoutService.showProcessListModal()
            }
        }
    }
}
