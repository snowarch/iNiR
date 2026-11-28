pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Layouts
import qs.services
import qs.modules.common
import qs.modules.common.widgets
import qs.modules.shared.background.widgets
AbstractBackgroundWidget {
    id: root
    configEntryName: "editorial"
    // Under an iRiS Design that prints this widget (AIRISU), the print is its face; elsewhere it draws itself.
    printPart: "widgetEditorial"
    printKey: "editorial"
    resizeMinWidth: 180
    resizeMinHeight: 140
    needsColText: true
    readonly property string composition: String(root._readConfigKey("style") ?? "poster")
    readonly property bool showAccent: Boolean(root._readConfigKey("showAccent") ?? true)
    readonly property bool _globalEditorial: root.look.editorial
    readonly property real _titleScale: root.look.titleScale(root)
    readonly property bool _ornaments: root.look.ornaments
    readonly property bool centered: composition === "quote"
    readonly property real inset: root.look.cardInset * scaleFactor
    readonly property color titleInk: root.textInk("titleColor", editorialPlate.item?.ink ?? root.widgetInk)
    readonly property color captionInk: root.textInk("captionColor", editorialPlate.item?.accent ?? root.widgetAccentVisible)
    readonly property color footerInk: root.textInk("footerColor", editorialPlate.item?.inkSecondary ?? root.widgetInkMuted)

    function textInk(key: string, fallback: color): color {
        const hex = String(root._readConfigKey(key) ?? "").trim()
        return /^#[0-9a-f]{6}$/i.test(hex) ? Qt.color(hex) : fallback
    }

    // Use the family's desktop glass without replacing Editorial's free-size drawing or a Design's own print.
    Loader {
        id: editorialPlate
        anchors.fill: parent
        active: plateSource.length > 0
        readonly property string plateSource: !root.familyFaced && root.wearsFamily && root.lookIn
            ? Plugins.part(Plugins.active, "widgetPlate.editorial") : ""
        onPlateSourceChanged: setSource(plateSource, { widget: root })
        Component.onCompleted: setSource(plateSource, { widget: root })
    }

    Loader {
        anchors.fill: parent
        active: !root.familyFaced && editorialPlate.status !== Loader.Ready
        sourceComponent: WidgetSurface {
            widget: root
            surfaceColor: root.widgetInk
        }
    }

    Rectangle {
        visible: root.showAccent && root.composition === "label" && !root.familyFaced
        x: root.inset; y: root.inset
        width: 3 * root.scaleFactor
        height: parent.height - root.inset * 2
        radius: width / 2
        color: root.widgetAccent
    }

    Loader {
        anchors.fill: parent
        active: !root.familyFaced
        sourceComponent: Item {
            ColumnLayout {
                visible: !root.familyFaced
                anchors.fill: parent
                anchors.margins: root.inset
                anchors.leftMargin: root.composition === "label" ? root.inset * 2 : root.inset
                spacing: 10 * root.scaleFactor
                RowLayout {
                    Layout.fillWidth: true
                    spacing: 10 * root.scaleFactor
                    StyledText {
                        Layout.fillWidth: true
                        text: String(root._readConfigKey("caption") ?? "A LITTLE EVERY DAY")
                        textFormat: Text.PlainText
                        font.capitalization: Font.AllUppercase
                        color: root.captionInk
                        font.pixelSize: Appearance.font.pixelSize.smallest * root.scaleFactor
                        font.weight: root._globalEditorial ? root.look.labelWeight(root) : Font.DemiBold
                        font.letterSpacing: root.look.metadataTracking(root)
                        horizontalAlignment: root.centered ? Text.AlignHCenter : Text.AlignLeft
                        elide: Text.ElideRight
                    }
                    MaterialShape {
                        visible: root.showAccent && root._ornaments && root.composition === "poster"
                        implicitSize: 24 * root.scaleFactor
                        shape: MaterialShape.Shape.Flower
                        color: root.widgetAccent
                    }
                }
                StyledText {
                    Layout.fillWidth: true
                    Layout.fillHeight: true
                    Layout.minimumHeight: 0
                    text: String(root._readConfigKey("title") ?? "Make room for wonder.")
                    textFormat: Text.PlainText
                    color: root.titleInk
                    font.family: root.centered
                        ? root.look.serifFamily
                        : (root._globalEditorial ? root.look.titleFamily(root) : Appearance.font.family.main)
                    font.pixelSize: (root.composition === "label" ? 34 : 48) * root._titleScale * root.scaleFactor
                    font.weight: root._globalEditorial ? root.look.titleWeight(root) : root.centered ? Font.Normal : Font.DemiBold
                    font.letterSpacing: root._globalEditorial ? root.look.titleTracking(root) : 0
                    font.italic: root.centered
                    fontSizeMode: Text.Fit
                    minimumPixelSize: Math.max(1, 12 * root.scaleFactor)
                    wrapMode: Text.WordWrap
                    elide: Text.ElideRight
                    horizontalAlignment: root.centered ? Text.AlignHCenter : Text.AlignLeft
                    verticalAlignment: Text.AlignVCenter
                }
                Rectangle {
                    Layout.preferredWidth: Math.min(48 * root.scaleFactor, parent.width)
                    Layout.alignment: root.centered ? Qt.AlignHCenter : Qt.AlignLeft
                    visible: root.showAccent && root._ornaments && root.composition !== "label"
                    implicitHeight: 2 * root.scaleFactor
                    radius: height / 2
                    color: root.widgetAccent
                }
                StyledText {
                    Layout.fillWidth: true
                    text: String(root._readConfigKey("footer") ?? "YOUR OWN PERSPECTIVE")
                    textFormat: Text.PlainText
                    color: root.footerInk
                    font.pixelSize: Appearance.font.pixelSize.smallest * root.scaleFactor
                    horizontalAlignment: root.centered ? Text.AlignHCenter : Text.AlignLeft
                    elide: Text.ElideRight
                }
            }
        }
    }

}
