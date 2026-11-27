import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import Quickshell
import Quickshell.Io
import qs.Commons
import qs.Commons as Commons
import qs.Ui

Panel {
  id: root
  moduleName: "io.github.aesthytik.porch-mail"
  ipcTarget: "io.github.aesthytik.porch-mail"
  manageIpc: false

  Commons.Translations { id: strings; directory: Qt.resolvedUrl("i18n") }

  // ---- state from status.py ----
  property string mailState: "loading"     // loading | ok | offline
  property string errorText: ""
  property int newCount: 0
  property int importantCount: 0
  property int awaiting: 0
  property var inboxThreads: []
  property int newsletters: 0
  property int updates: 0
  property int gateSenders: 0
  property int gateWaiting: 0
  property var gateList: []
  property int queueCount: 0
  property var queueThreads: []
  property string licenceText: ""
  property string licenceState: ""

  readonly property int refreshIntervalSec: Math.max(15, Math.min(3600, parseInt(setting("refreshIntervalSec", 60), 10) || 60))
  readonly property string helperPath: Qt.resolvedUrl("status.py").toString().replace(/^file:\/\//, "")

  readonly property color foreground: bar ? bar.foreground : Commons.Color.foreground
  readonly property color urgent: bar ? bar.urgent : Commons.Color.urgent
  readonly property color dim: Qt.darker(foreground, 1.55)
  readonly property string fontFamily: bar ? bar.fontFamily : Style.font.family
  readonly property bool healthy: mailState === "ok"

  function refresh() {
    if (statusProc.running) return
    statusProc.running = true
  }

  readonly property string openHelperPath: Qt.resolvedUrl("open.py").toString().replace(/^file:\/\//, "")

  function openThread(id) {
    if (!id) { openApp(); return }
    Quickshell.execDetached(["python3", "-I", root.openHelperPath, String(id)])
    root.close()
  }

  function openApp() {
    Quickshell.execDetached(["uwsm-app", "--", "env", "GDK_BACKEND=x11", "porch-mail"])
    root.close()
  }

  function apply(raw) {
    var d
    try { d = JSON.parse(String(raw || "")) } catch (e) { mailState = "offline"; errorText = "Bad output from status.py"; return }
    mailState = String(d.state || "offline")
    errorText = String(d.error || "")
    if (mailState !== "ok") return
    var c = d.counts || {}
    newCount = Number(c.inboxNew || 0)
    importantCount = Number(c.important || 0)
    awaiting = Number(c.awaiting || 0)
    newsletters = Number(c.newsletters || 0)
    updates = Number(c.updates || 0)
    gateSenders = Number(c.gateSenders || 0)
    gateWaiting = Number(c.gateWaiting || 0)
    queueCount = Number(c.queue || 0)
    inboxThreads = d.inbox || []
    gateList = d.gate || []
    queueThreads = d.queue || []
    var lic = d.licence || {}
    licenceText = String(lic.text || "")
    licenceState = String(lic.state || "")
  }

  implicitWidth: button.implicitWidth
  implicitHeight: button.implicitHeight

  onOpenedChanged: if (opened) {
    refresh()
    Qt.callLater(function() { if (panel.loadedContent) panel.loadedContent.forceActiveFocus() })
  }

  Process {
    id: statusProc
    running: false
    command: ["python3", "-I", root.helperPath]
    stdout: StdioCollector { id: out; waitForEnd: true }
    onExited: function(code) { root.apply(out.text) }
  }

  Timer {
    interval: root.refreshIntervalSec * 1000
    repeat: true
    running: true
    triggeredOnStart: true
    onTriggered: root.refresh()
  }

  ShellIpc {
    target: root.ipcTarget
    function open(): void { root.open() }
    function close(): void { root.close() }
    function toggle(): void { root.toggle() }
    function refresh(): string { root.refresh(); return "ok" }
    function status(): string { return root.mailState + " new=" + root.newCount + " gate=" + root.gateWaiting + " queue=" + root.queueCount }
  }

  // ---- bar icon: envelope + new-mail count ----
  BarIconButton {
    id: button
    anchors.fill: parent
    bar: root.bar
    text: root.newCount > 0 ? "󰇮" : "󰇯"
    labelText: root.healthy && root.newCount > 0 ? Commons.I18n.formatNumber(root.newCount) : ""
    foreground: !root.healthy ? Qt.darker(root.barForeground, 1.55)
              : root.importantCount > 0 ? root.urgent : root.barForeground
    onPressed: function(buttonCode) {
      if (buttonCode === Qt.RightButton) root.refresh()
      else if (buttonCode === Qt.MiddleButton) root.openApp()
      else root.toggle()
    }
  }

  KeyboardPanel {
    id: panel
    anchorItem: button
    owner: root
    bar: root.bar
    open: root.opened
    focusTarget: panel.loadedContent
    contentWidth: panel.fittedContentWidth(Style.space(400))
    contentHeight: panel.fittedContentHeight(panel.loadedContentHeight, Style.space(600))

    content: PanelKeyCatcher {
      implicitHeight: column.implicitHeight
      anchors.fill: parent
      onCloseRequested: root.close()
      onTabRequested: function(direction) { root.switchPanel(direction) }
      onActivateRequested: root.openApp()
      onTextKey: function(t) {
        if (t === "r" || t === "R") root.refresh()
        else if (t === "o" || t === "O") root.openApp()
      }

      Flickable {
        id: flick
        anchors.fill: parent
        contentWidth: width
        contentHeight: column.implicitHeight
        clip: true
        boundsBehavior: Flickable.StopAtBounds
        interactive: contentHeight > height
        ScrollBar.vertical: ScrollBar { policy: ScrollBar.AsNeeded }

        Column {
          id: column
          width: flick.width
          spacing: Style.space(12)

          PanelHero {
            id: hero
            width: parent.width
            title: strings.t("title")
            meta: root.mailState === "loading" ? strings.t("checking")
                : !root.healthy ? strings.t("offline")
                : (root.newCount === 0 && root.gateWaiting === 0) ? strings.t("allCaughtUp")
                : strings.tn("newMail", root.newCount).arg(Commons.I18n.formatNumber(root.newCount))
                  + (root.gateWaiting > 0 ? " · " + strings.tn("waiting", root.gateWaiting).arg(Commons.I18n.formatNumber(root.gateWaiting)) : "")
            detail: root.healthy ? root.licenceText : ""
            foreground: root.foreground
            fontFamily: root.fontFamily
            iconComponent: Component {
              Text {
                textFormat: Text.PlainText
                text: "󰇮"
                color: root.foreground
                font.family: root.fontFamily
                font.pixelSize: Style.font.display
              }
            }
            trailingControl: Component {
              Row {
                spacing: Style.space(4)
                PanelActionButton {
                  iconText: "󰑐"
                  tooltipText: strings.t("refresh")
                  foreground: hero.foreground
                  fontFamily: hero.fontFamily
                  enabled: !statusProc.running
                  onClicked: root.refresh()
                }
                PanelActionButton {
                  iconText: "󰏌"
                  tooltipText: strings.t("openApp")
                  foreground: hero.foreground
                  fontFamily: hero.fontFamily
                  onClicked: root.openApp()
                }
              }
            }
          }

          // Setup / error help
          Text {
            visible: !root.healthy && root.mailState !== "loading"
            width: parent.width
            textFormat: Text.PlainText
            wrapMode: Text.WordWrap
            text: strings.t("offlineHelp") + (root.errorText ? "\n" + root.errorText : "")
            color: root.dim
            font.family: root.fontFamily
            font.pixelSize: Style.font.bodySmall
          }

          // ---- Stat tiles ----
          Row {
            visible: root.healthy
            width: parent.width
            spacing: Style.space(8)
            StatTile { label: strings.t("inbox"); value: root.newCount; hot: root.newCount > 0 }
            StatTile { label: strings.t("important"); value: root.importantCount; hot: root.importantCount > 0 }
            StatTile { label: strings.t("gate"); value: root.gateWaiting; hot: false }
            StatTile { label: strings.t("queue"); value: root.queueCount; hot: false }
          }

          Text {
            visible: root.healthy
            width: parent.width
            textFormat: Text.PlainText
            text: strings.t("otherBoxes").arg(Commons.I18n.formatNumber(root.newsletters)).arg(Commons.I18n.formatNumber(root.updates)).arg(Commons.I18n.formatNumber(root.gateSenders)).arg(Commons.I18n.formatNumber(root.awaiting))
            wrapMode: Text.WordWrap
            color: root.dim
            font.family: root.fontFamily
            font.pixelSize: Style.font.caption
          }

          // ---- New in Inbox ----
          Section {
            visible: root.healthy
            title: strings.t("inbox")
            emptyText: strings.t("noNew")
            model: root.inboxThreads
            delegate: MailRow {
              required property var modelData
              threadId: modelData.id || ""
              glyph: modelData.warned ? "󰀦" : modelData.important ? "󰈻" : "󰇮"
              warn: modelData.warned || modelData.important
              primary: modelData.from
              trailing: modelData.time
              secondary: modelData.subject
              tertiary: modelData.warned ? strings.t("mayNotBe") : (modelData.important ? strings.t("importantTag") + " · " : "") + modelData.snippet
            }
          }

          PanelSeparator { visible: root.healthy; foreground: root.foreground }

          // ---- Gate (most important: strangers asking to get in) ----
          Section {
            visible: root.healthy
            title: strings.t("gate")
            emptyText: strings.t("gateEmpty")
            model: root.gateList
            delegate: MailRow {
              required property var modelData
              threadId: modelData.id || ""
              glyph: modelData.warned ? "󰀦" : "󰒃"
              warn: modelData.warned
              primary: modelData.name || modelData.address
              secondary: modelData.subject
              tertiary: strings.tn("senderWaiting", modelData.waiting).arg(Commons.I18n.formatNumber(modelData.waiting))
                        + (modelData.seen ? " · " + modelData.seen : "")
                        + (modelData.suggestion ? " · " + strings.t("suggests").arg(modelData.suggestion) : "")
                        + (modelData.name && modelData.address ? " · " + modelData.address : "")
            }
          }

          PanelSeparator { visible: root.healthy; foreground: root.foreground }

          // ---- Reply Queue ----
          Section {
            visible: root.healthy
            title: strings.t("queue")
            emptyText: strings.t("queueEmpty")
            model: root.queueThreads
            delegate: MailRow {
              required property var modelData
              threadId: modelData.id || ""
              glyph: "󰑚"
              primary: modelData.from
              trailing: modelData.time
              secondary: modelData.subject
            }
          }

          Text {
            width: parent.width
            textFormat: Text.PlainText
            text: strings.t("hint")
            color: root.dim
            font.family: root.fontFamily
            font.pixelSize: Style.font.caption
            horizontalAlignment: Text.AlignHCenter
          }
        }
      }
    }
  }

  // ---------- components ----------

  component StatTile: Rectangle {
    property string label: ""
    property int value: 0
    property bool hot: false
    width: (column.width - Style.space(24)) / 4
    height: tileCol.implicitHeight + Style.space(16)
    radius: Style.space(6)
    color: Qt.rgba(root.foreground.r, root.foreground.g, root.foreground.b, 0.06)
    border.width: hot ? 1 : 0
    border.color: Qt.rgba(root.foreground.r, root.foreground.g, root.foreground.b, 0.35)
    Column {
      id: tileCol
      anchors.centerIn: parent
      spacing: Style.space(2)
      Text {
        anchors.horizontalCenter: parent.horizontalCenter
        textFormat: Text.PlainText
        text: Commons.I18n.formatNumber(value)
        color: root.foreground
        font.family: root.fontFamily
        font.pixelSize: Style.font.heading
        font.bold: hot
      }
      Text {
        anchors.horizontalCenter: parent.horizontalCenter
        textFormat: Text.PlainText
        text: label
        color: root.dim
        font.family: root.fontFamily
        font.pixelSize: Style.font.caption
      }
    }
  }

  component Section: Column {
    property string title: ""
    property string emptyText: ""
    property var model: []
    property Component delegate: null
    width: column.width
    spacing: Style.space(6)

    PanelSectionHeader {
      text: parent.title
      foreground: root.foreground
      fontFamily: root.fontFamily
    }
    Text {
      visible: !parent.model || parent.model.length === 0
      width: parent.width
      textFormat: Text.PlainText
      text: parent.emptyText
      color: root.dim
      font.family: root.fontFamily
      font.pixelSize: Style.font.bodySmall
    }
    Repeater {
      model: parent.model
      delegate: parent.delegate
    }
  }

  component MailRow: CursorSurface {
    id: row
    property string glyph: "󰇮"
    property string primary: ""
    property string secondary: ""
    property string tertiary: ""
    property string trailing: ""
    property bool warn: false
    property string threadId: ""

    width: column.width
    foreground: root.foreground
    hasCursor: mouse.containsMouse
    implicitHeight: rowLayout.implicitHeight + Style.spacing.rowPaddingX

    MouseArea {
      id: mouse
      anchors.fill: parent
      hoverEnabled: true
      cursorShape: Qt.PointingHandCursor
      onClicked: root.openThread(row.threadId)
    }

    RowLayout {
      id: rowLayout
      anchors.left: parent.left
      anchors.right: parent.right
      anchors.verticalCenter: parent.verticalCenter
      anchors.leftMargin: Style.space(10)
      anchors.rightMargin: Style.space(10)
      spacing: Style.space(8)

      Text {
        textFormat: Text.PlainText
        text: row.glyph
        color: row.warn ? root.urgent : root.foreground
        font.family: root.fontFamily
        font.pixelSize: Style.font.icon
        Layout.alignment: Qt.AlignTop
      }

      ColumnLayout {
        Layout.fillWidth: true
        spacing: Style.space(1)

        RowLayout {
          Layout.fillWidth: true
          Text {
            textFormat: Text.PlainText
            Layout.fillWidth: true
            text: row.primary
            color: root.foreground
            font.family: root.fontFamily
            font.pixelSize: Style.font.body
            font.bold: true
            elide: Text.ElideRight
          }
          Text {
            visible: row.trailing !== ""
            textFormat: Text.PlainText
            text: row.trailing
            color: root.dim
            font.family: root.fontFamily
            font.pixelSize: Style.font.caption
          }
        }
        Text {
          visible: row.secondary !== ""
          textFormat: Text.PlainText
          Layout.fillWidth: true
          text: row.secondary
          color: root.foreground
          font.family: root.fontFamily
          font.pixelSize: Style.font.bodySmall
          elide: Text.ElideRight
        }
        Text {
          visible: row.tertiary !== ""
          textFormat: Text.PlainText
          Layout.fillWidth: true
          text: row.tertiary
          color: row.warn ? root.urgent : root.dim
          font.family: root.fontFamily
          font.pixelSize: Style.font.caption
          elide: Text.ElideRight
        }
      }
    }
  }
}
