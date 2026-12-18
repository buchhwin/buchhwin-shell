import Quickshell
import QtQuick
import QtQuick.Layouts
import qs.theme
import qs.services
import qs.shell.components
import "../../services/calendar/EventDraftLogic.js" as Draft
import "../../services/calendar/EventEditLogic.js" as Edit
import "../../services/calendar/RecurrenceLogic.js" as Rec
import "../../services/dashboard/EventDateLogic.js" as Dates
import "../../services/appearance/DateFormat.js" as DateFormat

// The day pane's event form (DayPane): a new event on a day ({ mode: "new", day }) or an
// existing one ({ mode: "details", event }). An existing event is shown as it is while
// CalendarService matches it to its calendar entry and becomes the same form, filled in,
// once it can be changed here; one that cannot keeps its details and the way to Merkuro.
// `begin` and `leave` frame each showing; `finished` hands back to the list.
ColumnLayout {
    id: root
    signal finished()
    // The form follows the interface text size: at fixed widths "HH:MM" clipped from 1.1 on.
    readonly property int timeFieldWidth: Math.round(Metrics.timeFieldWidth * Typography.scale)
    readonly property int dateFieldWidth: Math.round(Metrics.dateFieldWidth * Typography.scale)

    // Between begin() and leave().
    property bool active: false
    property var openedArgs: null
    readonly property bool details: !!openedArgs && openedArgs.mode === "details"
    readonly property var event: details ? openedArgs.event : null
    readonly property string saveState: CalendarService.saveState
    readonly property bool saving: saveState === "saving"
    readonly property bool canChange: CalendarService.identityState === "ok" && Edit.sameEvent(CalendarService.identityEvent, event)
    // The form of an existing event, filled in.
    property bool editing: false
    property var original: null
    readonly property bool locked: editing && Edit.timesLocked(event)
    readonly property bool form: !details || editing
    property var draft: Draft.defaultDraft(new Date(), new Date(), "")
    // How often the event repeats, as the form shows it. The rule itself is built by the
    // helper: the form only ever sends these fields.
    property var rule: Rec.emptyDraft(new Date())
    property var originalRule: Rec.emptyDraft(new Date())
    // "single" or "series": which part of a recurring event a save or a delete is meant for.
    // One occurrence is the safer default.
    property string scope: "single"
    readonly property bool recurring: CalendarService.identityRecurs && root.canChange
    readonly property bool wholeSeries: !root.recurring || root.scope === "series"
    // The repetition is offered for a new event and when the whole series is being edited,
    // and only while the rule is one this form can show again.
    readonly property bool repeatEditable: root.form && !root.locked
        && (!root.editing || (root.wholeSeries && root.rule.known))
    readonly property var check: editing ? Edit.validate(draft, original, locked, rule) : Draft.validate(draft)
    readonly property var changedFields: editing ? Edit.changes(original, draft, originalRule, rule) : []
    readonly property int currentDuration: Draft.duration(draft.start, draft.end)
    // The length while both times read as times: typing "10:30" goes through "10:" and
    // "10:3", which do not, and the start's new end is measured with this one.
    property int lastDuration: -1
    onCurrentDurationChanged: if (currentDuration >= 0) lastDuration = currentDuration
    // An existing event without a length (a deadline) keeps none: no fault, and its end
    // follows its start.
    readonly property bool noLength: editing && Edit.noLength(original)
    readonly property color eventColor: details ? CalendarService.colorFor(event) : Colors.accent // style: an event's own colour, a new one the accent

    spacing: Metrics.spaceMd

    function update(changes) {
        draft = Object.assign({}, draft, changes)
        if (saveState === "error" || saveState === "preview") CalendarService.resetSave()
    }

    // The last day the date field could be read as: an end on that day follows a new date
    // (EventDateLogic.withDate).
    property string followDate: ""

    // Previous day / Next day. The date field's own handler takes an end that follows it
    // along at once; the end of a longer event is moved here by as much, and an end the
    // handler already moved is not moved a second time.
    function shiftDay(days) {
        const next = Dates.shiftDay(draft, days)
        dateField.text = next.date
        endDateField.text = next.endDate
    }

    function setRule(changes) {
        rule = Object.assign({}, rule, changes)
        if (saveState === "error" || saveState === "preview") CalendarService.resetSave()
    }

    // Only while shown: a form left for the list keeps its draft, and a Return reaching it
    // then would save the same event again.
    // The field that just appeared starts filled, or the first save fails on a number nobody
    // was asked for; a last day before the event's (the date moved since the form was
    // filled) starts on that day too.
    function chooseEnding(value) {
        setRule({ ending: value })
        if (value === "count") countField.text = String(rule.count)
        else if (value === "until") {
            const until = Draft.parseDate(untilField.text)
            const start = Draft.parseDate(draft.date)
            if (!until || (start && until < start)) untilField.text = draft.date
        }
    }

    function submit() {
        if (!active || saving) return
        if (editing) CalendarService.changeEvent(original, draft, locked, originalRule, rule, root.scope)
        else CalendarService.createEvent(draft, rule)
    }

    function fill(values) {
        draft = values
        titleField.text = values.title
        locationField.text = values.location
        notesField.text = values.notes
        // Before the date goes in, so the end the form was filled with is measured against
        // this form's date and not the last one's.
        followDate = Dates.dayOf(values.date)
        startField.text = values.start
        endField.text = values.end
        dateField.text = values.date
        endDateField.text = values.endDate
        countField.text = String(rule.count)
        untilField.text = rule.until.length ? rule.until : values.date
        draft = values
    }

    function startEdit() {
        if (!canChange) return
        CalendarService.resetSave()
        deleteButton.disarmNow()
        original = Edit.draftFor(event, CalendarService.identityLocation)
        originalRule = Rec.ruleDraft(CalendarService.identity, event.start)
        rule = Object.assign({}, originalRule)
        opened = original
        openedRule = originalRule
        editing = true
        fill(Object.assign({}, original))
        Qt.callLater(() => titleField.focusInput())
    }

    // ---- a form that outlives its pane ---------------------------------------------
    // The dashboard closes on a click on any monitor, and another day or the pane's close
    // takes the form away too: what it held is kept unless it is thrown away (the back
    // arrow, Escape, a save), and handed back when the same day's + or the same event is
    // opened again (EventEditLogic.keptDraft / resumes); any other open starts fresh.
    // What the form was filled with, to tell a typed form from an untouched one.
    property var opened: null
    property var openedRule: null
    property var kept: null
    // An edit to hand back once the event is known to be editable: the event is matched to
    // its calendar entry after the form opens.
    property var pendingResume: null

    function resumeEdit() {
        if (!pendingResume || !active || !details || !canChange) return
        const state = pendingResume.state
        pendingResume = null
        CalendarService.resetSave()
        deleteButton.disarmNow()
        original = state.original
        originalRule = state.originalRule
        opened = state.opened
        openedRule = state.openedRule
        rule = Object.assign({}, state.rule)
        scope = state.scope
        editing = true
        fill(Object.assign({}, state.draft))
        Qt.callLater(() => titleField.focusInput())
    }

    // An existing event turns into its form as soon as it can be changed here.
    function enterEdit() {
        if (!active || !details || editing) return
        if (pendingResume) resumeEdit()
        else startEdit()
    }
    onCanChangeChanged: if (canChange) enterEdit()

    // The second click of the delete button: the first only arms it (ShellButton's
    // `confirm`).
    function deleteEvent() {
        if (!canChange || saving) return
        CalendarService.deleteEvent(root.scope)
    }

    function begin(args) {
        if (active) leave(false)
        active = true
        editing = false
        deleteButton.disarmNow()
        scope = "single"
        openedArgs = args
        const resume = Edit.resumes(kept, args) ? kept : null
        kept = null
        if (args.mode === "details") {
            // Once `details` reads the new arguments - and again when the event is matched,
            // if it is not yet.
            pendingResume = resume
            Qt.callLater(root.enterEdit)
            return
        }
        if (resume) {
            const state = resume.state
            originalRule = state.openedRule
            opened = state.opened
            openedRule = state.openedRule
            rule = Object.assign({}, state.rule)
            fill(Object.assign({}, state.draft))
            Qt.callLater(() => titleField.focusInput())
            return
        }
        const day = Draft.parseDate(args.day || "") || new Date()
        const calendar = Draft.chooseCalendar(CalendarService.newEventCalendars, SettingsService.value("calendar.newEventCalendar"))
        opened = Draft.defaultDraft(day, new Date(), calendar)
        // The draft's own day: late in the evening that is tomorrow.
        originalRule = Rec.emptyDraft(Draft.parseDate(opened.date) || day)
        rule = Object.assign({}, originalRule)
        openedRule = originalRule
        fill(opened)
        Qt.callLater(() => titleField.focusInput())
    }

    // `discard`: thrown away (back, Escape, a save); otherwise kept to hand back. An edit
    // still waiting for its event to be matched is kept as it was.
    function leave(discard) {
        if (!active) return
        kept = discard ? null
            : Edit.keptDraft(openedArgs, { editing: editing, opened: opened, openedRule: openedRule,
                                           draft: draft, rule: rule, original: original,
                                           originalRule: originalRule, scope: scope })
              || pendingResume
        pendingResume = null
        active = false
        editing = false
        deleteButton.disarmNow()
        scope = "single"
        CalendarService.resetSave()
    }

    // The calendar list may arrive after the form opened.
    Connections {
        target: CalendarService
        function onNewEventCalendarsChanged() {
            if (root.active && !root.details && !root.draft.calendarId.length)
                root.update({ calendarId: Draft.chooseCalendar(CalendarService.newEventCalendars, SettingsService.value("calendar.newEventCalendar")) })
        }
        function onSaveStateChanged() {
            if (CalendarService.saveState !== "saved") return
            // A save that lands after the form went (a click elsewhere while the helper was
            // still writing) is in the calendar now: what was kept of it is no draft any
            // more, and handed back it would be saved a second time.
            if (root.active) {
                root.leave(true)
                root.finished()
            } else {
                root.kept = null
            }
        }
    }

    component FieldLabel: ShellText {
        Layout.preferredWidth: Math.round(Metrics.formLabelWidth * Typography.scale)
        role: "small"
        muted: true
    }
    // A hairline between the rows, as a settings card has.
    component Hairline: Rectangle {
        Layout.fillWidth: true
        implicitHeight: Metrics.borderWidth
        color: Colors.borderInner
    }

    // ---- an event that is not (yet) a form -----------------------------------------
    ColumnLayout {
        Layout.fillWidth: true
        visible: root.details && !root.editing
        spacing: Metrics.spaceMd
        RowLayout {
            Layout.fillWidth: true
            spacing: Metrics.spaceMd
            Rectangle {
                Layout.fillHeight: true
                Layout.preferredWidth: Metrics.spaceXs
                radius: width / 2
                color: root.eventColor // style: an event keeps its calendar's colour
            }
            // Title first, the time under it, as the pane's rows read.
            ColumnLayout {
                Layout.fillWidth: true
                spacing: 0
                ShellText {
                    Layout.fillWidth: true
                    text: root.event ? root.event.title : ""
                    role: "title"
                    wrapMode: Text.Wrap
                }
                ShellText {
                    text: root.event ? CalendarService.formatRange(root.event) : ""
                    role: "small"
                    muted: true
                    font.features: { "tnum": 1 }
                }
            }
        }
        // The meeting's way in, above its text: an invitation's text is mostly the link and
        // its boilerplate.
        MeetingJoinButton {
            focusOnTab: true
            event: root.event
            // Goes once the meeting has ended, while the details stay open.
            now: WallClock.minute
        }
        ShellText {
            Layout.fillWidth: true
            visible: text.length > 0
            text: root.event ? root.event.description.trim() : ""
            wrapMode: Text.Wrap
            maximumLineCount: 8
        }
        RowLayout {
            Layout.fillWidth: true
            spacing: Metrics.spaceSm
            visible: reason.text.length > 0
            ShellIcon {
                Layout.alignment: Qt.AlignTop
                glyph: CalendarService.identityState === "checking" ? Icons.busy : Icons.warning
                size: Metrics.iconSm
                color: reason.color
            }
            ShellText {
                id: reason
                Layout.fillWidth: true
                text: CalendarService.identityState === "checking" ? "Checking …" : CalendarService.identityMessage
                role: "small"
                color: CalendarService.identityState === "checking" ? Colors.mutedText : Colors.warning
                wrapMode: Text.Wrap
            }
        }
    }

    // ---- the form ----------------------------------------------------------------
    // Every control is a Tab stop, in the order it is drawn.
    ColumnLayout {
        Layout.fillWidth: true
        visible: root.form
        spacing: Metrics.spaceSm

        RowLayout {
            Layout.fillWidth: true
            spacing: Metrics.spaceMd
            Rectangle {
                Layout.fillHeight: true
                Layout.topMargin: Metrics.spaceXs
                Layout.bottomMargin: Metrics.spaceXs
                Layout.preferredWidth: Metrics.spaceXs
                radius: width / 2
                color: root.eventColor // style: an event keeps its calendar's colour
            }
            ShellTextField {
                id: titleField
                Layout.fillWidth: true
                placeholder: "Title"
                onTextChanged: root.update({ title: text })
                onAccepted: root.submit()
            }
            // Its times are Merkuro's: a padlock, the reason in its bubble.
            InfoTip {
                Layout.alignment: Qt.AlignVCenter
                glyph: Icons.lock
                size: Metrics.iconSm
                text: root.locked ? "Lasts a day or longer: change its times in Merkuro" : ""
            }
        }

        Hairline { visible: !root.locked }
        RowLayout {
            Layout.fillWidth: true
            visible: !root.locked
            FieldLabel { text: "All day" }
            Item { Layout.fillWidth: true }
            ShellToggle {
                checked: root.draft.allDay
                onToggled: value => root.update({ allDay: value })
            }
        }

        RowLayout {
            Layout.fillWidth: true
            visible: !root.locked
            spacing: Metrics.spaceXs
            FieldLabel { text: root.draft.allDay ? "From" : "Date" }
            Item { Layout.fillWidth: true }
            ShellButton {
                icon: Icons.back; variant: "ghost"; compact: true; toolTip: "Previous day"
                onClicked: root.shiftDay(-1)
            }
            ShellTextField {
                id: dateField
                Layout.preferredWidth: root.dateFieldWidth
                selectAllOnFocus: true
                placeholder: "YYYY-MM-DD"
                error: !Draft.parseDate(text)
                onTextChanged: {
                    // Keep a one-day all-day event on one day while the date moves, typed key
                    // by key as well as stepped.
                    const next = Dates.withDate(root.draft, text, root.followDate)
                    root.followDate = next.followed
                    root.update({ date: next.date })
                    if (endDateField.text !== next.endDate) endDateField.text = next.endDate
                    // A weekly rule follows the day the event moves to.
                    if (root.opened && root.openedRule && Draft.parseDate(next.date)) {
                        const weekday = Rec.weekdayMoved(root.openedRule.weekday, root.opened.date, next.date)
                        if (weekday !== root.rule.weekday) root.setRule({ weekday: weekday })
                    }
                }
                onAccepted: root.submit()
            }
            ShellButton {
                icon: Icons.forward; variant: "ghost"; compact: true; toolTip: "Next day"
                onClicked: root.shiftDay(1)
            }
        }

        RowLayout {
            Layout.fillWidth: true
            visible: root.draft.allDay && !root.locked
            spacing: Metrics.spaceXs
            FieldLabel { text: "Until" }
            Item { Layout.fillWidth: true }
            ShellButton { icon: Icons.back; variant: "ghost"; compact: true; toolTip: "Ends a day earlier"; onClicked: endDateField.text = Draft.shiftDate(endDateField.text, -1) }
            ShellTextField {
                id: endDateField
                Layout.preferredWidth: root.dateFieldWidth
                selectAllOnFocus: true
                placeholder: "YYYY-MM-DD"
                error: !Draft.parseDate(text)
                onTextChanged: root.update({ endDate: text })
                onAccepted: root.submit()
            }
            ShellButton { icon: Icons.forward; variant: "ghost"; compact: true; toolTip: "Ends a day later"; onClicked: endDateField.text = Draft.shiftDate(endDateField.text, 1) }
        }

        RowLayout {
            Layout.fillWidth: true
            visible: !root.draft.allDay && !root.locked
            spacing: Metrics.spaceXs
            FieldLabel { text: "Time" }
            Item { Layout.fillWidth: true }
            ShellText {
                visible: root.check.overnight
                text: "+1"
                role: "small"
                muted: true
                font.features: { "tnum": 1 }
            }
            ShellTextField {
                id: startField
                Layout.preferredWidth: root.timeFieldWidth
                selectAllOnFocus: true
                placeholder: "HH:MM"
                error: !Draft.parseTime(text)
                onTextChanged: {
                    // Moving the start keeps the duration.
                    const keep = root.lastDuration
                    root.update({ start: text })
                    if ((keep > 0 || (keep === 0 && root.noLength)) && Draft.parseTime(text))
                        endField.text = Draft.endAfter(text, keep)
                }
                onInputActiveFocusChanged: if (!inputActiveFocus && Draft.parseTime(text)) text = Draft.normalizeTime(text)
                onAccepted: root.submit()
            }
            ShellText { text: "–"; muted: true }
            ShellTextField {
                id: endField
                Layout.preferredWidth: root.timeFieldWidth
                selectAllOnFocus: true
                placeholder: "HH:MM"
                error: !Draft.parseTime(text) || (root.currentDuration === 0 && !root.noLength)
                onTextChanged: root.update({ end: text })
                onInputActiveFocusChanged: if (!inputActiveFocus && Draft.parseTime(text)) text = Draft.normalizeTime(text)
                onAccepted: root.submit()
            }
        }

        RowLayout {
            Layout.fillWidth: true
            visible: !root.draft.allDay && !root.locked
            spacing: Metrics.spaceSm
            FieldLabel { text: "Duration"; Layout.alignment: Qt.AlignTop; Layout.topMargin: Metrics.spaceSm }
            Item { Layout.fillWidth: true }
            ShellSelect {
                // At its own width at the row's end, as in Settings.
                Layout.fillWidth: false
                options: Draft.durations.map(minutes => ({ value: String(minutes), label: Draft.durationLabel(minutes) }))
                // Another length shows as the placeholder, chosen by none.
                current: Draft.durations.indexOf(root.currentDuration) >= 0 ? String(root.currentDuration) : ""
                placeholder: root.currentDuration > 0 ? Draft.durationLabel(root.currentDuration) : ""
                onSelected: value => endField.text = Draft.endAfter(startField.text, Number(value))
            }
        }

        // ---- how often it repeats -------------------------------------------------
        // One occurrence of a series keeps the series' rule: only the series itself decides
        // how often it happens.
        Hairline { visible: root.repeatEditable || (root.editing && (root.recurring || !root.rule.known)) }
        ShellText {
            Layout.fillWidth: true
            visible: root.editing && root.recurring && !root.wholeSeries
            // A rule only Merkuro can show is not described (ruleDraft leaves it empty).
            text: root.rule.known ? "Repeats with its series: " + Rec.describe(root.rule) + "." : "Repeats with its series."
            role: "small"
            muted: true
            wrapMode: Text.Wrap
        }
        // A rule only Merkuro can change: the row, with a padlock for its select.
        RowLayout {
            Layout.fillWidth: true
            visible: root.editing && root.wholeSeries && !root.rule.known
            spacing: Metrics.spaceSm
            FieldLabel { text: "Repeat" }
            Item { Layout.fillWidth: true }
            InfoTip {
                Layout.alignment: Qt.AlignVCenter
                glyph: Icons.lock
                size: Metrics.iconSm
                text: "Repeats in a way only Merkuro can change"
            }
        }

        RowLayout {
            Layout.fillWidth: true
            visible: root.repeatEditable
            spacing: Metrics.spaceSm
            FieldLabel { text: "Repeat"; Layout.alignment: Qt.AlignTop; Layout.topMargin: Metrics.spaceSm }
            Item { Layout.fillWidth: true }
            ShellSelect {
                Layout.fillWidth: false
                // All six choices at once: the default list height cuts the last one off.
                listHeight: Metrics.popupListHeight
                options: Rec.repeatOptions()
                current: root.rule.repeat
                onSelected: value => root.setRule({ repeat: value })
            }
        }

        RowLayout {
            Layout.fillWidth: true
            visible: root.repeatEditable && root.rule.repeat.length > 0
            spacing: Metrics.spaceSm
            FieldLabel { text: "Ends"; Layout.alignment: Qt.AlignTop; Layout.topMargin: Metrics.spaceSm }
            Item { Layout.fillWidth: true }
            ShellSelect {
                Layout.fillWidth: false
                options: Rec.endingOptions()
                current: root.rule.ending
                onSelected: value => root.chooseEnding(value)
            }
        }

        RowLayout {
            Layout.fillWidth: true
            visible: root.repeatEditable && root.rule.repeat.length > 0 && root.rule.ending === "until"
            spacing: Metrics.spaceSm
            FieldLabel { text: "Last day" }
            Item { Layout.fillWidth: true }
            ShellTextField {
                id: untilField
                Layout.preferredWidth: root.dateFieldWidth
                selectAllOnFocus: true
                placeholder: "YYYY-MM-DD"
                error: !Draft.parseDate(text)
                onTextChanged: root.setRule({ until: text })
                onAccepted: root.submit()
            }
        }

        RowLayout {
            Layout.fillWidth: true
            visible: root.repeatEditable && root.rule.repeat.length > 0 && root.rule.ending === "count"
            spacing: Metrics.spaceSm
            FieldLabel { text: "Times" }
            ShellText {
                Layout.fillWidth: true
                text: Rec.describe(root.rule)
                role: "small"
                muted: true
                horizontalAlignment: Text.AlignRight
                wrapMode: Text.Wrap
            }
            ShellTextField {
                id: countField
                Layout.preferredWidth: root.timeFieldWidth
                selectAllOnFocus: true
                placeholder: "10"
                onTextChanged: root.setRule({ count: Number(text) })
                onAccepted: root.submit()
            }
        }

        // ---- which calendar ---------------------------------------------------------
        // An edited event stays in its calendar (moving one is Merkuro's).
        Hairline { visible: !root.editing }
        RowLayout {
            Layout.fillWidth: true
            visible: !root.editing && CalendarService.newEventCalendars.length > 0
            spacing: Metrics.spaceSm
            FieldLabel { text: "Calendar"; Layout.alignment: Qt.AlignTop; Layout.topMargin: Metrics.spaceSm }
            Item { Layout.fillWidth: true }
            // A local calendar never reaches the phone; said before the event
            // is created, by a warning sign beside the choice.
            InfoTip {
                Layout.alignment: Qt.AlignVCenter
                glyph: Icons.warning
                ink: Colors.warning
                size: Metrics.iconSm
                text: Draft.calendarIsLocal(CalendarService.newEventCalendars, root.draft.calendarId)
                    ? "Only on this computer: pick an account calendar to see it on your phone" : ""
            }
            ShellSelect {
                Layout.fillWidth: false
                options: CalendarService.newEventCalendars
                current: root.draft.calendarId
                listHeight: Metrics.popupListHeight / 2
                onSelected: value => root.update({ calendarId: value })
            }
        }
        ShellText {
            Layout.fillWidth: true
            visible: !root.editing && CalendarService.newEventCalendars.length === 0
            text: CalendarService.status === "ok" ? "No writable calendar found. Add one in Merkuro."
                : CalendarService.status === "loading" ? "Loading calendars …"
                : "KDE calendars are unavailable."
            role: "small"
            color: Colors.warning
            wrapMode: Text.Wrap
        }

        Hairline {}
        ShellTextField {
            id: locationField
            Layout.fillWidth: true
            icon: Icons.location
            placeholder: "Location"
            onTextChanged: root.update({ location: text })
            onAccepted: root.submit()
        }
        ShellTextField {
            id: notesField
            Layout.fillWidth: true
            icon: "󰎞"
            placeholder: "Notes"
            onTextChanged: root.update({ notes: text })
            onAccepted: root.submit()
        }
    }

    // ---- this occurrence or the whole series ----------------------------------------
    RowLayout {
        Layout.fillWidth: true
        visible: root.recurring && (root.editing || !root.saving)
        spacing: Metrics.spaceSm
        ShellIcon { glyph: "󰑖"; size: Metrics.iconSm; color: Colors.mutedText }
        Item { Layout.fillWidth: true }
        SegmentedControl {
            compact: true
            options: [{ value: "single", label: "This" }, { value: "series", label: "All" }]
            current: root.scope
            onSelected: value => { root.scope = value; CalendarService.resetSave() }
        }
    }

    // ---- messages ----------------------------------------------------------------
    ShellText {
        Layout.fillWidth: true
        visible: !CalendarService.writeAllowed && root.saveState !== "preview" && (root.form || root.canChange)
        text: "Dry run: shows what would be written, nothing is saved."
        role: "small"
        color: Colors.warning
        wrapMode: Text.Wrap
    }
    ShellText {
        Layout.fillWidth: true
        visible: root.saveState === "error" || root.saveState === "preview" || (root.saving && text.length > 0)
        text: CalendarService.saveMessage
        role: "small"
        color: root.saveState === "error" ? Colors.danger : root.saving ? Colors.mutedText : Colors.warning
        wrapMode: Text.Wrap
    }
    Rectangle {
        Layout.fillWidth: true
        visible: root.saveState === "preview"
        implicitHeight: commandText.implicitHeight + Metrics.spaceSm * 2
        radius: Metrics.radiusInner
        color: Colors.surface2
        border.width: Metrics.borderWidth
        border.color: Colors.borderInner
        Text {
            id: commandText
            anchors.fill: parent
            anchors.margins: Metrics.spaceSm
            text: CalendarService.previewText
            color: Colors.text
            font.family: Typography.monoFamily
            font.pixelSize: Typography.captionSize
            wrapMode: Text.WrapAtWordBoundaryOrAnywhere
            textFormat: Text.PlainText
            renderType: Typography.renderType
        }
    }

    // ---- the buttons ----------------------------------------------------------------
    RowLayout {
        Layout.fillWidth: true
        spacing: Metrics.spaceSm
        ShellButton {
            id: deleteButton
            icon: Icons.remove
            toolTip: root.recurring && root.wholeSeries ? "Delete the series" : "Delete"
            variant: "ghost"
            confirm: true
            confirmText: root.recurring && root.wholeSeries ? "Delete all?" : "Delete?"
            visible: root.editing && (root.canChange || root.saving)
            enabledState: root.canChange && !root.saving
            // Arming clears an earlier error or preview.
            onArmedChanged: if (armed) CalendarService.resetSave()
            onClicked: root.deleteEvent()
        }
        ShellText {
            // What stops the save is an error and reads as one; "Saving …" and "No changes"
            // are news, not faults, and stay quiet.
            readonly property bool fault: !root.saving && !root.check.ok && root.saveState !== "error"
                && (root.editing || root.draft.title.trim().length > 0)
            Layout.fillWidth: true
            visible: root.form
            text: root.saving ? "Saving …"
                : fault ? root.check.error
                : root.editing && !root.changedFields.length && root.saveState === "" ? "No changes" : ""
            role: "small"
            color: fault ? Colors.danger : Colors.mutedText
            elide: Text.ElideRight
        }
        Item { Layout.fillWidth: true; visible: !root.form }
        ShellButton {
            icon: Icons.leavesPanel
            text: "Merkuro"
            variant: "accent"
            visible: root.details && !root.editing && !root.canChange
            onClicked: CalendarService.openManager()
        }
        ShellButton {
            text: CalendarService.writeAllowed ? "Save" : "Show request"
            variant: "accent"
            visible: root.form
            // Not while the shell cannot write (createEvent and changeEvent refuse too).
            enabledState: root.check.ok && !root.saving && (!root.editing || root.changedFields.length > 0)
                && !CalendarService.writesBlocked
            onClicked: root.submit()
        }
    }
}
