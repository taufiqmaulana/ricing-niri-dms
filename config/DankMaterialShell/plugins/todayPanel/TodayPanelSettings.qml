import QtQuick
import qs.Common
import qs.Modules.Plugins

PluginSettings {
    pluginId: "todayPanel"

    SliderSetting {
        settingKey: "backgroundOpacity"
        label: "Background Opacity"
        defaultValue: 88
        minimum: 40
        maximum: 100
        unit: "%"
    }

    ToggleSetting {
        settingKey: "showWeather"
        label: "Show Weather"
        defaultValue: true
    }

    ToggleSetting {
        settingKey: "showSystem"
        label: "Show System Vitals"
        description: "CPU, memory, disk and battery. Click them to open the process list."
        defaultValue: true
    }
}
