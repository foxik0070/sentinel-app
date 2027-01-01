# Notifications

- [Three ways](#three-ways)
- [Pairing with Sentinel Notify](#pairing-with-sentinel-notify)
- [Which way each kind goes](#which-way-each-kind-goes)
- [Schedule](#schedule)
- [Duties](#duties)
- [Messages between people](#messages-between-people)
- [Reminders](#reminders)
- [History](#history)
- [The background service](#the-background-service)
- [Android: permissions, sound, battery](#android-permissions-sound-battery)
- [It does not ring](#it-does-not-ring)

<img src="img/notifications-light.webp" alt="Notifications and schedule" width="240">

Everything here is in **More → Notifications and schedule** unless said otherwise. All settings on that screen belong to this phone only, except *Which way it goes*, which is stored in Sentinel.

## Three ways

| Way | Works | Needs |
|---|---|---|
| Announce critical findings | while the app runs | a connection to Sentinel |
| Direct connection in the background | also with the app closed | a connection to Sentinel, so a VPN outside its network |
| Sentinel Notify | everywhere with internet | the service, and a paired phone |

## Pairing with Sentinel Notify

Sentinel Notify is a small service that passes encrypted messages from Sentinel to phones. You run it yourself at an address the phone can reach from the internet, with `https` and a certificate Android trusts (a self-signed one does not work here).

Example: Sentinel is `https://sentinel.example.org` in your network, the service is `https://notify.example.org` on the internet.

**Once for a Sentinel, on the web (superadmin):**

1. **Notifications & Integrations → Phone application**: enter the address `https://notify.example.org` and the source key (`src_…`) made in the service.
2. If the service is in your internal network, Sentinel refuses an internal address until its host is listed in `notify_internal_hosts` in `config.yaml`.

**For every phone (roles admin and superadmin):**

1. On the web open **My notifications → Add a phone**. A QR code appears. It is valid for 10 minutes and only once.
2. In the app: **More → Notifications and schedule → Pair the phone**, and point the camera at the code. When the web is open in the same phone, take a screenshot and choose **Read from a picture**; the app gets only that one picture and keeps nothing of it. Delete it afterwards.
3. Read which Sentinel and which service it is, and agree.
4. Compare the fingerprint in the app with the one on the web, five groups of four characters. If they are the same, choose **The fingerprints are the same**. If they differ, cancel: somebody stands between you and the service.
5. On the web choose **It matches** within 30 minutes.
6. In the table of My notifications choose the application for the kinds you want, and **Save**.
7. **Send test**: the phone rings.

<img src="img/pairing-light.webp" alt="Comparing the fingerprint of the pairing" width="240">

An older pairing stays in use until the new one is confirmed. One account can have up to 10 phones. With several Sentinels pair the phone with each of them; they may share one service.

**Unpair** deletes the keys in the phone and the device at the service. If the service cannot be told, the app says so: then remove the phone on the web.

### What the service can and cannot do

Messages are encrypted for the phone and signed by Sentinel, and the way is strictly one: Sentinel → service → phone. The phone sends the service only its sign-in and "I have it". What the service sees is in [Security](security.md#a-hostile-notification-service).

## Which way each kind goes

**Which way it goes** shows the main way and the backup for each kind of findings (security, infrastructure, maintenance…), for the daily summary and for reports. The ways themselves (e-mail, a phone and others your Sentinel offers) are switched on on the web in My notifications; the app chooses among them. The backup is used only for a critical finding, when the main way does not take the message. A change needs a fingerprint or the PIN, can be taken back, and is valid on all your devices. It needs a sign-in with a name and password, not only a key.

<img src="img/ways-light.webp" alt="The main way and the backup" width="240">

## Schedule

The schedule decides when the phone **rings**. It never throws anything away: outside the hours notifications come without a sound. Each Sentinel has its own; *Use the same for the others* copies it.

| Week | Calendar and the rest |
|---|---|
| <img src="img/schedule-light.webp" alt="Hours of a week" width="240"> | <img src="img/calendar-light.webp" alt="Calendar with exceptions" width="240"> |

- **Week:** `Mon–Fri 8–16`, `Always` (the default), `Never`, or own hours for each day, more of them in one day and also over midnight.
- **Calendar and exceptions:** tap a day and choose Off, On call (rings all day) or Own hours, until a date and with a note.
- **Czech public holidays:** a holiday is a day off unless the day has its own exception.
- **Outside the hours:** *Critical ring, the rest is quiet* (the default) or *Everything quiet*.
- **Summary:** at the start of the next hours one notification says what came meanwhile and was not opened.
- **Remind an unopened critical finding:** after 5, 15 (the default), 30 or 60 minutes or never, at most three times, until you open it or it is resolved.

Example: *Mon–Fri 8–16, critical ring.* A high finding on Saturday comes without a sound and is in the summary on Monday at 8:00. A critical one on Saturday rings at once.

## Muting one Sentinel

Notifications of the Sentinel → **Mute notifications**: for 1 hour, 8 hours, until tomorrow 8:00, 7 days, a chosen time, or until you switch it on. Android gets nothing of that Sentinel then, neither new notifications nor planned reminders, summaries or duty notices, also when the app is closed or the phone was restarted. Findings and the history of notifications stay in the app. A line under the header says until when; **Turn on** ends it. **Let critical ones through** (off by default) keeps critical findings, their reminders and troubles with the notifications coming as the schedule says.

## Duties

When Sentinel has the duty of the day set up (on the server, from a table where people plan it), the app shows it in several places:

- **Duties** (More, or a tap on the line "On duty: …"): who has the duty now, who is the next, and a month as a calendar. L1 is above, L2 below; your own days are marked.
- **Findings:** on the day of your duty a line at the top says it and until when.
- **The permanent notification** says the same, from 18:00 the evening before until the end of the duty.
- **Remind me of my duty** (on by default): at 18:00 the day before, by your schedule, and at the start, always with a sound.

<img src="img/duty-light.webp" alt="Duties of a month" width="240">

During your **L2** duty critical findings always ring, even with *Everything quiet*. The duty is known in the phone also without a connection, from the last time the app or a message brought it.

**A critical finding during your duty.** Its detail has the button **I know about it**, which takes the finding over. Once it is older than the time set in More → Look and language (15 minutes at first), a button writes to the person of the second level, if Sentinel has an account for them; the message is prepared, nothing is sent until you send it. This needs messages between people (below).

The app knows which duty is yours only when you are signed in with your name and password and your account is matched with the table on the server.

## Messages between people

A private message and a mention `@name` come as a notification through Sentinel Notify; other messages only raise the number of unread ones in the app. Everybody who may read messages can have them; operators and viewers get no other notifications.

- They have their own category in Android, *Messages from people*, and never ring like a critical finding.
- They follow the schedule: outside the hours they come without a sound and are not in the summary.
- A locked phone shows only "Message, Home" when sensitive content is hidden in Android.
- A tap opens the conversation. An answer can be written only there, with a connection to Sentinel; nothing is ever sent from the notification.
- What is read on another device, or opened in the app, disappears from the notifications the next time the app is open.
- When a message is deleted, its text disappears without a sound from the notification and from the history, which then says *The message was deleted*. If the same notification holds other messages you have not read, it stays without the texts.
- The direct connection in the background brings only findings, no messages. Messages need a paired phone.

Whether they are sent, and by which way, is set on the web in My notifications.

## Reminders

**More → Reminders**: your own ones, once, daily, on chosen days or monthly (in a shorter month on its last day). In the detail of a finding **More → Remind later** puts the finding off: in an hour, this evening at 18:00, tomorrow morning at 8:00, or your own time.

<img src="img/reminders-light.webp" alt="Reminders" width="240">

Reminders always ring, whatever the schedule says. They stay in this phone, and work without a connection and after a restart of the phone.

## History

**More → Notification history** keeps what this phone showed: at most 30 days and 500 notifications, encrypted, only in the phone. For each it says whether it rang and if not, why: *quiet by the schedule*, *quiet, this kind does not ring*, *quiet, the phone did not ring*, *Android did not show it*. A late one is marked. A tap opens the finding. *Delete the history* removes it for every Sentinel; findings in Sentinel stay. It also goes with a sign-out, not with the end of a pairing.

<img src="img/history-light.webp" alt="Notification history" width="240">

## The background service

With a paired phone or a direct connection Android shows a **permanent notification** with the state of every Sentinel. Without it Android would end the connection. You may hide it in the settings of Android (category *Connection in the background*); the service runs on.

The service

- keeps one connection for each Sentinel and connects again after 5 seconds, later at most after 5 minutes,
- checks itself every 15 minutes and after a change of the network, and keeps the phone awake only for a moment around that and around a message,
- starts again after a restart of the phone and an update of the app,
- says from when to when it did not run, if the gap was longer than 25 minutes: *Notifications did not run*.

After **Force stop** in the settings of Android nothing runs until you open the app. That is a rule of Android, no app can go around it.

## Android: permissions, sound, battery

| Permission | Why | Without it |
|---|---|---|
| Notifications | to show anything (Android 13 and newer asks) | nothing comes; messages wait at the service |
| Battery: unrestricted | so that Android does not put the connection to sleep | notifications may be late |
| Exact alarms | the check every 15 minutes, reminders | on Android 12 it can be refused; then they may be late |
| Camera | only to read the pairing code | use *Read from a picture* |

**Sound** is set in Android, for each Sentinel and kind separately: *Sound and importance* opens the right page. The kinds are Critical, High, Medium, Low, Information and summaries, Resolved, State of notifications, Summary after a quiet time, My duty and Messages from people; own reminders have a category for themselves.

**Do not disturb** is not overridden unless you allow it for the category Critical in Android.

**Lock screen:** what a locked phone shows is decided by Android. With sensitive content hidden it shows only, for example, "Critical finding, Home". If you let Android show all content, the text is readable there.

**Makers with their own battery saving** (Samsung, Xiaomi, Huawei and others) put apps to sleep beyond what Android does. Names of the menus differ by version. Look for:

- Samsung: Settings → Battery → Background usage limits. The app must not be among *Sleeping apps* and *Deep sleeping apps*; add it to *Never sleeping apps*. In the app info set Battery to *Unrestricted*.
- Others: allow *Autostart* for the app and set its battery to *No restrictions*.

The [history](#history) and the notification *Notifications did not run* show whether the phone still puts the app to sleep.

## It does not ring

Go from the top; the first *no* is the cause.

1. **Is there a red line "critical notifications do not ring" in the app?** It names the reason; the button *Settings of Android* leads to the right page.
2. **Is the phone silent or in Do not disturb?** The app says that too. Do not disturb has to allow the category Critical.
3. **Does the permanent notification say *Online*, *Connected* or *Notifications only*?** If it is missing, open the app. If it says that notifications are not paired or do not come, pair the phone again.
4. **Does Send test on the web arrive?** If it does, the way works. Look in the table of My notifications whether that kind goes to the application.
5. **Did it come without a sound?** The [history](#history) says why. Most often the schedule: *Never*, a day off, a holiday, or *Everything quiet*.
6. **Does it come late?** Switch off battery optimisation, see above. A finding may also be older than its message: compare the time in the detail.
7. **Is there *Refused messages* with a number?** Messages failed the check of the signature, the device or the validity. Check that the time in the phone is right; if it is, pair again.
8. **Does the app say *Sentinel is silent*?** The phone and the service are fine, Sentinel itself stopped reporting. Look at the server.

A critical message that came without a sound is not lost: it rings once when the sound is back.
