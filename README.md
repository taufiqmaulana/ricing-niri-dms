# ricing-niri-dms

My [niri](https://github.com/YaLTeR/niri) desktop with
[DankMaterialShell](https://github.com/AvengeMedia/DankMaterialShell) (DMS).
In use with niri 26.04 and DMS 2.2.1 on Arch Linux.

[![Demo: depth wallpaper, Today card, scrolling windows, bar matching a maximized window, control center, DMS settings](assets/demo.webp)](assets/demo.mp4)

Click the preview for the [full quality video](assets/demo.mp4) (50 seconds, no sound).

## Contents

`config/` mirrors `~/.config`:

| Path | What it is |
| --- | --- |
| `niri/config.kdl` | Main niri config: binds, window rules, blur, animations |
| `niri/dms/` | Fragments managed by DMS. `config.kdl` includes binds, outputs, window rules and layout |
| `DankMaterialShell/settings.json` | Bar, control center, theme and widget settings |
| `DankMaterialShell/plugins/titlebarSync/` | My own plugin: extends the top edge of the maximized window, gradient included, into the bar and hides the widget pills when the text stays readable |
| `DankMaterialShell/plugins/deskClock/` | My own plugin: desktop clock that shows only the time, in tall digits. Uses the Inter font |
| `DankMaterialShell/plugins/thinSliders/` | My own plugin: makes the standard DMS sliders thinner, without patching DMS |
| `DankMaterialShell/plugins/todayPanel/` | My own plugin: desktop card with the date, weather, tasks, Claude Code token use and system vitals. DMS keeps widget positions outside these files, so place it with `dms ipc call desktopWidget edit` |
| `DankMaterialShell/plugins.lock.json` | Third-party plugins and their pinned commits |
| `DankMaterialShell/themes/` | Installed DMS themes |
| `kitty/`, `alacritty/` | Terminals, using the colors DMS generates |
| `tide-island/` | Tide Island settings and niri shortcuts |
| `systemd/user/whatsapp-widget.service` | Starts the WhatsApp toggle widget after DMS |

## Install

```sh
git clone https://github.com/taufiqmaulana/ricing-niri-dms.git
cd ricing-niri-dms
./install.sh
```

The script copies files, saves any file it changes as `<file>.bak.<timestamp>`,
then clones the third-party plugins. Plugins that already
exist are left alone.

After installing:

- Edit `~/.config/niri/dms/outputs.kdl`; it describes my monitors.
- `Mod+B` opens a specific Chrome profile; change it in `niri/dms/binds.kdl`.
- The depthscape plugin has a Rust engine that must be compiled; see the README in
  `~/.config/DankMaterialShell/plugins/depthscape`.
- Check the config with `niri validate`.

## Not included

- Private niri settings. Put yours in `~/.config/niri/local.kdl`, which is
  included if it exists and ignored by git.
- Wallpapers, and the login sound (`~/.startup.mp3`, played if it exists).
- The `whatsapp-widget` binary and Tide Island itself.
- Color files that DMS generates from the wallpaper for terminals and GTK.

## Credits

Third-party plugins are listed with their repositories in `plugins.lock.json`.
Themes carry their author in each `theme.json`. The launcher icon is from
[SVG Repo](https://www.svgrepo.com).
