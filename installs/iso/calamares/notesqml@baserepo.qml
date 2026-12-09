import io.calamares.core

import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import org.kde.kirigami as Kirigami

// Asks which base configuration the new machine should follow. The answer
// goes into globalstorage as aviuos_base_repo, where the aviuos job reads it.
// The default repo is substituted in at build time (installs/iso/flake.nix).

Page {
    width: parent.width
    height: parent.height

    ColumnLayout {
        width: parent.width
        spacing: Kirigami.Units.largeSpacing

        Label {
            Layout.fillWidth: true
            wrapMode: Text.WordWrap
            text: qsTr("This machine's own settings (user, hostname, hardware) are kept in /etc/nix-config. " +
                       "Everything else comes from a shared <b>base configuration</b> on GitHub, which the " +
                       "machine checks for updates every night.<br/><br/>" +
                       "Keep the default, or enter your own repository (for example a fork) as a flake " +
                       "reference such as <tt>github:owner/repo</tt> or <tt>git+https://host/owner/repo</tt>. " +
                       "If it can't be reached or doesn't build, the installer uses the copy on this disc " +
                       "and switches to the repository once the machine is online.")
        }

        TextField {
            id: repo
            Layout.fillWidth: true
            text: "@defaultBase@"
            placeholderText: "@defaultBase@"
            onTextChanged: Global.insert("aviuos_base_repo", text.trim())
            Component.onCompleted: Global.insert("aviuos_base_repo", text.trim())
        }

        Button {
            text: qsTr("Use the default")
            onClicked: repo.text = "@defaultBase@"
        }
    }
}
