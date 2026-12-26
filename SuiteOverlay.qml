import QtQuick
import QtQuick.Effects
import QtQuick.Shapes
import Quickshell
import Quickshell.Wayland
import qs.Common
import qs.Services
import qs.Widgets
import qs.DCommon.Widgets

PanelWindow {
    id: overlay

    property var daemon: null

    readonly property var liveGeom: daemon ? daemon.focusedWindowGeometry : null
    readonly property bool liveGeomVisible: Boolean(liveGeom && liveGeom.visible && liveGeom.id !== undefined)

    // Snapshot of the last visible geometry so exit slides keep their look after switching to an empty/Scroll workspace
    property var _lastVisibleGeom: null
    property bool _exiting: false
    property int _consumedTransitionSeq: 0
    property bool _snapPosition: false
    property real wsSlideY: 0
    property real wsVelY: 0
    property real wsTargetY: 0
    property real _easingStartY: 0
    property real _easingElapsed: 0
    property bool _maskCommitPulse: false

    function _cssRgba(c) {
        if (!c)
            return "rgba(0,0,0,0)";
        return "rgba(" + Math.round(c.r * 255) + "," + Math.round(c.g * 255) + "," + Math.round(c.b * 255) + "," + c.a.toFixed(3) + ")";
    }

    function _resetWorkspaceSlide() {
        wsSpringAnim.running = false;
        overlay._exiting = false;
        overlay._snapPosition = false;
        overlay.wsSlideY = 0;
        overlay.wsVelY = 0;
        overlay.wsTargetY = 0;
        overlay._easingStartY = 0;
        overlay._easingElapsed = 0;
    }

    function _nudgeInputMask() {
        if (overlay.isInteractiveResizing)
            return;
        maskRefreshTimer.restart();
    }

    Timer {
        id: maskRefreshTimer
        interval: 24
        repeat: false
        onTriggered: {
            if (overlay.visible && overlay.liveGeomVisible && !overlay._exiting && !overlay.isInteractiveResizing) {
                overlay._maskCommitPulse = !overlay._maskCommitPulse;
            }
        }
    }

    onVisibleChanged: {
        if (overlay.visible) {
            overlay._nudgeInputMask();
        }
    }

    property bool snapPopoverOpen: false
    property string _hoveredSnapZone: ""
    property real _maxBtnCenterX: 0
    property bool _tabMorphing: false
    property int _prevTargetWindowId: -1
    property int _settledTargetWindowId: -1
    property bool _focusSnapActive: false
    property real focusPopProgress: 1.0
    property real focusPopOpacity: 1.0
    readonly property real focusTuckY: (1.0 - overlay.focusPopProgress) * (overlay.isInvertedDropTab ? -8.0 : 8.0)

    // Idle Zen Whisper state machine (dim strictly opacity; keep border-seam & mask 100% locked)
    readonly property bool zenWhisperEnabled: daemon ? Boolean(daemon.zenWhisperEnabled) : false
    readonly property int zenWhisperDelayMs: daemon ? Math.max(500, Number(daemon.zenWhisperDelayMs ?? 2500)) : 2500
    property bool isZenDimmed: false
    property real zenOpacity: isZenDimmed ? 0.32 : 1.0

    Behavior on zenOpacity {
        enabled: !overlay.animationsOff
        NumberAnimation {
            duration: overlay.animationsOff ? 0 : (overlay.isZenDimmed ? 420 : 110)
            easing.type: Easing.OutCubic
        }
    }

    Timer {
        id: zenIdleTimer
        interval: overlay.zenWhisperDelayMs
        repeat: false
        onTriggered: {
            if (!overlay.zenWhisperEnabled || !overlay.liveGeomVisible || overlay._exiting)
                return;
            if (pillHover.hovered || overlay.snapPopoverOpen || snapPopHover.hovered)
                return;
            overlay.isZenDimmed = true;
        }
    }

    function _wakeZen() {
        overlay.isZenDimmed = false;
        if (!overlay.zenWhisperEnabled || !overlay.liveGeomVisible || overlay._exiting) {
            zenIdleTimer.stop();
            return;
        }
        if (pillHover.hovered || overlay.snapPopoverOpen || snapPopHover.hovered) {
            zenIdleTimer.stop();
            return;
        }
        zenIdleTimer.restart();
    }

    onZenWhisperEnabledChanged: overlay._wakeZen()
    onSnapPopoverOpenChanged: overlay._wakeZen()
    onWinXChanged: overlay._wakeZen()
    onWinYChanged: overlay._wakeZen()
    onWinWChanged: overlay._wakeZen()
    onWinHChanged: overlay._wakeZen()
    Component.onCompleted: {
        overlay._wakeZen();
        overlay._consumedStashFxSeq = overlay.liveStashFxSeq;
    }
    Component.onDestruction: {
        stashFxFrameAnim.running = false;
        stashFxCaptureTimer.stop();
        genieGrabDelayTimer.stop();
        if (typeof outputCapture !== "undefined")
            outputCapture.captureSource = null;
        if (typeof stashCapture !== "undefined")
            stashCapture.captureSource = null;
        overlay._snapshotCache = ({});
        pillTooltip.hide();
        overlay._closeSnapPopover();
    }

    // Minimize / Restore FX state (driven by SuiteDaemon.stashFxEvent)
    readonly property string minimizeRestoreStyle: daemon ? String(daemon.minimizeRestoreStyle || "genie") : "genie"
    readonly property bool minimizeRestoreFxEnabled: daemon ? Boolean(daemon.minimizeRestoreFx) : true
    readonly property var liveStashFxEvent: (daemon && daemon.stashFxEvent) ? daemon.stashFxEvent : null
    readonly property int liveStashFxSeq: liveStashFxEvent ? Number(liveStashFxEvent.seq ?? 0) : 0
    property int _consumedStashFxSeq: 0
    property int _stashFxSeq: 0
    property int _stashFxWinId: -1
    property bool _stashFxActive: false
    property bool _stashFxCapturing: false
    property bool _stashCaptureReady: false
    property bool _stashUseLiveOutput: false
    property bool _stashUseRestoreImage: false
    property bool _stashGrabbing: false
    property string _restoreSnapUrl: ""
    property string _stashRestoreClearWinId: ""
    property bool lastCaptureSucceeded: false
    property bool lastRestoreHadPixels: false
    property string _stashFxDirection: "minimize"
    property string _stashFxStyle: "genie"
    property string _stashFxPreset: "off"
    property real _stashFxX: 0
    property real _stashFxY: 0
    property real _stashFxW: 0
    property real _stashFxH: 0
    property real _stashFxR: 0
    property real _stashOutW: 1920
    property real _stashOutH: 1080
    property string _stashFxOutput: ""
    property string _stashDockEdge: "bottom"
    property real _stashDockTargetX: 960
    property real _stashDockTargetY: 1017
    property real _stashDockClearance: 63
    property real _stashDockMouthHalfW: 22
    property real _stashFxElapsed: 0
    property real _stashFxDuration: 340
    property real _stashFxProgress: 0

    // LRU window snapshot cache (max 6 entries, keyed by String(windowId), freed on restore/close)
    property var _snapshotCache: ({})
    readonly property int _maxSnapshotCache: 6

    function _storeSnapshotCache(winId, grabResult, w, h) {
        if (!grabResult || !grabResult.url || winId < 0)
            return;
        const idKey = String(winId);
        const next = Object.assign({}, overlay._snapshotCache);
        next[idKey] = {
            grab: grabResult,
            url: grabResult.url,
            w: w,
            h: h,
            ts: Date.now()
        };
        const keys = Object.keys(next);
        if (keys.length > overlay._maxSnapshotCache) {
            keys.sort((a, b) => (next[a].ts || 0) - (next[b].ts || 0));
            while (keys.length > overlay._maxSnapshotCache) {
                delete next[keys.shift()];
            }
        }
        overlay._snapshotCache = next;
    }

    function _dropSnapshotCache(idKey) {
        if (!idKey || !(idKey in overlay._snapshotCache))
            return;
        const next = Object.assign({}, overlay._snapshotCache);
        delete next[idKey];
        overlay._snapshotCache = next;
    }

    function _pruneSnapshotCache() {
        if (!overlay.daemon || !overlay.daemon.minimizedWindows)
            return;
        const minMap = overlay.daemon.minimizedWindows;
        const keys = Object.keys(overlay._snapshotCache);
        if (keys.length === 0)
            return;
        const activeId = overlay._stashFxActive ? String(overlay._stashFxWinId) : "";
        let changed = false;
        const next = Object.assign({}, overlay._snapshotCache);
        for (let i = 0; i < keys.length; i++) {
            const k = keys[i];
            if (!(k in minMap) && k !== activeId && k !== overlay._stashRestoreClearWinId) {
                delete next[k];
                changed = true;
            }
        }
        if (changed)
            overlay._snapshotCache = next;
    }

    Connections {
        target: overlay.daemon
        ignoreUnknownSignals: true
        function onMinimizedWindowsChanged() {
            overlay._pruneSnapshotCache();
        }
    }

    // 2-Phase Dock Genie normalized phase parameters (exact symmetric mirror, zero mid-air fade)
    readonly property real _geniePhaseU: {
        const p = overlay._stashFxProgress;
        if (overlay._stashFxDirection === "restore") {
            if (p <= 0.62)
                return 1.0;
            const t = Math.min(1.0, (p - 0.62) / 0.38);
            return Math.max(0.0, 1.0 - (1.0 - Math.pow(1.0 - t, 3)));
        }
        if (p <= 0.38) {
            const t = Math.min(1.0, p / 0.38);
            return 1.0 - Math.pow(1.0 - t, 3);
        }
        return 1.0;
    }
    readonly property real _geniePhaseV: {
        const p = overlay._stashFxProgress;
        if (overlay._stashFxDirection === "restore") {
            if (p <= 0.62) {
                const t = Math.min(1.0, p / 0.62);
                return Math.max(0.0, 1.0 - (1.0 - Math.pow(1.0 - t, 3)));
            }
            return 0.0;
        }
        if (p <= 0.38)
            return 0.0;
        const t = Math.min(1.0, (p - 0.38) / 0.62);
        return t * t * t;
    }

    // Hide the title bar pill while a Reverse Dock Genie is stretching up to meet the window
    readonly property bool _suppressPillForRestoreGenie: overlay._stashFxActive
        && overlay._stashFxStyle === "genie"
        && overlay._stashFxDirection === "restore"
        && overlay._stashFxWinId >= 0
        && overlay.targetWindowId === overlay._stashFxWinId

    readonly property var stashTargetScreen: {
        const screens = Quickshell.screens;
        if (!screens || screens.length === 0)
            return null;
        if (overlay._stashFxOutput !== "") {
            for (let i = 0; i < screens.length; i++) {
                if (screens[i].name === overlay._stashFxOutput)
                    return screens[i];
            }
        }
        return overlay.targetScreen || screens[0];
    }

    readonly property real _stashEaseOut: 1.0 - Math.pow(1.0 - overlay._stashFxProgress, 3)
    readonly property real _stashEaseInOut: overlay._stashFxProgress < 0.5
        ? 2.0 * overlay._stashFxProgress * overlay._stashFxProgress
        : 1.0 - Math.pow(-2.0 * overlay._stashFxProgress + 2.0, 2) / 2.0
    readonly property color _stashBrightAccent: Theme.blend(Qt.color(Theme.onPrimary), Theme.contrastLight, 0.45)

    function _stashDurationFor(direction, preset) {
        if (direction === "restore") {
            if (preset === "crt") return 190;
            if (preset === "portal") return 210;
            if (preset === "glitch") return 170;
            if (preset === "laser") return 220;
            if (preset === "lens") return 210;
            if (preset === "vortex") return 230;
            if (preset === "warp") return 180;
            return 200;
        }
        if (preset === "crt") return 200;
        if (preset === "portal") return 220;
        if (preset === "glitch") return 190;
        if (preset === "ember") return 210;
        if (preset === "laser") return 230;
        if (preset === "lens") return 210;
        if (preset === "vortex") return 240;
        if (preset === "warp") return 190;
        return 200;
    }

    function _resolveCaptureSource(evt) {
        if (!evt)
            return null;
        try {
            if (typeof WindowCaptureService === "undefined" || !WindowCaptureService.available)
                return null;
            const winId = Number(evt.windowId ?? -1);
            const appId = String(evt.appId || "");
            const title = String(evt.title || "");

            if (typeof CompositorService !== "undefined" && CompositorService.sortedToplevels) {
                const sorted = CompositorService.sortedToplevels;
                for (let i = 0; i < sorted.length; i++) {
                    const st = sorted[i];
                    if (st && winId >= 0 && Number(st.niriWindowId) === winId) {
                        const s = WindowCaptureService.captureSource(st);
                        if (s)
                            return s;
                    }
                }
            }

            if (typeof ToplevelManager !== "undefined" && ToplevelManager.toplevels && ToplevelManager.toplevels.values) {
                const vals = ToplevelManager.toplevels.values;
                let fallback = null;
                for (let i = 0; i < vals.length; i++) {
                    const tl = vals[i];
                    if (!tl || tl.appId !== appId)
                        continue;
                    if (title && tl.title === title && tl.activated) {
                        const s = WindowCaptureService.captureSource({ niriWindowId: winId >= 0 ? winId : undefined, appId: appId, title: title, sourceToplevel: tl });
                        if (s)
                            return s;
                    }
                    if (!fallback && (!title || tl.title === title))
                        fallback = tl;
                }
                if (fallback)
                    return WindowCaptureService.captureSource({ niriWindowId: winId >= 0 ? winId : undefined, appId: appId, title: title, sourceToplevel: fallback });
            }
        } catch (err) {
            return null;
        }
        return null;
    }

    function _finishStashFx() {
        const wasRestore = overlay._stashFxDirection === "restore" || overlay._stashFxDirection === "dock-rise";
        stashFxFrameAnim.running = false;
        stashFxCaptureTimer.stop();
        genieGrabDelayTimer.stop();
        const clearId = overlay._stashRestoreClearWinId;
        overlay._stashRestoreClearWinId = "";
        overlay._stashFxActive = false;
        overlay._stashFxCapturing = false;
        overlay._stashCaptureReady = false;
        overlay._stashUseLiveOutput = false;
        overlay._stashUseRestoreImage = false;
        overlay._stashGrabbing = false;
        overlay._restoreSnapUrl = "";
        overlay._stashFxProgress = 0;
        overlay._stashFxElapsed = 0;
        outputCapture.captureSource = null;
        stashCapture.captureSource = null;
        if (clearId !== "")
            overlay._dropSnapshotCache(clearId);

        // Post-handoff pill recovery: ensure title bar pill wakes, aligns, and re-commits mask
        if (wasRestore) {
            overlay._resetWorkspaceSlide();
            overlay._resetFocusPop();
            overlay._focusSnapActive = false;
            overlay._settledTargetWindowId = overlay.targetWindowId;
            overlay._wakeZen();
            overlay._nudgeInputMask();
        }
    }

    function _triggerStashFx() {
        const evt = overlay.liveStashFxEvent;
        if (!evt)
            return;
        const seq = Number(evt.seq ?? 0);
        if (seq <= overlay._consumedStashFxSeq)
            return;
        overlay._consumedStashFxSeq = seq;

        const style = String(evt.style || overlay.minimizeRestoreStyle || "genie");
        if (style === "off" || !overlay.minimizeRestoreFxEnabled || overlay.animationsOff) {
            overlay._finishStashFx();
            if (overlay.daemon && evt.direction === "minimize")
                overlay.daemon.notifyStashFxReady(seq);
            return;
        }

        const w = Number(evt.width ?? 0);
        const h = Number(evt.height ?? 0);
        if (w <= 0 || h <= 0) {
            overlay._finishStashFx();
            if (overlay.daemon && evt.direction === "minimize")
                overlay.daemon.notifyStashFxReady(seq);
            return;
        }

        // Clean restart on rapid back-to-back triggers
        stashFxFrameAnim.running = false;
        stashFxCaptureTimer.stop();
        genieGrabDelayTimer.stop();
        outputCapture.captureSource = null;
        stashCapture.captureSource = null;
        if (overlay._stashRestoreClearWinId !== "") {
            overlay._dropSnapshotCache(overlay._stashRestoreClearWinId);
            overlay._stashRestoreClearWinId = "";
        }

        const dir = (evt.direction === "restore" || evt.direction === "dock-rise") ? evt.direction : "minimize";
        const preset = String(evt.preset || "off");
        const winId = Number(evt.windowId ?? -1);
        overlay._stashFxSeq = seq;
        overlay._stashFxWinId = winId;
        overlay._stashFxDirection = dir;
        overlay._stashFxStyle = (dir === "dock-rise") ? "dock-rise" : ((style === "shader") ? "shader" : "genie");
        overlay._stashFxPreset = preset;
        overlay._stashFxX = Number(evt.x ?? 0);
        overlay._stashFxY = Number(evt.y ?? 0);
        overlay._stashFxW = w;
        overlay._stashFxH = h;
        overlay._stashFxR = Math.max(0, Number(evt.radius ?? 0));
        overlay._stashOutW = Math.max(320, Number(evt.outputWidth ?? 1920));
        overlay._stashOutH = Math.max(240, Number(evt.outputHeight ?? 1080));
        overlay._stashFxOutput = String(evt.output || "");
        overlay._stashDockEdge = String(evt.dockEdge || "bottom");
        overlay._stashDockTargetX = Number(evt.dockTargetX ?? (overlay._stashOutW * 0.5));
        overlay._stashDockTargetY = Number(evt.dockTargetY ?? (overlay._stashOutH - 63));
        overlay._stashDockClearance = Math.max(4, Number(evt.dockClearance ?? 63));
        overlay._stashDockMouthHalfW = Math.max(12, Number(evt.dockMouthHalfW ?? 22));
        overlay._stashFxDuration = (dir === "dock-rise")
            ? 220
            : (overlay._stashFxStyle === "genie"
                ? (dir === "restore" ? 365 : 340)
                : overlay._stashDurationFor(dir, preset));
        overlay._stashFxElapsed = 0;
        overlay._stashFxProgress = 0;
        overlay._stashCaptureReady = false;
        overlay._stashUseLiveOutput = false;
        overlay._stashUseRestoreImage = false;
        overlay._stashGrabbing = false;
        overlay._restoreSnapUrl = "";
        overlay._stashFxActive = true;

        if (dir === "minimize") {
            const screenSrc = overlay.stashTargetScreen;
            if (screenSrc) {
                overlay._stashFxCapturing = true;
                stashFxCaptureTimer.restart();
                outputCapture.captureSource = screenSrc;
            } else {
                overlay._stashFxCapturing = false;
                overlay.lastCaptureSucceeded = false;
                if (overlay.daemon)
                    overlay.daemon.notifyStashFxReady(seq);
                stashFxFrameAnim.running = true;
            }
        } else if (dir === "dock-rise") {
            overlay._stashFxCapturing = false;
            stashFxFrameAnim.running = true;
        } else {
            overlay._stashFxCapturing = false;
            const cached = winId >= 0 ? overlay._snapshotCache[String(winId)] : null;
            if (cached && cached.url) {
                overlay._restoreSnapUrl = cached.url;
                overlay._stashUseRestoreImage = true;
                overlay._stashCaptureReady = true;
                overlay._stashRestoreClearWinId = String(winId);
                overlay.lastRestoreHadPixels = true;
            } else {
                overlay.lastRestoreHadPixels = false;
            }
            stashFxFrameAnim.running = true;
        }
    }

    onLiveStashFxSeqChanged: overlay._triggerStashFx()

    Timer {
        id: genieGrabDelayTimer
        interval: 24
        repeat: false
        onTriggered: {
            if (!overlay._stashFxActive || !overlay._stashUseLiveOutput || overlay._stashFxWinId < 0)
                return;
            const targetId = overlay._stashFxWinId;
            const targetSeq = overlay._stashFxSeq;
            const dpr = overlay.stashTargetScreen ? Math.max(1.0, Number(overlay.stashTargetScreen.devicePixelRatio ?? 1.0)) : 1.0;
            const gw = Math.max(64, Math.min(2560, Math.round(overlay._stashFxW * dpr)));
            const gh = Math.max(64, Math.min(1920, Math.round(overlay._stashFxH * dpr)));
            const rawW = overlay._stashFxW;
            const rawH = overlay._stashFxH;
            try {
                genieCropGrabber.grabToImage(result => {
                    if (result && result.url)
                        overlay._storeSnapshotCache(targetId, result, rawW, rawH);
                    if (overlay._stashFxSeq === targetSeq)
                        overlay._stashGrabbing = false;
                }, Qt.size(gw, gh));
            } catch (err) {
                overlay._stashGrabbing = false;
            }
        }
    }

    Timer {
        id: stashFxCaptureTimer
        interval: 80
        repeat: false
        onTriggered: {
            if (!overlay._stashFxCapturing)
                return;
            overlay._stashFxCapturing = false;
            overlay.lastCaptureSucceeded = overlay._stashCaptureReady;
            if (overlay.daemon)
                overlay.daemon.notifyStashFxReady(overlay._stashFxSeq);
            if (overlay._stashFxActive)
                stashFxFrameAnim.running = true;
        }
    }

    FrameAnimation {
        id: stashFxFrameAnim
        running: false
        onTriggered: {
            const dtMs = Math.min(40.0, Math.max(0.5, frameTime * 1000.0));
            overlay._stashFxElapsed += dtMs;
            // On Reverse Dock Genie restore, finish curve straightening at 320ms and hold the
            // opaque full-window frame until 365ms (45ms hold) so Niri's 310ms veil lift completes underneath.
            const isGenieRestore = overlay._stashFxStyle === "genie" && overlay._stashFxDirection === "restore";
            const animSpan = isGenieRestore ? 320.0 : Math.max(1.0, overlay._stashFxDuration);
            overlay._stashFxProgress = Math.min(1.0, overlay._stashFxElapsed / animSpan);
            if (overlay._stashFxElapsed >= overlay._stashFxDuration)
                overlay._finishStashFx();
        }
    }
    readonly property bool snapHoverPreviewEnabled: daemon ? Boolean(daemon.snapHoverPreview) : true
    readonly property bool showModeSwitchHudEnabled: daemon ? Boolean(daemon.showModeSwitchHud) : true
    readonly property var snapZoneRects: (daemon && daemon.snapZoneRects) ? daemon.snapZoneRects : ({})
    readonly property var activePreviewRect: (overlay.snapHoverPreviewEnabled && overlay.snapPopoverOpen && overlay._hoveredSnapZone !== "" && overlay.snapZoneRects[overlay._hoveredSnapZone])
        ? overlay.snapZoneRects[overlay._hoveredSnapZone]
        : null
    readonly property bool previewVisible: Boolean(overlay.activePreviewRect && overlay.activePreviewRect.width > 0 && overlay.activePreviewRect.height > 0)

    // Mode-Switch HUD state
    readonly property var liveModeHudEvent: (daemon && daemon.modeHudEvent) ? daemon.modeHudEvent : null
    readonly property int liveModeHudSeq: liveModeHudEvent ? Number(liveModeHudEvent.seq ?? 0) : 0
    property int _consumedHudSeq: 0
    property bool _hudVisible: false
    property bool _hudShowing: false
    property string _hudMode: "scroll"
    property int _hudWorkspaceIdx: -1

    Timer {
        id: tabMorphTimer
        interval: 165
        repeat: false
        onTriggered: overlay._tabMorphing = false
    }

    Timer {
        id: focusSnapReleaseTimer
        interval: 24
        repeat: false
        onTriggered: {
            overlay._focusSnapActive = false;
            overlay._settledTargetWindowId = overlay.targetWindowId;
        }
    }

    ParallelAnimation {
        id: focusPopAnim
        NumberAnimation {
            target: overlay
            property: "focusPopProgress"
            from: 0.0
            to: 1.0
            duration: 140
            easing.type: Easing.OutCubic
        }
        NumberAnimation {
            target: overlay
            property: "focusPopOpacity"
            from: 0.0
            to: 1.0
            duration: 100
            easing.type: Easing.OutCubic
        }
    }

    function _resetFocusPop() {
        focusPopAnim.stop();
        overlay.focusPopProgress = 1.0;
        overlay.focusPopOpacity = 1.0;
    }

    function _triggerFocusPop() {
        tabMorphTimer.stop();
        overlay._tabMorphing = false;
        overlay._focusSnapActive = true;
        focusSnapReleaseTimer.restart();
        if (overlay.animationsOff) {
            overlay._resetFocusPop();
            return;
        }
        focusPopAnim.stop();
        overlay.focusPopProgress = 0.0;
        overlay.focusPopOpacity = 0.0;
        focusPopAnim.start();
    }

    onIsInvertedDropTabChanged: {
        overlay._wakeZen();
        if (!overlay.animationsOff && !wsSpringAnim.running && !overlay._exiting && !overlay._focusSnapActive && overlay.targetWindowId === overlay._settledTargetWindowId) {
            overlay._tabMorphing = true;
            tabMorphTimer.restart();
        }
    }

    Timer {
        id: hudHoldTimer
        interval: 900
        repeat: false
        onTriggered: {
            overlay._hudShowing = false;
            if (overlay.animationsOff) {
                overlay._hudVisible = false;
            } else {
                hudFadeOutTimer.restart();
            }
        }
    }

    Timer {
        id: hudFadeOutTimer
        interval: 210
        repeat: false
        onTriggered: {
            if (!overlay._hudShowing)
                overlay._hudVisible = false;
        }
    }

    onLiveModeHudSeqChanged: {
        const seq = overlay.liveModeHudSeq;
        if (seq <= overlay._consumedHudSeq)
            return;
        overlay._consumedHudSeq = seq;
        if (!overlay.showModeSwitchHudEnabled || !overlay.liveModeHudEvent)
            return;
        if ((Date.now() - Number(overlay.liveModeHudEvent.timestamp ?? 0)) > 1500)
            return;
        overlay._hudMode = overlay.liveModeHudEvent.mode === "float" ? "float" : "scroll";
        overlay._hudWorkspaceIdx = Number(overlay.liveModeHudEvent.workspaceIdx ?? -1);
        hudFadeOutTimer.stop();
        hudHoldTimer.stop();
        overlay._hudVisible = true;
        if (overlay.animationsOff) {
            overlay._hudShowing = true;
        } else {
            overlay._hudShowing = false;
            Qt.callLater(() => {
                if (overlay._hudVisible)
                    overlay._hudShowing = true;
            });
        }
        hudHoldTimer.restart();
    }

    function _updateMaxBtnCenterX(btnItem) {
        if (!btnItem)
            return;
        const pt = btnItem.mapToItem(pillHitArea, btnItem.width / 2, 0);
        overlay._maxBtnCenterX = overlay.clampedX + overlay.leftFilletR + pt.x;
    }

    function _closeSnapPopover() {
        snapPopOpenTimer.stop();
        snapPopCloseTimer.stop();
        overlay._hoveredSnapZone = "";
        overlay.snapPopoverOpen = false;
    }

    function _onMaxBtnEntered(btnItem) {
        snapPopCloseTimer.stop();
        overlay._updateMaxBtnCenterX(btnItem);
        if (overlay.liveGeomVisible && !overlay._exiting && !overlay.snapPopoverOpen) {
            snapPopOpenTimer.restart();
        }
    }

    function _onMaxBtnExited() {
        snapPopOpenTimer.stop();
        if (overlay.snapPopoverOpen) {
            snapPopCloseTimer.restart();
        }
    }

    function _openSnapPopoverNow(btnItem) {
        snapPopOpenTimer.stop();
        snapPopCloseTimer.stop();
        overlay.hideTooltip();
        overlay._updateMaxBtnCenterX(btnItem);
        if (overlay.liveGeomVisible && !overlay._exiting) {
            overlay.snapPopoverOpen = true;
        }
    }

    onTargetWindowIdChanged: {
        const prevId = overlay._prevTargetWindowId;
        const nextId = overlay.targetWindowId;
        overlay._prevTargetWindowId = nextId;

        if (overlay.snapPopoverOpen || snapPopOpenTimer.running)
            overlay._closeSnapPopover();

        const isWsSwitch = overlay.liveTransitionSeq > overlay._consumedTransitionSeq;
        if (isWsSwitch) {
            overlay._resetFocusPop();
            overlay._settledTargetWindowId = nextId;
            overlay._focusSnapActive = false;
            focusSnapReleaseTimer.stop();
        } else if (overlay.liveGeomVisible && nextId >= 0 && prevId >= 0 && nextId !== prevId) {
            overlay._resetWorkspaceSlide();
            overlay._triggerFocusPop();
        } else {
            if (overlay.liveGeomVisible) {
                overlay._resetWorkspaceSlide();
            }
            overlay._resetFocusPop();
            overlay._settledTargetWindowId = nextId;
            overlay._focusSnapActive = false;
            focusSnapReleaseTimer.stop();
        }
        overlay._nudgeInputMask();
        overlay._wakeZen();
    }

    onLiveGeomVisibleChanged: {
        if (!overlay.liveGeomVisible) {
            overlay._closeSnapPopover();
            overlay._resetFocusPop();
        } else {
            if (overlay.liveTransitionSeq <= overlay._consumedTransitionSeq) {
                overlay._resetWorkspaceSlide();
            }
            overlay._nudgeInputMask();
        }
        overlay._wakeZen();
    }

    Timer {
        id: snapPopOpenTimer
        interval: 250
        repeat: false
        onTriggered: {
            if (overlay.liveGeomVisible && !overlay._exiting && (cMaxMouse.containsMouse || mMaxMouse.containsMouse)) {
                overlay.hideTooltip();
                overlay.snapPopoverOpen = true;
            }
        }
    }

    Timer {
        id: snapPopCloseTimer
        interval: 300
        repeat: false
        onTriggered: {
            if (!cMaxMouse.containsMouse && !mMaxMouse.containsMouse && !snapPopHover.hovered) {
                overlay._closeSnapPopover();
            }
        }
    }

    component SnapHalfButton : Rectangle {
        id: halfBtn
        property string zone: "left"
        property string label: "Left 50%"
        readonly property bool isHovered: halfMouse.containsMouse

        implicitWidth: 68
        implicitHeight: 50
        radius: Theme.cornerRadiusSmall
        color: isHovered ? Theme.withAlpha(Theme.primary, 0.2) : Theme.surfaceContainer
        border.width: isHovered ? 1.5 : 1
        border.color: isHovered ? Theme.primary : Theme.withAlpha(Theme.outlineVariant, 0.65)

        Column {
            anchors.centerIn: parent
            spacing: 3

            Rectangle {
                anchors.horizontalCenter: parent.horizontalCenter
                width: 44
                height: 24
                radius: 3
                color: Theme.surfaceContainerHigh
                border.width: 1
                border.color: halfBtn.isHovered
                    ? Theme.withAlpha(Theme.primary, 0.65)
                    : Theme.withAlpha(Theme.outlineVariant, 0.55)

                Item {
                    anchors.fill: parent
                    anchors.margins: 3

                    Rectangle {
                        x: halfBtn.zone === "right"
                            ? Math.floor(parent.width * 0.52)
                            : (halfBtn.zone === "center" ? Math.round(parent.width * 0.2) : 0)
                        y: halfBtn.zone === "center" ? Math.round(parent.height * 0.16) : 0
                        width: halfBtn.zone === "center"
                            ? Math.round(parent.width * 0.6)
                            : Math.floor(parent.width * 0.48)
                        height: halfBtn.zone === "center"
                            ? Math.round(parent.height * 0.68)
                            : parent.height
                        radius: 2
                        color: halfBtn.isHovered
                            ? Theme.withAlpha(Theme.primary, 0.55)
                            : Theme.withAlpha(Theme.surfaceVariantText, 0.35)
                        border.width: 1
                        border.color: halfBtn.isHovered
                            ? Theme.primary
                            : Theme.withAlpha(Theme.outlineVariant, 0.85)
                    }
                }
            }

            StyledText {
                anchors.horizontalCenter: parent.horizontalCenter
                text: halfBtn.label
                font.pixelSize: Theme.fontSizeSmall - 1
                font.weight: halfBtn.isHovered ? Theme.fontWeightMedium : Theme.fontWeight
                color: halfBtn.isHovered ? Theme.primary : Theme.surfaceText
            }
        }

        MouseArea {
            id: halfMouse
            anchors.fill: parent
            hoverEnabled: true
            cursorShape: Qt.PointingHandCursor
            onEntered: {
                snapPopCloseTimer.stop();
                overlay._hoveredSnapZone = halfBtn.zone;
            }
            onExited: {
                if (overlay._hoveredSnapZone === halfBtn.zone)
                    overlay._hoveredSnapZone = "";
            }
            onClicked: {
                const winId = overlay.targetWindowId;
                const z = halfBtn.zone;
                overlay._closeSnapPopover();
                if (overlay.daemon && winId >= 0)
                    overlay.daemon.snapWindow(winId, z);
            }
        }
    }

    readonly property var geom: (liveGeomVisible ? liveGeom : (_exiting ? _lastVisibleGeom : liveGeom))
    readonly property bool geomVisible: Boolean(geom && geom.visible && geom.id !== undefined)
    readonly property int liveTransitionSeq: daemon ? Number(daemon.workspaceTransitionSeq ?? (liveGeom ? (liveGeom.workspaceTransitionSeq ?? 0) : 0)) : 0
    readonly property int liveTransitionDelta: daemon ? Number(daemon.workspaceTransitionDelta ?? (liveGeom ? (liveGeom.workspaceTransitionDelta ?? 0) : 0)) : 0
    readonly property real liveTransitionScreenH: daemon ? Math.max(240, Number(daemon.workspaceTransitionScreenHeight ?? (liveGeom ? (liveGeom.workspaceTransitionScreenHeight ?? outH) : outH))) : outH
    readonly property double liveTransitionTs: daemon ? Number(daemon.workspaceTransitionTimestamp ?? (liveGeom ? (liveGeom.workspaceTransitionTimestamp ?? 0) : 0)) : 0
    readonly property var wsAnim: (daemon && daemon.wsAnimConfig) ? daemon.wsAnimConfig : ({
        type: "spring",
        dampingRatio: 1.0,
        stiffness: 1000,
        epsilon: 0.0001,
        durationMs: 250,
        curve: "ease-out-expo",
        slowdown: 1.0,
        disabled: false
    })
    readonly property bool animationsOff: Boolean(wsAnim.disabled) || (daemon && daemon.animationsDisabled) || Theme.reduceMotion

    function _evalEase(curve, t) {
        if (t <= 0)
            return 0;
        if (t >= 1)
            return 1;
        if (curve === "linear")
            return t;
        if (curve === "ease-out-quad")
            return 1 - (1 - t) * (1 - t);
        if (curve === "ease-out-cubic")
            return 1 - Math.pow(1 - t, 3);
        return 1 - Math.pow(2, -10 * t);
    }

    function _advanceSpring(dtRaw) {
        const cfg = overlay.wsAnim;
        const slowdown = Math.max(0.05, Number(cfg.slowdown ?? 1.0));
        const dt = Math.min(0.05, Math.max(0, dtRaw)) / slowdown;
        if (dt <= 0)
            return;

        if (cfg.type === "easing") {
            const durSec = Math.max(0.001, (Number(cfg.durationMs ?? 250)) / 1000.0);
            overlay._easingElapsed += dt;
            const progress = Math.min(1.0, overlay._easingElapsed / durSec);
            overlay.wsSlideY = overlay._easingStartY + (overlay.wsTargetY - overlay._easingStartY) * overlay._evalEase(String(cfg.curve || "ease-out-expo"), progress);
            if (progress >= 1.0) {
                overlay.wsSlideY = overlay.wsTargetY;
                overlay.wsVelY = 0;
                wsSpringAnim.running = false;
                if (overlay._exiting) {
                    overlay._exiting = false;
                    overlay.wsSlideY = 0;
                    overlay.wsTargetY = 0;
                }
            }
            return;
        }

        // Exact analytical damped harmonic oscillator matching Niri's Spring
        const k = Math.max(1.0, Number(cfg.stiffness ?? 1000));
        const z = Math.max(0.05, Number(cfg.dampingRatio ?? 1.0));
        const w0 = Math.sqrt(k);
        const x = overlay.wsSlideY - overlay.wsTargetY;
        const v = overlay.wsVelY;
        let nextX;
        let nextV;

        if (Math.abs(z - 1.0) < 0.001) {
            const e = Math.exp(-w0 * dt);
            const c2 = v + w0 * x;
            nextX = (x + c2 * dt) * e;
            nextV = (c2 - w0 * (x + c2 * dt)) * e;
        } else if (z < 1.0) {
            const wd = w0 * Math.sqrt(1.0 - z * z);
            const decay = Math.exp(-z * w0 * dt);
            const cosT = Math.cos(wd * dt);
            const sinT = Math.sin(wd * dt);
            const c2 = (v + z * w0 * x) / wd;
            nextX = decay * (x * cosT + c2 * sinT);
            nextV = decay * ((c2 * wd - z * w0 * x) * cosT - (x * wd + z * w0 * c2) * sinT);
        } else {
            const sq = Math.sqrt(z * z - 1.0);
            const r1 = -w0 * (z - sq);
            const r2 = -w0 * (z + sq);
            const c2 = (v - r1 * x) / (r2 - r1);
            const c1 = x - c2;
            const e1 = Math.exp(r1 * dt);
            const e2 = Math.exp(r2 * dt);
            nextX = c1 * e1 + c2 * e2;
            nextV = c1 * r1 * e1 + c2 * r2 * e2;
        }

        overlay.wsSlideY = overlay.wsTargetY + nextX;
        overlay.wsVelY = nextV;

        const clearedViewport = overlay._exiting && (
            (overlay.pillBaseY + overlay.wsSlideY + overlay.visualHeight) < (-overlay.shadowPad - 4) ||
            (overlay.pillBaseY + overlay.wsSlideY) > (overlay.outH - overlay.topBarClearance + overlay.shadowPad + 4)
        );
        const settled = Math.abs(nextX) < 0.5 && Math.abs(nextV) < 5;

        if (settled || clearedViewport) {
            overlay.wsSlideY = overlay._exiting ? 0 : overlay.wsTargetY;
            overlay.wsVelY = 0;
            overlay.wsTargetY = 0;
            wsSpringAnim.running = false;
            if (overlay._exiting) {
                overlay._exiting = false;
            } else {
                overlay._nudgeInputMask();
            }
        }
    }

    function _consumeWorkspaceTransition() {
        const seq = overlay.liveTransitionSeq;
        if (seq <= overlay._consumedTransitionSeq)
            return;
        const ageMs = Date.now() - overlay.liveTransitionTs;
        const delta = overlay.liveTransitionDelta;
        const travelH = overlay.liveTransitionScreenH;

        if (ageMs > 350 || delta === 0 || overlay.animationsOff) {
            overlay._consumedTransitionSeq = seq;
            wsSpringAnim.running = false;
            overlay.wsSlideY = 0;
            overlay.wsVelY = 0;
            overlay.wsTargetY = 0;
            if (!overlay.liveGeomVisible) {
                overlay._exiting = false;
            }
            return;
        }

        overlay._consumedTransitionSeq = seq;
        pillTooltip.hide();
        overlay._resetFocusPop();
        const midFlight = wsSpringAnim.running;

        if (overlay.liveGeomVisible) {
            // Preserve momentum on rapid multi-workspace jumps while snapping horizontal x immediately
            overlay._exiting = false;
            overlay._snapPosition = true;
            overlay.wsTargetY = 0;
            overlay.wsSlideY = (midFlight ? overlay.wsSlideY : 0) + delta * travelH;
            if (!midFlight)
                overlay.wsVelY = 0;
            overlay._easingStartY = overlay.wsSlideY;
            overlay._easingElapsed = 0;
            wsSpringAnim.running = true;
            Qt.callLater(() => {
                overlay._snapPosition = false;
            });
        } else if (overlay._lastVisibleGeom) {
            // Slide outgoing pill cleanly off-screen at solid opacity=1.0
            overlay._exiting = true;
            overlay._snapPosition = true;
            if (!midFlight) {
                overlay.wsSlideY = 0;
                overlay.wsVelY = 0;
            }
            overlay.wsTargetY = -delta * travelH;
            overlay._easingStartY = overlay.wsSlideY;
            overlay._easingElapsed = 0;
            wsSpringAnim.running = true;
            Qt.callLater(() => {
                overlay._snapPosition = false;
            });
        }
    }

    onLiveGeomChanged: {
        if (overlay.liveGeomVisible) {
            overlay._lastVisibleGeom = overlay.liveGeom;
            if (overlay.liveTransitionSeq > overlay._consumedTransitionSeq) {
                overlay._consumeWorkspaceTransition();
            } else if (overlay._exiting || wsSpringAnim.running || overlay.wsSlideY !== 0) {
                overlay._resetWorkspaceSlide();
                overlay._nudgeInputMask();
            }
        } else {
            if (overlay.liveTransitionSeq > overlay._consumedTransitionSeq) {
                overlay._consumeWorkspaceTransition();
            } else if (!overlay._exiting) {
                overlay._resetWorkspaceSlide();
            }
        }
    }

    onLiveTransitionSeqChanged: {
        overlay._wakeZen();
        if (overlay.liveTransitionSeq > overlay._consumedTransitionSeq) {
            overlay._closeSnapPopover();
            overlay._consumeWorkspaceTransition();
        }
    }

    FrameAnimation {
        id: wsSpringAnim
        running: false
        onTriggered: overlay._advanceSpring(frameTime)
    }
    readonly property string styleMode: daemon ? (daemon.floatingPillStyle || "sticky-tab") : "sticky-tab"
    readonly property string rawColorMode: daemon ? (daemon.floatingPillColorMode || "outline") : "outline"
    readonly property bool isStickyTab: styleMode !== "floating-pill"
    readonly property bool isFloatingPill: styleMode === "floating-pill"
    readonly property bool isMacosStyle: daemon ? (daemon.windowStylePreset === "macos") : false
    readonly property string positionMode: daemon ? (daemon.floatingPillPosition || "top-right") : "top-right"
    readonly property int yOffset: daemon ? Number(daemon.floatingPillYOffset ?? 0) : 0
    readonly property bool idleFadeEnabled: daemon ? Boolean(daemon.floatingPillIdleFade) : false
    readonly property real topBarClearance: daemon ? Math.max(0, Number(daemon.topBarClearance ?? 0)) : 0
    readonly property bool isInteractiveResizing: daemon ? Boolean(daemon.isInteractiveResizing) : false

    onIsInteractiveResizingChanged: {
        if (overlay.isInteractiveResizing) {
            overlay._closeSnapPopover();
        } else {
            overlay._nudgeInputMask();
        }
    }
    readonly property var safeArea: (daemon && daemon.safeArea) ? daemon.safeArea : ({ insetTop: topBarClearance, insetBottom: 0, insetLeft: 0, insetRight: 0 })
    readonly property real safeInsetTop: Math.max(0, Number(safeArea.insetTop ?? topBarClearance))
    readonly property real safeInsetBottom: Math.max(0, Number(safeArea.insetBottom ?? 0))
    readonly property real safeInsetLeft: Math.max(0, Number(safeArea.insetLeft ?? 0))
    readonly property real safeInsetRight: Math.max(0, Number(safeArea.insetRight ?? 0))

    readonly property int targetWindowId: geomVisible ? Number(geom.id) : -1
    readonly property bool targetIsMaximized: Boolean(geomVisible && geom.isMaximized)
    readonly property bool targetIsInvertedTab: Boolean(geomVisible && (geom.isInvertedTab || targetIsMaximized))

    // Auto-detected live Niri border & corner metrics from SuiteDaemon
    readonly property string borderMode: geomVisible ? String(geom.detectedBorderMode || "none") : "none"
    readonly property int rw: geomVisible ? Math.max(0, Math.round(Number(geom.detectedBorderWidth ?? 0))) : 0
    readonly property int cr: geomVisible ? Math.max(0, Math.round(Number(geom.detectedCornerRadius ?? 0))) : 0
    readonly property bool isBordered: rw > 0 && borderMode !== "none"

    // Graceful fallback: borderless windows don't get a solid accent block on "border" mode
    readonly property string colorMode: (rawColorMode === "border" && !isBordered) ? "surface" : rawColorMode
    readonly property bool isOutlineColorMode: colorMode === "outline"
    readonly property bool isBorderColorMode: colorMode === "border"
    readonly property bool isTintedColorMode: colorMode === "tinted"

    // Exact outer top edge of the window's border/focus-ring
    readonly property real winX: geomVisible ? (Number(geom.x) || 0) : 0
    readonly property real winY: geomVisible ? (Number(geom.y) || 0) : 0
    readonly property real winW: geomVisible ? (Number(geom.width) || 0) : 0
    readonly property real winH: geomVisible ? (Number(geom.height) || 0) : 0
    readonly property real tileY: geomVisible ? (Number(geom.tileY ?? geom.y) || 0) : 0
    readonly property real outerTop: (borderMode === "focus-ring") ? (winY - rw) : (borderMode === "border" ? tileY : winY)

    readonly property int pillH: isFloatingPill ? 28 : 26
    readonly property int tabRadius: 10
    readonly property int shadowPad: isFloatingPill && Theme.elevationEnabled ? 12 : 0
    readonly property int attachNudge: Math.max(-4, Math.min(4, yOffset))

    readonly property real rawY: {
        if (!geomVisible)
            return 0;
        if (isFloatingPill)
            return outerTop - pillH - 6 + yOffset;
        return outerTop - pillH + attachNudge;
    }

    readonly property real minY: overlay.topBarClearance > 0 ? overlay.topBarClearance + 1 : 0
    readonly property bool clampedAtTopBar: geomVisible && rawY < minY
    readonly property bool isInvertedDropTab: !isFloatingPill && geomVisible && targetIsInvertedTab && outerTop <= (overlay.topBarClearance + 4)

    // Independent concave shoulder fillets (5-6px radius) clamped cleanly inside the window's flat top edge
    readonly property int baseFilletR: (isStickyTab && isBordered && (isInvertedDropTab || !clampedAtTopBar))
        ? Math.min(6, Math.max(5, rw + 3))
        : 0

    // Exact border-continuation height: pillH + rw when bordered & upright (nothing dips into window interior)
    readonly property int borderExtendH: (isStickyTab && isBordered && !isInvertedDropTab) ? rw : 0
    readonly property real bodyWidth: controlsRow.implicitWidth + Theme.spacingS * 2
    readonly property real visualHeight: pillH + borderExtendH

    readonly property var targetScreen: {
        const screens = Quickshell.screens;
        if (!screens || screens.length === 0)
            return null;
        if (geom && geom.output) {
            for (let i = 0; i < screens.length; i++) {
                if (screens[i].name === geom.output)
                    return screens[i];
            }
        }
        return screens[0];
    }

    readonly property real outW: (geom && geom.outputWidth > 0) ? Number(geom.outputWidth) : (targetScreen ? targetScreen.width : 1920)
    readonly property real outH: (geom && geom.outputHeight > 0) ? Number(geom.outputHeight) : (targetScreen ? targetScreen.height : 1080)

    // Inset clear of the window's rounded corners and top-right resize handle even on narrow windows
    readonly property real rawEdgeInset: isFloatingPill ? 10 : Math.max(12, cr + 6)
    readonly property real effectiveCornerInset: rawEdgeInset + baseFilletR
    readonly property real minCornerClear: 10
    readonly property real edgeInset: winW >= (bodyWidth + minCornerClear)
        ? Math.max(minCornerClear, Math.min(effectiveCornerInset, Math.max(minCornerClear, (winW - bodyWidth) / 2)))
        : Math.max(0, (winW - bodyWidth) / 2)

    readonly property real rawBodyLeft: {
        if (!geomVisible)
            return 0;
        if (positionMode === "top-left")
            return winX + edgeInset;
        if (positionMode === "top-center")
            return winX + (winW - bodyWidth) / 2;
        return winX + winW - bodyWidth - edgeInset;
    }
    readonly property real clampedBodyLeft: Math.round(Math.max(0, Math.min(Math.max(0, outW - bodyWidth), rawBodyLeft)))

    readonly property real flatTopLeft: winX + (targetIsMaximized ? 0 : cr)
    readonly property real flatTopRight: winX + winW - (targetIsMaximized ? 0 : cr)
    readonly property real _leftFilletSpace: Math.min(clampedBodyLeft - flatTopLeft, clampedBodyLeft)
    readonly property real _rightFilletSpace: Math.min(flatTopRight - (clampedBodyLeft + bodyWidth), outW - (clampedBodyLeft + bodyWidth))
    readonly property int leftFilletR: (baseFilletR > 0 && _leftFilletSpace >= 3)
        ? Math.min(baseFilletR, Math.floor(_leftFilletSpace))
        : 0
    readonly property int rightFilletR: (baseFilletR > 0 && _rightFilletSpace >= 3)
        ? Math.min(baseFilletR, Math.floor(_rightFilletSpace))
        : 0
    readonly property real visualWidth: bodyWidth + leftFilletR + rightFilletR

    readonly property real clampedX: Math.round(Math.max(0, Math.min(Math.max(0, outW - visualWidth), clampedBodyLeft - leftFilletR)))
    readonly property real clampedY: isInvertedDropTab
        ? Math.round(overlay.topBarClearance)
        : Math.round(Math.max(minY, Math.min(Math.max(minY, outH - pillH - 4), rawY)))

    readonly property color fillCol: {
        if (isOutlineColorMode)
            return isFloatingPill ? Theme.withAlpha(Theme.surfaceContainer, 0.96) : Theme.surfaceContainer;
        if (isBorderColorMode)
            return isFloatingPill ? Theme.withAlpha(Theme.primary, 0.96) : Theme.primary;
        if (isTintedColorMode)
            return Qt.tint(Theme.surfaceContainerHigh, Theme.withAlpha(Theme.primary, isFloatingPill ? 0.16 : 0.14));
        return isFloatingPill ? Theme.withAlpha(Theme.surfaceContainerHigh, 0.94) : Theme.surfaceContainerHigh;
    }
    readonly property color strokeCol: {
        if (isOutlineColorMode || isBorderColorMode || isTintedColorMode)
            return isBordered ? Theme.primary : Theme.withAlpha(Theme.primary, 0.9);
        return Theme.withAlpha(Theme.outlineVariant, isFloatingPill ? 0.85 : 0.92);
    }
    readonly property real strokeWidthPx: isOutlineColorMode
        ? Math.max(1, rw > 0 ? rw : 2)
        : (isBordered ? Math.max(1, rw) : 1)

    // Specular glass sheen & crisp 1px inner rim highlight (verified Theme.* tokens only)
    readonly property color glassSheenCol: {
        if (isBorderColorMode)
            return Theme.blend(fillCol, Theme.contrastLight, accentLuminance > 0.5 ? 0.18 : 0.13);
        if (Theme.lightSurfaces)
            return Theme.blend(fillCol, Theme.surfaceBright, 0.72);
        return Theme.blend(fillCol, Theme.surfaceContainerHighest, 0.55);
    }
    readonly property color rimHighlightCol: {
        if (isBorderColorMode)
            return Theme.withAlpha(Theme.contrastLight, accentLuminance > 0.5 ? 0.28 : 0.22);
        if (Theme.lightSurfaces)
            return Theme.withAlpha(Theme.contrastLight, 0.58);
        return Theme.withAlpha(Theme.onSurface, 0.14);
    }
    readonly property color popoverGlassTopCol: Theme.lightSurfaces
        ? Theme.blend(Theme.surfaceContainerHigh, Theme.surfaceBright, 0.72)
        : Theme.blend(Theme.surfaceContainerHigh, Theme.surfaceContainerHighest, 0.62)
    readonly property color popoverRimCol: Theme.lightSurfaces
        ? Theme.withAlpha(Theme.contrastLight, 0.56)
        : Theme.withAlpha(Theme.onSurface, 0.13)

    // Relative luminance guarantees crisp black or white icons on any Matugen/wallpaper accent
    readonly property real accentLuminance: 0.2126 * Theme.primary.r + 0.7152 * Theme.primary.g + 0.0722 * Theme.primary.b
    readonly property color fgCol: isBorderColorMode
        ? (accentLuminance > 0.5 ? Theme.contrastDark : Theme.contrastLight)
        : Theme.widgetIconColor
    readonly property color btnHoverCol: isBorderColorMode
        ? Theme.withAlpha(fgCol, 0.18)
        : Theme.withAlpha(Theme.primary, 0.18)
    readonly property color btnHoverIconCol: isBorderColorMode ? fgCol : Theme.primary
    readonly property color closeHoverCol: isBorderColorMode ? Theme.error : Theme.withAlpha(Theme.error, 0.22)
    readonly property color closeHoverIconCol: isBorderColorMode ? Theme.onError : Theme.error

    function showTooltipFor(targetItem, text) {
        if (!targetItem || !text || !overlay.targetScreen)
            return;
        const pt = targetItem.mapToItem(pillHitArea, targetItem.width / 2, 0);
        const screenX = overlay.clampedX + overlay.leftFilletR + pt.x;
        const screenY = overlay.clampedY + overlay.pillH + Theme.spacingXS;
        pillTooltip.show(text, screenX, screenY, overlay.targetScreen, false, false);
    }

    function hideTooltip() {
        pillTooltip.hide();
    }

    DTooltip {
        id: pillTooltip
    }

    // 1. Click-through live snap preview ghost (maps ONLY while hovering a popover button)
    PanelWindow {
        id: snapPreviewWindow
        screen: overlay.targetScreen
        color: "transparent"
        visible: (overlay.previewVisible || previewBox.opacity > 0.01) && overlay.targetScreen !== null

        WlrLayershell.namespace: "dms:niri-suite-snap-preview"
        WlrLayershell.layer: WlrLayer.Top
        WlrLayershell.exclusiveZone: -1
        WlrLayershell.exclusionMode: ExclusionMode.Ignore
        WlrLayershell.keyboardFocus: WlrKeyboardFocus.None

        mask: Region {}

        anchors {
            top: true
            bottom: true
            left: true
            right: true
        }

        property real targetX: overlay.previewVisible ? Number(overlay.activePreviewRect.x) : 0
        property real targetY: overlay.previewVisible ? Number(overlay.activePreviewRect.y) : 0
        property real targetW: overlay.previewVisible ? Number(overlay.activePreviewRect.width) : 0
        property real targetH: overlay.previewVisible ? Number(overlay.activePreviewRect.height) : 0
        property real targetR: overlay.previewVisible ? Math.max(0, Number(overlay.activePreviewRect.radius ?? 0)) : 0

        Rectangle {
            id: previewBox
            x: snapPreviewWindow.targetX
            y: snapPreviewWindow.targetY
            width: snapPreviewWindow.targetW
            height: snapPreviewWindow.targetH
            radius: snapPreviewWindow.targetR
            color: Theme.withAlpha(Theme.primary, 0.14)
            border.width: 2
            border.color: Theme.withAlpha(Theme.primary, 0.85)
            opacity: overlay.previewVisible ? 1.0 : 0.0
            scale: overlay.previewVisible ? 1.0 : 0.985

            Behavior on x {
                enabled: overlay.previewVisible && previewBox.opacity > 0.05 && !overlay.animationsOff
                NumberAnimation { duration: overlay.animationsOff ? 0 : 140; easing.type: Easing.OutCubic }
            }
            Behavior on y {
                enabled: overlay.previewVisible && previewBox.opacity > 0.05 && !overlay.animationsOff
                NumberAnimation { duration: overlay.animationsOff ? 0 : 140; easing.type: Easing.OutCubic }
            }
            Behavior on width {
                enabled: overlay.previewVisible && previewBox.opacity > 0.05 && !overlay.animationsOff
                NumberAnimation { duration: overlay.animationsOff ? 0 : 140; easing.type: Easing.OutCubic }
            }
            Behavior on height {
                enabled: overlay.previewVisible && previewBox.opacity > 0.05 && !overlay.animationsOff
                NumberAnimation { duration: overlay.animationsOff ? 0 : 140; easing.type: Easing.OutCubic }
            }
            Behavior on radius {
                enabled: overlay.previewVisible && previewBox.opacity > 0.05 && !overlay.animationsOff
                NumberAnimation { duration: overlay.animationsOff ? 0 : 140; easing.type: Easing.OutCubic }
            }
            Behavior on opacity {
                enabled: !overlay.animationsOff
                NumberAnimation { duration: overlay.animationsOff ? 0 : 120; easing.type: Easing.OutCubic }
            }
            Behavior on scale {
                enabled: !overlay.animationsOff
                NumberAnimation { duration: overlay.animationsOff ? 0 : 120; easing.type: Easing.OutCubic }
            }
        }
    }

    // 2. Click-through Mode-Switch HUD (maps ONLY during brief mode switch toast)
    PanelWindow {
        id: modeHudWindow
        screen: overlay.targetScreen
        color: "transparent"
        visible: (overlay._hudVisible || hudCard.opacity > 0.01) && overlay.targetScreen !== null

        WlrLayershell.namespace: "dms:niri-suite-hud"
        WlrLayershell.layer: WlrLayer.Overlay
        WlrLayershell.exclusiveZone: -1
        WlrLayershell.exclusionMode: ExclusionMode.Ignore
        WlrLayershell.keyboardFocus: WlrKeyboardFocus.None

        mask: Region {}

        anchors {
            top: true
        }

        readonly property int shadowPad: Theme.elevationEnabled ? 12 : 0
        margins.top: overlay.topBarClearance + 14 - shadowPad
        implicitWidth: hudRow.implicitWidth + Theme.spacingM * 2 + shadowPad * 2
        implicitHeight: hudRow.implicitHeight + Theme.spacingS * 2 + 12 + shadowPad * 2

        Item {
            id: hudCard
            x: modeHudWindow.shadowPad
            y: modeHudWindow.shadowPad + (overlay._hudShowing ? 0 : -6)
            width: hudRow.implicitWidth + Theme.spacingM * 2
            height: hudRow.implicitHeight + Theme.spacingS * 2
            opacity: overlay._hudShowing ? 1.0 : 0.0

            Behavior on y {
                enabled: !overlay.animationsOff
                NumberAnimation {
                    duration: overlay.animationsOff ? 0 : (overlay._hudShowing ? 150 : 200)
                    easing.type: overlay._hudShowing ? Easing.OutCubic : Easing.InCubic
                }
            }

            Behavior on opacity {
                enabled: !overlay.animationsOff
                NumberAnimation {
                    duration: overlay.animationsOff ? 0 : (overlay._hudShowing ? 150 : 200)
                    easing.type: overlay._hudShowing ? Easing.OutCubic : Easing.InCubic
                }
            }

            ElevationShadow {
                anchors.fill: parent
                level: Theme.elevationLevel3
                targetColor: Theme.surfaceContainerHigh
                targetRadius: height / 2
                borderColor: Theme.outlineVariant
                borderWidth: 1
                shadowEnabled: Theme.elevationEnabled
                shadowOpacity: hudCard.opacity
            }

            Row {
                id: hudRow
                anchors.centerIn: parent
                spacing: Theme.spacingS

                Rectangle {
                    width: 24
                    height: 24
                    radius: height / 2
                    color: Theme.withAlpha(Theme.primary, 0.18)
                    anchors.verticalCenter: parent.verticalCenter

                    DIcon {
                        anchors.centerIn: parent
                        name: overlay._hudMode === "float" ? "picture_in_picture_alt" : "view_column"
                        size: 14
                        color: Theme.primary
                    }
                }

                StyledText {
                    text: overlay._hudMode === "float" ? "Float Mode" : "Scroll Mode"
                    font.pixelSize: Theme.fontSizeMedium
                    font.weight: Theme.fontWeightMedium
                    color: Theme.surfaceText
                    anchors.verticalCenter: parent.verticalCenter
                }

                Rectangle {
                    visible: overlay.daemon && (overlay.daemon.modeScope === "global" || overlay._hudWorkspaceIdx > 0)
                    radius: height / 2
                    color: Theme.surfaceContainer
                    border.width: 1
                    border.color: Theme.withAlpha(Theme.outlineVariant, 0.65)
                    implicitWidth: hudBadgeText.implicitWidth + Theme.spacingS * 1.4
                    implicitHeight: hudBadgeText.implicitHeight + Theme.spacingXXS * 1.5
                    anchors.verticalCenter: parent.verticalCenter

                    StyledText {
                        id: hudBadgeText
                        anchors.centerIn: parent
                        text: (overlay.daemon && overlay.daemon.modeScope === "global")
                            ? "Global"
                            : ("WS " + overlay._hudWorkspaceIdx)
                        font.pixelSize: Theme.fontSizeSmall - 1
                        color: Theme.surfaceVariantText
                    }
                }
            }
        }
    }

    // 3. Click-through Minimize & Restore Shader-Matched FX (strictly unmapped at rest)
    PanelWindow {
        id: stashFxWindow
        screen: overlay.stashTargetScreen
        color: "transparent"
        visible: (overlay._stashFxActive || overlay._stashFxCapturing) && overlay.stashTargetScreen !== null

        WlrLayershell.namespace: "dms:niri-suite-stash-fx"
        WlrLayershell.layer: WlrLayer.Overlay
        WlrLayershell.exclusiveZone: -1
        WlrLayershell.exclusionMode: ExclusionMode.Ignore
        WlrLayershell.keyboardFocus: WlrKeyboardFocus.None

        mask: Region {}

        anchors {
            top: true
            bottom: true
            left: true
            right: true
        }

        readonly property real p: overlay._stashFxProgress
        readonly property real eOut: overlay._stashEaseOut
        readonly property real eInOut: overlay._stashEaseInOut
        readonly property bool isGenie: overlay._stashFxStyle === "genie"
        readonly property bool isShaderStyle: overlay._stashFxStyle === "shader"
        readonly property bool isDockRise: overlay._stashFxStyle === "dock-rise"
        readonly property bool isMin: overlay._stashFxDirection === "minimize"
        readonly property bool isRes: overlay._stashFxDirection === "restore"
        readonly property string preset: overlay._stashFxPreset
        readonly property bool isGroupGlow: preset === "ember"
        readonly property bool isPrismOrOff: preset === "prism" || preset === "off" || (preset !== "ember" && preset !== "crt" && preset !== "portal" && preset !== "glitch" && preset !== "laser" && preset !== "lens" && preset !== "vortex" && preset !== "warp")

        // Real output capture via zwlr_screencopy_manager_v1 (FULL opacity: 1.0! hideSource on genieCropGrabber keeps it invisible to eye)
        ScreencopyView {
            id: outputCapture
            anchors.fill: parent
            visible: overlay._stashFxCapturing || overlay._stashUseLiveOutput
            opacity: 1.0
            captureSource: null
            live: false
            paintCursor: false

            onHasContentChanged: {
                if (hasContent && overlay._stashFxCapturing) {
                    overlay._stashCaptureReady = true;
                    overlay._stashUseLiveOutput = true;
                    overlay._stashGrabbing = true;
                    overlay.lastCaptureSucceeded = true;
                    overlay._stashFxCapturing = false;
                    stashFxCaptureTimer.stop();
                    if (overlay.daemon)
                        overlay.daemon.notifyStashFxReady(overlay._stashFxSeq);
                    if (overlay._stashFxActive) {
                        stashFxFrameAnim.running = true;
                        genieGrabDelayTimer.restart();
                    }
                }
            }
        }

        // Clamped logical crop coordinates on outputCapture
        readonly property real cropX: Math.max(0, Math.min(Math.max(0, overlay._stashOutW - 2), overlay._stashFxX))
        readonly property real cropY: Math.max(0, Math.min(Math.max(0, overlay._stashOutH - 2), overlay._stashFxY))
        readonly property real cropW: Math.max(2, Math.min(overlay._stashOutW - cropX, overlay._stashFxW))
        readonly property real cropH: Math.max(2, Math.min(overlay._stashOutH - cropY, overlay._stashFxH))

        // Full-opacity crop ShaderEffectSource inside a 1x1 clip host (keeps BOTH outputCapture
        // and genieCropGrabber inside the viewport at FULL opacity: 1.0, completely hidden from eye!)
        Item {
            x: 0
            y: 0
            width: 1
            height: 1
            clip: true
            opacity: 1.0
            visible: overlay._stashUseLiveOutput && !overlay._stashFxCapturing

            ShaderEffectSource {
                id: genieCropGrabber
                x: 0
                y: 0
                width: stashFxWindow.cropW
                height: stashFxWindow.cropH
                opacity: 1.0
                sourceItem: overlay._stashUseLiveOutput ? outputCapture : null
                sourceRect: Qt.rect(stashFxWindow.cropX, stashFxWindow.cropY, stashFxWindow.cropW, stashFxWindow.cropH)
                live: overlay._stashGrabbing
                smooth: true
                mipmap: true
                hideSource: true
            }
        }

        // Full-opacity cached snapshot Image inside a 1x1 clip host for Reverse Dock Genie on Restore
        Item {
            x: 0
            y: 0
            width: 1
            height: 1
            clip: true
            opacity: 1.0
            visible: overlay._stashUseRestoreImage && overlay._restoreSnapUrl !== ""

            Image {
                id: restoreSnapImg
                x: 0
                y: 0
                width: Math.max(1, overlay._stashFxW)
                height: Math.max(1, overlay._stashFxH)
                opacity: 1.0
                source: overlay._restoreSnapUrl
                cache: false
                asynchronous: false
                smooth: true
                mipmap: true
                fillMode: Image.Stretch
            }
        }

        // --- TRUE 64-SLICE CUBIC S-CURVE DOCK GENIE + VECTOR SHAPE MASK (100% antialiased, opacity locked at 1.0!) ---
        Item {
            id: genieClipHost
            visible: !overlay._stashFxCapturing && overlay._stashFxActive && stashFxWindow.isGenie
            clip: true

            readonly property string edge: overlay._stashDockEdge
            readonly property bool isHorizDock: edge === "bottom" || edge === "top"
            readonly property bool isBottom: edge === "bottom"
            readonly property bool isTop: edge === "top"
            readonly property bool isLeft: edge === "left"
            readonly property bool isRight: edge === "right"
            readonly property real dockX: overlay._stashDockTargetX
            readonly property real dockY: overlay._stashDockTargetY
            readonly property real mouthHalf: overlay._stashDockMouthHalfW
            readonly property real u: overlay._geniePhaseU
            readonly property real v: overlay._geniePhaseV
            readonly property bool hasPixels: (overlay._stashUseLiveOutput && outputCapture.hasContent)
                || (overlay._stashUseRestoreImage && restoreSnapImg.status === Image.Ready && restoreSnapImg.implicitWidth > 0 && restoreSnapImg.implicitHeight > 0)

            x: isLeft ? dockX : 0
            y: isTop ? dockY : 0
            width: isLeft ? Math.max(0, overlay._stashOutW - dockX) : (isRight ? Math.max(0, dockX) : overlay._stashOutW)
            height: isTop ? Math.max(0, overlay._stashOutH - dockY) : (isBottom ? Math.max(0, dockY) : overlay._stashOutH)

            // Offset converts full-output coordinates into genieClipHost's clipped coordinate space
            readonly property real offsetX: x
            readonly property real offsetY: y

            // Precomputed axis metrics for horizontal docks (bottom / top)
            readonly property real hFar: isBottom ? overlay._stashFxY : (overlay._stashFxY + overlay._stashFxH)
            readonly property real hNear: isBottom ? (overlay._stashFxY + overlay._stashFxH) : overlay._stashFxY
            readonly property real hDir: isBottom ? 1.0 : -1.0
            readonly property real hSpan: Math.max(40.0, Math.abs(dockY - hFar))
            readonly property real hCurNear: hNear + (dockY - hNear) * u
            readonly property real hP1Top: Math.min(hFar, hCurNear)
            readonly property real hP1Bot: Math.max(hFar, hCurNear)
            readonly property real hCurLen: Math.max(24.0, hSpan * (1.0 - 0.32 * v))
            readonly property real hP2Far: hFar + (dockY - hFar) * v
            readonly property real hP2Near: hP2Far + hDir * hCurLen
            readonly property real hTopEdge: v > 0.0 ? Math.min(hP2Far, hP2Near) : hP1Top
            readonly property real hBotEdge: v > 0.0 ? Math.max(hP2Far, hP2Near) : hP1Bot

            // Precomputed axis metrics for vertical docks (left / right)
            readonly property real vFar: isRight ? overlay._stashFxX : (overlay._stashFxX + overlay._stashFxW)
            readonly property real vNear: isRight ? (overlay._stashFxX + overlay._stashFxW) : overlay._stashFxX
            readonly property real vDir: isRight ? 1.0 : -1.0
            readonly property real vSpan: Math.max(40.0, Math.abs(dockX - vFar))
            readonly property real vCurNear: vNear + (dockX - vNear) * u
            readonly property real vP1Left: Math.min(vFar, vCurNear)
            readonly property real vP1Right: Math.max(vFar, vCurNear)
            readonly property real vCurLen: Math.max(24.0, vSpan * (1.0 - 0.32 * v))
            readonly property real vP2Far: vFar + (dockX - vFar) * v
            readonly property real vP2Near: vP2Far + vDir * vCurLen
            readonly property real vLeftEdge: v > 0.0 ? Math.min(vP2Far, vP2Near) : vP1Left
            readonly property real vRightEdge: v > 0.0 ? Math.max(vP2Far, vP2Near) : vP1Right

            // Exact smoothstep SVG path for both vector MultiEffect mask & fallback glass border
            readonly property string funnelPathSvg: {
                if (!genieClipHost.visible)
                    return "";
                const steps = 40;
                const wx = overlay._stashFxX;
                const wy = overlay._stashFxY;
                const ww = overlay._stashFxW;
                const wh = overlay._stashFxH;
                const ox = genieClipHost.offsetX;
                const oy = genieClipHost.offsetY;
                const uu = genieClipHost.u;
                const mh = genieClipHost.mouthHalf;
                if (genieClipHost.isHorizDock) {
                    const y0 = genieClipHost.hTopEdge;
                    const y1 = genieClipHost.hBotEdge;
                    const farY = genieClipHost.hFar;
                    const sp = genieClipHost.hSpan;
                    const dx = genieClipHost.dockX;
                    let path = "";
                    // Down the right rail
                    for (let i = 0; i <= steps; i++) {
                        const y = y0 + (i / steps) * (y1 - y0);
                        const t = Math.max(0.0, Math.min(1.0, Math.abs(y - farY) / sp));
                        const s = t * t * (3.0 - 2.0 * t);
                        const rr = (wx + ww) + ((dx + mh) - (wx + ww)) * s;
                        const px = (wx + ww) + (rr - (wx + ww)) * uu - ox;
                        const py = y - oy;
                        path += (i === 0 ? "M " : " L ") + px.toFixed(2) + " " + py.toFixed(2);
                    }
                    // Up the left rail
                    for (let i = steps; i >= 0; i--) {
                        const y = y0 + (i / steps) * (y1 - y0);
                        const t = Math.max(0.0, Math.min(1.0, Math.abs(y - farY) / sp));
                        const s = t * t * (3.0 - 2.0 * t);
                        const lr = wx + ((dx - mh) - wx) * s;
                        const px = wx + (lr - wx) * uu - ox;
                        const py = y - oy;
                        path += " L " + px.toFixed(2) + " " + py.toFixed(2);
                    }
                    return path + " Z";
                }
                const x0 = genieClipHost.vLeftEdge;
                const x1 = genieClipHost.vRightEdge;
                const farX = genieClipHost.vFar;
                const sp = genieClipHost.vSpan;
                const dy = genieClipHost.dockY;
                let path = "";
                for (let i = 0; i <= steps; i++) {
                    const x = x0 + (i / steps) * (x1 - x0);
                    const t = Math.max(0.0, Math.min(1.0, Math.abs(x - farX) / sp));
                    const s = t * t * (3.0 - 2.0 * t);
                    const br = (wy + wh) + ((dy + mh) - (wy + wh)) * s;
                    const py = (wy + wh) + (br - (wy + wh)) * uu - oy;
                    const px = x - ox;
                    path += (i === 0 ? "M " : " L ") + px.toFixed(2) + " " + py.toFixed(2);
                }
                for (let i = steps; i >= 0; i--) {
                    const x = x0 + (i / steps) * (x1 - x0);
                    const t = Math.max(0.0, Math.min(1.0, Math.abs(x - farX) / sp));
                    const s = t * t * (3.0 - 2.0 * t);
                    const tr = wy + ((dy - mh) - wy) * s;
                    const py = wy + (tr - wy) * uu - oy;
                    const px = x - ox;
                    path += " L " + px.toFixed(2) + " " + py.toFixed(2);
                }
                return path + " Z";
            }

            // Kept outside genieSliceSheet so the mask layer never re-dirties the source layer
            Item {
                id: genieFunnelMask
                anchors.fill: parent
                visible: false
                layer.enabled: genieClipHost.visible
                layer.smooth: true
                layer.samples: 4

                Shape {
                    anchors.fill: parent
                    antialiasing: true
                    ShapePath {
                        strokeWidth: 0
                        strokeColor: "transparent"
                        fillColor: "white"
                        PathSvg { path: genieClipHost.funnelPathSvg }
                    }
                }
            }

            // 64 horizontal/vertical GPU slices padded slightly past the rails; MultiEffect trims them razor-sharp
            Item {
                id: genieSliceSheet
                anchors.fill: parent
                layer.enabled: genieClipHost.visible
                layer.smooth: true
                layer.effect: MultiEffect {
                    maskEnabled: true
                    maskSource: genieFunnelMask
                    maskThresholdMin: 0.5
                    maskSpreadAtMin: 1
                }

                Repeater {
                    model: 64

                    Item {
                        id: genieSlice
                        required property int index

                        readonly property real f0: index / 64.0
                        readonly property real f1: (index + 1) / 64.0

                        // Horizontal dock slice geometry (bottom / top)
                        readonly property real hS0: genieClipHost.hTopEdge + f0 * (genieClipHost.hBotEdge - genieClipHost.hTopEdge)
                        readonly property real hS1: genieClipHost.hTopEdge + f1 * (genieClipHost.hBotEdge - genieClipHost.hTopEdge)
                        readonly property real hMid: (hS0 + hS1) * 0.5
                        readonly property real hTRail: Math.max(0.0, Math.min(1.0, Math.abs(hMid - genieClipHost.hFar) / genieClipHost.hSpan))
                        readonly property real hSmooth: hTRail * hTRail * (3.0 - 2.0 * hTRail)
                        readonly property real hLeftR: overlay._stashFxX + ((genieClipHost.dockX - genieClipHost.mouthHalf) - overlay._stashFxX) * hSmooth
                        readonly property real hRightR: (overlay._stashFxX + overlay._stashFxW) + ((genieClipHost.dockX + genieClipHost.mouthHalf) - (overlay._stashFxX + overlay._stashFxW)) * hSmooth
                        readonly property real hX: overlay._stashFxX + (hLeftR - overlay._stashFxX) * genieClipHost.u
                        readonly property real hR: (overlay._stashFxX + overlay._stashFxW) + (hRightR - (overlay._stashFxX + overlay._stashFxW)) * genieClipHost.u

                        // Vertical dock slice geometry (left / right)
                        readonly property real vS0: genieClipHost.vLeftEdge + f0 * (genieClipHost.vRightEdge - genieClipHost.vLeftEdge)
                        readonly property real vS1: genieClipHost.vLeftEdge + f1 * (genieClipHost.vRightEdge - genieClipHost.vLeftEdge)
                        readonly property real vMid: (vS0 + vS1) * 0.5
                        readonly property real vTRail: Math.max(0.0, Math.min(1.0, Math.abs(vMid - genieClipHost.vFar) / genieClipHost.vSpan))
                        readonly property real vSmooth: vTRail * vTRail * (3.0 - 2.0 * vTRail)
                        readonly property real vTopR: overlay._stashFxY + ((genieClipHost.dockY - genieClipHost.mouthHalf) - overlay._stashFxY) * vSmooth
                        readonly property real vBotR: (overlay._stashFxY + overlay._stashFxH) + ((genieClipHost.dockY + genieClipHost.mouthHalf) - (overlay._stashFxY + overlay._stashFxH)) * vSmooth
                        readonly property real vY: overlay._stashFxY + (vTopR - overlay._stashFxY) * genieClipHost.u
                        readonly property real vB: (overlay._stashFxY + overlay._stashFxH) + (vBotR - (overlay._stashFxY + overlay._stashFxH)) * genieClipHost.u

                        // Pad 3px past curved side rails + 1.25px overlap along slice axis so zero seams show
                        x: (genieClipHost.isHorizDock ? (hX - 3.0) : vS0) - genieClipHost.offsetX
                        y: (genieClipHost.isHorizDock ? hS0 : (vY - 3.0)) - genieClipHost.offsetY
                        width: genieClipHost.isHorizDock ? Math.max(2.0, (hR - hX) + 6.0) : Math.max(1.0, vS1 - vS0 + 1.25)
                        height: genieClipHost.isHorizDock ? Math.max(1.0, hS1 - hS0 + 1.25) : Math.max(2.0, (vB - vY) + 6.0)
                        opacity: 1.0

                        ShaderEffectSource {
                            anchors.fill: parent
                            visible: genieClipHost.hasPixels
                            smooth: true
                            mipmap: true
                            live: overlay._stashFxActive && genieClipHost.hasPixels
                            hideSource: false
                            sourceItem: overlay._stashUseRestoreImage ? restoreSnapImg : outputCapture
                            sourceRect: {
                                if (overlay._stashUseRestoreImage) {
                                    const rw = Math.max(1, restoreSnapImg.width);
                                    const rh = Math.max(1, restoreSnapImg.height);
                                    return genieClipHost.isHorizDock
                                        ? Qt.rect(0, Math.min(rh - 1, f0 * rh), rw, Math.max(1.0, Math.min(rh - Math.min(rh - 1, f0 * rh), rh / 64.0 + 0.5)))
                                        : Qt.rect(Math.min(rw - 1, f0 * rw), 0, Math.max(1.0, Math.min(rw - Math.min(rw - 1, f0 * rw), rw / 64.0 + 0.5)), rh);
                                }
                                const cx = stashFxWindow.cropX;
                                const cy = stashFxWindow.cropY;
                                const cw = stashFxWindow.cropW;
                                const ch = stashFxWindow.cropH;
                                return genieClipHost.isHorizDock
                                    ? Qt.rect(cx, cy + f0 * ch, cw, Math.max(1.0, Math.min(ch - f0 * ch, ch / 64.0 + 0.5)))
                                    : Qt.rect(cx + f0 * cw, cy, Math.max(1.0, Math.min(cw - f0 * cw, cw / 64.0 + 0.5)), ch);
                            }
                        }

                        // Crisp glass fallback fill ONLY when compositor capture timed out or unavailable
                        Rectangle {
                            anchors.fill: parent
                            visible: !genieClipHost.hasPixels
                            color: Theme.withAlpha(Theme.surfaceContainerHigh, 0.94)
                        }
                    }
                }
            }

            // Razor-sharp vector Theme.primary border outline tracing the exact funnel curve on glass fallback
            Shape {
                anchors.fill: parent
                visible: !genieClipHost.hasPixels && genieClipHost.visible
                antialiasing: true
                ShapePath {
                    strokeWidth: 1.5
                    strokeColor: Theme.withAlpha(Theme.primary, 0.72)
                    fillColor: "transparent"
                    PathSvg { path: genieClipHost.funnelPathSvg }
                }
            }
        }

        // Ultra-subtle Theme.primary rim shimmer at the dock lip only (no wireframe border on the window!)
        Rectangle {
            visible: !overlay._stashFxCapturing && overlay._stashFxActive && stashFxWindow.isGenie && genieClipHost.u > 0.35
            readonly property real shimmerAlpha: Math.sin(Math.min(1.0, stashFxWindow.p) * Math.PI) * 0.16
            readonly property bool horiz: genieClipHost.isHorizDock
            width: horiz ? (genieClipHost.mouthHalf * 2 + 10) : 2
            height: horiz ? 2 : (genieClipHost.mouthHalf * 2 + 10)
            x: horiz ? (genieClipHost.dockX - width / 2) : (genieClipHost.isLeft ? genieClipHost.dockX : genieClipHost.dockX - width)
            y: horiz ? (genieClipHost.isTop ? genieClipHost.dockY : genieClipHost.dockY - height) : (genieClipHost.dockY - height / 2)
            radius: 1
            color: Theme.withAlpha(Theme.primary, shimmerAlpha)
        }

        // --- DOCK RISE RIBBON & BOTTOM-EDGE BLOOM (same-workspace native DMS Dock click, ~220ms) ---
        Item {
            id: dockRiseHost
            anchors.fill: parent
            visible: overlay._stashFxActive && stashFxWindow.isDockRise

            readonly property real p: overlay._stashFxProgress
            readonly property real eOut: overlay._stashEaseOut
            readonly property real fade: Math.max(0.0, 1.0 - Math.pow(Math.max(0.0, (p - 0.35) / 0.65), 1.5))
            readonly property real winLeft: overlay._stashFxX
            readonly property real winRight: overlay._stashFxX + overlay._stashFxW
            readonly property real winBot: overlay._stashFxY + overlay._stashFxH
            readonly property real dockX: overlay._stashDockTargetX
            readonly property real dockY: overlay._stashDockTargetY
            readonly property real mouthHalf: overlay._stashDockMouthHalfW + 6
            readonly property real riseY: dockY + (winBot - dockY) * eOut
            readonly property real curHalfW: mouthHalf + ((overlay._stashFxW * 0.5) - mouthHalf) * eOut
            readonly property real topCenterX: dockX + ((winLeft + winRight) * 0.5 - dockX) * eOut
            readonly property real topL: topCenterX - curHalfW
            readonly property real topR: topCenterX + curHalfW
            readonly property real ribbonSpan: Math.max(20.0, Math.abs(dockY - riseY))

            readonly property string ribbonPathSvg: {
                if (!dockRiseHost.visible)
                    return "";
                const y0 = riseY;
                const y1 = dockY;
                const c1y = y0 + (y1 - y0) * 0.42;
                const c2y = y1 - (y1 - y0) * 0.42;
                const bL = dockX - mouthHalf;
                const bR = dockX + mouthHalf;
                return "M " + topL.toFixed(1) + " " + y0.toFixed(1)
                    + " L " + topR.toFixed(1) + " " + y0.toFixed(1)
                    + " C " + topR.toFixed(1) + " " + c1y.toFixed(1) + " " + bR.toFixed(1) + " " + c2y.toFixed(1) + " " + bR.toFixed(1) + " " + y1.toFixed(1)
                    + " L " + bL.toFixed(1) + " " + y1.toFixed(1)
                    + " C " + bL.toFixed(1) + " " + c2y.toFixed(1) + " " + topL.toFixed(1) + " " + c1y.toFixed(1) + " " + topL.toFixed(1) + " " + y0.toFixed(1)
                    + " Z";
            }

            // Soft antialiased curved Theme.primary energy ribbon linking Dock icon up to rising window
            Shape {
                anchors.fill: parent
                antialiasing: true
                opacity: dockRiseHost.fade
                ShapePath {
                    strokeWidth: 1.5
                    strokeColor: Theme.withAlpha(Theme.primary, 0.55)
                    fillGradient: LinearGradient {
                        x1: dockRiseHost.dockX
                        y1: dockRiseHost.riseY
                        x2: dockRiseHost.dockX
                        y2: dockRiseHost.dockY
                        GradientStop { position: 0.0; color: Theme.withAlpha(Theme.primary, 0.28) }
                        GradientStop { position: 0.55; color: Theme.withAlpha(Theme.primary, 0.14) }
                        GradientStop { position: 1.0; color: Theme.withAlpha(Theme.primary, 0.02) }
                    }
                    PathSvg { path: dockRiseHost.ribbonPathSvg }
                }
            }

            // Luminous bottom-edge bloom gliding smoothly upward onto the rising window's bottom perimeter
            Rectangle {
                x: dockRiseHost.topL
                y: dockRiseHost.riseY - 12
                width: Math.max(40, dockRiseHost.topR - dockRiseHost.topL)
                height: 24
                opacity: dockRiseHost.fade
                gradient: Gradient {
                    GradientStop { position: 0.0; color: Theme.withAlpha(Theme.primary, 0.0) }
                    GradientStop { position: 0.48; color: Theme.withAlpha(Theme.primary, 0.58) }
                    GradientStop { position: 0.52; color: Theme.withAlpha(overlay._stashBrightAccent, 0.85) }
                    GradientStop { position: 1.0; color: Theme.withAlpha(Theme.primary, 0.0) }
                }
            }

            // Dock mouth pulse ring at the dock lip
            Rectangle {
                x: dockRiseHost.dockX - width / 2
                y: dockRiseHost.dockY - height / 2
                width: dockRiseHost.mouthHalf * 2 + 24 * dockRiseHost.eOut
                height: 4
                radius: 2
                color: Theme.withAlpha(overlay._stashBrightAccent, dockRiseHost.fade * 0.85)
            }
        }

        // MINIMIZE container ("shader" mode — frozen ScreencopyView snapshot or sleek Theme.surfaceContainerHigh glass fallback)
        Item {
            id: stashMinContainer
            visible: !overlay._stashFxCapturing && stashFxWindow.isShaderStyle && stashFxWindow.isMin
            x: overlay._stashFxX
            y: overlay._stashFxY + (
                stashFxWindow.isGroupGlow
                    ? 18.0 * stashFxWindow.eOut
                    : (stashFxWindow.isPrismOrOff ? 20.0 * stashFxWindow.eOut : 0.0)
            )
            width: overlay._stashFxW
            height: overlay._stashFxH
            clip: true
            layer.enabled: overlay._stashFxActive && stashFxWindow.isMin

            readonly property real minJitterX: stashFxWindow.preset === "glitch"
                ? Math.sin(stashFxWindow.p * 52.0) * 10.0 * (1.0 - stashFxWindow.p * 0.4)
                : 0.0
            readonly property real crtPhase1: Math.min(1.0, stashFxWindow.p / 0.58)
            readonly property real crtPhase2: stashFxWindow.p <= 0.58 ? 0.0 : Math.min(1.0, (stashFxWindow.p - 0.58) / 0.42)
            readonly property real minScaleX: {
                if (stashFxWindow.preset === "crt")
                    return stashFxWindow.p < 0.58 ? 1.0 : Math.max(0.0, 1.0 - Math.pow(crtPhase2, 1.6));
                if (stashFxWindow.preset === "portal")
                    return Math.max(0.08, 1.0 - 0.85 * stashFxWindow.eInOut);
                if (stashFxWindow.preset === "vortex")
                    return Math.max(0.10, 1.0 - 0.90 * stashFxWindow.eInOut);
                if (stashFxWindow.preset === "warp")
                    return 1.0 + 0.28 * stashFxWindow.p * stashFxWindow.p;
                if (stashFxWindow.preset === "lens")
                    return 1.0 - 0.04 * stashFxWindow.eOut;
                if (stashFxWindow.preset === "laser")
                    return 1.0;
                if (stashFxWindow.preset === "glitch" || stashFxWindow.isGroupGlow)
                    return 1.0 - 0.10 * stashFxWindow.eOut;
                return 1.0 - 0.12 * stashFxWindow.eOut;
            }
            readonly property real minScaleY: {
                if (stashFxWindow.preset === "crt")
                    return stashFxWindow.p < 0.58 ? Math.max(0.012, 1.0 - (1.0 - 0.012) * Math.pow(crtPhase1, 1.8)) : 0.012;
                if (stashFxWindow.preset === "portal")
                    return Math.max(0.08, 1.0 - 0.85 * stashFxWindow.eInOut);
                if (stashFxWindow.preset === "vortex")
                    return Math.max(0.10, 1.0 - 0.90 * stashFxWindow.eInOut);
                if (stashFxWindow.preset === "warp")
                    return 1.0 - 0.16 * stashFxWindow.p;
                if (stashFxWindow.preset === "lens")
                    return 1.0 - 0.04 * stashFxWindow.eOut;
                if (stashFxWindow.preset === "laser")
                    return 1.0;
                if (stashFxWindow.preset === "glitch" || stashFxWindow.isGroupGlow)
                    return 1.0 - 0.10 * stashFxWindow.eOut;
                return 1.0 - 0.12 * stashFxWindow.eOut;
            }
            readonly property real minRot: stashFxWindow.preset === "vortex" ? (18.0 * stashFxWindow.eInOut) : 0.0

            opacity: {
                if (stashFxWindow.preset === "crt")
                    return stashFxWindow.p < 0.58 ? 1.0 : Math.max(0.0, 1.0 - Math.pow(crtPhase2, 1.4));
                if (stashFxWindow.preset === "portal")
                    return Math.max(0.0, 1.0 - Math.pow(stashFxWindow.p, 1.8));
                if (stashFxWindow.preset === "glitch")
                    return Math.max(0.0, 1.0 - Math.pow(stashFxWindow.p, 1.7));
                return Math.max(0.0, 1.0 - Math.pow(stashFxWindow.p, 1.55));
            }

            transform: [
                Translate { x: stashMinContainer.minJitterX },
                Rotation {
                    origin.x: stashMinContainer.width / 2
                    origin.y: stashMinContainer.height / 2
                    angle: stashMinContainer.minRot
                },
                Scale {
                    origin.x: stashMinContainer.width / 2
                    origin.y: stashMinContainer.height / 2
                    xScale: stashMinContainer.minScaleX
                    yScale: stashMinContainer.minScaleY
                }
            ]

            // Glass fallback card (visible until ScreencopyView hasContent, or seamlessly when capture unavailable)
            Rectangle {
                anchors.fill: parent
                visible: !overlay._stashUseLiveOutput
                radius: overlay._stashFxR
                color: Theme.withAlpha(Theme.surfaceContainerHigh, 0.90)
                border.width: 1.5
                border.color: Theme.withAlpha(Theme.primary, 0.55)

                Rectangle {
                    anchors.left: parent.left
                    anchors.right: parent.right
                    anchors.top: parent.top
                    anchors.margins: 1
                    height: Math.max(1, Math.min(28, parent.height * 0.25))
                    radius: Math.max(0, overlay._stashFxR - 1)
                    gradient: Gradient {
                        GradientStop { position: 0.0; color: Theme.withAlpha(overlay._stashBrightAccent, 0.18) }
                        GradientStop { position: 1.0; color: Theme.withAlpha(overlay._stashBrightAccent, 0.0) }
                    }
                }
            }

            // Real cropped output pixels for "shader" mode minimize
            ShaderEffectSource {
                anchors.fill: parent
                visible: overlay._stashUseLiveOutput && outputCapture.hasContent
                smooth: true
                live: overlay._stashFxActive && overlay._stashUseLiveOutput && stashFxWindow.isShaderStyle && stashFxWindow.isMin
                hideSource: false
                sourceItem: outputCapture
                sourceRect: Qt.rect(stashFxWindow.cropX, stashFxWindow.cropY, stashFxWindow.cropW, stashFxWindow.cropH)
            }

            // Frozen 1-frame live window snapshot via DMS WindowCaptureService (kept as optional fast path)
            ScreencopyView {
                id: stashCapture
                anchors.fill: parent
                visible: false
                captureSource: null
                live: false
                paintCursor: false
            }

            // Group-glow luminous border & seam halo (ember)
            Rectangle {
                anchors.fill: parent
                visible: stashFxWindow.isGroupGlow
                radius: overlay._stashFxR
                color: "transparent"
                border.width: 2.0 + 3.5 * Math.sin(Math.min(1.0, stashFxWindow.p) * Math.PI)
                border.color: Theme.withAlpha(Theme.primary, Math.max(0.0, 0.92 * (1.0 - stashFxWindow.p * 0.45)))
            }

            // Ember rising bottom glow band
            Rectangle {
                visible: stashFxWindow.preset === "ember"
                anchors.left: parent.left
                anchors.right: parent.right
                anchors.bottom: parent.bottom
                height: Math.max(12, parent.height * (0.18 + 0.55 * stashFxWindow.p))
                gradient: Gradient {
                    GradientStop { position: 0.0; color: Theme.withAlpha(Theme.primary, 0.0) }
                    GradientStop { position: 1.0; color: Theme.withAlpha(Theme.primary, 0.52 * (1.0 - stashFxWindow.p * 0.4)) }
                }
            }

            // Laser Print minimize: top-to-bottom bright Theme.primary scan bar
            Rectangle {
                visible: stashFxWindow.preset === "laser"
                x: 0
                y: parent.height * stashFxWindow.p - height / 2
                width: parent.width
                height: 4
                color: overlay._stashBrightAccent
                Rectangle {
                    anchors.horizontalCenter: parent.horizontalCenter
                    anchors.verticalCenter: parent.verticalCenter
                    width: parent.width
                    height: 28
                    gradient: Gradient {
                        GradientStop { position: 0.0; color: Theme.withAlpha(Theme.primary, 0.0) }
                        GradientStop { position: 0.5; color: Theme.withAlpha(Theme.primary, 0.62) }
                        GradientStop { position: 1.0; color: Theme.withAlpha(Theme.primary, 0.0) }
                    }
                }
            }

            // Cinema Bokeh (lens) minimize: horizontal anamorphic flare streak centered vertically
            Rectangle {
                visible: stashFxWindow.preset === "lens"
                anchors.centerIn: parent
                width: parent.width * (0.85 + 0.25 * stashFxWindow.eOut)
                height: Math.max(6, parent.height * 0.09)
                opacity: Math.sin(Math.min(1.0, stashFxWindow.p) * Math.PI)
                gradient: Gradient {
                    orientation: Gradient.Horizontal
                    GradientStop { position: 0.0; color: Theme.withAlpha(Theme.primary, 0.0) }
                    GradientStop { position: 0.42; color: Theme.withAlpha(Theme.primary, 0.55) }
                    GradientStop { position: 0.50; color: Theme.withAlpha(overlay._stashBrightAccent, 0.85) }
                    GradientStop { position: 0.58; color: Theme.withAlpha(Theme.primary, 0.55) }
                    GradientStop { position: 1.0; color: Theme.withAlpha(Theme.primary, 0.0) }
                }
            }

            // Vortex minimize: glowing Theme.primary center singularity ring
            Rectangle {
                visible: stashFxWindow.preset === "vortex"
                readonly property real ringD: Math.max(18, Math.min(parent.width, parent.height) * (0.72 - 0.52 * stashFxWindow.eInOut))
                anchors.centerIn: parent
                width: ringD
                height: ringD
                radius: ringD / 2
                color: "transparent"
                border.width: 3
                border.color: Theme.withAlpha(Theme.primary, 0.90)
                Rectangle {
                    anchors.fill: parent
                    anchors.margins: 3
                    radius: Math.max(0, width / 2)
                    color: "transparent"
                    border.width: 1.5
                    border.color: Theme.withAlpha(overlay._stashBrightAccent, 0.72)
                }
            }

            // Chromatic Warp minimize: horizontal hyperdrive light streak flash
            Rectangle {
                visible: stashFxWindow.preset === "warp"
                anchors.centerIn: parent
                width: parent.width
                height: Math.max(10, parent.height * 0.16)
                opacity: Math.max(0.0, 0.85 * Math.min(1.0, stashFxWindow.p * 1.4))
                gradient: Gradient {
                    GradientStop { position: 0.0; color: Theme.withAlpha(Theme.primary, 0.0) }
                    GradientStop { position: 0.5; color: Theme.withAlpha(overlay._stashBrightAccent, 0.72) }
                    GradientStop { position: 1.0; color: Theme.withAlpha(Theme.primary, 0.0) }
                }
            }

            // Glitch micro-jitter horizontal slices + scanline flash
            Repeater {
                model: stashFxWindow.preset === "glitch" ? 3 : 0
                Rectangle {
                    required property int index
                    x: Math.sin(stashFxWindow.p * 48.0 + index * 2.15) * 18.0
                    y: stashMinContainer.height * (0.18 + index * 0.28)
                    width: stashMinContainer.width
                    height: Math.max(4, stashMinContainer.height * 0.035)
                    color: Theme.withAlpha(index === 1 ? overlay._stashBrightAccent : Theme.primary, 0.45 * (1.0 - stashFxWindow.p * 0.5))
                }
            }

            // Prism / off diagonal glass light sweep
            Item {
                anchors.fill: parent
                visible: stashFxWindow.isPrismOrOff
                clip: true

                Rectangle {
                    readonly property real sweepPos: -0.35 + 1.70 * stashFxWindow.eOut
                    x: parent.width * sweepPos - width / 2
                    y: -parent.height * 0.35
                    width: Math.max(60, parent.width * 0.24)
                    height: parent.height * 1.7
                    rotation: 22
                    gradient: Gradient {
                        orientation: Gradient.Horizontal
                        GradientStop { position: 0.0; color: Theme.withAlpha(Theme.primary, 0.0) }
                        GradientStop { position: 0.46; color: Theme.withAlpha(Theme.primary, 0.42) }
                        GradientStop { position: 0.52; color: Theme.withAlpha(overlay._stashBrightAccent, 0.68) }
                        GradientStop { position: 0.60; color: Theme.withAlpha(Theme.primary, 0.35) }
                        GradientStop { position: 1.0; color: Theme.withAlpha(Theme.primary, 0.0) }
                    }
                }
            }

            // CRT bright horizontal beam overlay on minimize
            Rectangle {
                visible: stashFxWindow.preset === "crt"
                anchors.centerIn: parent
                width: parent.width
                height: Math.max(6, parent.height * 0.14)
                opacity: Math.min(1.0, stashMinContainer.crtPhase1 * 1.6)
                color: Theme.withAlpha(Theme.primary, 0.55)

                Rectangle {
                    anchors.centerIn: parent
                    width: parent.width
                    height: Math.max(2, parent.height * 0.32)
                    color: overlay._stashBrightAccent
                }
            }
        }

        // CRT center spark during phase 2 pinch-off (outside clipped card)
        Rectangle {
            visible: !overlay._stashFxCapturing && stashFxWindow.isShaderStyle && stashFxWindow.isMin && stashFxWindow.preset === "crt" && stashFxWindow.p >= 0.52
            readonly property real sparkFade: Math.max(0.0, 1.0 - Math.max(0.0, (stashFxWindow.p - 0.58) / 0.42))
            x: overlay._stashFxX + overlay._stashFxW / 2 - width / 2
            y: overlay._stashFxY + overlay._stashFxH / 2 - height / 2
            width: Math.max(4, overlay._stashFxW * 0.16 * sparkFade)
            height: Math.max(4, 14 * sparkFade)
            radius: height / 2
            color: overlay._stashBrightAccent
            opacity: sparkFade
        }

        // Portal imploding luminous shockwave ring on minimize
        Rectangle {
            visible: !overlay._stashFxCapturing && stashFxWindow.isShaderStyle && stashFxWindow.isMin && stashFxWindow.preset === "portal"
            readonly property real ringDiameter: Math.max(12, Math.max(overlay._stashFxW, overlay._stashFxH) * (1.12 - 1.04 * stashFxWindow.eInOut))
            x: overlay._stashFxX + overlay._stashFxW / 2 - width / 2
            y: overlay._stashFxY + overlay._stashFxH / 2 - height / 2
            width: ringDiameter
            height: ringDiameter
            radius: ringDiameter / 2
            color: "transparent"
            border.width: Math.max(2, 6 * (1.0 - stashFxWindow.p * 0.5))
            border.color: Theme.withAlpha(Theme.primary, Math.max(0.0, 0.92 * (1.0 - Math.pow(stashFxWindow.p, 1.8))))

            Rectangle {
                anchors.fill: parent
                anchors.margins: parent.border.width
                radius: Math.max(0, width / 2)
                color: "transparent"
                border.width: 2
                border.color: Theme.withAlpha(overlay._stashBrightAccent, Math.max(0.0, 0.65 * (1.0 - stashFxWindow.p)))
            }
        }

        // RESTORE overlays ("shader" mode — real window wakes immediately underneath; zero dimming)
        Item {
            id: stashRestoreContainer
            visible: !overlay._stashFxCapturing && stashFxWindow.isShaderStyle && stashFxWindow.isRes
            x: overlay._stashFxX
            y: overlay._stashFxY
            width: overlay._stashFxW
            height: overlay._stashFxH
            clip: true
            layer.enabled: overlay._stashFxActive && stashFxWindow.isRes

            // CRT restore: bright horizontal beam expanding vertically 2px -> winH
            Rectangle {
                visible: stashFxWindow.preset === "crt"
                anchors.centerIn: parent
                width: parent.width
                height: Math.max(2, parent.height * stashFxWindow.eOut)
                radius: overlay._stashFxR
                color: Theme.withAlpha(Theme.primary, Math.max(0.0, 0.34 * (1.0 - Math.pow(stashFxWindow.p, 1.45))))
                border.width: 2
                border.color: Theme.withAlpha(overlay._stashBrightAccent, Math.max(0.0, 0.90 * (1.0 - Math.pow(stashFxWindow.p, 1.5))))

                Rectangle {
                    anchors.centerIn: parent
                    width: parent.width
                    height: 2
                    color: Theme.withAlpha(overlay._stashBrightAccent, Math.max(0.0, 1.0 - Math.pow(stashFxWindow.p, 1.3)))
                }
            }

            // Portal restore: luminous circular shockwave bloom + perimeter flash
            Rectangle {
                visible: stashFxWindow.preset === "portal"
                readonly property real bloomD: Math.max(20, Math.sqrt(parent.width * parent.width + parent.height * parent.height) * (0.14 + 1.04 * stashFxWindow.eOut))
                anchors.centerIn: parent
                width: bloomD
                height: bloomD
                radius: bloomD / 2
                color: "transparent"
                border.width: Math.max(2, 6 * (1.0 - stashFxWindow.p))
                border.color: Theme.withAlpha(Theme.primary, Math.max(0.0, 0.92 * (1.0 - Math.pow(stashFxWindow.p, 1.5))))

                Rectangle {
                    anchors.fill: parent
                    anchors.margins: parent.border.width
                    radius: Math.max(0, width / 2)
                    color: "transparent"
                    border.width: 2
                    border.color: Theme.withAlpha(overlay._stashBrightAccent, Math.max(0.0, 0.65 * (1.0 - stashFxWindow.p)))
                }
            }

            // Glitch restore: sync scanline sweep + micro-bar streaks
            Rectangle {
                visible: stashFxWindow.preset === "glitch"
                x: 0
                y: parent.height * stashFxWindow.eOut - height / 2
                width: parent.width
                height: 4
                color: Theme.withAlpha(overlay._stashBrightAccent, Math.max(0.0, 0.90 * (1.0 - stashFxWindow.p)))
            }
            Repeater {
                model: stashFxWindow.preset === "glitch" ? 2 : 0
                Rectangle {
                    required property int index
                    x: Math.sin(stashFxWindow.p * 56.0 + index * 2.4) * 14.0
                    y: stashRestoreContainer.height * (0.28 + index * 0.44)
                    width: stashRestoreContainer.width
                    height: Math.max(3, stashRestoreContainer.height * 0.028)
                    color: Theme.withAlpha(Theme.primary, Math.max(0.0, 0.48 * (1.0 - stashFxWindow.p)))
                }
            }

            // Laser Print restore: horizontal Theme.primary scan bar sweeping top-to-bottom
            Rectangle {
                visible: stashFxWindow.preset === "laser"
                x: 0
                y: parent.height * stashFxWindow.eOut - height / 2
                width: parent.width
                height: 3
                color: Theme.withAlpha(overlay._stashBrightAccent, Math.max(0.0, 1.0 - Math.pow(stashFxWindow.p, 1.9)))
                Rectangle {
                    anchors.horizontalCenter: parent.horizontalCenter
                    anchors.bottom: parent.top
                    width: parent.width
                    height: 34
                    gradient: Gradient {
                        GradientStop { position: 0.0; color: Theme.withAlpha(Theme.primary, 0.0) }
                        GradientStop { position: 1.0; color: Theme.withAlpha(Theme.primary, 0.45 * (1.0 - stashFxWindow.p)) }
                    }
                }
            }

            // Cinema Bokeh (lens) restore: horizontal anamorphic flare contracting across vertical center
            Rectangle {
                visible: stashFxWindow.preset === "lens"
                anchors.centerIn: parent
                width: parent.width
                height: Math.max(4, parent.height * 0.11 * (1.0 - stashFxWindow.eOut * 0.65))
                opacity: Math.max(0.0, 1.0 - Math.pow(stashFxWindow.p, 1.5))
                gradient: Gradient {
                    orientation: Gradient.Horizontal
                    GradientStop { position: 0.0; color: Theme.withAlpha(Theme.primary, 0.0) }
                    GradientStop { position: 0.40; color: Theme.withAlpha(Theme.primary, 0.52) }
                    GradientStop { position: 0.50; color: Theme.withAlpha(overlay._stashBrightAccent, 0.85) }
                    GradientStop { position: 0.60; color: Theme.withAlpha(Theme.primary, 0.52) }
                    GradientStop { position: 1.0; color: Theme.withAlpha(Theme.primary, 0.0) }
                }
            }

            // Vortex restore: spinning accretion ring expanding from center
            Rectangle {
                visible: stashFxWindow.preset === "vortex"
                readonly property real ringD: Math.max(24, Math.sqrt(parent.width * parent.width + parent.height * parent.height) * (0.16 + 0.92 * stashFxWindow.eOut))
                anchors.centerIn: parent
                width: ringD
                height: ringD
                radius: ringD / 2
                rotation: -18.0 * (1.0 - stashFxWindow.eOut)
                color: "transparent"
                border.width: Math.max(2, 5 * (1.0 - stashFxWindow.p))
                border.color: Theme.withAlpha(Theme.primary, Math.max(0.0, 0.90 * (1.0 - Math.pow(stashFxWindow.p, 1.5))))
                Rectangle {
                    anchors.fill: parent
                    anchors.margins: 4
                    radius: Math.max(0, width / 2)
                    color: "transparent"
                    border.width: 1.5
                    border.color: Theme.withAlpha(overlay._stashBrightAccent, Math.max(0.0, 0.65 * (1.0 - stashFxWindow.p)))
                }
            }

            // Chromatic Warp restore: horizontal streak contracting crisply to 0
            Rectangle {
                visible: stashFxWindow.preset === "warp"
                anchors.centerIn: parent
                width: parent.width * (1.18 - 0.18 * stashFxWindow.eOut)
                height: Math.max(6, parent.height * 0.18 * (1.0 - stashFxWindow.eOut * 0.6))
                opacity: Math.max(0.0, 1.0 - Math.pow(stashFxWindow.p, 1.5))
                gradient: Gradient {
                    GradientStop { position: 0.0; color: Theme.withAlpha(Theme.primary, 0.0) }
                    GradientStop { position: 0.5; color: Theme.withAlpha(overlay._stashBrightAccent, 0.68) }
                    GradientStop { position: 1.0; color: Theme.withAlpha(Theme.primary, 0.0) }
                }
            }

            // Prism / ember / off restore: specular sweep + perimeter wake pulse
            Item {
                anchors.fill: parent
                visible: stashFxWindow.preset !== "crt" && stashFxWindow.preset !== "portal" && stashFxWindow.preset !== "glitch" && stashFxWindow.preset !== "laser" && stashFxWindow.preset !== "lens" && stashFxWindow.preset !== "vortex" && stashFxWindow.preset !== "warp"
                clip: true

                Rectangle {
                    readonly property real sweepPos: -0.35 + 1.70 * stashFxWindow.eOut
                    x: parent.width * sweepPos - width / 2
                    y: -parent.height * 0.35
                    width: Math.max(60, parent.width * 0.22)
                    height: parent.height * 1.7
                    rotation: 22
                    opacity: Math.max(0.0, 1.0 - Math.pow(stashFxWindow.p, 1.8))
                    gradient: Gradient {
                        orientation: Gradient.Horizontal
                        GradientStop { position: 0.0; color: Theme.withAlpha(Theme.primary, 0.0) }
                        GradientStop { position: 0.45; color: Theme.withAlpha(Theme.primary, 0.38) }
                        GradientStop { position: 0.52; color: Theme.withAlpha(overlay._stashBrightAccent, 0.65) }
                        GradientStop { position: 0.60; color: Theme.withAlpha(Theme.primary, 0.32) }
                        GradientStop { position: 1.0; color: Theme.withAlpha(Theme.primary, 0.0) }
                    }
                }
            }

            // Shared perimeter wake pulse for non-crt/non-glitch restores
            Rectangle {
                visible: stashFxWindow.preset !== "crt" && stashFxWindow.preset !== "glitch"
                anchors.fill: parent
                radius: overlay._stashFxR
                color: "transparent"
                border.width: 2.5
                border.color: Theme.withAlpha(Theme.primary, Math.max(0.0, 0.90 * (1.0 - Math.pow(stashFxWindow.p, 1.45))))
            }
        }
    }

    // Minimal macOS-style Left 50% · Center · Right 50% snap popover anchored beneath the Maximize button
    PanelWindow {
        id: snapPopoverWindow
        screen: overlay.targetScreen
        color: "transparent"
        visible: overlay.snapPopoverOpen && overlay.liveGeomVisible && !overlay._exiting && overlay.targetScreen !== null

        WlrLayershell.namespace: "dms:niri-suite-snap"
        WlrLayershell.layer: WlrLayer.Overlay
        WlrLayershell.exclusiveZone: -1
        WlrLayershell.exclusionMode: ExclusionMode.Ignore
        WlrLayershell.keyboardFocus: WlrKeyboardFocus.None

        anchors {
            top: true
            left: true
        }

        readonly property int shadowPad: Theme.elevationEnabled ? 10 : 0
        readonly property real cardW: snapPopRow.implicitWidth + Theme.spacingXS * 2
        readonly property real cardH: snapPopRow.implicitHeight + Theme.spacingXS * 2
        readonly property real anchorX: overlay._maxBtnCenterX > 0
            ? overlay._maxBtnCenterX
            : (overlay.clampedX + overlay.visualWidth / 2)
        readonly property real minPopX: overlay.safeInsetLeft + 8
        readonly property real maxPopX: Math.max(minPopX, overlay.outW - overlay.safeInsetRight - cardW - 8)
        readonly property real clampedPopX: Math.round(Math.max(minPopX, Math.min(maxPopX, anchorX - cardW / 2)))
        readonly property real rawPopY: overlay.clampedY + overlay.pillH + 6
        readonly property real minPopY: overlay.safeInsetTop + 4
        readonly property real maxPopY: Math.max(minPopY, overlay.outH - overlay.safeInsetBottom - cardH - 8)
        readonly property real clampedPopY: Math.round(Math.max(minPopY, Math.min(maxPopY, rawPopY)))

        margins.left: clampedPopX - shadowPad
        margins.top: clampedPopY - shadowPad
        implicitWidth: cardW + shadowPad * 2
        implicitHeight: cardH + shadowPad * 2

        mask: Region {
            x: 0
            y: 0
            width: snapPopoverWindow.visible ? Math.round(snapPopoverWindow.implicitWidth) : 0
            height: snapPopoverWindow.visible ? Math.round(snapPopoverWindow.implicitHeight) : 0
        }

        Item {
            id: snapPopCard
            property bool entered: false
            x: snapPopoverWindow.shadowPad
            y: snapPopoverWindow.shadowPad + (entered ? 0 : -6)
            width: snapPopoverWindow.cardW
            height: snapPopoverWindow.cardH
            opacity: entered ? 1.0 : 0.0
            scale: entered ? 1.0 : 0.94

            Connections {
                target: snapPopoverWindow
                function onVisibleChanged() {
                    if (snapPopoverWindow.visible) {
                        snapPopCard.entered = overlay.animationsOff;
                        Qt.callLater(() => {
                            snapPopCard.entered = true;
                        });
                    } else {
                        snapPopCard.entered = false;
                    }
                }
            }

            Behavior on y {
                enabled: !overlay.animationsOff
                NumberAnimation { duration: overlay.animationsOff ? 0 : 120; easing.type: Easing.OutCubic }
            }
            Behavior on opacity {
                enabled: !overlay.animationsOff
                NumberAnimation { duration: overlay.animationsOff ? 0 : 120; easing.type: Easing.OutCubic }
            }
            Behavior on scale {
                enabled: !overlay.animationsOff
                NumberAnimation { duration: overlay.animationsOff ? 0 : 120; easing.type: Easing.OutCubic }
            }

            HoverHandler {
                id: snapPopHover
                onHoveredChanged: {
                    overlay._wakeZen();
                    if (hovered) {
                        snapPopCloseTimer.stop();
                    } else {
                        overlay._hoveredSnapZone = "";
                        if (overlay.snapPopoverOpen)
                            snapPopCloseTimer.restart();
                    }
                }
            }

            ElevationShadow {
                anchors.fill: parent
                level: Theme.elevationLevel3
                targetColor: Theme.surfaceContainerHigh
                targetRadius: Theme.cornerRadius
                borderColor: Theme.outlineVariant
                borderWidth: 1
                shadowEnabled: Theme.elevationEnabled
                shadowOpacity: snapPopCard.opacity
            }

            // Specular glass sheen + crisp 1px top curved rim hairline inside border
            Rectangle {
                anchors.fill: parent
                anchors.margins: 1
                radius: Math.max(0, Theme.cornerRadius - 1)
                gradient: Gradient {
                    GradientStop { position: 0.0; color: overlay.popoverGlassTopCol }
                    GradientStop { position: 0.6; color: Theme.surfaceContainerHigh }
                    GradientStop { position: 1.0; color: Theme.surfaceContainerHigh }
                }
            }

            Canvas {
                id: popoverRimCanvas
                anchors.fill: parent
                antialiasing: true
                property color rimColor: overlay.popoverRimCol
                property real outerRadius: Theme.cornerRadius
                onWidthChanged: requestPaint()
                onHeightChanged: requestPaint()
                onRimColorChanged: requestPaint()
                onOuterRadiusChanged: requestPaint()
                onVisibleChanged: {
                    if (visible)
                        requestPaint();
                }
                onPaint: {
                    const ctx = getContext("2d");
                    ctx.reset();
                    const w = width;
                    const h = height;
                    if (w < 6 || h < 6)
                        return;
                    const inset = 1.5;
                    const r = Math.max(0, Math.min(outerRadius - 1.5, (w - inset * 2) / 2, (h - inset * 2) / 2));
                    const grad = ctx.createLinearGradient(0, inset, 0, h * 0.58);
                    grad.addColorStop(0.0, overlay._cssRgba(rimColor));
                    grad.addColorStop(1.0, overlay._cssRgba(Theme.withAlpha(rimColor, 0.0)));
                    ctx.beginPath();
                    ctx.moveTo(inset, h * 0.55);
                    ctx.lineTo(inset, inset + r);
                    ctx.arcTo(inset, inset, inset + r, inset, r);
                    ctx.lineTo(w - inset - r, inset);
                    ctx.arcTo(w - inset, inset, w - inset, inset + r, r);
                    ctx.lineTo(w - inset, h * 0.55);
                    ctx.lineWidth = 1;
                    ctx.strokeStyle = grad;
                    ctx.stroke();
                }
            }

            Row {
                id: snapPopRow
                anchors.centerIn: parent
                spacing: Theme.spacingXS

                SnapHalfButton {
                    zone: "left"
                    label: "Left 50%"
                }

                SnapHalfButton {
                    zone: "center"
                    label: "Center"
                }

                SnapHalfButton {
                    zone: "right"
                    label: "Right 50%"
                }
            }
        }
    }

    screen: targetScreen
    color: "transparent"
    visible: (liveGeomVisible || _exiting) && !_suppressPillForRestoreGenie && targetScreen !== null

    WlrLayershell.namespace: "dms:niri-suite-controls"
    WlrLayershell.layer: WlrLayer.Top
    WlrLayershell.exclusiveZone: -1
    WlrLayershell.exclusionMode: ExclusionMode.Ignore
    WlrLayershell.keyboardFocus: WlrKeyboardFocus.None

    // Explicit numeric Region in PanelWindow coordinates (empty/click-through during active resize drags)
    readonly property bool maskActive: overlay.visible && overlay.liveGeomVisible && !overlay._exiting && !overlay.isInteractiveResizing && overlay.bodyWidth > 0 && overlay.pillH > 0
    readonly property real _rawMaskY: Math.round(overlay.pillBaseY + overlay.wsSlideY)
    readonly property real _maxMaskY: Math.max(0, overlay.outH - overlay.topBarClearance)
    readonly property real _clippedMaskTop: Math.max(0, _rawMaskY)
    readonly property real _clippedMaskBottom: Math.max(_clippedMaskTop, Math.min(_maxMaskY, _rawMaskY + overlay.pillH))
    readonly property int maskRectX: maskActive ? Math.round(overlay.shadowPad + overlay.leftFilletR) : 0
    readonly property int maskRectY: maskActive ? Math.round(_clippedMaskTop) : 0
    readonly property int maskRectW: maskActive ? Math.round(overlay.bodyWidth) : 0
    readonly property int maskRectH: maskActive ? Math.round(_clippedMaskBottom - _clippedMaskTop) : 0

    mask: Region {
        x: overlay.maskRectX
        y: overlay.maskRectY
        width: overlay.maskRectW
        height: overlay.maskRectH

        // Zero-area pulse forces Quickshell to re-commit wl_surface.set_input_region after initial map/settle
        Region {
            x: 0
            y: 0
            width: overlay._maskCommitPulse ? 1 : 0
            height: 0
        }
    }

    anchors {
        top: true
        bottom: true
        left: true
    }

    margins.left: clampedX - shadowPad
    margins.top: overlay.topBarClearance

    implicitWidth: visualWidth + shadowPad * 2

    property real pillBaseY: Math.max(0, clampedY - overlay.topBarClearance)

    Behavior on margins.left {
        enabled: overlay.visible && !overlay._snapPosition && !overlay._focusSnapActive && !overlay.isInteractiveResizing && overlay.targetWindowId === overlay._settledTargetWindowId && !overlay._exiting && !overlay.animationsOff
        NumberAnimation {
            duration: overlay.animationsOff ? 0 : 30
            easing.type: Easing.OutCubic
        }
    }

    Behavior on pillBaseY {
        enabled: overlay.visible && !overlay._snapPosition && !overlay._focusSnapActive && !overlay.isInteractiveResizing && overlay.targetWindowId === overlay._settledTargetWindowId && !overlay._exiting && !wsSpringAnim.running && !overlay.animationsOff
        NumberAnimation {
            duration: overlay.animationsOff ? 0 : (overlay._tabMorphing ? 150 : 30)
            easing.type: Easing.OutCubic
        }
    }

    WindowBlur {
        targetWindow: overlay
        blurEnabled: overlay.geomVisible && overlay.isFloatingPill && (pillFrame.y + overlay.pillH) > 0
        blurX: overlay.shadowPad
        blurY: Math.max(0, pillFrame.y)
        blurWidth: overlay.visualWidth
        blurHeight: Math.max(0, Math.min(overlay.pillH, pillFrame.y + overlay.pillH))
        blurRadius: overlay.pillH / 2
    }

    // Vertically clipped strip starting right below DankBar (144Hz scenegraph slide, zero layer-surface jitter)
    Item {
        id: clipViewport
        anchors.fill: parent
        clip: true

        Item {
            id: pillFrame
            x: overlay.shadowPad
            y: overlay.pillBaseY + overlay.wsSlideY + overlay.focusTuckY
            width: overlay.visualWidth
            height: overlay.visualHeight
            transformOrigin: overlay.isInvertedDropTab ? Item.Top : Item.Bottom
            scale: 0.94 + 0.06 * overlay.focusPopProgress
            opacity: {
                if (!overlay.geomVisible)
                    return 0.0;
                if (wsSpringAnim.running || overlay._exiting)
                    return 1.0;
                const base = (!overlay.idleFadeEnabled || pillHover.hovered)
                    ? 1.0
                    : (overlay.isFloatingPill ? 0.72 : 0.86);
                return base * overlay.focusPopOpacity * overlay.zenOpacity;
            }

        HoverHandler {
            id: pillHover
            onHoveredChanged: overlay._wakeZen()
        }

        Behavior on opacity {
            enabled: !overlay.animationsOff && !wsSpringAnim.running && !overlay._exiting && !overlay._snapPosition && !overlay._focusSnapActive && !focusPopAnim.running && overlay.idleFadeEnabled && !overlay.zenWhisperEnabled
            NumberAnimation {
                duration: overlay.animationsOff ? 0 : 110
                easing.type: Easing.OutCubic
            }
        }

        // Detached floating pill with native DMS ElevationShadow + specular glass sheen & top rim
        ElevationShadow {
            visible: overlay.isFloatingPill
            anchors.fill: parent
            level: Theme.elevationLevel2
            targetColor: overlay.fillCol
            targetRadius: overlay.pillH / 2
            borderColor: overlay.strokeCol
            borderWidth: overlay.strokeWidthPx
            shadowEnabled: Theme.elevationEnabled
            shadowOpacity: pillFrame.opacity
        }

        Rectangle {
            visible: overlay.isFloatingPill
            anchors.fill: parent
            anchors.margins: overlay.strokeWidthPx
            radius: Math.max(0, (overlay.pillH / 2) - overlay.strokeWidthPx)
            gradient: Gradient {
                GradientStop { position: 0.0; color: overlay.glassSheenCol }
                GradientStop { position: 0.62; color: overlay.fillCol }
                GradientStop { position: 1.0; color: overlay.fillCol }
            }
        }

        Canvas {
            id: floatingPillRimCanvas
            visible: overlay.isFloatingPill
            anchors.fill: parent
            antialiasing: true
            property color rimColor: overlay.rimHighlightCol
            property real strokeW: overlay.strokeWidthPx
            property real outerRadius: overlay.pillH / 2
            onWidthChanged: requestPaint()
            onHeightChanged: requestPaint()
            onRimColorChanged: requestPaint()
            onStrokeWChanged: requestPaint()
            onOuterRadiusChanged: requestPaint()
            onVisibleChanged: {
                if (visible)
                    requestPaint();
            }
            onPaint: {
                const ctx = getContext("2d");
                ctx.reset();
                const w = width;
                const h = height;
                if (w < 6 || h < 6)
                    return;
                const inset = strokeW + 0.5;
                const r = Math.max(0, Math.min(outerRadius - inset, (w - inset * 2) / 2, (h - inset * 2) / 2));
                const grad = ctx.createLinearGradient(0, inset, 0, h * 0.62);
                grad.addColorStop(0.0, overlay._cssRgba(rimColor));
                grad.addColorStop(1.0, overlay._cssRgba(Theme.withAlpha(rimColor, 0.0)));
                ctx.beginPath();
                ctx.moveTo(inset, h * 0.56);
                ctx.lineTo(inset, inset + r);
                ctx.arcTo(inset, inset, inset + r, inset, r);
                ctx.lineTo(w - inset - r, inset);
                ctx.arcTo(w - inset, inset, w - inset, inset + r, r);
                ctx.lineTo(w - inset, h * 0.56);
                ctx.lineWidth = 1;
                ctx.strokeStyle = grad;
                ctx.stroke();
            }
        }

        // Sculpted border-continuation Canvas with specular glass gradient, 1px inner rim & clamped concave fillets
        Canvas {
            id: attachedCanvas
            visible: !overlay.isFloatingPill
            anchors.fill: parent
            antialiasing: true

            property color fillColor: overlay.fillCol
            property color sheenColor: overlay.glassSheenCol
            property color rimColor: overlay.rimHighlightCol
            property color strokeColor: overlay.strokeCol
            property real strokeW: overlay.strokeWidthPx
            property real pH: overlay.pillH
            property real fL: overlay.leftFilletR
            property real fR: overlay.rightFilletR
            property real rTop: overlay.tabRadius
            property int bExt: overlay.borderExtendH
            property bool bordered: overlay.isBordered
            property bool inverted: overlay.isInvertedDropTab
            property bool isBorderFill: overlay.isBorderColorMode

            onWidthChanged: requestPaint()
            onHeightChanged: requestPaint()
            onFLChanged: requestPaint()
            onFRChanged: requestPaint()
            onBExtChanged: requestPaint()
            onBorderedChanged: requestPaint()
            onStrokeWChanged: requestPaint()
            onFillColorChanged: requestPaint()
            onSheenColorChanged: requestPaint()
            onRimColorChanged: requestPaint()
            onStrokeColorChanged: requestPaint()
            onInvertedChanged: requestPaint()
            onIsBorderFillChanged: requestPaint()
            onVisibleChanged: {
                if (visible)
                    requestPaint();
            }

            onPaint: {
                const ctx = getContext("2d");
                ctx.reset();
                const w = width;
                const ph = pH;
                if (w < 6 || ph < 6)
                    return;

                const lw = Math.max(1, strokeW);
                const half = lw / 2;
                const fl = Math.min(fL, ph * 0.45);
                const fr = Math.min(fR, ph * 0.45);
                const r = Math.min(rTop, Math.max(0, (w - fl - fr - lw) / 2), Math.max(0, ph - Math.max(fl, fr) - half));

                const bx0 = fl + half;
                const bx1 = w - fr - half;
                const rimInset = isBorderFill ? 1.5 : (lw + 0.5);

                // Inverted drop-tab (maximized & 50% snapped flush beneath DankBar; open top edge + bottom specular lip)
                if (inverted) {
                    const byS = half;
                    const by1 = ph - half;
                    const fillGradInv = ctx.createLinearGradient(0, 0, 0, ph);
                    fillGradInv.addColorStop(0.0, overlay._cssRgba(fillColor));
                    fillGradInv.addColorStop(0.35, overlay._cssRgba(fillColor));
                    fillGradInv.addColorStop(1.0, overlay._cssRgba(sheenColor));

                    // Surface fill (top open edge overlaps cleanly against top bar seam)
                    ctx.beginPath();
                    if (fl > 0) {
                        ctx.moveTo(0, 0);
                        ctx.lineTo(0, byS);
                        ctx.arcTo(bx0, byS, bx0, byS + fl, fl);
                    } else {
                        ctx.moveTo(bx0, 0);
                    }
                    ctx.lineTo(bx0, by1 - r);
                    ctx.arcTo(bx0, by1, bx0 + r, by1, r);
                    ctx.lineTo(bx1 - r, by1);
                    ctx.arcTo(bx1, by1, bx1, by1 - r, r);
                    if (fr > 0) {
                        ctx.lineTo(bx1, byS + fr);
                        ctx.arcTo(bx1, byS, w, byS, fr);
                        ctx.lineTo(w, 0);
                    } else {
                        ctx.lineTo(bx1, 0);
                    }
                    ctx.closePath();
                    ctx.fillStyle = fillGradInv;
                    ctx.fill();

                    // Open-top 3-sided border stroke + sculpted concave shoulders
                    ctx.beginPath();
                    if (fl > 0) {
                        ctx.moveTo(0, byS);
                        ctx.arcTo(bx0, byS, bx0, byS + fl, fl);
                    } else {
                        ctx.moveTo(bx0, 0);
                    }
                    ctx.lineTo(bx0, by1 - r);
                    ctx.arcTo(bx0, by1, bx0 + r, by1, r);
                    ctx.lineTo(bx1 - r, by1);
                    ctx.arcTo(bx1, by1, bx1, by1 - r, r);
                    if (fr > 0) {
                        ctx.lineTo(bx1, byS + fr);
                        ctx.arcTo(bx1, byS, w, byS, fr);
                    } else {
                        ctx.lineTo(bx1, 0);
                    }
                    ctx.lineWidth = lw;
                    ctx.lineJoin = "round";
                    ctx.lineCap = "butt";
                    ctx.strokeStyle = strokeColor;
                    ctx.stroke();

                    // Crisp 1px inner specular highlight hugging the bottom curved lip
                    const rx0 = fl + rimInset;
                    const rx1 = w - fr - rimInset;
                    const ry1 = ph - rimInset;
                    const rr = Math.max(0, Math.min(r - (rimInset - half), (rx1 - rx0) / 2, ph * 0.45));
                    const rimGradInv = ctx.createLinearGradient(0, ph * 0.42, 0, ry1);
                    rimGradInv.addColorStop(0.0, overlay._cssRgba(Theme.withAlpha(rimColor, 0.0)));
                    rimGradInv.addColorStop(1.0, overlay._cssRgba(rimColor));
                    ctx.beginPath();
                    ctx.moveTo(rx0, ph * 0.45);
                    ctx.lineTo(rx0, ry1 - rr);
                    ctx.arcTo(rx0, ry1, rx0 + rr, ry1, rr);
                    ctx.lineTo(rx1 - rr, ry1);
                    ctx.arcTo(rx1, ry1, rx1, ry1 - rr, rr);
                    ctx.lineTo(rx1, ph * 0.45);
                    ctx.lineWidth = 1;
                    ctx.strokeStyle = rimGradInv;
                    ctx.stroke();
                    return;
                }

                // Borderless (rw === 0): flat-bottom sculpted tab with open bottom seam + top specular rim
                if (!bordered) {
                    const by0 = half;
                    const fillGradBl = ctx.createLinearGradient(0, 0, 0, ph);
                    fillGradBl.addColorStop(0.0, overlay._cssRgba(sheenColor));
                    fillGradBl.addColorStop(0.65, overlay._cssRgba(fillColor));
                    fillGradBl.addColorStop(1.0, overlay._cssRgba(fillColor));

                    ctx.beginPath();
                    ctx.moveTo(bx0, ph);
                    ctx.lineTo(bx0, by0 + r);
                    ctx.arcTo(bx0, by0, bx0 + r, by0, r);
                    ctx.lineTo(bx1 - r, by0);
                    ctx.arcTo(bx1, by0, bx1, by0 + r, r);
                    ctx.lineTo(bx1, ph);
                    ctx.closePath();
                    ctx.fillStyle = fillGradBl;
                    ctx.fill();

                    ctx.beginPath();
                    ctx.moveTo(bx0, ph);
                    ctx.lineTo(bx0, by0 + r);
                    ctx.arcTo(bx0, by0, bx0 + r, by0, r);
                    ctx.lineTo(bx1 - r, by0);
                    ctx.arcTo(bx1, by0, bx1, by0 + r, r);
                    ctx.lineTo(bx1, ph);
                    ctx.lineWidth = lw;
                    ctx.lineJoin = "round";
                    ctx.strokeStyle = strokeColor;
                    ctx.stroke();

                    const rx0 = fl + rimInset;
                    const rx1 = w - fr - rimInset;
                    const ry0 = rimInset;
                    const rr = Math.max(0, Math.min(r - (rimInset - half), (rx1 - rx0) / 2, ph * 0.45));
                    const rimGradBl = ctx.createLinearGradient(0, ry0, 0, ph * 0.6);
                    rimGradBl.addColorStop(0.0, overlay._cssRgba(rimColor));
                    rimGradBl.addColorStop(1.0, overlay._cssRgba(Theme.withAlpha(rimColor, 0.0)));
                    ctx.beginPath();
                    ctx.moveTo(rx0, ph * 0.58);
                    ctx.lineTo(rx0, ry0 + rr);
                    ctx.arcTo(rx0, ry0, rx0 + rr, ry0, rr);
                    ctx.lineTo(rx1 - rr, ry0);
                    ctx.arcTo(rx1, ry0, rx1, ry0 + rr, rr);
                    ctx.lineTo(rx1, ph * 0.58);
                    ctx.lineWidth = 1;
                    ctx.strokeStyle = rimGradBl;
                    ctx.stroke();
                    return;
                }

                // Upright bordered (rw > 0): zero-seam fill extending into window border + concave circular shoulder fillets
                const by0 = half;
                const byS = ph + half;
                const bottomY = ph + bExt;
                const fillGradUp = ctx.createLinearGradient(0, 0, 0, bottomY);
                fillGradUp.addColorStop(0.0, overlay._cssRgba(sheenColor));
                fillGradUp.addColorStop(0.62, overlay._cssRgba(fillColor));
                fillGradUp.addColorStop(1.0, overlay._cssRgba(fillColor));

                // Fill stays strictly inside shoulder strokes while bridging [bx0..bx1] straight to bottomY (no dividing line)
                ctx.beginPath();
                if (fl > 0) {
                    ctx.moveTo(0, byS);
                    ctx.arcTo(bx0, byS, bx0, byS - fl, fl);
                } else {
                    ctx.moveTo(bx0, bottomY);
                }
                ctx.lineTo(bx0, by0 + r);
                ctx.arcTo(bx0, by0, bx0 + r, by0, r);
                ctx.lineTo(bx1 - r, by0);
                ctx.arcTo(bx1, by0, bx1, by0 + r, r);
                if (fr > 0) {
                    ctx.lineTo(bx1, byS - fr);
                    ctx.arcTo(bx1, byS, w, byS, fr);
                    ctx.lineTo(bx1, bottomY);
                } else {
                    ctx.lineTo(bx1, bottomY);
                }
                if (fl > 0) {
                    ctx.lineTo(bx0, bottomY);
                    ctx.lineTo(0, byS);
                }
                ctx.closePath();
                ctx.fillStyle = fillGradUp;
                ctx.fill();

                // Open-bottom 3-sided border stroke continuing Niri's horizontal border seamlessly
                ctx.beginPath();
                if (fl > 0) {
                    ctx.moveTo(0, byS);
                    ctx.arcTo(bx0, byS, bx0, byS - fl, fl);
                } else {
                    ctx.moveTo(bx0, bottomY);
                }
                ctx.lineTo(bx0, by0 + r);
                ctx.arcTo(bx0, by0, bx0 + r, by0, r);
                ctx.lineTo(bx1 - r, by0);
                ctx.arcTo(bx1, by0, bx1, by0 + r, r);
                if (fr > 0) {
                    ctx.lineTo(bx1, byS - fr);
                    ctx.arcTo(bx1, byS, w, byS, fr);
                } else {
                    ctx.lineTo(bx1, bottomY);
                }
                ctx.lineWidth = lw;
                ctx.lineJoin = "round";
                ctx.lineCap = "butt";
                ctx.strokeStyle = strokeColor;
                ctx.stroke();

                // Crisp 1px inner specular highlight catching the top curved rim
                const rx0 = fl + rimInset;
                const rx1 = w - fr - rimInset;
                const ry0 = rimInset;
                const rr = Math.max(0, Math.min(r - (rimInset - half), (rx1 - rx0) / 2, ph * 0.45));
                const rimGradUp = ctx.createLinearGradient(0, ry0, 0, ph * 0.6);
                rimGradUp.addColorStop(0.0, overlay._cssRgba(rimColor));
                rimGradUp.addColorStop(1.0, overlay._cssRgba(Theme.withAlpha(rimColor, 0.0)));
                ctx.beginPath();
                ctx.moveTo(rx0, ph * 0.58);
                ctx.lineTo(rx0, ry0 + rr);
                ctx.arcTo(rx0, ry0, rx0 + rr, ry0, rr);
                ctx.lineTo(rx1 - rr, ry0);
                ctx.arcTo(rx1, ry0, rx1, ry0 + rr, rr);
                ctx.lineTo(rx1, ph * 0.58);
                ctx.lineWidth = 1;
                ctx.strokeStyle = rimGradUp;
                ctx.stroke();
            }
        }

        // Strict click-target area (fillets stay 100% click-through)
        Item {
            id: pillHitArea
            x: overlay.leftFilletR
            y: 0
            width: overlay.bodyWidth
            height: overlay.pillH

            Row {
                id: controlsRow
                anchors.centerIn: parent
                spacing: Theme.spacingXXS

                // COSMIC preset: clean 14px DIcon buttons with soft 22px circular hover states
                Row {
                    id: cosmicRow
                    visible: !overlay.isMacosStyle
                    spacing: Theme.spacingXXS
                    anchors.verticalCenter: parent.verticalCenter

                    Rectangle {
                        id: cMinBtn
                        width: 22
                        height: 22
                        radius: height / 2
                        color: cMinMouse.containsMouse ? overlay.btnHoverCol : "transparent"
                        scale: cMinMouse.pressed ? 0.86 : (cMinMouse.containsMouse ? 1.08 : 1.0)
                        anchors.verticalCenter: parent.verticalCenter

                        Behavior on scale {
                            enabled: !overlay.animationsOff
                            NumberAnimation { duration: overlay.animationsOff ? 0 : 110; easing.type: Easing.OutCubic }
                        }

                        DIcon {
                            anchors.centerIn: parent
                            name: "minimize"
                            size: 14
                            color: cMinMouse.containsMouse ? overlay.btnHoverIconCol : overlay.fgCol
                        }

                        MouseArea {
                            id: cMinMouse
                            anchors.fill: parent
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onEntered: overlay.showTooltipFor(cMinBtn, "Minimize")
                            onExited: overlay.hideTooltip()
                            onClicked: {
                                overlay.hideTooltip();
                                if (overlay.daemon && overlay.targetWindowId >= 0)
                                    overlay.daemon.minimizeWindow(overlay.targetWindowId);
                            }
                        }
                    }

                    Rectangle {
                        id: cMaxBtn
                        width: 22
                        height: 22
                        radius: height / 2
                        color: cMaxMouse.containsMouse ? overlay.btnHoverCol : "transparent"
                        scale: cMaxMouse.pressed ? 0.86 : (cMaxMouse.containsMouse ? 1.08 : 1.0)
                        anchors.verticalCenter: parent.verticalCenter

                        Behavior on scale {
                            enabled: !overlay.animationsOff
                            NumberAnimation { duration: overlay.animationsOff ? 0 : 110; easing.type: Easing.OutCubic }
                        }

                        DIcon {
                            anchors.centerIn: parent
                            name: overlay.targetIsMaximized ? "close_fullscreen" : "open_in_full"
                            size: 13
                            color: cMaxMouse.containsMouse ? overlay.btnHoverIconCol : overlay.fgCol
                        }

                        MouseArea {
                            id: cMaxMouse
                            anchors.fill: parent
                            hoverEnabled: true
                            acceptedButtons: Qt.LeftButton | Qt.RightButton
                            cursorShape: Qt.PointingHandCursor
                            onEntered: {
                                if (!overlay.snapPopoverOpen)
                                    overlay.showTooltipFor(cMaxBtn, overlay.targetIsMaximized ? "Restore Size" : "Maximize");
                                overlay._onMaxBtnEntered(cMaxBtn);
                            }
                            onExited: {
                                overlay.hideTooltip();
                                overlay._onMaxBtnExited();
                            }
                            onClicked: mouse => {
                                overlay.hideTooltip();
                                if (mouse.button === Qt.RightButton) {
                                    overlay._openSnapPopoverNow(cMaxBtn);
                                    return;
                                }
                                overlay._closeSnapPopover();
                                if (overlay.daemon && overlay.targetWindowId >= 0)
                                    overlay.daemon.maximizeWindow(overlay.targetWindowId);
                            }
                        }
                    }

                    Rectangle {
                        id: cCloseBtn
                        width: 22
                        height: 22
                        radius: height / 2
                        color: cCloseMouse.containsMouse ? overlay.closeHoverCol : "transparent"
                        border.width: (cCloseMouse.containsMouse && overlay.isBorderColorMode) ? 1 : 0
                        border.color: Theme.withAlpha(overlay.fgCol, 0.25)
                        scale: cCloseMouse.pressed ? 0.86 : (cCloseMouse.containsMouse ? 1.08 : 1.0)
                        anchors.verticalCenter: parent.verticalCenter

                        Behavior on scale {
                            enabled: !overlay.animationsOff
                            NumberAnimation { duration: overlay.animationsOff ? 0 : 110; easing.type: Easing.OutCubic }
                        }

                        DIcon {
                            anchors.centerIn: parent
                            name: "close"
                            size: 14
                            color: cCloseMouse.containsMouse ? overlay.closeHoverIconCol : overlay.fgCol
                        }

                        MouseArea {
                            id: cCloseMouse
                            anchors.fill: parent
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onEntered: overlay.showTooltipFor(cCloseBtn, "Close")
                            onExited: overlay.hideTooltip()
                            onClicked: {
                                overlay.hideTooltip();
                                if (overlay.daemon && overlay.targetWindowId >= 0)
                                    overlay.daemon.closeWindow(overlay.targetWindowId);
                            }
                        }
                    }
                }

                // macOS preset: crisp 11px traffic-light dots (Close, Minimize, Maximize)
                Row {
                    id: macosRow
                    visible: overlay.isMacosStyle
                    spacing: Theme.spacingXS
                    leftPadding: Theme.spacingXXS
                    rightPadding: Theme.spacingXXS
                    anchors.verticalCenter: parent.verticalCenter

                    readonly property bool clusterHovered: mCloseMouse.containsMouse || mMinMouse.containsMouse || mMaxMouse.containsMouse

                    Rectangle {
                        id: mCloseBtn
                        width: 11
                        height: 11
                        radius: height / 2
                        color: Theme.error
                        border.width: overlay.isBorderColorMode ? 1 : 0
                        border.color: Theme.withAlpha(overlay.fgCol, 0.28)
                        scale: mCloseMouse.pressed ? 0.86 : (mCloseMouse.containsMouse ? 1.08 : 1.0)
                        anchors.verticalCenter: parent.verticalCenter

                        Behavior on scale {
                            enabled: !overlay.animationsOff
                            NumberAnimation { duration: overlay.animationsOff ? 0 : 110; easing.type: Easing.OutCubic }
                        }

                        DIcon {
                            anchors.centerIn: parent
                            opacity: (macosRow.clusterHovered || pillHover.hovered) ? 1.0 : 0.0
                            name: "close"
                            size: 7
                            color: Theme.surface

                            Behavior on opacity {
                                enabled: !overlay.animationsOff
                                NumberAnimation { duration: overlay.animationsOff ? 0 : 110; easing.type: Easing.OutCubic }
                            }
                        }

                        MouseArea {
                            id: mCloseMouse
                            anchors.fill: parent
                            anchors.margins: -4
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onEntered: overlay.showTooltipFor(mCloseBtn, "Close")
                            onExited: overlay.hideTooltip()
                            onClicked: {
                                overlay.hideTooltip();
                                if (overlay.daemon && overlay.targetWindowId >= 0)
                                    overlay.daemon.closeWindow(overlay.targetWindowId);
                            }
                        }
                    }

                    Rectangle {
                        id: mMinBtn
                        width: 11
                        height: 11
                        radius: height / 2
                        color: Theme.warning
                        border.width: overlay.isBorderColorMode ? 1 : 0
                        border.color: Theme.withAlpha(overlay.fgCol, 0.28)
                        scale: mMinMouse.pressed ? 0.86 : (mMinMouse.containsMouse ? 1.08 : 1.0)
                        anchors.verticalCenter: parent.verticalCenter

                        Behavior on scale {
                            enabled: !overlay.animationsOff
                            NumberAnimation { duration: overlay.animationsOff ? 0 : 110; easing.type: Easing.OutCubic }
                        }

                        DIcon {
                            anchors.centerIn: parent
                            opacity: (macosRow.clusterHovered || pillHover.hovered) ? 1.0 : 0.0
                            name: "remove"
                            size: 7
                            color: Theme.surface

                            Behavior on opacity {
                                enabled: !overlay.animationsOff
                                NumberAnimation { duration: overlay.animationsOff ? 0 : 110; easing.type: Easing.OutCubic }
                            }
                        }

                        MouseArea {
                            id: mMinMouse
                            anchors.fill: parent
                            anchors.margins: -4
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onEntered: overlay.showTooltipFor(mMinBtn, "Minimize")
                            onExited: overlay.hideTooltip()
                            onClicked: {
                                overlay.hideTooltip();
                                if (overlay.daemon && overlay.targetWindowId >= 0)
                                    overlay.daemon.minimizeWindow(overlay.targetWindowId);
                            }
                        }
                    }

                    Rectangle {
                        id: mMaxBtn
                        width: 11
                        height: 11
                        radius: height / 2
                        color: Theme.success
                        border.width: overlay.isBorderColorMode ? 1 : 0
                        border.color: Theme.withAlpha(overlay.fgCol, 0.28)
                        scale: mMaxMouse.pressed ? 0.86 : (mMaxMouse.containsMouse ? 1.08 : 1.0)
                        anchors.verticalCenter: parent.verticalCenter

                        Behavior on scale {
                            enabled: !overlay.animationsOff
                            NumberAnimation { duration: overlay.animationsOff ? 0 : 110; easing.type: Easing.OutCubic }
                        }

                        DIcon {
                            anchors.centerIn: parent
                            opacity: (macosRow.clusterHovered || pillHover.hovered) ? 1.0 : 0.0
                            name: overlay.targetIsMaximized ? "close_fullscreen" : "open_in_full"
                            size: 7
                            color: Theme.surface

                            Behavior on opacity {
                                enabled: !overlay.animationsOff
                                NumberAnimation { duration: overlay.animationsOff ? 0 : 110; easing.type: Easing.OutCubic }
                            }
                        }

                        MouseArea {
                            id: mMaxMouse
                            anchors.fill: parent
                            anchors.margins: -4
                            hoverEnabled: true
                            acceptedButtons: Qt.LeftButton | Qt.RightButton
                            cursorShape: Qt.PointingHandCursor
                            onEntered: {
                                if (!overlay.snapPopoverOpen)
                                    overlay.showTooltipFor(mMaxBtn, overlay.targetIsMaximized ? "Restore Size" : "Maximize");
                                overlay._onMaxBtnEntered(mMaxBtn);
                            }
                            onExited: {
                                overlay.hideTooltip();
                                overlay._onMaxBtnExited();
                            }
                            onClicked: mouse => {
                                overlay.hideTooltip();
                                if (mouse.button === Qt.RightButton) {
                                    overlay._openSnapPopoverNow(mMaxBtn);
                                    return;
                                }
                                overlay._closeSnapPopover();
                                if (overlay.daemon && overlay.targetWindowId >= 0)
                                    overlay.daemon.maximizeWindow(overlay.targetWindowId);
                            }
                        }
                    }
                }
            }
        }
    }
    }
}
