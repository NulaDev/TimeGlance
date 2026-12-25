import QtQuick

// One character that rolls up when it changes.
Item {
    id: rc
    property string ch
    property font font
    property color color
    property int duration: 300
    property string _last: ""

    implicitWidth: cur.implicitWidth
    implicitHeight: cur.implicitHeight
    clip: true

    Behavior on implicitWidth { enabled: rc.duration > 0; NumberAnimation { duration: rc.duration; easing.type: Easing.OutCubic } }

    Text {
        id: prev
        font: rc.font
        color: rc.color
        opacity: 0
        renderType: Text.QtRendering
    }
    Text {
        id: cur
        text: rc.ch
        font: rc.font
        color: rc.color
        renderType: Text.QtRendering
    }

    Component.onCompleted: _last = ch
    onChChanged: {
        var old = _last;
        _last = ch;
        if (duration <= 0 || old === "" || old === ch) return;
        prev.text = old;
        roll.restart();
    }

    ParallelAnimation {
        id: roll
        NumberAnimation { target: prev; property: "y"; from: 0; to: -rc.height * 0.7; duration: rc.duration; easing.type: Easing.InCubic }
        NumberAnimation { target: prev; property: "opacity"; from: 1; to: 0; duration: rc.duration * 0.8 }
        NumberAnimation { target: cur; property: "y"; from: rc.height * 0.7; to: 0; duration: rc.duration * 1.3; easing.type: Easing.OutBack; easing.overshoot: 1.2 }
        NumberAnimation { target: cur; property: "opacity"; from: 0; to: 1; duration: rc.duration }
    }
}
