import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import Quickshell
import qs.Core
import qs.Core.Components
import qs.Core.Services

AppSidebar {
    id: sidebarRoot

    property int activeTab: 0
    property string searchQuery: ""

    signal tabClicked(int index)

    function matchesSearch(label, keywords) {
        if (!searchQuery || searchQuery.trim() === "")
            return true;
        let q = searchQuery.trim().toLowerCase();
        if (label.toLowerCase().indexOf(q) !== -1)
            return true;
        return keywords ? keywords.toLowerCase().indexOf(q) !== -1 : false;
    }

    headerIcon: "slider"
    title: "Settings"
    subtitle: "v" + Constants.appVersion

    ThemedSearchBar {
        id: navSearch

        Layout.fillWidth: true
        Layout.leftMargin: Constants.sizeSm
        Layout.rightMargin: Constants.sizeSm
        Layout.bottomMargin: Constants.sizeXs
        placeholderText: "Filter settings..."
        onTextChanged: sidebarRoot.searchQuery = text
    }

    // Section 1: DESKTOP
    SidebarSectionLabel {
        text: "DESKTOP"
        visible: sidebarRoot.searchQuery.trim() === ""
    }

    // Appearance (Tab 0)
    SidebarNavItem {
        iconName: "color-palette"
        labelText: "Appearance"
        visible: sidebarRoot.matchesSearch(labelText, "theme colors palette dark light font opacity transparency")
        isActive: sidebarRoot.activeTab === 0
        onRowClicked: sidebarRoot.tabClicked(0)
    }

    // Wallpaper (Tab 8)
    SidebarNavItem {
        iconName: "picture"
        labelText: "Wallpaper"
        visible: sidebarRoot.matchesSearch(labelText, "location folder shuffle transition crop scaling")
        isActive: sidebarRoot.activeTab === 8
        onRowClicked: sidebarRoot.tabClicked(8)
    }

    // Desktop Bar (Tab 1)
    SidebarNavItem {
        iconName: "bar"
        labelText: "Desktop Bar"
        visible: sidebarRoot.matchesSearch(labelText, "convex island gpu igpu dgpu clock workspaces stats media polling")
        isActive: sidebarRoot.activeTab === 1
        onRowClicked: sidebarRoot.tabClicked(1)
    }

    // Visual Effects (Tab 2)
    SidebarNavItem {
        iconName: "sparkles"
        labelText: "Visual Effects"
        visible: sidebarRoot.matchesSearch(labelText, "animations blur shadows opacity night light temperature caffeine idle lock sleep suspend dpms")
        isActive: sidebarRoot.activeTab === 2
        onRowClicked: sidebarRoot.tabClicked(2)
    }

    // Windows & Display (Tab 3)
    SidebarNavItem {
        iconName: "monitor"
        labelText: "Windows & Display"
        visible: sidebarRoot.matchesSearch(labelText, "monitors resolution refresh rate scale gaps rounding border")
        isActive: sidebarRoot.activeTab === 3
        onRowClicked: sidebarRoot.tabClicked(3)
    }

    // Section 2: INPUT & HARDWARE
    SidebarSectionLabel {
        text: "INPUT & HARDWARE"
        sectionTopMargin: Constants.sizeSm
        visible: sidebarRoot.searchQuery.trim() === ""
    }

    // Mouse & Touchpad (Tab 5)
    SidebarNavItem {
        iconName: "cursor"
        labelText: "Mouse & Touchpad"
        visible: sidebarRoot.matchesSearch(labelText, "dpi sensitivity acceleration scroll cursor theme size touchpad tap")
        isActive: sidebarRoot.activeTab === 5
        onRowClicked: sidebarRoot.tabClicked(5)
    }

    // Keyboard & Clipboard (Tab 6)
    SidebarNavItem {
        iconName: "keyboard"
        labelText: "Keyboard & Clipboard"
        visible: sidebarRoot.matchesSearch(labelText, "layout xkb history cliphist")
        isActive: sidebarRoot.activeTab === 6
        onRowClicked: sidebarRoot.tabClicked(6)
    }

    // Keybinds (Tab 10)
    SidebarNavItem {
        iconName: "command"
        labelText: "Keybinds"
        visible: sidebarRoot.matchesSearch(labelText, "shortcuts hotkeys bindings super keybinds")
        isActive: sidebarRoot.activeTab === 10
        onRowClicked: sidebarRoot.tabClicked(10)
    }

    // Section 3: MANAGEMENT
    SidebarSectionLabel {
        text: "MANAGEMENT"
        sectionTopMargin: Constants.sizeSm
        visible: sidebarRoot.searchQuery.trim() === ""
    }

    // Integrations & Apps (Tab 4)
    SidebarNavItem {
        iconName: "apps"
        labelText: "Integrations & Apps"
        visible: sidebarRoot.matchesSearch(labelText, "browser github quotes typing sound")
        isActive: sidebarRoot.activeTab === 4
        onRowClicked: sidebarRoot.tabClicked(4)
    }

    // Screen Time (Tab 9)
    SidebarNavItem {
        iconName: "clock"
        labelText: "Screen Time"
        visible: sidebarRoot.matchesSearch(labelText, "screen time app usage tracker statistics today")
        isActive: sidebarRoot.activeTab === 9
        onRowClicked: sidebarRoot.tabClicked(9)
    }

    // Section 4: ABOUT
    SidebarSectionLabel {
        text: "ABOUT"
        sectionTopMargin: Constants.sizeSm
        visible: sidebarRoot.searchQuery.trim() === ""
    }

    // About System (Tab 7 - System Info)
    SidebarNavItem {
        iconName: "info"
        labelText: "About System"
        visible: sidebarRoot.matchesSearch(labelText, "hardware cpu gpu ram kernel updates version")
        isActive: sidebarRoot.activeTab === 7
        onRowClicked: sidebarRoot.tabClicked(7)
    }

    Item {
        Layout.preferredHeight: Constants.sizeMd
    }

}
