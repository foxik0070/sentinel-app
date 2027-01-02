# History of Changes - Sentinel Client Android App

## 2027.01.006
### New

- **Answer a message from its notification**, sent only from an unlocked phone and with a sign-in by API key.
- **Follow a finding or a machine:** every change of it rings (API key and running in the background).
- **Hand the duty over:** the open critical and taken over findings with your note as a private message (on the screen of duties).
- **Widgets:** a new one with the duty of the day and your next one; the numbers count the Sentinels you choose.
- **Full screen for a critical finding during your duty**, off at first; it says only the severity and the Sentinel.
- **Backup of settings** into a file encrypted with a password, without keys and accounts.
- **What leaves the phone**, on one screen with its switches; the report about the phone can be switched off.
- **Watch:** refresh now, open a finding on the phone, "I know about it" (off at first, confirmed on the watch), own notifications with "In an hour" and "Detail", a vibration the evening before and at the start of your duty, a bar showing the place in a long list, whole names of countries for a screen reader.
- **Watch privacy:** names and texts encrypted on the watch, erased after a chosen time without the phone, optionally hidden without a screen lock; copying of notifications to the watch can be switched off.
- **The screen "Watch"** says what the watch really received, why data are old and what helps, shows what the watch gets and guides the installation.

### Fixes

- Watch: "I know about it" says "Taken over" only after the server has accepted it; otherwise it says that it did not work and why (no API key, no connection, refused).
- A watch with an older application was told "0 critical" while a Sentinel was missing and a machine offline.
- A Sentinel that did not answer was asked every minute when a widget or a watch build was in use.
- The watch update was downloaded again at every start while the watch waited for you; the automatic and the manual hand-over could write the same file. By itself it now downloads only on an unmetered network.
- A failed installation of an update says why; the package is checked (name, signature, newer) before Android is asked.
- A failure of one of the Alert views no longer removes the blocks or the globe from the watch.
- Data for a watch are collected only while one is paired. No other app can draw over a question.
- Watch: Sentinels whose names start the same are told apart and each keeps its own colour.

## 2027.01.005
### New

- **Traps in detail** (tab Alert → Trap), drawn: the flow country → trap → furthest step → outcome, a funnel of how far the sources got (all and each trap), a map of where they come from, charts in time with their numbers on a tap, the heat map of days and hours, and the way of every source from its connection to the block. A tap on a node, a band, a step or a country says who it was. Every drawing is also there as numbers. Also totals, the most frequent values, the games, the notice experiment and the web maze. It needs Sentinel 2027.01.003 or newer with an Alert that has the view; an older one is said. What attackers typed is shown only when the server gives it (administrators).

### Fixes

- **After an update of the app the watch gets fresh data by itself.** It kept what the older version had sent until **Send now** was pressed. A Sentinel that does not answer is asked again at the next start.

## 2027.01.004
### New

- **Watch: swipe to the side to see one Sentinel alone.** The first view is all of them together, then each one you chose for the watch; every page says at its top which view it is. In the view of one, the globe, findings, machines offline, duty and attacks are only its own.
- **Watch: in the view of all, each Sentinel has its own colour:** on the globe (a dot for each one attacked from a country), in the list of countries and on the rows, with a legend of names.
- A swipe to the right goes back one view; on the first one it closes the application as before. The tiles and the field on the watch face show all together.
- The views need this version in both the phone and the watch.

### Fixes

- **Watch: a Sentinel that had critical findings and stopped answering no longer turns the watch green.** The ring is amber, the zero too, and its line says how many there were and from when.
- **Watch: the field on the watch face keeps critical notifications** after the last change of the day instead of showing a dash.
- **Watch: new numbers and findings arrive also while an update is being received.**
- **The widget never says the address of a Sentinel:** one without numbers is named by the name you gave it, otherwise "Sentinel 2"; with the app lock only how many there are.
- **The message prepared for L2 is about the finding it was opened from.** A prepared text you did not change is replaced; your own text stays and the new line is added below it.

## 2027.01.003
- **The update of the watch application shows how it goes.** The phone says which attempt of three runs, how long it has taken, why the attempt before failed and how it ended, and it refreshes by itself. The watch says how many megabytes have arrived while the application is open, keeps its screen on meanwhile, and says that it is installing.
- **Sent means the watch has said so.** A closed connection counted as done also when the watch had stopped the application and had no file; now the phone waits for the watch to confirm and otherwise tries again.
- **The watch is asked to stay awake while it receives an update,** for at most 10 minutes, and the application does not finish its part before the transfer has ended. Watches with an older application do not have this yet.
- **The watch application no longer crashes after it has updated itself.**
- **The Devices window of Sentinel knows this phone:** the app tells each Sentinel you are signed in to its version, the model of the phone, the Android version and the connected watches, with the ids that Sentinel already has for the phone. No address and no secret. An older Sentinel is left alone.

