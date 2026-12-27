// modules/Clock.qml
import QtQuick
import ".."
import "../core"

TextButton {
    id: root

    text: Weather.isLoaded ? (Weather.temp + "° | " + Time.time) : Time.time
    buttonStyle: Button.Style.Normal
    onClicked: MenuService.toggle()
}
