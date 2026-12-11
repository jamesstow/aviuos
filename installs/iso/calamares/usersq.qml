/* === This file is part of Calamares - <https://calamares.io> ===
 *
 *   SPDX-FileCopyrightText: 2020 - 2022 Anke Boersma <demm@kaosx.us>
 *   SPDX-FileCopyrightText: 2021 Adriaan de Groot <groot@kde.org>
 *   SPDX-License-Identifier: GPL-3.0-or-later
 *
 *   Calamares is Free Software: see the License-Identifier above.
 *
 */

// aviuos: Calamares' own usersq page (src/modules/usersq/usersq-qt6.qml in
// Calamares 3.4.2) with a GitHub account at the top. A GitHub username
// fills in the login name (and the full name, from the public profile)
// unless they've been typed already, and goes into globalstorage as
// aviuos_github, where the aviuos job saves the account's picture and SSH
// keys with the user. Everything else is unchanged.

import io.calamares.core 1.0
import io.calamares.ui 1.0

import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import org.kde.kirigami as Kirigami
import QtQuick.Window

Kirigami.ScrollablePage {
    id: page
    // You can hard-code a color here, or bind to a Kirigami theme color,
    // or use a color from Calamares branding, or ..
    readonly property color unfilledFieldColor: "#FBFBFB" //Kirigami.Theme.backgroundColor
    readonly property color positiveFieldColor: "#F0FFF0" //Kirigami.Theme.positiveBackgroundColor
    readonly property color negativeFieldColor: "#EBCED1" //Kirigami.Theme.negativeBackgroundColor
    readonly property color unfilledFieldOutlineColor: "#F1F1F1"
    readonly property color positiveFieldOutlineColor: "#DCFFDC"
    readonly property color negativeFieldOutlineColor: "#BE5F68"
    readonly property color headerTextColor: "#1F1F1F"
    readonly property color commentsColor: "#6D6D6D"

    width: parent.width
    height: parent.height

    // aviuos: the GitHub account.
    // The login name this page filled in from GitHub, so a login typed by
    // hand is never replaced.
    property string githubLogin: ""

    // aviuos: the password from Azure Key Vault (aviuos.installer
    // passwordFromKeyVault: { organisation, tenantId, clientId, vaultName,
    // secretName }), or null to ask for one as usual. Signing in uses the
    // OAuth device code flow: the person installing enters a code at
    // microsoft.com/devicelogin (on any device, with their usual MFA), this
    // page waits for the token, reads the secret (a password hash) and keeps
    // it in globalstorage for the aviuospassword job, which writes it into
    // the new system after Calamares' users job. That job needs a password
    // too, so a random one is set here; it never leaves the installer.
    property var keyVault: @keyVault@
    property string kvState: "idle"    // idle, waiting, fetching, done, failed
    property string kvMessage: ""
    property string kvCode: ""
    property string kvUri: ""
    property string kvDeviceCode: ""
    property string kvAccount: ""

    function formBody(fields) {
        return Object.keys(fields).map(function (k) {
            return encodeURIComponent(k) + "=" + encodeURIComponent(fields[k]);
        }).join("&");
    }

    function kvPost(url, fields, done) {
        var xhr = new XMLHttpRequest();
        xhr.onreadystatechange = function () {
            if (xhr.readyState !== XMLHttpRequest.DONE) return;
            var body = {};
            try { body = JSON.parse(xhr.responseText); } catch (e) { }
            done(xhr.status, body);
        };
        xhr.open("POST", url);
        xhr.setRequestHeader("Content-Type", "application/x-www-form-urlencoded");
        xhr.send(formBody(fields));
    }

    function kvFail(message) {
        _kvPoll.stop();
        kvState = "failed";
        kvMessage = message;
    }

    function kvStart() {
        Global.insert("aviuos_password_hash", "");
        kvState = "waiting";
        kvMessage = qsTr("Asking Microsoft for a sign-in code…");
        kvCode = "";
        kvPost("https://login.microsoftonline.com/" + keyVault.tenantId + "/oauth2/v2.0/devicecode", {
            client_id: keyVault.clientId,
            scope: "openid profile https://vault.azure.net/user_impersonation"
        }, function (status, body) {
            if (status !== 200 || !body.device_code) {
                kvFail(qsTr("Couldn't start signing in (%1). Is this machine online?")
                       .arg(body.error_description || status));
                return;
            }
            kvDeviceCode = body.device_code;
            kvCode = body.user_code;
            kvUri = body.verification_uri;
            kvMessage = "";
            _kvPoll.interval = (body.interval || 5) * 1000;
            _kvPoll.restart();
        });
    }

    // The account in the ID token, to say who signed in.
    function tokenAccount(idToken) {
        try {
            var part = idToken.split(".")[1].replace(/-/g, "+").replace(/_/g, "/");
            while (part.length % 4) part += "=";
            var claims = JSON.parse(Qt.atob(part));
            return claims.preferred_username || claims.name || "";
        } catch (e) { return ""; }
    }

    function kvRandomPassword() {
        var chars = "ABCDEFGHJKLMNPQRSTUVWXYZabcdefghijkmnopqrstuvwxyz23456789";
        var out = "Aa1!";
        for (var i = 0; i < 40; i++) out += chars.charAt(Math.floor(Math.random() * chars.length));
        return out;
    }

    function kvFetch(token) {
        kvState = "fetching";
        kvMessage = qsTr("Signed in. Fetching the administrator password…");
        var xhr = new XMLHttpRequest();
        xhr.onreadystatechange = function () {
            if (xhr.readyState !== XMLHttpRequest.DONE) return;
            var body = {};
            try { body = JSON.parse(xhr.responseText); } catch (e) { }
            if (xhr.status === 403) {
                kvFail(qsTr("%1 isn't allowed to read the administrator password. Ask for the Key Vault Secrets User role on it.")
                       .arg(kvAccount || qsTr("This account")));
                return;
            }
            if (xhr.status !== 200 || typeof body.value !== "string" || body.value.charAt(0) !== "$") {
                kvFail(qsTr("Couldn't read the administrator password from Key Vault (%1).")
                       .arg((body.error && body.error.message) || xhr.status));
                return;
            }
            Global.insert("aviuos_password_hash", body.value.trim());
            var password = kvRandomPassword();
            config.setUserPassword(password);
            config.setUserPasswordSecondary(password);
            kvState = "done";
            kvMessage = kvAccount !== ""
                ? qsTr("Signed in as %1. The administrator password is set.").arg(kvAccount)
                : qsTr("The administrator password is set.");
        };
        xhr.open("GET", "https://" + keyVault.vaultName.toLowerCase() + ".vault.azure.net/secrets/" +
                 keyVault.secretName + "?api-version=7.4");
        xhr.setRequestHeader("Authorization", "Bearer " + token);
        xhr.send();
    }

    Timer {
        id: _kvPoll
        repeat: true
        onTriggered: {
            if (page.kvState !== "waiting") { stop(); return; }
            page.kvPost("https://login.microsoftonline.com/" + page.keyVault.tenantId + "/oauth2/v2.0/token", {
                grant_type: "urn:ietf:params:oauth:grant-type:device_code",
                client_id: page.keyVault.clientId,
                device_code: page.kvDeviceCode
            }, function (status, body) {
                if (page.kvState !== "waiting") return;
                if (status === 200 && body.access_token) {
                    _kvPoll.stop();
                    page.kvAccount = page.tokenAccount(body.id_token || "");
                    page.kvFetch(body.access_token);
                } else if (body.error === "authorization_pending") {
                    // Still waiting for them.
                } else if (body.error === "slow_down") {
                    _kvPoll.interval += 5000;
                } else if (body.error === "expired_token") {
                    page.kvFail(qsTr("The code expired. Sign in again for a new one."));
                } else if (body.error === "authorization_declined") {
                    page.kvFail(qsTr("Sign-in was cancelled."));
                } else {
                    page.kvFail(qsTr("Signing in failed: %1").arg(body.error_description || body.error || status));
                }
            });
        }
    }

    // aviuos: the account of the person the machine is for, when the ISO
    // asks (aviuos.installer.signIn: { label, placeholder, domains }), or null.
    property var signIn: @signIn@

    function signInValid(text) {
        var email = text.trim().toLowerCase();
        if (email === "") return true;
        if (!/^[a-z0-9._%+'-]+@[a-z0-9.-]+\.[a-z]{2,}$/.test(email)) return false;
        return signIn.domains.length === 0 || signIn.domains.some(function (d) {
            return email.endsWith("@" + d.toLowerCase());
        });
    }

    function githubChanged(name) {
        Global.insert("aviuos_github", name);
        _githubLookup.restart();
    }

    // After typing stops, so each keystroke isn't a request (GitHub allows
    // 60 an hour without signing in).
    Timer {
        id: _githubLookup
        interval: 800
        onTriggered: {
            var name = _githubField.text.trim();
            if (name === "" || !_githubField.acceptableInput) return;
            var login = name.toLowerCase();
            var useLogin = /^[a-z_][a-z0-9_-]*$/.test(login)
                && (config.loginName === "" || config.loginName === githubLogin);
            var xhr = new XMLHttpRequest();
            xhr.onreadystatechange = function () {
                if (xhr.readyState !== XMLHttpRequest.DONE) return;
                // The full name first: Calamares suggests a login from it,
                // which the GitHub login then replaces.
                try {
                    var profile = JSON.parse(xhr.responseText);
                    if (xhr.status === 200 && profile.name && config.fullName === "")
                        config.setFullName(profile.name);
                } catch (e) { }
                if (useLogin) { githubLogin = login; config.setLoginName(login); }
            };
            xhr.open("GET", "https://api.github.com/users/" + name);
            xhr.send();
        }
    }

    header: Kirigami.Heading {
        Layout.fillWidth: true
        height: 50
        horizontalAlignment: Qt.AlignHCenter
        color: headerTextColor
        font.weight: Font.Medium
        font.pointSize: 12
        text: qsTr("Pick your user name and credentials to login and perform admin tasks")
    }

    ColumnLayout {
        id: _formLayout
        spacing: Kirigami.Units.smallSpacing

        // aviuos: the person the machine is for (aviuos.installer.signIn).
        Column {
            Layout.fillWidth: true
            spacing: Kirigami.Units.smallSpacing
            visible: page.signIn !== null

            Label {
                width: parent.width
                wrapMode: Text.WordWrap
                text: page.signIn !== null ? page.signIn.label : ""
            }
            TextField {
                id: _signInField
                width: parent.width
                placeholderText: page.signIn !== null ? page.signIn.placeholder : ""
                inputMethodHints: Qt.ImhEmailCharactersOnly | Qt.ImhNoAutoUppercase
                onTextChanged: Global.insert("aviuos_signin",
                    page.signIn !== null && page.signInValid(text) ? text.trim().toLowerCase() : "")
            }
            Label {
                visible: page.signIn !== null && !page.signInValid(_signInField.text)
                width: parent.width
                wrapMode: Text.WordWrap
                color: Kirigami.Theme.negativeTextColor
                text: page.signIn !== null && page.signIn.domains.length > 0
                    ? qsTr("Use an address at %1.").arg(page.signIn.domains.join(qsTr(" or ")))
                    : qsTr("That isn't an email address.")
            }
        }

        // aviuos: the GitHub account. Hidden when the login is fixed
        // (aviuos.installer.fixedUser: a single admin account).
        Column {
            Layout.fillWidth: true
            spacing: Kirigami.Units.smallSpacing
            visible: config.isEditable("loginName")

            CheckBox {
                id: _hasGithub
                text: qsTr("I have a GitHub account")
                onToggled: if (!checked) _githubField.text = ""
            }

            RowLayout {
                visible: _hasGithub.checked
                width: parent.width
                spacing: Kirigami.Units.largeSpacing

                Image {
                    Layout.preferredWidth: Kirigami.Units.gridUnit * 3
                    Layout.preferredHeight: Kirigami.Units.gridUnit * 3
                    fillMode: Image.PreserveAspectFit
                    source: _githubField.acceptableInput && _githubField.text.trim() !== ""
                        ? "https://github.com/" + _githubField.text.trim() + ".png?size=96" : ""
                }
                TextField {
                    id: _githubField
                    Layout.fillWidth: true
                    placeholderText: qsTr("GitHub username")
                    validator: RegularExpressionValidator { regularExpression: /[A-Za-z0-9][A-Za-z0-9-]{0,38}/ }
                    onTextChanged: githubChanged(acceptableInput ? text.trim() : "")
                }
            }

            Label {
                visible: _hasGithub.checked
                width: parent.width
                wrapMode: Text.WordWrap
                text: qsTr("Fills in your name and login below. Its profile picture becomes your account picture, " +
                           "and its public SSH keys can log in to this machine.")
                font.weight: Font.Thin
                font.pointSize: 8
                color: commentsColor
            }
        }

        Column {
            Layout.fillWidth: true
            spacing: Kirigami.Units.smallSpacing

            Label {
                width: parent.width
                text: qsTr("What is your name?")
            }

            TextField {
                id: _userNameField
                width: parent.width
                enabled: config.isEditable("fullName")
                placeholderText: qsTr("Your full name")
                text: config.fullName
                onTextChanged: config.setFullName(text)

                palette.base: _userNameField.text.length
                    ? positiveFieldColor : unfilledFieldColor
                palette.highlight : _userNameField.text.length
                    ? positiveFieldOutlineColor : unfilledFieldOutlineColor
            }
        }

        Column {
            Layout.fillWidth: true
            spacing: Kirigami.Units.smallSpacing

            Label {
                width: parent.width
                text: qsTr("What name do you want to use to log in?")
            }

            TextField {
                id: _userLoginField
                width: parent.width
                enabled: config.isEditable("loginName")
                placeholderText: qsTr("Login name")
                text: config.loginName
                validator: RegularExpressionValidator { regularExpression: /[a-z_][a-z0-9_-]*[$]?$/ }

                onTextChanged: acceptableInput
                    ? ( _userLoginField.text === "root"
                    ? forbiddenMessage.visible=true
                    : ( config.setLoginName(text),
                    userMessage.visible = false,forbiddenMessage.visible=false ) )
                    : ( userMessage.visible = true,console.log("Invalid") )

                palette.base: _userLoginField.text.length
                    ? ( acceptableInput
                    ? ( _userLoginField.text === "root"
                    ? negativeFieldColor
                    : positiveFieldColor )
                    : negativeFieldColor )
                    : unfilledFieldColor
                palette.highlight : _userLoginField.text.length
                    ? ( acceptableInput
                    ? ( _userLoginField.text === "root"
                    ? negativeFieldOutlineColor
                    : positiveFieldOutlineColor )
                    : negativeFieldOutlineColor )
                    : unfilledFieldOutlineColor
            }

            Label {
                width: parent.width
                text: qsTr("If more than one person will use this computer, you can create multiple accounts after installation.")
                font.weight: Font.Thin
                font.pointSize: 8
                color: commentsColor
            }
        }

        Kirigami.InlineMessage {
            id: userMessage
            Layout.fillWidth: true
            showCloseButton: true
            visible: false
            type: Kirigami.MessageType.Error
            text: qsTr("Only lowercase letters, numbers, underscore and hyphen are allowed.")
        }

        Kirigami.InlineMessage {
            id: forbiddenMessage
            Layout.fillWidth: true
            showCloseButton: true
            visible: false
            type: Kirigami.MessageType.Error
            text: qsTr("root is not allowed as username.")
        }

        Column {
            Layout.fillWidth: true
            spacing: Kirigami.Units.smallSpacing

            Label {
                width: parent.width
                text: qsTr("What is the name of this computer?")
            }

            TextField {
                id: _hostName
                width: parent.width
                placeholderText: qsTr("Computer name")
                text: config.hostname
                validator: RegularExpressionValidator { regularExpression: /[a-zA-Z0-9][-a-zA-Z0-9_]+/ }

                onTextChanged: acceptableInput
                    ? ( _hostName.text === "localhost"
                    ? forbiddenHost.visible=true
                    : ( config.setHostName(text),
                    hostMessage.visible = false,forbiddenHost.visible = false ) )
                    : hostMessage.visible = true

                palette.base: _hostName.text.length
                    ? ( acceptableInput
                    ? ( _hostName.text === "localhost"
                    ? negativeFieldColor : positiveFieldColor )
                    : negativeFieldColor)
                    : unfilledFieldColor
                palette.highlight : _hostName.text.length
                    ? ( acceptableInput
                    ? ( _hostName.text === "localhost"
                    ? negativeFieldOutlineColor : positiveFieldOutlineColor )
                    : negativeFieldOutlineColor)
                    : unfilledFieldOutlineColor
            }

            Label {
                width: parent.width
                text: qsTr("This name will be used if you make the computer visible to others on a network.")
                font.weight: Font.Thin
                font.pointSize: 8
                color: commentsColor
            }
        }

        Kirigami.InlineMessage {
            id: hostMessage
            Layout.fillWidth: true
            showCloseButton: true
            visible: false
            type: Kirigami.MessageType.Error
            text: qsTr("Only letters, numbers, underscore and hyphen are allowed, minimal of two characters.")
        }

        Kirigami.InlineMessage {
            id: forbiddenHost
            Layout.fillWidth: true
            showCloseButton: true
            visible: false
            type: Kirigami.MessageType.Error
            text: qsTr("localhost is not allowed as hostname.")
        }

        // aviuos: the password from Key Vault, in place of choosing one.
        Column {
            Layout.fillWidth: true
            spacing: Kirigami.Units.smallSpacing
            visible: page.keyVault !== null

            Label {
                width: parent.width
                wrapMode: Text.WordWrap
                text: qsTr("The administrator password comes from %1. Sign in with your %1 account " +
                           "to set it; this needs an internet connection.")
                      .arg(page.keyVault !== null ? page.keyVault.organisation : "")
            }
            Button {
                visible: page.kvState === "idle" || page.kvState === "failed"
                text: qsTr("Sign in to %1").arg(page.keyVault !== null ? page.keyVault.organisation : "")
                onClicked: page.kvStart()
            }
            Label {
                visible: page.kvState === "waiting" && page.kvCode !== ""
                width: parent.width
                wrapMode: Text.WordWrap
                textFormat: Text.StyledText
                text: qsTr("On your phone or another computer, go to <b>%1</b> and enter this code:")
                      .arg(page.kvUri)
            }
            TextEdit {
                visible: page.kvState === "waiting" && page.kvCode !== ""
                readOnly: true
                selectByMouse: true
                font.pointSize: 22
                font.bold: true
                font.family: "monospace"
                color: Kirigami.Theme.textColor
                text: page.kvCode
            }
            Label {
                visible: page.kvMessage !== ""
                width: parent.width
                wrapMode: Text.WordWrap
                color: page.kvState === "failed" ? Kirigami.Theme.negativeTextColor
                     : page.kvState === "done" ? Kirigami.Theme.positiveTextColor
                     : Kirigami.Theme.textColor
                text: page.kvMessage
            }
        }

        Column {
            Layout.fillWidth: true
            spacing: Kirigami.Units.smallSpacing
            visible: page.keyVault === null

            Label {
                width: parent.width
                text: qsTr("Choose a password to keep your account safe.")
            }

            Row {
                width: parent.width
                spacing: 20

                TextField {
                    id: _passwordField
                    width: parent.width / 2 - 10
                    placeholderText: qsTr("Password")
                    text: config.userPassword
                    onTextChanged: config.setUserPassword(text)

                    palette.base: _passwordField.text.length
                        ? positiveFieldColor : unfilledFieldColor
                    palette.highlight : _passwordField.text.length
                        ? positiveFieldOutlineColor : unfilledFieldOutlineColor

                    echoMode: TextInput.Password
                    passwordMaskDelay: 300
                    inputMethodHints: Qt.ImhNoAutoUppercase
                }

                TextField {
                    id: _verificationPasswordField
                    width: parent.width / 2 - 10
                    placeholderText: qsTr("Repeat password")
                    text: config.userPasswordSecondary

                    onTextChanged: _passwordField.text === _verificationPasswordField.text
                        ? ( config.setUserPasswordSecondary(text),
                        passMessage.visible = false,
                        validityMessage.visible = true )
                        : ( passMessage.visible = true,
                        validityMessage.visible = false )

                    palette.base: _verificationPasswordField.text.length
                        ? ( _passwordField.text === _verificationPasswordField.text
                        ? positiveFieldColor : negativeFieldColor )
                        : unfilledFieldColor
                    palette.highlight : _verificationPasswordField.text.length
                        ? ( _passwordField.text === _verificationPasswordField.text
                        ? positiveFieldOutlineColor : negativeFieldOutlineColor )
                        : unfilledFieldOutlineColor

                    echoMode: TextInput.Password
                    passwordMaskDelay: 300
                    inputMethodHints: Qt.ImhNoAutoUppercase
                }
            }

            Label {
                width: parent.width
                text: qsTr("Enter the same password twice, so that it can be checked for typing errors. A good password will contain a mixture of letters, numbers and punctuation, should be at least eight characters long, and should be changed at regular intervals.")
                font.weight: Font.Thin
                font.pointSize: 8
                wrapMode: Text.WordWrap
                color: commentsColor
            }
        }

        Kirigami.InlineMessage {
            id: passMessage
            Layout.fillWidth: true
            showCloseButton: true
            visible: false
            type: Kirigami.MessageType.Error
            text: config.userPasswordMessage
        }

        Kirigami.InlineMessage {
            id: validityMessage
            Layout.fillWidth: true
            showCloseButton: true
            visible: false
            type:  config.userPasswordValidity
                ? ( config.requireStrongPasswords
                ? Kirigami.MessageType.Error : Kirigami.MessageType.Warning )
                : Kirigami.MessageType.Positive
            text: config.userPasswordMessage
        }

        CheckBox {
            id: root
            visible: config.writeRootPassword
            text: qsTr("Reuse user password as root password")
            checked: config.reuseUserPasswordForRoot
            onCheckedChanged: config.setReuseUserPasswordForRoot(checked)
        }

        Label {
            visible: root.checked
            width: parent.width
            text: qsTr("Use the same password for the administrator account.")
            font.weight: Font.Thin
            font.pointSize: 8
            color: commentsColor
        }

        Column {
            visible: ! root.checked
            Layout.fillWidth: true
            spacing: Kirigami.Units.smallSpacing

            Label {
                width: parent.width
                text: qsTr("Choose a root password to keep your account safe.")
            }

            Row {
                width: parent.width
                spacing: 20

                TextField {
                    id: _rootPasswordField
                    width: parent.width / 2 -10
                    placeholderText: qsTr("Root password")
                    text: config.rootPassword

                    onTextChanged: config.setRootPassword(text)

                    palette.base: _rootPasswordField.text.length
                        ? positiveFieldColor : unfilledFieldColor
                    palette.highlight : _rootPasswordField.text.length
                        ? positiveFieldOutlineColor : unfilledFieldOutlineColor

                    echoMode: TextInput.Password
                    passwordMaskDelay: 300
                    inputMethodHints: Qt.ImhNoAutoUppercase
                }

                TextField {
                    id: _verificationRootPasswordField
                    width: parent.width / 2 -10
                    placeholderText: qsTr("Repeat root password")
                    text: config.rootPasswordSecondary

                    onTextChanged: _rootPasswordField.text === _verificationRootPasswordField.text
                        ? ( config.setRootPasswordSecondary(text),
                        rootPassMessage.visible = false,rootValidityMessage.visible = true )
                        : ( rootPassMessage.visible = true,rootValidityMessage.visible = false )

                    palette.base: _verificationRootPasswordField.text.length
                        ? ( _rootPasswordField.text === _verificationRootPasswordField.text
                        ? positiveFieldColor : negativeFieldColor)
                        : unfilledFieldColor
                    palette.highlight : _verificationRootPasswordField.text.length
                        ? ( _rootPasswordField.text === _verificationRootPasswordField.text
                        ? positiveFieldOutlineColor : negativeFieldOutlineColor)
                        : unfilledFieldOutlineColor

                    echoMode: TextInput.Password
                    passwordMaskDelay: 300
                    inputMethodHints: Qt.ImhNoAutoUppercase
                }
            }

            Label {
                visible: ! root.checked
                width: parent.width
                text: qsTr("Enter the same password twice, so that it can be checked for typing errors.")
                font.weight: Font.Thin
                font.pointSize: 8
                color: commentsColor
            }
        }

        Kirigami.InlineMessage {
            id: rootPassMessage
            Layout.fillWidth: true
            showCloseButton: true
            visible: false
            type: Kirigami.MessageType.Error
            text: config.rootPasswordMessage
        }

        Kirigami.InlineMessage {
            id: rootValidityMessage
            Layout.fillWidth: true
            showCloseButton: true
            visible: false
            type:  config.rootPasswordValidity
                ? ( config.requireStrongPasswords
                ? Kirigami.MessageType.Error : Kirigami.MessageType.Warning )
                : Kirigami.MessageType.Positive
            text: config.rootPasswordMessage
        }

        CheckBox {
            Layout.alignment: Qt.AlignCenter
            text: qsTr("Log in automatically without asking for the password")
            checked: config.doAutoLogin
            onCheckedChanged: config.setAutoLogin(checked)
        }

        CheckBox {
            visible: config.permitWeakPasswords
            Layout.alignment: Qt.AlignCenter
            text: qsTr("Validate passwords quality")
            checked: config.requireStrongPasswords
            onCheckedChanged: config.setRequireStrongPasswords(checked),
                rootPassMessage.visible = false
        }

        Label {
            visible: config.permitWeakPasswords
            width: parent.width
            Layout.alignment: Qt.AlignCenter
            text: qsTr("When this box is checked, password-strength checking is done and you will not be able to use a weak password.")
            font.weight: Font.Thin
            font.pointSize: 8
            color: commentsColor
        }
    }
}