## 2027.01.002
- **A critical finding during your duty** has the button **I know about it**, which takes it over. Once the finding is older than the chosen time (More → Look and language, 15 minutes at first), a button writes to the person of the second level; the message is prepared and you send it.
- **The widget no longer shows numbers as complete when a Sentinel has none:** it names that Sentinel, shows "2+" for at least two and "?" instead of a zero.
- **Updates have to be signed.** The app takes what the repository says about a new version, and the checksum of the watch application, only with the signature of the release key of Sentinel. A file put on the server by somebody else is not offered.
- **Update of the watch application from the phone:** Google Play services now send and receive the file, and the phone no longer closes the connection before the watch has read it. A broken transfer is tried up to three times, the start of the app and **Update now** never send at once, and a failure says why.

## 2027.01.001
- With three Sentinels the header shows all of them at once, each with its state only; when the data were last read is in the sheet behind a long press.

### The watch

- **New look of the watch application:** the first screen shows the state by colour, icon and a ring around the edge, and of which Sentinels it is. Every section is a page of its own with a title, an icon and cards; a swipe or the bezel goes from page to page, with the position on the right edge. The globe fills a page of its own and turns only while that page is seen.
- **A Sentinel without numbers no longer turns the screen into a question mark.** The ones with current numbers are counted and named; the others are one quiet line each. One that only sends notifications says so, and its critical notifications not yet seen on the phone are counted and turn the watch red. Nothing only says that something is not known.
- **The duty of the day is not there at all** when there is nothing to show of it.
- **Switched off Sentinels:** the watch says that only the chosen ones are counted.
- **Four more tiles:** attacks with a picture of the globe, each Sentinel, the last critical findings and the duty of the day. A tap opens the matching page.
- The complication says of which Sentinel the number is when it is not of all of them.

### Fixes

- **More → Watch → Send now** no longer raises "Data could not be loaded" over the app for a Sentinel that cannot be reached; the screen says for each Sentinel whether current data were sent or it is not reachable, and how old its data are. Other reads in the background do not raise it either.

## 2026.12.018

### New

- **More → Watch** (the build with a watch): the connected watches with the version of Sentinel on them, a hint when it is missing, when something was last sent and **Send now**. You choose which Sentinels and what the watch shows and in which order, whether names and texts go to it (off by default with the app lock on) and a vibration on a new critical finding with quiet hours.
- **An application on the watch** (a tap on the tile or the complication): numbers per Sentinel, the last critical findings, duty of the day and your next one, attacks and blocks of Alert, offline machines by name, and a globe with the countries of the attacks. It only shows.
- **The watch application updates itself** from the phone: at the start of the app and with **Update now**. It checks the checksum, the name, the signature and the version. Installing 2026.12.018 itself, and allowing the watch once to install packages, is still done with adb.

### Fixes

- **No green "all is well" over a Sentinel that is not known:** a Sentinel without numbers, with old ones or only sending notifications is named on the watch, and zero is then shown as "?".
- **The header of the phone** follows the colour of the shown Sentinel only, so it is green when that one is connected even if others only send notifications. With three and more Sentinels their tabs are again one line "state · time" and scroll sideways.
- **More** has the same tabs of Sentinels as the other main screens, and the sentence under "My account and devices" is no longer cut off.

## 2026.12.017

### New

- **Sentinel on a Wear OS watch:** a tile and a complication with the number of critical findings, machines offline, the end of your duty and the time of these numbers. Only numbers go to the watch, no names and no texts, and nothing can be done from it. Numbers older than 45 minutes are shown as a dash.
- It needs the build of the app **with a watch** (it uses a library of Google Play services) and the watch application, installed with adb. The usual build stays without Google libraries. Each build is offered updates of its own kind.

## 2026.12.016

### Security

- Registering the key of this phone never fills in the stored password: you type it. Before, whoever knew the PIN of the phone could add a fingerprint and register a new key.

### Fixes

- The decoy game: names for levels 4 and 5 of the richer game of Sentinel Alert 2026.12.098; a further level is shown by its number.
- The notes on the common channel and on own notifications no longer say that only administrators are notified: since Sentinel Commander 2026.12.198 operators and viewers are notified of messages too.
- A key that stopped working (a new fingerprint) is removed from the Sentinel before a new one is registered, so old keys do not fill the five places of an account.

## 2026.12.015

### New

- **Analysis by AI** on a finding: analysis, hypotheses, causal chain and remediation plan. Only to read; no command is run. The analysis is kept as a comment of the finding, so it is asked about first.
- **Signed by the key of the phone** as well (More → My account and devices): your web sessions and API keys (list and revoke, never create), your paired phones (list, test, remove), a test notification (My notifications), backups and **Back up now**, and wall displays (settings and removal). Needs Sentinel Commander 2026.12.204.
- **Incidents**: findings that appeared together.
- **Planned maintenance** (More → History): add, edit and delete windows of hours and days in which findings of chosen machines are snoozed.
- **Runbooks** and, on a finding, the recorded repair attempts.
- **Suppress an IDS rule** from a network finding or from Network events, everywhere or for one address. It warns that detection gets weaker and needs a reason and the fingerprint; only the web takes it back.
- **Approving and removing a machine is signed by a key of the phone** (opened by your fingerprint), so the password is not sent and accounts with a second factor can do it too. The phone is registered once by a full sign-in. Needs Sentinel Commander 2026.12.204 and a phone with a strong fingerprint reader; otherwise it works as before.
- **Machines waiting for approval** are first in Machines, with **Approve** and **Reject**; the same two buttons are on the page of the machine. Only a superadmin may; the change asks for the fingerprint.
- The page of a machine: **May be switched off** (its silence is not reported) and **Remove the machine**.
- A machine in the Security Center: **Accept the risk** (7, 30 or 90 days, with a note) and **Revoke the acceptance**.
- The page of a machine: **Group**, **Note** and a check that it can be reached (ping and ports).
- Quiet hours can be **switched off and on** (History and ignored → Silencing rules).
- **RT tickets:** the list, taking one, a comment and a change of the state.
- **Documentation and the server:** the documentation in the browser, when the settings last changed, and a restart of the service with a warning.

