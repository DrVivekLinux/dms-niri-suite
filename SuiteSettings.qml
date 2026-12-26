import QtQuick
import Quickshell
import qs.Common
import qs.Services
import qs.DCommon.Widgets
import qs.Modules.Plugins

PluginSettings {
    id: root
    pluginId: "niriSuite"

    property bool focusFollowsMouseDetected: Boolean(PluginService.getGlobalVar(root.pluginId, "focusFollowsMouseDetected", false))
    property bool keybindsCopied: false

    readonly property string keybindsSnippet: [
        "binds {",
        "    Mod+Shift+F      { spawn \"dms\" \"ipc\" \"call\" \"niriSuite\" \"toggle\"; }",
        "    Mod+M            { spawn \"dms\" \"ipc\" \"call\" \"niriSuite\" \"minimizeFocused\"; }",
        "    Mod+Shift+M      { spawn \"dms\" \"ipc\" \"call\" \"niriSuite\" \"maximizeFocused\"; }",
        "    Mod+Ctrl+Left    { spawn \"dms\" \"ipc\" \"call\" \"niriSuite\" \"snapLeft\"; }",
        "    Mod+Ctrl+Right   { spawn \"dms\" \"ipc\" \"call\" \"niriSuite\" \"snapRight\"; }",
        "    Mod+Ctrl+C       { spawn \"dms\" \"ipc\" \"call\" \"niriSuite\" \"snapCenter\"; }",
        "    Mod+Ctrl+T       { spawn \"dms\" \"ipc\" \"call\" \"niriSuite\" \"cascadeAll\"; }",
        "}"
    ].join("\n")

    Timer {
        id: copyResetTimer
        interval: 2000
        repeat: false
        onTriggered: root.keybindsCopied = false
    }

    component LiveSliderSetting : Column {
        id: lsRoot

        property var host: null
        required property string settingKey
        required property string label
        property string description: ""
        property int defaultValue: 0
        property int value: defaultValue
        property int minimum: 0
        property int maximum: 100
        property string unit: ""
        property string zeroLabel: ""
        property string startIcon: ""
        property bool _loading: false

        readonly property string formattedReadout: (zeroLabel !== "" && value === 0) ? zeroLabel : (value + unit)

        width: parent ? parent.width : 0
        spacing: Theme.spacingS

        function loadValue() {
            if (host && host.pluginService) {
                const loaded = host.loadValue(settingKey, defaultValue);
                const numeric = Math.round(Number(loaded ?? defaultValue));
                if (Number.isFinite(numeric)) {
                    const clamped = Math.max(minimum, Math.min(maximum, numeric));
                    if (clamped !== value) {
                        _loading = true;
                        value = clamped;
                        _loading = false;
                    }
                }
            }
        }

        Component.onCompleted: {
            loadValue();
        }

        Row {
            width: parent.width
            spacing: Theme.spacingS

            StyledText {
                text: lsRoot.label
                width: Math.max(0, parent.width - readoutPill.implicitWidth - Theme.spacingS)
                font.pixelSize: Theme.fontSizeMedium
                font.weight: Theme.fontWeightMedium
                color: Theme.surfaceText
                elide: Text.ElideRight
                anchors.verticalCenter: parent.verticalCenter
            }

            StyledRect {
                id: readoutPill
                radius: Theme.cornerRadiusSmall
                color: Theme.withAlpha(Theme.primary, 0.14)
                border.width: 1
                border.color: Theme.withAlpha(Theme.primary, 0.35)
                implicitWidth: readoutText.implicitWidth + Theme.spacingS * 1.5
                implicitHeight: readoutText.implicitHeight + Theme.spacingXXS * 2
                anchors.verticalCenter: parent.verticalCenter

                StyledText {
                    id: readoutText
                    anchors.centerIn: parent
                    text: lsRoot.formattedReadout
                    font.family: Theme.monoFontFamily
                    font.pixelSize: Theme.fontSizeSmall
                    font.weight: Theme.fontWeightMedium
                    color: Theme.primary
                }
            }
        }

        StyledText {
            text: lsRoot.description
            font.pixelSize: Theme.fontSizeSmall
            color: Theme.surfaceVariantText
            width: parent.width
            wrapMode: Text.WordWrap
            visible: lsRoot.description !== ""
        }

        DSlider {
            upDownKeysStep: false
            width: parent.width
            value: lsRoot.value
            minimum: lsRoot.minimum
            maximum: lsRoot.maximum
            startIcon: lsRoot.startIcon
            unit: lsRoot.unit
            wheelEnabled: false
            onSliderValueChanged: newValue => {
                if (lsRoot._loading || newValue === lsRoot.value)
                    return;
                lsRoot.value = newValue;
                if (lsRoot.host) {
                    lsRoot.host.saveValue(lsRoot.settingKey, newValue);
                }
            }
        }
    }

    Connections {
        target: PluginService
        function onGlobalVarChanged(changedPluginId, varName) {
            if (changedPluginId === root.pluginId && varName === "focusFollowsMouseDetected") {
                root.focusFollowsMouseDetected = Boolean(PluginService.getGlobalVar(root.pluginId, "focusFollowsMouseDetected", false));
            }
        }
    }

    // Pure-info DMS restart notice (native Theme tokens, zero hardcoded colors, registry-safe)
    StyledRect {
        width: parent.width
        radius: Theme.cornerRadius
        color: Theme.surfaceContainerHigh
        border.width: 1
        border.color: Theme.outlineVariant
        implicitHeight: restartNoteContent.implicitHeight + Theme.spacingM * 2

        Row {
            id: restartNoteContent
            anchors.fill: parent
            anchors.margins: Theme.spacingM
            spacing: Theme.spacingS

            DIcon {
                name: "info"
                size: Theme.iconSizeMedium
                color: Theme.primary
                anchors.top: parent.top
            }

            StyledText {
                width: parent.width - Theme.iconSizeMedium - Theme.spacingS
                text: "After changing plugin settings, restart DMS (systemctl --user restart dms.service) to ensure all changes and Niri rules apply cleanly."
                font.pixelSize: Theme.fontSizeSmall
                color: Theme.surfaceText
                wrapMode: Text.WordWrap
                anchors.verticalCenter: parent.verticalCenter
            }
        }
    }

    // Contextual warning banner when Niri's focus-follows-mouse is uncommented
    StyledRect {
        width: parent.width
        visible: root.focusFollowsMouseDetected
        radius: Theme.cornerRadius
        color: Theme.withAlpha(Theme.warning, 0.12)
        border.width: 1
        border.color: Theme.withAlpha(Theme.warning, 0.45)
        implicitHeight: ffmWarnContent.implicitHeight + Theme.spacingM * 2

        Row {
            id: ffmWarnContent
            anchors.fill: parent
            anchors.margins: Theme.spacingM
            spacing: Theme.spacingS

            DIcon {
                name: "warning"
                size: Theme.iconSizeMedium
                color: Theme.warning
                anchors.top: parent.top
            }

            Column {
                width: parent.width - Theme.iconSizeMedium - Theme.spacingS
                spacing: Theme.spacingXXS

                StyledText {
                    width: parent.width
                    text: "Focus Follows Mouse Detected"
                    font.pixelSize: Theme.fontSizeMedium
                    font.weight: Theme.fontWeightMedium
                    color: Theme.warning
                    wrapMode: Text.WordWrap
                }

                StyledText {
                    width: parent.width
                    text: "Niri's focus-follows-mouse setting clashes with floating windows and the attached control tab. Comment out or remove focus-follows-mouse in ~/.config/niri/config.kdl for the best experience."
                    font.pixelSize: Theme.fontSizeSmall
                    color: Theme.surfaceText
                    wrapMode: Text.WordWrap
                }
            }
        }
    }

    StyledText {
        width: parent.width
        text: "Layout Mode"
        font.pixelSize: Theme.fontSizeLarge
        font.weight: Theme.fontWeightMedium
        color: Theme.surfaceText
    }

    SelectionSetting {
        settingKey: "modeScope"
        label: "Mode Scope"
        description: "Track Scrolling vs. Floating mode per workspace or apply it globally across all workspaces"
        options: [
            {
                label: "Per workspace",
                value: "per-workspace"
            },
            {
                label: "Global",
                value: "global"
            }
        ]
        defaultValue: "per-workspace"
    }

    SelectionSetting {
        id: minimizeTargetSetting
        settingKey: "minimizeTarget"
        label: "Minimize Destination"
        description: "Choose where minimized windows appear (stashed on 'scratchpad:dms-minimized', hidden from workspace dots)"
        options: [
            {
                label: "Dock",
                value: "dock"
            },
            {
                label: "Bar panel",
                value: "panel"
            },
            {
                label: "Widget popout",
                value: "popout"
            }
        ]
        defaultValue: "dock"
    }

    SelectionSetting {
        settingKey: "restoreDestination"
        label: "Restore Destination"
        description: "Choose which workspace minimized windows return to when restored via plugin or hotkey"
        options: [
            {
                label: "Current workspace",
                value: "current"
            },
            {
                label: "Original workspace",
                value: "origin"
            }
        ]
        defaultValue: "current"
    }

    StyledText {
        width: parent.width
        visible: minimizeTargetSetting.value === "dock"
        text: "Stashed windows use 'scratchpad:dms-minimized', so DankBar hides them from the workspace strip while DMS Dock keeps them visible. Right-click a grouped Dock icon to pick a specific window, or enable the fallback badge below for the plugin's window picker."
        font.pixelSize: Theme.fontSizeSmall
        color: Theme.surfaceVariantText
        wrapMode: Text.WordWrap
    }

    ToggleSetting {
        settingKey: "showDockFallbackBadge"
        label: "Show Minimized Picker Badge"
        description: "Show a compact count badge on the bar even when Minimize Destination is Dock (click to open the window picker)"
        defaultValue: false
        visible: minimizeTargetSetting.value === "dock"
    }

    StyledText {
        width: parent.width
        text: "Bar Widget"
        font.pixelSize: Theme.fontSizeLarge
        font.weight: Theme.fontWeightMedium
        color: Theme.surfaceText
        topPadding: Theme.spacingS
    }

    SelectionSetting {
        settingKey: "barDisplayStyle"
        label: "Bar Mode Switch Style"
        description: "Choose a 2-segment Scroll/Float icon switch, single icon with label, or active icon only"
        options: [
            {
                label: "Segmented (Scroll | Float icons)",
                value: "segmented"
            },
            {
                label: "Icon + Label",
                value: "label"
            },
            {
                label: "Active Icon Only",
                value: "icon"
            }
        ]
        defaultValue: "segmented"
    }

    ToggleSetting {
        settingKey: "showWindowControls"
        label: "Show Floating Window Controls"
        description: "Show compact Minimize, Maximize, and Close buttons in DankBar when the floating control pill is disabled"
        defaultValue: true
    }

    StyledText {
        width: parent.width
        text: "Window Decorations & Style"
        font.pixelSize: Theme.fontSizeLarge
        font.weight: Theme.fontWeightMedium
        color: Theme.surfaceText
        topPadding: Theme.spacingS
    }

    ToggleSetting {
        id: csdSyncSetting
        settingKey: "csdSyncEnabled"
        label: "Sync GTK / CSD Window Buttons"
        description: "Hide native GTK headerbar buttons in Scrolling mode and whenever the Floating Window Pill is enabled (to avoid duplicate buttons); restores your original layout when disabled"
        defaultValue: true
    }

    SelectionSetting {
        settingKey: "windowStylePreset"
        label: "Window Controls Style"
        description: "Choose COSMIC right-aligned monochrome controls or macOS left-aligned traffic-light controls (native GTK minimize is omitted because Niri ignores Wayland minimize requests; use the plugin button or Mod+M)"
        options: [
            {
                label: "COSMIC",
                value: "cosmic"
            },
            {
                label: "macOS",
                value: "macos"
            }
        ]
        defaultValue: "cosmic"
    }

    StyledText {
        width: parent.width
        text: "Floating Window Pill"
        font.pixelSize: Theme.fontSizeLarge
        font.weight: Theme.fontWeightMedium
        color: Theme.surfaceText
        topPadding: Theme.spacingS
    }

    ToggleSetting {
        id: floatingPillSetting
        settingKey: "floatingPillEnabled"
        label: "Show Floating Window Control Pill"
        description: "Float a compact 3-button control capsule above the focused floating window (auto-hides redundant DankBar and GTK buttons)"
        defaultValue: true
    }

    SelectionSetting {
        id: floatingStyleSetting
        settingKey: "floatingPillStyle"
        label: "Control Overlay Style"
        description: "Choose a flush sticky ear tab or a detached floating pill"
        options: [
            {
                label: "Sticky Tab",
                value: "sticky-tab"
            },
            {
                label: "Floating Pill",
                value: "floating-pill"
            }
        ]
        defaultValue: "sticky-tab"
        visible: floatingPillSetting.value
    }

    SelectionSetting {
        settingKey: "floatingPillColorMode"
        label: "Overlay Appearance"
        description: "Match or continue Niri's active border, use a neutral surface, or apply a subtle accent tint"
        options: [
            {
                label: "Border Match",
                value: "border"
            },
            {
                label: "Outline",
                value: "outline"
            },
            {
                label: "Tinted",
                value: "tinted"
            },
            {
                label: "Surface",
                value: "surface"
            }
        ]
        defaultValue: "outline"
        visible: floatingPillSetting.value
    }

    SelectionSetting {
        settingKey: "floatingPillPosition"
        label: "Pill Position"
        description: "Horizontal alignment along the focused floating window's top edge"
        options: [
            {
                label: "Top right",
                value: "top-right"
            },
            {
                label: "Top center",
                value: "top-center"
            },
            {
                label: "Top left",
                value: "top-left"
            }
        ]
        defaultValue: "top-right"
        visible: floatingPillSetting.value
    }

    LiveSliderSetting {
        host: root
        settingKey: "floatingPillYOffset"
        label: "Vertical Offset"
        description: "Fine-tune gap above the focused floating window (0 = default 6px gap)"
        defaultValue: 0
        minimum: -32
        maximum: 24
        unit: "px"
        startIcon: "height"
        visible: floatingPillSetting.value && floatingStyleSetting.value === "floating-pill"
    }

    ToggleSetting {
        settingKey: "floatingPillIdleFade"
        label: "Fade When Idle"
        description: "Subtly dim the overlay when not hovered (72% for Floating Pill, 86% for Sticky Tab)"
        defaultValue: false
        visible: floatingPillSetting.value
    }

    ToggleSetting {
        settingKey: "zenWhisperEnabled"
        label: "Idle Zen Whisper"
        description: "Softly dim the sticky tab after 2.5s of inactivity; wakes instantly on hover, drag, or focus change."
        defaultValue: false
        visible: floatingPillSetting.value
    }

    ToggleSetting {
        settingKey: "preventPanelCollision"
        label: "Prevent Top Bar Collision"
        description: "Keep floating windows below top bar with headroom for window controls (post-drag bounce-back, never fights active drags)"
        defaultValue: true
    }

    ToggleSetting {
        settingKey: "squareMaximizedCorners"
        label: "Square Corners When Maximized"
        description: "Remove rounded corners, border, and focus ring while a floating-maximized window is focused (auto-manages dms/niri-suite.kdl)"
        defaultValue: true
    }

    ToggleSetting {
        settingKey: "floatingShadowsEnabled"
        label: "Floating Window Elevation Shadows"
        description: "Legacy shadow flag (superseded by Floating Focus Shadows below)"
        defaultValue: false
        visible: false
    }

    ToggleSetting {
        settingKey: "snapHoverPreview"
        label: "Snap Hover Preview"
        description: "Show a translucent live desktop outline when hovering Left 50%, Center, or Right 50% in the Maximize snap popover"
        defaultValue: true
    }

    ToggleSetting {
        settingKey: "showModeSwitchHud"
        label: "Mode Switch HUD"
        description: "Display a brief centered badge below DankBar when toggling between Scroll and Float modes"
        defaultValue: true
    }

    ToggleSetting {
        settingKey: "floatingDepthShadows"
        label: "Floating Focus Shadows"
        description: "Apply softer elevation shadows to the focused floating window and calmer shadows to unfocused ones via dms/niri-suite.kdl"
        defaultValue: true
    }

    StyledText {
        width: parent.width
        text: "Window Shaders"
        font.pixelSize: Theme.fontSizeLarge
        font.weight: Theme.fontWeightMedium
        color: Theme.surfaceText
        topPadding: Theme.spacingS
    }

    StyledText {
        width: parent.width
        text: "Pick independent GLSL effects for open, close, and resize. Glow accents sync automatically with your active DMS accent color."
        font.pixelSize: Theme.fontSizeSmall
        color: Theme.surfaceVariantText
        wrapMode: Text.WordWrap
    }

    SelectionSetting {
        settingKey: "openShaderPreset"
        label: "Window Open Shader"
        description: "Niri GLSL reveal effect when opening a window"
        options: [
            { label: "Off (Niri Default)", value: "off" },
            { label: "Prism Glass", value: "prism" },
            { label: "Ember Burn", value: "ember" },
            { label: "CRT Snap-Off", value: "crt" },
            { label: "Portal Ripple", value: "portal" },
            { label: "Cyber Glitch", value: "glitch" },
            { label: "Laser Print", value: "laser" },
            { label: "Cinema Bokeh", value: "lens" },
            { label: "Singularity Vortex", value: "vortex" },
            { label: "Chromatic Warp", value: "warp" }
        ]
        defaultValue: "prism"
    }

    SelectionSetting {
        settingKey: "closeShaderPreset"
        label: "Window Close Shader"
        description: "Niri GLSL exit effect when closing a window"
        options: [
            { label: "Off (Niri Default)", value: "off" },
            { label: "Prism Glass", value: "prism" },
            { label: "Ember Burn", value: "ember" },
            { label: "CRT Snap-Off", value: "crt" },
            { label: "Portal Ripple", value: "portal" },
            { label: "Cyber Glitch", value: "glitch" },
            { label: "Laser Print", value: "laser" },
            { label: "Cinema Bokeh", value: "lens" },
            { label: "Singularity Vortex", value: "vortex" },
            { label: "Chromatic Warp", value: "warp" }
        ]
        defaultValue: "ember"
    }

    SelectionSetting {
        settingKey: "resizeShaderPreset"
        label: "Window Resize Shader"
        description: "Niri GLSL crossfade effect when resizing or snapping a window"
        options: [
            { label: "Off (Niri Default)", value: "off" },
            { label: "Prism Sheen", value: "prism" },
            { label: "Portal Ripple", value: "portal" },
            { label: "Cyber Glitch", value: "glitch" },
            { label: "Cinema Bokeh", value: "lens" },
            { label: "Chromatic Warp", value: "warp" }
        ]
        defaultValue: "prism"
    }

    SelectionSetting {
        settingKey: "minimizeRestoreStyle"
        label: "Minimize & Restore Animation"
        description: "Choose a 2-phase cubic S-curve Dock Genie, shader-matched window effects, or off"
        options: [
            { label: "True Dock Genie", value: "genie" },
            { label: "Match Open/Close Shader", value: "shader" },
            { label: "Off", value: "off" }
        ]
        defaultValue: "genie"
    }

    StyledText {
        width: parent.width
        text: "Floating Window Defaults"
        font.pixelSize: Theme.fontSizeLarge
        font.weight: Theme.fontWeightMedium
        color: Theme.surfaceText
        topPadding: Theme.spacingS
    }

    LiveSliderSetting {
        host: root
        settingKey: "defaultFloatWidth"
        label: "Default Floating Width"
        description: "Initial width percentage of the working area applied to auto-floated windows and mode switches"
        defaultValue: 75
        minimum: 25
        maximum: 100
        unit: "%"
        startIcon: "width"
    }

    LiveSliderSetting {
        host: root
        settingKey: "defaultFloatHeight"
        label: "Default Floating Height"
        description: "Initial height percentage of the working area applied to auto-floated windows and mode switches"
        defaultValue: 75
        minimum: 25
        maximum: 100
        unit: "%"
        startIcon: "height"
    }

    LiveSliderSetting {
        host: root
        settingKey: "cascadeOffset"
        label: "Cascade Offset"
        description: "Pixel step between newly opened floating windows (0 centers all windows)"
        defaultValue: 32
        minimum: 0
        maximum: 120
        unit: "px"
        zeroLabel: "Centered"
        startIcon: "layers"
    }

    StyledText {
        width: parent.width
        text: "Exclusions"
        font.pixelSize: Theme.fontSizeLarge
        font.weight: Theme.fontWeightMedium
        color: Theme.surfaceText
        topPadding: Theme.spacingS
    }

    StringSetting {
        settingKey: "excludedApps"
        label: "Excluded Apps (regex list)"
        description: "Comma-separated regular expressions matched against Niri app_id values to skip during mode switching and auto-float"
        placeholder: "^steam$, ^mpv$, picture-in-picture"
        defaultValue: ""
    }

    // Copyable Niri Keybinds Card
    StyledRect {
        width: parent.width
        radius: Theme.cornerRadius
        color: Theme.surfaceContainerHigh
        border.width: 1
        border.color: Theme.outlineVariant
        implicitHeight: keybindsCardContent.implicitHeight + Theme.spacingM * 2

        Column {
            id: keybindsCardContent
            anchors.fill: parent
            anchors.margins: Theme.spacingM
            spacing: Theme.spacingS

            Row {
                width: parent.width
                spacing: Theme.spacingS

                DIcon {
                    name: "keyboard"
                    size: Theme.iconSizeMedium
                    color: Theme.primary
                    anchors.verticalCenter: parent.verticalCenter
                }

                Column {
                    width: Math.max(0, parent.width - Theme.iconSizeMedium - copyBindsBtn.implicitWidth - Theme.spacingS * 2)
                    spacing: 2
                    anchors.verticalCenter: parent.verticalCenter

                    StyledText {
                        width: parent.width
                        text: "Niri Keybinds"
                        font.pixelSize: Theme.fontSizeMedium
                        font.weight: Theme.fontWeightMedium
                        color: Theme.surfaceText
                    }

                    StyledText {
                        width: parent.width
                        text: "Ready-to-paste bindings for ~/.config/niri/config.kdl"
                        font.pixelSize: Theme.fontSizeSmall
                        color: Theme.surfaceVariantText
                        wrapMode: Text.WordWrap
                    }
                }

                DActionButton {
                    id: copyBindsBtn
                    iconName: root.keybindsCopied ? "check" : "content_copy"
                    iconColor: root.keybindsCopied ? Theme.success : Theme.surfaceVariantText
                    tooltipText: root.keybindsCopied ? "Copied!" : "Copy keybinds"
                    anchors.verticalCenter: parent.verticalCenter
                    onClicked: {
                        Quickshell.execDetached(["dms", "cl", "copy", root.keybindsSnippet]);
                        root.keybindsCopied = true;
                        copyResetTimer.restart();
                    }
                }
            }

            StyledRect {
                width: parent.width
                radius: Theme.cornerRadiusSmall
                color: Theme.surfaceContainer
                border.width: 1
                border.color: Theme.withAlpha(Theme.outlineVariant, 0.6)
                clip: true
                implicitHeight: keybindsCodeText.implicitHeight + Theme.spacingS * 2

                Flickable {
                    anchors.fill: parent
                    anchors.margins: Theme.spacingS
                    contentWidth: keybindsCodeText.implicitWidth
                    contentHeight: keybindsCodeText.implicitHeight
                    flickableDirection: Flickable.HorizontalFlick
                    interactive: contentWidth > width
                    clip: true

                    StyledText {
                        id: keybindsCodeText
                        text: root.keybindsSnippet
                        font.family: Theme.monoFontFamily
                        font.pixelSize: Theme.fontSizeSmall
                        color: Theme.surfaceText
                        wrapMode: Text.NoWrap
                    }
                }
            }
        }
    }

    // Compact low-key recommendation when focus-follows-mouse is not detected
    StyledRect {
        width: parent.width
        visible: !root.focusFollowsMouseDetected
        radius: Theme.cornerRadiusSmall
        color: Theme.surfaceContainerHigh
        implicitHeight: ffmTipContent.implicitHeight + Theme.spacingS * 2

        Row {
            id: ffmTipContent
            anchors.fill: parent
            anchors.margins: Theme.spacingS
            spacing: Theme.spacingS

            DIcon {
                name: "info"
                size: Theme.iconSizeSmall
                color: Theme.surfaceVariantText
                anchors.verticalCenter: parent.verticalCenter
            }

            StyledText {
                width: parent.width - Theme.iconSizeSmall - Theme.spacingS
                text: "Tip: Keeping Niri's focus-follows-mouse disabled is recommended for Float mode and the attached control tab."
                font.pixelSize: Theme.fontSizeSmall
                color: Theme.surfaceVariantText
                wrapMode: Text.WordWrap
                anchors.verticalCenter: parent.verticalCenter
            }
        }
    }
}
