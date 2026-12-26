import QtQuick
import qs.Common
import qs.Services
import qs.Widgets
import qs.DCommon.Widgets
import qs.Modules.Plugins

PluginComponent {
    id: root

    layerNamespacePlugin: "niri-suite"
    property var popoutService: null

    readonly property var daemon: (root.pluginService && root.pluginId && root.pluginService.pluginDaemonInstances)
        ? (root.pluginService.pluginDaemonInstances[root.pluginId] ?? null)
        : null

    // Shared reactive state published by SuiteDaemon via PluginService.setGlobalVar
    PluginGlobalVar {
        id: currentModeVar
        varName: "currentMode"
        defaultValue: "scroll"
    }

    PluginGlobalVar {
        id: activeWorkspaceIdVar
        varName: "activeWorkspaceId"
        defaultValue: -1
    }

    PluginGlobalVar {
        id: targetWindowVar
        varName: "targetWindow"
        defaultValue: null
    }

    PluginGlobalVar {
        id: minimizedListVar
        varName: "minimizedList"
        defaultValue: []
    }

    PluginGlobalVar {
        id: minimizedByAppVar
        varName: "minimizedByApp"
        defaultValue: ({})
    }

    PluginGlobalVar {
        id: minimizeTargetVar
        varName: "minimizeTarget"
        defaultValue: "dock"
    }

    PluginGlobalVar {
        id: modeScopeVar
        varName: "modeScope"
        defaultValue: "per-workspace"
    }

    PluginGlobalVar {
        id: streamConnectedVar
        varName: "streamConnected"
        defaultValue: false
    }

    PluginGlobalVar {
        id: windowStylePresetVar
        varName: "windowStylePreset"
        defaultValue: "cosmic"
    }

    PluginGlobalVar {
        id: floatingPillEnabledVar
        varName: "floatingPillEnabled"
        defaultValue: true
    }

    PluginGlobalVar {
        id: focusedWindowGeometryVar
        varName: "focusedWindowGeometry"
        defaultValue: ({ visible: false })
    }

    readonly property string currentMode: currentModeVar.value === "float" ? "float" : "scroll"
    readonly property bool isFloatingMode: currentMode === "float"
    readonly property int activeWorkspaceId: Number(activeWorkspaceIdVar.value ?? -1)
    // Bar buttons act on settledFocusedWindow (falls back to focusedWindow) to resist focus-follows-mouse grazes
    readonly property var targetWindow: targetWindowVar.value ?? null
    readonly property bool hasTargetWindow: targetWindow !== null && targetWindow.id !== undefined
    readonly property var minimizedList: Array.isArray(minimizedListVar.value) ? minimizedListVar.value : []
    readonly property var minimizedByApp: (minimizedByAppVar.value && typeof minimizedByAppVar.value === "object") ? minimizedByAppVar.value : ({})
    readonly property int minimizedCount: minimizedList.length
    readonly property string minimizeTarget: minimizeTargetVar.value || "dock"
    readonly property string modeScope: modeScopeVar.value || "per-workspace"
    readonly property bool streamConnected: Boolean(streamConnectedVar.value)
    readonly property string windowStylePreset: windowStylePresetVar.value === "macos" ? "macos" : "cosmic"
    readonly property bool isMacosStyle: windowStylePreset === "macos"
    readonly property bool floatingPillEnabled: floatingPillEnabledVar.value !== false
    readonly property bool floatingPillVisible: Boolean(focusedWindowGeometryVar.value && focusedWindowGeometryVar.value.visible)
    readonly property bool barControlsHiddenByPill: floatingPillEnabled && floatingPillVisible

    // User display settings (reactive via PluginComponent.pluginData)
    readonly property bool showWindowControls: root.pluginData?.showWindowControls !== undefined
        ? Boolean(root.pluginData.showWindowControls)
        : true
    readonly property string barDisplayStyle: (root.pluginData?.barDisplayStyle === "label" || root.pluginData?.barDisplayStyle === "icon")
        ? root.pluginData.barDisplayStyle
        : "segmented"
    readonly property bool showDockFallbackBadge: root.pluginData?.showDockFallbackBadge !== undefined
        ? Boolean(root.pluginData.showDockFallbackBadge)
        : false

    readonly property string modeIcon: isFloatingMode ? "picture_in_picture_alt" : "view_column"
    readonly property string modeLabel: isFloatingMode ? "Float" : "Scroll"
    readonly property string modeTooltip: isFloatingMode
        ? "Floating Mode — click to switch to Scrolling"
        : "Scrolling Mode — click to switch to Floating"
    readonly property color effectiveIconColor: isFloatingMode ? Theme.widgetActiveIconColor : Theme.widgetIconColor
    readonly property color effectiveTextColor: isFloatingMode ? Theme.widgetActiveTextColor : Theme.widgetTextColor
    readonly property int pillIconPx: root.iconSize > 0 ? root.iconSize : Theme.iconSizeSmall
    readonly property int actionIconPx: Math.max(12, root.pillIconPx - 3)
    readonly property int actionBtnSize: root.actionIconPx + Theme.spacingXS * 2
    // Borderless native DankBar segmented switch metrics (zero double-borders inside BarPill)
    readonly property int segInnerH: 20
    readonly property int segInnerW: 26
    readonly property int segGap: 2
    readonly property int segIconPx: 15

    // Collapsed app groups for compact inline "panel" minimized tray
    readonly property var panelMinimizedGroups: {
        const groups = [];
        const appKeys = Object.keys(root.minimizedByApp);
        for (let i = 0; i < appKeys.length; i++) {
            const entries = root.minimizedByApp[appKeys[i]];
            if (!Array.isArray(entries) || entries.length === 0)
                continue;
            groups.push({
                appId: entries[0].appId || "",
                count: entries.length,
                first: entries[0]
            });
        }
        return groups;
    }

    // Fallback pill actions; child buttons accept their own clicks directly
    pillClickAction: () => {
        root.toggleCurrentMode();
    }

    pillRightClickAction: () => {
        root.openFlowPopout();
    }

    // Control Center integration
    ccWidgetIcon: root.modeIcon
    ccWidgetPrimaryText: "Niri Flow"
    ccWidgetSecondaryText: root.isFloatingMode ? "Floating" : "Scrolling"
    ccWidgetIsActive: root.isFloatingMode
    onCcWidgetToggled: root.toggleCurrentMode()

    Component.onDestruction: {
        itemTooltip.hide();
    }

    function shortTitle(win, maxLen) {
        if (!win)
            return "";
        const raw = String(win.title || win.appId || "Untitled");
        const limit = maxLen || 32;
        return raw.length > limit ? raw.slice(0, limit - 1) + "…" : raw;
    }

    function actionTooltip(verb) {
        if (!root.hasTargetWindow)
            return verb;
        return verb + " \"" + shortTitle(root.targetWindow, 30) + "\"";
    }

    function originLabel(entry) {
        if (!entry)
            return "";
        if (entry.originName)
            return entry.originName;
        if (entry.originIdx !== undefined && entry.originIdx !== null && entry.originIdx > 0)
            return "WS " + entry.originIdx;
        return "";
    }

    function toggleCurrentMode() {
        if (root.daemon && typeof root.daemon.toggleMode === "function") {
            root.daemon.toggleMode(root.activeWorkspaceId);
        }
    }

    function setCurrentMode(mode) {
        if (root.daemon && typeof root.daemon.setMode === "function") {
            root.daemon.setMode(root.activeWorkspaceId, mode);
        }
    }

    function openFlowPopout() {
        itemTooltip.hide();
        const anchor = root.pillAnchor();
        if (!anchor)
            return;
        flowPopout.setTriggerPosition(
            anchor.trigger.x,
            anchor.trigger.y,
            anchor.trigger.width,
            root.section,
            anchor.screen,
            anchor.position,
            anchor.thickness,
            anchor.spacing,
            anchor.config,
            root
        );
        PopoutManager.requestPopout(flowPopout, undefined, root.popoutTriggerId + "-flow");
    }

    function showTooltipFor(targetItem, text) {
        if (!targetItem || !text)
            return;
        const pos = targetItem.mapToItem(null, targetItem.width / 2, targetItem.height + Theme.spacingXS);
        const screen = root.parentScreen || Screen;
        itemTooltip.show(text, pos.x, pos.y, screen, false, false);
    }

    function hideTooltip() {
        itemTooltip.hide();
    }

    DTooltip {
        id: itemTooltip
    }

    horizontalBarPill: Component {
        Row {
            id: pillRow
            spacing: Theme.spacingXS
            anchors.verticalCenter: parent.verticalCenter

            // Borderless segmented 2-icon toggle (outer BarPill is the only container)
            Item {
                id: segmentedModeSwitch
                visible: root.barDisplayStyle === "segmented"
                width: root.segInnerW * 2 + root.segGap
                height: root.segInnerH
                opacity: root.streamConnected ? 1.0 : 0.6
                anchors.verticalCenter: parent.verticalCenter

                // Sleek low-profile sliding highlight capsule
                Rectangle {
                    id: segThumb
                    x: !root.isFloatingMode ? 0 : (root.segInnerW + root.segGap)
                    y: 0
                    width: root.segInnerW
                    height: root.segInnerH
                    radius: height / 2
                    color: Theme.withAlpha(Theme.primary, 0.2)
                    border.width: 1
                    border.color: Theme.withAlpha(Theme.primary, 0.45)

                    Behavior on x {
                        enabled: !Theme.reduceMotion
                        NumberAnimation {
                            duration: 180
                            easing.type: Easing.OutCubic
                        }
                    }

                    Behavior on width {
                        enabled: !Theme.reduceMotion
                        NumberAnimation {
                            duration: 180
                            easing.type: Easing.OutCubic
                        }
                    }
                }

                // Left segment: Scrolling mode
                Item {
                    id: scrollSeg
                    x: 0
                    y: 0
                    width: root.segInnerW
                    height: root.segInnerH
                    scale: scrollSegMouse.pressed ? 0.95 : 1.0

                    Behavior on scale {
                        enabled: !Theme.reduceMotion
                        NumberAnimation { duration: 100; easing.type: Easing.OutCubic }
                    }

                    Rectangle {
                        anchors.fill: parent
                        radius: height / 2
                        color: (root.isFloatingMode && scrollSegMouse.containsMouse) ? Theme.surfaceHover : "transparent"
                    }

                    DIcon {
                        anchors.centerIn: parent
                        name: "view_column"
                        size: root.segIconPx
                        color: !root.isFloatingMode ? Theme.primary : Theme.widgetIconColor
                        opacity: !root.isFloatingMode ? 1.0 : 0.72

                        Behavior on color {
                            enabled: !Theme.reduceMotion
                            ColorAnimation { duration: 150 }
                        }
                    }

                    MouseArea {
                        id: scrollSegMouse
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onEntered: root.showTooltipFor(scrollSeg, !root.isFloatingMode ? "Scrolling Mode (Active)" : "Switch to Scrolling Mode")
                        onExited: root.hideTooltip()
                        onClicked: {
                            root.hideTooltip();
                            root.setCurrentMode("scroll");
                        }
                    }
                }

                // Right segment: Floating mode
                Item {
                    id: floatSeg
                    x: root.segInnerW + root.segGap
                    y: 0
                    width: root.segInnerW
                    height: root.segInnerH
                    scale: floatSegMouse.pressed ? 0.95 : 1.0

                    Behavior on scale {
                        enabled: !Theme.reduceMotion
                        NumberAnimation { duration: 100; easing.type: Easing.OutCubic }
                    }

                    Rectangle {
                        anchors.fill: parent
                        radius: height / 2
                        color: (!root.isFloatingMode && floatSegMouse.containsMouse) ? Theme.surfaceHover : "transparent"
                    }

                    DIcon {
                        anchors.centerIn: parent
                        name: "picture_in_picture_alt"
                        size: root.segIconPx
                        color: root.isFloatingMode ? Theme.primary : Theme.widgetIconColor
                        opacity: root.isFloatingMode ? 1.0 : 0.72

                        Behavior on color {
                            enabled: !Theme.reduceMotion
                            ColorAnimation { duration: 150 }
                        }
                    }

                    MouseArea {
                        id: floatSegMouse
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onEntered: root.showTooltipFor(floatSeg, root.isFloatingMode ? "Floating Mode (Active)" : "Switch to Floating Mode")
                        onExited: root.hideTooltip()
                        onClicked: {
                            root.hideTooltip();
                            root.setCurrentMode("float");
                        }
                    }
                }
            }

            // Single-mode toggle chip ("label" or "icon" style)
            Row {
                id: modeSection
                visible: root.barDisplayStyle !== "segmented"
                spacing: root.barDisplayStyle === "icon" ? 0 : Theme.spacingXS
                anchors.verticalCenter: parent.verticalCenter

                DIcon {
                    name: root.modeIcon
                    size: root.pillIconPx
                    color: root.effectiveIconColor
                    opacity: root.streamConnected ? 1.0 : 0.6
                    anchors.verticalCenter: parent.verticalCenter
                }

                StyledText {
                    visible: root.barDisplayStyle === "label"
                    text: root.modeLabel
                    color: root.effectiveTextColor
                    font.pixelSize: root.textSize
                    font.weight: Theme.fontWeightMedium
                    opacity: root.streamConnected ? 1.0 : 0.6
                    anchors.verticalCenter: parent.verticalCenter
                }

                HoverHandler {
                    id: modeHover
                    cursorShape: Qt.PointingHandCursor
                    onHoveredChanged: {
                        if (hovered) {
                            root.showTooltipFor(modeSection, root.modeTooltip);
                        } else {
                            root.hideTooltip();
                        }
                    }
                }
            }

            // Floating-mode active window controls (auto-hidden when the floating pill is visible)
            Row {
                id: windowControlsSection
                visible: opacity > 0.01
                opacity: (root.isFloatingMode && root.showWindowControls && root.hasTargetWindow && !root.barControlsHiddenByPill) ? 1.0 : 0.0
                spacing: Theme.spacingXXS
                anchors.verticalCenter: parent.verticalCenter

                Behavior on opacity {
                    enabled: !Theme.reduceMotion
                    NumberAnimation {
                        duration: 140
                        easing.type: Easing.OutCubic
                    }
                }

                Rectangle {
                    width: 1
                    height: Math.max(12, root.actionIconPx)
                    color: Theme.outlineVariant
                    opacity: 0.7
                    anchors.verticalCenter: parent.verticalCenter
                }

                // COSMIC preset: monochrome DIcon set (Minimize, Maximize, Close)
                Row {
                    id: cosmicControls
                    visible: !root.isMacosStyle
                    spacing: Theme.spacingXXS
                    anchors.verticalCenter: parent.verticalCenter

                    Rectangle {
                        id: minBtn
                        width: root.actionBtnSize
                        height: root.actionBtnSize
                        radius: Theme.cornerRadiusSmall
                        color: minMouse.containsMouse ? Theme.surfaceHover : "transparent"
                        anchors.verticalCenter: parent.verticalCenter

                        DIcon {
                            anchors.centerIn: parent
                            name: "minimize"
                            size: root.actionIconPx
                            color: root.effectiveIconColor
                        }

                        MouseArea {
                            id: minMouse
                            anchors.fill: parent
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onEntered: root.showTooltipFor(minBtn, root.actionTooltip("Minimize"))
                            onExited: root.hideTooltip()
                            onClicked: {
                                root.hideTooltip();
                                if (root.daemon)
                                    root.daemon.minimizeTargetWindow();
                            }
                        }
                    }

                    Rectangle {
                        id: maxBtn
                        width: root.actionBtnSize
                        height: root.actionBtnSize
                        radius: Theme.cornerRadiusSmall
                        color: maxMouse.containsMouse ? Theme.surfaceHover : "transparent"
                        anchors.verticalCenter: parent.verticalCenter

                        DIcon {
                            anchors.centerIn: parent
                            name: root.targetWindow?.isMaximized ? "close_fullscreen" : "open_in_full"
                            size: root.actionIconPx
                            color: root.effectiveIconColor
                        }

                        MouseArea {
                            id: maxMouse
                            anchors.fill: parent
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onEntered: root.showTooltipFor(maxBtn, root.actionTooltip(root.targetWindow?.isMaximized ? "Restore" : "Maximize"))
                            onExited: root.hideTooltip()
                            onClicked: {
                                root.hideTooltip();
                                if (root.daemon)
                                    root.daemon.maximizeTargetWindow();
                            }
                        }
                    }

                    Rectangle {
                        id: closeBtn
                        width: root.actionBtnSize
                        height: root.actionBtnSize
                        radius: Theme.cornerRadiusSmall
                        color: closeMouse.containsMouse ? Theme.errorHover : "transparent"
                        anchors.verticalCenter: parent.verticalCenter

                        DIcon {
                            anchors.centerIn: parent
                            name: "close"
                            size: root.actionIconPx
                            color: closeMouse.containsMouse ? Theme.error : root.effectiveIconColor
                        }

                        MouseArea {
                            id: closeMouse
                            anchors.fill: parent
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onEntered: root.showTooltipFor(closeBtn, root.actionTooltip("Close"))
                            onExited: root.hideTooltip()
                            onClicked: {
                                root.hideTooltip();
                                if (root.daemon)
                                    root.daemon.closeTargetWindow();
                            }
                        }
                    }
                }

                // macOS preset: traffic-light dots (Close, Minimize, Maximize) + subtle Tile toggle
                Row {
                    id: macosControls
                    visible: root.isMacosStyle
                    spacing: Theme.spacingXS
                    leftPadding: Theme.spacingXXS
                    rightPadding: Theme.spacingXXS
                    anchors.verticalCenter: parent.verticalCenter

                    readonly property bool clusterHovered: macCloseMouse.containsMouse || macMinMouse.containsMouse || macMaxMouse.containsMouse

                    // Close (semantic Theme.error)
                    Rectangle {
                        id: macCloseBtn
                        width: 13
                        height: 13
                        radius: 7
                        color: Theme.error
                        border.width: macCloseMouse.containsMouse ? 1 : 0
                        border.color: Theme.surfaceText
                        anchors.verticalCenter: parent.verticalCenter

                        DIcon {
                            anchors.centerIn: parent
                            visible: macosControls.clusterHovered
                            name: "close"
                            size: 9
                            color: Theme.surface
                        }

                        MouseArea {
                            id: macCloseMouse
                            anchors.fill: parent
                            anchors.margins: -3
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onEntered: root.showTooltipFor(macCloseBtn, root.actionTooltip("Close"))
                            onExited: root.hideTooltip()
                            onClicked: {
                                root.hideTooltip();
                                if (root.daemon)
                                    root.daemon.closeTargetWindow();
                            }
                        }
                    }

                    // Minimize (semantic Theme.warning)
                    Rectangle {
                        id: macMinBtn
                        width: 13
                        height: 13
                        radius: 7
                        color: Theme.warning
                        border.width: macMinMouse.containsMouse ? 1 : 0
                        border.color: Theme.surfaceText
                        anchors.verticalCenter: parent.verticalCenter

                        DIcon {
                            anchors.centerIn: parent
                            visible: macosControls.clusterHovered
                            name: "remove"
                            size: 9
                            color: Theme.surface
                        }

                        MouseArea {
                            id: macMinMouse
                            anchors.fill: parent
                            anchors.margins: -3
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onEntered: root.showTooltipFor(macMinBtn, root.actionTooltip("Minimize"))
                            onExited: root.hideTooltip()
                            onClicked: {
                                root.hideTooltip();
                                if (root.daemon)
                                    root.daemon.minimizeTargetWindow();
                            }
                        }
                    }

                    // Maximize (semantic Theme.success)
                    Rectangle {
                        id: macMaxBtn
                        width: 13
                        height: 13
                        radius: 7
                        color: Theme.success
                        border.width: macMaxMouse.containsMouse ? 1 : 0
                        border.color: Theme.surfaceText
                        anchors.verticalCenter: parent.verticalCenter

                        DIcon {
                            anchors.centerIn: parent
                            visible: macosControls.clusterHovered
                            name: root.targetWindow?.isMaximized ? "close_fullscreen" : "open_in_full"
                            size: 9
                            color: Theme.surface
                        }

                        MouseArea {
                            id: macMaxMouse
                            anchors.fill: parent
                            anchors.margins: -3
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onEntered: root.showTooltipFor(macMaxBtn, root.actionTooltip(root.targetWindow?.isMaximized ? "Restore" : "Maximize"))
                            onExited: root.hideTooltip()
                            onClicked: {
                                root.hideTooltip();
                                if (root.daemon)
                                    root.daemon.maximizeTargetWindow();
                            }
                        }
                    }
                }
            }

            // Minimize destination: "panel" — inline app-icon chips (multi-window groups open picker popout)
            Row {
                id: panelMinimizedTray
                visible: root.minimizeTarget === "panel" && root.minimizedCount > 0
                spacing: Theme.spacingXXS
                anchors.verticalCenter: parent.verticalCenter

                Rectangle {
                    width: 1
                    height: Math.max(12, root.actionIconPx)
                    color: Theme.outlineVariant
                    opacity: 0.7
                    anchors.verticalCenter: parent.verticalCenter
                }

                Repeater {
                    model: root.panelMinimizedGroups

                    Rectangle {
                        id: minAppChip
                        required property var modelData
                        width: root.actionBtnSize + (minAppChip.modelData.count > 1 ? 6 : 0)
                        height: root.actionBtnSize
                        radius: Theme.cornerRadiusSmall
                        color: minAppMouse.containsMouse ? Theme.surfaceHover : "transparent"
                        anchors.verticalCenter: parent.verticalCenter

                        AppIcon {
                            anchors.centerIn: parent
                            appId: minAppChip.modelData.appId || ""
                            iconSize: root.actionIconPx
                            fallbackIconName: "web_asset"
                            fallbackIconColor: root.effectiveIconColor
                        }

                        StyledRect {
                            visible: minAppChip.modelData.count > 1
                            anchors.right: parent.right
                            anchors.bottom: parent.bottom
                            radius: Theme.cornerRadiusSmall
                            color: Theme.primary
                            implicitWidth: Math.max(12, groupCountText.implicitWidth + 4)
                            implicitHeight: 12

                            StyledText {
                                id: groupCountText
                                anchors.centerIn: parent
                                text: String(minAppChip.modelData.count)
                                color: Theme.onPrimary
                                font.pixelSize: Theme.fontSizeXSmall - 1
                                font.weight: Theme.fontWeightBold
                            }
                        }

                        MouseArea {
                            id: minAppMouse
                            anchors.fill: parent
                            hoverEnabled: true
                            acceptedButtons: Qt.LeftButton | Qt.MiddleButton
                            cursorShape: Qt.PointingHandCursor
                            onEntered: {
                                if (minAppChip.modelData.count > 1) {
                                    root.showTooltipFor(minAppChip, minAppChip.modelData.count + " minimized windows — click to pick");
                                } else {
                                    root.showTooltipFor(minAppChip, minAppChip.modelData.first.title || minAppChip.modelData.appId || "Restore window");
                                }
                            }
                            onExited: root.hideTooltip()
                            onClicked: mouse => {
                                root.hideTooltip();
                                if (!root.daemon)
                                    return;
                                if (minAppChip.modelData.count > 1) {
                                    root.openFlowPopout();
                                } else if (mouse.button === Qt.MiddleButton) {
                                    root.daemon.closeWindow(minAppChip.modelData.first.id);
                                } else {
                                    root.daemon.restoreWindow(minAppChip.modelData.first.id);
                                }
                            }
                        }
                    }
                }
            }

            // Compact minimized-count badge (always clickable to open Minimized Windows Picker Popout)
            StyledRect {
                id: minimizedBadge
                visible: root.minimizedCount > 0 && (root.minimizeTarget === "popout" || (root.minimizeTarget === "dock" && root.showDockFallbackBadge))
                radius: Theme.cornerRadiusSmall
                color: badgeMouse.containsMouse ? Theme.primaryContainer : Theme.primary
                implicitWidth: Math.max(18, minimizedLabel.implicitWidth + Theme.spacingXS * 2)
                implicitHeight: Math.max(16, minimizedLabel.implicitHeight + Theme.spacingXXS)
                anchors.verticalCenter: parent.verticalCenter

                StyledText {
                    id: minimizedLabel
                    anchors.centerIn: parent
                    text: String(root.minimizedCount)
                    color: badgeMouse.containsMouse ? Theme.onPrimaryContainer : Theme.onPrimary
                    font.pixelSize: Theme.fontSizeXSmall
                    font.weight: Theme.fontWeightBold
                }

                MouseArea {
                    id: badgeMouse
                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onEntered: root.showTooltipFor(minimizedBadge, root.minimizedCount + " minimized window" + (root.minimizedCount === 1 ? "" : "s") + " — click to pick")
                    onExited: root.hideTooltip()
                    onClicked: {
                        root.hideTooltip();
                        root.openFlowPopout();
                    }
                }
            }
        }
    }

    verticalBarPill: Component {
        Column {
            id: pillCol
            spacing: Theme.spacingXXS
            anchors.horizontalCenter: parent.horizontalCenter

            DIcon {
                name: root.modeIcon
                size: root.pillIconPx
                color: root.effectiveIconColor
                opacity: root.streamConnected ? 1.0 : 0.6
                anchors.horizontalCenter: parent.horizontalCenter
            }

            StyledRect {
                visible: root.minimizedCount > 0 && (root.minimizeTarget === "popout" || root.minimizeTarget === "panel" || (root.minimizeTarget === "dock" && root.showDockFallbackBadge))
                radius: Theme.cornerRadiusSmall
                color: Theme.primary
                implicitWidth: Math.max(Theme.iconSizeSmall, verticalMinimizedLabel.implicitWidth + Theme.spacingXS)
                implicitHeight: verticalMinimizedLabel.implicitHeight + Theme.spacingXXS
                anchors.horizontalCenter: parent.horizontalCenter

                StyledText {
                    id: verticalMinimizedLabel
                    anchors.centerIn: parent
                    text: String(root.minimizedCount)
                    color: Theme.onPrimary
                    font.pixelSize: Theme.fontSizeXSmall
                    font.weight: Theme.fontWeightBold
                }
            }
        }
    }

    PluginPopout {
        id: flowPopout
        pluginId: root.pluginId
        contentWidth: 360
        contentHeight: 0
        pluginContent: flowPopoutContent
    }

    Component {
        id: flowPopoutContent

        PopoutComponent {
            id: popoutRoot
            headerText: "Niri Flow Switcher"
            detailsText: (root.modeScope === "global" ? "Global mode: " : "Workspace mode: ")
                + (root.isFloatingMode ? "Floating" : "Scrolling")

            Column {
                width: parent.width
                spacing: Theme.spacingS

                DButton {
                    width: parent.width
                    text: root.isFloatingMode ? "Switch to Scrolling Mode" : "Switch to Floating Mode"
                    iconName: root.isFloatingMode ? "view_column" : "picture_in_picture_alt"
                    onClicked: {
                        root.toggleCurrentMode();
                        if (popoutRoot.closePopout)
                            popoutRoot.closePopout();
                    }
                }

                // Minimized Windows Picker (restore exact window in 1 click)
                StyledRect {
                    width: parent.width
                    implicitHeight: minimizedSection.implicitHeight + Theme.spacingM * 2
                    radius: Theme.cornerRadius
                    color: Theme.surfaceContainerHigh
                    visible: root.minimizeTarget === "popout" || root.minimizedCount > 0

                    Column {
                        id: minimizedSection
                        anchors.fill: parent
                        anchors.margins: Theme.spacingM
                        spacing: Theme.spacingXS

                        Row {
                            width: parent.width
                            spacing: Theme.spacingS

                            StyledText {
                                width: parent.width - restoreLastBtn.width - Theme.spacingS
                                text: "Minimized Windows (" + root.minimizedCount + ")"
                                font.pixelSize: Theme.fontSizeSmall
                                font.weight: Theme.fontWeightMedium
                                color: Theme.surfaceText
                                anchors.verticalCenter: parent.verticalCenter
                            }

                            DButton {
                                id: restoreLastBtn
                                visible: root.minimizedCount > 0
                                text: "Restore Last"
                                variant: "text"
                                onClicked: {
                                    if (root.daemon)
                                        root.daemon.restoreLast();
                                }
                            }
                        }

                        StyledText {
                            visible: root.minimizedCount === 0
                            text: "No minimized windows."
                            font.pixelSize: Theme.fontSizeSmall
                            color: Theme.surfaceVariantText
                        }

                        Repeater {
                            model: root.minimizedList

                            StyledRect {
                                id: minRow
                                required property var modelData
                                width: minimizedSection.width
                                height: 48
                                radius: Theme.cornerRadiusSmall
                                color: minRowMouse.containsMouse ? Theme.surfaceHover : Theme.surfaceContainer

                                Row {
                                    anchors.fill: parent
                                    anchors.leftMargin: Theme.spacingS
                                    anchors.rightMargin: Theme.spacingXS
                                    spacing: Theme.spacingS

                                    AppIcon {
                                        appId: minRow.modelData.appId || ""
                                        iconSize: Theme.iconSizeMedium
                                        fallbackIconName: "web_asset"
                                        fallbackIconColor: Theme.surfaceVariantText
                                        anchors.verticalCenter: parent.verticalCenter
                                    }

                                    Column {
                                        width: parent.width - Theme.iconSizeMedium - closeRowBtn.width - Theme.spacingS * 2
                                        anchors.verticalCenter: parent.verticalCenter
                                        spacing: 1

                                        StyledText {
                                            width: parent.width
                                            text: minRow.modelData.title || minRow.modelData.appId || ("Window " + minRow.modelData.id)
                                            color: Theme.surfaceText
                                            font.pixelSize: Theme.fontSizeSmall
                                            font.weight: Theme.fontWeightMedium
                                            elide: Text.ElideRight
                                            maximumLineCount: 1
                                        }

                                        StyledText {
                                            width: parent.width
                                            text: {
                                                const ws = root.originLabel(minRow.modelData);
                                                const app = minRow.modelData.appId || "";
                                                if (ws && app)
                                                    return app + " • " + ws;
                                                return ws || app;
                                            }
                                            color: Theme.surfaceVariantText
                                            font.pixelSize: Theme.fontSizeXSmall
                                            elide: Text.ElideRight
                                            maximumLineCount: 1
                                        }
                                    }

                                    Rectangle {
                                        id: closeRowBtn
                                        width: 28
                                        height: 28
                                        radius: Theme.cornerRadiusSmall
                                        color: closeRowMouse.containsMouse ? Theme.errorHover : "transparent"
                                        anchors.verticalCenter: parent.verticalCenter

                                        DIcon {
                                            anchors.centerIn: parent
                                            name: "close"
                                            size: Theme.iconSizeSmall
                                            color: closeRowMouse.containsMouse ? Theme.error : Theme.surfaceVariantText
                                        }

                                        MouseArea {
                                            id: closeRowMouse
                                            anchors.fill: parent
                                            hoverEnabled: true
                                            cursorShape: Qt.PointingHandCursor
                                            onClicked: {
                                                if (root.daemon)
                                                    root.daemon.closeWindow(minRow.modelData.id);
                                            }
                                        }
                                    }
                                }

                                MouseArea {
                                    id: minRowMouse
                                    anchors.fill: parent
                                    anchors.rightMargin: closeRowBtn.width + Theme.spacingS
                                    hoverEnabled: true
                                    cursorShape: Qt.PointingHandCursor
                                    onClicked: {
                                        if (root.daemon)
                                            root.daemon.restoreWindow(minRow.modelData.id);
                                        if (popoutRoot.closePopout)
                                            popoutRoot.closePopout();
                                    }
                                }
                            }
                        }
                    }
                }

                // Target window card (settled focus)
                StyledRect {
                    width: parent.width
                    implicitHeight: activeWindowInfo.implicitHeight + Theme.spacingM * 2
                    radius: Theme.cornerRadius
                    color: Theme.surfaceContainerHigh

                    Column {
                        id: activeWindowInfo
                        anchors.fill: parent
                        anchors.margins: Theme.spacingM
                        spacing: Theme.spacingXS

                        StyledText {
                            text: "Target Window"
                            font.pixelSize: Theme.fontSizeSmall
                            font.weight: Theme.fontWeightMedium
                            color: Theme.surfaceText
                        }

                        Row {
                            width: parent.width
                            spacing: Theme.spacingS

                            AppIcon {
                                visible: root.hasTargetWindow
                                appId: root.targetWindow?.appId ?? ""
                                iconSize: Theme.iconSizeSmall
                                fallbackIconName: "web_asset"
                                fallbackIconColor: Theme.surfaceVariantText
                                anchors.verticalCenter: parent.verticalCenter
                            }

                            StyledText {
                                width: parent.width - (root.hasTargetWindow ? Theme.iconSizeSmall + Theme.spacingS : 0)
                                elide: Text.ElideRight
                                text: root.targetWindow ? root.targetWindow.title : "None"
                                font.pixelSize: Theme.fontSizeSmall
                                color: Theme.surfaceVariantText
                                anchors.verticalCenter: parent.verticalCenter
                            }
                        }

                        Row {
                            visible: root.hasTargetWindow
                            spacing: Theme.spacingXS
                            topPadding: Theme.spacingXS

                            DButton {
                                text: "Minimize"
                                iconName: "minimize"
                                variant: "tonal"
                                onClicked: {
                                    if (root.daemon)
                                        root.daemon.minimizeTargetWindow();
                                    if (popoutRoot.closePopout)
                                        popoutRoot.closePopout();
                                }
                            }

                            DButton {
                                text: root.targetWindow?.isMaximized ? "Restore" : "Maximize"
                                iconName: root.targetWindow?.isMaximized ? "close_fullscreen" : "open_in_full"
                                variant: "tonal"
                                onClicked: {
                                    if (root.daemon)
                                        root.daemon.maximizeTargetWindow();
                                }
                            }
                        }
                    }
                }
            }
        }
    }
}