### Improvements

- A waiting machine no longer counts as silent, not even in the widget.

## 2026.12.014

### New

- **Add a display** (More): scan the QR code of a new Sentinel Dashboard, choose the Sentinel and confirm with the fingerprint. The display gets a key that can only read the wall. Needs Sentinel Commander 2026.12.203.

### Improvements

- The buttons under a finding notification are **Detail**, **Verify** and **In an hour** (instead of **Take it**). **Verify** opens the finding, asks first and shows the verdict; Sentinel resolves a finding that no longer holds.
- **Verify** is also in the menu of a finding.

## 2026.12.013

### New

- **Mute one Sentinel** (its notifications → Mute notifications): for 1 hour, 8 hours, until tomorrow morning, 7 days, a chosen time, or until you switch it on. Nothing of it is shown in Android then, reminders included; findings and the history stay. The header says until when and turns it on again with one tap. **Let critical ones through** is off by default.

### Improvements

- With several Sentinels the header no longer repeats the connection in a line under the title, nor the time of the content under their tiles.
- **Block screenshots** (More → Lock and fingerprint, off by default); it also hides the content in the overview of apps on Android before 13.
- On a tablet and a phone on its side the tabs stand beside the page; the words under the tabs grow with the letters of the phone as far as they fit.
- Heatmap: numbers in the cells and totals, the busiest machines first, whole names, a tap opens the machine.
- Charts of measured values and of a comparison show their time and unit and are described for a screen reader; a comparison has one axis of time.
- Shortcuts under the icon of the app: Findings, Notifications, Who is on duty.
- The language can follow the phone again, and Android 13+ offers it in its own settings of the app.
- A saver interval of loading: 5 minutes.
- The widget is renewed in the background also for a Sentinel with a key and without notifications; with a password sign-in the settings of the Sentinel say why the numbers age.
- Switches have a name for a screen reader.
- A comparison of machines no longer fails on a point without a value.

## 2026.12.012

### Improvements

- With three and more Sentinels all of them are on the screen: three share a row of the header.
- The header shrinks to one row while you read down, a swipe over it switches between Sentinels, and it also names a Sentinel that is not shown but only sends notifications or does not answer. From when the content is stands on the connection card.
- The Findings tab shows how many findings are critical or high; a second tap on a tab goes back to the top; search everywhere (findings, machines, addresses) from every tab.
- Cards also in Security, Alert and More, with better contrast in the dark look; optional colours of the wallpaper (Android 12+); settled findings fade out; a skeleton instead of a spinner on the first load.
- No bare dark screen before the start screen; the More screen has room above its search.
- Findings are divided into new since the last visit, today and older; by severity, critical ones stay on top. New ones are bold.
- A swipe to the right resolves a finding (it can be taken back), a swipe to the left snoozes it.
- Every finding says its severity in words; a group shows its machines without being opened.
- With one finding chosen by a long press the AI can be asked about it, or the list shows only its machine.
- An empty list says when something was last resolved and how many were in a week.
- A finding can be shared as text with machines, addresses and links replaced; the text is shown first.
- Security says on top how many addresses wait for a decision and which is the worst; a row shows the flag of the country and the last attempt.
- A whole group of attacking addresses can be blocked at once after they are shown; a block can be taken back from the message that follows it.
- Exploited vulnerabilities that can be fixed stand first.
- Alert: a number under the globe opens the statistics; the live list has a Block button, a choice of the service and can be paused.
- Machines can be ordered by trouble, disk or name; a row has an icon of its system, a bar of the fullest disk, "offline since" and maintenance, and the groups can be closed.
- The page of a machine shows the last 24 hours of its disk and processor temperature on top.
- Sound and vibration can be tried and set for every severity.
- A notification of a finding has "Take it" and "In an hour"; notifications of one severity lie together with their number.
- A tap on the permanent notification shows the connection. A morning summary of the night can be switched on.
- A finding you resolve yourself takes its notification away without a sound (needs Sentinel Commander 2026.12.200).
- Findings about changed files with the same SSH logins around them can be confirmed together as a planned change, with a note (needs Sentinel 2026.12.200).
- After an update the app says shortly what is new; Look and language shows it again.
- A setup guide after the first Sentinel: the Sentinel (also one for notifications only), notifications, fingerprint lock, battery.
- Report a problem offers to attach a technical listing, shown before; no addresses, names, keys or findings.
- A new Diagnostics screen: connection, last error, background service and server version.
- The widget has a second, larger size with the last critical finding; with the app lock only its time.

