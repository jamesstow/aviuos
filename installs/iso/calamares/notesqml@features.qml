import io.calamares.core

import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import org.kde.kirigami as Kirigami

// What the new machine has, in sections. The sections are generated from the
// modules and features at build time (hosts/installer/configuration.nix) and
// substituted in for the placeholder in the sections property:
//
//   [{ name, kind, id?, default?, description?,
//      defaultChoice?: { option, label, default },
//      items: [{ id, title, description, default, standard?,
//                time?: { option, label, default } }] }]
//
// Hardware detected when the live system booted (hosts/installer) is
// preselected: see readDetected.
//
// kind "single" (Hardware) is a radio group, "multi" a list of checkboxes,
// and "feature" one features/<name>: a tick for its standard set that
// expands to the individual apps and the extras. An id is the option path
// under aviuos ("graphics.nvidia", "features.gaming.steam"); the Generic PC
// radio has id "" and enables nothing. A feature with a defaultChoice (Web
// browsers) also asks which of its ticked apps is the default, and sets the
// string option defaultChoice.option to that app's name. An item with a
// `time` (Automatic updates) shows an hour and minute picker while it's
// ticked, and sets the string option time.option to "HH:MM".
//
// A feature counts as on only while every one of its standard apps is
// ticked. Untick one and the feature is recorded off, with the apps still
// ticked recorded on one by one (see lib/mkFeature.nix for why).
//
// Every choice on the page is recorded, not just the changed ones, so the
// machine keeps what its user saw and chose even if the base's defaults
// change later; only features added to the base after the install follow
// its defaults. They go into globalstorage as two JSON objects:
//   aviuos_features  {"features.gaming": true, "podman": false, ...}
//   aviuos_choices   {"features.browsers.selected": "firefox"}
//
// Roles: a flake built on aviuos can offer roles (aviuos.installer.roles,
// e.g. Developer or DevOps). The page then starts with a "What do you do?"
// choice, and every section's defaults are those of the chosen role: the
// sections are generated once per role, by role id, and @roles@ is
// [{ id, title, description }]. Picking a role starts the page again from
// its defaults (and the detected hardware); the role is recorded too
// (aviuos_choices {"role": "devops"}). Without roles there's one set of
// sections, under "".

