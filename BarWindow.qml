import QtQuick
import Quickshell
import Quickshell.Hyprland
import Quickshell.Wayland
import qs.Commons
import qs.Commons as Commons
import qs.Ui

PanelWindow {
  id: window

  property var service: null
  property var strings: null

  readonly property var monitor: Hyprland.monitorFor(screen)
  readonly property var workspace: monitor ? monitor.activeWorkspace : null
  readonly property int workspaceId: workspace ? workspace.id : -1
  readonly property int itemCount: service ? service.minimizedModel.count : 0
  readonly property bool hasMinimized: itemCount > 0

  readonly property int fullscreenMode: currentFullscreenMode()

  function currentFullscreenMode() {
    var mode = 0
    var toplevels = Hyprland.toplevels.values
    for (var i = 0; i < toplevels.length; i++) {
      var toplevel = toplevels[i]
      if (!toplevel.workspace || toplevel.workspace.id !== workspaceId) continue
      var ipc = toplevel.lastIpcObject
      mode = Math.max(mode, ipc && ipc.fullscreen ? ipc.fullscreen : 0)
    }
    return mode
  }

  readonly property bool shown: hasMinimized && fullscreenMode < 2

  property bool revealed: false
  property bool holdOpen: false
  property string menuAddress: ""
  property Item menuSlot: null
  readonly property bool menuOpen: menuAddress !== ""
  readonly property bool tucked: !(revealed || holdOpen || menuOpen)
  readonly property bool contentShown: shown && !tucked

  readonly property int gap: Style.spacing.sm
  readonly property int iconSize: Math.round(32 * Style.fontScale)
  readonly property int cardSize: iconSize + Style.spacing.md * 2
  readonly property int closeSize: Math.max(16, Math.round(iconSize * 0.48))
  readonly property int badgeOverhang: Math.round(closeSize * 0.28)
  readonly property int slotWidth: cardSize + badgeOverhang
  readonly property int slotHeight: cardSize + badgeOverhang
  readonly property int menuRoom: Math.max(Style.space(140), contextMenu.width) + gap * 2

  function holdOpenBriefly() {
    if (!window.shown) return
    window.holdOpen = true
    holdTimer.restart()
  }

  function openMenu(address, slot) {
    window.menuAddress = String(address || "")
    window.menuSlot = slot
  }

  function closeMenu() {
    window.menuAddress = ""
    window.menuSlot = null
    hideTimer.restart()
  }

  onShownChanged: {
    if (shown) return
    window.revealed = false
    window.holdOpen = false
    window.closeMenu()
  }

  onHasMinimizedChanged: {
    if (!hasMinimized) {
      window.revealed = false
      window.holdOpen = false
      window.closeMenu()
    }
  }

  Connections {
    target: window.service
    function onWindowByAddressChanged() {
      if (window.menuAddress !== "" && (!window.service || !window.service.windowByAddress[window.menuAddress]))
        window.closeMenu()
    }
  }

  visible: window.hasMinimized
  color: "transparent"
  WlrLayershell.namespace: "omarchy-minimized-bar"
  WlrLayershell.layer: WlrLayer.Top
  WlrLayershell.keyboardFocus: WlrKeyboardFocus.None
  exclusionMode: ExclusionMode.Normal
  exclusiveZone: 0

  anchors {
    top: true
    bottom: true
    right: true
    left: false
  }

  implicitWidth: window.gap + window.slotWidth + window.menuRoom

  mask: Region {
    item: window.contentShown ? stackContainer : null

    Region { item: window.shown ? edgeTrigger : null }
    Region { item: contextMenu.visible ? contextMenu : null }
  }

  Timer {
    id: holdTimer
    interval: 1100
    repeat: false
    onTriggered: {
      window.holdOpen = false
      hideTimer.restart()
    }
  }

  Timer {
    id: hideTimer
    interval: 150
    repeat: false
    onTriggered: {
      if (!stackHover.hovered && !edgeHover.hovered && !window.menuOpen && !window.holdOpen)
        window.revealed = false
    }
  }

  Item {
    id: edgeTrigger

    readonly property int margin: window.tucked ? Math.max(Style.space(48), Math.round(window.cardSize / 2)) : Math.round(window.cardSize / 2)
    readonly property int depth: window.tucked ? Style.space(8) : window.gap + stackContainer.width + Style.space(10)

    x: window.width - depth
    y: Math.max(0, stackContainer.y - margin)
    width: depth
    height: Math.min(window.height - y, stackContainer.height + margin * 2)

    HoverHandler {
      id: edgeHover
      onHoveredChanged: {
        if (hovered) window.revealed = true
        else hideTimer.restart()
      }
    }
  }

  HyprlandFocusGrab {
    active: window.menuOpen
    windows: [window]
    onCleared: window.closeMenu()
  }

  Item {
    id: stackContainer

    readonly property real tuckTarget: window.tucked ? (stackContainer.width + window.gap) : 0
    property real tuck: tuckTarget

    onTuckTargetChanged: {
      tuckAnim.stop()
      if (window.shown) {
        tuckAnim.to = tuckTarget
        tuckAnim.start()
      } else {
        tuck = tuckTarget
      }
    }

    Component.onCompleted: tuck = tuckTarget

    NumberAnimation {
      id: tuckAnim
      target: stackContainer
      property: "tuck"
      duration: Style.duration(tuckAnim.to > 0 ? 120 : 180)
      easing.type: Easing.OutCubic
    }

    width: slotsColumn.implicitWidth
    height: slotsColumn.implicitHeight

    Behavior on height {
      NumberAnimation {
        duration: Style.duration(180)
        easing.type: Easing.OutCubic
      }
    }

    x: window.width - width - window.gap + tuck
    y: Math.round((window.height - height) / 2)
    opacity: Math.max(0, Math.min(1, 1 - (tuck / Math.max(1, width + window.gap))))

    HoverHandler {
      id: stackHover
      onHoveredChanged: {
        if (!hovered) hideTimer.restart()
      }
    }

    Column {
      id: slotsColumn
      width: window.slotWidth
      spacing: Style.spacing.sm

      Repeater {
        model: window.service ? window.service.minimizedModel : null

        delegate: Item {
          id: slot

          required property string address
          required property string label
          required property string tooltip
          required property string iconSource

          readonly property bool slotHovered: slotMouse.containsMouse || closeMouse.containsMouse

          width: window.slotWidth
          height: window.slotHeight

          BorderSurface {
            id: card

            x: 0
            y: window.badgeOverhang
            width: window.cardSize
            height: window.cardSize
            radius: Style.cornerRadius
            color: Commons.Color.popups.background
            borderSpec: Border.surfaceSpec("popups", "border", Commons.Color.popups.border, Style.normalBorderWidth)
            scale: slotMouse.pressed ? 0.94 : (slot.slotHovered ? 1.06 : 1.0)

            Behavior on scale {
              NumberAnimation {
                duration: Style.duration(120)
                easing.type: Easing.OutCubic
              }
            }

            Rectangle {
              anchors.fill: parent
              anchors.margins: Style.normalBorderWidth
              radius: Math.max(2, card.radius - Style.normalBorderWidth)
              color: slot.slotHovered || window.menuAddress === slot.address ? Style.hoverFill : "transparent"
            }

            Item {
              anchors.centerIn: parent
              width: window.iconSize
              height: window.iconSize

              Image {
                id: iconImage
                anchors.fill: parent
                source: slot.iconSource
                sourceSize: Qt.size(window.iconSize * 2, window.iconSize * 2)
                fillMode: Image.PreserveAspectFit
                asynchronous: true
                smooth: true
                mipmap: true
                visible: status === Image.Ready
              }

              Text {
                anchors.centerIn: parent
                visible: iconImage.status !== Image.Ready
                textFormat: Text.PlainText
                text: "󰖯"
                color: Commons.Color.popups.text
                font.family: Style.font.family
                font.pixelSize: Math.round(window.iconSize * 0.72)
              }
            }

            MouseArea {
              id: slotMouse
              anchors.fill: parent
              hoverEnabled: true
              cursorShape: Qt.PointingHandCursor
              acceptedButtons: Qt.LeftButton | Qt.RightButton

              onClicked: function(event) {
                if (event.button === Qt.RightButton) {
                  if (window.menuAddress === slot.address) window.closeMenu()
                  else window.openMenu(slot.address, card)
                  return
                }
                window.closeMenu()
                if (window.service)
                  window.service.restoreWindow(slot.address, window.workspaceId)
              }
            }

            PanelToolTip {
              visible: slotMouse.containsMouse && !closeMouse.containsMouse && !window.menuOpen
              text: window.strings ? window.strings.t("tooltip.restore").arg(slot.tooltip) : slot.tooltip
            }
          }

          Rectangle {
            id: closeBadge
            x: card.x + card.width - width + window.badgeOverhang
            y: card.y - window.badgeOverhang
            width: window.closeSize
            height: window.closeSize
            radius: width / 2
            visible: !window.menuOpen
            scale: closeMouse.pressed ? 0.9 : (closeMouse.containsMouse ? 1.12 : 1.0)
            color: closeMouse.containsMouse ? Commons.Color.urgent : Commons.Color.popups.background
            border.width: Style.normalBorderWidth
            border.color: closeMouse.containsMouse ? Commons.Color.urgent : Commons.Color.popups.border

            Behavior on scale {
              NumberAnimation {
                duration: Style.duration(120)
                easing.type: Easing.OutCubic
              }
            }

            Text {
              anchors.centerIn: parent
              textFormat: Text.PlainText
              text: "×"
              color: closeMouse.containsMouse ? Commons.Color.popups.background : Commons.Color.popups.text
              font.family: Style.font.family
              font.pixelSize: Math.max(10, Math.round(closeBadge.width * 0.72))
              font.bold: true
            }

            MouseArea {
              id: closeMouse
              anchors.fill: parent
              hoverEnabled: true
              cursorShape: Qt.PointingHandCursor
              acceptedButtons: Qt.LeftButton
              onClicked: {
                window.closeMenu()
                if (window.service)
                  window.service.closeWindow(slot.address)
              }
            }

            PanelToolTip {
              visible: closeMouse.containsMouse && !window.menuOpen
              text: window.strings ? window.strings.t("menu.close") : "Close"
            }
          }
        }
      }
    }
  }

  BorderSurface {
    id: contextMenu

    function menuY() {
      if (!window.menuSlot) return stackContainer.y
      var center = window.menuSlot.mapToItem(window.contentItem, 0, window.menuSlot.height / 2).y
      return Math.max(window.gap, Math.min(window.height - height - window.gap, Math.round(center - height / 2)))
    }

    visible: window.menuOpen && window.contentShown
    padding: Style.spacing.sm
    width: Math.max(Style.space(130), Math.ceil(Math.max(restoreRow.contentWidth, closeRow.contentWidth)) + contentLeftInset + contentRightInset)
    height: menuColumn.implicitHeight + contentTopInset + contentBottomInset
    x: stackContainer.x - width - window.gap
    y: menuY()
    radius: Style.cornerRadius
    color: Commons.Color.popups.background
    borderSpec: Border.surfaceSpec("popups", "border", Commons.Color.popups.border, Style.normalBorderWidth)

    Column {
      id: menuColumn
      x: contextMenu.contentLeftInset
      y: contextMenu.contentTopInset
      width: contextMenu.width - contextMenu.contentLeftInset - contextMenu.contentRightInset

      PopupMenuRow {
        id: restoreRow
        text: window.strings ? window.strings.t("menu.restore") : "Restore"
        onTriggered: {
          var targetAddr = window.menuAddress
          window.closeMenu()
          if (window.service && targetAddr)
            window.service.restoreWindow(targetAddr, window.workspaceId)
        }
      }

      PopupMenuRow {
        id: closeRow
        text: window.strings ? window.strings.t("menu.close") : "Close"
        onTriggered: {
          var targetAddr = window.menuAddress
          window.closeMenu()
          if (window.service && targetAddr)
            window.service.closeWindow(targetAddr)
        }
      }
    }
  }
}