## 2026.12.011

### Improvements

- A Sentinel the phone cannot reach can be added for notifications only: name, address and the pairing code of the web. The sign-in can be added later, the pairing stays.
- New look of the main screens: the header says by colour and words how every Sentinel is connected; findings are cards.
- A button reports a problem: it opens a new issue with the app version filled in.
- The start shows the version of the app.
- The permanent notification about the connection no longer puts a number on the icon of the app.
- The app looks for a newer version in its package repository and offers to install it; Android asks before it installs. It can be turned off in Look and language.

## 2026.12.010

### Fixes

- When Do not disturb keeps critical notifications from ringing, the red line says so and a tap opens the settings of Do not disturb.
- A failing question about the server's measurements no longer throws away the newly read findings.
- A request has its own time limit: a server that takes the connection and says nothing no longer blocks all further requests.
- A log that answers late no longer replaces the log opened after it.
- A failed sign-in says what is wrong and what to try; only a certificate that did not pass is offered for confirmation.
- The history of findings and the heat map show the answer to the last filter, not one that arrives late.
- The live log can be connected again after it closed or failed, by a button or by returning to the app.
- The search in More asks for the machines again with the next search; the duty appears when its Sentinel becomes reachable.
- A name of a wiki page with `?` or `#` opens the right page.
- A damaged list of stored Sentinels no longer leaves the app blank after the start: it asks for a new sign-in and keeps the data.

### Security

- With an API key the password is no longer sent with every request, only where the server has to know the person.
- Copied findings, messages, logs and lines of the trap are marked as sensitive: Android 13 and newer does not preview them.
- The findings, their details and the measurements kept in the phone are encrypted; signing out deletes the key.
- The lock can ask after 1 minute away instead of 5.
- When the certificate of a server has changed, the confirmed and the new fingerprint are shown side by side, with the issuer and the validity.
- The Android libraries of a build are checked against recorded checksums.

### Performance

- A cycle no longer asks for two things nobody reads; the measurements are read only while the screen of the server is open.
- When nothing changed, the app does not write the stored data and does not redraw the screens.
- The live log draws the lines in batches and stops following while you scroll up.
- The log viewer goes through the file once, not with every letter of the search.

### Improvements

- The list of findings keeps its filters, search and order for the next start; it can be ordered by severity, newest or machine and can hide what is taken over or snoozed.
- “Select” and “Select all” choose several findings; besides resolve and ignore they can be snoozed or taken over together.
- Maintenance of a machine or a group lasts 30 minutes, 1 hour, 4 hours or until the morning.
- Security and Machines read again when you come back to an old page, and say from when they are.
- The sign-in works with password managers, shows the password on request and adds `https://` to an address without it.
- The dialog to block an address says at once that an address is not a public one.
- The wiki and the history of changes show code blocks, tables, bold and code, and long texts open quickly; the wiki shows its time in the time of the phone.
- Logs and system errors look like the other lists; the levels of a log are in words and large enough to tap, and the icon buttons say what they do.

## 2026.12.009

**Summary:** Messages between the people who use the same Sentinel (server 2026.12.198 or newer).

### Security

- The key of the phone is valid 90 days. The app and its background service extend it by themselves; the settings of the Sentinel say until when. Signing out or removing a Sentinel revokes the key the app made; a key you typed in stays.
- The last conversations stay in the phone encrypted, and signing out deletes them.
- The key of the phone needs one more right for messages. A new sign-in gets it, an older key gets it after the fingerprint.
- Texts of people are only text. An address is a link only when it is plain to see where it leads.
- When a message is deleted, its text goes from the notification and the history of every phone it reached, without a sound.
- The locked app opens only to its owner: by the fingerprint, the PIN, the password or the key stored in the phone. Another person or another key is a new sign-in, which first deletes what was stored.
- The word of the notification service that the phone was removed deletes nothing. The app asks you to pair again, tries once an hour whether it still holds, and the history stays until you delete it or sign out.
- A pairing code of another Sentinel is refused; when it cannot be checked, the app says so.
- A repeated sign-in in the open app removes the previous key of this phone from the server.
- A locked phone shows only "Message" and the name of the Sentinel, when sensitive content is hidden in Android.

### Improvements

- The permanent notification says the true state of each Sentinel in the words of the app: “connected” only when it
  has really answered, otherwise for example “notifications only”, “no connection” or “sign-in refused”.
- A common channel, private messages and discussions at findings, with the number of unread ones and names offered after @.
- One tap writes to the person who is on duty now.
- Without a connection what is stored can be read. A message that was not sent says so and its text stays; nothing is sent twice.
- A private message and a mention come as a notification in their own category of Android, by the schedule and never as critical.
- The detail of a finding shows the last comments.
- The old live chat between browsers is gone.
- The trap: every service except SSH lists what was sent to it, for example requests of HTTP with the program that sent them, lines of telnet and Redis, or the version, server and player of a Minecraft login; a tap shows who sent it and when. Whatever may be a password is not shown. Needs Alert 2026.12.093.
- After more than 7 days without the notification service the app says once that older messages will not come, and leads to the findings.
- A later message is not dropped after the clock of Sentinel was corrected.
- Your notifications have names for the kinds “Sentinel itself” and “Messages between people”.
- The Czech texts say “Připojeno” and “bez spojení” instead of Online and offline, also in the permanent notification and in the widget.

