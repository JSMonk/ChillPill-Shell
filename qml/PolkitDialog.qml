pragma ComponentBehavior: Bound

import Quickshell
import Quickshell.Services.Polkit
import QtQuick

Item {
  id: root

  property bool closing: false
  property bool submitted: false
  property string currentMessage: ""
  property string currentPrompt: ""
  property string currentSupplementary: ""
  property bool responseRequired: false
  property bool responseVisible: false
  property bool failed: false
  property bool errorFlash: false

  signal finished()

  readonly property var agent: shellRoot.polkitAgent

  readonly property bool dialogVisible: (agent && agent.isActive) || closing
  readonly property real cardWidth: Math.min(380 * Config.dpiScale, Math.max(300 * Config.dpiScale, root.width - 2 * 24 * Config.dpiScale))
  readonly property real cardHeight: Math.min(236 * Config.dpiScale, Math.max(186 * Config.dpiScale, root.height - 2 * 24 * Config.dpiScale))
  readonly property real cardRadius: 22 * Config.dpiScale
  readonly property real contentPad: 18 * Config.dpiScale
  readonly property real fieldHeight: 40 * Config.dpiScale

  width: parent ? parent.width : 0
  height: parent ? parent.height : 0
  visible: dialogVisible
  focus: dialogVisible
  z: 100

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
    const flow = agent ? agent.flow : null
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

  function finish() {
    closing = true
    closeTimer.restart()
    // Close the dialog immediately. The agent's isActive flag can lag the
    // authenticationSucceeded / cancellation signals, and shell.qml keeps the
    // pill expanded while polkitDialogOpen is set — so we cannot rely on the
    // agent flipping back to inactive alone (the pill stayed stretched).
    finished()
  }

  function refocus() {
    if (!dialogVisible) return
    passwordInput.forceActiveFocus()
  }

  function submitResponse() {
    const flow = agent ? agent.flow : null
    if (!flow || !flow.isResponseRequired || submitted)
      return

    submitted = true
    errorFlash = false
    flow.submit(passwordInput.text)
    passwordInput.text = ""
    Qt.callLater(refocus)
  }

  function cancelRequest() {
    const flow = agent ? agent.flow : null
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
    interval: 180
    repeat: false
    onTriggered: {
      closing = false
      resetSnapshot()
      // finished() drives shell.qml to clear polkitDialogOpen and collapse the
      // pill, so it must fire exactly once per closed flow.
      finished()
    }
  }

  Timer {
    id: errorTimer
    interval: 1200
    repeat: false
    onTriggered: root.errorFlash = false
  }

  // Watch the persistent agent for flow changes. shell.qml already opens the
  // dialog on `authenticationRequestStarted`, so this watcher only syncs the
  // snapshot on activation and resets it on deactivation — re-running the open
  // flow here was both redundant and the source of a "no matching signal"
  // warning when the agent was undefined at load time.
  Connections {
    id: agentWatcher
    target: agent

    function onIsActiveChanged() {
      if (!agent) return
      if (agent.isActive) {
        root.syncFromFlow()
      } else {
        // Safety net: if the agent goes inactive without one of the flow
        // signals reaching this dialog (which would leave polkitDialogOpen
        // stuck true and the pill stretched), close anyway. finish() is a
        // no-op once closing is already true.
        if (root.closing) {
          closeTimer.start()
        } else if (!root.submitted) {
          root.finish()
        }
      }
    }
  }

  Connections {
    target: agent ? agent.flow : null

    function onIsResponseRequiredChanged() {
      root.syncFromFlow()
      if (!agent || !agent.flow || !agent.flow.isResponseRequired)
        passwordInput.text = ""
      Qt.callLater(root.refocus)
    }

    function onIsCompletedChanged() {
        console.log("polkit: isCompleted =", agent.flow.isCompleted)
        if (agent.flow.isCompleted) root.finish()
    }

    function onIsCancelledChanged() {
        console.log("polkit: isCancelled =", agent.flow.isCancelled)
        if (agent.flow.isCancelled) root.finish()
    }

    function onInputPromptChanged() {
      root.syncFromFlow()
    }

    function onResponseVisibleChanged() {
      root.syncFromFlow()
    }

    function onSupplementaryMessageChanged() {
      root.syncFromFlow()
    }

    function onFailedChanged() {
      root.syncFromFlow()
    }

    function onAuthenticationFailed() {
      console.log("polkit: Authentication failed")
      root.syncFromFlow()
      root.triggerFailureFeedback()
    }

    function onAuthenticationSucceeded() {
      console.log("polkit: Authentication succeed")
      root.syncFromFlow()
      root.finish()
    }

    function onAuthenticationRequestCancelled() {
      console.log("polkit: Authentication cancelled")
      root.finish()
    }
  }

  Rectangle {
    anchors.fill: parent
    color: Qt.rgba(0, 0, 0, 0.18)
  }

  MouseArea {
    anchors.fill: parent
    enabled: true
    onClicked: root.refocus()

    // Escape must cancel even when focus sits elsewhere inside the dialog.
    Keys.onEscapePressed: event => {
      root.cancelRequest()
      event.accepted = true
    }
  }

  Rectangle {
    id: card
    width: root.cardWidth
    height: root.cardHeight
    radius: root.cardRadius
    anchors.centerIn: parent
    color: Theme.bgD
    border.width: 1
    border.color: root.errorFlash ? Theme.danger : Theme.bg4
    opacity: 0.99
    scale: root.closing ? 0.985 : 1.0

    layer.enabled: Config.showShadows
    layer.effect: PanelShadow { }

    Behavior on opacity { NumberAnimation { duration: 140; easing.type: Easing.OutCubic } }
    Behavior on scale { NumberAnimation { duration: 160; easing.type: Easing.OutCubic } }
    Behavior on border.color { ColorAnimation { duration: 130 } }

    Column {
      anchors.fill: parent
      anchors.margins: root.contentPad
      spacing: 10 * Config.dpiScale

      Row {
        width: parent.width
        spacing: 10 * Config.dpiScale

        Rectangle {
          width: 36 * Config.dpiScale
          height: 36 * Config.dpiScale
          radius: height / 2
          color: root.errorFlash ? Qt.rgba(Theme.danger.r, Theme.danger.g, Theme.danger.b, 0.18)
                                : Qt.rgba(Theme.fg3.r, Theme.fg3.g, Theme.fg3.b, 0.14)
          border.width: 1
          border.color: root.errorFlash ? Theme.danger : Theme.bg4

          Text {
            anchors.centerIn: parent
            text: "\uf023"
            color: root.errorFlash ? Theme.danger : Theme.fg3
            font { family: Theme.nerdFontFamily; pixelSize: 14 * Config.dpiScale }
            renderType: Text.NativeRendering
          }
        }

        Column {
          width: parent.width - 36 * Config.dpiScale - 10 * Config.dpiScale
          spacing: 2 * Config.dpiScale

          Text {
            width: parent.width
            text: root.currentMessage !== "" ? root.currentMessage : "Authentication required"
            color: Theme.fg
            font { family: Theme.fontFamily; pixelSize: 13 * Config.dpiScale; weight: 700 }
            elide: Text.ElideRight
          }

          Text {
            width: parent.width
            visible: root.currentSupplementary !== "" || root.currentPrompt !== ""
            text: root.currentSupplementary !== "" ? root.currentSupplementary : root.currentPrompt
            color: root.errorFlash ? Theme.danger : Theme.fg4
            font { family: Theme.fontFamily; pixelSize: 10 * Config.dpiScale }
            wrapMode: Text.Wrap
          }
        }
      }

      Rectangle {
        width: parent.width
        height: root.fieldHeight
        radius: height / 2
        color: Theme.bg2
        border.width: 1
        border.color: passwordInput.activeFocus ? Theme.fg3 : Theme.bg4

        Text {
          anchors.left: parent.left
          anchors.leftMargin: 14 * Config.dpiScale
          anchors.verticalCenter: parent.verticalCenter
          text: "\uf023"
          color: passwordInput.activeFocus ? Theme.fg3 : Theme.fg4
          font { family: Theme.nerdFontFamily; pixelSize: 12 * Config.dpiScale }
          renderType: Text.NativeRendering
        }

        TextInput {
          id: passwordInput
          anchors.left: parent.left
          anchors.leftMargin: 34 * Config.dpiScale
          anchors.right: parent.right
          anchors.rightMargin: 14 * Config.dpiScale
          anchors.verticalCenter: parent.verticalCenter
          clip: true
          color: root.errorFlash ? Theme.danger : Theme.fg
          font { family: Theme.fontFamily; pixelSize: 12 * Config.dpiScale }
          selectByMouse: true
          activeFocusOnPress: true
          echoMode: root.responseVisible ? TextInput.Normal : TextInput.Password
          passwordCharacter: "•"
          cursorVisible: activeFocus && !root.submitted
          onTextEdited: root.errorFlash = false
          onAccepted: root.submitResponse()
          // Handle Escape at the root so it works whether or not the TextInput
          // itself holds focus (same pattern as WifiPanel.qml). The handler on
          // the TextInput below stays as a belt-and-braces for focus there.
          Keys.onEscapePressed: {
            root.cancelRequest()
            event.accepted = true
          }
          Keys.onPressed: function(event) {
            if (event.key === Qt.Key_Escape) {
              root.cancelRequest()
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
          text: root.submitted ? "checking…" : (root.failed ? "wrong password" : "enter password")
          color: root.errorFlash ? Theme.danger : Theme.fg4
          font { family: Theme.fontFamily; pixelSize: 12 * Config.dpiScale }
          elide: Text.ElideRight
        }
      }

      Item { width: 1; height: 1 }

      Row {
        width: parent.width
        spacing: 10 * Config.dpiScale
        layoutDirection: Qt.RightToLeft

        Rectangle {
          id: authButton
          width: 118 * Config.dpiScale
          height: 32 * Config.dpiScale
          radius: height / 2
          color: authMouse.containsMouse ? Theme.fg3 : Theme.fg2
          scale: authMouse.pressed ? 0.97 : 1.0
          opacity: passwordInput.text.length > 0 || root.responseRequired ? 1 : 0.55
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
            enabled: passwordInput.text.length > 0 || root.responseRequired
            onClicked: root.submitResponse()
          }
        }

        Rectangle {
          id: cancelButton
          width: 84 * Config.dpiScale
          height: 32 * Config.dpiScale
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
            onClicked: root.cancelRequest()
          }
        }
      }
    }
  }
}
