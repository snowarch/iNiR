import QtQuick
import org.kde.kirigami as Kirigami
import Quickshell
import qs.modules.common
import qs.services

/**
 * Intelligent icon component that handles:
 * 1. Absolute paths (Electron apps, etc.) via Image
 * 2. System theme icons via Kirigami.Icon
 * 3. Fluent assets (if available) via direct path
 * 4. Fallback gracefully
 */
Item {
    id: root

    // === API ===
    property string icon: ""
    property string fallback: "application-x-executable"
    property int iconSize: 24
    property alias implicitSize: root.iconSize
    
    // Style control
    property bool monochrome: false       // If true, applies 'color' as mask. If false, renders original colors.
    property color color: Appearance.colors.colOnLayer1 // Used only if monochrome=true
    

    // === Layout ===
    implicitWidth: iconSize
    implicitHeight: iconSize


    // === Logic ===
    readonly property string resolvedSource: AppSearch.resolveIcon(root.icon, root.fallback)
    readonly property bool isFileUrl: resolvedSource.startsWith("file://")
    
    // Error handling state
    property bool _imageError: false
    onResolvedSourceChanged: root._imageError = false
    // A theme may lack the app's icon and the generic one too. A caller that asks for no fallback draws its own.
    readonly property string _themed: root.isFileUrl ? (root._imageError ? root.fallback : "")
        : root.resolvedSource.replace(/^image:\/\/icon\//, "").replace(/\?.*$/, "")
    readonly property bool found: root.isFileUrl && !root._imageError
        || root._themed.length > 0 && Quickshell.iconPath(root._themed, true).length > 0

    Loader {
        anchors.fill: parent
        sourceComponent: {
            if (!root.found && root.fallback.length > 0) return markKind
            if (root._imageError) return fallbackKind
            if (root.isFileUrl) return imageKind
            return iconKind
        }
    }

    // 1. Direct Image (Web-based, absolute paths, etc.)
    Component {
        id: imageKind
        Image {
            source: root.resolvedSource
            sourceSize.width: root.iconSize
            sourceSize.height: root.iconSize
            fillMode: Image.PreserveAspectFit
            smooth: true
            mipmap: true
            
            // If monochrome, we need a shader or native masking. 
            // Quickshell/Qt 6 Image doesn't support 'color' overlay directly without MultiEffect.
            // For now, we assume images (icons) are mostly full-color apps.
            // If monochrome is requested for an Image, we rely on layer effect?
            // Expensive. Use OpacityMask if strictly needed, but rare for App Icons.
            
            onStatusChanged: {
                if (status === Image.Error) {
                    print(`[SmartAppIcon] Failed to load image: ${root.resolvedSource}`)
                    root._imageError = true
                }
            }
        }
    }

    // 2. System/Fluent Icon (SVG/Theme)
    Component {
        id: iconKind
        Kirigami.Icon {
            source: root.resolvedSource
            
            fallback: root.resolvedSource // Falls back to system theme if file not found
            
            implicitWidth: root.iconSize
            implicitHeight: root.iconSize
            // Kirigami rounds non-bucket sizes down to 48px; keep painted size equal to iconSize.
            roundToIconSize: false
            
            // Masking behavior
            isMask: root.monochrome
            color: root.monochrome ? root.color : "transparent"
        }
    }
    
    // 3. No icon anywhere: the kit's own window mark, never a hole
    Component {
        id: markKind
        MaterialSymbol {
            text: "web_asset"
            iconSize: root.iconSize
            color: root.color
        }
    }

    // 4. The picture failed: the generic icon
    Component {
        id: fallbackKind
        Kirigami.Icon {
            source: root.fallback
            implicitWidth: root.iconSize
            implicitHeight: root.iconSize
            roundToIconSize: false
            isMask: root.monochrome
            color: root.monochrome ? root.color : "transparent"
        }
    }
}