Page {
    id: page
    width: parent.width
    height: parent.height

    property var byRole: @features@
    property var roles: @roles@
    property string role: roles.length > 0 ? roles[0].id : ""
    property var sections: byRole[role]

    // Start from the role's defaults, the detected hardware on top.
    function resetToDefaults() {
        on = ({});
        picked = ({});
        for (var s = 0; s < sections.length; s++)
            for (var i = 0; i < sections[s].items.length; i++)
                on[sections[s].items[i].id] = sections[s].items[i]["default"];
        revision++;
    }

    function chooseRole(id) {
        if (id === role) return;
        role = id;
        resetToDefaults();
        applyDetected(detectedIds);
        save();
    }

    // Ticked state of every item, by id. QML can't see changes inside a JS
    // object, so bindings that read it also read `revision`, bumped on
    // every change.
    property var on: ({})
    property int revision: 0

    // Installing from an existing configuration repository (the previous
    // page): the repository decides what's installed, so this page has
    // nothing to choose. Calamares can't skip a page conditionally, so it
    // says so and greys out; the install job ignores its answers then.
    property bool usingRepo: false
    Timer {
        interval: 500; running: true; repeat: true
        onTriggered: page.usingRepo = Global.value("aviuos_repo_mode") === "existing"
    }

    Component.onCompleted: {
        resetToDefaults();
        save();
        readDetected();
    }

    // Hardware found when the live system booted (hosts/installer), as item
    // ids. Matching items are ticked: in a one-of section (Hardware) the
    // detected model replaces Generic PC; elsewhere they're added. Nothing
    // detected leaves the defaults, so Generic PC.
    property var detected: []
    property var detectedIds: []

    function readDetected() {
        var xhr = new XMLHttpRequest();
        xhr.onreadystatechange = function () {
            if (xhr.readyState !== XMLHttpRequest.DONE) return;
            try { applyDetected(JSON.parse(xhr.responseText)); } catch (e) { }
        };
        xhr.open("GET", "file://@hardwareFile@");
        xhr.send();
    }

    function applyDetected(ids) {
        detectedIds = ids;
        var found = [];
        for (var s = 0; s < sections.length; s++) {
            var sec = sections[s];
            var hits = sec.items.filter(function (item) { return ids.indexOf(item.id) >= 0; });
            if (hits.length === 0) continue;
            for (var i = 0; i < sec.items.length; i++) {
                var item = sec.items[i];
                var hit = hits.indexOf(item) >= 0;
                if (sec.kind === "single") on[item.id] = (item === hits[0]);
                else if (hit) on[item.id] = true;
            }
            hits.forEach(function (item) { found.push(item.title); });
        }
        detected = found;
        revision++;
        save();
    }

    function isOn(id) { return revision >= 0 && on[id] === true; }

    function set(id, value) {
        on[id] = value;
        revision++;
        save();
    }

    // Every standard app ticked: the feature itself is on.
    function featureOn(section) {
        for (var i = 0; i < section.items.length; i++)
            if (section.items[i].standard && !on[section.items[i].id]) return false;
        return true;
    }

    function headerState(section) {
        if (revision < 0) return Qt.Unchecked;
        var any = false;
        for (var i = 0; i < section.items.length; i++)
            if (on[section.items[i].id]) any = true;
        if (featureOn(section)) return Qt.Checked;
        return any ? Qt.PartiallyChecked : Qt.Unchecked;
    }

    // Header clicked: a fully ticked feature goes off entirely; otherwise
    // its standard set comes on (extras are left as they are).
    function toggleFeature(section) {
        var all = featureOn(section);
        for (var i = 0; i < section.items.length; i++) {
            var item = section.items[i];
            if (all) on[item.id] = false;
            else if (item.standard) on[item.id] = true;
        }
        revision++;
        save();
    }

    // The ticked apps of a section, in page order.
    function ticked(section) {
        var out = [];
        if (revision < 0) return out;
        for (var i = 0; i < section.items.length; i++)
            if (on[section.items[i].id]) out.push(section.items[i]);
        return out;
    }

    // Defaults picked on the page, by section id (an item id).
    property var picked: ({})

    // A section's default app: the one picked if it's still ticked, else
    // the machine's default if ticked, else the first ticked one.
    function defaultFor(section) {
        var choices = ticked(section);
        var ids = choices.map(function (item) { return item.id; });
        var wanted = [picked[section.id],
                      section.id + "." + section.defaultChoice["default"]];
        for (var i = 0; i < wanted.length; i++)
            if (ids.indexOf(wanted[i]) >= 0) return wanted[i];
        return ids.length > 0 ? ids[0] : "";
    }

    function pick(section, id) {
        picked[section.id] = id;
        revision++;
        save();
    }

    // Times picked on the page ("HH:MM"), by item id; the item's default
    // until changed.
    property var times: ({})

    function timeFor(item) {
        return (revision >= 0 && times[item.id]) || item.time["default"];
    }

    function setTime(item, hour, minute) {
        function two(n) { return (n < 10 ? "0" : "") + n; }
        times[item.id] = two(hour) + ":" + two(minute);
        revision++;
        save();
    }

    function save() {
        var features = {};
        var choices = {};
        for (var s = 0; s < sections.length; s++) {
            var section = sections[s];
            if (section.kind === "feature") {
                var featureValue = featureOn(section);
                features[section.id] = featureValue;
                for (var i = 0; i < section.items.length; i++) {
                    var app = section.items[i];
                    // Apps the feature flag doesn't already settle: extras
                    // when it's on, every ticked app when it's off.
                    var implied = featureValue && app.standard;
                    if (on[app.id] !== implied) features[app.id] = on[app.id];
                }
                if (section.defaultChoice) {
                    var chosen = defaultFor(section);
                    if (chosen !== "")
                        choices[section.defaultChoice.option] = chosen.split(".").pop();
                }
            } else {
                for (var j = 0; j < section.items.length; j++) {
                    var item = section.items[j];
                    if (item.id !== "") features[item.id] = on[item.id];
                    if (item.time && on[item.id]) choices[item.time.option] = timeFor(item);
                }
            }
        }
        if (role !== "") choices["role"] = role;
        Global.insert("aviuos_features", JSON.stringify(features));
        Global.insert("aviuos_choices", JSON.stringify(choices));
    }

    ScrollView {
        id: scroll
        anchors.fill: parent
        clip: true
        contentWidth: availableWidth

        ColumnLayout {
            width: scroll.availableWidth
            spacing: Kirigami.Units.smallSpacing

            Kirigami.InlineMessage {
                Layout.fillWidth: true
                visible: !page.usingRepo
                type: Kirigami.MessageType.Positive
                text: page.detected.length > 0
                    ? qsTr("Detected on this machine, and ticked below: %1.").arg(page.detected.join(", "))
                    : qsTr("No specific hardware detected, so it's set up as a Generic PC. Change it below if that's wrong.")
            }

            Kirigami.InlineMessage {
                Layout.fillWidth: true
                visible: page.usingRepo
                type: Kirigami.MessageType.Information
                text: qsTr("You're installing from your own configuration repository, which decides " +
                           "what this machine has. Nothing here applies; just continue.")
            }

            Label {
                Layout.fillWidth: true
                wrapMode: Text.WordWrap
                text: qsTr("Choose what this machine has. What's ticked is the standard desktop; " +
                           "open a section with ▸ to pick individual apps. Anything can be " +
                           "changed later in /etc/nix-config.<br/><br/>" +
                           "Apps beyond the standard set are downloaded during the install, " +
                           "so they need an internet connection.")
            }

            // The role, when the installer offers roles.
            ColumnLayout {
                visible: page.roles.length > 0
                enabled: !page.usingRepo
                Layout.fillWidth: true
                spacing: 0

                ButtonGroup { id: roleRadios }

                Kirigami.Heading {
                    level: 3
                    text: qsTr("What do you do?")
                }
                Label {
                    Layout.fillWidth: true
                    wrapMode: Text.WordWrap
                    text: qsTr("This picks what's ticked below to start with; you can still change any of it.")
                }
                Repeater {
                    model: page.roles
                    delegate: RadioButton {
                        ButtonGroup.group: roleRadios
                        text: modelData.description !== ""
                            ? modelData.title + " — " + modelData.description
                            : modelData.title
                        checked: page.role === modelData.id
                        onClicked: page.chooseRole(modelData.id)
                    }
                }
            }

            Repeater {
                model: page.sections

                delegate: ColumnLayout {
                    id: section
                    enabled: !page.usingRepo
                    Layout.fillWidth: true
                    Layout.topMargin: Kirigami.Units.largeSpacing
                    spacing: 0

                    property var sec: modelData
                    property bool isFeature: sec.kind === "feature"
                    property bool expanded: !isFeature

                    ButtonGroup { id: radios }

                    // Plain sections: a heading.
                    Kirigami.Heading {
                        visible: !section.isFeature
                        level: 3
                        text: section.sec.name
                    }

                    // Features: expand arrow, tri-state tick, description.
                    RowLayout {
                        visible: section.isFeature
                        Layout.fillWidth: true

                        ToolButton {
                            text: section.expanded ? "▾" : "▸"
                            onClicked: section.expanded = !section.expanded
                        }
                        CheckBox {
                            text: section.sec.name
                            font.bold: true
                            tristate: true
                            checkState: page.headerState(section.sec)
                            // Clicking cycles the state itself; take over so
                            // the click means "all on" or "all off".
                            nextCheckState: function () { return checkState; }
                            onClicked: page.toggleFeature(section.sec)
                        }
                    }
                    Label {
                        visible: section.isFeature && section.sec.description !== ""
                        Layout.fillWidth: true
                        Layout.leftMargin: Kirigami.Units.gridUnit * 2
                        wrapMode: Text.WordWrap
                        opacity: 0.75
                        text: section.sec.description || ""
                    }

                    // "Default browser: [Brave ▾]", among the ticked ones.
                    RowLayout {
                        visible: section.isFeature && !!section.sec.defaultChoice
                                 && page.ticked(section.sec).length > 0
                        Layout.leftMargin: Kirigami.Units.gridUnit * 2
                        Label {
                            text: section.sec.defaultChoice ? section.sec.defaultChoice.label + ":" : ""
                        }
                        ComboBox {
                            id: defaultBox
                            property var choices: section.sec.defaultChoice ? page.ticked(section.sec) : []
                            model: choices
                            textRole: "title"
                            currentIndex: {
                                var id = section.sec.defaultChoice ? page.defaultFor(section.sec) : "";
                                for (var i = 0; i < choices.length; i++)
                                    if (choices[i].id === id) return i;
                                return -1;
                            }
                            onActivated: function (index) { page.pick(section.sec, choices[index].id); }
                        }
                    }

                    Repeater {
                        model: section.expanded ? section.sec.items : []

                        delegate: ColumnLayout {
                            Layout.fillWidth: true
                            Layout.leftMargin: section.isFeature ? Kirigami.Units.gridUnit * 2 : 0
                            spacing: 0

                            Loader {
                                sourceComponent: section.sec.kind === "single" ? radio : check
                                property var item: modelData
                            }
                            Label {
                                Layout.fillWidth: true
                                Layout.leftMargin: Kirigami.Units.gridUnit * 2
                                visible: modelData.description !== ""
                                wrapMode: Text.WordWrap
                                opacity: 0.75
                                text: modelData.description
                            }

                            // "Every night at [04] : [00]", while ticked.
                            RowLayout {
                                id: timeRow
                                property var item: modelData
                                visible: !!item.time && page.isOn(item.id)
                                Layout.leftMargin: Kirigami.Units.gridUnit * 2

                                Label { text: timeRow.item.time ? timeRow.item.time.label : "" }
                                ComboBox {
                                    id: hourBox
                                    model: 24
                                    displayText: (currentIndex < 10 ? "0" : "") + currentIndex
                                    delegate: ItemDelegate {
                                        width: hourBox.width
                                        text: (index < 10 ? "0" : "") + index
                                    }
                                    currentIndex: timeRow.item.time
                                        ? parseInt(page.timeFor(timeRow.item).split(":")[0], 10) : 0
                                    onActivated: function (index) {
                                        page.setTime(timeRow.item, index, minuteBox.currentIndex * 5);
                                    }
                                }
                                Label { text: ":" }
                                ComboBox {
                                    id: minuteBox
                                    model: 12   // every 5 minutes
                                    displayText: (currentIndex < 2 ? "0" : "") + currentIndex * 5
                                    delegate: ItemDelegate {
                                        width: minuteBox.width
                                        text: (index < 2 ? "0" : "") + index * 5
                                    }
                                    currentIndex: timeRow.item.time
                                        ? Math.floor(parseInt(page.timeFor(timeRow.item).split(":")[1], 10) / 5) : 0
                                    onActivated: function (index) {
                                        page.setTime(timeRow.item, hourBox.currentIndex, index * 5);
                                    }
                                }
                            }
                        }
                    }

                    Component {
                        id: check
                        CheckBox {
                            text: item.title + (item.standard === false ? qsTr("  (extra)") : "")
                            checked: page.isOn(item.id)
                            onToggled: page.set(item.id, checked)
                        }
                    }

                    // Choosing one model switches every other one off.
                    Component {
                        id: radio
                        RadioButton {
                            text: item.title
                            checked: page.isOn(item.id)
                            ButtonGroup.group: radios
                            onToggled: {
                                if (!checked) return;
                                for (var i = 0; i < section.sec.items.length; i++)
                                    page.on[section.sec.items[i].id] = section.sec.items[i].id === item.id;
                                page.revision++;
                                page.save();
                            }
                        }
                    }
                }
            }
        }
    }
}
