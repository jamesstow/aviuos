import io.calamares.core

import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import org.kde.kirigami as Kirigami

// The "Accounts and configuration" page: a GitHub account (for the account
// picture and SSH login keys), and whether to install from an existing
// configuration repository instead of starting a new one. Answers go into
// globalstorage, where the aviuos job reads them:
//
//   aviuos_github        GitHub username, or ""
//   aviuos_repo_mode     "new" (from the template) or "existing"
//   aviuos_repo_url      the repository, as typed
//   aviuos_repo_private  true: clone over SSH with the key shown below
//   aviuos_host_mode     "new" (add a host to the repository) or "existing"
//   aviuos_host_name     the host to add or install
//
// The SSH key is made when the live system boots (hosts/installer), and its
// public half read from @sshPublicKey@.

Page {
    id: page
    width: parent.width
    height: parent.height

    property string github: ""
    property bool existing: false
    property bool isPrivate: false
    property bool newHost: true
    property string repoUrl: ""
    property string hostName: ""
    property string publicKey: ""
    property var hosts: []          // looked up from a public GitHub repo
    property string lookup: ""      // status of that lookup

    function save() {
        Global.insert("aviuos_github", github.trim());
        Global.insert("aviuos_repo_mode", existing ? "existing" : "new");
        Global.insert("aviuos_repo_url", repoUrl.trim());
        Global.insert("aviuos_repo_private", isPrivate);
        Global.insert("aviuos_host_mode", newHost ? "new" : "existing");
        Global.insert("aviuos_host_name", hostName.trim());
    }

    // "owner/repo" from the forms people paste for a GitHub repository.
    function githubRepo(url) {
        var m = url.trim().match(/^(?:github:|https:\/\/github\.com\/|git@github\.com:)?([A-Za-z0-9_.-]+)\/([A-Za-z0-9_.-]+?)(?:\.git)?\/?$/);
        return m ? m[1] + "/" + m[2] : "";
    }

    function lookUpHosts() {
        var repo = githubRepo(repoUrl);
        hosts = [];
        if (repo === "") { lookup = qsTr("Host lookup works for GitHub repositories; type the host's name instead."); return; }
        lookup = qsTr("Looking up hosts…");
        var xhr = new XMLHttpRequest();
        xhr.onreadystatechange = function () {
            if (xhr.readyState !== XMLHttpRequest.DONE) return;
            if (xhr.status !== 200) {
                lookup = isPrivate
                    ? qsTr("A private repository can't be listed from here; type the host's name.")
                    : qsTr("Couldn't list hosts/ in %1; type the host's name.").arg(repo);
                return;
            }
            var names = [];
            JSON.parse(xhr.responseText).forEach(function (e) { if (e.type === "dir") names.push(e.name); });
            hosts = names;
            lookup = names.length ? "" : qsTr("No hosts/ found in %1.").arg(repo);
            if (names.length && names.indexOf(hostName) < 0) { hostName = names[0]; save(); }
        };
        xhr.open("GET", "https://api.github.com/repos/" + repo + "/contents/hosts");
        xhr.send();
    }

    // "" (not shared), "sending", "failed", or the link to the shared key.
    property string shareState: ""

    // Upload the public key to paste.rs, which answers with its link.
    function shareKey() {
        shareState = "sending";
        var xhr = new XMLHttpRequest();
        xhr.onreadystatechange = function () {
            if (xhr.readyState !== XMLHttpRequest.DONE) return;
            var link = xhr.responseText.trim();
            shareState = (xhr.status === 200 || xhr.status === 201) && link.indexOf("https://") === 0
                ? link : "failed";
        };
        xhr.open("POST", "https://paste.rs");
        xhr.setRequestHeader("Content-Type", "text/plain");
        xhr.send(publicKey + "\n");
    }

    function readPublicKey() {
        var xhr = new XMLHttpRequest();
        xhr.onreadystatechange = function () {
            if (xhr.readyState === XMLHttpRequest.DONE)
                publicKey = xhr.responseText.trim();
        };
        xhr.open("GET", "file://@sshPublicKey@");
        xhr.send();
    }

    // The hostname is set on an earlier page; follow it until changed here.
    property bool hostEdited: false
    Timer {
        interval: 500; running: true; repeat: true
        onTriggered: {
            var h = Global.value("hostname") || "";
            if (!page.hostEdited && page.newHost && h !== "" && h !== page.hostName) {
                page.hostName = h;
                page.save();
            }
            if (page.publicKey === "") page.readPublicKey();
        }
    }

    Component.onCompleted: save()

    ScrollView {
        id: scroll
        anchors.fill: parent
        clip: true
        contentWidth: availableWidth

        ColumnLayout {
            width: scroll.availableWidth
            spacing: Kirigami.Units.largeSpacing

            // GitHub account ------------------------------------------------
            Kirigami.Heading { level: 3; text: qsTr("GitHub account") }

            CheckBox {
                id: hasGithub
                text: qsTr("I have a GitHub account")
                onToggled: { if (!checked) page.github = ""; page.save(); }
            }
            RowLayout {
                visible: hasGithub.checked
                Layout.leftMargin: Kirigami.Units.gridUnit * 2
                spacing: Kirigami.Units.largeSpacing
                Image {
                    Layout.preferredWidth: Kirigami.Units.gridUnit * 3
                    Layout.preferredHeight: Kirigami.Units.gridUnit * 3
                    fillMode: Image.PreserveAspectFit
                    source: page.github.trim() !== "" ? "https://github.com/" + page.github.trim() + ".png?size=96" : ""
                }
                ColumnLayout {
                    Layout.fillWidth: true
                    TextField {
                        Layout.fillWidth: true
                        placeholderText: qsTr("username")
                        text: page.github
                        onTextEdited: { page.github = text; page.save(); }
                    }
                    Label {
                        Layout.fillWidth: true
                        wrapMode: Text.WordWrap
                        opacity: 0.75
                        text: qsTr("Its profile picture becomes your account picture, and its public SSH " +
                                   "keys can log in to this machine. Both are saved in /etc/nix-config.")
                    }
                }
            }

            // Configuration repository -------------------------------------
            Kirigami.Heading { level: 3; text: qsTr("Configuration") }
            Label {
                Layout.fillWidth: true
                wrapMode: Text.WordWrap
                text: qsTr("This machine's configuration is kept in a git repository in /etc/nix-config. " +
                           "Start a new one, or use one you already have (for example from another machine).")
            }

            ButtonGroup { id: repoChoice }
            RadioButton {
                text: qsTr("Start a new configuration")
                checked: !page.existing
                ButtonGroup.group: repoChoice
                onToggled: if (checked) { page.existing = false; page.save(); }
            }
            RadioButton {
                text: qsTr("Use my existing configuration repository")
                checked: page.existing
                ButtonGroup.group: repoChoice
                onToggled: if (checked) { page.existing = true; page.save(); }
            }

            ColumnLayout {
                visible: page.existing
                Layout.fillWidth: true
                Layout.leftMargin: Kirigami.Units.gridUnit * 2
                spacing: Kirigami.Units.smallSpacing

                TextField {
                    Layout.fillWidth: true
                    placeholderText: qsTr("github:owner/repo, https://…, or git@host:owner/repo")
                    text: page.repoUrl
                    onTextEdited: { page.repoUrl = text; page.save(); }
                }

                ButtonGroup { id: accessChoice }
                RadioButton {
                    text: qsTr("Public")
                    checked: !page.isPrivate
                    ButtonGroup.group: accessChoice
                    onToggled: if (checked) { page.isPrivate = false; page.save(); }
                }
                RadioButton {
                    text: qsTr("Private (over SSH)")
                    checked: page.isPrivate
                    ButtonGroup.group: accessChoice
                    onToggled: if (checked) { page.isPrivate = true; page.save(); }
                }
                ColumnLayout {
                    visible: page.isPrivate
                    Layout.fillWidth: true
                    Layout.leftMargin: Kirigami.Units.gridUnit * 2
                    Label {
                        Layout.fillWidth: true
                        wrapMode: Text.WordWrap
                        text: qsTr("Add this key to the repository before continuing: on GitHub, " +
                                   "<b>Settings → Deploy keys → Add deploy key</b> (or to your account's " +
                                   "SSH keys). It's also installed as your SSH key on the new machine.")
                    }
                    TextArea {
                        id: keyText
                        Layout.fillWidth: true
                        readOnly: true
                        wrapMode: TextEdit.WrapAnywhere
                        font.family: "monospace"
                        text: page.publicKey !== "" ? page.publicKey : qsTr("(generating a key…)")
                    }
                    RowLayout {
                        Button {
                            text: qsTr("Copy key")
                            enabled: page.publicKey !== ""
                            onClicked: { keyText.selectAll(); keyText.copy(); keyText.deselect(); }
                        }
                        // For adding the key from another machine: the public
                        // key is safe to share (it only checks the private
                        // half, which stays here), so it can go on a paste
                        // site and be opened anywhere.
                        Button {
                            text: qsTr("Share key as a link")
                            enabled: page.publicKey !== "" && page.shareState !== "sending"
                            onClicked: page.shareKey()
                        }
                    }
                    TextField {
                        Layout.fillWidth: true
                        visible: page.shareState !== ""
                        readOnly: true
                        selectByMouse: true
                        text: page.shareState === "sending" ? qsTr("Uploading…")
                            : page.shareState === "failed" ? qsTr("Couldn't upload the key (no internet?); copy it instead.")
                            : page.shareState
                    }
                }

                Label { text: qsTr("Install which machine?"); Layout.topMargin: Kirigami.Units.smallSpacing }
                ButtonGroup { id: hostChoice }
                RowLayout {
                    RadioButton {
                        text: qsTr("A new one, named")
                        checked: page.newHost
                        ButtonGroup.group: hostChoice
                        onToggled: if (checked) { page.newHost = true; page.hostEdited = false; page.save(); }
                    }
                    TextField {
                        enabled: page.newHost
                        text: page.newHost ? page.hostName : ""
                        onTextEdited: { page.hostName = text; page.hostEdited = true; page.save(); }
                    }
                }
                RowLayout {
                    RadioButton {
                        text: qsTr("One already in the repository")
                        checked: !page.newHost
                        ButtonGroup.group: hostChoice
                        onToggled: if (checked) { page.newHost = false; page.hostEdited = true; page.save(); page.lookUpHosts(); }
                    }
                    ComboBox {
                        visible: !page.newHost && page.hosts.length > 0
                        model: page.hosts
                        currentIndex: page.hosts.indexOf(page.hostName)
                        onActivated: function (index) { page.hostName = page.hosts[index]; page.save(); }
                    }
                    TextField {
                        visible: !page.newHost && page.hosts.length === 0
                        placeholderText: qsTr("host name")
                        text: page.newHost ? "" : page.hostName
                        onTextEdited: { page.hostName = text; page.save(); }
                    }
                    Button {
                        visible: !page.newHost
                        text: qsTr("Look up")
                        onClicked: page.lookUpHosts()
                    }
                }
                Label {
                    visible: page.lookup !== ""
                    Layout.fillWidth: true
                    wrapMode: Text.WordWrap
                    opacity: 0.75
                    text: page.lookup
                }
                Label {
                    Layout.fillWidth: true
                    wrapMode: Text.WordWrap
                    opacity: 0.75
                    text: page.newHost
                        ? qsTr("A new host is added to the repository (hosts/<name>, with this machine's hardware) " +
                               "and committed; the Features page is skipped, so it starts with the defaults.")
                        : qsTr("The host's hardware-configuration.nix is replaced with this machine's and committed. " +
                               "The repository decides what's installed, so the Features page is skipped.")
                }
            }
        }
    }
}