## 2026.12.008

**Summary:** Several Sentinels in one app, a new look in the words of the web, and encrypted notifications without a VPN. Android 8 or newer.

**The app has a new identity (`cz.foxikiot.sentinel`) and a signed APK:** Android installs it next to an older build. Sign in and pair again, then remove the old one.

### Security

- The app changes only findings, blocks, approvals, maintenance and your own notifications; the administration of the server is on the web only.
- Blocks, approvals and maintenance need a fingerprint or the PIN every time.
- Every Sentinel has its own sign-in, key and certificate; its key may only read and do what the app offers.
- With sensitive content hidden in Android, a locked phone shows only the severity and the name of the Sentinel. If you let Android show all content, the text is readable there; no app can prevent it.
- A screen keeps the Sentinel it was opened for, whatever is chosen elsewhere, and every question before a change names it.
- The lock returns after 5 minutes away, turning it off needs the fingerprint, and it hides the content in the overview of running apps (Android 13). On the lock screen the address of a Sentinel cannot be changed.
- Another address or name is another Sentinel: the old findings, notifications and pairing are deleted. A new pairing counts only after you confirm the fingerprints.
- The pairing code can be read from a picture too, also without a camera. A test message rings.
- Texts of the server come in the language of the app.
- Characters that cannot be seen or turn the order of the text are written as their number, for example in a command that waits for approval.

### Improvements

- Five tabs: Findings, Security, Alert, Machines, More. The most urgent comes first; the same problem on several machines is one row. Every row has the buttons Resolve and Ignore, and both can be taken back.
- Every screen of the app is a plain dense list, also with large letters and with the phone on its side; More finds any screen or machine by name.
- Light and dark look, by default the one of the phone.
- Every main screen says whether the app is connected, only receives notifications, or has no connection, and has one switch of Sentinels with the state of each. The permanent notification names all of them.
- Rows of findings and machines stand apart, softly coloured by severity with a strong left edge; with several Sentinels each row carries the name of its own on its own colour. Only findings that are seen can be settled at once.
- A new icon, and the name Sentinel App under it.
- Back leads from any tab to the findings first, and only from there out of the app.
- The detail of a finding shortens long lists of paths, opens earlier findings from the history, and offers undo after Snooze as the list does.
- With several Sentinels every list ends with a line about those that do not answer, and approvals, chat and overviews say whose they are. Machines with a finding come first; the search opens what it finds.
- The detail says why a finding matters and what to do.
- Notifications come encrypted through your own notification service, also outside the network.
- The service in the background starts again when Android ends it, checks itself every 15 minutes and after every change of the network, and says from when to when no notifications came. It keeps the phone awake only for a moment around a message; the open app stops asking when you leave it.
- A red line warns when Android would not let critical notifications ring, with a button to its settings; one that came without a sound rings once when the sound is back. Old quiet notifications make room for new ones.
- A schedule says when notifications ring, with exceptions, holidays, reminders and the duty; every kind of message has its own way and backup.
- The tab Alert: the globe on a dark sky with three numbers, and a panel to pull up with the live stream of attacks, statistics, the trap and devices, signed in through Sentinel.
- The trap in detail: 24 hours, 7, 30 or 90 days, services by what they are for, attempts in time. A tap on a service shows addresses, tried names and all commands whole; a tap on a command shows who typed it and when, a long press copies it.
- The decoy game: who found it, who played, how far they got, and the course of every player.
- A widget for the home screen with the number of critical findings and offline machines.
- Duties are a calendar: who has L1 and L2 on each day, your own days marked, and who has the duty now and next.
- Whoever is on duty is reminded at 18:00 the day before and at the start, unless they switch it off. The permanent notification and Findings say until when; it works without a connection too.
- Notification history in More: what the phone showed in the last 30 days, at most 500, and whether it rang or why not. It is encrypted, only in the phone, and goes with its Sentinel.
- The permanent notification says "Online" when the app is closed, and says once what is the same for all Sentinels.
- Notifications are easier to read: the Sentinel and the severity stand above in the colour of the severity, then what happened, the machine, and the details line by line.
- New screens: events and devices of the network, vulnerabilities by CVE, search in records.

### Fixes

- A list that was not read is no longer shown as empty, and a refusal says why.
- When it is not certain whether a change was made, the app says so.
- Times are in the time zone of the phone.
- Critical findings opened while a direct connection was down are announced after it is back.
- Critical notifications and reminders ring also right after a restart of the phone or the airplane mode, and when Android bundles them.
- The reminders of a finding come also when the phone sleeps; the first one takes the place of the notification, so at most two are shown. After the phone was off, one line says how many critical findings wait.
- A Sentinel nobody has opened yet is shown as locked, not as refused.
- Reminders and quiet hours follow the time zone of the phone without opening the app.
- The app opened from a notification on a locked phone asks for the fingerprint again.
- One stored secret that Android cannot read no longer stops the whole app.

## 2026.12.007

