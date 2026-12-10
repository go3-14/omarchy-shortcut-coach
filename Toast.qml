import QtQuick
import Quickshell
import Quickshell.Wayland
import qs.Commons as Commons
import qs.Ui
import "Promoter.js" as Promoter

// Small themed shortcut toast. Follows Omarchy's active theme tokens and
// animation settings automatically.
Item {
  id: root

  property var shell: null
  property int duration: 3500
  // top-left | top-center | top-right | bottom-left | bottom-center | bottom-right
  property string position: "bottom-right"
  property bool showCount: true

  property bool opened: false
  property var chips: []
  property string description: ""
  property int count: 0

  Commons.Translations {
    id: strings
    directory: Qt.resolvedUrl("i18n")
  }

  readonly property string vertical: position.indexOf("top") === 0 ? "top" : "bottom"
  readonly property string horizontal: position.indexOf("-left") > 0 ? "left" : (position.indexOf("-right") > 0 ? "right" : "center")

  readonly property string barPosition: shell && shell.barConfig ? String(shell.barConfig.position || "top") : "top"
  readonly property bool barVisible: shell && shell.bar ? !shell.bar.barHidden : true
  readonly property int barSize: shell && shell.bar && barVisible ? Math.max(0, shell.bar.barSize) : Commons.Style.bar.sizeHorizontal

  function margin(edge) {
    return Commons.Style.space(14) + (barPosition === edge && barVisible ? barSize + Commons.Style.gapsOut : 0)
  }

  readonly property int edgeMargin: margin(vertical)
  readonly property int sideMargin: margin(horizontal)
  readonly property int pad: Commons.Style.space(12)
  readonly property int slide: Commons.Style.space(8)

  function show(combo, text, times) {
    chips = Promoter.chips(combo)
    description = String(text || "")
    count = times || 0
    opened = true
    hideTimer.restart()
  }

  function showSuggestion(appName, times) {
    chips = [strings.t("toast.noBind")]
    description = strings.t("toast.bindHint").arg(String(appName || ""))
    count = times || 0
    opened = true
    hideTimer.restart()
  }

  function hide() {
    opened = false
    hideTimer.stop()
  }

  Timer {
    id: hideTimer
    interval: root.duration
    onTriggered: root.opened = false
  }

  PanelWindow {
    id: panel
    visible: root.opened || card.opacity > 0.01
    anchors { top: true; bottom: true; left: true; right: true }
    color: "transparent"
    WlrLayershell.namespace: "shortcut-coach"
    WlrLayershell.layer: WlrLayer.Overlay
    WlrLayershell.keyboardFocus: WlrKeyboardFocus.None
    exclusionMode: ExclusionMode.Ignore
    // Click-through overlay: never steals focus or blocks pointer events.
    mask: Region {}

    BorderSurface {
      id: card
      x: root.horizontal === "left" ? root.sideMargin
        : root.horizontal === "right" ? panel.width - card.width - root.sideMargin
        : Math.round((panel.width - card.width) / 2)
      y: root.vertical === "bottom"
        ? panel.height - card.height - root.edgeMargin + (root.opened ? 0 : root.slide)
        : root.edgeMargin - (root.opened ? 0 : root.slide)
      width: card.borderLeft + root.pad + row.implicitWidth + root.pad + card.borderRight
      height: card.borderTop + root.pad + row.implicitHeight + root.pad + card.borderBottom
      color: Commons.Util.alpha(Commons.Color.popups.background, 0.97)
      borderSpec: Commons.Border.surfaceSpec("popups", "border", Commons.Color.popups.border, Math.max(1, Commons.Style.space(2)))
      radius: Commons.Style.cornerRadius
      opacity: root.opened ? 1 : 0
      scale: root.opened ? 1 : 0.97

      Behavior on opacity {
        NumberAnimation {
          duration: Commons.Style.duration(root.opened ? 180 : 120)
          easing.type: Easing.OutCubic
        }
      }
      Behavior on scale {
        NumberAnimation {
          duration: Commons.Style.duration(root.opened ? 180 : 120)
          easing.type: Easing.Bezier
          easing.bezierCurve: Commons.Style.easeOut
        }
      }
      Behavior on y {
        NumberAnimation {
          duration: Commons.Style.duration(root.opened ? 180 : 120)
          easing.type: Easing.Bezier
          easing.bezierCurve: Commons.Style.easeOut
        }
      }

      Row {
        id: row
        x: card.borderLeft + root.pad
        y: card.borderTop + root.pad
        spacing: Commons.Style.space(10)

        Text {
          anchors.verticalCenter: parent.verticalCenter
          textFormat: Text.PlainText
          text: "󰌌"
          font.family: Commons.Style.font.family
          font.pixelSize: Commons.Style.font.displayLarge * 0.75
          color: Commons.Color.accent
        }

        Row {
          anchors.verticalCenter: parent.verticalCenter
          spacing: Commons.Style.space(4)
          Repeater {
            model: root.chips
            delegate: Row {
              required property string modelData
              required property int index
              spacing: Commons.Style.space(4)

              Text {
                visible: index > 0
                anchors.verticalCenter: parent.verticalCenter
                textFormat: Text.PlainText
                text: "+"
                font.family: Commons.Style.font.family
                font.pixelSize: Commons.Style.font.bodySmall
                color: Commons.Util.alpha(Commons.Color.popups.text, 0.5)
              }

              Rectangle {
                anchors.verticalCenter: parent.verticalCenter
                width: label.implicitWidth + Commons.Style.space(12)
                height: label.implicitHeight + Commons.Style.space(6)
                radius: Math.min(Commons.Style.cornerRadius, Commons.Style.space(4))
                color: Commons.Util.alpha(Commons.Color.accent, 0.12)
                border.width: 1
                border.color: Commons.Util.alpha(Commons.Color.accent, 0.6)

                Text {
                  id: label
                  anchors.centerIn: parent
                  textFormat: Text.PlainText
                  text: modelData
                  font.family: Commons.Style.font.family
                  font.pixelSize: Commons.Style.font.body
                  font.bold: true
                  color: Commons.Color.popups.text
                }
              }
            }
          }
        }

        Text {
          anchors.verticalCenter: parent.verticalCenter
          textFormat: Text.PlainText
          text: root.description
          font.family: Commons.Style.font.family
          font.pixelSize: Commons.Style.font.title
          color: Commons.Color.popups.text
          elide: Text.ElideRight
          maximumLineCount: 1
          width: Math.min(implicitWidth, Commons.Style.space(260))
        }

        Text {
          visible: root.showCount && root.count > 1
          anchors.verticalCenter: parent.verticalCenter
          textFormat: Text.PlainText
          text: strings.t("toast.count").arg(Commons.I18n.formatNumber(root.count))
          font.family: Commons.Style.font.family
          font.pixelSize: Commons.Style.font.bodySmall
          color: Commons.Util.alpha(Commons.Color.popups.text, 0.5)
        }
      }
    }
  }
}
