import QtQuick
import QtQuick.Layouts
import Quickshell
import qs.Core
import qs.Core.Components
import qs.Core.Services

Card {
    id: root

    contentPadding: Constants.sizeMd
    implicitWidth: 350
    implicitHeight: mainCol.implicitHeight + root.contentPadding * 2

    ColumnLayout {
        id: mainCol

        anchors.fill: parent
        spacing: Constants.sizeXs

        RowLayout {
            Layout.fillWidth: true
            spacing: Constants.sizeSm

            ThemedText {
                text: WeatherService.location
                customSize: Constants.sizeMd
                font.bold: true
                color: Theme.fg
                elide: Text.ElideRight
                Layout.fillWidth: true
            }

            SvgIconButton {
                icon: "reload"
                iconSize: Constants.sizeMd
                flat: true
                onClicked: WeatherService.refresh()

                RotationAnimation on rotation {
                    from: 0
                    to: 360
                    duration: Constants.animExpressive * 2
                    loops: Animation.Infinite
                    running: WeatherService.loading && Constants.durationFactor > 0
                }
            }
        }

        Divider {
        }

        RowLayout {
            Layout.fillWidth: true
            spacing: Constants.sizeMd

            SvgIcon {
                icon: WeatherService.iconName
                iconSize: Constants.size2Xl
                iconColor: Theme.accent
                flat: true
            }

            ColumnLayout {
                Layout.fillWidth: true
                spacing: 2

                RowLayout {
                    spacing: Constants.sizeSm

                    ThemedText {
                        text: WeatherService.tempC
                        customSize: Constants.sizeXl
                        font.bold: true
                        color: Theme.fg
                    }

                    ThemedText {
                        text: WeatherService.condition
                        customSize: Constants.sizeSm
                        color: Theme.muted
                        elide: Text.ElideRight
                        Layout.fillWidth: true
                    }
                }

                ThemedText {
                    text: WeatherService.hasData ? ("Feels " + WeatherService.feelsLikeC + " • Humidity " + WeatherService.humidity + " • Wind " + WeatherService.windKmph) : "Waiting for weather update..."
                    customSize: Constants.sizeXs + 1
                    color: Theme.muted
                    elide: Text.ElideRight
                    Layout.fillWidth: true
                }
            }
        }
    }
}
