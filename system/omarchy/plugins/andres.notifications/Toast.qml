// One notification card. Layout.js decides where it goes and the scene animates
// it there; the card owns only what happens inside its own edges.

import QtQuick
import QtQuick.Effects
import QtQuick.Shapes
import Quickshell
import qs.Commons
import qs.Commons as Commons

import "Security.js" as Security
import "Delivery.js" as Delivery
import "Store.js" as Store
import "Icons.js" as Icons
import "Loom.js" as Loom
import "components"

Item {
  id: card

  readonly property var recordingData: Loom.parseLoomRecording(row.loomRecording)
  signal recordingAction(string action)
  property var row: ({})
  property var place: ({ y: 0, scale: 1, opacity: 1, z: 1, front: true, hidden: false })
  property var scene: null                   // owns the clock; without it the card stands still
  property bool expanded: false
  property bool sole: false                  // the only card on screen
  property bool paused: false
  property bool hovered: false
  property bool selected: false              // the keyboard's card
  property double now: Date.now()
  property real cardWidth: Style.space(380)
  property var actions: []                   // what the sender put on the wire

  // The pointer in the deck's coordinates: the deck owns hover, so cards and
  // their buttons work out what is under it themselves.
  property real hoverX: -1
  property real hoverY: -1
  readonly property real localHoverX: hoverX - x
  readonly property real localHoverY: hoverY - y

  function pointerOver(item) {
    if (!hovered) return false
    var origin = item.mapToItem(card, 0, 0)
    return localHoverX >= origin.x && localHoverX <= origin.x + item.width
        && localHoverY >= origin.y && localHoverY <= origin.y + item.height
  }

  // Nothing while it is fresh, then minutes, then the clock time, then
  // "yesterday", then the day.
  function ago() {
    var t = Number(row.ts || 0) * 1000
    if (!t) return ""
    var s = Math.max(0, (now - t) / 1000)
    if (s < 300) return ""
    if (s < 3600) return I18n.t("notifications.minutesAgo").arg(I18n.formatNumber(Math.round(s / 60)))
    var then = new Date(t)
    var locale = Qt.locale(I18n.formatLocale)
    var sameDay = new Date(now).toDateString() === then.toDateString()
    if (sameDay) return locale.toString(then, "HH:mm")
    var yest = new Date(now - 86400000).toDateString() === then.toDateString()
    if (yest) return I18n.t("notifications.yesterday")
    return locale.toString(then, "ddd")
  }

  // The card's only duration: crossfades inside its own edges.
  readonly property int fade: Style.duration(150)

  signal expired()
  signal activated()
  signal dismissed()
  signal codeCopied(string code)
  signal actionInvoked(string identifier)
  signal execInvoked(int index)
  signal linkOpened()

  readonly property bool critical: row.urgency === 2
  // Pond Float "Wash" card: the surface is always slate (PondCard), so the
  // text is Pond's light foreground rather than the theme's notification text.
  // Kept near-opaque so a message reads over any wallpaper: hierarchy comes
  // from size and weight, not from fading the text into the glass.
  readonly property color textColor: "#e7ebf1"
  readonly property color secondaryColor: Qt.rgba(0.906, 0.922, 0.945, 0.85)
  readonly property color dimColor: Qt.rgba(0.906, 0.922, 0.945, 0.66)
  readonly property color bodyColor: Qt.rgba(0.906, 0.922, 0.945, 0.94)
  // DM Sans is variable: body text sits between Regular and Medium.
  readonly property var bodyAxes: ({ "wght": 450 })
  // How far the frosted card is filled in (PondCard.solidity): ~90% opaque.
  readonly property real cardSolidity: 0.58
  readonly property color edgeColor: Qt.rgba(0.80, 0.84, 0.90, 0.09)
  readonly property color lilac: "#c4a7f7"
  // Urgency never touches the edge: it is a rose wash from the top-left
  // corner and a rose app name.
  readonly property color rose: "#e5a2b5"
  readonly property string fontFamily: "DM Sans"
  // Text uses QtRendering: NativeRendering at a fractional scale (1.5x) snaps
  // DM Sans glyphs to whole pixels and splits words ("inv ite", "comm ents").
  readonly property bool hasBody: String(row.body || "").length > 0
  readonly property bool redacted: Store.redacted(row)
  readonly property real radius: Style.space(20)
  readonly property real hairline: 1
  readonly property real contentPaddingX: Style.space(14)
  readonly property real contentPaddingY: Style.space(14)
  readonly property real iconSize: Style.space(36)
  readonly property real gutter: Style.space(12)
  readonly property real photoSize: thumb.photo ? Style.space(44) : 0
  // Where the text column starts; the action pills line up under it.
  readonly property real textStart: contentPaddingX + iconSize + gutter

  function displayApp() {
    var a = String(row.app || "")
    if (a === "notify-send") return "Script"
    if (a === "omarchy-action") return "System"
    if (a.length === 0) return "Notification"
    // Sentence case: senders name themselves "slack", "Slack" or "SLACK".
    return a.length > 1 && a === a.toLowerCase() ? a.charAt(0).toUpperCase() + a.slice(1) : a
  }
  // A card behind the front of a collapsed deck is a shape: the cards are
  // translucent, so its text would read through the one in front. The text
  // fades as the deck moves (opening, closing, a card arriving over it or
  // leaving it the front) and jumps with it when a keypress skips the move.
  // It goes out in half the time it comes in, so a card arriving over this one
  // doesn't show both texts at once.
  property real contentOpacity: expanded || place.front ? 1 : 0
  Behavior on contentOpacity {
    id: contentFade
    enabled: !(card.scene && card.scene.jumping)
    NumberAnimation {
      duration: contentFade.targetValue > 0 ? card.fade : card.fade / 2
      easing.type: Easing.OutCubic
    }
  }

  // The body opens in an open deck, or on hover when nothing else is on
  // screen. Never in a collapsed stack: every card there is drawn at the front
  // one's height, so a tall one would hang out of it.
  readonly property bool bodyOpen: expanded || (hovered && sole)
  readonly property int bodyLines: bodyOpen ? 8 : 2

  // Every code the body carried; two or more have to say which they copy.
  readonly property var foundCodes: {
    var all = String(row.codes || row.code || "").split(" ")
    var out = []
    for (var i = 0; i < all.length; i++) if (all[i]) out.push(all[i])
    return out
  }

  // Every button, in Delivery.deeds' order, with the code labels translated.
  readonly property var allDeeds: {
    var out = Delivery.deeds(row, actions)
    for (var i = 0; i < out.length; i++)
      if (out[i].kind === "code")
        out[i].label = foundCodes.length > 1 ? I18n.t("notifications.copyThisCode").arg(out[i].value)
                                             : I18n.t("notifications.copyCode")
    return out
  }

  // Marks on the headline. Buttons say for themselves that a card can be
  // acted on; a verification code is marked even where they are hidden.
  readonly property var marks: {
    var out = []
    if (String(row.code || "")) out.push("\u{f0306}")
    return out
  }

  function doDeed(deed) {
    var kind = String(deed.kind || "")
    if (kind === "action") { actionInvoked(String(deed.value)); return }
    if (kind === "exec") { execInvoked(Number(deed.value)); return }
    codeCopied(String(deed.value))
    copiedCode = String(deed.value)
    tick.restart()
  }

  // The code last copied, ticked for a moment: copying is silent.
  property string copiedCode: ""
  Timer { id: tick; interval: 1400; onTriggered: card.copiedCode = "" }

  // Pausing holds the remaining time rather than restarting it.
  // An update (replaces_id) rewrites the row in place with a new arrival
  // time, and gets a fresh display period of its own duration. Its picture
  // may be new at the same path, so the image is read again too.
  readonly property real total: Number(row.duration || 0)
  property real remaining: total
  readonly property bool ticking: total > 0 && !paused
  readonly property string arrival: String(row.ts) + ":" + String(row.duration)
  property bool reloading: false
  onArrivalChanged: {
    reloading = true
    // A fresh display period: drop the old run rather than banking it.
    runningSince = 0
    remaining = total
    thumb.failed = 0
    Qt.callLater(function() { card.reloading = false })
    restartClock()
  }
  onTickingChanged: restartClock()
  Component.onCompleted: restartClock()

  // One clock for the expiry and the countdown line, so the line reaches
  // its end the moment the card goes. A pause banks the time actually left.
  property double runningSince: 0
  property real remainingAtStart: 0
  // 1 → 0, drawn by the countdown line; a linear drain over what is left.
  property real fraction: 1

  function restartClock() {
    if (runningSince > 0) {
      remaining = Math.max(0, remainingAtStart - (Date.now() - runningSince))
      runningSince = 0
    }
    drain.stop()
    expiry.stop()
    fraction = total > 0 ? Math.max(0, Math.min(1, remaining / total)) : 1
    if (!ticking || remaining <= 0) return
    runningSince = Date.now()
    remainingAtStart = remaining
    expiry.interval = Math.max(1, Math.round(remaining))
    expiry.start()
    drain.duration = expiry.interval
    drain.start()
  }

  Timer {
    id: expiry
    repeat: false
    onTriggered: {
      card.runningSince = 0
      card.remaining = 0
      card.fraction = 0
      card.expired()
    }
  }

  // Not Style.duration: the line is a clock, not decoration, so it runs even
  // with animations turned off.
  NumberAnimation {
    id: drain
    target: card
    property: "fraction"
    to: 0
    easing.type: Easing.Linear
  }

  width: cardWidth
  height: recordingData ? drawnHeight : body.height

  LayoutMirroring.enabled: Commons.I18n.rightToLeft
  LayoutMirroring.childrenInherit: true

  // ---------------------------------------------------- what the scene reads
  //
  // Summed explicitly rather than taken from the laid-out height minus the
  // action area: that area's height derives from the card's, so subtracting it
  // back out is a binding loop. hasBody, not bodyBox.visible: Item.visible
  // includes ancestors, and an inactive output must not shrink the measurement.
  readonly property real headerBlock: header.height + column.spacing
  readonly property real textBlock:
      headerBlock + headline.height + (hasBody ? column.spacing + bodyBox.height : 0)

  // The same block at its two-line height: the icon is centred on this so a
  // body opening on hover does not walk it down the card.
  readonly property real restingBlock:
      headerBlock + headline.height + (hasBody ? column.spacing + bodyBox.restHeight : 0)

  // A block shorter than the icon or photo is centred against it, at rest.
  readonly property real textOffset: Math.max(0, (iconSize - restingBlock) / 2)
  // The photo hangs under the app row, whose time and × run to the card's edge.
  readonly property real photoBottom: thumb.photo ? textOffset + headerBlock + photoSize : 0

  readonly property real fixedHeight: hairline * 2
      + contentPaddingY * 2 + Math.max(iconSize, photoBottom, textOffset + textBlock)

  // The height this card's *state* implies, a step function the deck lays out
  // from. Feeding a mid-animation height back into the layout stalls the stack.
  readonly property real targetHeight: recordingData ? recordingCard.implicitHeight : fixedHeight + deedArea.wanted

  // The height the scene says it is right now, on the way there.
  property real drawnHeight: targetHeight


  y: scene ? scene.at(row.key, "y") : 0
  z: place.z
  scale: scene ? scene.at(row.key, "scale") : 1
  opacity: place.hidden ? 0 : (scene ? scene.at(row.key, "opacity") : 1)
  transformOrigin: Item.Top

  // `visible` is deliberately unbound: anything derived from layout output
  // (opacity, place.hidden) closes a binding loop through `heights`. A hidden
  // card is at opacity 0 and costs no drawing; `enabled` refuses the pointer.
  enabled: !place.hidden && !place.leaving

  // A shorter shadow than PondCard's own: cards stack, and the deck's layer
  // leaves only a little room around them. Alpha stays under the blur rule's
  // ignore_alpha cut, so only the card itself is frosted.
  RectangularShadow {
    visible: !card.recordingData
    width: body.width
    height: body.height
    offset: Qt.vector2d(0, Style.space(6))
    radius: card.radius
    blur: Style.space(20)
    spread: -Style.space(4)
    color: Qt.rgba(0.012, 0.016, 0.024, 0.38)
  }
  RectangularShadow {
    visible: !card.recordingData
    width: body.width
    height: body.height
    offset: Qt.vector2d(0, 1.5)
    radius: card.radius
    blur: 3
    color: Qt.rgba(0.012, 0.016, 0.024, 0.40)
  }

  PondCard {
    id: plate
    visible: !card.recordingData
    width: body.width
    height: body.height
    radius: card.radius
    shadowed: false
    solidity: card.cardSolidity
  }

  // Urgent: a soft rose wash from the top-left corner, clipped to the card.
  Shape {
    visible: card.critical && !card.recordingData
    width: body.width
    height: body.height
    preferredRendererType: Shape.CurveRenderer
    ShapePath {
      strokeWidth: -1
      fillGradient: RadialGradient {
        centerX: 0; centerY: 0
        focalX: 0; focalY: 0
        centerRadius: Style.space(180)
        GradientStop { position: 0.0; color: Qt.rgba(0.898, 0.635, 0.710, 0.24) }
        GradientStop { position: 1.0; color: Qt.rgba(0.898, 0.635, 0.710, 0) }
      }
      PathRectangle {
        x: 0.5; y: 0.5
        width: body.width - 1
        height: body.height - 1
        radius: card.radius
      }
    }
  }

  // Hover lifts the card a shade; the keyboard's card takes Pond's lilac tint.
  Rectangle {
    anchors.fill: plate
    anchors.margins: card.hairline
    radius: card.radius - card.hairline
    visible: !card.recordingData && (card.selected || card.hovered)
    color: card.selected ? Style.hoverFillFor(card.textColor, card.lilac)
                         : Qt.rgba(1, 1, 1, 0.035)
  }

  Item {
    id: body
    visible: !card.recordingData
    width: parent.width
    height: card.drawnHeight

    // Picks the card's picture: the sender's image, then the icon theme, then
    // a desktop entry's icon (Icons.candidates has the names). A file that
    // will not load gives way to the next. Logic only; drawn below.
    Item {
      id: thumb
      visible: false

      function entryIcon(icon) {
        var value = String(icon || "")
        return value.charAt(0) === "/" ? Util.fileUrl(value) : value ? Quickshell.iconPath(value, true) : ""
      }

      // Quickshell.iconPath answers "" for a missing icon when asked to check,
      // where a bare image://icon/ URL would draw a checkerboard.
      readonly property string sent: /^image:\/\/qsimage\/[0-9]+\/[0-9]+$/.test(String(card.row.image || ""))
                                     ? String(card.row.image) : Security.localImageUrl(card.row.image)

      function firstOf(names, look) {
        for (var i = 0; i < names.length; i++) {
          var found = look(names[i])
          if (found) return found
        }
        return ""
      }
      readonly property var sources: {
        var appsRevision = DesktopEntries.applications.values.length
        var want = Icons.candidates(card.row)
        var found = [sent,
          firstOf(want.themed, function(name) { return Quickshell.iconPath(name, true) }),
          firstOf(want.entries, function(name) {
            var entry = DesktopEntries.heuristicLookup(name)
            return entry ? thumb.entryIcon(entry.icon) : ""
          })]
        return found.filter(function(url, i) { return url && found.indexOf(url) === i })
      }
      readonly property string sourcesKey: sources.join("\n")
      property int failed: 0
      onSourcesKeyChanged: failed = 0
      readonly property string best: sources[failed] || ""
      // A sender's picture (screenshot, avatar) goes on the right; an app
      // icon goes small in the header.
      readonly property bool photo: best !== "" && best === sent
      readonly property bool mono: !photo && Icons.isSymbolic(best)

      function giveUp(status) {
        if (status === Image.Error && failed < sources.length) failed += 1
      }
    }

    Row {
      id: layout
      // Top-anchored: centred content would slide up as the card grows.
      anchors { left: parent.left; right: parent.right; top: parent.top
                leftMargin: card.hairline + card.contentPaddingX
                rightMargin: card.hairline + card.contentPaddingX
                topMargin: card.hairline + card.contentPaddingY }
      spacing: card.gutter

      // The app's mark: its icon on a frosted disc, else the sender's glyph,
      // else the app's initial.
      Item {
        id: iconSlot
        width: card.iconSize
        height: card.iconSize
        opacity: card.contentOpacity
        readonly property bool pictured: headerImg.status === Image.Ready
        readonly property bool glyphed: !pictured && String(card.row.glyph || "").length > 0

        Rectangle {
          anchors.fill: parent
          radius: width / 2
          antialiasing: true
          color: Qt.rgba(1, 1, 1, 0.07)
          border.width: card.hairline
          border.color: card.edgeColor
        }

        Image {
          id: headerImg
          anchors.centerIn: parent
          width: Style.space(22)
          height: Style.space(22)
          source: card.reloading || thumb.photo ? "" : thumb.best
          onStatusChanged: thumb.giveUp(status)
          fillMode: Image.PreserveAspectFit
          sourceSize.width: Style.space(22) * Screen.devicePixelRatio
          sourceSize.height: Style.space(22) * Screen.devicePixelRatio
          asynchronous: true
          smooth: true
          mipmap: true
          // A one-colour icon is tinted with the card's text colour.
          opacity: thumb.mono ? 0.85 : 1
          layer.enabled: visible && thumb.mono
          layer.effect: MultiEffect {
            brightness: 1.0
            colorization: 1.0
            colorizationColor: card.critical ? card.rose : card.textColor
          }
        }

        Text {
          anchors.centerIn: parent
          visible: !iconSlot.pictured
          readonly property string glyph: String(card.row.glyph || "")
          text: iconSlot.glyphed ? glyph : card.displayApp().charAt(0).toUpperCase()
          textFormat: Text.PlainText
          color: card.critical ? card.rose : card.textColor
          font.family: iconSlot.glyphed && Delivery.omarchyGlyph(glyph) ? "omarchy" : card.fontFamily
          font.pixelSize: Style.font.body
          font.weight: Font.DemiBold
          renderType: Text.QtRendering
        }
      }

      Column {
        id: column
        y: card.textOffset
        width: layout.width - card.iconSize - layout.spacing
               - (thumb.photo ? card.photoSize + layout.spacing : 0)
        spacing: Style.space(2)

        // App name, and on the right the time, which hover turns into ×.
        Item {
          id: header
          // Over the photo column too, so the time and × sit at the card's
          // edge. Mirrored, the column lays it out toward the left instead.
          width: parent.width + (thumb.photo ? card.photoSize + layout.spacing : 0)
          height: Math.max(appName.implicitHeight, Style.space(18))
          opacity: card.contentOpacity

          Text {
            id: appName
            anchors.left: parent.left
            anchors.right: rightSide.left
            anchors.rightMargin: Style.space(8)
            anchors.verticalCenter: parent.verticalCenter
            text: card.displayApp()
            textFormat: Text.PlainText
            color: card.critical ? card.rose : card.secondaryColor
            font.family: card.fontFamily
            font.pixelSize: Style.font.bodySmall
            font.weight: Font.DemiBold
            font.letterSpacing: 0.2
            elide: Text.ElideRight
            renderType: Text.QtRendering
          }

          // The time and the hover close mark share one square and
          // crossfade, so nothing in the row moves.
          Item {
            id: rightSide
            anchors.right: parent.right
            anchors.verticalCenter: parent.verticalCenter
            width: Math.max(stamp.implicitWidth, shut.implicitWidth)
            height: Math.max(stamp.implicitHeight, shut.implicitHeight)

            Text {
              textFormat: Text.PlainText
              id: stamp
              anchors.right: parent.right
              anchors.verticalCenter: parent.verticalCenter
              text: card.ago()
              color: card.dimColor
              opacity: card.hovered ? 0 : 1
              visible: opacity > 0.01
              font.family: card.fontFamily
              font.pixelSize: Style.font.bodySmall
              font.features: { "tnum": 1 }
              renderType: Text.QtRendering
              Behavior on opacity { NumberAnimation { duration: card.fade; easing.type: Easing.InOutQuad } }
            }

            Item {
              id: shut
              anchors.right: parent.right
              anchors.verticalCenter: parent.verticalCenter
              implicitWidth: Style.space(20)
              implicitHeight: Style.space(20)
              enabled: card.hovered
              opacity: card.hovered ? 1 : 0
              visible: opacity > 0.01
              readonly property bool hot: card.pointerOver(shut)
              Behavior on opacity { NumberAnimation { duration: card.fade; easing.type: Easing.InOutQuad } }

              Rectangle {
                anchors.fill: parent
                radius: width / 2
                antialiasing: true
                color: shut.hot ? Qt.rgba(1, 1, 1, 0.14) : Qt.rgba(1, 1, 1, 0.07)
                Behavior on color { ColorAnimation { duration: Style.duration(120) } }
              }

              Text {
                id: closeMark
                anchors.centerIn: parent
                textFormat: Text.PlainText
                text: "×"
                color: shut.hot ? card.textColor : card.secondaryColor
                font.family: card.fontFamily
                font.pixelSize: Style.font.body
                renderType: Text.QtRendering
              }

              MouseArea {
                anchors.fill: parent
                anchors.margins: -Style.space(3)
                cursorShape: Qt.PointingHandCursor
                onClicked: card.dismissed()
              }
            }
          }
        }

        // Title and its marks.
        Item {
          id: headline
          width: parent.width
          height: title.implicitHeight
          opacity: card.contentOpacity

          Text {
            textFormat: Text.PlainText
            id: title
            anchors.left: parent.left
            anchors.top: parent.top
            width: Math.max(1, parent.width
                   - (titleMarks.visible ? titleMarks.width + Style.space(7) : 0))
            text: card.redacted ? I18n.t("notifications.redactedSummary") : String(card.row.summary || "")
            color: card.textColor
            font.family: card.fontFamily
            font.pixelSize: Style.font.title
            font.weight: Font.DemiBold
            lineHeight: 1.2
            wrapMode: Text.Wrap
            maximumLineCount: card.bodyOpen ? 8 : 2
            elide: Text.ElideRight
            renderType: Text.QtRendering
          }

          Row {
            id: titleMarks
            visible: card.marks.length > 0
            anchors.verticalCenter: title.verticalCenter
            // Placed by arithmetic, so it follows a right-to-left card itself.
            readonly property real titleInk: Math.min(title.implicitWidth, title.width)
            x: card.LayoutMirroring.enabled
               ? title.x + title.width - titleInk - Style.space(7) - width
               : title.x + titleInk + Style.space(7)
            spacing: Style.space(5)

            Repeater {
              model: card.marks
              Text {
                textFormat: Text.PlainText
                required property var modelData
                text: modelData
                color: card.textColor
                opacity: 0.9
                font.family: Style.font.family
                font.pixelSize: Style.font.body
              }
            }
          }
        }

        FontMetrics {
          id: metrics
          font.family: card.fontFamily
          font.pixelSize: Style.font.subtitle
          font.variableAxes: card.bodyAxes
        }

        // StyledText, not RichText: it covers the tags Markup lets through,
        // keeps links clickable, and can still end a long body in an ellipsis.
        Text {
          id: bodyBox
          width: parent.width
          // The closed height, read only by the photo so it does not move.
          readonly property real restHeight: Math.ceil(Math.max(1, metrics.height) * lineHeight * Math.min(2, lineCount))
          visible: card.hasBody
          opacity: card.contentOpacity

          textFormat: Text.StyledText
          text: card.redacted ? I18n.t("notifications.redactedBody") : String(card.row.bodyRich || "")
          color: card.bodyColor
          linkColor: card.lilac
          font.family: card.fontFamily
          font.pixelSize: Style.font.subtitle
          font.variableAxes: card.bodyAxes
          lineHeight: 1.35
          wrapMode: Text.Wrap
          maximumLineCount: card.bodyLines
          elide: Text.ElideRight
          renderType: Text.QtRendering
          // Second gate: Markup already drops anchors it will not vouch for.
          onLinkActivated: function(url) { card.linkOpened(); Security.openExternalUrl(url) }
        }
      }

      // Photo preview (screenshots, avatars): a disc on the right, like the icon.
      Item {
        id: photoSlot
        visible: thumb.photo
        width: card.photoSize
        height: card.photoSize
        y: card.textOffset + card.headerBlock
        opacity: card.contentOpacity

        Rectangle {
          anchors.fill: parent
          radius: width / 2
          antialiasing: true
          color: Qt.rgba(1, 1, 1, 0.05)
        }

        Image {
          id: picture
          anchors.fill: parent
          anchors.margins: 1
          source: card.reloading || !thumb.photo ? "" : thumb.best
          onStatusChanged: thumb.giveUp(status)
          fillMode: Image.PreserveAspectCrop
          // Constant, so the slot resizing never reloads the image.
          sourceSize.width: Style.space(56) * Screen.devicePixelRatio
          sourceSize.height: Style.space(56) * Screen.devicePixelRatio
          asynchronous: true
          smooth: true
          mipmap: true
          // A sender may write each picture to the same path (cover art, say).
          cache: thumb.best.indexOf("file:") !== 0
          layer.enabled: visible
          layer.effect: MultiEffect {
            maskEnabled: true
            maskSource: mask
          }
        }

        Rectangle {
          id: mask
          anchors.fill: picture
          visible: false
          layer.enabled: true
          radius: width / 2
          color: "black"
        }

        // Hairline ring over the picture's edge.
        Rectangle {
          anchors.fill: parent
          radius: width / 2
          antialiasing: true
          color: "transparent"
          border.width: card.hairline
          border.color: Qt.rgba(1, 1, 1, 0.08)
        }
      }
    }

    // The buttons, as pills under the text column, wrapping onto more lines
    // when they don't fit. In an open deck only the card under the pointer,
    // or the keyboard, has them; otherwise the front card of each deck does.
    Item {
      id: deedArea
      anchors { left: parent.left; right: parent.right; bottom: parent.bottom
                leftMargin: card.textStart + card.hairline
                rightMargin: card.contentPaddingX + card.hairline }

      readonly property bool shown: card.allDeeds.length > 0 && (card.expanded ? card.hovered : card.place.front)
      readonly property real bottomPad: card.contentPaddingY + card.hairline
      // What the state asks for; the drawn height is whatever slack the
      // scene has given the card so far.
      readonly property real wanted: shown ? Math.ceil(pills.implicitHeight) + bottomPad : 0
      height: Math.max(0, card.drawnHeight - card.fixedHeight)
      visible: height > 0
      clip: true

      Flow {
        id: pills
        anchors.bottom: parent.bottom
        anchors.bottomMargin: deedArea.bottomPad
        width: parent.width
        spacing: Style.space(6)
        opacity: deedArea.shown ? 1 : 0
        visible: opacity > 0.01
        Behavior on opacity { NumberAnimation { duration: card.fade; easing.type: Easing.InOutQuad } }

        Repeater {
          model: card.allDeeds
          DeedButton {
            required property var modelData
            required property int index
            deed: modelData
            toast: card
            primary: index === 0
            hint: card.selected && index < 9 ? String(index + 1) : ""
            maxWidth: pills.width
          }
        }
      }
    }

    // Time left before the card goes: a hairline along the bottom edge that
    // stops while the card is held (paused) and is absent when it never expires.
    Item {
      id: countdown
      visible: card.total > 0 && !card.critical && (card.expanded || card.place.front)
      opacity: card.contentOpacity
      anchors { left: parent.left; right: parent.right; bottom: parent.bottom
                leftMargin: card.radius; rightMargin: card.radius; bottomMargin: card.hairline + 1 }
      height: 2

      Rectangle {
        anchors.fill: parent
        radius: 1
        color: Qt.rgba(1, 1, 1, 0.06)
      }
      Rectangle {
        // Mirrored with the card, so it drains toward the reading start.
        anchors.left: parent.left
        height: parent.height
        radius: 1
        width: parent.width * card.fraction
        gradient: Gradient {
          orientation: Gradient.Horizontal
          GradientStop { position: 0.0; color: Qt.rgba(0.769, 0.655, 0.969, 0.35) }
          GradientStop { position: 1.0; color: card.lilac }
        }
      }
    }

    // Under the content (z: -1) so buttons get their clicks first; anything
    // that does not accept a click falls through to here.
    MouseArea {
      anchors.fill: parent
      z: -1
      // Not hoverEnabled: a card taking hover would starve the deck's region.
      hoverEnabled: false
      acceptedButtons: Qt.LeftButton | Qt.MiddleButton | Qt.RightButton
      cursorShape: Qt.PointingHandCursor

      onClicked: function(mouse) {
        if (mouse.button === Qt.LeftButton) card.activated()
        else card.dismissed()
      }
    }
  }
  RecordingNotificationCard {
    id: recordingCard
    visible: card.recordingData !== null
    width: card.cardWidth
    summary: String(card.row.summary || "")
    image: String(card.row.image || "")
    accent: card.recordingData ? card.recordingData.accent : card.lilac
    cornerRadius: card.radius
    onPlayRequested: card.recordingAction("play")
    onUploadRequested: card.recordingAction("upload")
    onDeleteRequested: card.recordingAction("delete")
    onCloseRequested: card.dismissed()
  }

}