**Summary:** Critical findings are really announced, the 24/7 mode survives a restart and a refusal, and the app says when it could not read the data.

### Security

- A refused password is not sent again until you sign in or ask for a retry, so the app no longer gets its address banned.
- Sign-out also stops the 24/7 mode, removes the API key and the cached findings from the phone and revokes the key on the server. A new sign-in replaces the key of the device instead of adding another one.
- The key and the password never follow a redirect to another server.

### Improvements

- Deleting and ignoring ask first; the list of ignored findings works and can bring a finding back.
- Existing values of a form are kept: only changed fields are sent, and the config editor does not save what it could not read.
- When data cannot be read, the screen says why instead of "clean".

### Fixes

- Critical findings of every channel are announced, using the severity stored with the finding.
- The 24/7 mode starts again after a phone restart, an app update and a refusal by the server; its notification shows the real state.
- Dialogs act on the finding they were opened from; findings of a machine are matched by the exact name.
- Working again: snooze, false positive, triage confirmation, merge direction, SSH output, health score, agent notes and maintenance, switches of rules and patterns.
- The second factor is only shown: it is changed in the web interface.

## 2026.12.006

**Summary:** The app builds again, looks like Sentinel, and has read-only security overviews.

- **Fixed: the app could not be built.** 2026.12.005 added `flutter_secure_storage` next to `package_info_plus ^10.1`, a combination `pub` cannot resolve (both need a different `win32`), and two widgets called `tr` without importing it. `package_info_plus` is `^9.0.1` now, the import is there, and `flutter analyze` reports no error or warning.
- **Themes:** the same presets as the Sentinel web interface and Alert — auto (follows the system), dark, light, midnight, terminal, sepia, high contrast — in Settings; the choice is saved with the account (`/api/user/theme`). The screens take their colours from one palette (`lib/theme/app_theme.dart`) instead of 450 dark/light pairs.
- **New screens** (More → Security): Vulnerabilities, Security Center, Aegis sensors. Read-only; a failed request names the reason instead of showing an empty list.
- **Removed the pre-built APK from the repository.** `release/sentinel_client-latest.apk` (May 2026, 52 MB) embedded an old default key and details of the build environment. Build the app yourself.
- Tests: `test/strings_test.dart` (every text in both languages, every key used by a screen exists, placeholders match).
- Not verified on a device: the layout of the screens with the new themes (the checks were `flutter analyze`, `flutter test` and a debug build).

## 2026.12.005

**Summary:** The password and the API key are stored in the platform keystore (flutter_secure_storage: Android Keystore, iOS Keychain) instead of plain SharedPreferences, where they were readable from a backup or a rooted device. Values saved by older versions are moved on the first start and removed from the old place; sign-out clears the stored password. The background service reads them from the same place.

## 2026.12.004

**Summary:** The remaining hard-coded texts go through the translation table, so the whole app follows the Czech/English setting: hints, tooltips, empty states, counts, dialogs, snackbars, chat and connection errors and background notifications (the background service reads the language from the saved settings). Keys that screens used but the table lacked were added; until now those places showed the raw key.

## 2026.06.022

**Summary:** Version alignment with Sentinel server v2026.06.022, full feature parity push (40+ screens), connection-stability overhaul (LLDAP + auto-provisioned API key), and a complete live audit of all 138 API endpoints against the running server.

### Connection & Authentication

* **Auto-provisioned API key (fast auth path):** After the first successful LLDAP login the client now calls `POST /api/apikeys` once and stores the returned token (`login_gate._provisionApiKey` + `SentinelProvider._ensureApiKey`). Every subsequent request authenticates via the instant `X-API-Key` DB-lookup path instead of a per-request LDAP bind, eliminating the multi-second latency that caused the connection to flap "online/offline". The key is created with `scope: admin`; non-superadmins fall back to LLDAP automatically.
* **Stale-key self-healing:** An invalid stored key makes the server reply `302 → /login` (followed by the HTTP client to an HTML page). `_markFailure` now detects this case (`FormatException`/`401`) and drops the key so the next request re-authenticates over LLDAP and re-provisions — recovering within two poll cycles. The login flow no longer pre-fills or sends a possibly-stale key, and verifies the `status_check` response is genuinely JSON to reject false "successes" from the redirect.
* **No more auto-logout / flapping:** Consolidated `refreshIssues`/`refreshMetrics` into a single guarded `_refreshAll()` (no overlapping polls hammering LDAP); the online state only flips to OFFLINE after two consecutive failures and recovers instantly on success. Timeouts were raised from 10s to 30s. A transient outage no longer kicks the user back to the login screen.
* **Single provider/socket instance:** `ChangeNotifierProxyProvider.update` now reuses the existing provider instead of recreating it (and its WebSocket) on every settings change.

### UI Fixes

* **Lazy tab loading:** `main.dart` no longer builds all ten tab screens at once (each firing its own fetch). Screens initialise only on first visit, preventing a thundering herd of ~15–20 concurrent requests at startup.
* **Hero tag collisions:** All nine `FloatingActionButton`s received unique `heroTag`s, fixing the "multiple heroes share the same tag" crash on screen transitions.
* **Action-row overflow:** The 15+ action buttons in the issue detail header are now horizontally scrollable instead of overflowing by ~491px.
* **AppBar title overflow:** 49 screen titles were wrapped in `Flexible` + `TextOverflow.ellipsis` so long Czech titles no longer overflow next to action buttons.

