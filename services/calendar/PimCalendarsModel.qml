import org.kde.CalendarEventsPlugin as Pim

// The PIM calendar list, as kdepim-addons names its module since 26.12
// (org.kde.CalendarEventsPlugin). CalendarBackend tries this file first and
// PimCalendarsModelOld.qml after it, so a system on the older name keeps
// its calendars.
Pim.PimCalendarsModel {}
