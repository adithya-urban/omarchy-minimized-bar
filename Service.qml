import QtQuick
import Quickshell
import Quickshell.Hyprland
import qs.Commons
import qs.Commons as Commons

Item {
  id: root

  property var shell: null
  property var manifest: null

  readonly property string minimizedWorkspace: "special:minimized"

  Commons.Translations {
    id: strings
    directory: Qt.resolvedUrl("i18n")
  }

  property var windowByAddress: ({})
  property var pendingNoAnimUnsets: []
  property int lastMinimizedCount: 0
  property bool initialized: false

  property alias minimizedModel: minimizedModel
  ListModel { id: minimizedModel }

  function sanitizeText(value, maxLen) {
    var text = String(value || "").replace(/[\u0000-\u001F\u007F]/g, " ").trim()
    if (maxLen > 0 && text.length > maxLen)
      return text.slice(0, maxLen - 1) + "…"
    return text
  }

  function normalizeAddress(addr) {
    var address = String(addr || "").trim()
    if (address && address.indexOf("0x") !== 0) address = "0x" + address
    return /^0x[0-9a-f]+$/i.test(address) ? address : ""
  }

  readonly property var terminalEntries: {
    var values = DesktopEntries.applications.values
    var out = []
    for (var i = 0; i < values.length; i++) {
      var entry = values[i]
      if (entry.runInTerminal || String(entry.execString || "").indexOf("--app-id=") >= 0)
        out.push(entry)
    }
    return out
  }

  readonly property var webAppEntries: {
    var values = DesktopEntries.applications.values
    var out = []
    for (var i = 0; i < values.length; i++) {
      var entry = values[i]
      if (String(entry.startupClass || "").indexOf("chrome-") === 0)
        out.push(entry)
    }
    return out
  }

  function entryForAppId(appId) {
    var raw = String(appId || "").trim()
    if (!raw) return null
    var direct = DesktopEntries.heuristicLookup(raw)
    if (direct) return direct

    var lower = raw.toLowerCase()
    for (var i = 0; i < root.webAppEntries.length; i++) {
      var web = root.webAppEntries[i]
      if (String(web.startupClass || "").toLowerCase() === lower) return web
    }

    for (var j = 0; j < root.terminalEntries.length; j++) {
      var term = root.terminalEntries[j]
      var execStr = String(term.execString || "")
      if (execStr.indexOf("--app-id=" + raw) >= 0) return term
    }

    return null
  }

  function iconFor(entry, appId) {
    var candidates = []
    if (entry && entry.icon) candidates.push(String(entry.icon))
    if (entry && entry.id) candidates.push(String(entry.id))
    if (appId) {
      candidates.push(String(appId))
      candidates.push(String(appId).toLowerCase())
    }
    for (var i = 0; i < candidates.length; i++) {
      if (!candidates[i]) continue
      var resolved = Quickshell.iconPath(candidates[i], true)
      if (resolved && resolved.length > 0) return resolved
    }
    return Quickshell.iconPath("application-x-executable", true) || ""
  }

  readonly property var minimizedWindows: {
    var appsRevision = DesktopEntries.applications.values.length
    var toplevels = Hyprland.toplevels.values
    var list = []

    for (var i = 0; i < toplevels.length; i++) {
      var hyprToplevel = toplevels[i]
      var workspace = hyprToplevel.workspace
      if (!workspace || workspace.name !== root.minimizedWorkspace) continue

      var wayland = hyprToplevel.wayland
      var address = root.normalizeAddress(hyprToplevel.address)
      if (!address) continue

      var appId = wayland && wayland.appId ? String(wayland.appId) : ""
      var entry = root.entryForAppId(appId)
      var rawTitle = wayland && wayland.title ? String(wayland.title) : ""
      var label = root.sanitizeText(
        (entry && entry.name) ? entry.name : (rawTitle || appId || strings.t("tooltip.unknown")),
        64
      )
      var title = root.sanitizeText(rawTitle, 80)
      var tooltip = title && title !== label ? (label + " — " + title) : label

      list.push({
        address: address,
        appId: appId,
        label: label,
        tooltip: tooltip,
        iconSource: root.iconFor(entry, appId),
        toplevel: wayland
      })
    }

    return list
  }

  onMinimizedWindowsChanged: syncModel()
  Component.onCompleted: {
    syncModel()
    root.initialized = true
  }

  function syncModel() {
    var list = root.minimizedWindows
    var map = ({})
    for (var i = 0; i < list.length; i++) {
      var item = list[i]
      map[item.address] = item
      var row = {
        address: item.address,
        label: item.label,
        tooltip: item.tooltip,
        iconSource: item.iconSource
      }
      if (i < minimizedModel.count && minimizedModel.get(i).address === item.address) {
        minimizedModel.set(i, row)
      } else {
        var found = -1
        for (var j = i + 1; j < minimizedModel.count; j++) {
          if (minimizedModel.get(j).address === item.address) { found = j; break }
        }
        if (found >= 0) {
          minimizedModel.move(found, i, 1)
          minimizedModel.set(i, row)
        } else {
          minimizedModel.insert(i, row)
        }
      }
    }
    if (minimizedModel.count > list.length)
      minimizedModel.remove(list.length, minimizedModel.count - list.length)
    root.windowByAddress = map

    if (root.initialized && list.length > root.lastMinimizedCount)
      root.peekOnFocusedScreen()
    root.lastMinimizedCount = list.length
  }

  function peekOnFocusedScreen() {
    var focused = Hyprland.focusedMonitor
    var windows = barWindows.instances
    for (var i = 0; i < windows.length; i++) {
      var win = windows[i]
      if (!focused || (win.monitor && win.monitor.name === focused.name))
        win.holdOpenBriefly()
    }
  }

  function scheduleNoAnimUnset(address) {
    if (pendingNoAnimUnsets.indexOf(address) < 0)
      pendingNoAnimUnsets = pendingNoAnimUnsets.concat([address])
    noAnimUnsetTimer.restart()
  }

  function flushNoAnimUnsets() {
    noAnimUnsetTimer.stop()
    var addresses = pendingNoAnimUnsets
    pendingNoAnimUnsets = []
    for (var i = 0; i < addresses.length; i++) {
      Hyprland.dispatch(
        "hl.dsp.window.set_prop({ prop = \"no_anim\", value = \"unset\", window = \"address:" + addresses[i] + "\" })"
      )
    }
  }

  Component.onDestruction: flushNoAnimUnsets()

  Connections {
    target: Hyprland
    function onRawEvent(event) {
      if (event && String(event.name) === "fullscreen")
        Hyprland.refreshToplevels()
    }
  }

  Timer {
    id: noAnimUnsetTimer
    interval: 400
    repeat: false
    onTriggered: root.flushNoAnimUnsets()
  }

  function restoreWindow(address, preferredWorkspaceId) {
    var cleanAddr = root.normalizeAddress(address)
    if (!cleanAddr) return

    var workspaceId = preferredWorkspaceId
    if (!(workspaceId >= 1)) {
      var monitor = Hyprland.focusedMonitor
      workspaceId = monitor && monitor.activeWorkspace ? monitor.activeWorkspace.id : -1
    }
    if (!(workspaceId >= 1)) return

    var target = "window = \"address:" + cleanAddr + "\""
    Hyprland.dispatch("hl.dsp.window.set_prop({ prop = \"no_anim\", value = \"1\", " + target + " })")
    Hyprland.dispatch("hl.dsp.window.move({ workspace = \"" + workspaceId + "\", " + target + " })")
    scheduleNoAnimUnset(cleanAddr)
    Hyprland.dispatch("hl.dsp.focus({ " + target + " })")
    Hyprland.dispatch("hl.dsp.window.alter_zorder({ mode = \"top\", " + target + " })")
  }

  function closeWindow(address) {
    var cleanAddr = root.normalizeAddress(address)
    var item = cleanAddr ? root.windowByAddress[cleanAddr] : null
    if (item && item.toplevel) item.toplevel.close()
  }

  Variants {
    id: barWindows
    model: Quickshell.screens

    delegate: Component {
      BarWindow {
        required property var modelData

        screen: modelData
        service: root
        strings: strings
      }
    }
  }
}