### Data & API Correctness (audited live against server v2026.06.024 runtime)

* **Dashboard:** top-plugins now read `plugin`/`total` (were `plugin_name`/`count` → showing `?`); recent issues read `channel` (was `channel_type` → empty badge).
* **Metric history:** `/api/metrics/history` does not exist on the server; `fetchMetricHistory` now derives a metric's history from `/api/predictions`.
* **Plugins screen:** stat chips remapped to the real fields `today`/`resolved_30d`/`active` (were the non-existent `triggered`/`matched`/`errors`).
* **KB files:** uses the server's pre-formatted `size_str`; the bogus "? chunks" label is hidden when the server provides no chunk count.
* **Broken POST payloads fixed (server returned 400, never saved):** comment templates now send `name` (was `title`); custom patterns now send `{name, plugin, pattern, channel}` (were `plugin_name` with no `name`) and gained a required *Name* field in the add dialog. Both verified live (HTTP 200).
* **Full endpoint audit:** all 138 `/api/*` calls were exercised against the live server — every GET and path-param endpoint returns 200, all POST/PUT payloads now match the server's expected fields, and all list-rendering screens (sessions, audit trail, changelog, topology, agents, health, issue history, false positives, suppress/snooze rules, wiki, queue, …) were confirmed to read the correct keys.

## 2026.05.008

**Summary:** Background Presence Heartbeat, Automatic Telemetry Polling, Visual Offline Matrix Mode, and Centralized App Versioning.

### Features & Improvements

* **Persistent Background Presence (`ping_presence`):** Engineered a WebSocket heartbeat mechanism between the Flask backend (`chat_service.py`) and the isolated mobile thread (`background_service.dart`). The background service now emits a periodic presence signal every 60 seconds, preventing dormant background app sessions from being pruned by the server's 120-second inactivity watchdog.
* **Automated Frontend Polling Loop:** Integrated a background synchronization timer inside `SentinelProvider` that triggers an automatic refresh of issues and server metrics every 10 seconds while the application is in the foreground, eliminating the need for constant manual refreshing.
* **Visual Offline Matrix Mode:** Upgraded `dashboard_screen.dart` with a reactive error state layout. When `provider.isOnline` drops to false, a high-contrast grayscale color matrix filter is instantly applied over the entire dashboard widget tree, accompanied by a prominent red overlay notification banner (`SPOJENÍ ZTRACENO - OFFLINE`).
* **Centralized Application Versioning:** Eradicated scattered hardcoded version definitions across the project by integrating the `package_info_plus` library into `storage_service.dart`. The application now reads its canonical version strictly from `pubspec.yaml` at runtime and dynamically propagates it to the main `AppBar` and settings metadata fields via a centralized getter.

### Bug Fixes & Refactoring

* **Silent HTTP Exception Swallowing Fix:** Refactored network request methodologies within `api_service.dart` to remove legacy `try-catch` blocks that hid network dropouts. Enforced strict 10-second timeouts across core REST endpoints, forcing transmission failures to bubble up natively and flip the provider's global online state instantly.
* **BottomNavigationBar Tab Lifecycle Hooks:** Resolved data stalling caused by the `IndexedStack` view-retention architecture. Mapped explicit on-tap manual data-refresh commands into the navigation bar listener within `main.dart` to force immediate synchronization whenever an administrator switches tabs.

## 2026.05.007

**Summary:** Real-time P2P Direct Chat, 24/7 Android Background Service, Dynamic UI Theming, and Device-ID Routing Implementation.

### Features & Improvements

* **Direct P2P Client Chat (Admin-to-Client):** Engineered a real-time, peer-to-peer messaging protocol using Flask-SocketIO private rooms. Administrators can now initiate direct, volatile (no server-side history) conversations with any connected client (Web or Mobile) directly from the active clients matrix.
* **24/7 Android Background Service:** Integrated `flutter_background_service` to deploy a persistent Android Foreground Service. The mobile application can now maintain an active WebSocket connection, ensuring critical alerts and direct messages are received via push notifications even when the app is closed, terminated, or the screen is locked.
* **Unique Device ID Routing (UUID):** Overhauled the backend and frontend connection trackers to use persistent `device_id` mapping instead of IP addresses. This guarantees accurate message routing to mobile devices that frequently switch networks (Wi-Fi/LTE) and prevents message echo-effects across multiple devices logged in under the same username.
* **Dynamic Theme Engine (Light/Dark Mode):** Completely refactored the mobile UI to support on-the-fly switching between Light and Dark modes. Eradicated hardcoded hex colors (`0xff161616`, `Colors.white`) across all screens (Dashboards, Modals, Chat Bubbles) in favor of reactive `Theme.of(context)` bindings managed by the `StorageService`.
* **Background Service Toggle:** Introduced a dedicated toggle in the mobile Settings screen, allowing administrators to manually enable or suspend the 24/7 background listener, providing granular control over device battery consumption versus real-time availability.
* **Interactive UI Chat Triggers:** Updated the Web UI (`script.js`) and Mobile UI (`info_screen.dart`) client tables. A dynamic chat icon now appears next to active clients, intelligently hiding itself for the exact physical device the user is currently operating to prevent self-messaging loops.

