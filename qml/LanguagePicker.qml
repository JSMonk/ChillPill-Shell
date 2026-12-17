import Quickshell
import Quickshell.Io
import QtQuick
import QtQuick.Layouts

Item {
    id: root

    property bool shown: false
    signal closeRequested()

    property var layouts: []
    property int activeLayoutIndex: 0

    // XKB layout codes are read from Hyprland. These aliases only affect the
    // displayed three-letter labels; they do not define which layouts exist.
    readonly property var labelAliases: ({
        "us": "ENG", "gb": "ENG", "uk": "ENG",
        "ru": "RUS", "de": "DEU", "fr": "FRA",
        "es": "ESP", "it": "ITA", "pt": "POR",
        "br": "POR", "ua": "UKR", "pl": "POL",
        "nl": "NLD", "sv": "SWE", "no": "NOR",
        "da": "DAN", "fi": "FIN", "tr": "TUR",
        "jp": "JPN", "kr": "KOR", "cn": "CHN",
        "gr": "ELL", "cz": "CZE", "sk": "SLK",
        "hu": "HUN", "ro": "RON", "bg": "BUL",
        "il": "HEB", "ara": "ARA"
    })

    function layoutLabel(code) {
        const normalized = String(code).trim().toLowerCase()
        return labelAliases[normalized] || normalized.toUpperCase().slice(0, 3)
    }

    function normalizeKeymapName(name) {
        return String(name || "").toLowerCase().replace(/[^a-z0-9]/g, "")
    }

    function activeKeymapMatches(code, activeName) {
        const names = ({
            "us": ["englishus", "english"],
            "gb": ["englishuk", "englishgb", "english"],
            "uk": ["englishuk", "englishgb", "english"],
            "ru": ["russian"],
            "de": ["german"],
            "fr": ["french"],
            "es": ["spanish"],
            "it": ["italian"],
            "pt": ["portuguese"],
            "br": ["portuguese", "brazilian"],
            "ua": ["ukrainian"],
            "pl": ["polish"],
            "nl": ["dutch"],
            "sv": ["swedish"],
            "no": ["norwegian"],
            "da": ["danish"],
            "fi": ["finnish"],
            "tr": ["turkish"],
            "jp": ["japanese"],
            "kr": ["korean"],
            "cn": ["chinese"],
            "gr": ["greek"],
            "cz": ["czech"],
            "sk": ["slovak"],
            "hu": ["hungarian"],
            "ro": ["romanian"],
            "bg": ["bulgarian"],
            "il": ["hebrew"],
            "ara": ["arabic"]
        })
        const normalizedActive = normalizeKeymapName(activeName)
        const candidates = names[String(code).toLowerCase()] || []
        return candidates.some(name => normalizedActive.includes(name))
    }

    function updateLayouts(jsonText) {
        try {
            const devices = JSON.parse(jsonText)
            const keyboards = devices.keyboards || []
            const keyboard = keyboards.find(k => k.main) || keyboards[0]
            if (!keyboard || !keyboard.layout)
                return

            const configuredLayouts = String(keyboard.layout)
                .split(",")
                .map(code => code.trim())
                .filter(code => code.length > 0)

            const activeName = keyboard.active_keymap || ""
            const nextLayouts = configuredLayouts.map((code, index) => ({
                label: layoutLabel(code),
                keymap: code,
                index: index,
                active: activeKeymapMatches(code, activeName)
            }))

            layouts = nextLayouts
            const foundIndex = nextLayouts.findIndex(item => item.active)
            if (foundIndex >= 0)
                activeLayoutIndex = foundIndex
            else if (activeLayoutIndex >= nextLayouts.length)
                activeLayoutIndex = 0
        } catch (error) {
            console.warn("KeyboardLayout: couldn't parse hyprctl devices output:", error)
        }
    }

    function refreshLayouts() {
        layoutProbe.running = false
        layoutProbe.running = true
    }

    function switchLayout(index) {
        if (index < 0 || index >= layouts.length)
            return
        activeLayoutIndex = index
        Quickshell.execDetached(["hyprctl", "switchxkblayout", "all", String(index)])
        closeRequested()
    }

    onShownChanged: {
        if (shown) {
            refreshLayouts()
            root.forceActiveFocus()
        }
    }

    Process {
        id: layoutProbe
        command: ["hyprctl", "-j", "devices"]
        running: false
        stdout: StdioCollector {
            onStreamFinished: root.updateLayouts(text)
        }
    }

    // Keep the active indicator in sync with external changes, including
    // Hyprland shortcuts such as Super+Space, while this panel is visible.
    Timer {
        id: layoutRefreshTimer
        interval: 500
        repeat: true
        running: root.shown
        onTriggered: root.refreshLayouts()
    }

    focus: true
    Keys.onPressed: event => {
        if (event.key === Qt.Key_Escape) {
            root.closeRequested()
            event.accepted = true
            return
        }
        if (event.key === Qt.Key_Left || event.key === Qt.Key_Up) {
            if (root.layouts.length > 0)
                root.activeLayoutIndex = (root.activeLayoutIndex - 1 + root.layouts.length) % root.layouts.length
            event.accepted = true
        } else if (event.key === Qt.Key_Right || event.key === Qt.Key_Down || event.key === Qt.Key_Tab) {
            if (root.layouts.length > 0)
                root.activeLayoutIndex = (root.activeLayoutIndex + 1) % root.layouts.length
            event.accepted = true
        } else if (event.key === Qt.Key_Return || event.key === Qt.Key_Enter || event.key === Qt.Key_Space) {
            root.switchLayout(root.activeLayoutIndex)
            event.accepted = true
        }
    }

    implicitWidth: layoutRow.implicitWidth + 24
    implicitHeight: layoutRow.implicitHeight + 20

    RowLayout {
        id: layoutRow
        anchors.centerIn: parent
        spacing: 8

        Repeater {
            model: root.layouts

            delegate: Rectangle {
                required property var modelData
                required property int index

                implicitWidth: 38
                implicitHeight: 34
                radius: 9
                color: index === root.activeLayoutIndex ? Theme.bg4 : (mouseArea.containsMouse ? Theme.bg2 : "transparent")
                border.width: index === root.activeLayoutIndex ? 1.5 : 0.5
                border.color: index === root.activeLayoutIndex ? Theme.accent : Theme.borderBg3

                Text {
                    anchors.centerIn: parent
                    text: modelData.label
                    color: index === root.activeLayoutIndex ? Theme.fg1 : Theme.fg3
                    font.family: Theme.fontFamily
                    font.pixelSize: 10
                    font.weight: Font.Bold
                }

                MouseArea {
                    id: mouseArea
                    anchors.fill: parent
                    hoverEnabled: true
                    onClicked: root.switchLayout(index)
                }
            }
        }

        Text {
            visible: root.layouts.length === 0
            text: "…"
            color: Theme.fg3
            font.family: Theme.fontFamily
            font.pixelSize: 12
        }
    }
}
