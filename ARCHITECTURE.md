# Architecture

Decisions for the Expense Tracker app. The app is called "Spill the Bills". The scope is in BUILD_LIST.md.

## Versions
- **1.0.0** (2026-11-16): the first working app, with the light theme and a permanent signing key.
- **1.1.0** (2026-11-19): category budgets and the Google Drive backup. The newest release on GitHub until 2.0.0.
- **1.2.0** (2026-12-02): bill reminders, Occasions, All expenses, the emoji library and the bottom bar with Insights. Installed on the user's phone only, never released.
- **2.0.0** (2026-12-03): the budget page, groups in the pocket button, the fixes of the app review and the speed review. The user chose 2.0.0 over 1.3.0: "so many new features and improvements were added to the app". Released on GitHub the same day.
- **After 2.0.0** (2026-12-24): "Paid" on a bill asks whether the expense is already added. Installed on the user's phone, still as 2.0.0 (version code 4), and not in the 2.0.0 files on GitHub.
- The number after `+` in `pubspec.yaml` (the version code) goes up by one with every version a phone gets; a phone refuses a lower one.

## Platform
- Android first, iPhone later. Must be cross-platform.

## Framework and language
- **Flutter, written in Dart.**
- Why: the fastest response to touch, scroll and swipe without tuning. Its own rendering engine (Impeller) draws animations and charts at the phone's full refresh rate. The app looks the same on Android and iOS, pixel for pixel.
- iPhone builds from Windows through a cloud build service (for example Codemagic). No Mac needed.
- Alternatives considered: React Native + Expo (TypeScript), Kotlin Multiplatform.

