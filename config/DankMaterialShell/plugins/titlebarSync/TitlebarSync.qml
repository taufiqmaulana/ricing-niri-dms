import QtQuick
import Quickshell
import Quickshell.Io
import qs.Common
import qs.Services
import qs.Modules.Plugins

PluginComponent {
    id: root

    readonly property string script: Qt.resolvedUrl("sample.py").toString().replace("file://", "")
    // Last {color, strip} per window id, so switching back is instant.
    property var samples: ({})

    function remember(windowId, sample) {
        const next = {};
        for (const w of NiriService.windows) {
            if (samples[w.id])
                next[w.id] = samples[w.id];
        }
        next[windowId] = sample;
        samples = next;
    }

    // WCAG contrast ratio, 1 (none) to 21.
    function contrast(a, b) {
        const lum = c => {
            const f = v => v <= 0.03928 ? v / 12.92 : Math.pow((v + 0.055) / 1.055, 2.4);
            return 0.2126 * f(c.r) + 0.7152 * f(c.g) + 0.0722 * f(c.b);
        };
        const x = lum(a), y = lum(b);
        return (Math.max(x, y) + 0.05) / (Math.min(x, y) + 0.05);
    }

    // Saved samples of windows that are not showing can't be rechecked, so drop them.
    function forgetHidden() {
        const next = {};
        for (const s of screens.instances) {
            const id = s.activeWindow?.id;
            if (id !== undefined && samples[id])
                next[id] = samples[id];
        }
        samples = next;
    }

    IpcHandler {
        target: "titlebarSync"

        function refresh(): string {
            for (const s of screens.instances)
                s.schedule();
            return "ok";
        }

        function status(): string {
            return JSON.stringify(screens.instances.map(s => ({
                        screen: s.screenName,
                        bar: !!s.barWindow,
                        maximized: s.maximized,
                        app: s.appId,
                        color: s.color,
                        applied: String(s.barWindow?.barConfig?.surfaceCustomColor ?? ""),
                        strip: s.stripShown,
                        clearPills: s.clearPills
                    })));
        }
    }

    Variants {
        id: screens
        model: Quickshell.screens

        delegate: Item {
            id: unit

            required property var modelData
            readonly property string screenName: modelData?.name ?? ""

            // Only top bars touch a title bar.
            readonly property var barItem: Object.values(BarWidgetService.dankBarItems).find(item => (item?.barConfig?.position ?? 0) === 0 && item.barVariants.instances.some(b => b.modelData?.name === screenName)) ?? null
            readonly property var barWindow: barItem?.barVariants.instances.find(b => b.modelData?.name === screenName) ?? null

            readonly property var workspace: NiriService.allWorkspaces.find(ws => ws.output === screenName && ws.is_active) ?? null
            readonly property var activeWindow: NiriService.windows.find(w => w.id === workspace?.active_window_id) ?? null
            readonly property bool maximized: CompositorService.isNiri && !!activeWindow && CompositorService.maximizedWindowOnScreen(screenName)
            readonly property string appId: activeWindow?.app_id ?? ""
            readonly property var sample: maximized ? (root.samples[activeWindow.id] ?? null) : null
            readonly property string color: sample?.color ?? ""
            // While the wallpaper is changing: capture nonstop and show each row as it comes.
            property bool following: false
            property var liveRow: null
            readonly property string strip: maximized && liveRow?.id === activeWindow.id ? liveRow.strip : (sample?.strip ?? "")
            property var stripItem: null
            readonly property bool stripShown: stripItem?.visible ?? false

            // Any change here means the pixels under the bar may have changed.
            readonly property string sampleKey: maximized ? [activeWindow.id, activeWindow.title, activeWindow.layout?.tile_size?.join("x")].join("|") : ""
            onSampleKeyChanged: schedule()
            Component.onCompleted: schedule()

            // Capture until two rows in a row match, so a window still sliding in is never used.
            property string lastText: ""
            property int triesLeft: 0

            function schedule() {
                lastText = "";
                triesLeft = 10;
                settle.interval = 200;
                if (maximized)
                    settle.restart();
                else
                    settle.stop();
            }

            Timer {
                id: settle
                interval: 200
                onTriggered: {
                    if (!unit.maximized || unit.activeWindow.is_floating || NiriService.inOverview || IdleService.isShellLocked)
                        return;
                    if (sampler.running) {
                        restart();
                        return;
                    }
                    const tileHeight = unit.activeWindow.layout?.tile_size?.[1] ?? 0;
                    if (tileHeight <= 0)
                        return;
                    sampler.windowId = unit.activeWindow.id;
                    sampler.tileHeight = tileHeight;
                    sampler.command = ["python3", root.script, unit.screenName, String(unit.modelData.height - tileHeight), String(unit.modelData.height)];
                    sampler.running = true;
                }
            }

            Process {
                id: sampler
                property var windowId: null
                property real tileHeight: 0

                stdout: StdioCollector {
                    onStreamFinished: {
                        if (!text.trim() || !unit.maximized)
                            return;
                        // Drop the result if focus or the window's position changed while capturing.
                        if (unit.activeWindow.id !== sampler.windowId || unit.activeWindow.layout?.tile_size?.[1] !== sampler.tileHeight)
                            return;
                        if (unit.following) {
                            unit.liveRow = {
                                id: sampler.windowId,
                                strip: JSON.parse(text).strip
                            };
                            settle.interval = 20;
                            settle.restart();
                            return;
                        }
                        unit.triesLeft--;
                        if (text !== unit.lastText && unit.triesLeft > 0) {
                            unit.lastText = text;
                            settle.interval = 100;
                            settle.restart();
                            return;
                        }
                        root.remember(sampler.windowId, JSON.parse(text));
                        unit.liveRow = null;
                    }
                }
                stderr: StdioCollector {
                    onStreamFinished: if (text.trim())
                        console.warn("titlebarSync:", text.trim())
                }
            }

            // Translucent windows show the wallpaper, so sample again once its transition is over.
            readonly property string wallpaper: SessionData.getMonitorWallpaper(screenName) ?? ""
            onWallpaperChanged: {
                root.forgetHidden();
                wallpaperSettle.wait(SessionData.wallpaperTransition === "none" ? 0 : SessionData.wallpaperTransitionDuration);
            }

            Timer {
                id: wallpaperSettle
                property real endsAt: 0

                // Never shortens a wait that is already running.
                function wait(ms) {
                    endsAt = Math.max(endsAt, Date.now() + ms + 400);
                    interval = Math.max(1, endsAt - Date.now());
                    restart();
                    unit.following = !Theme.reduceMotion;
                    unit.schedule();
                    settle.interval = 20;
                }
                onTriggered: {
                    unit.following = false;
                    unit.schedule();
                }
            }

            // Apps recolor themselves after the theme is regenerated.
            Connections {
                target: Theme
                function onMatugenCompleted(mode, result) {
                    if (result !== "success")
                        return;
                    root.forgetHidden();
                    wallpaperSettle.wait(600);
                }
            }

            Connections {
                target: NiriService
                function onInOverviewChanged() {
                    unit.schedule();
                }
            }

            // Runtime-only: replaces the live window's config, never SettingsData.
            // Follows barItem.barConfig, so bar settings changes still come through.
            // Widget pills go transparent too, unless the widget text needs them to stay readable.
            readonly property bool clearPills: color !== "" && root.contrast(Qt.color(color), Theme.surfaceText) >= 4.5
            readonly property var wantedConfig: {
                const base = barItem?.barConfig ?? null;
                if (!base || color === "")
                    return base;
                return Object.assign({}, base, {
                    surfaceColor: "custom",
                    surfaceCustomColor: color
                }, clearPills ? {
                    widgetFollowInterfaceStyle: false,
                    widgetTransparency: 0
                } : {});
            }
            onWantedConfigChanged: apply()
            onBarWindowChanged: {
                apply();
                attachStrip();
            }

            // The bar's background item (BarSurface) has no id reachable from here, so find it by shape.
            function findSurface(item) {
                if (!item)
                    return null;
                if (item.chromeRect !== undefined && item.shapeTarget !== undefined && item.wingsPaintedElsewhere !== undefined)
                    return item;
                for (const child of item.children) {
                    const found = findSurface(child);
                    if (found)
                        return found;
                }
                return null;
            }

            function attachStrip() {
                stripItem?.destroy();
                stripItem = null;
                const surface = findSurface(barWindow?.contentItem);
                if (surface)
                    stripItem = stripComponent.createObject(surface, {
                        surface: surface,
                        unit: unit
                    });
                else if (barWindow)
                    console.warn("titlebarSync: bar background not found, using a flat color");
            }

            function apply() {
                if (barWindow && wantedConfig)
                    barWindow.barConfig = wantedConfig;
            }

            // Hand the property back to a live binding owned by the bar itself.
            Component.onDestruction: {
                stripItem?.destroy();
                if (barWindow)
                    handBack.createObject(barWindow.rootWindow, {
                        target: barWindow
                    });
            }
        }
    }

    // The sampled row, one image pixel per screen pixel, stretched down the bar behind its widgets.
    Component {
        id: stripComponent

        Item {
            id: stripRoot

            property var surface
            property var unit
            readonly property string wanted: unit?.strip ?? ""
            readonly property var windowId: unit?.activeWindow?.id ?? null
            property var shownWindowId: null
            property bool blend: false

            // Two layers take turns: the next row loads while hidden, so the visible one never blanks.
            property Image front: layerA
            readonly property Image back: front === layerA ? layerB : layerA

            width: surface?.chromeRect.width ?? 0
            height: surface?.chromeRect.height ?? 0
            visible: wanted !== "" && front.status === Image.Ready

            onWantedChanged: Qt.callLater(show)
            Component.onCompleted: show()

            // Blend changes within one window; switch instantly between windows.
            function show() {
                if (wanted === "") {
                    shownWindowId = null;
                    return;
                }
                blend = shownWindowId === windowId && !Theme.reduceMotion;
                // A blend in progress finishes first, then picks up the latest row.
                if (fade.running) {
                    if (blend)
                        return;
                    fade.stop();
                    swap();
                }
                shownWindowId = windowId;
                if (String(front.source) === wanted)
                    return;
                back.opacity = 0;
                back.source = wanted;
                reveal();
            }

            function reveal() {
                if (fade.running || back.status !== Image.Ready || String(back.source) !== wanted)
                    return;
                front.z = 0;
                back.z = 1;
                if (blend) {
                    fade.target = back;
                    fade.start();
                } else {
                    swap();
                }
            }

            function swap() {
                back.opacity = 1;
                front = back;
            }

            component Row: Image {
                anchors.fill: parent
                fillMode: Image.Stretch
                smooth: false
                cache: false
                onStatusChanged: if (this === stripRoot.back)
                    stripRoot.reveal()
            }

            Row {
                id: layerA
            }

            Row {
                id: layerB
                opacity: 0
            }

            NumberAnimation {
                id: fade
                property: "opacity"
                from: 0
                to: 1
                duration: stripRoot.unit?.following ? 100 : 200
                onFinished: {
                    stripRoot.swap();
                    stripRoot.show();
                }
            }
        }
    }

    Component {
        id: handBack

        Binding {
            property: "barConfig"
            value: target?.rootWindow?.barConfig
            restoreMode: Binding.RestoreNone
        }
    }
}