### Bug Fixes & Refactoring

* **Provider Lifecycle Crash Resolution:** Fixed a critical `SentinelProvider was used after being disposed` exception. Decoupled the `refreshIssues` and `refreshMetrics` data-fetching logic from the biometric auto-login sequence, preventing the app from crashing when the `LoginGate` screen is destroyed during rapid navigation.
* **Notifications Library Migration:** Upgraded and refactored the `flutter_local_notifications` implementation to comply with `v21.0.0` strict syntax breaking changes, replacing positional arguments with mandated named parameters (`channelId`, `channelName`).
* **Constant Decoration Compilation Errors:** Resolved multiple `Invalid constant value` and `Color can't be assigned to BorderSide` compilation failures in the Flutter widget tree caused by applying `const` modifiers to dynamically evaluated theme properties.
* **LDAP/API Header Safety:** Ensured the mobile app universally passes the new `X-Device-ID` header alongside `X-Client-User` and Basic Auth fallbacks, preventing 401 Unauthorized loops during background socket handshakes.

---

## 2026.05.006

**Summary:** Native Android Application Introduction, Mobile API Enhancements, and Secure Authentication Flow Optimization.

### Features & Improvements

* **Introduction of Sentinel Client (Android):** Launched the first official native Android companion application (`sentinel-app`) built with Flutter. The app provides a fully functional, mobile-optimized command center for interacting with the Sentinel infrastructure, featuring a modern, dark-themed UI.
* **Biometric Security & Authentication (`local_auth`):** Integrated hardware-level biometric authentication (fingerprint/face recognition) into the Android client. The app securely stores login credentials and requires successful biometric verification for streamlined, password-less access to the dashboard.
* **API Key Authentication Flow (`X-API-Key`):** Overhauled the Python backend (`chat_service.py`) to support a secure, header-based API key authentication method designed specifically for external clients and agents. This eliminates the need to transmit plain text credentials via Basic Auth over the network for every request.
* **Hybrid Session Tracking (Connection Tracker):** Upgraded the global connection tracker to seamlessly identify and distinguish between Web UI users and Mobile App users. Mobile clients are automatically tagged with a `(Mobil)` suffix in the active connections list, enhancing visibility for administrators.
* **Unified Native JSON Endpoint (`/api/v1/issues`):** Implemented a dedicated, high-performance JSON endpoint designed to bypass HTML formatting layers. The endpoint delivers raw SQLite incident data (including dual-mapped attributes like `channel_type` and `channelType`) ensuring bulletproof parsing for strongly typed mobile data models (`IssueModel.fromJson`).
* **Real-time Mobile Telemetry Rendering:** The Android app integrates interactive, real-time widgets (`SysMonitorWidget`) that mirror the Web UI's status badges. Features include color-coded severity indicators, active client counts, AI latency, and queue depth, all refreshed automatically without user intervention.
* **Interactive Mobile Incident Matrix:** Designed a drill-down architecture for the mobile dashboard. Tapping any status badge (`LOGS`, `AGENTS`, `ROOT`, `SECURITY`) opens a dedicated `IssueDetailsScreen` displaying parsed logs, complete with action buttons for AI Autofix, sharing, ignoring, and deleting records directly from the phone.
* **Native Push Notifications:** Implemented Android system-level push notifications (`flutter_local_notifications`). The app can now receive background alerts from the Sentinel core, with a dedicated toggle and test functionality built directly into the mobile settings screen.
* **Mobile AI Chat Redesign:** Transformed the mobile chat interface to handle raw Ollama outputs gracefully. Added a custom HTML parser (`_cleanHtml`) that strips formatting tags (`<b>`, `<br>`), presenting AI responses in clean, readable chat bubbles with distinct visual identities for the user and the Sentinel Daemon.

### Bug Fixes & Refactoring

* **Mobile Viewport Overflow Prevention:** Resolved critical rendering exceptions (`Vertical viewport was given unbounded height` and horizontal `AppBar` overflows) by replacing nested `ListView` structures with `CustomScrollView` (`SliverFillRemaining`), `Expanded`, and `FittedBox` wrappers, ensuring stable layout rendering across all Android screen sizes.
* **UI Component Destructuring Prevention:** Migrated the mobile navigation core to an `IndexedStack` architecture. This prevents the destructive rebuilding of screens when switching tabs, maintaining the live state of dashboards and chat histories while significantly improving performance.
* **Basic Auth Fallback (API Safety Net):** Hardened the mobile `api_service.dart` to securely transmit Basic Auth credentials alongside the API Key as a fallback mechanism, preventing silent 401 Unauthorized dropouts if the key validation sequence encounters a mismatch.
* **Biometric Context Initialization Fix:** Moved the biometric prompt execution block into a `WidgetsBinding.instance.addPostFrameCallback` lifecycle hook, preventing native Android `FragmentActivity` crashes caused by invoking hardware dialogs before the UI shell was fully mounted.
