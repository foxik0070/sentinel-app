# Security

What the app protects, against whom, and what it cannot do.

## What is in the phone

| Data | Where |
|---|---|
| Password, API key, keys of the pairing, key of the notification history | Android Keystore (encrypted storage) |
| Notification history | encrypted files, at most 30 days and 500 notifications |
| Address, user name, certificate fingerprint, last loaded findings, details and numbers, notifications not yet dealt with, schedule, own duties, reminders, settings | private storage of the app, not encrypted by the app itself |

Android keeps the private storage from other apps and encrypts the phone as a whole. The app is excluded from Android backup and from the transfer to a new phone, so a new phone starts empty: sign in and pair again.

Nothing goes to third parties. The app contacts only the Sentinels you add, the Alert connected to them (for the globe) and the notification service you pair. There are no Google services, no Firebase, no analytics and no crash reports. The line under the globe opens the page of the author of the map data only when you tap it.

## What the app may do

Its key has the scope `write`: it reads, and changes findings, blocks, approvals, maintenance and the person's own notifications. The administration of the server is not in the app at all, and the role of the account decides on the server what is allowed.

Blocks, approvals, maintenance and changes of the ways of notifications need the **fingerprint or the PIN of the phone every time**. A phone without a screen lock cannot send them. Resolving, ignoring, snoozing and comments do not ask; resolving and ignoring can be taken back for a few seconds.

Text from the server that contains invisible characters or characters turning the order of writing is shown with their numbers, so that a command waiting for approval cannot look like another one.

## The lock

Optional, **More → Lock and fingerprint**. It asks at the start and after 5 minutes away, turning it off needs the fingerprint or the PIN, and the overview of running apps hides the content (Android 13 and newer). On the locked form the address cannot be changed, so nobody can send your password elsewhere.

Without the lock the stored password is not used until you type it at the start of the app. Notifications arrive in both cases.

Screenshots are allowed.

## Connection and certificates

- The app accepts a certificate that Android trusts by itself, or the **one certificate whose fingerprint you confirmed**, for that address and port only. Certificates added to the phone by a user are not accepted, so an authority installed by somebody else does not open the connection.
- Certificates of publicly trusted authorities are **not pinned**: an authority that issued a false certificate for your address could be used against you. If that is a risk for you, use a private address or a VPN.
- If a confirmed certificate changes, the app stops and shows both possibilities: the administrator replaced it, or somebody pretends to be Sentinel.
- The key and the password never follow a redirect to another server. A refused password is not sent again until you sign in.
- With plain `http://` anybody on the way can read the password. The app only warns.

## Threats

### A lost or stolen phone

A locked phone shows notifications as Android is set: with sensitive content hidden only the severity and the name of the Sentinel. Somebody who can unlock the phone sees the app, unless its lock is on; and even then the PIN of the phone opens it.

Do this on the web, in this order:

1. **Change the password of the account, or disable it.** Deleting only the key is not enough: the app then signs in with the stored password, and a superadmin's app makes a new key.
2. Delete the key of the phone.
3. In **My notifications** disconnect the phone. No more messages are encrypted for it.

What was already stored in the phone stays there. The app has no remote erase; use the one of the phone.

### A hostile network

It sees which address the phone talks to and when. It cannot read or change the content with a certificate that is trusted or confirmed. The first confirmation of a self-signed certificate is the weak moment: compare the fingerprint with the server itself.

### A hostile notification service

The service cannot read messages (they are encrypted with a key that only the phone has), cannot make its own ones or change them (they carry a signature of your Sentinel), and cannot send an old one again or a message of another phone: the app checks the signature, the version, the device, the validity (at most 7 days) and repeated or older events. What fails is only counted, as *Refused messages*.

It **can** withhold or delay messages, and it sees metadata: names of the sources, that there is a phone, network addresses, times, approximate sizes and the urgency. If it reports that it no longer hears from Sentinel, that is its word only.

It can control nothing. The app sends it a sign-in and confirmations of delivery, and nothing goes back to Sentinel through it.

During pairing a hostile service could offer its own keys. That is why the fingerprint is compared and confirmed on both sides.

### A hostile or broken Sentinel

It decides what the app shows of it, but it reaches no other Sentinel: sign-in, keys, stored data and pairing are separate, and a screen stays with the Sentinel it was opened for. The globe of Alert is a web page: it opens only over `https`, only at the address Sentinel gave, with no access to files, the camera or the position, and signs in with a ticket that works once.

### A revoked key

When the key is deleted on the server, the app signs in with the stored password, if it has one. If that is refused too, it says *Sign-in refused*, shows only the last stored state and stops trying. Notifications through Sentinel Notify have their own keys and go on until the phone is disconnected in My notifications.

## The APK

Every release is signed with one key. The SHA-256 of its certificate:

```
e69926a26fa1cba76fee7965d65afa226cb1551898020c6d50cf5591233a7f9b
```

Check it before the first installation as the [README](../README.md#installation) says. Afterwards Android refuses an update signed by anybody else.

## Reporting a vulnerability

Do not open a public issue. Use *Security → Report a vulnerability* of the repository on GitHub if it is offered, or write to the author at the address in the commits.
