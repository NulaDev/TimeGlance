# TimeGlance

A clock for the KDE Plasma 6 panel, with a month calendar and an agenda from your iCal calendars, such as Google Calendar.

<img src="screenshots/TimeGlance.png" alt="TimeGlance screenshot" width="700">

## Features

- Clock and date in the panel, on one or two lines, with an optional custom date format
- Month calendar with optional week numbers
- Agenda of upcoming events from any number of iCal feeds, including repeating events and time zones
- Events saved only on your PC, with optional repeats
- Birthdays from a vCard file or typed in by hand
- 12- or 24-hour time, seconds, accent color and animations are all optional

## Connect a calendar

Open the widget's settings and go to the calendar page. It explains how to find the iCal address in Google Calendar. Feeds are read-only: TimeGlance can't change your online calendar.

**Keep your secret iCal address private.** Anyone who has it can read your calendar. TimeGlance stores it unencrypted in your Plasma settings, so remove it before sharing those files. Hide your events before posting screenshots, too.

## Install

You need KDE Plasma 6.

```sh
git clone https://github.com/NulaDev/TimeGlance.git
cd TimeGlance
kpackagetool6 --type Plasma/Applet --install package
```

Then right-click your panel or desktop, choose **Add or Manage Widgets…**, and search for **TimeGlance**.

To update, run `git pull`, then the same command with `--upgrade` instead of `--install`, and log out and back in.

To remove it:

```sh
kpackagetool6 --type Plasma/Applet --remove org.timeglance.clock
```

## License

GPL-2.0-or-later. See [LICENSE](LICENSE).
