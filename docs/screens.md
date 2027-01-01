# Screens

Every picture is of invented data, made by [test/shots_test.dart](development.md#pictures). The look follows the phone, or is chosen in **More → Look and language**.

- [Common to all](#common-to-all)
- [Findings](#findings) · [Detail of a finding](#detail-of-a-finding)
- [Security](#security)
- [Alert](#alert)
- [Machines](#machines) · [A machine](#a-machine)
- [More](#more) · [Messages](#messages)

## Common to all

Five tabs: Findings, Security, Alert, Machines, More. The tab Alert is there only when one of your Sentinels has Alert connected.

- **Header:** the state of the connection ([what the states mean](../README.md#with-and-without-a-connection)), and with several Sentinels a switch that shows one or all of them. Search is behind the magnifying glass.
- **Rows** are softly coloured by severity with a strong left edge. With several Sentinels each row carries the name of its own.
- **Back** leads from any tab to Findings first, and only from there out of the app.
- **Pull down** to read again. The open app reads by itself every 30 seconds; the interval is in Look and language.
- Every screen works with large letters and with the phone on its side.
- With several Sentinels a list ends with a line about those that do not answer, so that a missing one is not taken for a healthy one.

| One Sentinel or all | Search in More | Dark look |
|---|---|---|
| <img src="img/modes-light.webp" alt="Switch of Sentinels" width="220"> | <img src="img/search-light.webp" alt="Search in More" width="220"> | <img src="img/findings-dark.webp" alt="Findings, dark look" width="220"> |

## Findings

| | |
|---|---|
| <img src="img/findings-light.webp" alt="Findings" width="220"> | <img src="img/group-light.webp" alt="A group of the same findings" width="220"> |

- Proposals waiting for your approval come first, then findings by severity. On the day of your duty a line at the top says so.
- The same problem on two or more machines is one row; a tap opens it. A critical finding always has its own row.
- Chips narrow the list by severity and kind.
- **Resolve** and **Ignore** on the row can be taken back for 5 seconds.
- **Long press**, or the button **Select** next to the filters, chooses several findings; **Select all** takes everything shown. They can be resolved, ignored, snoozed or taken over together.
- The button next to it orders the list by severity, newest or machine and can hide what is taken over or snoozed. Filters, search and order are kept for the next start.

## Detail of a finding

| | |
|---|---|
| <img src="img/finding-light.webp" alt="Detail of a finding, light" width="220"> | <img src="img/finding-dark.webp" alt="Detail of a finding, dark" width="220"> |

What happened and where, why it matters and what to do, the items the machine listed (long lists of paths are shortened), a suggested setting, similar findings of the last 90 days, and the original text with the timeline. The last comments of people follow, with the way to the whole [discussion](#messages). From here you can check an address, open the machine, or ask the AI of Sentinel.

At the bottom **Resolve**, **Ignore** and **More**:

| | |
|---|---|
| Snooze | 1 hour, 4 hours, until morning, 24 hours, until Monday, 7 days |
| Take over, Assign to me | others see who deals with it |
| Remind later | in this phone only, see [Reminders](notifications.md#reminders) |
| Resolve with a note, Add a comment, Add a tag, Change the severity | |
| False alarm | the same finding of this machine is not announced any more |
| Copy the text, Copy the link | the link opens the finding on the web |

A finding opened without a connection can only be read.

## Security

| | |
|---|---|
| <img src="img/security-light.webp" alt="Security, light" width="220"> | <img src="img/security-dark.webp" alt="Security, dark" width="220"> |

- **To decide:** attackers from outside in the last 24 hours that are not blocked yet, with the button Block.
- What Sentinel blocked by itself, and other events.
- **Security Center:** machines by risk, and for each its weak spots, vulnerabilities and packages. A weak spot can be accepted for a time, and the acceptance revoked.
- Exploited vulnerabilities and waiting updates.
- **Check an address:** what Sentinel and Alert know about it, whether it is blocked and why.
- **Blacklist:** the blocked addresses, where each block came from and when it ends; a new block, and an unblock in the detail of an address.
- **Aegis sensors:** their state, when you use them.

A block and an unblock need a fingerprint or the PIN.

| Security Center | Blacklist |
|---|---|
| <img src="img/security-center-light.webp" alt="Security Center" width="220"> | <img src="img/blacklist-light.webp" alt="Blacklist" width="220"> |

## Alert

| Live | Statistics | Devices |
|---|---|---|
| <img src="img/alert-light.webp" alt="Alert, live stream" width="220"> | <img src="img/alert-statistics-light.webp" alt="Alert, statistics" width="220"> | <img src="img/alert-devices-dark.webp" alt="Alert, devices, dark look" width="220"> |

The lists are drawn by the application. The globe is the page of Sentinel Alert drawn by a browser and put into the picture, because a test cannot show a web page.

The globe of Sentinel Alert and three numbers: attacks today, in the last hour, and yesterday until the same time. The panel below can be pulled up:

- **Live:** the stream of attacks and whether each address is blocked.
- **Statistics:** today and the last days, countries and networks.
- **Trap:** the state of the honeypot, what attackers tried and typed.
- **Devices** of the network, online and offline.

The app signs in to Alert through Sentinel; there is no password of Alert in the phone. The lists come from Sentinel, but the globe is a page of Alert: the phone must be able to reach its address. After 5 minutes out of sight the page is closed.

## Machines

| | |
|---|---|
| <img src="img/machines-light.webp" alt="Machines, light" width="220"> | <img src="img/machines-dark.webp" alt="Machines, dark" width="220"> |

Machines that registered themselves and wait for approval are on top, with **Approve** and **Reject** (a superadmin only, with the fingerprint and the password). Silent machines come next, then by the worst finding. Machines that may be switched off, such as notebooks, are together at the end. Chips show only the silent ones or those with a finding. *Compare machines* puts two side by side.

## A machine

<img src="img/machine-light.webp" alt="A machine" width="220">

Its findings, vulnerabilities, fixes to install, weak spots, the fullest disk, packages, what was resolved in the last week, facts, labels and thresholds, measured values and commands run over SSH.

At the bottom **Ask the AI** opens the chat about the machine, and **Start maintenance** silences it for 30 minutes, 1 hour, 4 hours or until the morning (and ends it again); it needs a fingerprint or the PIN. **May be switched off** stops reports of its silence; **Remove the machine** takes it out of Sentinel (a superadmin only). **Group**, **Note** and a check of ping and ports are there too.

## More

| | |
|---|---|
| <img src="img/more-light.webp" alt="More, light" width="220"> | <img src="img/more-dark.webp" alt="More, dark" width="220"> |

The field at the top finds any screen or machine by name. The chat here is a chat with the AI of Sentinel: it answers questions and changes nothing.

### Messages

| Conversations | A conversation |
|---|---|
| <img src="img/messages-light.webp" alt="Conversations" width="220"> | <img src="img/conversation-dark.webp" alt="A conversation, dark look" width="220"> |

Messages between the people who have an account in the same Sentinel (2026.12.198 or newer). With several Sentinels each has its own row in More, and every conversation names its Sentinel under the title. A dot on the tab More and a number in the row say that something is not read.

- **Common channel:** everybody who is signed in reads and writes there.
- **Private:** in Sentinel only the two people can read it. Whoever administers the server can technically reach the database and its backups.
- **Discussions at findings** are the comments of the finding. They are also in its detail.
- **Write to the person on duty** asks Sentinel at that moment who it is.
- **@name** in the channel or at a finding: names are offered while you write. After sending, the app says who will not be notified because they do not see the conversation.
- **Long press** on a message: copy, and delete your own one.
- Text is plain. Only addresses with `http` or `https` open, in the browser; a link to a finding of the same Sentinel opens in the app.
- Messages of the channel and private ones are deleted on the server after 30 days.

**Without a connection** the last conversations can be read. A message is never sent later by itself: the app says *Not sent* and the text stays in the field. When the connection breaks during sending, the app says that it is not certain, and before the next sending it looks whether the message is already there, so it is not sent twice.

### Duties

<img src="img/duty-light.webp" alt="Duties" width="220">

Who has the duty now and next, and the month as a calendar. See [Duties](notifications.md#duties).

### Mine

| Notifications and schedule | Schedule | Reminders |
|---|---|---|
| <img src="img/notifications-light.webp" alt="Notifications and schedule" width="220"> | <img src="img/schedule-light.webp" alt="Schedule" width="220"> | <img src="img/reminders-light.webp" alt="Reminders" width="220"> |

| Notification history | Lock and fingerprint | Look and language |
|---|---|---|
| <img src="img/history-light.webp" alt="Notification history" width="220"> | <img src="img/lock-light.webp" alt="Lock and fingerprint" width="220"> | <img src="img/look-light.webp" alt="Look and language" width="220"> |

All of them are described in [Notifications](notifications.md) and [Security](security.md#the-lock).

### Sentinels

<img src="img/sentinel-light.webp" alt="Settings of one Sentinel" width="220">

Name, address and sign-in, the confirmed certificate, the second factor (only shown), signing out and removal.

### Approvals and autonomy

<img src="img/approvals-light.webp" alt="Approvals" width="220">

What waits for your decision, in two tabs: *Reactions of agents*, for example a block of addresses after repeated failed sign-ins, and *AI proposals*, always with the whole command and its risk. Nothing is run until you approve it, and **Approve** needs a fingerprint or the PIN. Next to it: what Sentinel did by itself and the actions carried out.

### Other overviews

Most are for reading. *All screens* lists them:

| Group | Screens |
|---|---|
| History and ignored | History of findings, Ignored findings, Silencing rules, False positives |
| Findings | Search everywhere, Order by urgency, RT tickets (take, comment, state), Detection patterns, Frequent tags |
| Security | vulnerabilities by machine and by CVE, network events and devices, logins of root, who did what, search in records, security log, automatic responses, who uses AI |
| Machines | groups (with maintenance of a whole group), network devices, Sentinel Alert, small devices, logs, world map |
| Reports and analyses | predictions, trends, detailed reports, findings over time, health of the system, print and export |
| The Sentinel server | state, documentation in the browser, changes of the settings, restart of the service, knowledge base, notes of the team, checks and their overview, the AI and its queue, system errors, what is new |

In *History and ignored* a finding can be brought back and quiet hours switched off and on. What is changed only on the web says so.
