pragma ComponentBehavior: Bound

import Quickshell
import Quickshell.Services.Polkit
import Quickshell.Wayland
import QtQuick
import QtQuick.Layouts

PanelWindow {
  id: panel

  property bool closing: false
  property bool submitted: false
  property string currentMessage: ""
  property string currentPrompt: ""
  property string currentSupplementary: ""
  property bool responseRequired: false
  property bool responseVisible: false
  property bool failed: false
  property bool errorFlash: false

  readonly property bool dialogVisible: polkitAgent.isActive || closing
  readonly property real cardWidth: Math.min(336 * Config.dpiScale, Math.max(272 * Config.dpiScale, panel.width - 2 * 24 * Config.dpiScale))
  readonly property real cardHeight: Math.max(168 * Config.dpiScale, Math.min(240 * Config.dpiScale, panel.height - 2 * 24 * Config.dpiScale))
  readonly property real cornerRadius: 18 * Config.dpiScale
  readonly property real contentPad: 18 * Config.dpiScale
  readonly property real fieldHeight: 40 * Config.dpiScale

  anchors.fill: parent
  color: "transparent"
  visible: dialogVisible
  exclusionMode: ExclusionMode.Ignore
  WlrLayershell.namespace: "chillpill-polkit"
  WlrLayershell.layer: WlrLayer.Overlay
  WlrLayershell.keyboardFocus: WlrKeyboardFocus.Exclusive

  function resetSnapshot() {
    currentMessage = ""
    currentPrompt = ""
    currentSupplementary = ""
    responseRequired = false
    responseVisible = false
    failed = false
    errorFlash = false
    submitted = false
    passwordInput.text = ""
  }

  function syncFromFlow() {
    const flow = polkitAgent.flow
    if (!flow) return

    currentMessage = String(flow.message || "Authentication is needed.")
    currentPrompt = String(flow.inputPrompt || "")
    currentSupplementary = String(flow.supplementaryMessage || "")
    responseRequired = !!flow.isResponseRequired
    responseVisible = !!flow.responseVisible
    failed = !!flow.failed

    if (responseRequired)
      submitted = false
  }

  function beginFlow() {
    closeTimer.stop()
    closing = false
    submitted = false
    errorFlash = false
    passwordInput.text = ""
    syncFromFlow()
    Qt.callLater(refocus)
  }

  function refocus() {
    if (!dialogVisible) return
    passwordInput.forceActiveFocus()
  }

  function submitResponse() {
    const flow = polkitAgent.flow
    if (!flow || !flow.isResponseRequired || submitted)
      return

    submitted = true
    errorFlash = false
    flow.submit(passwordInput.text)
    passwordInput.text = ""
    keyCatcher.forceActiveFocus()
  }

  function cancelRequest() {
    const flow = polkitAgent.flow
    passwordInput.text = ""
    submitted = false
    closing = true
    closeTimer.restart()
    if (flow)
      flow.cancelAuthenticationRequest()
  }

  function triggerFailureFeedback() {
    submitted = false
    errorFlash = true
    passwordInput.text = ""
    errorTimer.restart()
    Qt.callLater(refocus)
  }

  Timer {
    id: closeTimer
    interval: 220
    repeat: false
    onTriggered: {
      closing = false
      resetSnapshot()
    }
  }

  Timer {
    id: errorTimer
    interval: 1200
    repeat: false
    onTriggered: panel.errorFlash = false
  }

  PolkitAgent {
    id: polkitAgent
    path: "/org/chillpill/PolkitAgent"

    onAuthenticationRequestStarted: panel.beginFlow()
    onIsRegisteredChanged: {
      if (isRegistered)
        console.log("[Polkit] agent registered")
      else
        console.warn("[Polkit] agent not registered; another agent may be running")
    }
    onIsActiveChanged: {
      if (isActive)
        panel.syncFromFlow()
      else if (!panel.closing)
        panel.resetSnapshot()
    }
  }

  Connections {
    target: polkitAgent.flow

    function onIsResponseRequiredChanged() {
      panel.syncFromFlow()
      if (!polkitAgent.flow || !polkitAgent.flow.isResponseRequired)
        passwordInput.text = ""
      Qt.callLater(panel.refocus)
    }

    function onInputPromptChanged() {
      panel.syncFromFlow()
    }

    function onResponseVisibleChanged() {
      panel.syncFromFlow()
    }

    function onSupplementaryMessageChanged() {
      panel.syncFromFlow()
    }

    function onFailedChanged() {
      panel.syncFromFlow()
    }

    function onAuthenticationFailed() {
      panel.syncFromFlow()
      panel.triggerFailureFeedback()
    }

    function onAuthenticationSucceeded() {
      panel.closing = true
      closeTimer.restart()
    }

    function onAuthenticationRequestCancelled() {
      panel.closing = true
      closeTimer.restart()
    }
  }

  Rectangle {
    anchors.fill: parent
    color: Qt.rgba(0, 0, 0, 0.42)
  }

  MouseArea {
    anchors.fill: parent
    onClicked: panel.refocus()
  }

  Rectangle {
    id: card
    width: panel.cardWidth
    height: panel.cardHeight
    radius: panel.cornerRadius
    anchors.centerIn: parent
    color: Theme.bgD
    border.width: 1
    border.color: panel.errorFlash ? Theme.danger : Theme.bg4
    opacity: 0.98
    scale: panel.closing ? 0.985 : 1.0

    Behavior on opacity { NumberAnimation { duration: 150; easing.type: Easing.OutCubic } }
    Behavior on scale { NumberAnimation { duration: 160; easing.type: Easing.OutCubic } }
    Behavior on border.color { ColorAnimation { duration: 140 } }

    ColumnLayout {
      anchors.fill: parent
      anchors.margins: panel.contentPad
      spacing: 10 * Config.dpiScale

      Text {
        Layout.fillWidth: true
        text: panel.currentMessage
        color: Theme.fg
        font { family: Theme.fontFamily; pixelSize: 13 * Config.dpiScale; weight: 600 }
        wrapMode: Text.Wrap
        elide: Text.ElideRight
      }

      Text {
        Layout.fillWidth: true
        visible: panel.currentSupplementary !== ""
        text: panel.currentSupplementary
        color: Theme.fg4
        font { family: Theme.fontFamily; pixelSize: 10 * Config.dpiScale }
        wrapMode: Text.Wrap
      }

      Text {
        Layout.fillWidth: true
        visible: panel.currentPrompt !== ""
        text: panel.currentPrompt
        color: panel.errorFlash ? Theme.danger : Theme.fg3
        font { family: Theme.fontFamily; pixelSize: 10 * Config.dpiScale }
        wrapMode: Text.Wrap
      }

      Item {
        Layout.fillWidth: true
        Layout.preferredHeight: panel.fieldHeight

        Rectangle {
          anchors.fill: parent
          radius: height / 2
          color: Theme.bg2
          border.width: 1
          border.color: passwordInput.activeFocus ? Theme.fg3 : Theme.bg4
          Behavior on border.color { ColorAnimation { duration: 140 } }
        }

        Text {
          anchors.left: parent.left
          anchors.leftMargin: 14 * Config.dpiScale
          anchors.verticalCenter: parent.verticalCenter
          text: "\uf023"
          color: panel.errorFlash ? Theme.danger : Theme.fg4
          font { family: Theme.nerdFontFamily; pixelSize: 12 * Config.dpiScale }
        }

        TextInput {
          id: passwordInput
          anchors.left: parent.left
          anchors.leftMargin: 34 * Config.dpiScale
          anchors.right: parent.right
          anchors.rightMargin: 14 * Config.dpiScale
          anchors.verticalCenter: parent.verticalCenter
          clip: true
          color: panel.errorFlash ? Theme.danger : Theme.fg
          font { family: Theme.fontFamily; pixelSize: 12 * Config.dpiScale }
          selectByMouse: true
          activeFocusOnPress: true
          echoMode: panel.responseVisible ? TextInput.Normal : TextInput.Password
          passwordCharacter: "•"
          cursorVisible: activeFocus && !panel.submitted
          onTextEdited: panel.errorFlash = false
          onAccepted: panel.submitResponse()
          Keys.onPressed: function(event) {
            if (event.key === Qt.Key_Escape) {
              panel.cancelRequest()
              event.accepted = true
            }
          }
        }

        Text {
          anchors.left: parent.left
          anchors.leftMargin: 34 * Config.dpiScale
          anchors.right: parent.right
          anchors.rightMargin: 14 * Config.dpiScale
          anchors.verticalCenter: parent.verticalCenter
          visible: passwordInput.text.length === 0
          text: panel.submitted ? "checking…" : (panel.failed ? "wrong password" : "enter password")
          color: panel.failed ? Theme.danger : Theme.fg4
          font { family: Theme.fontFamily; pixelSize: 12 * Config.dpiScale }
          elide: Text.ElideRight
        }
      }

      Item { Layout.fillHeight: true }

      RowLayout {
        Layout.alignment: Qt.AlignRight
        spacing: 10 * Config.dpiScale

        Rectangle {
          id: cancelButton
          implicitWidth: 90 * Config.dpiScale
          implicitHeight: 32 * Config.dpiScale
          radius: height / 2
          color: cancelMouse.containsMouse ? Theme.bg3 : Theme.bg2
          border.width: 1
          border.color: Theme.bg4
          scale: cancelMouse.pressed ? 0.97 : 1.0
          Behavior on color { ColorAnimation { duration: 120 } }
          Behavior on scale { NumberAnimation { duration: 120; easing.type: Easing.OutCubic } }

          Text {
            anchors.centerIn: parent
            text: "Cancel"
            color: Theme.fg3
            font { family: Theme.fontFamily; pixelSize: 10 * Config.dpiScale; weight: 600 }
          }

          MouseArea {
            id: cancelMouse
            anchors.fill: parent
            hoverEnabled: true
            cursorShape: Qt.PointingHandCursor
            onClicked: panel.cancelRequest()
          }
        }

        Rectangle {
          id: authButton
          implicitWidth: 120 * Config.dpiScale
          implicitHeight: 32 * Config.dpiScale
          radius: height / 2
          color: authMouse.containsMouse ? Theme.fg3 : Theme.fg2
          scale: authMouse.pressed ? 0.97 : 1.0
          opacity: passwordInput.text.length > 0 || panel.responseRequired ? 1 : 0.55
          Behavior on color { ColorAnimation { duration: 120 } }
          Behavior on scale { NumberAnimation { duration: 120; easing.type: Easing.OutCubic } }
          Behavior on opacity { NumberAnimation { duration: 120 } }

          Text {
            anchors.centerIn: parent
            text: "Authenticate"
            color: Theme.bg
            font { family: Theme.fontFamily; pixelSize: 10 * Config.dpiScale; weight: 700 }
          }

          MouseArea {
            id: authMouse
            anchors.fill: parent
            hoverEnabled: true
            cursorShape: Qt.PointingHandCursor
            enabled: passwordInput.text.length > 0 || panel.responseRequired
            onClicked: panel.submitResponse()
          }
        }
      }
    }

    Item {
      id: keyCatcher
      anchors.fill: parent
      focus: true
      Keys.priority: Keys.BeforeItem
      Keys.onPressed: function(event) {
        if (event.key === Qt.Key_Escape) {
          panel.cancelRequest()
          event.accepted = true
        } else if (event.key === Qt.Key_Return || event.key === Qt.Key_Enter) {
          if (panel.responseRequired)
            panel.submitResponse()
          event.accepted = true
        }
      }
    }
  }
}
