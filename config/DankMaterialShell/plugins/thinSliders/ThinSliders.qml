import QtQuick
import qs.Common
import qs.DCommon.Common as DC
import qs.Modules.Plugins

// DMS widgets read their sizes from Style.theme. This swaps in a view of the
// theme that answers differently for the names below and passes the rest through.
PluginComponent {
    id: root

    readonly property var sizes: ({
            sliderTrackHeightS: 10,  // DMS default 24
            sliderHandleHeightS: 22  // DMS default 36
        })
    property var thinTheme: null

    Component.onCompleted: {
        const overrides = sizes;
        thinTheme = new Proxy(Theme, {
            get: (theme, name) => name in overrides ? overrides[name] : theme[name]
        });
        DC.Style.theme = thinTheme;
    }
    Component.onDestruction: {
        if (DC.Style.theme === thinTheme)
            DC.Style.theme = Theme;
    }
}
