import QtQuick
import qs.config

// Every text in the shell: one font for all of it lives in Theme.font. Icons set font.family: Theme.iconFont.
Text {
    color: Theme.text
    font.family: Theme.font
}
