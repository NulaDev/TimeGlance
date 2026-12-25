import QtQuick

// Text whose characters roll individually when they change (clock digits).
Row {
    id: rt
    property string text
    property font font
    property color color
    property int duration: 300
    spacing: 0

    Repeater {
        model: rt.text.length
        RollChar {
            required property int index
            ch: rt.text.charAt(index)
            font: rt.font
            color: rt.color
            duration: rt.duration
        }
    }
}
