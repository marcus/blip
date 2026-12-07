import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Wayland
import qs.Commons
import qs.Commons as Commons

// Screenshot harness. Renders the REAL BlipView against the fake bridge, in a
// plain window, with no bar and no second Omarchy shell fighting the live one.
//
// It stands in for BarWidget: BlipView asks its host for twelve things, and this
// supplies all twelve — `threads` from a genuine `bun collector.ts --deep` run,
// which in the sandbox reaches scripts/demo/fake-imsg instead of a Mac. So the
// list, the avatars, the bubbles, the link card and the share sheet are all
// produced by the shipping code paths.
//
// Run it with scripts/demo/blip-shots, never by hand: it needs the sandbox
// HOME, or the collector would read a real chat.db.
ShellRoot {
  id: shell
  readonly property bool floatingDemo: Quickshell.env("BLIP_DEMO_FLOATING") === "1"

  QtObject {
    id: host
    property var threads: []
    property bool online: true
    property string macSession: "unknown"   // "signed-out" shows the notice: `ipc call demo macsession signed-out`
    property int unread: 0
    property bool healthy: true
    property string lastError: ""
    property var readSync: null
    property var draftCache: ({})
    property var avatarCache: ({})
    property string binDir: Quickshell.env("HOME") + "/bin"
    property var pendingSends: []
    property var replyPending: []
    signal replyExited(var job, int code, string reason)
    function reconcileReplies(chat, pending) { }
    property int sendEpoch: 0
    property bool tapbacks: true
    signal tapbackExited(string chat, bool ok)
    property bool tapbackRunning: false
    property var toastAllowlist: []
    property bool toastAllowlistLoaded: true
    property bool toastAllowlistReady: true
    function reloadToastAllowlist() { }
    function runTapback(chat, argv, body) { return false }
    // The version, from the same manifest.json the shipped widget reads.
    property string version: ""
    // Clock and date patterns, as BarWidget would supply them (README defaults);
    // BLIP_DEMO_TIME_FORMAT etc. override, so a shot can show them configured.
    property string timeFormat: Quickshell.env("BLIP_DEMO_TIME_FORMAT") || "h:mm AP"
    property string dateFormat: Quickshell.env("BLIP_DEMO_DATE_FORMAT") || "MMM d"
    property string dateFormatWithYear: Quickshell.env("BLIP_DEMO_DATE_FORMAT_WITH_YEAR") || "MMM d, yyyy"
    function refresh(deep, markRead, readChat, seen, unreadChat) { collector.reload() }
    function markAllRead() { }
    function markThreadRead(chat) { }
    function markThreadUnread(chat) { }
    function conversationAct(kind, chat) { }
    function showApp() { }
    function takeTapbackFailure(chat) { return "" }

    // Synthetic call state: the demo never contacts FaceTime or Messages.
    property bool facetime: false
    property string facetimePhase: ""
    readonly property bool facetimeRunning: facetimePhase !== ""
    signal facetimeUpdated(string chat, string phase, bool ok)
    function takeFaceTimeFailure(chat) { return "" }
    function startFaceTime(chat, targetArgs) { facetimePhase = "approved"; return true }
    function stopFaceTime() { facetimePhase = "" }
    function openFaceTimeLink(url) { return true }
  }

  FileView {
    path: Qt.resolvedUrl("manifest.json").toString().replace(/^file:\/\//, "")
    onLoaded: { try { host.version = String(JSON.parse(text()).version || "") } catch (e) { host.version = "" } }
  }

  Process {
    id: collector
    property string script: Qt.resolvedUrl("collector.ts").toString().replace(/^file:\/\//, "")
    command: ["bun", script, "--deep"]
    running: true
    function reload() { if (!running) running = true }
    stdout: StdioCollector {
      onStreamFinished: {
        try {
          var d = JSON.parse(text.trim())
          if (d.ok === true) {
            host.threads = Array.isArray(d.threads) ? d.threads : []
            host.unread = host.threads.reduce(function (n, t) { return n + (Number(t.unread) || 0) }, 0)
            host.online = true
          }
        } catch (e) { console.log("demo collector: " + e) }
      }
    }
  }

  Loader {
    id: appLoader
    active: shell.floatingDemo
    source: Qt.resolvedUrl("BlipWindow.qml")
    onLoaded: { item.hostWidget = host; item.requestShow() }
  }
  IpcHandler {
    target: "chrome"
    function state(): string {
      var w = appLoader.item
      return JSON.stringify({visible:w ? w.visible : false,address:w ? w.ourAddress() : "",maximized:w ? w.maximized : false})
    }
    function action(action: string): string { appLoader.item.windowAction(action); return "requested" }
    function close(): string { appLoader.item.closeWindow(); return "closed" }
  }

  QtObject {
    id: previewChrome
    property bool focused: true
    function closeWindow() { }
    function windowAction(action) { }
    function startSystemMove() { }
  }

  // A layer-shell panel, not a FloatingWindow: Hyprland TILES a floating
  // window to whatever the layout wants (1253x1375 here), and every shot came
  // out half empty. A layer surface is exactly the size asked for, at the
  // position asked for, so `grim -g` frames it identically every run.
  PanelWindow {
    id: win
    color: "transparent"
    // OVERLAY, above every panel and desk: a full-screen Infomarchy desk on
    // the "top" layer sat over this surface and four README screenshots
    // captured the desktop instead of Blip (2026-09-05). The crop is fixed;
    // what is under it must be ours.
    WlrLayershell.layer: WlrLayer.Overlay
    WlrLayershell.namespace: "blip-demo"
    exclusionMode: ExclusionMode.Ignore
    anchors { top: true; left: true }
    margins { top: win.originY; left: win.originX }
    readonly property int originX: 220
    readonly property int originY: 140
    /** narrow = the bar popout (one column); wide = the app window (two). */
    property bool narrow: false
    property int demoWidth: 1040
    property int demoHeight: 720
    implicitWidth: narrow ? 560 : demoWidth
    implicitHeight: demoHeight
    visible: !shell.floatingDemo

    Rectangle {
      anchors.fill: parent
      color: Commons.Color.background
      radius: Style.space(12)

    BlipView {
      id: view
      anchors.fill: parent
      anchors.margins: win.narrow ? Style.space(12) : 0
      hostWidget: host
      surfaceOpen: true
      audioMuted: true          // never make QA playback audible
      readActive: false          // a screenshot must never move a read mark
      splitView: !win.narrow
      windowChrome: win.narrow ? null : previewChrome
      foreground: Commons.Color.foreground
      urgent: Commons.Color.urgent
      themeFont: Style.font.family
    }

    }

    // Drive the shot from outside: `qs -p <demo shell> ipc call demo open <chat>`
    IpcHandler {
      target: "demo"
      function open(chat: string): string {
        for (var i = 0; i < host.threads.length; i++) {
          if (String(host.threads[i].chat) === chat) { view.openThread(host.threads[i]); return "opened" }
        }
        return "unknown chat"
      }
      function list(): string { view.resetToList(); return "list" }
      function size(w: int, h: int): string { win.demoWidth = Math.max(720, w); win.demoHeight = Math.max(480, h); return "resized" }
      function dismiss(): string { view.catchEscape(); return "closed" }
      function menu(): string {
        function find(item) {
          if (item.objectName === "blipConversationActions") return item
          var children = item.children || []
          for (var i = 0; i < children.length; i++) { var found = find(children[i]); if (found) return found }
          return null
        }
        view.openContactMenu(view.active, find(view)); return "opened"
      }
      function emoji(): string { view.openEmojiPicker(); return "opened" }
      function mode(m: string): string { win.narrow = (m === "narrow"); return m }
      function share(url: string): string { return view.shareLink(url) }
      function snapshot(): string { return JSON.stringify({background:view.backgroundUrl,chat:view.backgroundChat,note:view.note,bubbles:view.bubbles.length,busy:view.backgroundBusy,pending:view.backgroundReloadPending}) }
      function audio(id: string): string {
        for (var i = 0; i < view.bubbles.length; i++) {
          var atts = view.bubbles[i].attachments || []
          for (var j = 0; j < atts.length; j++) if (String(atts[j].id) === id) {
            view.toggleAudio(atts[j]); return "toggled"
          }
        }
        return "unknown attachment"
      }
      function audioState(): string {
        var states = []
        function visit(item) {
          if (String(item.objectName || "").indexOf("blipAudio:") === 0)
            states.push({id:item.objectName,position:item.positionMs,duration:item.totalDurationMs,playing:item.actuallyPlaying,ready:item.ready,seekable:item.seekable,failed:item.decodeFailed})
          var children = item.children || []
          for (var i = 0; i < children.length; i++) visit(children[i])
        }
        visit(view)
        return JSON.stringify({intent:view.playingAudio,playing:view.audioPlaying,pending:view.pendingAudioId,states:states})
      }
      function threads(): string { return String(host.threads.length) }
      function macsession(state: string): string { host.macSession = state; return state }
      function facetime(state: string): string {
        host.facetime = state !== "off"
        host.facetimePhase = state === "active" ? "approved" : ""
        return state
      }
      function readsync(state: string): string {
        if (state === "locked") host.readSync = { pending: 1, reason: "locked", label: "Read sync paused (1)", detail: "Read updates are queued and will sync when unlocked. The Mac's screen is locked, so System Events can reach no window; unlock it, or set System Settings ▸ Lock Screen ▸ Start Screen Saver when inactive to Never (README, Keeping the Mac awake)" }
        else if (state === "pending") host.readSync = { pending: 2, reason: "pending", label: "Read sync pending (2)", detail: "2 read updates are queued and retrying automatically." }
        else host.readSync = null
        return state
      }
    }
  }
}
