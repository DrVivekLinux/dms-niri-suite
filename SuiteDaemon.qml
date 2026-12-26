import QtQuick
import Quickshell
import Quickshell.Io
import qs.Common
import qs.Services
import qs.Modules.Plugins

PluginComponent {
    id: root

    property var popoutService: null

    // Prefix "scratchpad:" hides the stash from DankBar's workspace strip
    // (when showSpecialWorkspaces is false) while keeping windows visible in the Dock
    // and natively handled by DMS's _niriShowParked on Dock click.
    readonly property string stashWorkspaceName: "scratchpad:dms-minimized"
    readonly property string legacyStashWorkspaceName: "dms-minimized"

    // User settings (loaded from pluginData, kept reactive via onPluginDataChanged)
    property string modeScope: "per-workspace"
    property string minimizeTarget: "dock"
    property string restoreDestination: "current"
    property int defaultFloatWidth: 75
    property int defaultFloatHeight: 75
    property int cascadeOffset: 32
    property string excludedApps: ""
    property bool showWindowControls: true
    property bool showDockFallbackBadge: false
    property bool csdSyncEnabled: false
    property string windowStylePreset: "cosmic"
    property bool floatingPillEnabled: true
    property string floatingPillStyle: "sticky-tab"
    property string floatingPillColorMode: "outline"
    property string floatingPillPosition: "top-right"
    property int floatingPillYOffset: 0
    property bool floatingPillIdleFade: false
    property bool zenWhisperEnabled: false
    property int zenWhisperDelayMs: 2500
    property bool preventPanelCollision: true
    property bool squareMaximizedCorners: true
    property bool floatingDepthShadows: true
    property string openShaderPreset: "prism"
    property string closeShaderPreset: "ember"
    property string resizeShaderPreset: "prism"
    property string minimizeRestoreStyle: "genie"
    property bool minimizeRestoreFx: true
    property bool snapHoverPreview: true
    property bool showModeSwitchHud: true
    property real topBarClearance: 0
    property var safeArea: ({ insetTop: 0, insetBottom: 0, insetLeft: 0, insetRight: 0, workW: 1920, workH: 1080, outW: 1920, outH: 1080 })
    property var _excludedRegexes: []

    // Dynamic Niri visual rule file (~/.config/niri/dms/niri-suite.kdl)
    property string _lastFloatStyleContent: "__unset__"
    property string _lastFloatStyleSignature: ""
    property string _lastSyncedSpawnMode: ""
    property string _validatedExcludedApps: ""
    property string _rejectedExcludedApps: ""
    property string _validatingExcludedApps: ""
    property int _validateRunId: 0
    property int _validateActiveRunId: 0
    property bool _restartValidatePending: false
    property string _pendingStyleContent: ""
    property string _pendingStyleSig: ""
    property string _pendingSafeContent: ""
    property string _pendingSafeSig: ""
    property bool _floatStyleIncludeChecked: false
    property bool _suppressingNiriToast: false
    property bool focusFollowsMouseDetected: false
    readonly property string _floatStylePath: Quickshell.env("HOME") + "/.config/niri/dms/niri-suite.kdl"
    readonly property string _validateDir: {
        const xdgRun = Quickshell.env("XDG_RUNTIME_DIR");
        if (xdgRun && xdgRun.trim() !== "")
            return xdgRun.trim();
        const xdgCache = Quickshell.env("XDG_CACHE_HOME");
        if (xdgCache && xdgCache.trim() !== "")
            return xdgCache.trim() + "/dms/niri-suite";
        return Quickshell.env("HOME") + "/.cache/dms/niri-suite";
    }
    readonly property string _validateStylePath: _validateDir + "/dms-niri-suite-validate.kdl"

    // Auto-detected Niri KDL border / focus-ring / corner metrics (defaults match stock Niri)
    property bool _kdlFocusRingEnabled: true
    property int _kdlFocusRingWidth: 4
    property bool _kdlBorderEnabled: false
    property int _kdlBorderWidth: 4
    property int _kdlCornerRadius: 0
    property string detectedBorderMode: "focus-ring"
    property int detectedBorderWidth: 4
    property int detectedCornerRadius: 0
    property bool animationsDisabled: false

    // Workspace-switch transition state (for 1:1 Niri spring overlay sync)
    property var _lastRealWorkspaceByOutput: ({})
    property int workspaceTransitionSeq: 0
    property int workspaceTransitionDirection: 0
    property int workspaceTransitionDelta: 0
    property real workspaceTransitionScreenHeight: 1080
    property double workspaceTransitionTimestamp: 0
    property var wsAnimConfig: ({
        type: "spring",
        dampingRatio: 1.0,
        stiffness: 1000,
        epsilon: 0.0001,
        durationMs: 250,
        curve: "ease-out-expo",
        slowdown: 1.0,
        disabled: false
    })

    // GTK/CSD button-layout sync state
    property bool _hasSavedButtonLayout: false
    property string _originalButtonLayout: ""
    property var _lastAppliedButtonLayout: null
    property bool _csdInitialReadDone: false
    property bool _settingsLoadedOnce: false

    // NiriService diff-sync snapshots (avoids spawning duplicate event-stream / outputs processes)
    property var _prevNiriWindowsMap: ({})
    property bool _niriSyncedOnce: false

    // Live Niri state
    property var workspaces: ({})
    property var windows: []
    property var outputs: ({})
    property int activeWorkspaceId: -1
    property int activeWorkspaceIdx: -1
    property int lastActiveWorkspaceId: -1
    property int lastActiveWorkspaceIdx: -1
    property int _lastNonStashWsId: -1
    property int _lastNonStashWsIdx: -1
    property string _lastNonStashWsName: ""
    property var activeWindow: null
    property int focusedWindowId: -1
    property var focusedWindow: null
    property var settledFocusedWindow: null
    property bool overviewOpen: false
    property var focusedWindowGeometry: ({ visible: false })

    // Mode tracking ("scroll" | "float")
    property var workspaceModes: ({})
    property string globalMode: "scroll"

    // Exact snap zone rectangles (output coordinates) for hover preview ghost
    property var snapZoneRects: ({})

    // Mode-switch HUD event (consumed by SuiteOverlay)
    property int _modeHudSeq: 0
    property var modeHudEvent: ({ seq: 0, mode: "scroll", workspaceIdx: -1, timestamp: 0 })

    // Minimize / Restore FX event (consumed by SuiteOverlay)
    property int _stashFxSeq: 0
    property var stashFxEvent: ({
        seq: 0,
        direction: "minimize",
        style: "genie",
        preset: "off",
        windowId: -1,
        x: 0,
        y: 0,
        width: 0,
        height: 0,
        radius: 0,
        appId: "",
        title: "",
        output: "",
        outputWidth: 1920,
        outputHeight: 1080,
        dockEdge: "bottom",
        dockTargetX: 960,
        dockTargetY: 1017,
        dockClearance: 63,
        dockMouthHalfW: 22,
        timestamp: 0
    })
    property var _pendingMinimizeStashes: []
    property var _pendingGenieRestore: null

    // Virtual Minimize state
    // Map: { [String(windowId)]: { id, appId, title, origWsId, origWsName, origWsIdx, origOutput, wasFloating, geom, timestamp } }
    property var minimizedWindows: ({})
    property var minimizedList: []
    property var minimizedByApp: ({})

    // Internal tracking & guards
    property bool streamConnected: false
    property int _reconnectDelayMs: 500
    readonly property int _maxReconnectDelayMs: 15000
    property var _seenWindowIds: ({})
    property bool _initialSnapshotReceived: false
    property bool _workspacesReceived: false
    property var _cascadeIndexByWorkspace: ({})
    // Short-lived slot reservations so rapid spawns don't stack before IPC updates live positions
    // { [String(winId)]: { wsId: number, x: number, y: number, expiresAt: number } }
    property var _recentCascadeReservations: ({})
    property var _commandQueue: []
    property bool _commandBusy: false
    property bool _destroying: false
    property bool _modeTransitionInFlight: false
    property string _modeTransitionTarget: ""

    // Settled-focus tracking (450ms dwell protects bar buttons from focus-follows-mouse grazes)
    readonly property int _settledFocusDelayMs: 450
    property int _pendingSettledWindowId: -1

    // Prevent redirect loops and false pruning during async Niri IPC transitions
    property var _interceptCooldownMs: ({})
    property var _pendingMinimizeUntil: ({})
    // Temporary invisible veil rules for uniquely-matched (app_id, title) minimized windows
    // { [String(winId)]: { appId: string, title: string, ts: number } }
    property var _veiledWindows: ({})
    property var _pendingVeilLiftIds: ({})
    property var _pendingParkMoveUntil: ({})
    property var _pendingRestoreUntil: ({})
    property var _pendingRestoreTargetWs: ({})
    property var _unstashingUntil: ({})
    property double _unstashBatchUntil: 0
    property int _pendingStashActivateWsId: -1
    property double _stashSkipUntil: 0
    readonly property int _transitionGraceMs: 1500

    // Delayed auto-float verification for Electron / XWayland apps (Obsidian, Discord, VS Code)
    // { [String(winId)]: { wsId: number, attempts: number, nextCheckAt: number } }
    property var _pendingAutoFloat: ({})

    // Workspace-wide panel-collision bounce-back guard (180ms drag debounce + 250ms per-window cooldown)
    property var _bounceCooldownUntil: ({})

    // True floating maximize state: { [String(winId)]: { workX, workY, width, height } }
    property var _maximizedFloatGeometry: ({})
    property var _maxFloatTransitionUntil: ({})

    // Half-screen snap state: { [String(winId)]: { zone, workX, workY, width, height } }
    property var _snappedFloatState: ({})
    property var _snapTransitionUntil: ({})

    // Explicit Tile grace & short-lived unfloat snapshot for intercepting xdg_toplevel.set_maximized
    property var _explicitTileUntil: ({})
    property var _pendingUnfloatSnapshot: ({})

    // Interactive mouse-resize settling guard (260ms rolling debounce; defers bounce & KDL reloads)
    property bool isInteractiveResizing: false
    property int activeResizeWindowId: -1
    property double _activeResizeUntil: 0
    property bool _deferredStyleSync: false

    property bool _completed: false

    Component.onCompleted: {
        _completed = true;
        reloadSettings();
        loadPersistedState();
        publishAllState();
        _ensureFloatStyleInclude();
        if (root.csdSyncEnabled && !root._csdInitialReadDone) {
            csdReadProcess.running = true;
        }
        _bootstrapFromNiriService();
        _syncFloatStyleFile();
        _checkFocusFollowsMouse();
        _checkNiriMetrics();
    }

    onPluginServiceChanged: {
        if (root._completed && root.pluginService && !root._destroying) {
            reloadSettings();
            loadPersistedState();
            publishAllState();
            _ensureFloatStyleInclude();
            _syncFloatStyleFile();
        }
    }

    Component.onDestruction: {
        _destroying = true;
        settledFocusTimer.stop();
        autoFloatSettleTimer.stop();
        bounceGuardTimer.stop();
        activeResizeSettleTimer.stop();
        stashActivateTimer.stop();
        minimizeCaptureTimeoutTimer.stop();
        genieRestoreHandoffTimer.stop();
        veiledDockLiftTimer.stop();
        veilWatchdogTimer.stop();
        _veiledWindows = ({});
        _pendingVeilLiftIds = ({});
        _pendingMinimizeStashes = [];
        _flushPendingGenieRestore();
        // Synchronously move any minimized windows off scratchpad:dms-minimized before tearing down
        if (typeof NiriService !== "undefined" && typeof NiriService.send === "function") {
            const minKeys = Object.keys(root.minimizedWindows || {});
            const liveList = Array.isArray(NiriService.windows) ? NiriService.windows : root.windows;
            let movedAny = false;
            for (let i = 0; i < minKeys.length; i++) {
                const entry = root.minimizedWindows[minKeys[i]];
                if (!entry || entry.id === undefined)
                    continue;
                const wid = Number(entry.id);
                let liveWin = null;
                for (let j = 0; j < liveList.length; j++) {
                    if (liveList[j] && Number(liveList[j].id) === wid) {
                        liveWin = liveList[j];
                        break;
                    }
                }
                if (!liveWin || !_isStashWorkspaceId(liveWin.workspace_id))
                    continue;
                const target = _resolveRestoreWorkspace(entry) || _resolveCurrentWorkspaceRef(null);
                const refObj = (target && target.ref) ? _niriRefFromStr(target.ref) : { Index: 1 };
                NiriService.send({
                    Action: {
                        MoveWindowToWorkspace: {
                            window_id: wid,
                            reference: refObj,
                            focus: false
                        }
                    }
                });
                movedAny = true;
            }
            if (movedAny || minKeys.length > 0) {
                root.minimizedWindows = ({});
                root.minimizedList = [];
                root.minimizedByApp = ({});
                persistMinimized();
                _publish("minimizedWindows", []);
                _publish("minimizedList", []);
                _publish("minimizedCount", 0);
            }
        }
        themeShaderSyncTimer.stop();
        niriToastRestoreTimer.stop();
        if (root._suppressingNiriToast) {
            root._suppressingNiriToast = false;
            if (typeof NiriService !== "undefined" && NiriService.suppressConfigToast !== undefined)
                NiriService.suppressConfigToast = false;
        }
        _commandQueue = [];
        _pendingAutoFloat = ({});
        if (root.csdSyncEnabled && root._hasSavedButtonLayout && root._lastAppliedButtonLayout !== root._originalButtonLayout) {
            Quickshell.execDetached(["gsettings", "set", "org.gnome.desktop.wm.preferences", "button-layout", root._originalButtonLayout]);
        }
        if (root._hasSavedButtonLayout) {
            _clearSavedButtonLayout();
        }
        // Write a completely rule-free comment-only file on unload so disabling leaves Niri untouched
        styleFileView.setText("// Managed by niriSuite — unloaded.\n");
        if (typeof NiriService !== "undefined" && typeof NiriService.send === "function") {
            NiriService.send({ Action: { LoadConfigFile: {} } });
        }
        if (csdReadProcess.running)
            csdReadProcess.running = false;
        if (ffmCheckProcess.running)
            ffmCheckProcess.running = false;
        if (metricsCheckProcess.running)
            metricsCheckProcess.running = false;
        if (styleValidateProcess.running)
            styleValidateProcess.running = false;
        if (actionProcess.running)
            actionProcess.running = false;
    }

    Connections {
        target: root.pluginService
        enabled: root.pluginService !== null

        function onPluginDataChanged(changedPluginId) {
            if (changedPluginId === root.pluginId) {
                root.reloadSettings();
            }
        }
    }

    function reloadSettings() {
        const rawData = (root.pluginService && root.pluginId)
            ? SettingsData.getPluginSettingsForPlugin(root.pluginId)
            : root.pluginData;
        const data = (rawData && typeof rawData === "object") ? rawData : {};

        root.modeScope = data.modeScope === "global" ? "global" : "per-workspace";
        root.minimizeTarget = (data.minimizeTarget === "panel" || data.minimizeTarget === "popout")
            ? data.minimizeTarget
            : "dock";
        root.restoreDestination = data.restoreDestination === "origin" ? "origin" : "current";
        root.defaultFloatWidth = _clampInt(data.defaultFloatWidth, 25, 100, 75);
        root.defaultFloatHeight = _clampInt(data.defaultFloatHeight, 25, 100, 75);
        root.cascadeOffset = _clampInt(data.cascadeOffset, 0, 120, 32);
        const nextExcluded = typeof data.excludedApps === "string" ? data.excludedApps : "";
        const excludedChanged = nextExcluded !== root.excludedApps;
        root.excludedApps = nextExcluded;
        if (excludedChanged) {
            root._rejectedExcludedApps = "";
            root._validatedExcludedApps = "";
            root._pendingStyleContent = "";
            root._pendingStyleSig = "";
            root._pendingSafeContent = "";
            root._pendingSafeSig = "";
            if (styleValidateProcess.running) {
                root._validateRunId++;
                root._validatingExcludedApps = "";
                root._restartValidatePending = true;
                styleValidateProcess.running = false;
            }
        }
        const prevCsdEnabled = root.csdSyncEnabled;
        root.showWindowControls = data.showWindowControls !== undefined ? Boolean(data.showWindowControls) : true;
        root.showDockFallbackBadge = data.showDockFallbackBadge !== undefined ? Boolean(data.showDockFallbackBadge) : false;
        root.csdSyncEnabled = data.csdSyncEnabled !== undefined ? Boolean(data.csdSyncEnabled) : false;
        root.windowStylePreset = data.windowStylePreset === "macos" ? "macos" : "cosmic";
        root.floatingPillEnabled = data.floatingPillEnabled !== undefined ? Boolean(data.floatingPillEnabled) : true;
        root.floatingPillStyle = data.floatingPillStyle === "floating-pill"
            ? "floating-pill"
            : "sticky-tab";
        root.floatingPillColorMode = (data.floatingPillColorMode === "border" || data.floatingPillColorMode === "surface" || data.floatingPillColorMode === "tinted")
            ? data.floatingPillColorMode
            : "outline";
        root.floatingPillPosition = (data.floatingPillPosition === "top-left" || data.floatingPillPosition === "top-center")
            ? data.floatingPillPosition
            : "top-right";
        root.floatingPillYOffset = _clampInt(data.floatingPillYOffset, -32, 24, 0);
        root.floatingPillIdleFade = data.floatingPillIdleFade !== undefined ? Boolean(data.floatingPillIdleFade) : false;
        root.zenWhisperEnabled = data.zenWhisperEnabled !== undefined ? Boolean(data.zenWhisperEnabled) : false;
        root.zenWhisperDelayMs = _clampInt(data.zenWhisperDelayMs, 500, 15000, 2500);
        root.preventPanelCollision = data.preventPanelCollision !== undefined ? Boolean(data.preventPanelCollision) : true;
        root.squareMaximizedCorners = data.squareMaximizedCorners !== undefined ? Boolean(data.squareMaximizedCorners) : true;
        root.floatingDepthShadows = data.floatingDepthShadows !== undefined ? Boolean(data.floatingDepthShadows) : true;
        const validEventShader = v => (
            v === "prism" || v === "ember" || v === "crt" ||
            v === "portal" || v === "glitch" || v === "laser" ||
            v === "lens" || v === "vortex" || v === "warp"
        ) ? v : "off";
        const validResizeShader = v => (
            v === "prism" || v === "portal" || v === "glitch" ||
            v === "lens" || v === "warp"
        ) ? v : "off";
        root.openShaderPreset = data.openShaderPreset !== undefined
            ? validEventShader(data.openShaderPreset)
            : "prism";
        root.closeShaderPreset = data.closeShaderPreset !== undefined
            ? validEventShader(data.closeShaderPreset)
            : "ember";
        root.resizeShaderPreset = data.resizeShaderPreset !== undefined
            ? validResizeShader(data.resizeShaderPreset)
            : "prism";
        if (data.minimizeRestoreStyle === "genie" || data.minimizeRestoreStyle === "shader" || data.minimizeRestoreStyle === "off") {
            root.minimizeRestoreStyle = data.minimizeRestoreStyle;
        } else if (data.minimizeRestoreFx === false) {
            root.minimizeRestoreStyle = "off";
        } else {
            root.minimizeRestoreStyle = "genie";
        }
        root.minimizeRestoreFx = root.minimizeRestoreStyle !== "off";
        if (root.minimizeRestoreStyle !== "genie" || root.animationsDisabled) {
            _clearAllVeils(true);
        }
        root.snapHoverPreview = data.snapHoverPreview !== undefined ? Boolean(data.snapHoverPreview) : true;
        root.showModeSwitchHud = data.showModeSwitchHud !== undefined ? Boolean(data.showModeSwitchHud) : true;
        _updateTopBarClearance();
        root._excludedRegexes = _compileExcludedPatterns(root.excludedApps);

        _publish("modeScope", root.modeScope);
        _publish("minimizeTarget", root.minimizeTarget);
        _publish("restoreDestination", root.restoreDestination);
        _publish("windowStylePreset", root.windowStylePreset);
        _publish("floatingPillEnabled", root.floatingPillEnabled);
        _publish("floatingPillColorMode", root.floatingPillColorMode);
        _publish("snapHoverPreview", root.snapHoverPreview);
        _publish("showModeSwitchHud", root.showModeSwitchHud);
        _publish("floatingDepthShadows", root.floatingDepthShadows);
        _publish("openShaderPreset", root.openShaderPreset);
        _publish("closeShaderPreset", root.closeShaderPreset);
        _publish("resizeShaderPreset", root.resizeShaderPreset);
        _publish("minimizeRestoreStyle", root.minimizeRestoreStyle);
        _publish("minimizeRestoreFx", root.minimizeRestoreFx);
        _publish("zenWhisperEnabled", root.zenWhisperEnabled);
        _publish("currentMode", getWorkspaceMode(root.activeWorkspaceId));
        _publishSnapZoneRects();

        if (root._settingsLoadedOnce && root.csdSyncEnabled && !prevCsdEnabled) {
            // Re-read current gsettings button-layout fresh whenever user toggles sync false -> true
            root._originalButtonLayout = "";
            root._hasSavedButtonLayout = false;
            root._csdInitialReadDone = false;
            if (csdReadProcess.running)
                csdReadProcess.running = false;
            csdReadProcess.running = true;
        } else if (root.csdSyncEnabled && !root._csdInitialReadDone && !csdReadProcess.running) {
            csdReadProcess.running = true;
        } else if (root._csdInitialReadDone) {
            if (!root.csdSyncEnabled && prevCsdEnabled) {
                _restoreOriginalButtonLayout();
            } else if (root.csdSyncEnabled) {
                _syncCsdButtonLayout();
            }
        }
        root._settingsLoadedOnce = true;
        _publishFocusedGeometry();
        _syncFloatStyleFile();
    }

    function loadPersistedState() {
        if (!root.pluginService || !root.pluginId)
            return;
        const savedModes = root.pluginService.loadPluginState(root.pluginId, "workspaceModes", {});
        if (savedModes && typeof savedModes === "object" && !Array.isArray(savedModes)) {
            root.workspaceModes = Object.assign({}, savedModes);
        }
        const savedGlobal = root.pluginService.loadPluginState(root.pluginId, "globalMode", "scroll");
        root.globalMode = (savedGlobal === "float") ? "float" : "scroll";

        const savedMin = root.pluginService.loadPluginState(root.pluginId, "minimizedWindows", {});
        const memBackup = root.pluginService.getGlobalVar
            ? root.pluginService.getGlobalVar(root.pluginId, "_stashedWindowsBackup", null)
            : null;
        if (savedMin && typeof savedMin === "object" && !Array.isArray(savedMin) && Object.keys(savedMin).length > 0) {
            root.minimizedWindows = Object.assign({}, savedMin);
            _rebuildMinimizedList();
        } else if (memBackup && typeof memBackup === "object" && !Array.isArray(memBackup) && Object.keys(memBackup).length > 0) {
            root.minimizedWindows = Object.assign({}, memBackup);
            _rebuildMinimizedList();
        }

        const hasSaved = root.pluginService.loadPluginState(root.pluginId, "hasSavedButtonLayout", false);
        const savedLayout = root.pluginService.loadPluginState(root.pluginId, "originalButtonLayout", null);
        if (hasSaved === true && typeof savedLayout === "string") {
            root._originalButtonLayout = savedLayout;
            root._hasSavedButtonLayout = true;
        } else if (typeof savedLayout === "string" && savedLayout !== "") {
            root._originalButtonLayout = savedLayout;
            root._hasSavedButtonLayout = true;
        }
    }

    function persistModes() {
        if (!root.pluginService || !root.pluginId)
            return;
        root.pluginService.savePluginState(root.pluginId, "workspaceModes", root.workspaceModes);
        root.pluginService.savePluginState(root.pluginId, "globalMode", root.globalMode);
    }

    function persistMinimized() {
        if (!root.pluginService || !root.pluginId)
            return;
        root.pluginService.savePluginState(root.pluginId, "minimizedWindows", root.minimizedWindows);
        _publish("_stashedWindowsBackup", Object.assign({}, root.minimizedWindows));
    }

    function _publish(key, value) {
        if (!root.pluginId)
            return;
        PluginService.setGlobalVar(root.pluginId, key, value);
    }

    function publishAllState() {
        _publish("modeScope", root.modeScope);
        _publish("minimizeTarget", root.minimizeTarget);
        _publish("restoreDestination", root.restoreDestination);
        _publish("workspaceModes", root.workspaceModes);
        _publish("globalMode", root.globalMode);
        _publish("activeWorkspaceId", root.activeWorkspaceId);
        _publish("activeWorkspaceIdx", root.activeWorkspaceIdx);
        _publish("lastActiveWorkspaceId", root.lastActiveWorkspaceId);
        _publish("lastActiveWorkspaceIdx", root.lastActiveWorkspaceIdx);
        _publish("currentMode", getWorkspaceMode(root.activeWorkspaceId));
        _publish("activeWindow", root.activeWindow);
        _publish("focusedWindow", root.focusedWindow);
        _publish("settledFocusedWindow", root.settledFocusedWindow);
        _publish("targetWindow", root.settledFocusedWindow ?? root.focusedWindow);
        _publish("minimizedWindows", root.minimizedList);
        _publish("minimizedList", root.minimizedList);
        _publish("minimizedByApp", root.minimizedByApp);
        _publish("minimizedCount", root.minimizedList.length);
        _publish("streamConnected", root.streamConnected);
        _publish("windowStylePreset", root.windowStylePreset);
        _publish("floatingPillEnabled", root.floatingPillEnabled);
        _publish("floatingPillColorMode", root.floatingPillColorMode);
        _publish("zenWhisperEnabled", root.zenWhisperEnabled);
        _publish("openShaderPreset", root.openShaderPreset);
        _publish("closeShaderPreset", root.closeShaderPreset);
        _publish("resizeShaderPreset", root.resizeShaderPreset);
        _publish("topBarClearance", root.topBarClearance);
        _publish("safeArea", root.safeArea);
        _publish("focusedWindowGeometry", root.focusedWindowGeometry);
        _publish("focusFollowsMouseDetected", root.focusFollowsMouseDetected);
        _publish("detectedBorderMode", root.detectedBorderMode);
        _publish("detectedBorderWidth", root.detectedBorderWidth);
        _publish("detectedCornerRadius", root.detectedCornerRadius);
        _publish("animationsDisabled", root.animationsDisabled);
        _publish("preventPanelCollision", root.preventPanelCollision);
        _publish("snapHoverPreview", root.snapHoverPreview);
        _publish("showModeSwitchHud", root.showModeSwitchHud);
        _publish("floatingDepthShadows", root.floatingDepthShadows);
        _publish("minimizeRestoreStyle", root.minimizeRestoreStyle);
        _publish("minimizeRestoreFx", root.minimizeRestoreFx);
        _publish("stashFxEvent", root.stashFxEvent);
        _publish("modeHudEvent", root.modeHudEvent);
        _publish("wsAnimConfig", root.wsAnimConfig);
        _publishSnapZoneRects();
        _publish("workspaceTransition", {
            seq: root.workspaceTransitionSeq,
            direction: root.workspaceTransitionDirection,
            delta: root.workspaceTransitionDelta,
            screenHeight: root.workspaceTransitionScreenHeight,
            timestamp: root.workspaceTransitionTimestamp
        });
    }

    function _rebuildMinimizedList() {
        const list = [];
        const byApp = {};
        const keys = Object.keys(root.minimizedWindows);
        for (let i = 0; i < keys.length; i++) {
            const entry = root.minimizedWindows[keys[i]];
            if (!entry || entry.id === undefined)
                continue;
            list.push(entry);
            const appKey = entry.appId || "__unknown__";
            if (!byApp[appKey])
                byApp[appKey] = [];
            byApp[appKey].push(entry);
        }
        list.sort((a, b) => (b.timestamp || 0) - (a.timestamp || 0));
        root.minimizedList = list;
        root.minimizedByApp = byApp;
        _publish("minimizedWindows", list);
        _publish("minimizedList", list);
        _publish("minimizedByApp", byApp);
        _publish("minimizedCount", list.length);
    }

    function _clampInt(raw, minVal, maxVal, fallback) {
        const n = Number(raw);
        if (!isFinite(n))
            return fallback;
        return Math.max(minVal, Math.min(maxVal, Math.round(n)));
    }

    function _compileExcludedPatterns(raw) {
        if (!raw || typeof raw !== "string")
            return [];
        const parts = raw.split(",");
        const compiled = [];
        for (let i = 0; i < parts.length; i++) {
            const pattern = parts[i].trim();
            if (!pattern)
                continue;
            try {
                compiled.push(new RegExp(pattern, "i"));
            } catch (e) {
                console.warn("niriSuite: ignoring invalid excludedApps regex:", pattern, e.message);
            }
        }
        return compiled;
    }

    function isExcluded(win) {
        if (!win)
            return true;
        const appId = win.app_id || "";
        if (!appId)
            return false;
        for (let i = 0; i < root._excludedRegexes.length; i++) {
            if (root._excludedRegexes[i].test(appId))
                return true;
        }
        return false;
    }

    // Stash workspace helpers (matches both current scratchpad:dms-minimized and legacy dms-minimized)
    function _isStashName(name) {
        return name === root.stashWorkspaceName || name === root.legacyStashWorkspaceName;
    }

    function _getStashWorkspace(preferredName) {
        const keys = Object.keys(root.workspaces);
        let legacyMatch = null;
        for (let i = 0; i < keys.length; i++) {
            const ws = root.workspaces[keys[i]];
            if (!ws || !ws.name)
                continue;
            if (preferredName && ws.name === preferredName)
                return ws;
            if (ws.name === root.stashWorkspaceName)
                return ws;
            if (ws.name === root.legacyStashWorkspaceName)
                legacyMatch = ws;
        }
        return legacyMatch;
    }

    function _isStashWorkspaceId(wsId) {
        if (wsId === null || wsId === undefined)
            return false;
        const ws = root.workspaces[String(wsId)];
        return Boolean(ws && _isStashName(ws.name));
    }

    function _workspaceHasWindows(wsId, excludeWinId) {
        for (let i = 0; i < root.windows.length; i++) {
            const w = root.windows[i];
            if (excludeWinId !== undefined && Number(w.id) === Number(excludeWinId))
                continue;
            if (w.workspace_id === wsId)
                return true;
        }
        return false;
    }

    // Always resolve a live Niri workspace reference (name or 1-based idx — NEVER internal ws.id)
    function _workspaceRefFromObj(ws) {
        if (!ws || _isStashName(ws.name))
            return null;
        if (ws.name)
            return String(ws.name);
        if (ws.idx !== undefined && ws.idx !== null && Number(ws.idx) > 0)
            return String(ws.idx);
        return null;
    }

    function _findActiveNonStashWorkspace(preferredOutput) {
        const keys = Object.keys(root.workspaces);
        let focusedMatch = null;
        let activeOnOutput = null;
        let anyActive = null;
        let firstNonStash = null;

        for (let i = 0; i < keys.length; i++) {
            const ws = root.workspaces[keys[i]];
            if (!ws || _isStashName(ws.name))
                continue;
            if (!firstNonStash || ws.idx < firstNonStash.idx)
                firstNonStash = ws;
            if (ws.is_focused)
                focusedMatch = ws;
            if (ws.is_active) {
                if (preferredOutput && ws.output === preferredOutput)
                    activeOnOutput = ws;
                if (!anyActive)
                    anyActive = ws;
            }
        }
        return focusedMatch || activeOnOutput || anyActive || firstNonStash;
    }

    function _resolveCurrentWorkspaceRef(preferredOutput) {
        const activeWs = (root.activeWorkspaceId >= 0 && !_isStashWorkspaceId(root.activeWorkspaceId))
            ? root.workspaces[String(root.activeWorkspaceId)]
            : null;
        if (activeWs && (!preferredOutput || activeWs.output === preferredOutput)) {
            const ref = _workspaceRefFromObj(activeWs);
            if (ref)
                return { wsId: Number(activeWs.id), idx: Number(activeWs.idx), ref: ref };
        }

        const live = _findActiveNonStashWorkspace(preferredOutput);
        if (live) {
            const ref = _workspaceRefFromObj(live);
            if (ref)
                return { wsId: Number(live.id), idx: Number(live.idx), ref: ref };
        }

        const lastWs = (root.lastActiveWorkspaceId >= 0 && !_isStashWorkspaceId(root.lastActiveWorkspaceId))
            ? root.workspaces[String(root.lastActiveWorkspaceId)]
            : null;
        if (lastWs) {
            const ref = _workspaceRefFromObj(lastWs);
            if (ref)
                return { wsId: Number(lastWs.id), idx: Number(lastWs.idx), ref: ref };
        }

        return null;
    }

    function _readEntryOrigin(entry) {
        if (!entry)
            return { wsId: -1, wsName: "", wsIdx: -1, output: "" };
        const rawWsId = entry.origWsId !== undefined ? entry.origWsId : entry.originWorkspaceId;
        const wsId = (rawWsId !== undefined && rawWsId !== null && isFinite(Number(rawWsId)))
            ? Number(rawWsId)
            : -1;
        const rawName = entry.origWsName !== undefined ? entry.origWsName : entry.originName;
        const wsName = rawName ? String(rawName) : "";
        const rawIdx = entry.origWsIdx !== undefined ? entry.origWsIdx : entry.originIdx;
        const wsIdx = (rawIdx !== undefined && rawIdx !== null && isFinite(Number(rawIdx)))
            ? Number(rawIdx)
            : -1;
        const rawOut = entry.origOutput !== undefined ? entry.origOutput : entry.output;
        const output = rawOut ? String(rawOut) : "";
        return { wsId: wsId, wsName: wsName, wsIdx: wsIdx, output: output };
    }

    function _resolveRestoreWorkspace(entry) {
        if (!entry)
            return _resolveCurrentWorkspaceRef(null);

        const orig = _readEntryOrigin(entry);

        // Priority 1: Live lookup by internal workspace ID (survives Niri renumbering; converted to live name/idx)
        if (orig.wsId >= 0) {
            const liveById = root.workspaces[String(orig.wsId)];
            if (liveById && !_isStashName(liveById.name)) {
                const ref = _workspaceRefFromObj(liveById);
                if (ref)
                    return { wsId: Number(liveById.id), idx: Number(liveById.idx), ref: ref };
            }
        }

        // Priority 2: Named workspace match if origWsId was pruned
        if (orig.wsName && !_isStashName(orig.wsName)) {
            const keys = Object.keys(root.workspaces);
            for (let i = 0; i < keys.length; i++) {
                const ws = root.workspaces[keys[i]];
                if (ws && ws.name === orig.wsName && !_isStashName(ws.name)) {
                    return { wsId: Number(ws.id), idx: Number(ws.idx), ref: String(ws.name) };
                }
            }
        }

        // Priority 3: Pruned unnamed workspace recovery
        // If Niri destroyed the empty workspace after minimizing its last window, target the
        // trailing empty non-stash workspace on origOutput instead of polluting WS 1 or another workspace.
        const candidates = [];
        const wsKeysAll = Object.keys(root.workspaces);
        for (let i = 0; i < wsKeysAll.length; i++) {
            const ws = root.workspaces[wsKeysAll[i]];
            if (!ws || _isStashName(ws.name))
                continue;
            if (orig.output && ws.output && ws.output !== orig.output)
                continue;
            candidates.push(ws);
        }
        if (candidates.length > 0) {
            candidates.sort((a, b) => Number(a.idx) - Number(b.idx));
            let trailingEmpty = null;
            for (let i = candidates.length - 1; i >= 0; i--) {
                if (!_workspaceHasWindows(candidates[i].id)) {
                    trailingEmpty = candidates[i];
                    break;
                }
            }
            if (trailingEmpty && (!entry.hadOtherWindowsOnWs || orig.wsId >= 0)) {
                const refEmpty = _workspaceRefFromObj(trailingEmpty);
                if (refEmpty)
                    return { wsId: Number(trailingEmpty.id), idx: Number(trailingEmpty.idx), ref: refEmpty };
            }
            if (orig.wsIdx > 0) {
                const minIdx = Number(candidates[0].idx);
                const maxIdx = Number(candidates[candidates.length - 1].idx);
                const clampedIdx = Math.max(minIdx, Math.min(maxIdx, orig.wsIdx));
                let chosen = candidates[candidates.length - 1];
                let bestDist = Infinity;
                for (let i = 0; i < candidates.length; i++) {
                    const dist = Math.abs(Number(candidates[i].idx) - clampedIdx);
                    if (dist < bestDist) {
                        bestDist = dist;
                        chosen = candidates[i];
                    }
                }
                const ref = _workspaceRefFromObj(chosen);
                if (ref)
                    return { wsId: Number(chosen.id), idx: Number(chosen.idx), ref: ref };
            }
        }

        return _resolveCurrentWorkspaceRef(orig.output || null);
    }

    function _resolveRestoreTarget(entry) {
        if (root.restoreDestination === "origin")
            return _resolveRestoreWorkspace(entry);
        const orig = _readEntryOrigin(entry);
        return _resolveCurrentWorkspaceRef(orig.output || null);
    }

    function _findOrReserveStashReference(sourceWin) {
        const existing = _getStashWorkspace(root.stashWorkspaceName);
        if (existing) {
            return { exists: true, ref: existing.name, createIdx: -1 };
        }

        // Prefer picking an empty workspace on the currently focused output
        // because Niri's `set-workspace-name --workspace <idx>` resolves idx per focused output.
        const focusedWs = _findActiveNonStashWorkspace(null);
        const srcWs = sourceWin ? root.workspaces[String(sourceWin.workspace_id)] : null;
        const targetOutput = focusedWs ? focusedWs.output : (srcWs ? srcWs.output : null);
        const keys = Object.keys(root.workspaces);
        let bestEmpty = null;
        let maxIdx = 0;
        let maxOccupiedIdx = 0;

        for (let i = 0; i < keys.length; i++) {
            const ws = root.workspaces[keys[i]];
            if (!ws)
                continue;
            if (targetOutput && ws.output !== targetOutput)
                continue;
            if (ws.idx > maxIdx)
                maxIdx = ws.idx;
            const occupied = _workspaceHasWindows(ws.id) || ws.is_active || ws.is_focused || (sourceWin && ws.id === sourceWin.workspace_id);
            if (occupied) {
                if (ws.idx > maxOccupiedIdx)
                    maxOccupiedIdx = ws.idx;
                continue;
            }
            if (!bestEmpty || ws.idx > bestEmpty.idx)
                bestEmpty = ws;
        }

        // Keep the stash workspace past all occupied indices (never wedged in the middle)
        if (bestEmpty && bestEmpty.idx > maxOccupiedIdx) {
            return { exists: false, ref: root.stashWorkspaceName, createIdx: bestEmpty.idx };
        }
        return { exists: false, ref: root.stashWorkspaceName, createIdx: maxIdx + 1 };
    }

    function _maybeUnsetEmptyStash(excludeWinId) {
        const keys = Object.keys(root.workspaces);
        for (let i = 0; i < keys.length; i++) {
            const ws = root.workspaces[keys[i]];
            if (!ws || !_isStashName(ws.name))
                continue;
            if (_workspaceHasWindows(ws.id, excludeWinId))
                continue;
            if (ws.name === root.stashWorkspaceName && Object.keys(root.minimizedWindows).length > 0) {
                // Keep stash name alive only if some minimized entry is still pending move into it
                let anyPending = false;
                const mKeys = Object.keys(root.minimizedWindows);
                for (let j = 0; j < mKeys.length; j++) {
                    if (_isPending(root._pendingMinimizeUntil, mKeys[j])) {
                        anyPending = true;
                        break;
                    }
                }
                if (anyPending)
                    continue;
            }
            enqueueAction(["unset-workspace-name", ws.name]);
        }
    }

    function _findWindowById(winId) {
        const target = Number(winId);
        for (let i = 0; i < root.windows.length; i++) {
            if (Number(root.windows[i].id) === target)
                return root.windows[i];
        }
        return null;
    }

    function _isPending(map, key) {
        const until = map[key];
        return until !== undefined && Date.now() < until;
    }

    function _markPending(mapPropName, key, durationMs) {
        const next = Object.assign({}, root[mapPropName]);
        const ms = durationMs !== undefined ? Math.max(50, Number(durationMs)) : root._transitionGraceMs;
        next[key] = Date.now() + ms;
        root[mapPropName] = next;
    }

    function _clearPending(mapPropName, key) {
        if (!(key in root[mapPropName]))
            return;
        const next = Object.assign({}, root[mapPropName]);
        delete next[key];
        root[mapPropName] = next;
    }

    function _isInterceptDebounced(idKey) {
        const last = root._interceptCooldownMs[idKey] || 0;
        return (Date.now() - last) < 600;
    }

    function _markIntercept(idKey) {
        const next = Object.assign({}, root._interceptCooldownMs);
        next[idKey] = Date.now();
        root._interceptCooldownMs = next;
    }

    // Mode management
    function getWorkspaceMode(workspaceId) {
        if (root.modeScope === "global")
            return root.globalMode === "float" ? "float" : "scroll";
        if (workspaceId === null || workspaceId === undefined || workspaceId < 0)
            return "scroll";
        if (_isStashWorkspaceId(workspaceId))
            return getWorkspaceMode(root.lastActiveWorkspaceId);
        const key = String(workspaceId);
        return root.workspaceModes[key] === "float" ? "float" : "scroll";
    }

    function _resolveTargetWorkspaceId(workspaceId) {
        if (workspaceId !== null && workspaceId !== undefined && Number(workspaceId) >= 0 && !_isStashWorkspaceId(workspaceId))
            return Number(workspaceId);
        if (root.activeWorkspaceId >= 0 && !_isStashWorkspaceId(root.activeWorkspaceId))
            return root.activeWorkspaceId;
        return root.lastActiveWorkspaceId;
    }

    function toggleMode(workspaceId) {
        const targetWsId = _resolveTargetWorkspaceId(workspaceId);
        const current = getWorkspaceMode(targetWsId);
        const next = current === "float" ? "scroll" : "float";
        setMode(targetWsId, next);
        return next;
    }

    function _purgePendingModeCommands() {
        const modeActions = {
            "move-window-to-floating": true,
            "move-window-to-tiling": true,
            "set-window-width": true,
            "set-window-height": true,
            "move-floating-window": true
        };
        const kept = [];
        for (let i = 0; i < root._commandQueue.length; i++) {
            const cmd = root._commandQueue[i];
            if (Array.isArray(cmd) && cmd.length >= 4 && cmd[0] === "niri" && cmd[1] === "msg" && cmd[2] === "action" && modeActions[cmd[3]]) {
                continue;
            }
            kept.push(cmd);
        }
        root._commandQueue = kept;
    }

    function setMode(workspaceId, mode) {
        _flushPendingGenieRestore();
        const nextMode = mode === "float" ? "float" : "scroll";
        const targetWsId = _resolveTargetWorkspaceId(workspaceId);
        const prevMode = getWorkspaceMode(targetWsId);

        _purgePendingModeCommands();
        root._modeTransitionInFlight = true;
        root._modeTransitionTarget = nextMode;

        if (root.modeScope === "global") {
            root.globalMode = nextMode;
            _publish("globalMode", root.globalMode);
            if (nextMode === "scroll") {
                root._maximizedFloatGeometry = ({});
                root._maxFloatTransitionUntil = ({});
                root._snappedFloatState = ({});
                root._snapTransitionUntil = ({});
            }
            _applyModeToAllWorkspaces(nextMode);
        } else {
            if (targetWsId < 0) {
                root._modeTransitionInFlight = false;
                root._modeTransitionTarget = "";
                return;
            }
            const updated = Object.assign({}, root.workspaceModes);
            updated[String(targetWsId)] = nextMode;
            root.workspaceModes = updated;
            _publish("workspaceModes", root.workspaceModes);
            if (nextMode === "scroll") {
                const nextMax = Object.assign({}, root._maximizedFloatGeometry);
                let pruned = false;
                const mKeys = Object.keys(nextMax);
                for (let i = 0; i < mKeys.length; i++) {
                    const mw = _findWindowById(mKeys[i]);
                    if (!mw || mw.workspace_id === targetWsId) {
                        delete nextMax[mKeys[i]];
                        pruned = true;
                    }
                }
                if (pruned)
                    root._maximizedFloatGeometry = nextMax;

                const nextSnap = Object.assign({}, root._snappedFloatState);
                let snapPruned = false;
                const sKeys = Object.keys(nextSnap);
                for (let i = 0; i < sKeys.length; i++) {
                    const sw = _findWindowById(sKeys[i]);
                    if (!sw || sw.workspace_id === targetWsId) {
                        delete nextSnap[sKeys[i]];
                        snapPruned = true;
                    }
                }
                if (snapPruned)
                    root._snappedFloatState = nextSnap;
            }
            _applyModeToWorkspace(targetWsId, nextMode);
        }

        if (root._commandQueue.length === 0 && !root._commandBusy) {
            root._modeTransitionInFlight = false;
            root._modeTransitionTarget = "";
        }

        persistModes();
        _publish("currentMode", getWorkspaceMode(root.activeWorkspaceId));
        if (root.showModeSwitchHud && prevMode !== nextMode) {
            root._modeHudSeq++;
            const wsHud = targetWsId >= 0 ? root.workspaces[String(targetWsId)] : null;
            const hudIdx = wsHud && wsHud.idx !== undefined ? Number(wsHud.idx) : root.activeWorkspaceIdx;
            const hudEvent = {
                seq: root._modeHudSeq,
                mode: nextMode,
                workspaceIdx: hudIdx > 0 ? hudIdx : -1,
                timestamp: Date.now()
            };
            root.modeHudEvent = hudEvent;
            _publish("modeHudEvent", hudEvent);
        }
        _syncCsdButtonLayout();
        _publishFocusedGeometry();
        _publishSnapZoneRects();
        if (prevMode !== nextMode) {
            _syncFloatStyleFile();
        }
        if (nextMode === "float") {
            _scheduleBounceSweep(220);
        }
    }

    function _desiredButtonLayout() {
        // Suppress duplicate GTK headerbar buttons while the off-window floating pill is active
        if (root.floatingPillEnabled)
            return "";
        const mode = getWorkspaceMode(root.activeWorkspaceId);
        if (mode !== "float")
            return "";
        return root.windowStylePreset === "macos" ? "close,maximize:" : ":maximize,close";
    }

    function _resolveSafeArea(screenName, barConfigsOverride, outWOverride, outHOverride) {
        let outW = Number(outWOverride) || 0;
        let outH = Number(outHOverride) || 0;
        let dpr = 1.0;
        let screen = null;
        if (typeof Quickshell !== "undefined" && Quickshell.screens) {
            for (let i = 0; i < Quickshell.screens.length; i++) {
                if (Quickshell.screens[i].name === screenName) {
                    screen = Quickshell.screens[i];
                    break;
                }
            }
            if (!screen && Quickshell.screens.length > 0)
                screen = Quickshell.screens[0];
        }
        if (screen) {
            dpr = Math.max(1.0, Number(screen.devicePixelRatio ?? 1.0));
            if (outW <= 0) outW = Number(screen.width) || 0;
            if (outH <= 0) outH = Number(screen.height) || 0;
        }
        if (screenName && root.outputs[screenName] && root.outputs[screenName].logical) {
            const log = root.outputs[screenName].logical;
            if (outW <= 0) outW = Number(log.width) || 0;
            if (outH <= 0) outH = Number(log.height) || 0;
            if (Number(log.scale) > 0) dpr = Math.max(1.0, Number(log.scale));
        }
        if (outW <= 0) outW = 1920;
        if (outH <= 0) outH = 1080;

        let insetTop = 0;
        let insetBottom = 0;
        let insetLeft = 0;
        let insetRight = 0;

        const barConfigs = Array.isArray(barConfigsOverride)
            ? barConfigsOverride
            : ((typeof SettingsData !== "undefined" && Array.isArray(SettingsData.barConfigs))
                ? SettingsData.barConfigs
                : []);

        for (let i = 0; i < barConfigs.length; i++) {
            const b = barConfigs[i];
            if (!b || b.enabled === false || b.visible === false || b.autoHide === true)
                continue;
            let covers = true;
            if (!Array.isArray(barConfigsOverride) && screen && typeof SettingsData !== "undefined") {
                try {
                    if (typeof SettingsData.barConfigCoversScreen === "function")
                        covers = Boolean(SettingsData.barConfigCoversScreen(b, screen));
                    else if (Array.isArray(b.screenPreferences) && typeof SettingsData.isScreenInPreferences === "function")
                        covers = Boolean(SettingsData.isScreenInPreferences(screen, b.screenPreferences));
                } catch (err) {
                    covers = true;
                }
            }
            if (!covers)
                continue;

            const pos = Number(b.position ?? 0);
            const innerPad = Number(b.innerPadding ?? 4);
            const spacing = Math.max(0, Number(b.spacing ?? 4));
            const outerGap = (b.attachToScreenEdge === false) ? spacing : 0;
            const bottomGap = Math.max(0, Number(b.bottomGap ?? 0));
            let thick = 34;
            try {
                if (typeof Theme !== "undefined" && typeof Theme.barThickness === "function")
                    thick = Math.round(Math.max(20, Number(Theme.barThickness(innerPad, dpr)) + outerGap + bottomGap));
                else
                    thick = Math.round(Math.max(20, 32 + innerPad + outerGap + bottomGap));
            } catch (err) {
                thick = 34;
            }
            if (pos === 0 || pos === 4) insetTop = Math.max(insetTop, thick);
            else if (pos === 1 || pos === 5) insetBottom = Math.max(insetBottom, thick);
            else if (pos === 2 || pos === 6) insetLeft = Math.max(insetLeft, thick);
            else if (pos === 3 || pos === 7) insetRight = Math.max(insetRight, thick);
        }

        // Refine top inset using live tiled window geometry on the real screen when available
        if (insetTop > 0 && !Array.isArray(barConfigsOverride)) {
            for (let i = 0; i < root.windows.length; i++) {
                const w = root.windows[i];
                if (w && w.is_floating === false && w.layout && Array.isArray(w.layout.tile_size)) {
                    const ws = root.workspaces[String(w.workspace_id)];
                    if (screenName && ws && ws.output && ws.output !== screenName)
                        continue;
                    const logical = _getOutputGeometry(w.workspace_id);
                    const diff = (Number(logical.height) || 0) - (Number(w.layout.tile_size[1]) || 0) - insetBottom;
                    if (diff > 0 && diff < 120) {
                        insetTop = Math.round(diff);
                        break;
                    }
                }
            }
        }

        return {
            insetTop: Math.max(0, Math.round(insetTop)),
            insetBottom: Math.max(0, Math.round(insetBottom)),
            insetLeft: Math.max(0, Math.round(insetLeft)),
            insetRight: Math.max(0, Math.round(insetRight)),
            outW: Math.round(outW),
            outH: Math.round(outH),
            workW: Math.max(100, Math.round(outW - insetLeft - insetRight)),
            workH: Math.max(100, Math.round(outH - insetTop - insetBottom))
        };
    }

    function _getWorkspaceSafeArea(wsId) {
        const ws = root.workspaces[String(wsId)];
        const outName = (ws && ws.output) ? String(ws.output) : (Object.keys(root.outputs)[0] || "");
        const logical = _getOutputGeometry(wsId);
        return _resolveSafeArea(outName, null, logical.width, logical.height);
    }

    function _updateTopBarClearance() {
        const ws = root.workspaces[String(root.activeWorkspaceId)];
        const outName = (ws && ws.output) ? String(ws.output) : (Object.keys(root.outputs)[0] || "");
        const logical = _getOutputGeometry(root.activeWorkspaceId);
        const sa = _resolveSafeArea(outName, null, logical.width, logical.height);
        root.safeArea = sa;
        root.topBarClearance = sa.insetTop;
        _publish("safeArea", sa);
        _publish("topBarClearance", sa.insetTop);
    }

    function _applyButtonLayout(layout) {
        if (!root._csdInitialReadDone || layout === null || layout === undefined)
            return;
        const normalized = String(layout);
        if (root._lastAppliedButtonLayout === normalized)
            return;
        root._lastAppliedButtonLayout = normalized;
        enqueueCommand(["gsettings", "set", "org.gnome.desktop.wm.preferences", "button-layout", normalized]);
    }

    function _syncCsdButtonLayout() {
        if (!root.csdSyncEnabled || !root._csdInitialReadDone)
            return;
        _applyButtonLayout(_desiredButtonLayout());
    }

    function _clearSavedButtonLayout() {
        root._originalButtonLayout = "";
        root._hasSavedButtonLayout = false;
        root._csdInitialReadDone = false;
        if (root.pluginService && root.pluginId) {
            root.pluginService.savePluginState(root.pluginId, "hasSavedButtonLayout", false);
            root.pluginService.savePluginState(root.pluginId, "originalButtonLayout", "");
        }
    }

    function _restoreOriginalButtonLayout() {
        if (!root._csdInitialReadDone || !root._hasSavedButtonLayout)
            return;
        _applyButtonLayout(root._originalButtonLayout);
        _clearSavedButtonLayout();
    }

    function _applyModeToAllWorkspaces(mode) {
        const wsIds = Object.keys(root.workspaces);
        for (let i = 0; i < wsIds.length; i++) {
            const wsId = Number(wsIds[i]);
            if (_isStashWorkspaceId(wsId))
                continue;
            _applyModeToWorkspace(wsId, mode);
        }
    }

    function _applyModeToWorkspace(workspaceId, mode) {
        if (_isStashWorkspaceId(workspaceId))
            return;
        const matching = [];
        for (let i = 0; i < root.windows.length; i++) {
            const win = root.windows[i];
            if (win.workspace_id !== workspaceId)
                continue;
            if (String(win.id) in root.minimizedWindows)
                continue;
            if (isExcluded(win))
                continue;
            matching.push(win);
        }

        if (mode === "float") {
            const nextCascade = Object.assign({}, root._cascadeIndexByWorkspace);
            let idx = 0;
            for (let i = 0; i < matching.length; i++) {
                const win = matching[i];
                if (win.is_floating === true)
                    continue;
                applyFloatLayout(win, workspaceId, idx);
                idx++;
            }
            nextCascade[String(workspaceId)] = idx;
            root._cascadeIndexByWorkspace = nextCascade;
        } else {
            for (let i = 0; i < matching.length; i++) {
                const win = matching[i];
                if (win.is_floating !== true)
                    continue;
                enqueueAction(["move-window-to-tiling", "--id", String(win.id)]);
            }
            const nextCascade = Object.assign({}, root._cascadeIndexByWorkspace);
            nextCascade[String(workspaceId)] = 0;
            root._cascadeIndexByWorkspace = nextCascade;
        }
    }

    function _nextCascadeIndex(workspaceId) {
        const key = String(workspaceId);
        const current = root._cascadeIndexByWorkspace[key] || 0;
        const updated = Object.assign({}, root._cascadeIndexByWorkspace);
        updated[key] = current + 1;
        root._cascadeIndexByWorkspace = updated;
        return current;
    }

    function _getOutputGeometry(workspaceId) {
        const ws = root.workspaces[String(workspaceId)];
        const outName = ws ? ws.output : null;
        if (outName && root.outputs[outName] && root.outputs[outName].logical) {
            return root.outputs[outName].logical;
        }
        const names = Object.keys(root.outputs);
        if (names.length > 0 && root.outputs[names[0]] && root.outputs[names[0]].logical) {
            return root.outputs[names[0]].logical;
        }
        return { width: 1920, height: 1080 };
    }

    function _getTabHeadroom() {
        if (!root.floatingPillEnabled)
            return Math.round(Theme.spacingXS);
        if (root.floatingPillStyle === "floating-pill") {
            const pillH = Math.round(Theme.iconSizeMedium + Theme.spacingS);
            return pillH + Math.round(Theme.spacingXS + Theme.spacingXXS * 2);
        }
        const tabH = Math.round(Theme.iconSizeSmall + Theme.spacingS + Theme.spacingXXS);
        return tabH + Math.round(Theme.spacingXS);
    }

    function _getMinWorkY() {
        return _getTabHeadroom();
    }

    function _getMinOutputY() {
        return root.topBarClearance + _getTabHeadroom();
    }

    function _isEffectivelyMaximized(win) {
        if (!win)
            return false;
        const idKey = String(win.id);
        if (idKey in root._snappedFloatState)
            return false;
        if (idKey in root._maximizedFloatGeometry)
            return true;
        if (root.isInteractiveResizing && Number(win.id) === root.activeResizeWindowId)
            return false;
        if (!win.layout)
            return false;
        const logical = _getOutputGeometry(win.workspace_id);
        const outW = Number(logical.width) || 1920;
        const outH = Number(logical.height) || 1080;
        const workingH = Math.max(1, outH - root.topBarClearance);
        const tileW = Array.isArray(win.layout.tile_size) ? Number(win.layout.tile_size[0]) || 0 : 0;
        const tileH = Array.isArray(win.layout.tile_size) ? Number(win.layout.tile_size[1]) || 0 : 0;
        const winW = Array.isArray(win.layout.window_size) ? Number(win.layout.window_size[0]) || 0 : 0;
        const winH = Array.isArray(win.layout.window_size) ? Number(win.layout.window_size[1]) || 0 : 0;
        return (tileW >= outW - 24 && tileH >= workingH - 12) || (winW >= outW - 24 && winH >= workingH - 12);
    }

    readonly property string _ensureIncludeScript: [
        "import os, shutil, subprocess, sys",
        "cfg_dir = os.path.expanduser('~/.config/niri')",
        "dms_dir = os.path.join(cfg_dir, 'dms')",
        "cfg = os.path.join(cfg_dir, 'config.kdl')",
        "frag = os.path.join(dms_dir, 'niri-suite.kdl')",
        "inc_line = 'include optional=true \"dms/niri-suite.kdl\" // niriSuite'",
        "os.makedirs(dms_dir, exist_ok=True)",
        "val_dir = os.environ.get('XDG_RUNTIME_DIR') or os.path.join(os.environ.get('XDG_CACHE_HOME') or os.path.expanduser('~/.cache'), 'dms', 'niri-suite')",
        "os.makedirs(val_dir, mode=0o700, exist_ok=True)",
        "if not os.path.exists(frag):",
        "    ftmp = frag + '.tmp'",
        "    with open(ftmp, 'w', encoding='utf-8') as f: f.write('// Managed by niriSuite\\n')",
        "    os.replace(ftmp, frag)",
        "if not os.path.exists(cfg):",
        "    sys.exit(0)",
        "real_cfg = os.path.realpath(cfg)",
        "real_dir = os.path.dirname(real_cfg)",
        "bak = os.path.join(real_dir, 'config.kdl.niriSuite.bak')",
        "tmp = os.path.join(real_dir, '.config.kdl.nfs-tmp')",
        "with open(real_cfg, 'r', encoding='utf-8') as f: text = f.read()",
        "if 'dms/niri-suite.kdl' in text:",
        "    sys.exit(0)",
        "sep = '' if text.endswith('\\n') else '\\n'",
        "with open(tmp, 'w', encoding='utf-8') as f: f.write(text + sep + '\\n' + inc_line + '\\n')",
        "res = subprocess.run(['niri', 'validate', '-c', tmp], capture_output=True, text=True)",
        "if res.returncode != 0:",
        "    os.remove(tmp)",
        "    sys.stderr.write((res.stderr or res.stdout).strip())",
        "    sys.exit(2)",
        "if not os.path.exists(bak):",
        "    shutil.copy2(real_cfg, bak)",
        "os.replace(tmp, real_cfg)",
        "print('included')"
    ].join("\n")

    function _colorToKdlHex(col) {
        const hexByte = v => {
            const n = Math.max(0, Math.min(255, Math.round(v * 255)));
            return (n < 16 ? "0" : "") + n.toString(16);
        };
        return "#" + hexByte(col.r) + hexByte(col.g) + hexByte(col.b) + hexByte(col.a);
    }

    function _colorToGlslVec3(col) {
        const c = col ? Qt.color(col) : Qt.color(Theme.primary);
        const fmt = v => Math.max(0, Math.min(1, Number(v) || 0)).toFixed(4);
        return "vec3(" + fmt(c.r) + ", " + fmt(c.g) + ", " + fmt(c.b) + ")";
    }

    function _buildOpenShaderBlock(preset, primaryVec, coreVec) {
        if (preset === "prism") {
            return [
                "    window-open {",
                "        duration-ms 240",
                "        curve \"ease-out-cubic\"",
                "        custom-shader r\"",
                "            vec4 open_color(vec3 coords_geo, vec3 size_geo) {",
                "                vec3 THEME_PRIMARY = " + primaryVec + ";",
                "                vec3 THEME_CORE = " + coreVec + ";",
                "                float p = niri_clamped_progress;",
                "                float s = mix(0.94, 1.0, p);",
                "                vec2 uv = (coords_geo.xy - vec2(0.5)) / max(0.1, s) + vec2(0.5);",
                "                if (uv.x < 0.0 || uv.x > 1.0 || uv.y < 0.0 || uv.y > 1.0) {",
                "                    return vec4(0.0);",
                "                }",
                "                vec3 tc = niri_geo_to_tex * vec3(uv, 1.0);",
                "                vec4 col = texture2D(niri_tex, tc.st);",
                "                float alpha = smoothstep(0.0, 0.55, p);",
                "                float diag = uv.x * 0.72 + uv.y * 0.72;",
                "                float sweep = mix(-0.35, 1.75, p);",
                "                float d = abs(diag - sweep) / 0.18;",
                "                float band = exp(-(d * d)) * sin(p * 3.14159265);",
                "                vec3 sheen = mix(THEME_PRIMARY, THEME_CORE, band * 0.35) * band * 0.48;",
                "                return vec4(col.rgb * alpha + sheen * col.a * alpha, col.a * alpha);",
                "            }",
                "        \"",
                "    }"
            ];
        }
        if (preset === "ember") {
            return [
                "    window-open {",
                "        duration-ms 280",
                "        curve \"ease-out-cubic\"",
                "        custom-shader r\"",
                "            float hash21(vec2 p) {",
                "                p = fract(p * vec2(123.34, 456.21));",
                "                p += dot(p, p + 45.32);",
                "                return fract(p.x * p.y);",
                "            }",
                "            float vnoise(vec2 p) {",
                "                vec2 i = floor(p);",
                "                vec2 f = fract(p);",
                "                vec2 u = f * f * (3.0 - 2.0 * f);",
                "                float a = hash21(i);",
                "                float b = hash21(i + vec2(1.0, 0.0));",
                "                float c = hash21(i + vec2(0.0, 1.0));",
                "                float d = hash21(i + vec2(1.0, 1.0));",
                "                return mix(mix(a, b, u.x), mix(c, d, u.x), u.y);",
                "            }",
                "            float fbm(vec2 p) {",
                "                return vnoise(p) * 0.65 + vnoise(p * 2.03 + vec2(5.2, 1.3)) * 0.35;",
                "            }",
                "            vec4 open_color(vec3 coords_geo, vec3 size_geo) {",
                "                vec3 THEME_PRIMARY = " + primaryVec + ";",
                "                vec3 THEME_CORE = " + coreVec + ";",
                "                vec2 uv = coords_geo.xy;",
                "                if (uv.x < 0.0 || uv.x > 1.0 || uv.y < 0.0 || uv.y > 1.0) {",
                "                    return vec4(0.0);",
                "                }",
                "                float p = niri_clamped_progress;",
                "                float edge = min(min(uv.x, 1.0 - uv.x), min(uv.y, 1.0 - uv.y)) * 2.0;",
                "                float field = fbm(uv * 5.0) * 0.58 + edge * 0.42;",
                "                float thresh = mix(1.08, -0.18, p);",
                "                float reveal = smoothstep(thresh - 0.04, thresh + 0.04, field);",
                "                float rim = smoothstep(thresh - 0.08, thresh + 0.01, field) * (1.0 - smoothstep(thresh + 0.01, thresh + 0.11, field));",
                "                rim *= (1.0 - smoothstep(0.86, 1.0, p));",
                "                vec3 tc = niri_geo_to_tex * vec3(uv, 1.0);",
                "                vec4 col = texture2D(niri_tex, tc.st);",
                "                vec3 glow = mix(THEME_PRIMARY, THEME_CORE, rim * 0.45) * rim * 1.15;",
                "                float alpha = max(col.a * reveal, rim * 0.90);",
                "                return vec4(col.rgb * reveal + glow, alpha);",
                "            }",
                "        \"",
                "    }"
            ];
        }
        if (preset === "crt") {
            return [
                "    window-open {",
                "        duration-ms 220",
                "        curve \"ease-out-cubic\"",
                "        custom-shader r\"",
                "            vec4 open_color(vec3 coords_geo, vec3 size_geo) {",
                "                vec3 THEME_PRIMARY = " + primaryVec + ";",
                "                vec3 THEME_CORE = " + coreVec + ";",
                "                float p = niri_clamped_progress;",
                "                float sx = mix(0.06, 1.0, smoothstep(0.0, 0.38, p));",
                "                float sy = mix(0.012, 1.0, smoothstep(0.28, 1.0, p));",
                "                vec2 uv = vec2((coords_geo.x - 0.5) / max(0.02, sx) + 0.5, (coords_geo.y - 0.5) / max(0.01, sy) + 0.5);",
                "                vec4 col = vec4(0.0);",
                "                if (uv.x >= 0.0 && uv.x <= 1.0 && uv.y >= 0.0 && uv.y <= 1.0) {",
                "                    vec3 tc = niri_geo_to_tex * vec3(uv, 1.0);",
                "                    col = texture2D(niri_tex, tc.st);",
                "                }",
                "                float beamH = exp(-pow(abs(coords_geo.y - 0.5) / max(0.008, sy * 0.6), 2.0));",
                "                float beamX = smoothstep(0.52, 0.42, abs(coords_geo.x - 0.5) / max(0.04, sx));",
                "                float flash = (1.0 - smoothstep(0.28, 0.92, p)) * beamH * beamX;",
                "                vec3 glow = mix(THEME_PRIMARY, THEME_CORE, 0.55) * flash;",
                "                float alpha = max(col.a, clamp(flash, 0.0, 1.0));",
                "                return vec4(col.rgb + glow * 0.95, alpha);",
                "            }",
                "        \"",
                "    }"
            ];
        }
        if (preset === "portal") {
            return [
                "    window-open {",
                "        duration-ms 260",
                "        curve \"ease-out-cubic\"",
                "        custom-shader r\"",
                "            vec4 open_color(vec3 coords_geo, vec3 size_geo) {",
                "                vec3 THEME_PRIMARY = " + primaryVec + ";",
                "                vec3 THEME_CORE = " + coreVec + ";",
                "                float p = niri_clamped_progress;",
                "                float aspect = size_geo.x / max(size_geo.y, 1.0);",
                "                vec2 dp = vec2((coords_geo.x - 0.5) * aspect, coords_geo.y - 0.5);",
                "                float dist = length(dp);",
                "                float maxR = length(vec2(0.5 * aspect, 0.5)) * 1.08;",
                "                float radius = mix(0.0, maxR, p);",
                "                float mask = 1.0 - smoothstep(radius - 0.04, radius + 0.02, dist);",
                "                float ringD = abs(dist - radius) / 0.065;",
                "                float ring = exp(-(ringD * ringD)) * (1.0 - smoothstep(0.82, 1.0, p));",
                "                vec2 dir = dist > 0.001 ? dp / dist : vec2(0.0);",
                "                vec2 uv = coords_geo.xy - vec2(dir.x / max(aspect, 0.1), dir.y) * ring * 0.028;",
                "                vec4 col = vec4(0.0);",
                "                if (uv.x >= 0.0 && uv.x <= 1.0 && uv.y >= 0.0 && uv.y <= 1.0) {",
                "                    vec3 tc = niri_geo_to_tex * vec3(uv, 1.0);",
                "                    col = texture2D(niri_tex, tc.st);",
                "                }",
                "                vec3 glow = mix(THEME_PRIMARY, THEME_CORE, ring * 0.5) * ring * 1.25;",
                "                float alpha = max(col.a * mask, ring * 0.92);",
                "                return vec4(col.rgb * mask + glow, alpha);",
                "            }",
                "        \"",
                "    }"
            ];
        }
        if (preset === "glitch") {
            return [
                "    window-open {",
                "        duration-ms 220",
                "        curve \"ease-out-cubic\"",
                "        custom-shader r\"",
                "            float hash11(float p) {",
                "                p = fract(p * 0.1031);",
                "                p *= p + 33.33;",
                "                p *= p + p;",
                "                return fract(p);",
                "            }",
                "            vec4 open_color(vec3 coords_geo, vec3 size_geo) {",
                "                vec3 THEME_PRIMARY = " + primaryVec + ";",
                "                vec3 THEME_CORE = " + coreVec + ";",
                "                float p = niri_clamped_progress;",
                "                float rem = 1.0 - p;",
                "                float stepP = floor(p * 14.0);",
                "                float band = floor(coords_geo.y * 18.0);",
                "                float r = hash11(band * 17.13 + stepP * 31.7 + niri_random_seed * 97.3);",
                "                float shift = (r > 0.62 ? (r - 0.62) * 2.6 : 0.0) * (hash11(band + stepP) > 0.5 ? 1.0 : -1.0) * rem * 0.09;",
                "                vec2 uv = vec2(coords_geo.x + shift, coords_geo.y);",
                "                vec4 col = vec4(0.0);",
                "                vec4 colA = vec4(0.0);",
                "                if (uv.x >= 0.0 && uv.x <= 1.0 && uv.y >= 0.0 && uv.y <= 1.0) {",
                "                    col = texture2D(niri_tex, (niri_geo_to_tex * vec3(uv, 1.0)).st);",
                "                }",
                "                vec2 uvA = vec2(uv.x + rem * 0.022, uv.y);",
                "                if (uvA.x >= 0.0 && uvA.x <= 1.0 && uvA.y >= 0.0 && uvA.y <= 1.0) {",
                "                    colA = texture2D(niri_tex, (niri_geo_to_tex * vec3(uvA, 1.0)).st);",
                "                }",
                "                float scan = 0.88 + 0.12 * sin(coords_geo.y * max(size_geo.y, 1.0) * 1.4);",
                "                float alpha = smoothstep(0.0, 0.5, p);",
                "                vec3 split = mix(THEME_PRIMARY, THEME_CORE, 0.35) * abs(colA.a - col.a * 0.5) * rem * 0.55;",
                "                vec3 outRgb = mix(col.rgb, col.rgb * scan, rem * 0.8) * alpha + split;",
                "                return vec4(outRgb, max(col.a * alpha, colA.a * rem * 0.25));",
                "            }",
                "        \"",
                "    }"
            ];
        }
        if (preset === "laser") {
            return [
                "    window-open {",
                "        duration-ms 260",
                "        curve \"ease-out-cubic\"",
                "        custom-shader r\"",
                "            vec4 open_color(vec3 coords_geo, vec3 size_geo) {",
                "                vec3 THEME_PRIMARY = " + primaryVec + ";",
                "                vec3 THEME_CORE = " + coreVec + ";",
                "                vec2 uv = coords_geo.xy;",
                "                if (uv.x < 0.0 || uv.x > 1.0 || uv.y < 0.0 || uv.y > 1.0) {",
                "                    return vec4(0.0);",
                "                }",
                "                float p = niri_clamped_progress;",
                "                float beamY = p;",
                "                float revealed = 1.0 - smoothstep(beamY - 0.008, beamY + 0.008, uv.y);",
                "                vec4 col = texture2D(niri_tex, (niri_geo_to_tex * vec3(uv, 1.0)).st);",
                "                float dy = abs(uv.y - beamY);",
                "                float core = exp(-pow(dy / 0.008, 2.0));",
                "                float bloom = exp(-pow(dy / 0.055, 2.0)) * smoothstep(beamY - 0.14, beamY + 0.02, uv.y);",
                "                float fadeOut = 1.0 - smoothstep(0.88, 1.0, p);",
                "                vec3 laserRgb = (THEME_CORE * core * 1.15 + THEME_PRIMARY * bloom * 0.62) * fadeOut;",
                "                float laserA = clamp((core * 0.95 + bloom * 0.50) * fadeOut, 0.0, 1.0);",
                "                float alpha = max(col.a * revealed, laserA);",
                "                return vec4(col.rgb * revealed + laserRgb, alpha);",
                "            }",
                "        \"",
                "    }"
            ];
        }
        if (preset === "lens") {
            return [
                "    window-open {",
                "        duration-ms 250",
                "        curve \"ease-out-cubic\"",
                "        custom-shader r\"",
                "            vec4 sampleBokeh(vec2 uv, float radius, float aspect) {",
                "                vec4 acc = vec4(0.0);",
                "                float wsum = 0.0;",
                "                if (uv.x >= 0.0 && uv.x <= 1.0 && uv.y >= 0.0 && uv.y <= 1.0) {",
                "                    acc += texture2D(niri_tex, (niri_geo_to_tex * vec3(uv, 1.0)).st) * 2.0;",
                "                    wsum += 2.0;",
                "                }",
                "                vec2 rad = vec2(radius / max(aspect, 0.5), radius);",
                "                vec2 offs[8];",
                "                offs[0] = vec2(1.0, 0.0);",
                "                offs[1] = vec2(-1.0, 0.0);",
                "                offs[2] = vec2(0.0, 1.0);",
                "                offs[3] = vec2(0.0, -1.0);",
                "                offs[4] = vec2(0.7071, 0.7071);",
                "                offs[5] = vec2(-0.7071, 0.7071);",
                "                offs[6] = vec2(0.7071, -0.7071);",
                "                offs[7] = vec2(-0.7071, -0.7071);",
                "                for (int i = 0; i < 8; i++) {",
                "                    vec2 suv = uv + offs[i] * rad;",
                "                    if (suv.x >= 0.0 && suv.x <= 1.0 && suv.y >= 0.0 && suv.y <= 1.0) {",
                "                        acc += texture2D(niri_tex, (niri_geo_to_tex * vec3(suv, 1.0)).st);",
                "                        wsum += 1.0;",
                "                    }",
                "                }",
                "                return wsum > 0.0 ? acc / wsum : vec4(0.0);",
                "            }",
                "            vec4 open_color(vec3 coords_geo, vec3 size_geo) {",
                "                vec3 THEME_PRIMARY = " + primaryVec + ";",
                "                vec3 THEME_CORE = " + coreVec + ";",
                "                float p = niri_clamped_progress;",
                "                float s = mix(0.95, 1.0, p);",
                "                vec2 uv = (coords_geo.xy - vec2(0.5)) / max(0.1, s) + vec2(0.5);",
                "                if (uv.x < 0.0 || uv.x > 1.0 || uv.y < 0.0 || uv.y > 1.0) {",
                "                    return vec4(0.0);",
                "                }",
                "                float inv = 1.0 - p;",
                "                float r = 0.022 * inv * inv;",
                "                float aspect = size_geo.x / max(size_geo.y, 1.0);",
                "                vec4 col = (r < 0.0005) ? texture2D(niri_tex, (niri_geo_to_tex * vec3(uv, 1.0)).st) : sampleBokeh(uv, r, aspect);",
                "                float flareY = exp(-pow(abs(uv.y - 0.5) / 0.045, 2.0));",
                "                float flareX = exp(-pow(abs(uv.x - 0.5) / 0.48, 2.0));",
                "                float flare = flareY * flareX * inv * (1.0 - smoothstep(0.85, 1.0, p));",
                "                float alpha = smoothstep(0.0, 0.72, p);",
                "                vec3 glow = mix(THEME_PRIMARY, THEME_CORE, flare * 0.45) * flare * 0.58;",
                "                return vec4(col.rgb * alpha + glow * alpha, max(col.a * alpha, clamp(flare * 0.45 * alpha, 0.0, 1.0)));",
                "            }",
                "        \"",
                "    }"
            ];
        }
        if (preset === "vortex") {
            return [
                "    window-open {",
                "        duration-ms 270",
                "        curve \"ease-out-cubic\"",
                "        custom-shader r\"",
                "            vec4 open_color(vec3 coords_geo, vec3 size_geo) {",
                "                vec3 THEME_PRIMARY = " + primaryVec + ";",
                "                vec3 THEME_CORE = " + coreVec + ";",
                "                float p = niri_clamped_progress;",
                "                float inv = 1.0 - p;",
                "                float aspect = size_geo.x / max(size_geo.y, 1.0);",
                "                vec2 d = vec2((coords_geo.x - 0.5) * aspect, coords_geo.y - 0.5);",
                "                float dist = length(d);",
                "                float maxR = max(0.001, length(vec2(0.5 * aspect, 0.5)));",
                "                float nd = clamp(dist / maxR, 0.0, 1.0);",
                "                float sc = mix(0.25, 1.0, p);",
                "                float theta = 3.2 * (1.0 - nd) * inv * inv;",
                "                float ct = cos(theta);",
                "                float st = sin(theta);",
                "                vec2 rot = vec2(d.x * ct - d.y * st, d.x * st + d.y * ct) / max(0.15, sc);",
                "                vec2 uv = vec2(rot.x / max(aspect, 0.5) + 0.5, rot.y + 0.5);",
                "                vec4 col = vec4(0.0);",
                "                if (uv.x >= 0.0 && uv.x <= 1.0 && uv.y >= 0.0 && uv.y <= 1.0) {",
                "                    col = texture2D(niri_tex, (niri_geo_to_tex * vec3(uv, 1.0)).st);",
                "                }",
                "                float ringR = mix(0.08, maxR * 1.05, p);",
                "                float ring = exp(-pow(abs(dist - ringR) / 0.06, 2.0)) * inv;",
                "                float alpha = smoothstep(0.0, 0.55, p);",
                "                vec3 glow = mix(THEME_PRIMARY, THEME_CORE, ring * 0.45) * ring * 0.92;",
                "                return vec4(col.rgb * alpha + glow, max(col.a * alpha, clamp(ring * 0.80, 0.0, 1.0)));",
                "            }",
                "        \"",
                "    }"
            ];
        }
        if (preset === "warp") {
            return [
                "    window-open {",
                "        duration-ms 210",
                "        curve \"ease-out-cubic\"",
                "        custom-shader r\"",
                "            vec4 sampleChroma(vec2 uv, float shift) {",
                "                vec4 r = vec4(0.0);",
                "                vec4 g = vec4(0.0);",
                "                vec4 b = vec4(0.0);",
                "                vec2 ur = vec2(uv.x - shift, uv.y);",
                "                vec2 ug = uv;",
                "                vec2 ub = vec2(uv.x + shift, uv.y);",
                "                if (ur.x >= 0.0 && ur.x <= 1.0 && ur.y >= 0.0 && ur.y <= 1.0) {",
                "                    r = texture2D(niri_tex, (niri_geo_to_tex * vec3(ur, 1.0)).st);",
                "                }",
                "                if (ug.x >= 0.0 && ug.x <= 1.0 && ug.y >= 0.0 && ug.y <= 1.0) {",
                "                    g = texture2D(niri_tex, (niri_geo_to_tex * vec3(ug, 1.0)).st);",
                "                }",
                "                if (ub.x >= 0.0 && ub.x <= 1.0 && ub.y >= 0.0 && ub.y <= 1.0) {",
                "                    b = texture2D(niri_tex, (niri_geo_to_tex * vec3(ub, 1.0)).st);",
                "                }",
                "                float a = max(max(r.a, g.a), b.a);",
                "                return vec4(r.r, g.g, b.b, a);",
                "            }",
                "            vec4 open_color(vec3 coords_geo, vec3 size_geo) {",
                "                vec3 THEME_PRIMARY = " + primaryVec + ";",
                "                vec3 THEME_CORE = " + coreVec + ";",
                "                float p = niri_clamped_progress;",
                "                float inv = 1.0 - p;",
                "                float stretchX = mix(1.24, 1.0, p);",
                "                vec2 uv = vec2((coords_geo.x - 0.5) / max(0.2, stretchX) + 0.5, coords_geo.y);",
                "                float amt = inv * inv * 0.045;",
                "                vec4 acc = vec4(0.0);",
                "                acc += sampleChroma(uv + vec2(-amt * 1.4, 0.0), amt * 0.45) * 0.14;",
                "                acc += sampleChroma(uv + vec2(-amt * 0.7, 0.0), amt * 0.35) * 0.20;",
                "                acc += sampleChroma(uv, amt * 0.25) * 0.32;",
                "                acc += sampleChroma(uv + vec2(amt * 0.7, 0.0), amt * 0.35) * 0.20;",
                "                acc += sampleChroma(uv + vec2(amt * 1.4, 0.0), amt * 0.45) * 0.14;",
                "                float streak = exp(-pow(abs(coords_geo.y - 0.5) / 0.12, 2.0)) * inv * inv;",
                "                float alpha = smoothstep(0.0, 0.45, p);",
                "                vec3 glow = mix(THEME_PRIMARY, THEME_CORE, 0.35) * streak * 0.72;",
                "                return vec4(acc.rgb * alpha + glow * alpha, max(acc.a * alpha, clamp(streak * 0.5 * alpha, 0.0, 1.0)));",
                "            }",
                "        \"",
                "    }"
            ];
        }
        return [];
    }

    function _buildCloseShaderBlock(preset, primaryVec, coreVec) {
        if (preset === "prism") {
            return [
                "    window-close {",
                "        duration-ms 200",
                "        curve \"cubic-bezier\" 0.55 0.055 0.675 0.19",
                "        custom-shader r\"",
                "            vec4 close_color(vec3 coords_geo, vec3 size_geo) {",
                "                vec3 THEME_PRIMARY = " + primaryVec + ";",
                "                vec3 THEME_CORE = " + coreVec + ";",
                "                float t = niri_clamped_progress;",
                "                float s = mix(1.0, 0.95, t);",
                "                vec2 uv = (coords_geo.xy - vec2(0.5)) / max(0.1, s) + vec2(0.5);",
                "                if (uv.x < 0.0 || uv.x > 1.0 || uv.y < 0.0 || uv.y > 1.0) {",
                "                    return vec4(0.0);",
                "                }",
                "                vec3 tc = niri_geo_to_tex * vec3(uv, 1.0);",
                "                vec4 col = texture2D(niri_tex, tc.st);",
                "                float alpha = 1.0 - smoothstep(0.15, 1.0, t);",
                "                float diag = uv.x * 0.72 + uv.y * 0.72;",
                "                float sweep = mix(1.75, -0.35, t);",
                "                float d = abs(diag - sweep) / 0.18;",
                "                float band = exp(-(d * d)) * sin(t * 3.14159265);",
                "                vec3 sheen = mix(THEME_PRIMARY, THEME_CORE, band * 0.35) * band * 0.45;",
                "                return vec4(col.rgb * alpha + sheen * col.a * alpha, col.a * alpha);",
                "            }",
                "        \"",
                "    }"
            ];
        }
        if (preset === "ember") {
            return [
                "    window-close {",
                "        duration-ms 300",
                "        curve \"cubic-bezier\" 0.55 0.085 0.68 0.53",
                "        custom-shader r\"",
                "            float hash21(vec2 p) {",
                "                p = fract(p * vec2(123.34, 456.21));",
                "                p += dot(p, p + 45.32);",
                "                return fract(p.x * p.y);",
                "            }",
                "            float vnoise(vec2 p) {",
                "                vec2 i = floor(p);",
                "                vec2 f = fract(p);",
                "                vec2 u = f * f * (3.0 - 2.0 * f);",
                "                float a = hash21(i);",
                "                float b = hash21(i + vec2(1.0, 0.0));",
                "                float c = hash21(i + vec2(0.0, 1.0));",
                "                float d = hash21(i + vec2(1.0, 1.0));",
                "                return mix(mix(a, b, u.x), mix(c, d, u.x), u.y);",
                "            }",
                "            float fbm(vec2 p) {",
                "                return vnoise(p) * 0.65 + vnoise(p * 2.03 + vec2(5.2, 1.3)) * 0.35;",
                "            }",
                "            vec4 close_color(vec3 coords_geo, vec3 size_geo) {",
                "                vec3 THEME_PRIMARY = " + primaryVec + ";",
                "                vec3 THEME_CORE = " + coreVec + ";",
                "                vec2 uv = coords_geo.xy;",
                "                if (uv.x < 0.0 || uv.x > 1.0 || uv.y < 0.0 || uv.y > 1.0) {",
                "                    return vec4(0.0);",
                "                }",
                "                float t = niri_clamped_progress;",
                "                float edge = min(min(uv.x, 1.0 - uv.x), min(uv.y, 1.0 - uv.y)) * 2.0;",
                "                float field = (1.0 - uv.y) * 0.34 + edge * 0.34 + fbm(uv * 5.5) * 0.32;",
                "                float burn = mix(-0.14, 1.12, t);",
                "                float keep = smoothstep(burn - 0.02, burn + 0.05, field);",
                "                float rim = smoothstep(burn - 0.05, burn + 0.04, field) * (1.0 - smoothstep(burn + 0.04, burn + 0.16, field));",
                "                rim *= (1.0 - smoothstep(0.90, 1.0, t));",
                "                vec3 tc = niri_geo_to_tex * vec3(uv, 1.0);",
                "                vec4 col = texture2D(niri_tex, tc.st);",
                "                vec3 ember = mix(THEME_PRIMARY, THEME_CORE, rim * 0.55) * rim * 1.30;",
                "                float alpha = max(col.a * keep, rim * 0.95);",
                "                return vec4(col.rgb * keep + ember, alpha);",
                "            }",
                "        \"",
                "    }"
            ];
        }
        if (preset === "crt") {
            return [
                "    window-close {",
                "        duration-ms 220",
                "        curve \"cubic-bezier\" 0.55 0.055 0.675 0.19",
                "        custom-shader r\"",
                "            vec4 close_color(vec3 coords_geo, vec3 size_geo) {",
                "                vec3 THEME_PRIMARY = " + primaryVec + ";",
                "                vec3 THEME_CORE = " + coreVec + ";",
                "                float t = niri_clamped_progress;",
                "                float p1 = clamp(t / 0.60, 0.0, 1.0);",
                "                float p2 = clamp((t - 0.60) / 0.40, 0.0, 1.0);",
                "                float sy = mix(1.0, 0.014, p1 * p1);",
                "                float sx = mix(1.0, 0.015, p2 * p2);",
                "                vec2 uv = vec2((coords_geo.x - 0.5) / max(0.012, sx) + 0.5, (coords_geo.y - 0.5) / max(0.010, sy) + 0.5);",
                "                vec4 col = vec4(0.0);",
                "                if (uv.x >= 0.0 && uv.x <= 1.0 && uv.y >= 0.0 && uv.y <= 1.0) {",
                "                    vec3 tc = niri_geo_to_tex * vec3(uv, 1.0);",
                "                    col = texture2D(niri_tex, tc.st);",
                "                }",
                "                float scanY = exp(-pow(abs(coords_geo.y - 0.5) / max(0.008, sy * 0.75), 2.0));",
                "                float scanX = smoothstep(0.54, 0.42, abs(coords_geo.x - 0.5) / max(0.02, sx));",
                "                float intensity = smoothstep(0.10, 0.58, t) * (1.0 - smoothstep(0.75, 1.0, t));",
                "                float beam = scanY * scanX * intensity;",
                "                vec3 glow = mix(THEME_PRIMARY, THEME_CORE, 0.6) * beam * 1.25;",
                "                float winFade = 1.0 - smoothstep(0.45, 0.85, t);",
                "                float alpha = max(col.a * winFade, clamp(beam, 0.0, 1.0)) * (1.0 - smoothstep(0.88, 1.0, t));",
                "                return vec4(col.rgb * winFade + glow, alpha);",
                "            }",
                "        \"",
                "    }"
            ];
        }
        if (preset === "portal") {
            return [
                "    window-close {",
                "        duration-ms 240",
                "        curve \"cubic-bezier\" 0.55 0.055 0.675 0.19",
                "        custom-shader r\"",
                "            vec4 close_color(vec3 coords_geo, vec3 size_geo) {",
                "                vec3 THEME_PRIMARY = " + primaryVec + ";",
                "                vec3 THEME_CORE = " + coreVec + ";",
                "                float t = niri_clamped_progress;",
                "                float aspect = size_geo.x / max(size_geo.y, 1.0);",
                "                vec2 dp = vec2((coords_geo.x - 0.5) * aspect, coords_geo.y - 0.5);",
                "                float dist = length(dp);",
                "                float maxR = length(vec2(0.5 * aspect, 0.5)) * 1.08;",
                "                float radius = mix(maxR, 0.0, t);",
                "                float mask = 1.0 - smoothstep(radius - 0.03, radius + 0.02, dist);",
                "                float ringD = abs(dist - radius) / 0.06;",
                "                float ring = exp(-(ringD * ringD)) * smoothstep(0.0, 0.18, t) * (1.0 - smoothstep(0.86, 1.0, t));",
                "                vec2 dir = dist > 0.001 ? dp / dist : vec2(0.0);",
                "                vec2 uv = coords_geo.xy + vec2(dir.x / max(aspect, 0.1), dir.y) * ring * 0.028;",
                "                vec4 col = vec4(0.0);",
                "                if (uv.x >= 0.0 && uv.x <= 1.0 && uv.y >= 0.0 && uv.y <= 1.0) {",
                "                    vec3 tc = niri_geo_to_tex * vec3(uv, 1.0);",
                "                    col = texture2D(niri_tex, tc.st);",
                "                }",
                "                float coreDot = exp(-(dist * dist) / 0.0025) * smoothstep(0.55, 0.82, t) * (1.0 - smoothstep(0.88, 1.0, t));",
                "                vec3 glow = mix(THEME_PRIMARY, THEME_CORE, clamp(ring * 0.5 + coreDot * 0.6, 0.0, 1.0)) * (ring * 1.25 + coreDot * 1.4);",
                "                float alpha = max(col.a * mask, clamp(ring + coreDot, 0.0, 1.0) * 0.95);",
                "                return vec4(col.rgb * mask + glow, alpha);",
                "            }",
                "        \"",
                "    }"
            ];
        }
        if (preset === "glitch") {
            return [
                "    window-close {",
                "        duration-ms 200",
                "        curve \"cubic-bezier\" 0.55 0.055 0.675 0.19",
                "        custom-shader r\"",
                "            float hash11(float p) {",
                "                p = fract(p * 0.1031);",
                "                p *= p + 33.33;",
                "                p *= p + p;",
                "                return fract(p);",
                "            }",
                "            vec4 close_color(vec3 coords_geo, vec3 size_geo) {",
                "                vec3 THEME_PRIMARY = " + primaryVec + ";",
                "                vec3 THEME_CORE = " + coreVec + ";",
                "                float t = niri_clamped_progress;",
                "                float stepT = floor(t * 14.0);",
                "                float band = floor(coords_geo.y * 18.0);",
                "                float r = hash11(band * 17.13 + stepT * 31.7 + niri_random_seed * 97.3);",
                "                float shift = (r > 0.58 ? (r - 0.58) * 2.6 : 0.0) * (hash11(band + stepT) > 0.5 ? 1.0 : -1.0) * t * 0.11;",
                "                vec2 uv = vec2(coords_geo.x + shift, coords_geo.y);",
                "                vec4 col = vec4(0.0);",
                "                vec4 colA = vec4(0.0);",
                "                if (uv.x >= 0.0 && uv.x <= 1.0 && uv.y >= 0.0 && uv.y <= 1.0) {",
                "                    col = texture2D(niri_tex, (niri_geo_to_tex * vec3(uv, 1.0)).st);",
                "                }",
                "                vec2 uvA = vec2(uv.x - t * 0.025, uv.y);",
                "                if (uvA.x >= 0.0 && uvA.x <= 1.0 && uvA.y >= 0.0 && uvA.y <= 1.0) {",
                "                    colA = texture2D(niri_tex, (niri_geo_to_tex * vec3(uvA, 1.0)).st);",
                "                }",
                "                float scan = 0.86 + 0.14 * sin(coords_geo.y * max(size_geo.y, 1.0) * 1.4);",
                "                float alpha = 1.0 - smoothstep(0.25, 1.0, t);",
                "                vec3 split = mix(THEME_PRIMARY, THEME_CORE, 0.45) * abs(colA.a - col.a * 0.5) * t * 0.65 * (1.0 - smoothstep(0.85, 1.0, t));",
                "                return vec4(mix(col.rgb, col.rgb * scan, t * 0.85) * alpha + split, max(col.a * alpha, colA.a * t * 0.30 * alpha));",
                "            }",
                "        \"",
                "    }"
            ];
        }
        if (preset === "laser") {
            return [
                "    window-close {",
                "        duration-ms 260",
                "        curve \"cubic-bezier\" 0.55 0.055 0.675 0.19",
                "        custom-shader r\"",
                "            vec4 close_color(vec3 coords_geo, vec3 size_geo) {",
                "                vec3 THEME_PRIMARY = " + primaryVec + ";",
                "                vec3 THEME_CORE = " + coreVec + ";",
                "                vec2 uv = coords_geo.xy;",
                "                if (uv.x < 0.0 || uv.x > 1.0 || uv.y < 0.0 || uv.y > 1.0) {",
                "                    return vec4(0.0);",
                "                }",
                "                float t = niri_clamped_progress;",
                "                float beamY = t;",
                "                float kept = smoothstep(beamY - 0.008, beamY + 0.008, uv.y);",
                "                vec4 col = texture2D(niri_tex, (niri_geo_to_tex * vec3(uv, 1.0)).st);",
                "                float dy = abs(uv.y - beamY);",
                "                float core = exp(-pow(dy / 0.009, 2.0));",
                "                float bloom = exp(-pow(dy / 0.055, 2.0));",
                "                float tailFade = 1.0 - smoothstep(0.88, 1.0, t);",
                "                vec3 laserRgb = (THEME_CORE * core * 1.2 + THEME_PRIMARY * bloom * 0.65) * tailFade;",
                "                float laserA = clamp((core * 0.95 + bloom * 0.52) * tailFade, 0.0, 1.0);",
                "                float alpha = max(col.a * kept, laserA);",
                "                return vec4(col.rgb * kept + laserRgb, alpha);",
                "            }",
                "        \"",
                "    }"
            ];
        }
        if (preset === "lens") {
            return [
                "    window-close {",
                "        duration-ms 230",
                "        curve \"cubic-bezier\" 0.55 0.055 0.675 0.19",
                "        custom-shader r\"",
                "            vec4 sampleBokeh(vec2 uv, float radius, float aspect) {",
                "                vec4 acc = vec4(0.0);",
                "                float wsum = 0.0;",
                "                if (uv.x >= 0.0 && uv.x <= 1.0 && uv.y >= 0.0 && uv.y <= 1.0) {",
                "                    acc += texture2D(niri_tex, (niri_geo_to_tex * vec3(uv, 1.0)).st) * 2.0;",
                "                    wsum += 2.0;",
                "                }",
                "                vec2 rad = vec2(radius / max(aspect, 0.5), radius);",
                "                vec2 offs[8];",
                "                offs[0] = vec2(1.0, 0.0);",
                "                offs[1] = vec2(-1.0, 0.0);",
                "                offs[2] = vec2(0.0, 1.0);",
                "                offs[3] = vec2(0.0, -1.0);",
                "                offs[4] = vec2(0.7071, 0.7071);",
                "                offs[5] = vec2(-0.7071, 0.7071);",
                "                offs[6] = vec2(0.7071, -0.7071);",
                "                offs[7] = vec2(-0.7071, -0.7071);",
                "                for (int i = 0; i < 8; i++) {",
                "                    vec2 suv = uv + offs[i] * rad;",
                "                    if (suv.x >= 0.0 && suv.x <= 1.0 && suv.y >= 0.0 && suv.y <= 1.0) {",
                "                        acc += texture2D(niri_tex, (niri_geo_to_tex * vec3(suv, 1.0)).st);",
                "                        wsum += 1.0;",
                "                    }",
                "                }",
                "                return wsum > 0.0 ? acc / wsum : vec4(0.0);",
                "            }",
                "            vec4 close_color(vec3 coords_geo, vec3 size_geo) {",
                "                vec3 THEME_PRIMARY = " + primaryVec + ";",
                "                vec3 THEME_CORE = " + coreVec + ";",
                "                float t = niri_clamped_progress;",
                "                float s = mix(1.0, 0.96, t);",
                "                vec2 uv = (coords_geo.xy - vec2(0.5)) / max(0.1, s) + vec2(0.5);",
                "                if (uv.x < 0.0 || uv.x > 1.0 || uv.y < 0.0 || uv.y > 1.0) {",
                "                    return vec4(0.0);",
                "                }",
                "                float r = 0.024 * t * t;",
                "                float aspect = size_geo.x / max(size_geo.y, 1.0);",
                "                vec4 col = (r < 0.0005) ? texture2D(niri_tex, (niri_geo_to_tex * vec3(uv, 1.0)).st) : sampleBokeh(uv, r, aspect);",
                "                float flareY = exp(-pow(abs(uv.y - 0.5) / 0.048, 2.0));",
                "                float flareX = exp(-pow(abs(uv.x - 0.5) / 0.48, 2.0));",
                "                float alpha = 1.0 - smoothstep(0.18, 1.0, t);",
                "                float flare = flareY * flareX * sin(t * 3.14159265);",
                "                vec3 glow = mix(THEME_PRIMARY, THEME_CORE, flare * 0.45) * flare * 0.65;",
                "                return vec4(col.rgb * alpha + glow * alpha, max(col.a * alpha, clamp(flare * 0.48 * alpha, 0.0, 1.0)));",
                "            }",
                "        \"",
                "    }"
            ];
        }
        if (preset === "vortex") {
            return [
                "    window-close {",
                "        duration-ms 260",
                "        curve \"cubic-bezier\" 0.55 0.055 0.675 0.19",
                "        custom-shader r\"",
                "            vec4 close_color(vec3 coords_geo, vec3 size_geo) {",
                "                vec3 THEME_PRIMARY = " + primaryVec + ";",
                "                vec3 THEME_CORE = " + coreVec + ";",
                "                float t = niri_clamped_progress;",
                "                float aspect = size_geo.x / max(size_geo.y, 1.0);",
                "                vec2 d = vec2((coords_geo.x - 0.5) * aspect, coords_geo.y - 0.5);",
                "                float dist = length(d);",
                "                float maxR = max(0.001, length(vec2(0.5 * aspect, 0.5)));",
                "                float nd = clamp(dist / maxR, 0.0, 1.0);",
                "                float sc = mix(1.0, 0.12, t * t);",
                "                float theta = -3.4 * (1.0 - nd) * t * t;",
                "                float ct = cos(theta);",
                "                float st = sin(theta);",
                "                vec2 rot = vec2(d.x * ct - d.y * st, d.x * st + d.y * ct) / max(0.08, sc);",
                "                vec2 uv = vec2(rot.x / max(aspect, 0.5) + 0.5, rot.y + 0.5);",
                "                vec4 col = vec4(0.0);",
                "                if (uv.x >= 0.0 && uv.x <= 1.0 && uv.y >= 0.0 && uv.y <= 1.0) {",
                "                    col = texture2D(niri_tex, (niri_geo_to_tex * vec3(uv, 1.0)).st);",
                "                }",
                "                float sing = exp(-pow(dist / max(0.02, 0.09 * (1.0 - t * 0.7)), 2.0)) * sin(t * 3.14159265);",
                "                float alpha = 1.0 - smoothstep(0.32, 1.0, t);",
                "                vec3 glow = mix(THEME_PRIMARY, THEME_CORE, sing * 0.55) * sing * 1.15;",
                "                return vec4(col.rgb * alpha + glow, max(col.a * alpha, clamp(sing * 0.90, 0.0, 1.0)));",
                "            }",
                "        \"",
                "    }"
            ];
        }
        if (preset === "warp") {
            return [
                "    window-close {",
                "        duration-ms 200",
                "        curve \"cubic-bezier\" 0.55 0.055 0.675 0.19",
                "        custom-shader r\"",
                "            vec4 sampleChroma(vec2 uv, float shift) {",
                "                vec4 r = vec4(0.0);",
                "                vec4 g = vec4(0.0);",
                "                vec4 b = vec4(0.0);",
                "                vec2 ur = vec2(uv.x - shift, uv.y);",
                "                vec2 ug = uv;",
                "                vec2 ub = vec2(uv.x + shift, uv.y);",
                "                if (ur.x >= 0.0 && ur.x <= 1.0 && ur.y >= 0.0 && ur.y <= 1.0) {",
                "                    r = texture2D(niri_tex, (niri_geo_to_tex * vec3(ur, 1.0)).st);",
                "                }",
                "                if (ug.x >= 0.0 && ug.x <= 1.0 && ug.y >= 0.0 && ug.y <= 1.0) {",
                "                    g = texture2D(niri_tex, (niri_geo_to_tex * vec3(ug, 1.0)).st);",
                "                }",
                "                if (ub.x >= 0.0 && ub.x <= 1.0 && ub.y >= 0.0 && ub.y <= 1.0) {",
                "                    b = texture2D(niri_tex, (niri_geo_to_tex * vec3(ub, 1.0)).st);",
                "                }",
                "                float a = max(max(r.a, g.a), b.a);",
                "                return vec4(r.r, g.g, b.b, a);",
                "            }",
                "            vec4 close_color(vec3 coords_geo, vec3 size_geo) {",
                "                vec3 THEME_PRIMARY = " + primaryVec + ";",
                "                vec3 THEME_CORE = " + coreVec + ";",
                "                float t = niri_clamped_progress;",
                "                float stretchX = mix(1.0, 1.28, t * t);",
                "                vec2 uv = vec2((coords_geo.x - 0.5) / max(0.2, stretchX) + 0.5, coords_geo.y);",
                "                float amt = t * t * 0.050;",
                "                vec4 acc = vec4(0.0);",
                "                acc += sampleChroma(uv + vec2(-amt * 1.4, 0.0), amt * 0.45) * 0.14;",
                "                acc += sampleChroma(uv + vec2(-amt * 0.7, 0.0), amt * 0.35) * 0.20;",
                "                acc += sampleChroma(uv, amt * 0.25) * 0.32;",
                "                acc += sampleChroma(uv + vec2(amt * 0.7, 0.0), amt * 0.35) * 0.20;",
                "                acc += sampleChroma(uv + vec2(amt * 1.4, 0.0), amt * 0.45) * 0.14;",
                "                float streak = exp(-pow(abs(coords_geo.y - 0.5) / 0.12, 2.0)) * t;",
                "                float alpha = 1.0 - smoothstep(0.28, 1.0, t);",
                "                vec3 glow = mix(THEME_PRIMARY, THEME_CORE, 0.35) * streak * 0.78;",
                "                return vec4(acc.rgb * alpha + glow * alpha, max(acc.a * alpha, clamp(streak * 0.55 * alpha, 0.0, 1.0)));",
                "            }",
                "        \"",
                "    }"
            ];
        }
        return [];
    }

    function _buildResizeShaderBlock(preset, primaryVec) {
        if (preset === "prism") {
            return [
                "    window-resize {",
                "        duration-ms 200",
                "        curve \"ease-out-cubic\"",
                "        custom-shader r\"",
                "            vec4 resize_color(vec3 coords_curr_geo, vec3 size_curr_geo) {",
                "                vec3 THEME_PRIMARY = " + primaryVec + ";",
                "                float p = niri_clamped_progress;",
                "                vec3 prev_geo = niri_curr_geo_to_prev_geo * coords_curr_geo;",
                "                vec3 next_geo = niri_curr_geo_to_next_geo * coords_curr_geo;",
                "                vec4 c_prev = vec4(0.0);",
                "                vec4 c_next = vec4(0.0);",
                "                if (prev_geo.x >= 0.0 && prev_geo.x <= 1.0 && prev_geo.y >= 0.0 && prev_geo.y <= 1.0) {",
                "                    vec3 tp = niri_geo_to_tex_prev * coords_curr_geo;",
                "                    c_prev = texture2D(niri_tex_prev, tp.st);",
                "                }",
                "                if (next_geo.x >= 0.0 && next_geo.x <= 1.0 && next_geo.y >= 0.0 && next_geo.y <= 1.0) {",
                "                    vec3 tn = niri_geo_to_tex_next * coords_curr_geo;",
                "                    c_next = texture2D(niri_tex_next, tn.st);",
                "                }",
                "                vec4 col = mix(c_prev, c_next, smoothstep(0.0, 1.0, p));",
                "                float diag = coords_curr_geo.x * 0.72 + coords_curr_geo.y * 0.72;",
                "                float sweep = mix(-0.3, 1.7, p);",
                "                float d = abs(diag - sweep) / 0.16;",
                "                float band = exp(-(d * d)) * sin(p * 3.14159265);",
                "                return vec4(col.rgb + THEME_PRIMARY * band * 0.28 * col.a, col.a);",
                "            }",
                "        \"",
                "    }"
            ];
        }
        if (preset === "portal") {
            return [
                "    window-resize {",
                "        duration-ms 220",
                "        curve \"ease-out-cubic\"",
                "        custom-shader r\"",
                "            vec4 resize_color(vec3 coords_curr_geo, vec3 size_curr_geo) {",
                "                vec3 THEME_PRIMARY = " + primaryVec + ";",
                "                float p = niri_clamped_progress;",
                "                float aspect = size_curr_geo.x / max(size_curr_geo.y, 1.0);",
                "                vec2 dp = vec2((coords_curr_geo.x - 0.5) * aspect, coords_curr_geo.y - 0.5);",
                "                float dist = length(dp);",
                "                float maxR = length(vec2(0.5 * aspect, 0.5)) * 1.08;",
                "                float radius = mix(0.0, maxR, p);",
                "                float ringD = abs(dist - radius) / 0.075;",
                "                float ring = exp(-(ringD * ringD)) * sin(p * 3.14159265);",
                "                vec3 prev_geo = niri_curr_geo_to_prev_geo * coords_curr_geo;",
                "                vec3 next_geo = niri_curr_geo_to_next_geo * coords_curr_geo;",
                "                vec4 c_prev = vec4(0.0);",
                "                vec4 c_next = vec4(0.0);",
                "                if (prev_geo.x >= 0.0 && prev_geo.x <= 1.0 && prev_geo.y >= 0.0 && prev_geo.y <= 1.0) {",
                "                    c_prev = texture2D(niri_tex_prev, (niri_geo_to_tex_prev * coords_curr_geo).st);",
                "                }",
                "                if (next_geo.x >= 0.0 && next_geo.x <= 1.0 && next_geo.y >= 0.0 && next_geo.y <= 1.0) {",
                "                    c_next = texture2D(niri_tex_next, (niri_geo_to_tex_next * coords_curr_geo).st);",
                "                }",
                "                vec4 col = mix(c_prev, c_next, smoothstep(0.0, 1.0, p));",
                "                return vec4(col.rgb + THEME_PRIMARY * ring * 0.42 * col.a, col.a);",
                "            }",
                "        \"",
                "    }"
            ];
        }
        if (preset === "glitch") {
            return [
                "    window-resize {",
                "        duration-ms 180",
                "        curve \"ease-out-cubic\"",
                "        custom-shader r\"",
                "            float hash11(float p) {",
                "                p = fract(p * 0.1031);",
                "                p *= p + 33.33;",
                "                p *= p + p;",
                "                return fract(p);",
                "            }",
                "            vec4 resize_color(vec3 coords_curr_geo, vec3 size_curr_geo) {",
                "                vec3 THEME_PRIMARY = " + primaryVec + ";",
                "                float p = niri_clamped_progress;",
                "                float env = sin(p * 3.14159265);",
                "                float stepP = floor(p * 10.0);",
                "                float band = floor(coords_curr_geo.y * 14.0);",
                "                float r = hash11(band * 13.7 + stepP * 29.3 + size_curr_geo.x * 0.017 + size_curr_geo.y * 0.031);",
                "                float shift = (r > 0.68 ? 1.0 : 0.0) * (hash11(band + stepP) > 0.5 ? 1.0 : -1.0) * env * 0.03;",
                "                vec3 shifted = vec3(coords_curr_geo.x + shift, coords_curr_geo.y, 1.0);",
                "                vec3 prev_geo = niri_curr_geo_to_prev_geo * shifted;",
                "                vec3 next_geo = niri_curr_geo_to_next_geo * shifted;",
                "                vec4 c_prev = vec4(0.0);",
                "                vec4 c_next = vec4(0.0);",
                "                if (prev_geo.x >= 0.0 && prev_geo.x <= 1.0 && prev_geo.y >= 0.0 && prev_geo.y <= 1.0) {",
                "                    c_prev = texture2D(niri_tex_prev, (niri_geo_to_tex_prev * shifted).st);",
                "                }",
                "                if (next_geo.x >= 0.0 && next_geo.x <= 1.0 && next_geo.y >= 0.0 && next_geo.y <= 1.0) {",
                "                    c_next = texture2D(niri_tex_next, (niri_geo_to_tex_next * shifted).st);",
                "                }",
                "                vec4 col = mix(c_prev, c_next, smoothstep(0.0, 1.0, p));",
                "                float flash = (r > 0.78 ? 0.25 : 0.0) * env;",
                "                return vec4(col.rgb + THEME_PRIMARY * flash * col.a, col.a);",
                "            }",
                "        \"",
                "    }"
            ];
        }
        if (preset === "lens") {
            return [
                "    window-resize {",
                "        duration-ms 210",
                "        curve \"ease-out-cubic\"",
                "        custom-shader r\"",
                "            vec4 samplePair(vec3 cgeo, float mixT) {",
                "                vec3 prev_geo = niri_curr_geo_to_prev_geo * cgeo;",
                "                vec3 next_geo = niri_curr_geo_to_next_geo * cgeo;",
                "                vec4 cp = vec4(0.0);",
                "                vec4 cn = vec4(0.0);",
                "                if (prev_geo.x >= 0.0 && prev_geo.x <= 1.0 && prev_geo.y >= 0.0 && prev_geo.y <= 1.0) {",
                "                    cp = texture2D(niri_tex_prev, (niri_geo_to_tex_prev * cgeo).st);",
                "                }",
                "                if (next_geo.x >= 0.0 && next_geo.x <= 1.0 && next_geo.y >= 0.0 && next_geo.y <= 1.0) {",
                "                    cn = texture2D(niri_tex_next, (niri_geo_to_tex_next * cgeo).st);",
                "                }",
                "                return mix(cp, cn, mixT);",
                "            }",
                "            vec4 resize_color(vec3 coords_curr_geo, vec3 size_curr_geo) {",
                "                vec3 THEME_PRIMARY = " + primaryVec + ";",
                "                float p = niri_clamped_progress;",
                "                float mixT = smoothstep(0.0, 1.0, p);",
                "                float env = sin(p * 3.14159265);",
                "                float r = 0.015 * env;",
                "                if (r < 0.0005) {",
                "                    return samplePair(coords_curr_geo, mixT);",
                "                }",
                "                float aspect = size_curr_geo.x / max(size_curr_geo.y, 1.0);",
                "                vec2 rad = vec2(r / max(aspect, 0.5), r);",
                "                vec4 acc = samplePair(coords_curr_geo, mixT) * 2.0;",
                "                float wsum = 2.0;",
                "                vec2 offs[8];",
                "                offs[0] = vec2(1.0, 0.0);",
                "                offs[1] = vec2(-1.0, 0.0);",
                "                offs[2] = vec2(0.0, 1.0);",
                "                offs[3] = vec2(0.0, -1.0);",
                "                offs[4] = vec2(0.7071, 0.7071);",
                "                offs[5] = vec2(-0.7071, 0.7071);",
                "                offs[6] = vec2(0.7071, -0.7071);",
                "                offs[7] = vec2(-0.7071, -0.7071);",
                "                for (int i = 0; i < 8; i++) {",
                "                    vec3 sgeo = vec3(coords_curr_geo.xy + offs[i] * rad, 1.0);",
                "                    acc += samplePair(sgeo, mixT);",
                "                    wsum += 1.0;",
                "                }",
                "                vec4 col = acc / wsum;",
                "                float flareY = exp(-pow(abs(coords_curr_geo.y - 0.5) / 0.045, 2.0));",
                "                float flare = flareY * env;",
                "                return vec4(col.rgb + THEME_PRIMARY * flare * 0.28 * col.a, col.a);",
                "            }",
                "        \"",
                "    }"
            ];
        }
        if (preset === "warp") {
            return [
                "    window-resize {",
                "        duration-ms 180",
                "        curve \"ease-out-cubic\"",
                "        custom-shader r\"",
                "            vec4 samplePair(vec3 cgeo, float mixT) {",
                "                vec3 prev_geo = niri_curr_geo_to_prev_geo * cgeo;",
                "                vec3 next_geo = niri_curr_geo_to_next_geo * cgeo;",
                "                vec4 cp = vec4(0.0);",
                "                vec4 cn = vec4(0.0);",
                "                if (prev_geo.x >= 0.0 && prev_geo.x <= 1.0 && prev_geo.y >= 0.0 && prev_geo.y <= 1.0) {",
                "                    cp = texture2D(niri_tex_prev, (niri_geo_to_tex_prev * cgeo).st);",
                "                }",
                "                if (next_geo.x >= 0.0 && next_geo.x <= 1.0 && next_geo.y >= 0.0 && next_geo.y <= 1.0) {",
                "                    cn = texture2D(niri_tex_next, (niri_geo_to_tex_next * cgeo).st);",
                "                }",
                "                return mix(cp, cn, mixT);",
                "            }",
                "            vec4 resize_color(vec3 coords_curr_geo, vec3 size_curr_geo) {",
                "                vec3 THEME_PRIMARY = " + primaryVec + ";",
                "                float p = niri_clamped_progress;",
                "                float mixT = smoothstep(0.0, 1.0, p);",
                "                float env = sin(p * 3.14159265);",
                "                float amt = env * 0.020;",
                "                if (amt < 0.0005) {",
                "                    return samplePair(coords_curr_geo, mixT);",
                "                }",
                "                vec4 r = samplePair(vec3(coords_curr_geo.x - amt, coords_curr_geo.y, 1.0), mixT);",
                "                vec4 g = samplePair(coords_curr_geo, mixT);",
                "                vec4 b = samplePair(vec3(coords_curr_geo.x + amt, coords_curr_geo.y, 1.0), mixT);",
                "                vec4 s1 = samplePair(vec3(coords_curr_geo.x - amt * 0.5, coords_curr_geo.y, 1.0), mixT);",
                "                vec4 s2 = samplePair(vec3(coords_curr_geo.x + amt * 0.5, coords_curr_geo.y, 1.0), mixT);",
                "                float a = max(max(r.a, g.a), b.a);",
                "                vec3 rgb = vec3(r.r * 0.65 + s1.r * 0.35, g.g, b.b * 0.65 + s2.b * 0.35);",
                "                float streak = exp(-pow(abs(coords_curr_geo.y - 0.5) / 0.14, 2.0)) * env;",
                "                return vec4(rgb + THEME_PRIMARY * streak * 0.24 * a, a);",
                "            }",
                "        \"",
                "    }"
            ];
        }
        return [];
    }

    function _buildShaderAnimationBlock(openPreset, closePreset, resizePreset) {
        if (root.animationsDisabled)
            return [];
        const hasOpen = Boolean(openPreset && openPreset !== "off");
        const hasClose = Boolean(closePreset && closePreset !== "off");
        const hasResize = Boolean(resizePreset && resizePreset !== "off");
        if (!hasOpen && !hasClose && !hasResize)
            return [];

        const primaryVec = _colorToGlslVec3(Theme.primary);
        const coreVec = _colorToGlslVec3(Theme.blend(Qt.color(Theme.onPrimary), Theme.contrastLight, 0.45));
        const lines = ["", "animations {"];
        const openLines = _buildOpenShaderBlock(openPreset, primaryVec, coreVec);
        const closeLines = _buildCloseShaderBlock(closePreset, primaryVec, coreVec);
        const resizeLines = _buildResizeShaderBlock(resizePreset, primaryVec);
        for (let i = 0; i < openLines.length; i++)
            lines.push(openLines[i]);
        for (let i = 0; i < closeLines.length; i++)
            lines.push(closeLines[i]);
        for (let i = 0; i < resizeLines.length; i++)
            lines.push(resizeLines[i]);
        lines.push("}");
        return lines;
    }

    function _kdlRawString(val) {
        const s = String(val);
        let hashes = "#";
        while (s.indexOf("\"" + hashes) >= 0)
            hashes += "#";
        return "r" + hashes + "\"" + s + "\"" + hashes;
    }

    function _buildOpenFloatRuleBlock(spawnFloatActive, omitExclusions) {
        if (!spawnFloatActive)
            return [];
        const propW = Math.max(0.25, Math.min(1.0, root.defaultFloatWidth / 100)).toFixed(4);
        const propH = Math.max(0.25, Math.min(1.0, root.defaultFloatHeight / 100)).toFixed(4);

        const lines = ["", "window-rule {"];
        if (!omitExclusions) {
            for (let i = 0; i < root._excludedRegexes.length; i++) {
                const re = root._excludedRegexes[i];
                if (re && re.source)
                    lines.push("    exclude app-id=" + _kdlRawString("(?i)" + re.source));
            }
        }
        lines.push(
            "    open-floating true",
            "    default-column-width { proportion " + propW + "; }",
            "    default-window-height { proportion " + propH + "; }",
            "}"
        );
        return lines;
    }

    function _escapeRegexLiteral(s) {
        return String(s || "").replace(/[.*+?^${}()|[\]\\]/g, "\\$&");
    }

    function _hasOtherWithAppId(excludeWinId, appId) {
        if (!appId)
            return true;
        for (let i = 0; i < root.windows.length; i++) {
            const w = root.windows[i];
            if (!w || Number(w.id) === Number(excludeWinId))
                continue;
            if (String(w.app_id || "") === appId)
                return true;
        }
        const vKeys = Object.keys(root._veiledWindows);
        for (let i = 0; i < vKeys.length; i++) {
            const vk = vKeys[i];
            if (vk === String(excludeWinId))
                continue;
            const ve = root._veiledWindows[vk];
            if (ve && ve.appId === appId)
                return true;
        }
        return false;
    }

    function _hasVisibleTwin(excludeWinId, appId, title) {
        if (!appId || !title)
            return true;
        for (let i = 0; i < root.windows.length; i++) {
            const w = root.windows[i];
            if (!w || Number(w.id) === Number(excludeWinId))
                continue;
            const wk = String(w.id);
            if ((wk in root.minimizedWindows) || _isStashWorkspaceId(w.workspace_id))
                continue;
            if (String(w.app_id || "") === appId && String(w.title || "") === title)
                return true;
        }
        return false;
    }

    function _hasVeiledCollision(excludeWinId, appId, title) {
        const keys = Object.keys(root._veiledWindows);
        for (let i = 0; i < keys.length; i++) {
            const k = keys[i];
            if (k === String(excludeWinId))
                continue;
            const e = root._veiledWindows[k];
            if (e && e.appId === appId && e.title === title)
                return true;
        }
        return false;
    }

    function _addVeil(winId, appId, title) {
        if (!appId)
            return false;
        const appIdUnique = !_hasOtherWithAppId(winId, appId);
        if (!appIdUnique) {
            if (!title || _hasVisibleTwin(winId, appId, title) || _hasVeiledCollision(winId, appId, title))
                return false;
        }
        const idKey = String(winId);
        const next = Object.assign({}, root._veiledWindows);
        next[idKey] = {
            appId: appId,
            title: title || "",
            matchByAppIdOnly: appIdUnique,
            ts: Date.now()
        };
        root._veiledWindows = next;
        _syncFloatStyleFile();
        return true;
    }

    function _removeVeil(idKey, skipSync) {
        if (!idKey || !(idKey in root._veiledWindows))
            return false;
        const next = Object.assign({}, root._veiledWindows);
        delete next[idKey];
        root._veiledWindows = next;
        if (idKey in root._pendingVeilLiftIds) {
            const nextL = Object.assign({}, root._pendingVeilLiftIds);
            delete nextL[idKey];
            root._pendingVeilLiftIds = nextL;
        }
        if (Object.keys(root._pendingVeilLiftIds).length === 0)
            veiledDockLiftTimer.stop();
        if (!skipSync)
            _syncFloatStyleFile();
        return true;
    }

    function _clearAllVeils(skipSync) {
        const hadAny = Object.keys(root._veiledWindows).length > 0;
        root._veiledWindows = ({});
        root._pendingVeilLiftIds = ({});
        veiledDockLiftTimer.stop();
        veilWatchdogTimer.stop();
        if (hadAny && !skipSync)
            _syncFloatStyleFile();
    }

    function _liftPendingVeils() {
        veiledDockLiftTimer.stop();
        const ids = Object.keys(root._pendingVeilLiftIds);
        if (ids.length === 0)
            return;
        root._pendingVeilLiftIds = ({});
        let changed = false;
        const next = Object.assign({}, root._veiledWindows);
        for (let i = 0; i < ids.length; i++) {
            if (ids[i] in next) {
                delete next[ids[i]];
                changed = true;
            }
        }
        if (changed) {
            root._veiledWindows = next;
            _syncFloatStyleFile();
        }
        if (Object.keys(root._veiledWindows).length === 0)
            veilWatchdogTimer.stop();
    }

    function _buildFloatStyleContent(squareActive, shadowsActive, openPreset, closePreset, resizePreset, spawnFloatActive, veiledMap, squareAppId, omitExclusions) {
        const parts = ["// Managed by niriSuite — auto-included via optional=true."];
        const shaderLines = _buildShaderAnimationBlock(openPreset, closePreset, resizePreset);
        for (let i = 0; i < shaderLines.length; i++)
            parts.push(shaderLines[i]);
        const spawnLines = _buildOpenFloatRuleBlock(Boolean(spawnFloatActive), Boolean(omitExclusions));
        for (let i = 0; i < spawnLines.length; i++)
            parts.push(spawnLines[i]);
        // Override DMS's global tiled-state true so GTK/Firefox floating windows keep edge-resize cursors & hitboxes
        parts.push(
            "",
            "window-rule {",
            "    match is-floating=true",
            "    tiled-state false",
            "}"
        );
        if (shadowsActive) {
            const focusedShadowHex = _colorToKdlHex(Theme.withAlpha(Theme.contrastDark, 0.36));
            const unfocusedShadowHex = _colorToKdlHex(Theme.withAlpha(Theme.contrastDark, 0.18));
            parts.push(
                "",
                "window-rule {",
                "    match is-floating=true is-focused=true",
                "    shadow {",
                "        on",
                "        draw-behind-window true",
                "        softness 28",
                "        spread 3",
                "        offset x=0 y=8",
                "        color \"" + focusedShadowHex + "\"",
                "    }",
                "}",
                "",
                "window-rule {",
                "    match is-floating=true is-focused=false",
                "    shadow {",
                "        on",
                "        draw-behind-window true",
                "        softness 14",
                "        spread 0",
                "        offset x=0 y=4",
                "        color \"" + unfocusedShadowHex + "\"",
                "    }",
                "}"
            );
        }
        if (squareActive) {
            const sqApp = String(squareAppId || "");
            const sqMatch = sqApp
                ? ("    match app-id=" + _kdlRawString("^" + _escapeRegexLiteral(sqApp) + "$") + " is-floating=true is-active=true")
                : "    match is-floating=true is-active=true";
            parts.push(
                "",
                "window-rule {",
                sqMatch,
                "    geometry-corner-radius 0",
                "    clip-to-geometry true",
                "    border { off; }",
                "    focus-ring { off; }",
                "    shadow { off; }",
                "}"
            );
        }
        const vMap = veiledMap || ({});
        const vKeys = Object.keys(vMap);
        for (let vi = 0; vi < vKeys.length; vi++) {
            const ve = vMap[vKeys[vi]];
            if (!ve || !ve.appId)
                continue;
            const appPat = _kdlRawString("^" + _escapeRegexLiteral(ve.appId) + "$");
            let matchClause = "match app-id=" + appPat + " is-floating=true";
            if (!ve.matchByAppIdOnly && ve.title) {
                const titlePat = _kdlRawString("^" + _escapeRegexLiteral(ve.title) + "$");
                matchClause = "match app-id=" + appPat + " title=" + titlePat + " is-floating=true";
            } else if (!ve.matchByAppIdOnly && !ve.title) {
                continue;
            }
            parts.push(
                "",
                "window-rule {",
                "    " + matchClause,
                "    opacity 0.0",
                "    border { off; }",
                "    focus-ring { off; }",
                "    shadow { off; }",
                "    draw-border-with-background false",
                "    background-effect {",
                "        blur false",
                "        xray false",
                "    }",
                "}"
            );
        }
        return parts.join("\n") + "\n";
    }

    function _ensureFloatStyleInclude() {
        if (root._floatStyleIncludeChecked)
            return;
        root._floatStyleIncludeChecked = true;
        enqueueCommand(["python3", "-c", root._ensureIncludeScript]);
    }

    function _beginSuppressNiriConfigToast() {
        if (typeof NiriService === "undefined" || NiriService.suppressConfigToast === undefined)
            return;
        if (!NiriService.suppressConfigToast) {
            root._suppressingNiriToast = true;
            NiriService.suppressConfigToast = true;
        }
        niriToastRestoreTimer.restart();
    }

    function _buildFloatStyleSignature(squareActive, shadowsActive, openPreset, closePreset, resizePreset, spawnFloatActive, veiledMap, squareAppId) {
        const hasShader = (!root.animationsDisabled) && (
            (openPreset && openPreset !== "off") ||
            (closePreset && closePreset !== "off") ||
            (resizePreset && resizePreset !== "off")
        );
        const themeKey = hasShader ? (String(Theme.primary) + "|" + String(Theme.onPrimary)) : "";
        const shadowKey = shadowsActive ? String(Theme.contrastDark) : "";
        const vKeys = Object.keys(veiledMap || ({})).sort();
        let vKey = "";
        for (let i = 0; i < vKeys.length; i++) {
            const ve = veiledMap[vKeys[i]];
            if (ve && ve.appId)
                vKey += vKeys[i] + ":" + ve.appId + ":" + (ve.matchByAppIdOnly ? "1" : ve.title) + ";";
        }
        return [
            spawnFloatActive ? "1" : "0",
            squareActive ? ("1:" + squareAppId) : "0",
            shadowsActive ? "1" : "0",
            openPreset, closePreset, resizePreset,
            root.animationsDisabled ? "1" : "0",
            root.defaultFloatWidth, root.defaultFloatHeight,
            root.excludedApps,
            themeKey, shadowKey, vKey
        ].join("|");
    }

    function _commitFloatStyleContent(content, sig) {
        root._lastFloatStyleSignature = sig;
        root._lastFloatStyleContent = content;
        _beginSuppressNiriConfigToast();
        styleFileView.setText(content);
        if (typeof NiriService !== "undefined" && typeof NiriService.send === "function") {
            NiriService.send({ Action: { LoadConfigFile: {} } });
        }
    }

    function _syncFloatStyleFile() {
        if (root._destroying)
            return;
        const win = root.activeWindow;
        const squareActive = Boolean(
            root.squareMaximizedCorners &&
            win &&
            win.is_floating === true &&
            getWorkspaceMode(win.workspace_id) === "float" &&
            (String(win.id) in root._maximizedFloatGeometry)
        );
        const squareAppId = squareActive && win.app_id ? String(win.app_id) : "";
        const activeMode = getWorkspaceMode(root.activeWorkspaceId);
        const spawnFloatActive = activeMode === "float";
        const exclRejected = root.excludedApps.trim() !== "" && root._rejectedExcludedApps === root.excludedApps;
        const sig = _buildFloatStyleSignature(squareActive, root.floatingDepthShadows, root.openShaderPreset, root.closeShaderPreset, root.resizeShaderPreset, spawnFloatActive, root._veiledWindows, squareAppId) + (exclRejected ? "|omitExcl" : "");
        root._lastSyncedSpawnMode = activeMode;
        if (sig === root._lastFloatStyleSignature)
            return;

        const content = _buildFloatStyleContent(squareActive, root.floatingDepthShadows, root.openShaderPreset, root.closeShaderPreset, root.resizeShaderPreset, spawnFloatActive, root._veiledWindows, squareAppId, exclRejected);
        if (content === root._lastFloatStyleContent) {
            root._lastFloatStyleSignature = sig;
            return;
        }

        // Validate staged KDL once per distinct excludedApps value (cached rejection prevents validate loop!)
        if (spawnFloatActive && root.excludedApps.trim() !== "" && !exclRejected && root._validatedExcludedApps !== root.excludedApps) {
            root._pendingStyleContent = content;
            root._pendingStyleSig = sig;
            root._pendingSafeContent = _buildFloatStyleContent(squareActive, root.floatingDepthShadows, root.openShaderPreset, root.closeShaderPreset, root.resizeShaderPreset, spawnFloatActive, root._veiledWindows, squareAppId, true);
            root._pendingSafeSig = _buildFloatStyleSignature(squareActive, root.floatingDepthShadows, root.openShaderPreset, root.closeShaderPreset, root.resizeShaderPreset, spawnFloatActive, root._veiledWindows, squareAppId) + "|omitExcl";
            if (styleValidateProcess.running) {
                // Same excludedApps already validating — keep it running and commit latest payload on exit.
                if (root._validatingExcludedApps === root.excludedApps)
                    return;
                // Different/stale validation still tearing down — defer fresh launch until onExited fires.
                root._validateRunId++;
                root._validatingExcludedApps = "";
                root._restartValidatePending = true;
                styleValidateProcess.running = false;
                return;
            }
            root._validateRunId++;
            root._validateActiveRunId = root._validateRunId;
            root._validatingExcludedApps = root.excludedApps;
            root._restartValidatePending = false;
            validateFileView.setText(content);
            styleValidateProcess.running = true;
            return;
        }

        _commitFloatStyleContent(content, sig);
    }

    function _getNonAutoHideDockClearance(outName, outW, outH) {
        const res = { top: 0, bottom: 0, left: 0, right: 0 };
        let cfg = null;
        try {
            let screen = null;
            if (typeof Quickshell !== "undefined" && Quickshell.screens) {
                for (let i = 0; i < Quickshell.screens.length; i++) {
                    if (Quickshell.screens[i].name === outName) {
                        screen = Quickshell.screens[i];
                        break;
                    }
                }
                if (!screen && Quickshell.screens.length > 0)
                    screen = Quickshell.screens[0];
            }
            if (typeof SettingsData !== "undefined") {
                if (screen && typeof SettingsData.dockConfigsForScreen === "function") {
                    const list = SettingsData.dockConfigsForScreen(screen);
                    if (Array.isArray(list)) {
                        for (let i = 0; i < list.length; i++) {
                            if (list[i] && list[i].enabled !== false) {
                                cfg = list[i];
                                break;
                            }
                        }
                    }
                }
                if (!cfg && Array.isArray(SettingsData.dockConfigs)) {
                    for (let i = 0; i < SettingsData.dockConfigs.length; i++) {
                        if (SettingsData.dockConfigs[i] && SettingsData.dockConfigs[i].enabled !== false) {
                            cfg = SettingsData.dockConfigs[i];
                            break;
                        }
                    }
                }
            }
        } catch (err) {
            return res;
        }
        if (!cfg || cfg.enabled === false || cfg.autoHide === true || cfg.smartAutoHide === true)
            return res;
        const pos = (cfg.position !== undefined) ? Number(cfg.position) : 1;
        const iconSize = Math.max(24, Number(cfg.iconSize !== undefined ? cfg.iconSize : 43));
        const margin = Math.max(0, Number(cfg.margin !== undefined ? cfg.margin : 8));
        const bottomGap = Math.max(0, Number(cfg.bottomGap !== undefined ? cfg.bottomGap : 0));
        const border = cfg.borderEnabled ? Math.max(0, Number(cfg.borderThickness ?? 1)) : 0;
        const clearance = Math.round(iconSize + 12 + margin + bottomGap + border);
        if (pos === 0 || pos === 4) res.top = clearance;
        else if (pos === 2 || pos === 6) res.left = clearance;
        else if (pos === 3 || pos === 7) res.right = clearance;
        else res.bottom = clearance;
        return res;
    }

    function _getCascadeBounds(workspaceId, winWOverride, winHOverride) {
        const ws = root.workspaces[String(workspaceId)];
        const outName = (ws && ws.output) ? String(ws.output) : "";
        const logical = _getOutputGeometry(workspaceId);
        const sa = _resolveSafeArea(outName, null, logical.width, logical.height);
        const dock = _getNonAutoHideDockClearance(outName, sa.outW, sa.outH);

        const defaultW = Math.round(sa.workW * root.defaultFloatWidth / 100);
        const defaultH = Math.round(sa.workH * root.defaultFloatHeight / 100);
        const winW = (winWOverride > 0) ? Math.round(winWOverride) : defaultW;
        const winH = (winHOverride > 0) ? Math.round(winHOverride) : defaultH;

        const padL = dock.left > 0 ? dock.left : 0;
        const padR = dock.right > 0 ? dock.right : 12;
        const padT = dock.top > 0 ? dock.top : 0;
        const padB = dock.bottom > 0 ? dock.bottom : 12;

        const minWorkX = padL;
        const minWorkY = (root.preventPanelCollision ? Math.round(_getMinWorkY()) : 4) + padT;
        const maxWorkX = Math.max(minWorkX, sa.workW - padR - winW);
        const maxWorkY = Math.max(minWorkY, sa.workH - padB - winH);

        const usableW = Math.max(0, sa.workW - dock.left - dock.right - winW);
        const usableH = Math.max(0, sa.workH - dock.top - dock.bottom - winH);
        const centerX = Math.max(minWorkX, Math.min(maxWorkX, Math.round(dock.left + usableW / 2)));
        const centerY = Math.max(minWorkY, Math.min(maxWorkY, Math.round(dock.top + usableH / 2)));
        const originX = Math.max(minWorkX, Math.min(maxWorkX, minWorkX + Math.min(48, Math.max(0, Math.round(usableW / 2)))));
        const originY = minWorkY;

        return {
            sa: sa,
            winW: winW,
            winH: winH,
            minWorkX: minWorkX,
            minWorkY: minWorkY,
            maxWorkX: maxWorkX,
            maxWorkY: maxWorkY,
            centerX: centerX,
            centerY: centerY,
            originX: originX,
            originY: originY
        };
    }

    function _recordCascadeReservation(winId, wsId, x, y) {
        const now = Date.now();
        const next = {};
        const prev = root._recentCascadeReservations || {};
        const keys = Object.keys(prev);
        for (let i = 0; i < keys.length; i++) {
            const k = keys[i];
            if (prev[k] && prev[k].expiresAt > now)
                next[k] = prev[k];
        }
        next[String(winId)] = {
            wsId: Number(wsId),
            x: Math.round(x),
            y: Math.round(y),
            expiresAt: now + 1500
        };
        root._recentCascadeReservations = next;
    }

    function _isSmallTransientWindow(win) {
        if (!win || !win.layout)
            return false;
        const sz = Array.isArray(win.layout.window_size)
            ? win.layout.window_size
            : (Array.isArray(win.layout.tile_size) ? win.layout.tile_size : null);
        if (!sz || sz.length < 2)
            return false;
        const w = Number(sz[0]) || 0;
        const h = Number(sz[1]) || 0;
        if (w <= 0 || h <= 0)
            return false;
        return w < 260 || h < 180;
    }

    function _findAvailableCascadeSlot(win, workspaceId, preferSlotIndex) {
        let winW = 0;
        let winH = 0;
        if (win && win.layout) {
            const sz = Array.isArray(win.layout.tile_size)
                ? win.layout.tile_size
                : (Array.isArray(win.layout.window_size) ? win.layout.window_size : null);
            if (sz && sz.length >= 2) {
                winW = Number(sz[0]) || 0;
                winH = Number(sz[1]) || 0;
            }
        }
        const b = _getCascadeBounds(workspaceId, winW, winH);
        const step = root.cascadeOffset;
        if (step <= 0) {
            return { x: b.centerX, y: b.centerY, bounds: b, occupied: false };
        }

        const selfId = win ? Number(win.id) : -1;
        const wsNum = Number(workspaceId);
        const now = Date.now();
        const occupiedPts = [];

        for (let i = 0; i < root.windows.length; i++) {
            const w = root.windows[i];
            if (!w || Number(w.id) === selfId)
                continue;
            if (Number(w.workspace_id) !== wsNum)
                continue;
            const wk = String(w.id);
            if (_isStashWorkspaceId(w.workspace_id) || (wk in root.minimizedWindows))
                continue;
            if (w.is_floating !== true || _isFullscreenWindow(w) || _isEffectivelyMaximized(w))
                continue;
            if (!w.layout || !Array.isArray(w.layout.tile_pos_in_workspace_view) || w.layout.tile_pos_in_workspace_view.length < 2)
                continue;
            occupiedPts.push({
                x: (Number(w.layout.tile_pos_in_workspace_view[0]) || 0) - b.sa.insetLeft,
                y: (Number(w.layout.tile_pos_in_workspace_view[1]) || 0) - b.sa.insetTop
            });
        }

        const resMap = root._recentCascadeReservations || {};
        const rKeys = Object.keys(resMap);
        for (let i = 0; i < rKeys.length; i++) {
            const rk = rKeys[i];
            if (Number(rk) === selfId)
                continue;
            const re = resMap[rk];
            if (!re || re.expiresAt <= now || Number(re.wsId) !== wsNum)
                continue;
            occupiedPts.push({ x: re.x, y: re.y });
        }

        function isOccupied(tx, ty) {
            for (let i = 0; i < occupiedPts.length; i++) {
                if (Math.abs(occupiedPts[i].x - tx) <= 16 && Math.abs(occupiedPts[i].y - ty) <= 16)
                    return true;
            }
            return false;
        }

        // First try clean centered slot (1st window spawns centered; subsequent windows cascade)
        if (!isOccupied(b.centerX, b.centerY)) {
            return { x: b.centerX, y: b.centerY, bounds: b, occupied: false };
        }

        // Step down-right from center while staying inside 4-edge safe bounds
        for (let k = 1; k < 64; k++) {
            const tx = b.centerX + k * step;
            const ty = b.centerY + k * step;
            if (tx > b.maxWorkX || ty > b.maxWorkY)
                break;
            if (!isOccupied(tx, ty))
                return { x: Math.round(tx), y: Math.round(ty), bounds: b, occupied: true };
        }

        // Wrap around to top-left safe origin and scan diagonally (with horizontal row shifts)
        for (let rowShift = 0; rowShift < 8; rowShift++) {
            const startX = b.originX + rowShift * step;
            if (startX > b.maxWorkX)
                break;
            for (let k = 0; k < 64; k++) {
                const tx = startX + k * step;
                const ty = b.originY + k * step;
                if (tx > b.maxWorkX || ty > b.maxWorkY)
                    break;
                if (!isOccupied(tx, ty))
                    return { x: Math.round(tx), y: Math.round(ty), bounds: b, occupied: true };
            }
        }

        const fallback = _computeCascadePosition(workspaceId, preferSlotIndex || occupiedPts.length);
        return { x: fallback.x, y: fallback.y, bounds: b, occupied: true };
    }

    function _maybeCascadeNewWindow(win, workspaceId) {
        if (!win || win.id === undefined || win.id === null)
            return false;
        if (root.cascadeOffset <= 0)
            return false;
        const idKey = String(win.id);
        if (_isPending(root._pendingRestoreUntil, idKey) || _isPending(root._unstashingUntil, idKey) || _isPending(root._pendingMinimizeUntil, idKey))
            return false;
        if (_isStashWorkspaceId(win.workspace_id) || (idKey in root.minimizedWindows))
            return false;
        if (isExcluded(win) || _isFullscreenWindow(win) || _isEffectivelyMaximized(win))
            return false;
        if (_isSmallTransientWindow(win))
            return false;

        const slot = _findAvailableCascadeSlot(win, workspaceId, _nextCascadeIndex(workspaceId));
        _recordCascadeReservation(win.id, workspaceId, slot.x, slot.y);

        // If the window is already placed right at the chosen free slot, skip redundant IPC
        let alreadyAtSlot = false;
        if (win.layout && Array.isArray(win.layout.tile_pos_in_workspace_view) && win.layout.tile_pos_in_workspace_view.length >= 2) {
            const curWorkX = (Number(win.layout.tile_pos_in_workspace_view[0]) || 0) - slot.bounds.sa.insetLeft;
            const curWorkY = (Number(win.layout.tile_pos_in_workspace_view[1]) || 0) - slot.bounds.sa.insetTop;
            alreadyAtSlot = Math.abs(curWorkX - slot.x) <= 16 && Math.abs(curWorkY - slot.y) <= 16;
        }
        if (slot.occupied || !alreadyAtSlot) {
            enqueueAction(_formatMoveFloatingArgs(idKey, slot.x, slot.y));
            return true;
        }
        return false;
    }

    function _computeCascadePosition(workspaceId, cascadeIndex) {
        const b = _getCascadeBounds(workspaceId, 0, 0);
        if (root.cascadeOffset <= 0) {
            return { x: b.centerX, y: b.centerY };
        }
        const availX = Math.max(0, b.maxWorkX - b.originX);
        const availY = Math.max(0, b.maxWorkY - b.originY);
        const stepsX = Math.max(1, Math.floor(availX / root.cascadeOffset) + 1);
        const stepsY = Math.max(1, Math.floor(availY / root.cascadeOffset) + 1);
        const maxSteps = Math.max(1, Math.min(stepsX, stepsY));
        const slot = cascadeIndex % maxSteps;
        return {
            x: Math.max(b.minWorkX, Math.min(b.maxWorkX, Math.round(b.originX + slot * root.cascadeOffset))),
            y: Math.max(b.minWorkY, Math.min(b.maxWorkY, Math.round(b.originY + slot * root.cascadeOffset)))
        };
    }

    function _formatMoveFloatingArgs(winId, x, y) {
        // Niri treats signed values (-N / +N) as RELATIVE deltas; unsigned integers (>= 0) are ABSOLUTE.
        const ix = Math.max(0, Math.round(Number(x) || 0));
        const iy = Math.max(0, Math.round(Number(y) || 0));
        return ["move-floating-window", "--id", String(winId), "--x=" + ix, "--y=" + iy];
    }

    function _isGenuineHalfSnap(win) {
        if (!win)
            return false;
        const entry = root._snappedFloatState[String(win.id)];
        return Boolean(entry && (entry.zone === "left" || entry.zone === "right"));
    }

    function _windowEligibleForBounce(win) {
        if (!root.preventPanelCollision || !win || win.is_floating !== true)
            return false;
        const idKey = String(win.id);
        if (_isStashWorkspaceId(win.workspace_id) || (idKey in root.minimizedWindows))
            return false;
        if (isExcluded(win))
            return false;
        if (getWorkspaceMode(win.workspace_id) !== "float")
            return false;
        if (_isGenuineHalfSnap(win))
            return false;
        if (_isFullscreenWindow(win) || _isEffectivelyMaximized(win))
            return false;
        if (!win.layout || !Array.isArray(win.layout.tile_pos_in_workspace_view) || win.layout.tile_pos_in_workspace_view.length < 2)
            return false;
        return true;
    }

    function _windowNeedsBounce(win) {
        if (!_windowEligibleForBounce(win))
            return false;
        const posX = Number(win.layout.tile_pos_in_workspace_view[0]) || 0;
        const posY = Number(win.layout.tile_pos_in_workspace_view[1]) || 0;
        const ws = root.workspaces[String(win.workspace_id)];
        const outName = (ws && ws.output) ? String(ws.output) : "";
        const logical = _getOutputGeometry(win.workspace_id);
        const sa = _resolveSafeArea(outName, null, logical.width, logical.height);
        const workY = posY - sa.insetTop;
        const winW = Array.isArray(win.layout.tile_size) ? (Number(win.layout.tile_size[0]) || 0) : 0;
        const minWorkY = _getMinWorkY();
        const minOutputY = sa.insetTop + minWorkY;
        const maxOutputY = Math.max(minOutputY, sa.outH - sa.insetBottom - 80);
        const minOutputX = sa.insetLeft + (winW > 0 ? Math.min(0, 120 - winW) : -200);
        const maxOutputX = sa.outW - sa.insetRight - 120;
        return workY < minWorkY - 0.5 || posY > maxOutputY || posX < minOutputX || posX > maxOutputX;
    }

    function _windowShouldTriggerBounce(win) {
        if (!_windowEligibleForBounce(win))
            return false;
        if (root.activeWorkspaceId >= 0 && Number(win.workspace_id) !== root.activeWorkspaceId)
            return false;
        const idKey = String(win.id);
        if (_isPending(root._snapTransitionUntil, idKey) || _isPending(root._maxFloatTransitionUntil, idKey))
            return true;
        return _windowNeedsBounce(win);
    }

    function _scheduleBounceSweep(delayMs) {
        if (root._destroying || !root.preventPanelCollision)
            return;
        const waitMs = delayMs !== undefined ? Math.max(30, Number(delayMs) || 180) : 180;
        bounceGuardTimer.interval = waitMs;
        bounceGuardTimer.restart();
    }

    function _markInteractiveResize(winId) {
        const now = Date.now();
        const wasActive = root.isInteractiveResizing;
        root.activeResizeWindowId = Number(winId);
        root._activeResizeUntil = now + 260;
        if (!wasActive) {
            root.isInteractiveResizing = true;
            _publish("isInteractiveResizing", true);
        }
        activeResizeSettleTimer.interval = 260;
        activeResizeSettleTimer.restart();
    }

    function _enforceBounceOnActiveWorkspace() {
        if (root._destroying || !root.preventPanelCollision)
            return;
        const now = Date.now();
        if (root.isInteractiveResizing || now < root._activeResizeUntil) {
            _scheduleBounceSweep(Math.max(80, root._activeResizeUntil - now + 40));
            return;
        }
        const activeWsId = root.activeWorkspaceId;
        if (activeWsId < 0 || _isStashWorkspaceId(activeWsId))
            return;
        if (getWorkspaceMode(activeWsId) !== "float")
            return;
        const wsActive = root.workspaces[String(activeWsId)];
        const outNameActive = (wsActive && wsActive.output) ? String(wsActive.output) : "";
        const logical = _getOutputGeometry(activeWsId);
        const sa = _resolveSafeArea(outNameActive, null, logical.width, logical.height);
        const minWorkY = Math.round(_getMinWorkY());
        const minOutputY = sa.insetTop + minWorkY;
        const outW = sa.outW;
        const outH = sa.outH;
        const maxOutputY = Math.max(minOutputY, outH - sa.insetBottom - 80);
        const maxOutputX = outW - sa.insetRight - 120;

        let nextGraceWaitMs = 0;
        let nextCool = null;

        for (let i = 0; i < root.windows.length; i++) {
            const win = root.windows[i];
            if (!win || Number(win.workspace_id) !== activeWsId)
                continue;
            if (!_windowEligibleForBounce(win))
                continue;

            const idKey = String(win.id);
            if (_isPending(root._pendingRestoreUntil, idKey))
                continue;
            const graceUntil = Math.max(
                Number(root._snapTransitionUntil[idKey]) || 0,
                Number(root._maxFloatTransitionUntil[idKey]) || 0
            );
            if (now < graceUntil) {
                const wait = Math.max(30, graceUntil - now + 30);
                if (nextGraceWaitMs === 0 || wait < nextGraceWaitMs)
                    nextGraceWaitMs = wait;
                continue;
            }

            const posX = Number(win.layout.tile_pos_in_workspace_view[0]) || 0;
            const posY = Number(win.layout.tile_pos_in_workspace_view[1]) || 0;
            const workX = posX - sa.insetLeft;
            const workY = posY - sa.insetTop;
            const winW = Array.isArray(win.layout.tile_size) ? (Number(win.layout.tile_size[0]) || 0) : 0;
            const minOutputX = sa.insetLeft + (winW > 0 ? Math.min(0, 120 - winW) : -200);

            let targetWorkX = Math.max(0, Math.round(workX));
            let targetWorkY = Math.round(workY);
            let needsMove = false;

            if (workY < minWorkY - 0.5) {
                targetWorkY = minWorkY;
                needsMove = true;
            } else if (posY > maxOutputY) {
                targetWorkY = Math.max(minWorkY, Math.round(maxOutputY - sa.insetTop));
                needsMove = true;
            }

            if (posX < minOutputX) {
                targetWorkX = Math.max(0, Math.round(minOutputX - sa.insetLeft));
                needsMove = true;
            } else if (posX > maxOutputX) {
                targetWorkX = Math.max(0, Math.round(maxOutputX - sa.insetLeft));
                needsMove = true;
            }

            if (!needsMove)
                continue;

            const cooldown = root._bounceCooldownUntil[idKey] || 0;
            if (now < cooldown)
                continue;

            if (!nextCool)
                nextCool = Object.assign({}, root._bounceCooldownUntil);
            nextCool[idKey] = now + 250;
            enqueueAction(_formatMoveFloatingArgs(idKey, targetWorkX, targetWorkY));
        }

        if (nextCool)
            root._bounceCooldownUntil = nextCool;
        if (nextGraceWaitMs > 0)
            _scheduleBounceSweep(nextGraceWaitMs);
    }

    function applyFloatLayout(win, workspaceId, cascadeIndex) {
        if (!win || win.id === undefined || win.id === null)
            return;
        const idStr = String(win.id);
        const pos = (cascadeIndex !== undefined && cascadeIndex !== null)
            ? _computeCascadePosition(workspaceId, cascadeIndex)
            : _findAvailableCascadeSlot(win, workspaceId, _nextCascadeIndex(workspaceId));

        _recordCascadeReservation(win.id, workspaceId, pos.x, pos.y);
        enqueueAction(["move-window-to-floating", "--id", idStr]);
        enqueueAction(["set-window-width", "--id", idStr, root.defaultFloatWidth + "%"]);
        enqueueAction(["set-window-height", "--id", idStr, root.defaultFloatHeight + "%"]);
        enqueueAction(_formatMoveFloatingArgs(idStr, pos.x, pos.y));
    }

    // Settled-focus target resolution (bar buttons use settled; hotkeys use live)
    function _getTargetWindowObj() {
        if (root.settledFocusedWindow && root.settledFocusedWindow.id !== undefined) {
            const win = _findWindowById(root.settledFocusedWindow.id);
            if (win && !_isStashWorkspaceId(win.workspace_id))
                return win;
        }
        return root.activeWindow;
    }

    function _makeCompactWindow(win) {
        if (!win)
            return null;
        return {
            id: win.id,
            title: win.title || win.app_id || "Untitled",
            appId: win.app_id || "",
            isFloating: Boolean(win.is_floating),
            isMaximized: _computeIsMaximized(win)
        };
    }

    function _promoteSettledWindow(winId) {
        const win = _findWindowById(winId);
        if (!win || _isStashWorkspaceId(win.workspace_id))
            return;
        root.settledFocusedWindow = _makeCompactWindow(win);
        _publish("settledFocusedWindow", root.settledFocusedWindow);
        _publish("targetWindow", root.settledFocusedWindow);
    }

    // Virtual Minimize & Restore
    function _captureOriginGeom(win) {
        if (!win || !win.is_floating || !win.layout)
            return null;
        const pos = Array.isArray(win.layout.tile_pos_in_workspace_view) ? win.layout.tile_pos_in_workspace_view : null;
        const sz = Array.isArray(win.layout.tile_size)
            ? win.layout.tile_size
            : (Array.isArray(win.layout.window_size) ? win.layout.window_size : null);
        if (!pos && !sz)
            return null;
        const sa = _getWorkspaceSafeArea(win.workspace_id);
        const workX = pos ? Math.max(0, Math.round((Number(pos[0]) || 0) - sa.insetLeft)) : null;
        const workY = pos ? Math.max(0, Math.round((Number(pos[1]) || 0) - sa.insetTop)) : null;
        return {
            workX: workX,
            workY: workY,
            width: sz ? Math.max(100, Math.round(Number(sz[0]) || 0)) : null,
            height: sz ? Math.max(80, Math.round(Number(sz[1]) || 0)) : null
        };
    }

    function _computeLiveWindowScreenRect(win) {
        if (!win || !win.layout)
            return null;
        const pos = win.layout.tile_pos_in_workspace_view;
        const tileSz = win.layout.tile_size || win.layout.window_size;
        const winSz = win.layout.window_size || tileSz;
        if (!Array.isArray(pos) || pos.length < 2 || !Array.isArray(winSz) || winSz.length < 2)
            return null;
        const offset = Array.isArray(win.layout.window_offset_in_tile) ? win.layout.window_offset_in_tile : [0, 0];
        const w = Math.round(Number(winSz[0]) || (Array.isArray(tileSz) ? Number(tileSz[0]) : 0) || 0);
        const h = Math.round(Number(winSz[1]) || (Array.isArray(tileSz) ? Number(tileSz[1]) : 0) || 0);
        if (w <= 0 || h <= 0)
            return null;
        const ws = root.workspaces[String(win.workspace_id)];
        const outName = (ws && ws.output) ? String(ws.output) : (Object.keys(root.outputs)[0] || "");
        const logical = _getOutputGeometry(win.workspace_id);
        const outW = Math.max(320, Number(logical.width) || 1920);
        const outH = Math.max(240, Number(logical.height) || 1080);
        const isMax = _computeIsMaximized(win);
        const metrics = _resolveBorderMetrics(win);
        const radius = (isMax && root.squareMaximizedCorners) ? 0 : Math.max(0, Number(metrics.cornerRadius) || 0);
        return {
            x: Math.round((Number(pos[0]) || 0) + (Number(offset[0]) || 0)),
            y: Math.round((Number(pos[1]) || 0) + (Number(offset[1]) || 0)),
            width: w,
            height: h,
            radius: radius,
            output: outName,
            outputWidth: outW,
            outputHeight: outH
        };
    }

    function _computeRestoreScreenRect(target, win, entry, wasFloating) {
        const wsId = (target && target.wsId !== undefined && target.wsId >= 0)
            ? target.wsId
            : (win ? win.workspace_id : root.activeWorkspaceId);
        const ws = root.workspaces[String(wsId)];
        const outName = (ws && ws.output) ? String(ws.output) : (Object.keys(root.outputs)[0] || "");
        const sa = _getWorkspaceSafeArea(wsId);
        const outW = sa.outW;
        const outH = sa.outH;
        const workW = sa.workW;
        const workH = sa.workH;
        const defaultR = Math.max(0, Number(root.detectedCornerRadius) || 0);

        if (wasFloating && entry && entry.geom) {
            const g = entry.geom;
            const w = (g.width && g.width >= 100) ? Math.round(Number(g.width)) : Math.round(workW * root.defaultFloatWidth / 100);
            const h = (g.height && g.height >= 80) ? Math.round(Number(g.height)) : Math.round(workH * root.defaultFloatHeight / 100);
            const isMaxOrHalf = Boolean(g.height && g.height >= workH - 12);
            const isFullMax = Boolean(isMaxOrHalf && g.width && g.width >= workW - 24);
            const minWorkY = (root.preventPanelCollision && !isMaxOrHalf) ? Math.round(_getMinWorkY()) : 0;
            const x = Math.round(sa.insetLeft + ((g.workX !== null && g.workX !== undefined)
                ? Math.max(0, Math.round(Number(g.workX)))
                : Math.round((workW - w) / 2)));
            const y = Math.round(sa.insetTop + ((g.workY !== null && g.workY !== undefined)
                ? Math.max(minWorkY, Math.round(Number(g.workY)))
                : minWorkY));
            return {
                x: x,
                y: y,
                width: w,
                height: h,
                radius: (isFullMax && root.squareMaximizedCorners) ? 0 : defaultR,
                output: outName,
                outputWidth: outW,
                outputHeight: outH
            };
        }

        const winSz = (win && win.layout) ? (win.layout.window_size || win.layout.tile_size) : null;
        const w = (Array.isArray(winSz) && winSz.length >= 2 && Number(winSz[0]) > 40)
            ? Math.min(workW, Math.round(Number(winSz[0])))
            : Math.round(workW * root.defaultFloatWidth / 100);
        const h = (Array.isArray(winSz) && winSz.length >= 2 && Number(winSz[1]) > 40)
            ? Math.min(workH, Math.round(Number(winSz[1])))
            : Math.round(workH * root.defaultFloatHeight / 100);
        return {
            x: Math.round(sa.insetLeft + Math.max(0, (workW - w) / 2)),
            y: Math.round(sa.insetTop + Math.max(0, (workH - h) / 2)),
            width: w,
            height: h,
            radius: defaultR,
            output: outName,
            outputWidth: outW,
            outputHeight: outH
        };
    }

    function _resolveDockTarget(outName, outW, outH, winCenterX, winCenterY, appId, cfgOverride, pinsOverride) {
        const w = Math.max(320, Number(outW) || 1920);
        const h = Math.max(240, Number(outH) || 1080);
        let cfg = (cfgOverride !== undefined) ? cfgOverride : null;
        const useOverride = cfgOverride !== undefined;
        if (!useOverride) {
            try {
                let screen = null;
                if (typeof Quickshell !== "undefined" && Quickshell.screens) {
                    for (let i = 0; i < Quickshell.screens.length; i++) {
                        if (Quickshell.screens[i].name === outName) {
                            screen = Quickshell.screens[i];
                            break;
                        }
                    }
                    if (!screen && Quickshell.screens.length > 0)
                        screen = Quickshell.screens[0];
                }
                if (typeof SettingsData !== "undefined") {
                    if (screen && typeof SettingsData.dockConfigsForScreen === "function") {
                        const list = SettingsData.dockConfigsForScreen(screen);
                        if (Array.isArray(list)) {
                            for (let i = 0; i < list.length; i++) {
                                if (list[i] && list[i].enabled !== false) {
                                    cfg = list[i];
                                    break;
                                }
                            }
                        }
                    }
                    if (!cfg && Array.isArray(SettingsData.dockConfigs)) {
                        for (let i = 0; i < SettingsData.dockConfigs.length; i++) {
                            if (SettingsData.dockConfigs[i] && SettingsData.dockConfigs[i].enabled !== false) {
                                cfg = SettingsData.dockConfigs[i];
                                break;
                            }
                        }
                    }
                }
            } catch (err) {
                cfg = null;
            }
        }

        // No enabled dock on this screen: cleanly animate into the bottom-center screen edge without nulls/errors
        if (!cfg || cfg.enabled === false) {
            return {
                edge: "bottom",
                targetX: Math.round(w * 0.5),
                targetY: h,
                clearance: 0,
                mouthHalfW: 22,
                dockPresent: false
            };
        }

        // SettingsData.Position enum: 0=Top, 1=Bottom, 2=Left, 3=Right, 4=TopCenter, 5=BottomCenter, 6=LeftCenter, 7=RightCenter
        const pos = (cfg.position !== undefined) ? Number(cfg.position) : 1;
        let edge = "bottom";
        if (pos === 0 || pos === 4) edge = "top";
        else if (pos === 2 || pos === 6) edge = "left";
        else if (pos === 3 || pos === 7) edge = "right";

        const iconSize = Math.max(24, Number(cfg.iconSize !== undefined ? cfg.iconSize : 43));
        const itemSpacing = Math.max(0, Number((cfg.itemSpacing !== undefined ? cfg.itemSpacing : cfg.spacing) ?? 6));
        const margin = Math.max(0, Number(cfg.margin !== undefined ? cfg.margin : 8));
        const bottomGap = Math.max(0, Number(cfg.bottomGap !== undefined ? cfg.bottomGap : 0));
        const border = cfg.borderEnabled ? Math.max(0, Number(cfg.borderThickness ?? 1)) : 0;
        const innerPad = 12;
        const autoHide = Boolean(cfg.autoHide === true);
        // Auto-hide dock aims right at the screen edge (clearance = 0) so the window never stops mid-air
        const clearance = autoHide ? 0 : Math.round(iconSize + innerPad + margin + bottomGap + border);

        // Compute exact slot center along the live DMS Dock layout (launcher + pins + running + trash)
        const targetApp = String(appId || "").trim().toLowerCase();
        const isHoriz = (edge === "bottom" || edge === "top");
        const axisSpan = isHoriz ? w : h;
        let slotCenter = axisSpan * 0.5;
        try {
            const dockId = cfg.id ? String(cfg.id) : "dock";
            const rawPins = Array.isArray(pinsOverride)
                ? pinsOverride
                : ((typeof SessionData !== "undefined" && SessionData.dockPins && Array.isArray(SessionData.dockPins[dockId]))
                    ? SessionData.dockPins[dockId]
                    : []);
            const pins = [];
            const pinSet = {};
            for (let i = 0; i < rawPins.length; i++) {
                const pe = rawPins[i];
                const pid = (typeof pe === "string") ? pe : (pe && pe.id ? String(pe.id) : "");
                if (!pid)
                    continue;
                pins.push(pid.toLowerCase());
                pinSet[pid.toLowerCase()] = true;
            }

            const groupByApp = !cfg || cfg.groupByApp !== false;
            const showRunning = !cfg || cfg.showRunningApps !== false;
            const separateMode = Boolean(cfg && cfg.separatePinnedAndRunningApps === true && showRunning);

            let hasLauncher = Boolean(!cfg || cfg.launcherEnabled !== false);
            let hasTrash = Boolean(cfg && cfg.showTrash === true);
            if (cfg && Array.isArray(cfg.widgets)) {
                for (let wi = 0; wi < cfg.widgets.length; wi++) {
                    const wgt = cfg.widgets[wi];
                    if (wgt && wgt.widgetId === "dockLauncher")
                        hasLauncher = wgt.enabled !== false;
                    else if (wgt && wgt.widgetId === "dockTrash")
                        hasTrash = wgt.enabled !== false;
                }
            }

            const stride = iconSize + itemSpacing;

            if (separateMode) {
                // Separate pinned & running mode: ALL running apps (including pinned ones)
                // live in the right-side running-apps section after the separator, before Trash.
                const allRunning = [];
                const seenAll = {};
                for (let i = 0; i < root.windows.length; i++) {
                    const rw = root.windows[i];
                    if (!rw || !rw.app_id)
                        continue;
                    const aid = String(rw.app_id).trim().toLowerCase();
                    if (!aid)
                        continue;
                    if (groupByApp && seenAll[aid])
                        continue;
                    seenAll[aid] = true;
                    allRunning.push(aid);
                }
                const sepExtra = (pins.length > 0 && allRunning.length > 0) ? (1 + itemSpacing) : 0;
                const totalItems = (hasLauncher ? 1 : 0) + pins.length + allRunning.length + (hasTrash ? 1 : 0);
                if (totalItems > 0) {
                    const totalSpan = totalItems * iconSize + Math.max(0, totalItems - 1) * itemSpacing + sepExtra;
                    const dockStart = (axisSpan - totalSpan) * 0.5;
                    const dockRightEdge = dockStart + totalSpan;
                    const runningEndEdge = dockRightEdge - (hasTrash ? stride : 0);
                    const runningCount = Math.max(1, allRunning.length);
                    const runningWidth = runningCount * iconSize + Math.max(0, runningCount - 1) * itemSpacing;
                    const runningStart = runningEndEdge - runningWidth;
                    let runIdx = -1;
                    if (targetApp !== "") {
                        for (let i = 0; i < allRunning.length; i++) {
                            if (allRunning[i] === targetApp) {
                                runIdx = i;
                                break;
                            }
                        }
                        if (runIdx < 0) {
                            for (let i = 0; i < allRunning.length; i++) {
                                if (allRunning[i].indexOf(targetApp) >= 0 || targetApp.indexOf(allRunning[i]) >= 0) {
                                    runIdx = i;
                                    break;
                                }
                            }
                        }
                    }
                    const rawCenter = runIdx >= 0
                        ? (runningStart + runIdx * stride + iconSize * 0.5)
                        : (runningStart + runningWidth * 0.5);
                    slotCenter = Math.round(Math.max(iconSize, Math.min(axisSpan - iconSize, rawCenter)));
                }
            } else {
                // Combined mode: keep existing slot calculation unchanged (pinned slot if pinned, else unpinned running slot).
                const unpinned = [];
                const seenRun = {};
                if (showRunning) {
                    for (let i = 0; i < root.windows.length; i++) {
                        const rw = root.windows[i];
                        if (!rw || !rw.app_id)
                            continue;
                        const aid = String(rw.app_id).trim().toLowerCase();
                        if (!aid || pinSet[aid])
                            continue;
                        if (groupByApp && seenRun[aid])
                            continue;
                        seenRun[aid] = true;
                        unpinned.push(aid);
                    }
                }
                const totalItems = (hasLauncher ? 1 : 0) + pins.length + unpinned.length + (hasTrash ? 1 : 0);
                if (totalItems > 0 && targetApp !== "") {
                    const totalSpan = totalItems * iconSize + Math.max(0, totalItems - 1) * itemSpacing;
                    const dockStart = (axisSpan - totalSpan) * 0.5;
                    let foundIdx = -1;
                    let inUnpinned = false;
                    for (let i = 0; i < pins.length; i++) {
                        if (pins[i] === targetApp) {
                            foundIdx = i;
                            break;
                        }
                    }
                    if (foundIdx < 0) {
                        for (let i = 0; i < pins.length; i++) {
                            if (pins[i].indexOf(targetApp) >= 0 || targetApp.indexOf(pins[i]) >= 0) {
                                foundIdx = i;
                                break;
                            }
                        }
                    }
                    if (foundIdx < 0) {
                        for (let i = 0; i < unpinned.length; i++) {
                            if (unpinned[i] === targetApp) {
                                foundIdx = i;
                                inUnpinned = true;
                                break;
                            }
                        }
                    }
                    if (foundIdx >= 0) {
                        const slotPos = (hasLauncher ? 1 : 0) + (inUnpinned ? pins.length + foundIdx : foundIdx);
                        const offset = slotPos * stride + iconSize * 0.5;
                        slotCenter = Math.round(Math.max(iconSize, Math.min(axisSpan - iconSize, dockStart + offset)));
                    }
                }
            }
        } catch (err) {
            slotCenter = axisSpan * 0.5;
        }

        const mouthHalfW = Math.round(iconSize * 0.5);
        if (edge === "top") {
            return { edge: "top", targetX: slotCenter, targetY: clearance, clearance: clearance, mouthHalfW: mouthHalfW, dockPresent: true };
        }
        if (edge === "left") {
            return { edge: "left", targetX: clearance, targetY: slotCenter, clearance: clearance, mouthHalfW: mouthHalfW, dockPresent: true };
        }
        if (edge === "right") {
            return { edge: "right", targetX: w - clearance, targetY: slotCenter, clearance: clearance, mouthHalfW: mouthHalfW, dockPresent: true };
        }
        return { edge: "bottom", targetX: slotCenter, targetY: h - clearance, clearance: clearance, mouthHalfW: mouthHalfW, dockPresent: true };
    }

    function _emitStashFxEvent(direction, preset, rect, winOrEntry) {
        if (!rect || rect.width <= 0 || rect.height <= 0)
            return 0;
        const nextSeq = root._stashFxSeq + 1;
        root._stashFxSeq = nextSeq;
        const outW = rect.outputWidth || 1920;
        const outH = rect.outputHeight || 1080;
        const evtAppId = (winOrEntry && (winOrEntry.app_id || winOrEntry.appId)) ? String(winOrEntry.app_id || winOrEntry.appId) : "";
        const dock = _resolveDockTarget(rect.output || "", outW, outH, rect.x + rect.width * 0.5, rect.y + rect.height * 0.5, evtAppId);
        const evt = {
            seq: nextSeq,
            direction: direction,
            style: root.minimizeRestoreStyle,
            preset: preset || "off",
            windowId: winOrEntry && winOrEntry.id !== undefined ? Number(winOrEntry.id) : -1,
            x: rect.x,
            y: rect.y,
            width: rect.width,
            height: rect.height,
            radius: rect.radius,
            appId: (winOrEntry && (winOrEntry.app_id || winOrEntry.appId)) ? String(winOrEntry.app_id || winOrEntry.appId) : "",
            title: (winOrEntry && winOrEntry.title) ? String(winOrEntry.title) : "",
            output: rect.output || "",
            outputWidth: outW,
            outputHeight: outH,
            dockEdge: dock.edge,
            dockTargetX: dock.targetX,
            dockTargetY: dock.targetY,
            dockClearance: dock.clearance,
            dockMouthHalfW: dock.mouthHalfW,
            timestamp: Date.now()
        };
        root.stashFxEvent = evt;
        _publish("stashFxEvent", evt);
        return nextSeq;
    }

    function _dispatchRestoreActions(idKey, windowId, entry, target, win, wasFloating, switchFocusFirst, keepVeilActive) {
        _clearPending("_pendingParkMoveUntil", idKey);
        if (!keepVeilActive)
            _removeVeil(idKey);
        // Clear minimized state BEFORE dispatching move/focus actions so Niri's focus/layout
        // events arriving immediately afterward are never dropped as "stashed".
        if (idKey in root.minimizedWindows) {
            const nextMin = Object.assign({}, root.minimizedWindows);
            delete nextMin[idKey];
            root.minimizedWindows = nextMin;
            _rebuildMinimizedList();
            persistMinimized();
        }

        const alreadyOnTarget = Boolean(win && target && target.wsId !== undefined && Number(win.workspace_id) === Number(target.wsId));
        if (target && target.ref && !alreadyOnTarget) {
            enqueueAction(["move-window-to-workspace", "--window-id", idKey, "--focus", "false", target.ref]);
        }
        if (wasFloating && (!win || !win.is_floating)) {
            enqueueAction(["move-window-to-floating", "--id", idKey]);
        }
        if (wasFloating && entry && entry.geom) {
            const g = entry.geom;
            const saR = _getWorkspaceSafeArea(target && target.wsId >= 0 ? target.wsId : (win ? win.workspace_id : root.activeWorkspaceId));
            const workH = saR.workH;
            const isMaxOrHalf = Boolean(g.height && g.height >= workH - 12);
            const minWorkY = (root.preventPanelCollision && !isMaxOrHalf) ? Math.round(_getMinWorkY()) : 0;
            _markPending("_snapTransitionUntil", idKey, 450);
            if (g.width && g.width >= 100)
                enqueueAction(["set-window-width", "--id", idKey, String(Math.round(g.width))]);
            if (g.height && g.height >= 80)
                enqueueAction(["set-window-height", "--id", idKey, String(Math.round(g.height))]);
            if (g.workX !== null && g.workX !== undefined && g.workY !== null && g.workY !== undefined) {
                const safeY = Math.max(minWorkY, Math.round(Number(g.workY)));
                enqueueAction(_formatMoveFloatingArgs(idKey, Math.max(0, Math.round(Number(g.workX))), safeY));
            }
        }
        if (!switchFocusFirst && target && target.ref && (target.wsId !== root.activeWorkspaceId || Boolean(win && _isStashWorkspaceId(win.workspace_id)))) {
            enqueueAction(["focus-workspace", target.ref]);
        }
        enqueueAction(["focus-window", "--id", idKey]);
        _maybeUnsetEmptyStash(Number(windowId));

        // Refresh restored state directly from NiriService.windows (zero niri msg polling!)
        if (typeof NiriService !== "undefined" && Array.isArray(NiriService.windows)) {
            root.windows = NiriService.windows.slice();
        }
        _refreshActiveWindow();
        _publishFocusedGeometry();
    }

    function _flushPendingGenieRestore() {
        genieRestoreHandoffTimer.stop();
        const pending = root._pendingGenieRestore;
        if (!pending)
            return;
        root._pendingGenieRestore = null;
        const liveWin = _findWindowById(pending.windowId) || pending.win;
        _dispatchRestoreActions(pending.idKey, pending.windowId, pending.entry, pending.target, liveWin, pending.wasFloating, true);
    }

    function _dispatchStashMove(item) {
        if (!item || !item.stashTarget)
            return;
        if (!item.stashTarget.exists) {
            enqueueAction(["set-workspace-name", "--workspace", String(item.stashTarget.createIdx), root.stashWorkspaceName]);
        }
        enqueueAction(["move-window-to-workspace", "--window-id", item.idKey, "--focus", "false", item.stashTarget.ref]);
        if (item.willVeil) {
            // Apply invisible veil rule AFTER capture completed (so Minimize Genie had real pixels).
            // Skip +110px park shift so the real window stays at its exact (origX, origY) underneath.
            _addVeil(Number(item.idKey), item.veilAppId, item.veilTitle);
        } else if (item.parkX !== null && item.parkY !== null) {
            // Fallback for duplicate-titled twins: shift only Y downward inside stash so native Dock
            // clicks glide the real window smoothly upward via Niri's spring.
            _markPending("_pendingParkMoveUntil", item.idKey, 600);
            enqueueAction(_formatMoveFloatingArgs(item.idKey, item.parkX, item.parkY));
        }
    }

    function _flushPendingMinimizeStashes() {
        minimizeCaptureTimeoutTimer.stop();
        const queue = root._pendingMinimizeStashes;
        if (!Array.isArray(queue) || queue.length === 0)
            return;
        root._pendingMinimizeStashes = [];
        for (let i = 0; i < queue.length; i++) {
            _dispatchStashMove(queue[i]);
        }
    }

    function notifyStashFxReady(seq) {
        const queue = root._pendingMinimizeStashes;
        if (!Array.isArray(queue) || queue.length === 0)
            return;
        const remaining = [];
        for (let i = 0; i < queue.length; i++) {
            if (queue[i].seq === seq) {
                _dispatchStashMove(queue[i]);
            } else {
                remaining.push(queue[i]);
            }
        }
        root._pendingMinimizeStashes = remaining;
        if (remaining.length === 0)
            minimizeCaptureTimeoutTimer.stop();
    }

    function minimizeWindow(windowId) {
        _flushPendingGenieRestore();
        const win = (windowId !== undefined && windowId !== null)
            ? _findWindowById(windowId)
            : root.activeWindow;
        if (!win || win.id === undefined || win.id === null)
            return false;
        if (_isStashWorkspaceId(win.workspace_id))
            return false;

        const idKey = String(win.id);
        // Guard against double-minimize overwriting a valid pre-stash origin snapshot
        if ((idKey in root.minimizedWindows) && _isPending(root._pendingMinimizeUntil, idKey))
            return false;

        const originWsId = _resolveTargetWorkspaceId(win.workspace_id);
        const originWs = originWsId >= 0 ? root.workspaces[String(originWsId)] : null;
        if (originWs && _isStashName(originWs.name))
            return false;

        const meta = {
            id: win.id,
            appId: win.app_id || "",
            title: win.title || win.app_id || ("Window " + win.id),
            origWsId: (originWs && originWs.id !== undefined) ? Number(originWs.id) : originWsId,
            origWsName: (originWs && originWs.name) ? String(originWs.name) : "",
            origWsIdx: (originWs && originWs.idx !== undefined) ? Number(originWs.idx) : -1,
            origOutput: (originWs && originWs.output) ? String(originWs.output) : "",
            hadOtherWindowsOnWs: _workspaceHasWindows(originWsId, win.id),
            wasFloating: Boolean(win.is_floating),
            geom: _captureOriginGeom(win),
            timestamp: Date.now()
        };

        const fxRect = (root.minimizeRestoreFx && !root.animationsDisabled)
            ? _computeLiveWindowScreenRect(win)
            : null;

        const nextMin = Object.assign({}, root.minimizedWindows);
        nextMin[idKey] = meta;
        root.minimizedWindows = nextMin;
        _markPending("_pendingMinimizeUntil", idKey);
        _rebuildMinimizedList();
        persistMinimized();

        const stashTarget = _findOrReserveStashReference(win);
        const canVeil = Boolean(
            root.minimizeRestoreStyle === "genie"
            && !root.animationsDisabled
            && meta.wasFloating
            && meta.appId !== ""
            && (!_hasOtherWithAppId(win.id, meta.appId) || (meta.title !== "" && !_hasVisibleTwin(win.id, meta.appId, meta.title) && !_hasVeiledCollision(win.id, meta.appId, meta.title)))
        );
        let parkX = null;
        let parkY = null;
        if (!canVeil && meta.wasFloating && meta.geom && meta.geom.workX !== null && meta.geom.workY !== null) {
            const saP = _getWorkspaceSafeArea(originWsId);
            const workHP = saP.workH;
            const origH = Number(meta.geom.height) || 400;
            const isMaxOrHalf = origH >= workHP - 12;
            if (!isMaxOrHalf) {
                const origOutY = saP.insetTop + Number(meta.geom.workY);
                const maxParkOutY = saP.outH - saP.insetBottom - Math.max(120, Math.min(origH, saP.workH - 80));
                const parkOutY = Math.min(origOutY + 110, maxParkOutY);
                if (parkOutY > origOutY + 4) {
                    parkX = Math.max(0, Math.round(Number(meta.geom.workX)));
                    parkY = Math.max(0, Math.round(parkOutY - saP.insetTop));
                }
            }
        }
        const pendingItem = {
            idKey: idKey,
            stashTarget: stashTarget,
            seq: 0,
            willVeil: canVeil,
            veilAppId: meta.appId,
            veilTitle: meta.title,
            parkX: parkX,
            parkY: parkY
        };
        const overlayReady = floatingOverlayLoader.status === Loader.Ready && floatingOverlayLoader.item !== null;

        if (fxRect && overlayReady) {
            _flushPendingMinimizeStashes();
            pendingItem.seq = _emitStashFxEvent("minimize", root.closeShaderPreset, fxRect, win);
            root._pendingMinimizeStashes = [pendingItem];
            minimizeCaptureTimeoutTimer.restart();
        } else {
            if (fxRect)
                _emitStashFxEvent("minimize", root.closeShaderPreset, fxRect, win);
            _dispatchStashMove(pendingItem);
        }

        if (root.settledFocusedWindow && Number(root.settledFocusedWindow.id) === Number(win.id)) {
            root.settledFocusedWindow = null;
            _publish("settledFocusedWindow", null);
            _publish("targetWindow", root.focusedWindow);
        }
        return true;
    }

    function minimizeFocused() {
        return minimizeWindow(root.activeWindow ? root.activeWindow.id : null);
    }

    function minimizeTargetWindow() {
        const win = _getTargetWindowObj();
        return win ? minimizeWindow(win.id) : false;
    }

    function _executeRestore(windowId, entry, target, win, forceImmediate) {
        const idKey = String(windowId);
        const wasFloating = entry ? Boolean(entry.wasFloating) : Boolean(win && win.is_floating);

        // Flush any earlier pending genie restore so no window is ever stranded on stash
        if (root._pendingGenieRestore && root._pendingGenieRestore.idKey !== idKey) {
            _flushPendingGenieRestore();
        } else if (root._pendingGenieRestore && root._pendingGenieRestore.idKey === idKey) {
            return true;
        }

        // Cancel any still-queued stash move for this window if restored within the 30ms capture window
        if (root._pendingMinimizeStashes.length > 0) {
            const kept = [];
            for (let i = 0; i < root._pendingMinimizeStashes.length; i++) {
                if (root._pendingMinimizeStashes[i].idKey !== idKey)
                    kept.push(root._pendingMinimizeStashes[i]);
            }
            root._pendingMinimizeStashes = kept;
            if (kept.length === 0)
                minimizeCaptureTimeoutTimer.stop();
        }

        _markPending("_pendingRestoreUntil", idKey, root._transitionGraceMs);
        _clearPending("_pendingMinimizeUntil", idKey);
        if (target && target.wsId !== undefined && target.wsId >= 0) {
            const nextTargets = Object.assign({}, root._pendingRestoreTargetWs);
            nextTargets[idKey] = Number(target.wsId);
            root._pendingRestoreTargetWs = nextTargets;
        }

        const destWsId = (target && target.wsId !== undefined && target.wsId >= 0) ? Number(target.wsId) : -1;
        const destWsObj = destWsId >= 0 ? root.workspaces[String(destWsId)] : null;
        const destWsIdx = destWsObj && destWsObj.idx !== undefined ? Number(destWsObj.idx) : -1;
        const destWsName = destWsObj && destWsObj.name ? String(destWsObj.name) : "";
        const isSameWorkspaceRestore = (
            (destWsId >= 0 && root._lastNonStashWsId >= 0 && destWsId === root._lastNonStashWsId)
            || (destWsIdx > 0 && root._lastNonStashWsIdx > 0 && destWsIdx === root._lastNonStashWsIdx)
            || (destWsName !== "" && root._lastNonStashWsName !== "" && destWsName === root._lastNonStashWsName)
        );
        const windowStillOnStash = Boolean(win && _isStashWorkspaceId(win.workspace_id));

        const isVeiled = idKey in root._veiledWindows;
        const overlayReady = floatingOverlayLoader.status === Loader.Ready && floatingOverlayLoader.item !== null;
        const canEmitAnyRestoreFx = isSameWorkspaceRestore
            && root.minimizeRestoreStyle !== "off"
            && !root.animationsDisabled
            && overlayReady
            && !root._destroying;
        const canPlayVeiledDockGenie = canEmitAnyRestoreFx
            && forceImmediate
            && isVeiled
            && root.minimizeRestoreStyle === "genie";
        const canPlayRestoreFx = canEmitAnyRestoreFx && !forceImmediate && windowStillOnStash;
        const canPlayDockRise = canEmitAnyRestoreFx && forceImmediate && !canPlayVeiledDockGenie;
        const restoreRect = canEmitAnyRestoreFx
            ? _computeRestoreScreenRect(target, win, entry, wasFloating)
            : null;
        const hasValidRestoreRect = Boolean(restoreRect && restoreRect.width > 0 && restoreRect.height > 0);
        const useGenieHandoff = canPlayRestoreFx
            && root.minimizeRestoreStyle === "genie"
            && hasValidRestoreRect;

        if (canPlayVeiledDockGenie && hasValidRestoreRect) {
            // Real window was already moved on frame 0 by DMS Dock click, but is 100% invisible
            // under its veil rule! Play the exact mirrored 64-slice Reverse Dock Genie, hold veil
            // until t=310ms (inside opaque 320..365ms frame), with a hard 600ms watchdog failsafe.
            const nextL = Object.assign({}, root._pendingVeilLiftIds);
            nextL[idKey] = true;
            root._pendingVeilLiftIds = nextL;
            // Emit stashFxEvent BEFORE _dispatchRestoreActions deletes minimizedWindows[idKey],
            // otherwise SuiteOverlay._pruneSnapshotCache() evicts the cached snapshot first!
            _emitStashFxEvent("restore", root.openShaderPreset, restoreRect, win || entry);
            _dispatchRestoreActions(idKey, windowId, entry, target, win, wasFloating, false, true);
            veiledDockLiftTimer.restart();
            veilWatchdogTimer.restart();
            return true;
        }

        if (useGenieHandoff) {
            const stashWsId = Number(win.workspace_id);
            root._pendingGenieRestore = {
                windowId: windowId,
                idKey: idKey,
                entry: entry,
                target: target,
                win: win,
                wasFloating: wasFloating,
                destWsId: destWsId,
                destWsIdx: destWsIdx,
                destWsName: destWsName,
                stashWsId: stashWsId,
                startedAt: Date.now()
            };
            // Switch focus to destination workspace FIRST while keeping the real window parked on stash
            if (target && target.ref && (target.wsId !== root.activeWorkspaceId || windowStillOnStash)) {
                enqueueAction(["focus-workspace", target.ref]);
            }
            _emitStashFxEvent("restore", root.openShaderPreset, restoreRect, win || entry);
            genieRestoreHandoffTimer.restart();
            return true;
        }

        // Cross-workspace restore (0ms unveil, zero FX) OR duplicate-twin Dock click (dock-rise ribbon):
        _dispatchRestoreActions(idKey, windowId, entry, target, win, wasFloating, false, false);
        if (canPlayDockRise && hasValidRestoreRect) {
            _emitStashFxEvent("dock-rise", root.openShaderPreset, restoreRect, win || entry);
        } else if (canPlayRestoreFx && hasValidRestoreRect) {
            _emitStashFxEvent("restore", root.openShaderPreset, restoreRect, win || entry);
        }
        return true;
    }

    function _findStashCandidateWindow(stashWs) {
        if (!stashWs)
            return null;
        if (stashWs.active_window_id !== null && stashWs.active_window_id !== undefined) {
            const activeW = _findWindowById(stashWs.active_window_id);
            if (activeW && Number(activeW.workspace_id) === Number(stashWs.id))
                return activeW;
        }
        for (let i = 0; i < root.windows.length; i++) {
            const w = root.windows[i];
            if (w && Number(w.workspace_id) === Number(stashWs.id) && w.is_focused === true)
                return w;
        }
        for (let i = 0; i < root.minimizedList.length; i++) {
            const mw = _findWindowById(root.minimizedList[i].id);
            if (mw && Number(mw.workspace_id) === Number(stashWs.id))
                return mw;
        }
        for (let i = 0; i < root.windows.length; i++) {
            const w = root.windows[i];
            if (w && Number(w.workspace_id) === Number(stashWs.id))
                return w;
        }
        return null;
    }

    function _countWindowsOnWorkspace(wsId) {
        let count = 0;
        for (let i = 0; i < root.windows.length; i++) {
            if (Number(root.windows[i].workspace_id) === Number(wsId))
                count++;
        }
        return count;
    }

    // Unified, idempotent auto-unstash for Alt+Tab, Overview, Dock, and stash workspace entry
    function _checkAutoUnstash(winId) {
        if (root._destroying || winId === null || winId === undefined)
            return false;
        const idKey = String(winId);
        // Never duplicate-trigger or disturb an in-flight Genie restore for the same window
        if (root._pendingGenieRestore && root._pendingGenieRestore.idKey === idKey)
            return false;
        if (_isPending(root._pendingMinimizeUntil, idKey))
            return false;
        if (_isPending(root._unstashingUntil, idKey) || _isPending(root._pendingRestoreUntil, idKey))
            return false;
        // Ignore Niri's automatic focus fallback onto another stashed window while an unstash is in flight
        if (Date.now() < root._unstashBatchUntil)
            return false;

        const win = _findWindowById(winId);
        const inStashMap = idKey in root.minimizedWindows;
        const onStashWs = Boolean(win && _isStashWorkspaceId(win.workspace_id));
        if (!inStashMap && !onStashWs)
            return false;
        if (!win && !inStashMap)
            return false;

        stashActivateTimer.stop();
        root._pendingStashActivateWsId = -1;
        _markPending("_unstashingUntil", idKey, root._transitionGraceMs);
        root._unstashBatchUntil = Date.now() + 900;
        return restoreWindow(Number(winId));
    }

    function _handleStashActivateTimer() {
        const wsId = root._pendingStashActivateWsId;
        root._pendingStashActivateWsId = -1;
        if (wsId < 0)
            return;
        const stashWs = root.workspaces[String(wsId)];
        if (!stashWs || !_isStashName(stashWs.name))
            return;
        const candidate = _findStashCandidateWindow(stashWs);
        if (candidate) {
            _checkAutoUnstash(candidate.id);
            return;
        }
        _maybeUnsetEmptyStash();
        const skipTarget = _resolveSkipStashTarget(stashWs);
        if (skipTarget && skipTarget.ref && !_isInterceptDebounced("ws:" + wsId)) {
            _markIntercept("ws:" + wsId);
            enqueueAction(["focus-workspace", skipTarget.ref]);
        }
    }

    function restoreWindow(windowId, forceImmediate) {
        if (windowId === undefined || windowId === null)
            return false;
        const idKey = String(windowId);
        const entry = root.minimizedWindows[idKey];
        const win = _findWindowById(windowId);
        const onStash = Boolean(win && _isStashWorkspaceId(win.workspace_id));
        if (!entry && !onStash)
            return false;

        const target = _resolveRestoreTarget(entry);
        return _executeRestore(windowId, entry, target, win, Boolean(forceImmediate));
    }

    function restoreAll() {
        _flushPendingGenieRestore();
        _clearAllVeils(false);
        const list = root.minimizedList.slice().reverse();
        let count = 0;
        for (let i = 0; i < list.length; i++) {
            if (restoreWindow(list[i].id, true))
                count++;
        }
        return count;
    }

    function restoreLast() {
        if (root.minimizedList.length === 0)
            return false;
        return restoreWindow(root.minimizedList[0].id);
    }

    function _reconcileStashWindows() {
        if (!root._initialSnapshotReceived || !root._workspacesReceived)
            return;

        const updated = Object.assign({}, root.minimizedWindows);
        let changed = false;
        const fallbackTarget = _resolveCurrentWorkspaceRef(null);

        // 1. Prune entries whose window closed or moved outside any stash workspace
        const keys = Object.keys(updated);
        for (let i = 0; i < keys.length; i++) {
            const idKey = keys[i];
            const win = _findWindowById(idKey);
            if (!win) {
                delete updated[idKey];
                changed = true;
                continue;
            }
            if (!_isStashWorkspaceId(win.workspace_id) && !_isPending(root._pendingMinimizeUntil, idKey)) {
                delete updated[idKey];
                changed = true;
                continue;
            }
            // Refresh display metadata only — never overwrite saved origin fields
            const nextTitle = win.title || win.app_id || updated[idKey].title;
            const nextAppId = win.app_id || updated[idKey].appId;
            if (updated[idKey].title !== nextTitle || updated[idKey].appId !== nextAppId) {
                updated[idKey] = Object.assign({}, updated[idKey], {
                    title: nextTitle,
                    appId: nextAppId
                });
                changed = true;
            }
        }

        // 2. Adopt any orphaned windows sitting on scratchpad:dms-minimized or legacy dms-minimized
        for (let i = 0; i < root.windows.length; i++) {
            const win = root.windows[i];
            if (!_isStashWorkspaceId(win.workspace_id))
                continue;
            const idKey = String(win.id);
            if (idKey in updated)
                continue;
            if (_isPending(root._pendingRestoreUntil, idKey))
                continue;
            const stashWs = root.workspaces[String(win.workspace_id)];
            updated[idKey] = {
                id: win.id,
                appId: win.app_id || "",
                title: win.title || win.app_id || ("Window " + win.id),
                origWsId: fallbackTarget ? Number(fallbackTarget.wsId) : -1,
                origWsIdx: fallbackTarget ? Number(fallbackTarget.idx) : 1,
                origWsName: "",
                origOutput: stashWs && stashWs.output ? String(stashWs.output) : "",
                wasFloating: Boolean(win.is_floating),
                geom: _captureOriginGeom(win),
                timestamp: Date.now()
            };
            changed = true;
        }

        if (changed) {
            root.minimizedWindows = updated;
            _rebuildMinimizedList();
            persistMinimized();
        }
        _maybeUnsetEmptyStash();
    }

    // Window actions (live for hotkeys, target/settled for bar buttons)
    // True floating maximize keeps the window in the floating layer above all other floating windows.
    // In Scroll mode (or on non-floating windows), delegates to Niri's native maximize-window-to-edges.
    function maximizeWindow(windowId) {
        const id = windowId !== undefined && windowId !== null
            ? windowId
            : (root.activeWindow ? root.activeWindow.id : null);
        if (id === null || id === undefined)
            return false;
        const idKey = String(id);
        const win = _findWindowById(id);

        if (win && getWorkspaceMode(win.workspace_id) === "float" && win.is_floating === true) {
            if (idKey in root._maximizedFloatGeometry) {
                // Restore saved floating size & position
                const saved = root._maximizedFloatGeometry[idKey];
                const nextMax = Object.assign({}, root._maximizedFloatGeometry);
                delete nextMax[idKey];
                root._maximizedFloatGeometry = nextMax;
                _clearPending("_maxFloatTransitionUntil", idKey);
                // Clear any lingering manual-resize debounce so unmaximize syncs corners immediately
                if (root.isInteractiveResizing || root._deferredStyleSync) {
                    activeResizeSettleTimer.stop();
                    root.isInteractiveResizing = false;
                    root.activeResizeWindowId = -1;
                    root._activeResizeUntil = 0;
                    root._deferredStyleSync = false;
                    _publish("isInteractiveResizing", false);
                }

                const restoreX = Math.max(0, Math.round(Number(saved.workX) || 0));
                const rawRestoreY = Math.max(0, Math.round(Number(saved.workY) || 0));
                const restoreY = root.preventPanelCollision
                    ? Math.max(Math.round(_getMinWorkY()), rawRestoreY)
                    : rawRestoreY;
                const restoreW = Math.max(200, Math.round(Number(saved.width) || 800));
                const restoreH = Math.max(150, Math.round(Number(saved.height) || 600));

                enqueueAction(["set-window-width", "--id", idKey, String(restoreW)]);
                enqueueAction(["set-window-height", "--id", idKey, String(restoreH)]);
                enqueueAction(_formatMoveFloatingArgs(idKey, restoreX, restoreY));
                enqueueAction(["focus-window", "--id", idKey]);
                _syncFloatStyleFile();
                _refreshActiveWindow();
                return true;
            }

            // Maximize in-place within the floating layer (100% fills exact working area on Niri 26.04)
            const sa = _getWorkspaceSafeArea(win.workspace_id);
            const pos = (win.layout && Array.isArray(win.layout.tile_pos_in_workspace_view))
                ? win.layout.tile_pos_in_workspace_view
                : [sa.insetLeft, sa.insetTop];
            const size = (win.layout && Array.isArray(win.layout.tile_size))
                ? win.layout.tile_size
                : ((win.layout && Array.isArray(win.layout.window_size))
                    ? win.layout.window_size
                    : [Math.round(sa.workW * root.defaultFloatWidth / 100), Math.round(sa.workH * root.defaultFloatHeight / 100)]);

            const nextMax = Object.assign({}, root._maximizedFloatGeometry);
            nextMax[idKey] = {
                workX: Math.max(0, Math.round((Number(pos[0]) || 0) - sa.insetLeft)),
                workY: Math.max(0, Math.round((Number(pos[1]) || 0) - sa.insetTop)),
                width: Math.max(200, Math.round(Number(size[0]) || 800)),
                height: Math.max(150, Math.round(Number(size[1]) || 600))
            };
            root._maximizedFloatGeometry = nextMax;
            _markPending("_maxFloatTransitionUntil", idKey, 650);
            // Clear any lingering manual-resize debounce so programmatic maximize applies square corners immediately
            if (root.isInteractiveResizing || root._deferredStyleSync) {
                activeResizeSettleTimer.stop();
                root.isInteractiveResizing = false;
                root.activeResizeWindowId = -1;
                root._activeResizeUntil = 0;
                root._deferredStyleSync = false;
                _publish("isInteractiveResizing", false);
            }
            if (idKey in root._snappedFloatState) {
                const nextSnapClear = Object.assign({}, root._snappedFloatState);
                delete nextSnapClear[idKey];
                root._snappedFloatState = nextSnapClear;
                _clearPending("_snapTransitionUntil", idKey);
            }

            enqueueAction(["set-window-width", "--id", idKey, "100%"]);
            enqueueAction(["set-window-height", "--id", idKey, "100%"]);
            enqueueAction(_formatMoveFloatingArgs(idKey, 0, 0));
            enqueueAction(["focus-window", "--id", idKey]);
            _syncFloatStyleFile();
            _refreshActiveWindow();
            return true;
        }

        enqueueAction(["maximize-window-to-edges", "--id", idKey]);
        return true;
    }

    function maximizeFocused() {
        return maximizeWindow(null);
    }

    function maximizeTargetWindow() {
        const win = _getTargetWindowObj();
        return win ? maximizeWindow(win.id) : false;
    }

    // Clean Left / Right 50% snap, center, and restore (border-aware center gap)

    function _publishSnapZoneRects() {
        const wsId = root.activeWorkspaceId;
        const ws = root.workspaces[String(wsId)];
        const sa = _getWorkspaceSafeArea(wsId);
        const outName = ws && ws.output ? String(ws.output) : "";
        const dummyWin = root.activeWindow || { workspace_id: wsId };
        const rad = Math.max(0, Math.round(Number(root.detectedCornerRadius) || 0));
        const toOut = g => ({
            x: Math.round(g.x + sa.insetLeft),
            y: Math.round(g.y + sa.insetTop),
            width: Math.round(g.width),
            height: Math.round(g.height),
            radius: rad
        });
        const rects = {
            left: toOut(_getTargetSnapGeometry(dummyWin, "left", null)),
            center: toOut(_getTargetSnapGeometry(dummyWin, "center", null)),
            right: toOut(_getTargetSnapGeometry(dummyWin, "right", null)),
            output: outName,
            outputWidth: sa.outW,
            outputHeight: sa.outH
        };
        root.snapZoneRects = rects;
        _publish("snapZoneRects", rects);
    }

    function _getTargetSnapGeometry(win, zone, saved) {
        const wsId = win ? win.workspace_id : root.activeWorkspaceId;
        const sa = _getWorkspaceSafeArea(wsId);
        const workW = Math.max(320, Math.round(sa.workW));
        const workH = Math.max(200, Math.round(sa.workH));
        const topY = root.preventPanelCollision ? Math.round(_getMinWorkY()) : 0;
        const gap = Math.max(6, Math.round(root.detectedBorderWidth) * 2);
        const outer = Math.floor(gap / 2);
        const innerW = Math.max(300, workW - outer * 2);
        const innerH = Math.max(150, workH - topY - outer);
        const halfW = Math.floor((innerW - gap) / 2);
        const rightHalfW = innerW - gap - halfW;

        if (zone === "left") {
            return { x: outer, y: 0, width: halfW, height: workH };
        }
        if (zone === "right") {
            return { x: outer + halfW + gap, y: 0, width: rightHalfW, height: workH };
        }
        if (zone === "center") {
            const baseW = Math.round(workW * root.defaultFloatWidth / 100);
            const baseH = Math.round(workH * root.defaultFloatHeight / 100);
            const w = Math.max(200, Math.min(innerW, baseW));
            const h = Math.max(150, Math.min(innerH, baseH));
            return {
                x: Math.max(0, Math.round((workW - w) / 2)),
                y: Math.max(topY, Math.round(topY + (innerH - h) / 2)),
                width: w,
                height: h
            };
        }

        const rW = Math.max(200, Math.min(workW, Math.round(Number(saved && saved.width) || (workW * root.defaultFloatWidth / 100))));
        const rH = Math.max(150, Math.min(workH, Math.round(Number(saved && saved.height) || (workH * root.defaultFloatHeight / 100))));
        const rX = Math.max(0, Math.min(Math.max(0, workW - rW), Math.round(Number(saved && saved.workX) || 0)));
        const rawRY = Math.max(0, Math.round(Number(saved && saved.workY) || topY));
        const rY = root.preventPanelCollision
            ? Math.max(topY, Math.min(Math.max(topY, workH - rH), rawRY))
            : Math.min(Math.max(0, workH - rH), rawRY);
        return { x: rX, y: rY, width: rW, height: rH };
    }

    function snapWindow(windowId, zone) {
        const win = (windowId !== undefined && windowId !== null)
            ? _findWindowById(windowId)
            : root.activeWindow;
        if (!win || win.id === undefined || win.id === null)
            return false;
        if (_isStashWorkspaceId(win.workspace_id))
            return false;
        const wsId = Number(win.workspace_id);
        if (getWorkspaceMode(wsId) !== "float")
            return false;

        const idKey = String(win.id);

        if (zone === "restore") {
            const savedRestore = root._snappedFloatState[idKey];
            if (!savedRestore)
                return false;
            const nextSnapDel = Object.assign({}, root._snappedFloatState);
            delete nextSnapDel[idKey];
            root._snappedFloatState = nextSnapDel;
            _clearPending("_snapTransitionUntil", idKey);

            const geomR = _getTargetSnapGeometry(win, "restore", savedRestore);
            if (win.is_floating !== true)
                enqueueAction(["move-window-to-floating", "--id", idKey]);
            enqueueAction(["set-window-width", "--id", idKey, String(geomR.width)]);
            enqueueAction(["set-window-height", "--id", idKey, String(geomR.height)]);
            enqueueAction(_formatMoveFloatingArgs(idKey, geomR.x, geomR.y));
            enqueueAction(["focus-window", "--id", idKey]);
            _refreshActiveWindow();
            return true;
        }

        if (zone !== "left" && zone !== "right" && zone !== "center")
            return false;

        // If currently floating-maximized, exit maximize first so rounded corners restore cleanly
        let maxBase = null;
        if (idKey in root._maximizedFloatGeometry) {
            maxBase = root._maximizedFloatGeometry[idKey];
            const nextMax = Object.assign({}, root._maximizedFloatGeometry);
            delete nextMax[idKey];
            root._maximizedFloatGeometry = nextMax;
            _clearPending("_maxFloatTransitionUntil", idKey);
            _syncFloatStyleFile();
        }

        const existingSnap = root._snappedFloatState[idKey];
        let baseGeom;
        if (existingSnap) {
            baseGeom = existingSnap;
        } else if (maxBase) {
            baseGeom = maxBase;
        } else {
            const sa = _getWorkspaceSafeArea(wsId);
            const pos = (win.layout && Array.isArray(win.layout.tile_pos_in_workspace_view))
                ? win.layout.tile_pos_in_workspace_view
                : [sa.insetLeft, sa.insetTop + _getMinWorkY()];
            const sz = (win.layout && Array.isArray(win.layout.tile_size))
                ? win.layout.tile_size
                : ((win.layout && Array.isArray(win.layout.window_size))
                    ? win.layout.window_size
                    : [Math.round(sa.workW * root.defaultFloatWidth / 100), Math.round(sa.workH * root.defaultFloatHeight / 100)]);
            baseGeom = {
                workX: Math.max(0, Math.round((Number(pos[0]) || 0) - sa.insetLeft)),
                workY: Math.max(0, Math.round((Number(pos[1]) || 0) - sa.insetTop)),
                width: Math.max(200, Math.round(Number(sz[0]) || 800)),
                height: Math.max(150, Math.round(Number(sz[1]) || 600))
            };
        }

        const nextSnap = Object.assign({}, root._snappedFloatState);
        nextSnap[idKey] = {
            zone: zone,
            workX: baseGeom.workX,
            workY: baseGeom.workY,
            width: baseGeom.width,
            height: baseGeom.height
        };
        root._snappedFloatState = nextSnap;
        _markPending("_snapTransitionUntil", idKey, 350);

        const geom = _getTargetSnapGeometry(win, zone, nextSnap[idKey]);
        if (win.is_floating !== true)
            enqueueAction(["move-window-to-floating", "--id", idKey]);
        enqueueAction(["set-window-width", "--id", idKey, String(geom.width)]);
        enqueueAction(["set-window-height", "--id", idKey, String(geom.height)]);
        enqueueAction(_formatMoveFloatingArgs(idKey, geom.x, geom.y));
        enqueueAction(["focus-window", "--id", idKey]);
        _refreshActiveWindow();
        return true;
    }

    function cascadeAll() {
        const targetWsId = _resolveTargetWorkspaceId(root.activeWorkspaceId);
        if (targetWsId < 0 || getWorkspaceMode(targetWsId) !== "float")
            return 0;

        const targets = [];
        let focusedWinId = -1;
        for (let i = 0; i < root.windows.length; i++) {
            const w = root.windows[i];
            if (Number(w.workspace_id) !== targetWsId)
                continue;
            const idKey = String(w.id);
            if (_isStashWorkspaceId(w.workspace_id) || (idKey in root.minimizedWindows))
                continue;
            if (w.is_floating !== true || isExcluded(w) || _isFullscreenWindow(w))
                continue;
            if (Number(w.id) === root.focusedWindowId)
                focusedWinId = Number(w.id);
            else
                targets.push(w);
        }
        if (focusedWinId >= 0) {
            const focusedObj = _findWindowById(focusedWinId);
            if (focusedObj)
                targets.push(focusedObj);
        }
        if (targets.length === 0)
            return 0;

        // Clear maximized & snapped state on cascaded windows so corners and bounce checks stay consistent
        const nextMax = Object.assign({}, root._maximizedFloatGeometry);
        const nextSnap = Object.assign({}, root._snappedFloatState);
        let clearedMax = false;
        let clearedSnap = false;
        for (let i = 0; i < targets.length; i++) {
            const k = String(targets[i].id);
            if (k in nextMax) {
                delete nextMax[k];
                _clearPending("_maxFloatTransitionUntil", k);
                clearedMax = true;
            }
            if (k in nextSnap) {
                delete nextSnap[k];
                _clearPending("_snapTransitionUntil", k);
                clearedSnap = true;
            }
            const pos = _computeCascadePosition(targetWsId, i);
            enqueueAction(["set-window-width", "--id", k, root.defaultFloatWidth + "%"]);
            enqueueAction(["set-window-height", "--id", k, root.defaultFloatHeight + "%"]);
            enqueueAction(_formatMoveFloatingArgs(k, pos.x, pos.y));
        }
        if (clearedMax) {
            root._maximizedFloatGeometry = nextMax;
            _syncFloatStyleFile();
        }
        if (clearedSnap)
            root._snappedFloatState = nextSnap;

        const nextCascade = Object.assign({}, root._cascadeIndexByWorkspace);
        nextCascade[String(targetWsId)] = targets.length;
        root._cascadeIndexByWorkspace = nextCascade;

        if (focusedWinId >= 0)
            enqueueAction(["focus-window", "--id", String(focusedWinId)]);
        _refreshActiveWindow();
        return targets.length;
    }

    // Explicit floating/tiling action (never uses blind toggle-window-floating)
    function _captureFloatGeom(win) {
        const wsId = win ? win.workspace_id : root.activeWorkspaceId;
        const sa = _getWorkspaceSafeArea(wsId);
        const pos = (win && win.layout && Array.isArray(win.layout.tile_pos_in_workspace_view))
            ? win.layout.tile_pos_in_workspace_view
            : [sa.insetLeft, sa.insetTop + (root.preventPanelCollision ? _getMinWorkY() : 0)];
        const sz = (win && win.layout && Array.isArray(win.layout.tile_size))
            ? win.layout.tile_size
            : ((win && win.layout && Array.isArray(win.layout.window_size))
                ? win.layout.window_size
                : [Math.round(sa.workW * root.defaultFloatWidth / 100), Math.round(sa.workH * root.defaultFloatHeight / 100)]);
        return {
            workX: Math.max(0, Math.round((Number(pos[0]) || 0) - sa.insetLeft)),
            workY: Math.max(0, Math.round((Number(pos[1]) || 0) - sa.insetTop)),
            width: Math.max(200, Math.round(Number(sz[0]) || 800)),
            height: Math.max(150, Math.round(Number(sz[1]) || 600))
        };
    }

    // Verified Niri 26.04 signature for xdg_toplevel.set_maximized / maximize-window-to-edges on a floating window:
    // is_floating flips true -> false, pos_in_scrolling_layout != null, tile_pos_in_workspace_view == null,
    // and tile_size matches the exact working area (workW x workH, strictly smaller than fullscreen outH).
    function _isNativeMaximizedSignature(win) {
        if (!win || win.is_floating === true || !win.layout)
            return false;
        if (!win.layout.pos_in_scrolling_layout || win.layout.tile_pos_in_workspace_view !== null)
            return false;
        const sz = Array.isArray(win.layout.tile_size) ? win.layout.tile_size : win.layout.window_size;
        if (!Array.isArray(sz) || sz.length < 2)
            return false;
        const sa = _getWorkspaceSafeArea(win.workspace_id);
        if (sa.outW <= 0 || sa.outH <= 0)
            return false;
        const tileW = Number(sz[0]) || 0;
        const tileH = Number(sz[1]) || 0;
        return tileW >= sa.workW - 8 && tileH >= sa.workH - 8 && (tileH < sa.outH - 1 || tileW < sa.outW - 1);
    }

    function _tryInterceptNativeMaximize(win, prevWin) {
        if (!win || !prevWin || win.is_floating === true || prevWin.is_floating !== true)
            return false;
        const idKey = String(win.id);
        if (root._modeTransitionInFlight)
            return false;
        if (_isStashWorkspaceId(win.workspace_id) || (idKey in root.minimizedWindows) || isExcluded(win))
            return false;
        if (getWorkspaceMode(win.workspace_id) !== "float")
            return false;
        if (_isPending(root._maxFloatTransitionUntil, idKey)
            || _isPending(root._snapTransitionUntil, idKey)
            || _isPending(root._explicitTileUntil, idKey))
            return false;
        if (!_isNativeMaximizedSignature(win))
            return false;

        _markPending("_maxFloatTransitionUntil", idKey, 650);
        if (idKey in root._pendingUnfloatSnapshot) {
            const nextSnapBuf = Object.assign({}, root._pendingUnfloatSnapshot);
            delete nextSnapBuf[idKey];
            root._pendingUnfloatSnapshot = nextSnapBuf;
        }

        if (idKey in root._maximizedFloatGeometry) {
            // Double-clicked an already floating-maximized window -> Restore saved floating bounds
            const saved = root._maximizedFloatGeometry[idKey];
            const nextMaxDel = Object.assign({}, root._maximizedFloatGeometry);
            delete nextMaxDel[idKey];
            root._maximizedFloatGeometry = nextMaxDel;

            const restoreX = Math.max(0, Math.round(Number(saved.workX) || 0));
            const rawRestoreY = Math.max(0, Math.round(Number(saved.workY) || 0));
            const restoreY = root.preventPanelCollision
                ? Math.max(Math.round(_getMinWorkY()), rawRestoreY)
                : rawRestoreY;
            const restoreW = Math.max(200, Math.round(Number(saved.width) || 800));
            const restoreH = Math.max(150, Math.round(Number(saved.height) || 600));

            enqueueAction(["maximize-window-to-edges", "--id", idKey]);
            enqueueAction(["move-window-to-floating", "--id", idKey]);
            enqueueAction(["set-window-width", "--id", idKey, String(restoreW)]);
            enqueueAction(["set-window-height", "--id", idKey, String(restoreH)]);
            enqueueAction(_formatMoveFloatingArgs(idKey, restoreX, restoreY));
            enqueueAction(["focus-window", "--id", idKey]);
        } else {
            // Double-clicked an unmaximized floating window -> Convert native maximize to true floating maximize
            const nextMaxAdd = Object.assign({}, root._maximizedFloatGeometry);
            nextMaxAdd[idKey] = _captureFloatGeom(prevWin);
            root._maximizedFloatGeometry = nextMaxAdd;
            if (idKey in root._snappedFloatState) {
                const nextSnapClear = Object.assign({}, root._snappedFloatState);
                delete nextSnapClear[idKey];
                root._snappedFloatState = nextSnapClear;
                _clearPending("_snapTransitionUntil", idKey);
            }

            enqueueAction(["maximize-window-to-edges", "--id", idKey]);
            enqueueAction(["move-window-to-floating", "--id", idKey]);
            enqueueAction(["set-window-width", "--id", idKey, "100%"]);
            enqueueAction(["set-window-height", "--id", idKey, "100%"]);
            enqueueAction(_formatMoveFloatingArgs(idKey, 0, 0));
            enqueueAction(["focus-window", "--id", idKey]);
        }

        _syncFloatStyleFile();
        _refreshActiveWindow();
        return true;
    }

    function toggleTileWindow(windowId) {
        const win = (windowId !== undefined && windowId !== null)
            ? _findWindowById(windowId)
            : root.activeWindow;
        if (!win || win.id === undefined || win.id === null)
            return false;
        const idKey = String(win.id);
        _markPending("_explicitTileUntil", idKey, 900);
        if (idKey in root._pendingUnfloatSnapshot) {
            const nextBuf = Object.assign({}, root._pendingUnfloatSnapshot);
            delete nextBuf[idKey];
            root._pendingUnfloatSnapshot = nextBuf;
        }
        if (win.is_floating === true) {
            enqueueAction(["move-window-to-tiling", "--id", idKey]);
        } else {
            enqueueAction(["move-window-to-floating", "--id", idKey]);
        }
        return true;
    }

    function toggleTileFocused() {
        return toggleTileWindow(null);
    }

    function closeWindow(windowId) {
        const id = windowId !== undefined && windowId !== null
            ? windowId
            : (root.activeWindow ? root.activeWindow.id : null);
        if (id === null || id === undefined)
            return false;
        enqueueAction(["close-window", "--id", String(id)]);
        return true;
    }

    function closeFocused() {
        return closeWindow(null);
    }

    function closeTargetWindow() {
        const win = _getTargetWindowObj();
        return win ? closeWindow(win.id) : false;
    }

    // Ordered FIFO command queue (prevents race conditions between stash/float/resize/move/gsettings)
    function enqueueCommand(argv) {
        if (root._destroying || !Array.isArray(argv) || argv.length === 0)
            return;
        root._commandQueue.push(argv);
        _drainCommandQueue();
    }

    function _niriRefFromStr(ref) {
        const s = String(ref || "");
        if (/^\d+$/.test(s))
            return { Index: Number(s) };
        return { Name: s };
    }

    function _niriActionToRequest(args) {
        if (!Array.isArray(args) || args.length === 0)
            return null;
        const act = String(args[0]);
        const getFlag = flag => {
            for (let i = 1; i < args.length - 1; i++) {
                if (args[i] === flag)
                    return String(args[i + 1]);
            }
            return null;
        };
        if (act === "load-config-file")
            return { Action: { LoadConfigFile: {} } };
        if (act === "close-window") {
            const id = getFlag("--id");
            return id !== null ? { Action: { CloseWindow: { id: Number(id) } } } : null;
        }
        if (act === "focus-window") {
            const id = getFlag("--id");
            return id !== null ? { Action: { FocusWindow: { id: Number(id) } } } : null;
        }
        if (act === "maximize-window-to-edges") {
            const id = getFlag("--id");
            return id !== null ? { Action: { MaximizeWindowToEdges: { id: Number(id) } } } : null;
        }
        if (act === "move-window-to-floating") {
            const id = getFlag("--id");
            return id !== null ? { Action: { MoveWindowToFloating: { id: Number(id) } } } : null;
        }
        if (act === "move-window-to-tiling") {
            const id = getFlag("--id");
            return id !== null ? { Action: { MoveWindowToTiling: { id: Number(id) } } } : null;
        }
        if (act === "focus-workspace") {
            return { Action: { FocusWorkspace: { reference: _niriRefFromStr(args[1]) } } };
        }
        if (act === "move-window-to-workspace") {
            const wid = getFlag("--window-id");
            const ref = args[args.length - 1];
            const focusFlag = getFlag("--focus");
            return wid !== null ? {
                Action: {
                    MoveWindowToWorkspace: {
                        window_id: Number(wid),
                        reference: _niriRefFromStr(ref),
                        focus: focusFlag === "true"
                    }
                }
            } : null;
        }
        if (act === "move-floating-window") {
            const id = getFlag("--id");
            let xVal = null, yVal = null;
            for (let i = 1; i < args.length; i++) {
                const a = String(args[i]);
                if (a.startsWith("--x=")) xVal = Number(a.slice(4));
                else if (a.startsWith("--y=")) yVal = Number(a.slice(4));
            }
            if (id === null || xVal === null || yVal === null)
                return null;
            return { Action: { MoveFloatingWindow: { id: Number(id), x: { SetFixed: xVal }, y: { SetFixed: yVal } } } };
        }
        if (act === "set-window-width" || act === "set-window-height") {
            const id = getFlag("--id");
            const raw = String(args[args.length - 1]);
            const change = raw.endsWith("%")
                ? { SetProportion: parseFloat(raw) }
                : { SetFixed: parseInt(raw, 10) };
            const key = act === "set-window-width" ? "SetWindowWidth" : "SetWindowHeight";
            const obj = {};
            obj[key] = { id: id !== null ? Number(id) : null, change: change };
            return { Action: obj };
        }
        if (act === "set-workspace-name") {
            const wsIdx = getFlag("--workspace");
            const name = String(args[args.length - 1]);
            return wsIdx !== null ? { Action: { SetWorkspaceName: { name: name, workspace: { Index: Number(wsIdx) } } } } : null;
        }
        if (act === "unset-workspace-name") {
            return { Action: { UnsetWorkspaceName: { reference: { Name: String(args[1]) } } } };
        }
        return null;
    }

    function enqueueAction(args) {
        if (root._destroying || !Array.isArray(args) || args.length === 0)
            return;
        const req = _niriActionToRequest(args);
        if (req && typeof NiriService !== "undefined" && typeof NiriService.send === "function") {
            if (NiriService.send(req))
                return;
        }
        enqueueCommand(["niri", "msg", "action"].concat(args));
    }

    function _extractCommandWindowId(cmd) {
        if (!Array.isArray(cmd) || cmd.length < 6)
            return null;
        if (cmd[0] !== "niri" || cmd[1] !== "msg" || cmd[2] !== "action")
            return null;
        const action = cmd[3];
        if (action !== "focus-window" && action !== "move-floating-window" && action !== "set-window-width" && action !== "set-window-height")
            return null;
        for (let i = 4; i < cmd.length - 1; i++) {
            if (cmd[i] === "--id")
                return String(cmd[i + 1]);
        }
        return null;
    }

    function _shouldSkipQueuedWindowAction(cmd) {
        if (root.activeWorkspaceId < 0 || root._modeTransitionInFlight)
            return false;
        const idKey = _extractCommandWindowId(cmd);
        if (!idKey)
            return false;
        if (_isPending(root._pendingRestoreUntil, idKey) || _isPending(root._pendingMinimizeUntil, idKey) || _isPending(root._pendingParkMoveUntil, idKey))
            return false;
        const win = _findWindowById(idKey);
        if (!win)
            return true;
        return Number(win.workspace_id) !== root.activeWorkspaceId;
    }

    function _purgeStaleWorkspaceFocusCommands(newWsId) {
        if (newWsId < 0 || root._commandQueue.length === 0)
            return;
        const kept = [];
        for (let i = 0; i < root._commandQueue.length; i++) {
            const cmd = root._commandQueue[i];
            const idKey = _extractCommandWindowId(cmd);
            if (idKey && !_isPending(root._pendingRestoreUntil, idKey) && !_isPending(root._pendingMinimizeUntil, idKey) && !_isPending(root._pendingParkMoveUntil, idKey)) {
                const action = cmd[3];
                const win = _findWindowById(idKey);
                const wrongWs = !win || Number(win.workspace_id) !== Number(newWsId);
                if (wrongWs && (action === "focus-window" || !root._modeTransitionInFlight))
                    continue;
            }
            kept.push(cmd);
        }
        root._commandQueue = kept;
    }

    function _drainCommandQueue() {
        while (!root._commandBusy && root._commandQueue.length > 0 && !root._destroying) {
            const nextCmd = root._commandQueue.shift();
            if (_shouldSkipQueuedWindowAction(nextCmd))
                continue;
            root._commandBusy = true;
            actionProcess.command = nextCmd;
            actionProcess.running = true;
            return;
        }
    }

    // Niri event handling
    function _setActiveWorkspace(wsId) {
        if (wsId === null || wsId === undefined || wsId < 0)
            return;
        if (_isStashWorkspaceId(wsId))
            return;

        const ws = root.workspaces[String(wsId)];
        const liveIdx = ws && ws.idx !== undefined ? Number(ws.idx) : -1;
        const liveName = ws && ws.name ? String(ws.name) : "";
        root._lastNonStashWsId = wsId;
        root._lastNonStashWsIdx = liveIdx;
        root._lastNonStashWsName = liveName;

        if (root.activeWorkspaceId !== wsId) {
            if (root.activeWorkspaceId >= 0 && !_isStashWorkspaceId(root.activeWorkspaceId)) {
                const prevWs = root.workspaces[String(root.activeWorkspaceId)];
                if (prevWs) {
                    root.lastActiveWorkspaceId = root.activeWorkspaceId;
                    root.lastActiveWorkspaceIdx = prevWs.idx !== undefined ? Number(prevWs.idx) : -1;
                    _publish("lastActiveWorkspaceId", root.lastActiveWorkspaceId);
                    _publish("lastActiveWorkspaceIdx", root.lastActiveWorkspaceIdx);
                }
            } else if (root.lastActiveWorkspaceId < 0) {
                root.lastActiveWorkspaceId = wsId;
                root.lastActiveWorkspaceIdx = liveIdx;
                _publish("lastActiveWorkspaceId", root.lastActiveWorkspaceId);
                _publish("lastActiveWorkspaceIdx", root.lastActiveWorkspaceIdx);
            }
            root.activeWorkspaceId = wsId;
            root.activeWorkspaceIdx = liveIdx;
            _purgeStaleWorkspaceFocusCommands(wsId);
            _publish("activeWorkspaceId", root.activeWorkspaceId);
            _publish("activeWorkspaceIdx", root.activeWorkspaceIdx);
            _publish("currentMode", getWorkspaceMode(root.activeWorkspaceId));
            _syncCsdButtonLayout();
            _publishSnapZoneRects();
            const nextModeWs = getWorkspaceMode(root.activeWorkspaceId);
            if (nextModeWs !== root._lastSyncedSpawnMode) {
                _syncFloatStyleFile();
            }
        } else {
            if (liveIdx > 0 && root.activeWorkspaceIdx !== liveIdx) {
                root.activeWorkspaceIdx = liveIdx;
                _publish("activeWorkspaceIdx", root.activeWorkspaceIdx);
            }
            if (root.lastActiveWorkspaceId < 0) {
                root.lastActiveWorkspaceId = wsId;
                root.lastActiveWorkspaceIdx = liveIdx;
                _publish("lastActiveWorkspaceId", root.lastActiveWorkspaceId);
                _publish("lastActiveWorkspaceIdx", root.lastActiveWorkspaceIdx);
            }
        }
    }

    function _computeIsMaximized(win) {
        if (!win)
            return false;
        const idKey = String(win.id);
        if (idKey in root._snappedFloatState)
            return false;
        if (idKey in root._maximizedFloatGeometry)
            return true;
        if (root.isInteractiveResizing && Number(win.id) === root.activeResizeWindowId)
            return false;
        if (!win.layout || !Array.isArray(win.layout.window_size))
            return false;
        const logical = _getOutputGeometry(win.workspace_id);
        const outW = Number(logical.width) || 0;
        const outH = Number(logical.height) || 0;
        const winW = Number(win.layout.window_size[0]) || 0;
        const winH = Number(win.layout.window_size[1]) || 0;
        if (outW <= 0 || outH <= 0)
            return false;
        return winW >= outW - 4 && winH >= outH - 96;
    }

    function _isFullscreenWindow(win) {
        if (!win || !win.layout || !Array.isArray(win.layout.window_size))
            return false;
        const logical = _getOutputGeometry(win.workspace_id);
        const outW = Number(logical.width) || 0;
        const outH = Number(logical.height) || 0;
        const winW = Number(win.layout.window_size[0]) || 0;
        const winH = Number(win.layout.window_size[1]) || 0;
        return outW > 0 && outH > 0 && winW >= outW - 1 && winH >= outH - 1;
    }

    function _scheduleAutoFloatCheck(winId, wsId, delayMs, attempts, needsCascade) {
        const idKey = String(winId);
        const next = Object.assign({}, root._pendingAutoFloat);
        next[idKey] = {
            winId: Number(winId),
            wsId: Number(wsId),
            attempts: attempts,
            needsCascade: Boolean(needsCascade),
            nextCheckAt: Date.now() + delayMs
        };
        root._pendingAutoFloat = next;
        if (!autoFloatSettleTimer.running) {
            autoFloatSettleTimer.interval = Math.max(50, delayMs);
            autoFloatSettleTimer.start();
        }
    }

    function _processPendingAutoFloats() {
        if (root._destroying)
            return;
        const now = Date.now();
        const keys = Object.keys(root._pendingAutoFloat);
        if (keys.length === 0)
            return;

        const nextPending = {};
        let earliestWait = 0;

        for (let i = 0; i < keys.length; i++) {
            const idKey = keys[i];
            const item = root._pendingAutoFloat[idKey];
            if (!item)
                continue;
            const remaining = item.nextCheckAt - now;
            if (remaining > 10) {
                nextPending[idKey] = item;
                if (earliestWait === 0 || remaining < earliestWait)
                    earliestWait = remaining;
                continue;
            }

            const win = _findWindowById(item.winId);
            if (!win || _isStashWorkspaceId(win.workspace_id) || (idKey in root.minimizedWindows))
                continue;
            if (win.workspace_id === null || win.workspace_id === undefined) {
                if (item.attempts < 3) {
                    nextPending[idKey] = {
                        winId: item.winId,
                        wsId: item.wsId,
                        attempts: item.attempts + 1,
                        nextCheckAt: now + 150
                    };
                    earliestWait = earliestWait === 0 ? 150 : Math.min(earliestWait, 150);
                }
                continue;
            }

            const wsId = Number(win.workspace_id);
            if (root.activeWorkspaceId >= 0 && wsId !== root.activeWorkspaceId)
                continue;
            const scrollingTransition = root._modeTransitionInFlight && root._modeTransitionTarget === "scroll";
            if (scrollingTransition || getWorkspaceMode(wsId) !== "float" || isExcluded(win) || _isFullscreenWindow(win))
                continue;

            if (win.is_floating !== true) {
                applyFloatLayout(win, wsId, null);
                // One verification retry for Electron/XWayland apps (e.g. Obsidian, Brave/Chromium) that revert initial configure
                if (item.attempts < 1) {
                    nextPending[idKey] = {
                        winId: item.winId,
                        wsId: wsId,
                        attempts: item.attempts + 1,
                        needsCascade: false,
                        nextCheckAt: now + 150
                    };
                    earliestWait = earliestWait === 0 ? 150 : Math.min(earliestWait, 150);
                }
            } else {
                if (item.needsCascade) {
                    _maybeCascadeNewWindow(win, wsId);
                }
                if (_windowShouldTriggerBounce(win)) {
                    _scheduleBounceSweep(120);
                }
            }

            if (win.is_focused === true) {
                root.focusedWindowId = Number(win.id);
                root.windows = _applyFocusedIdToWindows(root.windows, win.id);
                _promoteSettledWindow(win.id);
                _refreshActiveWindow();
            } else if (Number(win.id) === root.focusedWindowId) {
                _publishFocusedGeometry();
            }
        }

        root._pendingAutoFloat = nextPending;
        if (earliestWait > 0) {
            autoFloatSettleTimer.interval = Math.max(50, earliestWait);
            autoFloatSettleTimer.start();
        }
    }

    function _applyFocusedIdToWindows(list, targetId) {
        const hasTarget = (targetId !== null && targetId !== undefined && Number(targetId) >= 0);
        const targetNum = hasTarget ? Number(targetId) : -1;
        const updated = new Array(list.length);
        for (let i = 0; i < list.length; i++) {
            const w = list[i];
            const shouldFocus = hasTarget && Number(w.id) === targetNum;
            updated[i] = (Boolean(w.is_focused) === shouldFocus)
                ? w
                : Object.assign({}, w, { is_focused: shouldFocus });
        }
        return updated;
    }

    function _refreshActiveWindow() {
        let focused = null;
        if (root.focusedWindowId >= 0) {
            const byId = _findWindowById(root.focusedWindowId);
            if (byId && !_isStashWorkspaceId(byId.workspace_id)) {
                focused = byId;
            }
        }
        if (!focused) {
            for (let i = 0; i < root.windows.length; i++) {
                const w = root.windows[i];
                if (w.is_focused && !_isStashWorkspaceId(w.workspace_id)) {
                    focused = w;
                    break;
                }
            }
        }
        root.focusedWindowId = focused ? Number(focused.id) : -1;
        root.activeWindow = focused;
        _publish("activeWindow", focused);

        const compact = _makeCompactWindow(focused);
        root.focusedWindow = compact;
        _publish("focusedWindow", compact);

        // Keep settledFocusedWindow fresh if it still exists; promote immediately if unset
        if (root.settledFocusedWindow && root.settledFocusedWindow.id !== undefined) {
            const liveSettled = _findWindowById(root.settledFocusedWindow.id);
            if (!liveSettled || _isStashWorkspaceId(liveSettled.workspace_id)) {
                root.settledFocusedWindow = compact;
                _publish("settledFocusedWindow", compact);
            } else {
                const updatedSettled = _makeCompactWindow(liveSettled);
                root.settledFocusedWindow = updatedSettled;
                _publish("settledFocusedWindow", updatedSettled);
            }
        } else if (compact) {
            root.settledFocusedWindow = compact;
            _publish("settledFocusedWindow", compact);
        }

        _publish("targetWindow", root.settledFocusedWindow ?? compact);
        _publishFocusedGeometry();
        _syncFloatStyleFile();
    }

    function _resolveBorderMetrics(win) {
        const offset = (win && win.layout && Array.isArray(win.layout.window_offset_in_tile))
            ? win.layout.window_offset_in_tile
            : null;
        if (offset && Number(offset[0]) > 0) {
            return {
                mode: "border",
                width: Math.max(1, Math.round(Number(offset[0]))),
                cornerRadius: Math.max(0, Math.round(root._kdlCornerRadius))
            };
        }
        if (root._kdlFocusRingEnabled && root._kdlFocusRingWidth > 0) {
            return {
                mode: "focus-ring",
                width: Math.round(root._kdlFocusRingWidth),
                cornerRadius: Math.max(0, Math.round(root._kdlCornerRadius))
            };
        }
        if (root._kdlBorderEnabled && root._kdlBorderWidth > 0) {
            return {
                mode: "border",
                width: Math.round(root._kdlBorderWidth),
                cornerRadius: Math.max(0, Math.round(root._kdlCornerRadius))
            };
        }
        return {
            mode: "none",
            width: 0,
            cornerRadius: Math.max(0, Math.round(root._kdlCornerRadius))
        };
    }

    function _hiddenGeometryPayload() {
        return {
            visible: false,
            workspaceTransitionSeq: root.workspaceTransitionSeq,
            workspaceTransitionDirection: root.workspaceTransitionDirection,
            workspaceTransitionDelta: root.workspaceTransitionDelta,
            workspaceTransitionScreenHeight: root.workspaceTransitionScreenHeight,
            workspaceTransitionTimestamp: root.workspaceTransitionTimestamp,
            animationsDisabled: root.animationsDisabled
        };
    }

    function _publishFocusedGeometry() {
        const win = root.activeWindow;
        if (!root.floatingPillEnabled || root.overviewOpen || !win || !win.layout) {
            const hidden = _hiddenGeometryPayload();
            root.focusedWindowGeometry = hidden;
            _publish("focusedWindowGeometry", hidden);
            return;
        }
        if (_isStashWorkspaceId(win.workspace_id) || (String(win.id) in root.minimizedWindows)) {
            const hiddenStash = _hiddenGeometryPayload();
            root.focusedWindowGeometry = hiddenStash;
            _publish("focusedWindowGeometry", hiddenStash);
            return;
        }
        if (getWorkspaceMode(win.workspace_id) !== "float" || win.is_floating !== true) {
            const hiddenMode = _hiddenGeometryPayload();
            root.focusedWindowGeometry = hiddenMode;
            _publish("focusedWindowGeometry", hiddenMode);
            return;
        }

        const pos = win.layout.tile_pos_in_workspace_view;
        const tileSz = win.layout.tile_size || win.layout.window_size;
        const winSz = win.layout.window_size || tileSz;
        if (!Array.isArray(pos) || pos.length < 2 || !Array.isArray(winSz) || winSz.length < 2) {
            const hiddenPos = _hiddenGeometryPayload();
            root.focusedWindowGeometry = hiddenPos;
            _publish("focusedWindowGeometry", hiddenPos);
            return;
        }

        const offset = Array.isArray(win.layout.window_offset_in_tile) ? win.layout.window_offset_in_tile : [0, 0];
        const ws = root.workspaces[String(win.workspace_id)];
        const outName = ws && ws.output ? String(ws.output) : "";
        const logical = _getOutputGeometry(win.workspace_id);
        const outW = Number(logical.width) || 1920;
        const outH = Number(logical.height) || 1080;
        const tileW = Array.isArray(tileSz) ? (Number(tileSz[0]) || 0) : 0;
        const tileH = Array.isArray(tileSz) ? (Number(tileSz[1]) || 0) : 0;
        const winW = Number(winSz[0]) || tileW;
        const winH = Number(winSz[1]) || tileH;
        const isFullscreen = _isFullscreenWindow(win);

        if (isFullscreen || winW <= 0 || winH <= 0) {
            const hiddenFs = _hiddenGeometryPayload();
            root.focusedWindowGeometry = hiddenFs;
            _publish("focusedWindowGeometry", hiddenFs);
            return;
        }

        const metrics = _resolveBorderMetrics(win);
        root.detectedBorderMode = metrics.mode;
        root.detectedBorderWidth = metrics.width;
        root.detectedCornerRadius = metrics.cornerRadius;

        const idKeyGeom = String(win.id);
        const isMaxGeom = _computeIsMaximized(win);
        const snapEntryGeom = root._snappedFloatState[idKeyGeom];
        const isHalfSnappedGeom = Boolean(snapEntryGeom && (snapEntryGeom.zone === "left" || snapEntryGeom.zone === "right"));
        const winTopOutY = (Number(pos[1]) || 0) + (Number(offset[1]) || 0);
        const isInvertedTabGeom = Boolean(isMaxGeom || isHalfSnappedGeom || winTopOutY <= (root.topBarClearance + 2));

        const geom = {
            visible: true,
            id: win.id,
            title: win.title || win.app_id || "Untitled",
            appId: win.app_id || "",
            output: outName,
            x: (Number(pos[0]) || 0) + (Number(offset[0]) || 0),
            y: winTopOutY,
            tileX: Number(pos[0]) || 0,
            tileY: Number(pos[1]) || 0,
            tileWidth: tileW,
            tileHeight: tileH,
            width: winW,
            height: winH,
            outputWidth: outW,
            outputHeight: outH,
            isFloating: Boolean(win.is_floating),
            isFullscreen: isFullscreen,
            isMaximized: isMaxGeom,
            isInvertedTab: isInvertedTabGeom,
            detectedBorderMode: metrics.mode,
            detectedBorderWidth: metrics.width,
            detectedCornerRadius: metrics.cornerRadius,
            workspaceTransitionSeq: root.workspaceTransitionSeq,
            workspaceTransitionDirection: root.workspaceTransitionDirection,
            workspaceTransitionDelta: root.workspaceTransitionDelta,
            workspaceTransitionScreenHeight: root.workspaceTransitionScreenHeight,
            workspaceTransitionTimestamp: root.workspaceTransitionTimestamp,
            animationsDisabled: root.animationsDisabled
        };
        root.focusedWindowGeometry = geom;
        _publish("focusedWindowGeometry", geom);
        _publish("detectedBorderMode", metrics.mode);
        _publish("detectedBorderWidth", metrics.width);
        _publish("detectedCornerRadius", metrics.cornerRadius);
    }

    function _scheduleSettledFocus(winId) {
        if (winId === null || winId === undefined)
            return;
        if (root.settledFocusedWindow && Number(root.settledFocusedWindow.id) === Number(winId)) {
            settledFocusTimer.stop();
            return;
        }
        root._pendingSettledWindowId = Number(winId);
        settledFocusTimer.restart();
    }

    function _handleWorkspacesChanged(data, skipSetActive) {
        if (!data || !Array.isArray(data.workspaces))
            return;
        const map = {};
        let focusedWsId = -1;
        let activeWsId = -1;
        for (let i = 0; i < data.workspaces.length; i++) {
            const ws = data.workspaces[i];
            map[String(ws.id)] = ws;
            if (_isStashName(ws.name))
                continue;
            if (ws.is_focused)
                focusedWsId = ws.id;
            else if (ws.is_active && activeWsId < 0)
                activeWsId = ws.id;
        }
        root.workspaces = map;
        root._workspacesReceived = true;

        // Reconcile lastActiveWorkspaceId/Idx when dynamic empty workspaces close or re-index
        if (root.lastActiveWorkspaceId >= 0) {
            const lastWs = map[String(root.lastActiveWorkspaceId)];
            if (!lastWs || _isStashName(lastWs.name)) {
                root.lastActiveWorkspaceId = -1;
                root.lastActiveWorkspaceIdx = -1;
            } else if (lastWs.idx !== undefined) {
                root.lastActiveWorkspaceIdx = Number(lastWs.idx);
                _publish("lastActiveWorkspaceIdx", root.lastActiveWorkspaceIdx);
            }
        }
        if (root.activeWorkspaceId >= 0) {
            const curWs = map[String(root.activeWorkspaceId)];
            if (!curWs || _isStashName(curWs.name)) {
                root.activeWorkspaceId = -1;
                root.activeWorkspaceIdx = -1;
            } else if (curWs.idx !== undefined) {
                root.activeWorkspaceIdx = Number(curWs.idx);
                _publish("activeWorkspaceIdx", root.activeWorkspaceIdx);
            }
        }

        const resolvedWsId = focusedWsId >= 0 ? focusedWsId : activeWsId;
        // Seed per-output real workspace tracking without triggering a transition
        const nextLast = Object.assign({}, root._lastRealWorkspaceByOutput);
        let seeded = false;
        for (let i = 0; i < data.workspaces.length; i++) {
            const w = data.workspaces[i];
            if (_isStashName(w.name) || (!w.is_active && !w.is_focused))
                continue;
            const outKey = w.output ? String(w.output) : "__default__";
            if (!(outKey in nextLast)) {
                nextLast[outKey] = { id: Number(w.id), idx: Number(w.idx), output: outKey };
                seeded = true;
            }
        }
        if (seeded)
            root._lastRealWorkspaceByOutput = nextLast;
        if (resolvedWsId >= 0 && !skipSetActive)
            _setActiveWorkspace(resolvedWsId);
        _reconcileStashWindows();
    }

    function _resolveSkipStashTarget(stashWs) {
        if (!stashWs)
            return _resolveCurrentWorkspaceRef(null);
        const output = stashWs.output || null;
        const candidates = [];
        const keys = Object.keys(root.workspaces);
        for (let i = 0; i < keys.length; i++) {
            const w = root.workspaces[keys[i]];
            if (!w || _isStashName(w.name))
                continue;
            if (output && w.output && w.output !== output)
                continue;
            candidates.push(w);
        }
        candidates.sort((a, b) => a.idx - b.idx);
        if (candidates.length === 0)
            return _resolveCurrentWorkspaceRef(output);

        const prevWs = (root.activeWorkspaceId >= 0 && !_isStashWorkspaceId(root.activeWorkspaceId))
            ? root.workspaces[String(root.activeWorkspaceId)]
            : ((root.lastActiveWorkspaceId >= 0 && !_isStashWorkspaceId(root.lastActiveWorkspaceId))
                ? root.workspaces[String(root.lastActiveWorkspaceId)]
                : null);

        if (prevWs && (!output || !prevWs.output || prevWs.output === output) && prevWs.idx !== undefined && stashWs.idx !== undefined) {
            const prevIdx = Number(prevWs.idx);
            const stashIdx = Number(stashWs.idx);
            if (stashIdx > prevIdx) {
                for (let i = 0; i < candidates.length; i++) {
                    if (Number(candidates[i].idx) > stashIdx) {
                        const refAfter = _workspaceRefFromObj(candidates[i]);
                        if (refAfter)
                            return { wsId: Number(candidates[i].id), idx: Number(candidates[i].idx), ref: refAfter };
                    }
                }
                const prevRefDown = _workspaceRefFromObj(prevWs);
                if (prevRefDown)
                    return { wsId: Number(prevWs.id), idx: prevIdx, ref: prevRefDown };
            } else if (stashIdx < prevIdx) {
                for (let i = candidates.length - 1; i >= 0; i--) {
                    if (Number(candidates[i].idx) < stashIdx) {
                        const refBefore = _workspaceRefFromObj(candidates[i]);
                        if (refBefore)
                            return { wsId: Number(candidates[i].id), idx: Number(candidates[i].idx), ref: refBefore };
                    }
                }
                const prevRefUp = _workspaceRefFromObj(prevWs);
                if (prevRefUp)
                    return { wsId: Number(prevWs.id), idx: prevIdx, ref: prevRefUp };
            }
        }

        return _resolveCurrentWorkspaceRef(output);
    }

    function _handleWorkspaceActivated(data) {
        if (!data || data.id === undefined || data.id === null)
            return;
        const wsId = Number(data.id);
        const ws = root.workspaces[String(wsId)];

        if (root._pendingGenieRestore) {
            const pg = root._pendingGenieRestore;
            const matchesDest = (pg.destWsId >= 0 && wsId === pg.destWsId)
                || (pg.destWsIdx > 0 && ws && Number(ws.idx) === pg.destWsIdx)
                || (pg.destWsName !== "" && ws && String(ws.name || "") === pg.destWsName);
            const matchesStash = (pg.stashWsId >= 0 && wsId === pg.stashWsId)
                || Boolean(ws && _isStashName(ws.name));
            const inSettleGrace = (Date.now() - Number(pg.startedAt || 0)) < 120;
            if (matchesStash)
                return;
            if (!matchesDest && !inSettleGrace)
                _flushPendingGenieRestore();
        }

        // Entering scratchpad:dms-minimized (via Alt+Tab, Overview, or keybind):
        // Auto-unstash its selected window instead of blindly bouncing away.
        // Only bounce away if the stash workspace is genuinely empty.
        if (ws && _isStashName(ws.name)) {
            const stashCount = _countWindowsOnWorkspace(wsId);
            if (stashCount > 1) {
                // Brief 45ms wait lets WindowFocusChanged pick the exact window when 2+ windows are stashed
                root._pendingStashActivateWsId = wsId;
                stashActivateTimer.restart();
                return;
            }
            const candidate = _findStashCandidateWindow(ws);
            if (candidate) {
                _checkAutoUnstash(candidate.id);
                return;
            }
            root._stashSkipUntil = Date.now() + 800;
            _maybeUnsetEmptyStash();
            const skipTarget = _resolveSkipStashTarget(ws);
            if (skipTarget && skipTarget.ref && !_isInterceptDebounced("ws:" + wsId)) {
                _markIntercept("ws:" + wsId);
                enqueueAction(["focus-workspace", skipTarget.ref]);
            }
            return;
        }

        if (ws && ws.output) {
            const updated = Object.assign({}, root.workspaces);
            const keys = Object.keys(updated);
            for (let i = 0; i < keys.length; i++) {
                const candidate = updated[keys[i]];
                if (candidate.output === ws.output) {
                    const isTarget = candidate.id === wsId;
                    updated[keys[i]] = Object.assign({}, candidate, {
                        is_active: isTarget,
                        is_focused: data.focused ? isTarget : (isTarget ? candidate.is_focused : false)
                    });
                }
            }
            root.workspaces = updated;
        }
        if (data.focused || root.activeWorkspaceId < 0) {
            // Compute exact signed workspace delta per output (ignoring stash workspaces)
            if (ws && !_isStashName(ws.name) && ws.idx !== undefined && ws.idx !== null) {
                const outKey = ws.output ? String(ws.output) : "__default__";
                const prev = root._lastRealWorkspaceByOutput[outKey];
                const nextIdx = Number(ws.idx);
                if (prev && Number(prev.id) !== wsId && prev.idx !== undefined) {
                    const prevIdx = Number(prev.idx);
                    const delta = Math.round(nextIdx - prevIdx);
                    if (delta !== 0) {
                        const logicalOut = (ws.output && root.outputs[ws.output] && root.outputs[ws.output].logical)
                            ? root.outputs[ws.output].logical
                            : _getOutputGeometry(wsId);
                        const outH = Math.max(240, Number(logicalOut.height) || 1080);
                        root.workspaceTransitionDelta = delta;
                        root.workspaceTransitionDirection = delta > 0 ? 1 : -1;
                        root.workspaceTransitionScreenHeight = outH;
                        root.workspaceTransitionTimestamp = Date.now();
                        root.workspaceTransitionSeq++;
                        _publish("workspaceTransition", {
                            seq: root.workspaceTransitionSeq,
                            direction: root.workspaceTransitionDirection,
                            delta: delta,
                            screenHeight: outH,
                            timestamp: root.workspaceTransitionTimestamp
                        });
                    }
                }
                const nextLastMap = Object.assign({}, root._lastRealWorkspaceByOutput);
                nextLastMap[outKey] = { id: wsId, idx: nextIdx, output: outKey };
                root._lastRealWorkspaceByOutput = nextLastMap;
            }

            // Immediately sync destination workspace's cached active_window_id in the SAME tick
            // so SuiteOverlay starts moving on frame 0 without waiting for WorkspaceActiveWindowChanged.
            const liveWs = root.workspaces[String(wsId)] || ws;
            if (liveWs && !_isStashName(liveWs.name)) {
                const destActiveWinId = liveWs.active_window_id;
                if (destActiveWinId !== null && destActiveWinId !== undefined) {
                    const destWin = _findWindowById(destActiveWinId);
                    if (destWin && !_isStashWorkspaceId(destWin.workspace_id)) {
                        root.focusedWindowId = Number(destActiveWinId);
                        root.windows = _applyFocusedIdToWindows(root.windows, destActiveWinId);
                    }
                } else {
                    root.focusedWindowId = -1;
                    root.windows = _applyFocusedIdToWindows(root.windows, -1);
                }
            }

            _setActiveWorkspace(wsId);
            _refreshActiveWindow();
            if (getWorkspaceMode(wsId) === "float") {
                _scheduleBounceSweep(180);
            }
        }
    }

    function _handleWindowsChanged(data) {
        if (!data || !Array.isArray(data.windows))
            return;
        root.windows = data.windows.slice();

        let nextFocusedId = -1;
        const seen = Object.assign({}, root._seenWindowIds);
        for (let i = 0; i < data.windows.length; i++) {
            const w = data.windows[i];
            seen[String(w.id)] = true;
            if (w.is_focused && !_isStashWorkspaceId(w.workspace_id))
                nextFocusedId = Number(w.id);
        }
        root.focusedWindowId = nextFocusedId;
        root._seenWindowIds = seen;
        root._initialSnapshotReceived = true;
        _reconcileStashWindows();
        _updateTopBarClearance();
        _refreshActiveWindow();
        _scheduleBounceSweep(140);
    }

    function _isWindowAlreadyAtDefaultFloat(win, wsId) {
        if (!win || win.is_floating !== true || !win.layout)
            return false;
        const sz = Array.isArray(win.layout.tile_size)
            ? win.layout.tile_size
            : (Array.isArray(win.layout.window_size) ? win.layout.window_size : null);
        if (!sz || sz.length < 2)
            return false;
        const logical = _getOutputGeometry(wsId);
        const outW = Math.max(320, Number(logical.width) || 1920);
        const outH = Math.max(240, Number(logical.height) || 1080);
        const workH = Math.max(200, outH - root.topBarClearance);
        const targetW = Math.round(outW * root.defaultFloatWidth / 100);
        const targetH = Math.round(workH * root.defaultFloatHeight / 100);
        return Math.abs(Number(sz[0]) - targetW) <= 16 && Math.abs(Number(sz[1]) - targetH) <= 16;
    }

    function _handleWindowOpenedOrChanged(data) {
        if (!data || !data.window)
            return;
        const win = data.window;
        const idKey = String(win.id);
        const hasWorkspace = win.workspace_id !== undefined && win.workspace_id !== null;
        const isNew = root._initialSnapshotReceived && !(idKey in root._seenWindowIds);

        // Wait until a window has a real workspace_id before marking it seen
        // (prevents Electron/Obsidian splash or initial unmapped events from skipping auto-float)
        if (hasWorkspace) {
            const nextSeen = Object.assign({}, root._seenWindowIds);
            nextSeen[idKey] = true;
            root._seenWindowIds = nextSeen;
        }

        const nextWindows = root.windows.slice();
        const existingIdx = nextWindows.findIndex(w => w.id === win.id);
        const prevWin = existingIdx >= 0 ? nextWindows[existingIdx] : null;
        if (existingIdx >= 0) {
            nextWindows[existingIdx] = win;
        } else {
            nextWindows.push(win);
        }

        const onStash = _isStashWorkspaceId(win.workspace_id);
        const becameFocusedOnNonStash = !onStash && win.is_focused === true;
        if (becameFocusedOnNonStash) {
            root.focusedWindowId = Number(win.id);
            root.windows = _applyFocusedIdToWindows(nextWindows, win.id);
        } else {
            if (!onStash && win.is_focused === false && Number(win.id) === root.focusedWindowId) {
                root.focusedWindowId = -1;
            }
            root.windows = nextWindows;
        }

        if (onStash) {
            const wasPendingMin = _isPending(root._pendingMinimizeUntil, idKey);
            _clearPending("_pendingMinimizeUntil", idKey);
            if (idKey in root.minimizedWindows) {
                // Only refresh display metadata — never overwrite saved origin fields
                const entry = root.minimizedWindows[idKey];
                const nextTitle = win.title || win.app_id || entry.title;
                const nextAppId = win.app_id || entry.appId;
                if (entry.title !== nextTitle || entry.appId !== nextAppId) {
                    const nextMin = Object.assign({}, root.minimizedWindows);
                    nextMin[idKey] = Object.assign({}, entry, {
                        title: nextTitle,
                        appId: nextAppId
                    });
                    root.minimizedWindows = nextMin;
                    _rebuildMinimizedList();
                    persistMinimized();
                }
            }
            if (idKey in root._veiledWindows) {
                const vApp = String(win.app_id || "");
                const vTitle = String(win.title || "");
                const vCur = root._veiledWindows[idKey];
                // App-id-only veils stay valid even when dynamic titles change while minimized
                if (vCur.appId !== vApp || (!vCur.matchByAppIdOnly && vCur.title !== vTitle)) {
                    const uniqueApp = vApp !== "" && !_hasOtherWithAppId(win.id, vApp);
                    if (!uniqueApp && (!vApp || !vTitle || _hasVisibleTwin(win.id, vApp, vTitle) || _hasVeiledCollision(win.id, vApp, vTitle))) {
                        _removeVeil(idKey);
                    } else {
                        const nextV = Object.assign({}, root._veiledWindows);
                        nextV[idKey] = { appId: vApp, title: vTitle, matchByAppIdOnly: uniqueApp, ts: Date.now() };
                        root._veiledWindows = nextV;
                        _syncFloatStyleFile();
                    }
                }
            }
            if (win.is_focused === true && !wasPendingMin) {
                _checkAutoUnstash(win.id);
            }
        } else {
            // Drop or narrow any veiled entry colliding with this visible window's app_id / title
            const visKeys = Object.keys(root._veiledWindows);
            if (visKeys.length > 0) {
                const wApp = String(win.app_id || "");
                const wTitle = String(win.title || "");
                let veilChanged = false;
                for (let vi = 0; vi < visKeys.length; vi++) {
                    const vk = visKeys[vi];
                    if (vk === idKey)
                        continue;
                    const ve = root._veiledWindows[vk];
                    if (!ve || ve.appId !== wApp)
                        continue;
                    if (ve.matchByAppIdOnly) {
                        if (ve.title && ve.title !== wTitle && !_hasVisibleTwin(Number(vk), ve.appId, ve.title) && !_hasVeiledCollision(Number(vk), ve.appId, ve.title)) {
                            const nextV = Object.assign({}, root._veiledWindows);
                            nextV[vk] = Object.assign({}, ve, { matchByAppIdOnly: false });
                            root._veiledWindows = nextV;
                            veilChanged = true;
                        } else {
                            _removeVeil(vk, true);
                            veilChanged = true;
                        }
                    } else if (ve.title === wTitle) {
                        _removeVeil(vk, true);
                        veilChanged = true;
                    }
                }
                if (veilChanged)
                    _syncFloatStyleFile();
            }
            // Arm hard 600ms watchdog if a veiled window leaves stash externally
            if ((idKey in root._veiledWindows) && !veilWatchdogTimer.running) {
                veilWatchdogTimer.restart();
            }
            // Keep _pendingRestoreUntil alive until the window lands focused on its target workspace
            // so _shouldSkipQueuedWindowAction never drops focus-window / float geometry commands.
            const restoreTargetWs = root._pendingRestoreTargetWs[idKey];
            if (_isPending(root._pendingRestoreUntil, idKey) && restoreTargetWs !== undefined && Number(win.workspace_id) === Number(restoreTargetWs) && win.is_focused === true) {
                _clearPending("_pendingRestoreUntil", idKey);
                _clearPending("_unstashingUntil", idKey);
                root._unstashBatchUntil = 0;
                const nextTargetsDone = Object.assign({}, root._pendingRestoreTargetWs);
                delete nextTargetsDone[idKey];
                root._pendingRestoreTargetWs = nextTargetsDone;
            }
            if ((idKey in root.minimizedWindows) && !_isPending(root._pendingMinimizeUntil, idKey) && !_isPending(root._pendingRestoreUntil, idKey)) {
                // Window left the stash externally (e.g., DMS Dock click via CompositorService._niriShowParked).
                // It is already visible on the workspace, so forceImmediate skips playing a delayed Genie over it.
                const extEntry = root.minimizedWindows[idKey];
                const extTarget = _resolveRestoreTarget(extEntry);
                _executeRestore(win.id, extEntry, extTarget, win, true);
            }
            if (win.is_focused && win.workspace_id !== undefined && win.workspace_id !== null && !_isPending(root._pendingRestoreUntil, idKey)) {
                _setActiveWorkspace(Number(win.workspace_id));
            }
        }

        let interceptedMax = false;
        if (!onStash && prevWin && prevWin.is_floating === true && win.is_floating !== true) {
            interceptedMax = _tryInterceptNativeMaximize(win, prevWin);
            if (!interceptedMax
                && getWorkspaceMode(win.workspace_id) === "float"
                && !root._modeTransitionInFlight
                && !_isPending(root._explicitTileUntil, idKey)
                && !_isPending(root._maxFloatTransitionUntil, idKey)
                && !_isPending(root._snapTransitionUntil, idKey)) {
                const nextBuf = Object.assign({}, root._pendingUnfloatSnapshot);
                nextBuf[idKey] = { prevWin: prevWin, expiresAt: Date.now() + 400 };
                root._pendingUnfloatSnapshot = nextBuf;
            }
        }

        if (!interceptedMax && !onStash && win.is_floating !== true && (idKey in root._maximizedFloatGeometry) && !_isPending(root._maxFloatTransitionUntil, idKey)) {
            const nextMax = Object.assign({}, root._maximizedFloatGeometry);
            delete nextMax[idKey];
            root._maximizedFloatGeometry = nextMax;
        }
        if (!interceptedMax && !onStash && win.is_floating !== true && (idKey in root._snappedFloatState) && !_isPending(root._snapTransitionUntil, idKey)) {
            const nextSnapTiled = Object.assign({}, root._snappedFloatState);
            delete nextSnapTiled[idKey];
            root._snappedFloatState = nextSnapTiled;
        }

        if (becameFocusedOnNonStash) {
            const compactFocused = _makeCompactWindow(win);
            root.settledFocusedWindow = compactFocused;
            _publish("settledFocusedWindow", compactFocused);
            _publish("targetWindow", compactFocused);
        }

        _refreshActiveWindow();

        if (isNew && hasWorkspace && !onStash) {
            const wsId = Number(win.workspace_id);
            const scrollingTransition = root._modeTransitionInFlight && root._modeTransitionTarget === "scroll";
            const onCurrentWs = root.activeWorkspaceId < 0 || wsId === root.activeWorkspaceId;
            const isRestoring = _isPending(root._pendingRestoreUntil, idKey) || _isPending(root._unstashingUntil, idKey) || (idKey in root.minimizedWindows);
            if (onCurrentWs && !scrollingTransition && !isRestoring && getWorkspaceMode(wsId) === "float" && !isExcluded(win) && !_isFullscreenWindow(win)) {
                if (_isWindowAlreadyAtDefaultFloat(win, wsId)) {
                    // Frame-zero open-floating rule handled size & mode; still cascade away from occupied slots
                    _maybeCascadeNewWindow(win, wsId);
                } else {
                    _scheduleAutoFloatCheck(win.id, wsId, 100, 0, true);
                }
            }
        }
        if (!onStash && _windowShouldTriggerBounce(win)) {
            _scheduleBounceSweep(140);
        }
    }

    function _handleWindowClosed(data) {
        if (!data || data.id === undefined || data.id === null)
            return;
        const closedId = data.id;
        const idKey = String(closedId);

        let closedWsId = -1;
        const remaining = [];
        for (let i = 0; i < root.windows.length; i++) {
            const w = root.windows[i];
            if (w.id === closedId) {
                if (w.workspace_id !== undefined && w.workspace_id !== null)
                    closedWsId = Number(w.workspace_id);
                continue;
            }
            remaining.push(w);
        }
        root.windows = remaining;

        const nextSeen = Object.assign({}, root._seenWindowIds);
        delete nextSeen[idKey];
        root._seenWindowIds = nextSeen;
        _clearPending("_pendingMinimizeUntil", idKey);
        _clearPending("_pendingParkMoveUntil", idKey);
        _removeVeil(idKey);
        _clearPending("_pendingRestoreUntil", idKey);
        _clearPending("_unstashingUntil", idKey);
        if (idKey in root._pendingRestoreTargetWs) {
            const nextTargetsClosed = Object.assign({}, root._pendingRestoreTargetWs);
            delete nextTargetsClosed[idKey];
            root._pendingRestoreTargetWs = nextTargetsClosed;
        }
        if (idKey in root._pendingAutoFloat) {
            const nextPending = Object.assign({}, root._pendingAutoFloat);
            delete nextPending[idKey];
            root._pendingAutoFloat = nextPending;
        }
        if (idKey in root._recentCascadeReservations) {
            const nextRes = Object.assign({}, root._recentCascadeReservations);
            delete nextRes[idKey];
            root._recentCascadeReservations = nextRes;
        }
        if (idKey in root._bounceCooldownUntil) {
            const nextCool = Object.assign({}, root._bounceCooldownUntil);
            delete nextCool[idKey];
            root._bounceCooldownUntil = nextCool;
        }
        _clearPending("_maxFloatTransitionUntil", idKey);
        if (idKey in root._maximizedFloatGeometry) {
            const nextMax = Object.assign({}, root._maximizedFloatGeometry);
            delete nextMax[idKey];
            root._maximizedFloatGeometry = nextMax;
        }
        _clearPending("_snapTransitionUntil", idKey);
        _clearPending("_explicitTileUntil", idKey);
        if (idKey in root._pendingUnfloatSnapshot) {
            const nextUnf = Object.assign({}, root._pendingUnfloatSnapshot);
            delete nextUnf[idKey];
            root._pendingUnfloatSnapshot = nextUnf;
        }
        if (idKey in root._snappedFloatState) {
            const nextSnapClosed = Object.assign({}, root._snappedFloatState);
            delete nextSnapClosed[idKey];
            root._snappedFloatState = nextSnapClosed;
        }

        if (idKey in root.minimizedWindows) {
            const nextMin = Object.assign({}, root.minimizedWindows);
            delete nextMin[idKey];
            root.minimizedWindows = nextMin;
            _rebuildMinimizedList();
            persistMinimized();
            _maybeUnsetEmptyStash();
        }

        if (Number(closedId) === root.focusedWindowId) {
            root.focusedWindowId = -1;
        }

        if (closedWsId >= 0 && !remaining.some(w => w.workspace_id === closedWsId)) {
            const nextCascade = Object.assign({}, root._cascadeIndexByWorkspace);
            nextCascade[String(closedWsId)] = 0;
            root._cascadeIndexByWorkspace = nextCascade;
        }

        _refreshActiveWindow();
    }

    function _handleWindowFocusChanged(data) {
        if (!data)
            return;
        const focusedId = data.id;

        // Selecting/focusing a stashed window (Alt+Tab, Overview, or external focus) auto-unstashes it
        // cleanly through _checkAutoUnstash instead of bouncing the user away.
        if (focusedId !== null && focusedId !== undefined) {
            const idKey = String(focusedId);
            if (root._pendingGenieRestore && root._pendingGenieRestore.idKey === idKey)
                return;
            const focusedWin = _findWindowById(focusedId);
            const inStashWs = Boolean(focusedWin && _isStashWorkspaceId(focusedWin.workspace_id));
            const isMinimized = (idKey in root.minimizedWindows) || inStashWs;
            if (isMinimized) {
                // Allow focus through once a restore is active and the window has already left stash
                if (_isPending(root._pendingRestoreUntil, idKey) && !inStashWs) {
                    // fall through to normal focus handling below
                } else {
                    if (!_isPending(root._pendingMinimizeUntil, idKey) && !_isPending(root._pendingRestoreUntil, idKey) && !_isPending(root._unstashingUntil, idKey)) {
                        _checkAutoUnstash(focusedId);
                    }
                    return;
                }
            }
        }

        let focusedWsId = -1;
        if (focusedId !== null && focusedId !== undefined) {
            root.focusedWindowId = Number(focusedId);
            const focusedWin = _findWindowById(focusedId);
            if (focusedWin && focusedWin.workspace_id !== undefined && focusedWin.workspace_id !== null && !_isStashWorkspaceId(focusedWin.workspace_id))
                focusedWsId = Number(focusedWin.workspace_id);
        } else {
            root.focusedWindowId = -1;
        }
        root.windows = _applyFocusedIdToWindows(root.windows, focusedId);

        if (focusedWsId >= 0)
            _setActiveWorkspace(focusedWsId);
        _refreshActiveWindow();

        if (focusedId !== null && focusedId !== undefined) {
            _scheduleSettledFocus(focusedId);
            const bounceWin = _findWindowById(focusedId);
            if (_windowShouldTriggerBounce(bounceWin)) {
                _scheduleBounceSweep(140);
            }
        }
    }

    function _handleWindowLayoutsChanged(data) {
        if (!data || !Array.isArray(data.changes))
            return;
        const updated = root.windows.slice();
        let changed = false;
        let focusedLayoutChanged = false;
        let needsBounceSweep = false;
        for (let i = 0; i < data.changes.length; i++) {
            const change = data.changes[i];
            if (!Array.isArray(change) || change.length < 2)
                continue;
            const winId = change[0];
            const layout = change[1];
            const idx = updated.findIndex(w => w.id === winId);
            if (idx < 0)
                continue;
            const prevWin = updated[idx];
            const prevPos = (prevWin && prevWin.layout && Array.isArray(prevWin.layout.tile_pos_in_workspace_view))
                ? prevWin.layout.tile_pos_in_workspace_view
                : null;
            const prevX = prevPos ? (Number(prevPos[0]) || 0) : null;
            const prevY = prevPos ? (Number(prevPos[1]) || 0) : null;
            const nextWin = Object.assign({}, prevWin, { layout: layout });
            updated[idx] = nextWin;
            changed = true;
            if (Number(winId) === root.focusedWindowId)
                focusedLayoutChanged = true;

            const winIdKey = String(winId);
            const prevSz = (prevWin && prevWin.layout && Array.isArray(prevWin.layout.tile_size))
                ? prevWin.layout.tile_size
                : ((prevWin && prevWin.layout && Array.isArray(prevWin.layout.window_size)) ? prevWin.layout.window_size : null);
            const nextSz = (layout && Array.isArray(layout.tile_size))
                ? layout.tile_size
                : ((layout && Array.isArray(layout.window_size)) ? layout.window_size : null);
            const isSizeChange = Boolean(
                prevSz && nextSz && prevSz.length >= 2 && nextSz.length >= 2
                && (Math.abs((Number(nextSz[0]) || 0) - (Number(prevSz[0]) || 0)) >= 1
                    || Math.abs((Number(nextSz[1]) || 0) - (Number(prevSz[1]) || 0)) >= 1)
            );
            const isProgrammatic = _isPending(root._snapTransitionUntil, winIdKey)
                || _isPending(root._maxFloatTransitionUntil, winIdKey)
                || _isPending(root._explicitTileUntil, winIdKey)
                || _isPending(root._pendingRestoreUntil, winIdKey)
                || _isPending(root._pendingMinimizeUntil, winIdKey);
            if (isSizeChange && !isProgrammatic && nextWin.is_floating === true
                && !_isStashWorkspaceId(nextWin.workspace_id)
                && getWorkspaceMode(nextWin.workspace_id) === "float"
                && (Number(winId) === root.focusedWindowId || Number(nextWin.workspace_id) === root.activeWorkspaceId)) {
                _markInteractiveResize(winId);
            }

            // Catch deferred native maximize when Niri emits is_floating: false before the [outW, workH] layout update
            if (winIdKey in root._pendingUnfloatSnapshot) {
                const buf = root._pendingUnfloatSnapshot[winIdKey];
                if (!buf || Date.now() > buf.expiresAt || nextWin.is_floating === true) {
                    const nextBufDrop = Object.assign({}, root._pendingUnfloatSnapshot);
                    delete nextBufDrop[winIdKey];
                    root._pendingUnfloatSnapshot = nextBufDrop;
                } else if (_tryInterceptNativeMaximize(nextWin, buf.prevWin)) {
                    continue;
                }
            }

            if ((winIdKey in root._maximizedFloatGeometry)
                && !_isPending(root._maxFloatTransitionUntil, winIdKey)
                && !_isPending(root._snapTransitionUntil, winIdKey)) {
                const saMax = _getWorkspaceSafeArea(nextWin.workspace_id);
                const pos = layout && Array.isArray(layout.tile_pos_in_workspace_view) ? layout.tile_pos_in_workspace_view : null;
                const sz = layout && Array.isArray(layout.tile_size) ? layout.tile_size : null;
                const movedAway = pos && (Math.abs((Number(pos[0]) - saMax.insetLeft)) > 4 || Math.abs((Number(pos[1]) - saMax.insetTop)) > 4);
                const shrunk = sz && (Number(sz[0]) < saMax.workW - 24 || Number(sz[1]) < saMax.workH - 24);
                if (movedAway || shrunk) {
                    const nextMax = Object.assign({}, root._maximizedFloatGeometry);
                    delete nextMax[winIdKey];
                    root._maximizedFloatGeometry = nextMax;
                    // Never call load-config-file mid-resize (cancels Niri's active pointer grab)
                    if (root.isInteractiveResizing || Date.now() < root._activeResizeUntil) {
                        root._deferredStyleSync = true;
                    } else {
                        _syncFloatStyleFile();
                    }
                }
            }

            if ((winIdKey in root._snappedFloatState) && !_isPending(root._snapTransitionUntil, winIdKey)) {
                const saSnap = _getWorkspaceSafeArea(nextWin.workspace_id);
                const snapEntry = root._snappedFloatState[winIdKey];
                const expected = _getTargetSnapGeometry(nextWin, snapEntry.zone, snapEntry);
                const tol = (snapEntry.zone === "left" || snapEntry.zone === "right") ? 12 : 24;
                const posS = layout && Array.isArray(layout.tile_pos_in_workspace_view) ? layout.tile_pos_in_workspace_view : null;
                const szS = layout && Array.isArray(layout.tile_size) ? layout.tile_size : null;
                const movedSnap = posS && (Math.abs((Number(posS[0]) - saSnap.insetLeft) - expected.x) > tol || Math.abs((Number(posS[1]) - saSnap.insetTop) - expected.y) > tol);
                const resizedSnap = szS && (Math.abs(Number(szS[0]) - expected.width) > tol || Math.abs(Number(szS[1]) - expected.height) > tol);
                if (movedSnap || resizedSnap) {
                    const nextSnapMove = Object.assign({}, root._snappedFloatState);
                    delete nextSnapMove[winIdKey];
                    root._snappedFloatState = nextSnapMove;
                }
            }

            if (!root.isInteractiveResizing && Date.now() >= root._activeResizeUntil && _windowShouldTriggerBounce(nextWin)) {
                needsBounceSweep = true;
            }
        }
        if (needsBounceSweep) {
            _scheduleBounceSweep(180);
        }
        if (changed) {
            root.windows = updated;
            _refreshActiveWindow();
        } else if (focusedLayoutChanged) {
            _publishFocusedGeometry();
        }
    }

    function _handleOutputsChanged(data) {
        if (!data || !data.outputs || typeof data.outputs !== "object")
            return;
        root.outputs = data.outputs;
        _refreshActiveWindow();
        _publishSnapZoneRects();
    }

    Loader {
        id: floatingOverlayLoader
        active: true
        readonly property string _cacheTag: String(Date.now())
        source: Qt.resolvedUrl("./SuiteOverlay.qml") + "?v=" + _cacheTag
        onLoaded: {
            if (item)
                item.daemon = root;
        }
    }

    Connections {
        target: Theme
        function onPrimaryChanged() {
            if (!root._destroying && (root.openShaderPreset !== "off" || root.closeShaderPreset !== "off" || root.resizeShaderPreset !== "off"))
                themeShaderSyncTimer.restart();
        }
    }

    Timer {
        id: themeShaderSyncTimer
        interval: 250
        repeat: false
        onTriggered: root._syncFloatStyleFile()
    }

    Timer {
        id: niriToastRestoreTimer
        interval: 900
        repeat: false
        running: false
        onTriggered: {
            if (root._suppressingNiriToast) {
                root._suppressingNiriToast = false;
                if (typeof NiriService !== "undefined" && NiriService.suppressConfigToast !== undefined)
                    NiriService.suppressConfigToast = false;
            }
        }
    }

    Timer {
        id: bounceGuardTimer
        interval: 180
        repeat: false
        running: false
        onTriggered: root._enforceBounceOnActiveWorkspace()
    }

    Timer {
        id: activeResizeSettleTimer
        interval: 260
        repeat: false
        running: false
        onTriggered: {
            if (root._destroying)
                return;
            root.isInteractiveResizing = false;
            root.activeResizeWindowId = -1;
            root._activeResizeUntil = 0;
            _publish("isInteractiveResizing", false);
            if (root._deferredStyleSync) {
                root._deferredStyleSync = false;
                _syncFloatStyleFile();
            }
            _refreshActiveWindow();
            _scheduleBounceSweep(60);
        }
    }

    Timer {
        id: stashActivateTimer
        interval: 45
        repeat: false
        running: false
        onTriggered: root._handleStashActivateTimer()
    }

    Timer {
        id: minimizeCaptureTimeoutTimer
        interval: 90
        repeat: false
        running: false
        onTriggered: root._flushPendingMinimizeStashes()
    }

    Timer {
        id: genieRestoreHandoffTimer
        interval: 310
        repeat: false
        running: false
        onTriggered: root._flushPendingGenieRestore()
    }

    Timer {
        id: veiledDockLiftTimer
        interval: 310
        repeat: false
        running: false
        onTriggered: root._liftPendingVeils()
    }

    Timer {
        id: veilWatchdogTimer
        interval: 600
        repeat: false
        running: false
        onTriggered: {
            // Hard failsafe: unveil any veiled window that is no longer sitting on the stash workspace
            const vKeys = Object.keys(root._veiledWindows);
            if (vKeys.length === 0)
                return;
            let changed = false;
            const next = Object.assign({}, root._veiledWindows);
            for (let i = 0; i < vKeys.length; i++) {
                const vk = vKeys[i];
                const vw = _findWindowById(vk);
                if (!vw || !_isStashWorkspaceId(vw.workspace_id)) {
                    delete next[vk];
                    changed = true;
                }
            }
            if (changed) {
                root._veiledWindows = next;
                root._pendingVeilLiftIds = ({});
                veiledDockLiftTimer.stop();
                _syncFloatStyleFile();
            }
        }
    }

    Timer {
        id: autoFloatSettleTimer
        interval: 100
        repeat: false
        running: false
        onTriggered: root._processPendingAutoFloats()
    }

    Timer {
        id: settledFocusTimer
        interval: root._settledFocusDelayMs
        repeat: false
        running: false
        onTriggered: {
            if (root._destroying || root._pendingSettledWindowId < 0)
                return;
            if (root.activeWindow && Number(root.activeWindow.id) === root._pendingSettledWindowId) {
                root._promoteSettledWindow(root._pendingSettledWindowId);
            }
        }
    }

    function _bootstrapFromNiriService() {
        if (typeof NiriService === "undefined")
            return;
        root.streamConnected = true;
        _publish("streamConnected", true);
        if (NiriService.outputs && typeof NiriService.outputs === "object") {
            _handleOutputsChanged({ outputs: NiriService.outputs });
        }
        _syncFromNiriWorkspaces();
        _syncFromNiriWindows();
    }

    function _syncFromNiriWorkspaces() {
        if (typeof NiriService === "undefined" || !Array.isArray(NiriService.allWorkspaces))
            return;
        if (!root.streamConnected) {
            root.streamConnected = true;
            _publish("streamConnected", true);
        }
        const list = NiriService.allWorkspaces;
        const prevActiveId = root.activeWorkspaceId;
        let nextFocusedId = -1;
        for (let i = 0; i < list.length; i++) {
            const ws = list[i];
            if (ws && ws.is_focused && !_isStashWorkspaceId(ws.id)) {
                nextFocusedId = Number(ws.id);
                break;
            }
        }
        // Keep previous activeWorkspaceId intact until _handleWorkspaceActivated fires so slide animation runs!
        const switched = prevActiveId >= 0 && nextFocusedId >= 0 && nextFocusedId !== prevActiveId;
        _handleWorkspacesChanged({ workspaces: list }, switched);
        if (switched) {
            _handleWorkspaceActivated({ id: nextFocusedId, focused: true });
        }
    }

    function _syncFromNiriWindows() {
        if (typeof NiriService === "undefined" || !Array.isArray(NiriService.windows))
            return;
        const list = NiriService.windows;
        if (!root._niriSyncedOnce) {
            root._niriSyncedOnce = true;
            const initMap = {};
            for (let i = 0; i < list.length; i++) {
                initMap[String(list[i].id)] = list[i];
            }
            root._prevNiriWindowsMap = initMap;
            _handleWindowsChanged({ windows: list });
            return;
        }

        const prevMap = root._prevNiriWindowsMap || ({});
        const nextMap = {};
        const layoutChanges = [];
        let focusedId = null;

        for (let i = 0; i < list.length; i++) {
            const w = list[i];
            const wk = String(w.id);
            nextMap[wk] = w;
            const prev = prevMap[wk];
            if (w.is_focused)
                focusedId = w.id;
            if (!prev) {
                _handleWindowOpenedOrChanged({ window: w });
            } else if (
                prev.workspace_id !== w.workspace_id ||
                prev.is_floating !== w.is_floating ||
                prev.is_focused !== w.is_focused ||
                prev.title !== w.title ||
                prev.app_id !== w.app_id ||
                prev.is_urgent !== w.is_urgent
            ) {
                _handleWindowOpenedOrChanged({ window: w });
            } else {
                const pL = JSON.stringify(prev.layout || null);
                const nL = JSON.stringify(w.layout || null);
                if (pL !== nL)
                    layoutChanges.push([w.id, w.layout]);
            }
        }

        const prevKeys = Object.keys(prevMap);
        for (let i = 0; i < prevKeys.length; i++) {
            if (!(prevKeys[i] in nextMap)) {
                _handleWindowClosed({ id: Number(prevKeys[i]) });
            }
        }

        root._prevNiriWindowsMap = nextMap;

        if (layoutChanges.length > 0)
            _handleWindowLayoutsChanged({ changes: layoutChanges });

        if (focusedId !== null && Number(focusedId) !== root.focusedWindowId)
            _handleWindowFocusChanged({ id: focusedId });
        else if (focusedId === null && root.focusedWindowId >= 0)
            _handleWindowFocusChanged({ id: null });
    }

    Connections {
        target: typeof NiriService !== "undefined" ? NiriService : null

        function onWindowsChanged() {
            if (!root._destroying)
                root._syncFromNiriWindows();
        }

        function onAllWorkspacesChanged() {
            if (!root._destroying)
                root._syncFromNiriWorkspaces();
        }

        function onOutputsChanged() {
            if (!root._destroying && NiriService.outputs)
                root._handleOutputsChanged({ outputs: NiriService.outputs });
        }

        function onInOverviewChanged() {
            if (root._destroying)
                return;
            const wasOpen = root.overviewOpen;
            root.overviewOpen = Boolean(NiriService.inOverview);
            if (wasOpen && !root.overviewOpen) {
                let unstashed = false;
                if (root.focusedWindowId >= 0)
                    unstashed = root._checkAutoUnstash(root.focusedWindowId);
                if (!unstashed) {
                    for (let i = 0; i < root.windows.length; i++) {
                        const w = root.windows[i];
                        if (w && w.is_focused && root._isStashWorkspaceId(w.workspace_id)) {
                            unstashed = root._checkAutoUnstash(w.id);
                            if (unstashed)
                                break;
                        }
                    }
                }
                if (!unstashed) {
                    const wsKeys = Object.keys(root.workspaces);
                    for (let i = 0; i < wsKeys.length; i++) {
                        const ws = root.workspaces[wsKeys[i]];
                        if (ws && root._isStashName(ws.name) && (ws.is_focused || ws.is_active)) {
                            const cand = root._findStashCandidateWindow(ws);
                            if (cand)
                                root._checkAutoUnstash(cand.id);
                        }
                    }
                }
            }
        }

        function onConfigReloaded() {
            if (!root._destroying && !root._suppressingNiriToast) {
                root._checkFocusFollowsMouse();
                root._checkNiriMetrics();
            }
        }
    }

    FileView {
        id: styleFileView
        path: root._floatStylePath
        preload: false
        blockWrites: true
        atomicWrites: true
        printErrors: false
    }

    FileView {
        id: validateFileView
        path: root._validateStylePath
        preload: false
        blockWrites: true
        atomicWrites: true
        printErrors: false
    }

    Process {
        id: styleValidateProcess
        command: ["niri", "validate", "-c", root._validateStylePath]
        running: false

        stderr: StdioCollector {
            id: styleValidateErr
        }

        onExited: exitCode => {
            if (root._destroying)
                return;
            const finishedRunId = root._validateActiveRunId;
            const finishedExcl = root._validatingExcludedApps;
            const shouldRestart = root._restartValidatePending;
            // Ignore exits from terminated or superseded validation runs so valid patterns are never rejected.
            if (finishedRunId !== root._validateRunId) {
                if (shouldRestart) {
                    root._restartValidatePending = false;
                    Qt.callLater(root._syncFloatStyleFile);
                }
                return;
            }
            root._validatingExcludedApps = "";
            if (root._pendingStyleContent === "") {
                if (shouldRestart) {
                    root._restartValidatePending = false;
                    Qt.callLater(root._syncFloatStyleFile);
                }
                return;
            }
            if (exitCode === 0) {
                root._validatedExcludedApps = finishedExcl;
                root._rejectedExcludedApps = "";
                const c = root._pendingStyleContent;
                const s = root._pendingStyleSig;
                root._pendingStyleContent = "";
                root._pendingStyleSig = "";
                root._pendingSafeContent = "";
                root._pendingSafeSig = "";
                root._commitFloatStyleContent(c, s);
            } else {
                console.warn("niriSuite: rejected invalid excludedApps KDL regex (cached until changed):", styleValidateErr.text.trim());
                root._rejectedExcludedApps = finishedExcl;
                const sc = root._pendingSafeContent;
                const ss = root._pendingSafeSig;
                root._pendingStyleContent = "";
                root._pendingStyleSig = "";
                root._pendingSafeContent = "";
                root._pendingSafeSig = "";
                if (sc)
                    root._commitFloatStyleContent(sc, ss);
            }
            if (shouldRestart) {
                root._restartValidatePending = false;
                Qt.callLater(root._syncFloatStyleFile);
            }
        }
    }

    readonly property string _ffmDetectScript: [
        "import glob, os, re",
        "cfg_dir = os.path.expanduser('~/.config/niri')",
        "files = [os.path.join(cfg_dir, 'config.kdl')] + sorted(glob.glob(os.path.join(cfg_dir, 'dms', '*.kdl')))",
        "found = False",
        "for path in files:",
        "    if not os.path.isfile(path):",
        "        continue",
        "    try:",
        "        with open(path, 'r', encoding='utf-8') as f:",
        "            text = f.read()",
        "    except OSError:",
        "        continue",
        "    # Remove /* ... */ block comments (preserving line structure)",
        "    text = re.sub(r'/\\*.*?\\*/', '', text, flags=re.S)",
        "    for line in text.splitlines():",
        "        # Remove // line comments",
        "        clean = re.sub(r'//.*', '', line).strip()",
        "        if not clean or clean.startswith('/-'):",
        "            continue",
        "        if re.search(r'\\bfocus-follows-mouse\\b', clean):",
        "            found = True",
        "            break",
        "    if found:",
        "        break",
        "print('true' if found else 'false')"
    ].join("\n")

    function _checkFocusFollowsMouse() {
        if (root._destroying || ffmCheckProcess.running)
            return;
        ffmCheckProcess.running = true;
    }

    readonly property string _metricsScript: [
        "import json, os, re",
        "state = {'focusRingEnabled': True, 'focusRingWidth': 4, 'borderEnabled': False, 'borderWidth': 4, 'cornerRadius': 0, 'animationsDisabled': False, 'wsAnim': {'type': 'spring', 'dampingRatio': 1.0, 'stiffness': 1000.0, 'epsilon': 0.0001, 'durationMs': 250, 'curve': 'ease-out-expo', 'slowdown': 1.0, 'disabled': False}}",
        "visited = set()",
        "def strip_comments(text):",
        "    out = []",
        "    i, n = 0, len(text)",
        "    while i < n:",
        "        ch = text[i]",
        "        if ch == '\"':",
        "            j = i + 1",
        "            while j < n and text[j] != '\"':",
        "                if text[j] == '\\\\': j += 1",
        "                j += 1",
        "            out.append(text[i:j+1]); i = j + 1; continue",
        "        if ch == 'r' and i + 1 < n and text[i+1] in ('#', '\"'):",
        "            h = i + 1",
        "            while h < n and text[h] == '#': h += 1",
        "            if h < n and text[h] == '\"':",
        "                hashes = '#' * (h - i - 1)",
        "                end_tok = '\"' + hashes",
        "                end_pos = text.find(end_tok, h + 1)",
        "                if end_pos != -1:",
        "                    out.append(text[i:end_pos+len(end_tok)]); i = end_pos + len(end_tok); continue",
        "        if text[i:i+2] == '/*':",
        "            end = text.find('*/', i + 2)",
        "            i = n if end == -1 else end + 2; continue",
        "        if text[i:i+2] == '//':",
        "            end = text.find('\\n', i + 2)",
        "            i = n if end == -1 else end; continue",
        "        out.append(ch); i += 1",
        "    return ''.join(out)",
        "def parse_file(path):",
        "    rp = os.path.realpath(path)",
        "    if rp in visited or not os.path.isfile(rp): return",
        "    visited.add(rp)",
        "    try:",
        "        with open(rp, 'r', encoding='utf-8') as f: raw = f.read()",
        "    except OSError: return",
        "    text = strip_comments(raw)",
        "    base_dir = os.path.dirname(rp)",
        "    stack = []",
        "    wr_has_match = False",
        "    wr_radius = None",
        "    skip_depth = 0",
        "    def flush_wr():",
        "        if not wr_has_match and wr_radius is not None:",
        "            state['cornerRadius'] = wr_radius",
        "    # Tokenize into lines while tracking brace depth",
        "    for line in text.splitlines():",
        "        s = line.strip()",
        "        if not s: continue",
        "        if s.startswith('/-'):",
        "            opens = s.count('{'); closes = s.count('}')",
        "            if opens > closes: skip_depth += (opens - closes)",
        "            continue",
        "        if skip_depth > 0:",
        "            skip_depth += s.count('{') - s.count('}')",
        "            if skip_depth < 0: skip_depth = 0",
        "            continue",
        "        inc = re.match(r'^include\\s+(?:optional=(?:true|false)\\s+)?\"([^\"]+)\"', s)",
        "        if inc and len(stack) == 0:",
        "            target = inc.group(1)",
        "            if 'niri-suite.kdl' not in target:",
        "                full = target if os.path.isabs(target) else os.path.join(base_dir, target)",
        "                parse_file(full)",
        "            continue",
        "        # Handle single-line nodes like `border { off; }` or `focus-ring { width 2; }`",
        "        parts = re.split(r'([{}])', s)",
        "        for part in parts:",
        "            p = part.strip()",
        "            if not p: continue",
        "            if p == '{':",
        "                continue",
        "            if p == '}':",
        "                if stack:",
        "                    closed = stack.pop()",
        "                    if closed == 'window-rule':",
        "                        flush_wr(); wr_has_match = False; wr_radius = None",
        "                continue",
        "            # Check if opening a block (original line had `{` right after this token)",
        "            if p in ('layout', 'focus-ring', 'border', 'window-rule', 'animations', 'workspace-switch'):",
        "                if '{' in s:",
        "                    stack.append(p)",
        "                    if p == 'window-rule': wr_has_match = False; wr_radius = None",
        "                    continue",
        "            for stmt in p.split(';'):",
        "                st = stmt.strip()",
        "                if not st: continue",
        "                if stack == ['animations']:",
        "                    if st == 'off':",
        "                        state['animationsDisabled'] = True; state['wsAnim']['disabled'] = True",
        "                    elif st == 'on':",
        "                        state['animationsDisabled'] = False; state['wsAnim']['disabled'] = False",
        "                    ms = re.match(r'^slowdown\\s+([0-9]+(?:\\.[0-9]+)?)', st)",
        "                    if ms: state['wsAnim']['slowdown'] = max(0.05, float(ms.group(1)))",
        "                elif stack == ['animations', 'workspace-switch']:",
        "                    if st == 'off':",
        "                        state['animationsDisabled'] = True; state['wsAnim']['disabled'] = True",
        "                    elif st == 'on':",
        "                        state['animationsDisabled'] = False; state['wsAnim']['disabled'] = False",
        "                    elif st.startswith('spring'):",
        "                        state['wsAnim']['type'] = 'spring'",
        "                        mz = re.search(r'damping-ratio=([0-9]+(?:\\.[0-9]+)?)', st)",
        "                        mk = re.search(r'stiffness=([0-9]+(?:\\.[0-9]+)?)', st)",
        "                        me = re.search(r'epsilon=([0-9]+(?:\\.[0-9]+)?)', st)",
        "                        if mz: state['wsAnim']['dampingRatio'] = max(0.05, float(mz.group(1)))",
        "                        if mk: state['wsAnim']['stiffness'] = max(1.0, float(mk.group(1)))",
        "                        if me: state['wsAnim']['epsilon'] = max(0.00001, float(me.group(1)))",
        "                    elif st.startswith('duration-ms'):",
        "                        md = re.match(r'^duration-ms\\s+([0-9]+(?:\\.[0-9]+)?)', st)",
        "                        if md: state['wsAnim']['type'] = 'easing'; state['wsAnim']['durationMs'] = max(1, int(round(float(md.group(1)))))",
        "                    elif st.startswith('curve'):",
        "                        mc = re.match(r'^curve\\s+\"([^\"]+)\"', st)",
        "                        if mc: state['wsAnim']['curve'] = mc.group(1)",
        "                elif stack == ['layout', 'focus-ring']:",
        "                    if st == 'off': state['focusRingEnabled'] = False",
        "                    elif st == 'on': state['focusRingEnabled'] = True",
        "                    m = re.match(r'^width\\s+([0-9]+(?:\\.[0-9]+)?)', st)",
        "                    if m: state['focusRingWidth'] = max(0, int(round(float(m.group(1)))))",
        "                elif stack == ['layout', 'border']:",
        "                    if st == 'off': state['borderEnabled'] = False",
        "                    elif st == 'on': state['borderEnabled'] = True",
        "                    m = re.match(r'^width\\s+([0-9]+(?:\\.[0-9]+)?)', st)",
        "                    if m: state['borderWidth'] = max(0, int(round(float(m.group(1)))))",
        "                elif 'window-rule' in stack and len(stack) == 1:",
        "                    if st.startswith('match ') or st == 'match': wr_has_match = True",
        "                    m = re.match(r'^geometry-corner-radius\\s+([0-9]+(?:\\.[0-9]+)?)', st)",
        "                    if m: wr_radius = max(0, int(round(float(m.group(1)))))",
        "parse_file(os.path.expanduser('~/.config/niri/config.kdl'))",
        "print(json.dumps(state))"
    ].join("\n")

    function _checkNiriMetrics() {
        if (root._destroying || metricsCheckProcess.running)
            return;
        metricsCheckProcess.running = true;
    }

    Process {
        id: metricsCheckProcess
        command: ["python3", "-c", root._metricsScript]
        running: false

        stdout: StdioCollector {
            onStreamFinished: {
                const raw = text.trim();
                if (!raw)
                    return;
                try {
                    const parsed = JSON.parse(raw);
                    root._kdlFocusRingEnabled = Boolean(parsed.focusRingEnabled);
                    root._kdlFocusRingWidth = Math.max(0, Math.round(Number(parsed.focusRingWidth ?? 4)));
                    root._kdlBorderEnabled = Boolean(parsed.borderEnabled);
                    root._kdlBorderWidth = Math.max(0, Math.round(Number(parsed.borderWidth ?? 4)));
                    root._kdlCornerRadius = Math.max(0, Math.round(Number(parsed.cornerRadius ?? 0)));
                    const wa = (parsed.wsAnim && typeof parsed.wsAnim === "object") ? parsed.wsAnim : null;
                    if (wa) {
                        const normalizedAnim = {
                            type: wa.type === "easing" ? "easing" : "spring",
                            dampingRatio: Math.max(0.05, Number(wa.dampingRatio ?? 1.0)),
                            stiffness: Math.max(1.0, Number(wa.stiffness ?? 1000)),
                            epsilon: Math.max(0.00001, Number(wa.epsilon ?? 0.0001)),
                            durationMs: Math.max(1, Math.round(Number(wa.durationMs ?? 250))),
                            curve: String(wa.curve || "ease-out-expo"),
                            slowdown: Math.max(0.05, Number(wa.slowdown ?? 1.0)),
                            disabled: Boolean(wa.disabled || parsed.animationsDisabled)
                        };
                        root.wsAnimConfig = normalizedAnim;
                        root.animationsDisabled = normalizedAnim.disabled;
                        root._publish("wsAnimConfig", normalizedAnim);
                    } else {
                        root.animationsDisabled = Boolean(parsed.animationsDisabled);
                    }
                    const m = root._resolveBorderMetrics(root.activeWindow);
                    root.detectedBorderMode = m.mode;
                    root.detectedBorderWidth = m.width;
                    root.detectedCornerRadius = m.cornerRadius;
                    root._publish("detectedBorderMode", m.mode);
                    root._publish("detectedBorderWidth", m.width);
                    root._publish("detectedCornerRadius", m.cornerRadius);
                    root._publish("animationsDisabled", root.animationsDisabled);
                    root._publishFocusedGeometry();
                    root._publishSnapZoneRects();
                } catch (e) {
                }
            }
        }
    }

    Process {
        id: ffmCheckProcess
        command: ["python3", "-c", root._ffmDetectScript]
        running: false

        stdout: StdioCollector {
            onStreamFinished: {
                const detected = text.trim() === "true";
                root.focusFollowsMouseDetected = detected;
                root._publish("focusFollowsMouseDetected", detected);
            }
        }
    }

    Process {
        id: csdReadProcess
        command: ["gsettings", "get", "org.gnome.desktop.wm.preferences", "button-layout"]
        running: false

        stdout: StdioCollector {
            onStreamFinished: {
                let raw = text.trim();
                if (raw.startsWith("'") && raw.endsWith("'") && raw.length >= 2)
                    raw = raw.slice(1, -1);
                if (raw.startsWith("\"") && raw.endsWith("\"") && raw.length >= 2)
                    raw = raw.slice(1, -1);
                root._lastAppliedButtonLayout = raw;
                if (!root._hasSavedButtonLayout) {
                    // Save exact original layout verbatim (including empty string "")
                    root._originalButtonLayout = raw;
                    root._hasSavedButtonLayout = true;
                    if (root.pluginService && root.pluginId) {
                        root.pluginService.savePluginState(root.pluginId, "hasSavedButtonLayout", true);
                        root.pluginService.savePluginState(root.pluginId, "originalButtonLayout", raw);
                    }
                }
                root._csdInitialReadDone = true;
                if (root.csdSyncEnabled) {
                    root._syncCsdButtonLayout();
                }
            }
        }
    }

    Process {
        id: actionProcess
        running: false

        onExited: () => {
            root._commandBusy = false;
            root._drainCommandQueue();
            if (!root._commandBusy && root._commandQueue.length === 0) {
                root._modeTransitionInFlight = false;
                root._modeTransitionTarget = "";
            }
        }
    }

    IpcHandler {
        target: "niriSuite"

        function toggle(): string {
            return root.toggleMode(root.activeWorkspaceId);
        }

        function mode(): string {
            return root.getWorkspaceMode(root.activeWorkspaceId);
        }

        function setMode(targetMode: string): string {
            if (targetMode !== "scroll" && targetMode !== "float")
                return "error: expected 'scroll' or 'float'";
            root.setMode(root.activeWorkspaceId, targetMode);
            return root.getWorkspaceMode(root.activeWorkspaceId);
        }

        function setOpenShader(preset: string): string {
            const valid = ["off", "prism", "ember", "crt", "portal", "glitch", "laser", "lens", "vortex", "warp"];
            if (valid.indexOf(preset) < 0)
                return "error: expected one of " + valid.join("|");
            root.openShaderPreset = preset;
            if (root.pluginService && root.pluginId)
                root.pluginService.savePluginData(root.pluginId, "openShaderPreset", preset);
            root._publish("openShaderPreset", preset);
            root._syncFloatStyleFile();
            return preset;
        }

        function setCloseShader(preset: string): string {
            const valid = ["off", "prism", "ember", "crt", "portal", "glitch", "laser", "lens", "vortex", "warp"];
            if (valid.indexOf(preset) < 0)
                return "error: expected one of " + valid.join("|");
            root.closeShaderPreset = preset;
            if (root.pluginService && root.pluginId)
                root.pluginService.savePluginData(root.pluginId, "closeShaderPreset", preset);
            root._publish("closeShaderPreset", preset);
            root._syncFloatStyleFile();
            return preset;
        }

        function setResizeShader(preset: string): string {
            const valid = ["off", "prism", "portal", "glitch", "lens", "warp"];
            if (valid.indexOf(preset) < 0)
                return "error: expected one of " + valid.join("|");
            root.resizeShaderPreset = preset;
            if (root.pluginService && root.pluginId)
                root.pluginService.savePluginData(root.pluginId, "resizeShaderPreset", preset);
            root._publish("resizeShaderPreset", preset);
            root._syncFloatStyleFile();
            return preset;
        }

        function setShaderPreset(preset: string): string {
            const valid = ["off", "prism", "ember", "crt", "portal", "glitch", "laser", "lens", "vortex", "warp"];
            if (valid.indexOf(preset) < 0)
                return "error: expected one of " + valid.join("|");
            const resizeVal = (preset === "prism" || preset === "portal" || preset === "glitch" || preset === "lens" || preset === "warp") ? preset : "off";
            root.openShaderPreset = preset;
            root.closeShaderPreset = preset;
            root.resizeShaderPreset = resizeVal;
            if (root.pluginService && root.pluginId) {
                root.pluginService.savePluginData(root.pluginId, "openShaderPreset", preset);
                root.pluginService.savePluginData(root.pluginId, "closeShaderPreset", preset);
                root.pluginService.savePluginData(root.pluginId, "resizeShaderPreset", resizeVal);
            }
            root._publish("openShaderPreset", preset);
            root._publish("closeShaderPreset", preset);
            root._publish("resizeShaderPreset", resizeVal);
            root._syncFloatStyleFile();
            return preset;
        }

        function setMinimizeRestoreStyle(style: string): string {
            if (style !== "genie" && style !== "shader" && style !== "off")
                return "error: expected 'genie', 'shader', or 'off'";
            root.minimizeRestoreStyle = style;
            root.minimizeRestoreFx = style !== "off";
            if (style !== "genie")
                root._clearAllVeils(false);
            if (root.pluginService && root.pluginId)
                root.pluginService.savePluginData(root.pluginId, "minimizeRestoreStyle", style);
            root._publish("minimizeRestoreStyle", style);
            root._publish("minimizeRestoreFx", root.minimizeRestoreFx);
            return style;
        }

        function setMinimizeRestoreFx(enabled: string): string {
            const val = (enabled === "true" || enabled === "1" || enabled === "on");
            root.minimizeRestoreStyle = val ? "genie" : "off";
            root.minimizeRestoreFx = val;
            if (root.pluginService && root.pluginId) {
                root.pluginService.savePluginData(root.pluginId, "minimizeRestoreStyle", root.minimizeRestoreStyle);
                root.pluginService.savePluginData(root.pluginId, "minimizeRestoreFx", val);
            }
            root._publish("minimizeRestoreStyle", root.minimizeRestoreStyle);
            root._publish("minimizeRestoreFx", val);
            return root.minimizeRestoreStyle;
        }

        function minimize(): string {
            return root.minimizeFocused() ? "minimized" : "no-window";
        }

        function minimizeFocused(): string {
            return root.minimizeFocused() ? "minimized" : "no-window";
        }

        function restore(windowId: string): string {
            const parsed = Number(windowId);
            if (!isFinite(parsed))
                return "error: invalid windowId";
            return root.restoreWindow(parsed) ? "restored" : "not-found";
        }

        function restoreLast(): string {
            return root.restoreLast() ? "restored" : "empty";
        }

        function restoreAll(): string {
            return String(root.restoreAll());
        }

        function maximize(): string {
            return root.maximizeFocused() ? "ok" : "no-window";
        }

        function maximizeFocused(): string {
            return root.maximizeFocused() ? "ok" : "no-window";
        }

        function snapLeft(): string {
            return root.snapWindow(null, "left") ? "left" : "unavailable";
        }

        function snapRight(): string {
            return root.snapWindow(null, "right") ? "right" : "unavailable";
        }

        function snapCenter(): string {
            return root.snapWindow(null, "center") ? "center" : "unavailable";
        }

        function cascadeAll(): string {
            return String(root.cascadeAll());
        }

        function toggleTile(): string {
            return root.toggleTileFocused() ? "ok" : "no-window";
        }

        function close(): string {
            return root.closeFocused() ? "ok" : "no-window";
        }

        function status(): string {
            return JSON.stringify({
                connected: root.streamConnected,
                modeScope: root.modeScope,
                minimizeTarget: root.minimizeTarget,
                restoreDestination: root.restoreDestination,
                stashWorkspace: root.stashWorkspaceName,
                activeWorkspaceId: root.activeWorkspaceId,
                activeWorkspaceIdx: root.activeWorkspaceIdx,
                lastActiveWorkspaceId: root.lastActiveWorkspaceId,
                lastActiveWorkspaceIdx: root.lastActiveWorkspaceIdx,
                lastNonStashWsId: root._lastNonStashWsId,
                lastNonStashWsIdx: root._lastNonStashWsIdx,
                currentMode: root.getWorkspaceMode(root.activeWorkspaceId),
                focusedWindowId: root.focusedWindowId,
                focusedWindow: root.focusedWindow,
                settledFocusedWindow: root.settledFocusedWindow,
                minimizedCount: root.minimizedList.length,
                csdSyncEnabled: root.csdSyncEnabled,
                windowStylePreset: root.windowStylePreset,
                currentButtonLayout: root._lastAppliedButtonLayout,
                originalButtonLayout: root._originalButtonLayout,
                overviewOpen: root.overviewOpen,
                floatingPillEnabled: root.floatingPillEnabled,
                floatingPillStyle: root.floatingPillStyle,
                floatingPillColorMode: root.floatingPillColorMode,
                floatingPillPosition: root.floatingPillPosition,
                floatingPillYOffset: root.floatingPillYOffset,
                floatingPillIdleFade: root.floatingPillIdleFade,
                zenWhisperEnabled: root.zenWhisperEnabled,
                zenWhisperDelayMs: root.zenWhisperDelayMs,
                preventPanelCollision: root.preventPanelCollision,
                snapHoverPreview: root.snapHoverPreview,
                showModeSwitchHud: root.showModeSwitchHud,
                floatingDepthShadows: root.floatingDepthShadows,
                openShaderPreset: root.openShaderPreset,
                closeShaderPreset: root.closeShaderPreset,
                resizeShaderPreset: root.resizeShaderPreset,
                minimizeRestoreStyle: root.minimizeRestoreStyle,
                minimizeRestoreFx: root.minimizeRestoreFx,
                pendingGenieRestore: Boolean(root._pendingGenieRestore),
                veiledCount: Object.keys(root._veiledWindows).length,
                stashFxEvent: root.stashFxEvent,
                stashCaptureAvailable: (typeof WindowCaptureService !== "undefined" ? Boolean(WindowCaptureService.available) : false),
                stashLastCaptureSucceeded: Boolean(floatingOverlayLoader.item && floatingOverlayLoader.item.lastCaptureSucceeded),
                stashLastRestoreHadPixels: Boolean(floatingOverlayLoader.item && floatingOverlayLoader.item.lastRestoreHadPixels),
                squareMaximizedCorners: root.squareMaximizedCorners,
                snapZoneRects: root.snapZoneRects,
                modeHudEvent: root.modeHudEvent,
                focusFollowsMouseDetected: root.focusFollowsMouseDetected,
                detectedBorderMode: root.detectedBorderMode,
                detectedBorderWidth: root.detectedBorderWidth,
                detectedCornerRadius: root.detectedCornerRadius,
                animationsDisabled: root.animationsDisabled,
                wsAnimConfig: root.wsAnimConfig,
                workspaceTransitionSeq: root.workspaceTransitionSeq,
                workspaceTransitionDirection: root.workspaceTransitionDirection,
                workspaceTransitionDelta: root.workspaceTransitionDelta,
                workspaceTransitionScreenHeight: root.workspaceTransitionScreenHeight,
                topBarClearance: root.topBarClearance,
                safeArea: root.safeArea,
                minOutputY: root._getMinOutputY(),
                minWorkY: root._getMinWorkY(),
                maximizedFloatCount: Object.keys(root._maximizedFloatGeometry).length,
                snappedFloatCount: Object.keys(root._snappedFloatState).length,
                isInteractiveResizing: root.isInteractiveResizing,
                activeResizeWindowId: root.activeResizeWindowId,
                focusedWindowGeometry: root.focusedWindowGeometry
            });
        }
    }
}
