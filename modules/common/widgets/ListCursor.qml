import QtQuick

// The one mark a list's keys and pointer share. Keys bring their row into view; the pointer only marks the row it is
// over: a list that scrolled to show the rest of a cut row slid away under the hand.
QtObject {
    id: root

    required property var view
    property int duration: 100
    property bool _pointing: false

    // A change of row made by the pointer, whoever owns the index.
    function point(change: var): void {
        root._pointing = true
        change()
        root._pointing = false
    }

    function reveal(): void {
        const view = root.view, at = view.currentIndex, from = view.contentY
        if (at < 0 || at >= view.count) return
        root._glide.stop()
        view.positionViewAtIndex(at, ListView.Contain)
        if (at === 0) view.contentY = view.originY - view.topMargin
        const to = view.contentY
        if (root.duration <= 0 || Math.abs(to - from) < 1) return
        view.contentY = from
        root._glide.to = to
        root._glide.restart()
    }

    property NumberAnimation _glide: NumberAnimation {
        target: root.view
        property: "contentY"
        duration: root.duration
        easing.type: Easing.OutCubic
    }
    property Connections _moves: Connections {
        target: root.view
        function onCurrentIndexChanged(): void { if (!root._pointing) root.reveal() }
        function onMovementStarted(): void { root._glide.stop() }
    }
    Component.onCompleted: root.view.highlightFollowsCurrentItem = false
}
