import QtQuick 2.0
import calamares.slideshow 1.0

Presentation {
    id: presentation

    Timer {
        interval: 20000
        repeat: true
        onTriggered: presentation.goToNextSlide()
    }

    Slide {
        Rectangle {
            anchors.fill: parent
            color: "#101827"
        }

        Text {
            anchors.centerIn: parent
            text: "GOS"
            color: "#ffffff"
            font.pixelSize: 76
            font.bold: true
        }

        Text {
            anchors.horizontalCenter: parent.horizontalCenter
            anchors.top: parent.verticalCenter
            anchors.topMargin: 72
            text: "Installation de votre système"
            color: "#cbd8ea"
            font.pixelSize: 22
        }
    }
}