## Database
- **Drift (SQLite), stored on the phone only.** No server, no sign-in.
- Why: reports and charts need totals by day, month and category, which SQL handles natively. Reactive queries refresh the UI as soon as data changes. Backup is a single database file.
- Alternatives considered: ObjectBox, Hive, Isar (original Hive/Isar authors stopped maintaining them).
- **Schema 4.** 2 gave each default category its own colour, 3 added budgets, 4 added reminders and occasions. One index, on an expense's pocket and day.
- **Queries run on a thread of their own** (drift_flutter's background database), so reading never holds the screen.
- **Amounts** are whole numbers of hundredths, at most nine whole digits wherever one is typed (keypad, type to add, a budget). The calculator rounds half a hundredth up every time.
- **Days** are whole numbers too (days since 1970), so a date never shifts with the time zone.

## Pockets
- **Expenses are stored per pocket.** Each expense carries the pocket it belongs to. There is always a Default pocket.
- **Stored once for the whole app:** categories, the words type to add has learned, and settings.
- **Receipt photos** belong to their expense and are removed with it. Deleting a pocket removes its expenses and their photos.
- **Combined view of all pockets:** built 2026-12-02 as All expenses. It reads one month of expenses across every pocket and occasion; nothing in the stored data changed for it.

## Occasions (built 2026-12-02)
- **An occasion is a pocket row with a group.** Its expenses point at it exactly like a pocket's, so every query that takes a pocket leaves them out, and no total, chart or budget needed a change for occasions.
- **Groups** ("Tour", "Gifts", or the user's own) have their own table. A group no occasion uses is removed.
- **Finished** is a time stamp on the row. A finished occasion leaves Home and Add expense; its expenses stay.
- **Listing:** the pockets repository lists rows without a group, the occasions repository the rows with one.
- **The pocket button** (decided 2026-12-03) lists a card per group, not per occasion: the groups with an open occasion first, then the two groups finished last, so the part is never empty once an occasion exists. A group has its own page.
- **Deleting** an occasion deletes its expenses. Deleting a group's last occasion removes the group too, and the app steps back past the group's page, which no longer exists.

## Budgets
- **One amount per category per pocket,** repeated every month. Rings on Home rows and on Add/Edit tiles show how much of it the month has used.
- **The budget page** (built 2026-12-03) shows one month against the budget, the six months before it and the month's expenses. It reads the category's expenses straight from the database; nothing new is stored. Earlier months use today's budget, since budgets keep no history. A month still to come that already has expenses shows what is left or over, not "Not started".
- **Toasts** after a save name the pocket when the expense is not in the pocket in use.

## Bill reminders (built 2026-12-02)
- **Stored on the phone** like everything else: name, category, pocket, optional amount, repeat (daily, weekly, monthly), time of day, and the day it is next due.
- **Notifications:** flutter_local_notifications, scheduled on the phone as exact alarms that also fire while the phone is idle (the `USE_EXACT_ALARM` permission, which Android gives without asking; where the phone refuses, inexact alarms, which can come up to an hour late). No server and no push service. Each reminder has one notification per day, scheduled 14 days ahead: "X is due today" at its time on the due day, then "X is still to pay" on each day after (the plugin cannot start a daily notification on a later day, so none is daily). Each one leaves the screen after 23 hours, so a bill never shows twice. A sync (at start, when the app comes back, after every change) compares the plan with what the phone holds, schedules only what differs and adds the days ahead: scheduling everything again would cancel a notification the phone is about to show. So the notifications only run out when the app has not been opened for 14 days. A notification on screen is taken away once its bill is paid, skipped or deleted.
- **Paying** asks first (since 2026-12-24): "Add the expense" opens Add expense filled in, and saving it moves the reminder to its next date; "Already added" moves it without adding anything, with Undo. The second choice shows the expense that looks like the payment: the newest one in the bill's category and pocket since the bill was last due. For a bill with a name of its own ("Netflix" in Online Subscriptions) the name must be in the title, or the amount the usual one. The app only shows it; the user decides.
- **A tap on a notification** goes to Reminders, and its "Paid" asks the same question there. If an expense is being added or edited, the app asks "Discard?" first; "Skip this time" is done either way.
- **Time zones:** local times need a table of the world's zones. The app ships the table of the years around now (see Speed).

## Charts
- **fl_chart**, plus custom-painted touches where needed (for example the ring chart center).
- Why: free and open source, light, fully restylable (gradients, rounded segments, glow), built-in touch handling and animations.
- Interactions: tap a ring slice to pop it out, tap a column to see its value, animated transitions when switching periods.
- Process: chart design mockups go to the user for approval before building.
- Alternatives considered: Syncfusion Flutter Charts (closed source, corporate look), fully hand-drawn (most effort).

## Backup (built 2026-11-19)
- **Google Drive only.** A copy on the phone was dropped: it is lost with the phone.
- **What:** one zip per backup, a `VACUUM INTO` snapshot of the whole database (expenses, pockets, categories, budgets, learned words, settings) plus the receipt photos expenses use, and a manifest (format, schema, counts).
- **Where:** a "Spill the Bills backups" folder in the user's own Drive. The app asks only for `drive.file`, so it sees nothing but its own files. Plain HTTPS calls to the Drive v3 API; no Google client library.
- **When:** once a day when the app opens or comes back (signed in, not yet today, at least one expense, never with Google's screens), plus "Back up now". The newest 10 are kept.
- **Restore:** download, check (refuses damaged files and backups from a newer app), upgrade an older backup's schema, then copy every table into the live database in one transaction. Settings starting with `backup.` stay as they are on this phone.
- **Sign-in:** google_sign_in 7 (Credential Manager) for the account, and authorization tokens for `drive.file` by email, so the daily backup needs no UI. Only a missing token means "sign in again"; a Google error is a failed try, and the daily backup tries again later. Any Google account works; Change account and Sign out are on the backup screen.
- **One at a time:** a restore does not start while a backup runs. Clear cache leaves a running backup's or restore's files alone. A backup that went up stays a success even when removing old ones fails.
- **Packing** the zip runs on a thread of its own (see Speed).
- **Google Cloud:** project `spill-the-bills`; an Android OAuth client (package name + the release key's SHA-1) and a Web client used as the server client. Only builds signed with the permanent key can sign in.

## Import
- **First build:** CSV, Excel and JSON. User maps columns once (date, amount, category, note), sees a preview, then imports.
- **AI phase:** photos and PDFs (receipts, bank statements). Text reading without AI is unreliable, so it moves there.
- **Reading rules** (settled in the app review of 2026-12-03): ".50" is half a unit; a two-digit year "98" is 1998; a time of day beside the date and ordinal days ("October 18th") are read; a file without a header row keeps its first row; Excel's Windows CSV and UTF-16 files keep their accents.
- **Duplicates:** an expense already in the app (same date, amount, category and title, spaces aside) is skipped. Two equal rows in the file against one in the app add the second.
- **All or nothing:** a failed import leaves nothing behind, not even the categories it made.
- **Left as they are:** a cell holding an Excel formula imports blank; "-75" is saved as 75; row numbers in messages drift after a field with a line break.

## Export
- **First build:** Excel (.xlsx) and CSV for a chosen date range. CSV re-imports cleanly.
- **Later:** PDF monthly report with charts, once chart design is final.
- **Periods:** "This month" and "This year" cover the whole period, with expenses dated later in it, as Home does.
- **Left as it is:** a title that starts with "=" is written as it is; a spreadsheet may read it as a formula.

## Distribution
- **During development:** install directly over USB (adb). Free and instant. Always a release build signed with the permanent key, after a Drive backup; a debug build cannot update it.
- **Releases on GitHub:** `app/tool/release.ps1` builds two APKs with one version code, both signed with the permanent key: a 64-bit file (about 23 MB) and an all-phones file (about 65 MB). The script stops if a file is signed with another key. The user publishes the release in the browser: the GitHub tool on the development PC is signed in to another account.
- **Later (optional):** Google Play private/internal testing track for automatic updates. iPhone later needs an Apple Developer account.

## Internals
- **State management:** Riverpod. Totals and charts update instantly across screens. A tab that is not on screen pauses its queries.
- **Today** moves on at midnight and when the app comes back to the screen: Android keeps an app alive for days, and a date read once at start went stale. A screen that follows "this month" keeps no month of its own until the user picks one.
- **Messages after waiting:** a toast shown after the app waited for something is sent to the app's top layer, so it still shows when the screen that asked has closed.
- **Navigation:** go_router.
- **Receipt photos:** stored compressed in the app's private folder on the phone. Included in Drive backups.
- **Analytics / tracking / crash services:** none. Nothing leaves the phone except the user's own Drive backup.
- **Internet:** not required. The app works fully offline; the optional Google Drive backup is the only online part.
- **Testing:** about 1,250 automated tests (totals, dates, amounts, import, type-to-add parsing, and the screens themselves), plus about 200 screenshot tests for the look. Bug fixes start with a failing test.
- **App review** (2026-12-03): every area was read and tried for mistakes; about thirty fixes, each with its test. The list is in BUILD_LIST.md.

## Speed (reviewed 2026-12-03)
- **On the phone (90 Hz, 830 expenses):** cold start about 0.3 s; scrolling, month swipes and opening Add, Calendar and Charts lose at most a frame or two. The changes below are for a history that keeps growing, and for size.
- **Backup packing** runs on a thread of its own (`Isolate.run` in `writeBackup`). Every receipt photo is read once; on the screen's thread that held the app still for as long as it took (200 photos: 0.4 s on a PC, longer on a phone).
- **Charts and Calendar** read a pocket's whole history at once (`spendIndexProvider`) as plain SQL rows. drift's typed rows took ten times as long there (four years of expenses: 194 ms against 18 ms on a PC).
- **Time zones:** the table of the years around now (`latest_10y`), a quarter of the full one. A test checks it gives every zone the same local times two years ahead.
- **64-bit APK:** a build for one kind of phone packs only that kind's plugin libraries (`android/app/build.gradle.kts`): 27.2 MB became 23.7 MB. The all-phones build keeps all three kinds.
- **Start:** the settings table is read once, and the system-bar calls run while the database opens.
- **Checked and left alone:** lists build only the rows on screen; hidden tabs do no work when data changes (Riverpod pauses them); the month queries use the `(pocket, day)` index and take 2 to 3 ms at 16,000 expenses; an index on the day alone gained nothing.
