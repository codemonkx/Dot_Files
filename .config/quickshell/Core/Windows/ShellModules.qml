import QtQuick
import qs.Core.Components
import qs.Modules.Clipboard
import qs.Modules.DisplaySwitcher
import qs.Modules.KeybindsCheatSheet
import qs.Modules.Launcher
import qs.Modules.LockScreen
import qs.Modules.PackageManager
import qs.Modules.Pomodoro
import qs.Modules.Settings
import qs.Modules.WallpaperSelector
import qs.Modules.WindowSwitcher

Item {
    id: root

    // Bar & media sockets
    WidgetLoader {
        widgetId: "dashboard"
    }

    WidgetLoader {
        widgetId: "controlCenter"
    }

    WidgetLoader {
        widgetId: "notificationsCenter"
    }

    WidgetLoader {
        widgetId: "calendar"
    }

    WidgetLoader {
        widgetId: "systemUsage"
    }

    // Application & drawer widgets
    WidgetLoader {
        widgetId: "launcher"

        sourceComponent: Component {
            Launcher {
            }

        }

    }

    WidgetLoader {
        widgetId: "clipboard"

        sourceComponent: Component {
            Clipboard {
            }

        }

    }

    WidgetLoader {
        widgetId: "wallpaper"

        sourceComponent: Component {
            WallpaperSelector {
            }

        }

    }

    WidgetLoader {
        widgetId: "screenshot"
    }

    WidgetLoader {
        widgetId: "powerMenu"
    }

    WidgetLoader {
        widgetId: "windowSwitcher"

        sourceComponent: Component {
            WindowSwitcher {
            }
        }
    }

    // Standalone application windows
    WidgetLoader {
        widgetId: "shell_keybinds"
        exclusive: false

        sourceComponent: Component {
            KeybindsCheatSheet {
            }

        }

    }

    WidgetLoader {
        widgetId: "shell_settings"
        exclusive: false

        sourceComponent: Component {
            Settings {
            }

        }

    }

    WidgetLoader {
        widgetId: "packagemanager"
        exclusive: false

        sourceComponent: Component {
            PackageManager {
            }

        }

    }

    WidgetLoader {
        widgetId: "pomodoro"
        exclusive: false

        sourceComponent: Component {
            Pomodoro {
            }

        }

    }

    LockScreen {
        id: lockScreen
    }

    DisplaySwitcher {
        id: displaySwitcher
    }

}
