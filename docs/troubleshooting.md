# Troubleshooting

By the message the app shows. For a phone that stays silent see [It does not ring](notifications.md#it-does-not-ring).

- [Signing in](#signing-in)
- [Connection](#connection)
- [Changes](#changes)
- [Notifications and pairing](#notifications-and-pairing)
- [Alert](#alert)
- [Duties and own settings](#duties-and-own-settings)

## Signing in

| Message | Cause and what to do |
|---|---|
| Sign-in failed: the name, the password or the key is not valid. | Try the same on the web. An account with a **second factor** cannot sign in with a password outside the web login: make an API key on the web and use *Sign in with a key*. After several wrong attempts Sentinel may refuse the address of the phone for a while. |
| Plain HTTP: the key and password travel readable over the network. | A warning, not an error. Use `https://` if you can. |
| Unknown server certificate | See [the certificate](getting-started.md#2-confirm-the-certificate). |
| The app is locked | Unlock with the fingerprint or the PIN of the phone, or type the password. |
| The address is not secure. Only the password stored in the phone or the fingerprint unlocks it. | The Sentinel has an `http://` address, so a typed password is not sent to find out whether it is right. |
| The server has another certificate than the one you confirmed. It cannot be confirmed here… | Unlock with the fingerprint and check the certificate then, or remove the Sentinel and add it again. |
| Android cannot read the stored sign-in. Sign in and pair the phone again. | The keystore of the phone lost its keys, for example after a change of the screen lock or a restore. Nothing is wrong on the server. |

## Connection

### No connection

*Neither Sentinel nor the notification service answers.* Check the network of the phone. You see the last stored state with its time. If the phone is not paired, the app cannot tell this from "outside the network of Sentinel".

### Notifications only

*Sentinel cannot be reached from here, but notifications come.* This is normal outside the network of Sentinel. For everything else turn the VPN on.

### Sign-in refused

*The key or the password is not valid any more.* Somebody changed the password, deleted the key or disabled the account. Choose **Sign in again**. The app does not repeat a refused password by itself, so that Sentinel does not block the address.

### Certificate does not match

*Sentinel shows another certificate than the one you confirmed.* Either it was replaced, or somebody pretends to be Sentinel. Ask the administrator or read the fingerprint on the server, then choose **Check the certificate**. Do not confirm it only to make the message go away.

### Other messages

| Message | Cause and what to do |
|---|---|
| The server is unreachable. Check the network and the server address. | As *No connection*. |
| The server did not answer in time. | A slow server or network. The app tries again by itself. |
| The server does not know this function (an older Sentinel?). | Update Sentinel Commander to 2026.12.196 or newer. |
| This role or scope may not see this page. | The role of the account does not allow it, or the key has a narrower scope. |
| Too many requests, try again in a moment. | Wait a minute. |
| The server returned an error. | Look at *System errors* on the web. |

## Changes

| Message | Cause and what to do |
|---|---|
| Changes work only in the network of Sentinel or over a VPN. | Without a connection to Sentinel the app only reads. Changes are not queued for later. |
| Not done: Sentinel cannot be reached. | Nothing was changed. Repeat it with a connection. |
| It is not certain whether the change was made. | The connection was lost before the answer. Look at the state before you repeat it. |
| First set a fingerprint or a PIN in the phone. | Blocks, approvals, maintenance and ways of notifications need a screen lock of the phone. |
| Not confirmed, nothing was changed. | The question for the fingerprint was cancelled. |
| Somebody has already decided, or the proposal has expired. | The approval is no longer waiting. |
| Your role may not make this change. | A viewer only reads. |
| The finding is no longer on the server. | It was deleted, or merged with another. |

## Notifications and pairing

| Message | Cause and what to do |
|---|---|
| This is not a pairing code of Sentinel. | Scan the code from **My notifications → Add a phone**, not another one. |
| The service did not accept the code. | It is valid for 10 minutes and only once. Ask for a new one. |
| The notification service did not answer. | The phone cannot reach the address of the service, or Android does not trust its certificate. Open the address in the browser of the phone. A self-signed certificate does not work here. |
| The camera is not allowed or missing. | Allow it in Android, or use *Read from a picture*. |
| There is no QR code in the picture. / The picture could not be read. | Take a new screenshot with the whole code, not scaled down. |
| Waits for the confirmation on the web | Choose *It matches* on the web within 30 minutes, otherwise start again. |
| The notification service does not know this phone, notifications do not come. | The phone was removed or the service was set up again. Pair it again. |
| The phone needs to be paired again | The service removed the phone, for example because Sentinel no longer knows it. Pair it again; the history stays. |
| Sentinel does not know this code | The code expired, belongs to another Sentinel, or somebody else is signed in on the web. Show a new one under the same name as in the app. |
| The phone was without notifications for long | It had no connection for more than 7 days and the service keeps no message longer. Look at Findings. |
| Another phone with the same key connected to the service | Two devices use one pairing. If you did not copy the phone, unpair it and pair it again. |
| Sentinel is silent | The service has not heard from Sentinel since the given time. Check that the server runs and reaches the service. |
| Refused messages: *n* | Messages that failed the check of the signature, the device or the validity. Check the time in the phone; if it is right, pair again. A growing number may mean an attempt at forgery. |
| Notifications did not run | From–to the service in the phone did not run. What came meanwhile is in Findings. If it repeats, see [battery](notifications.md#android-permissions-sound-battery). |
| Android may put the connection to sleep | Tap it and allow the app to run without battery optimisation. |
| Home: critical notifications do not ring | The line says why: notifications switched off for the app, the Sentinel or the category, no sound, or Do not disturb. The button opens the right page of Android. |
| The phone is set to silent / The phone only vibrates | Critical ones do not break through. Turn the sound on. |
| The server refused the sign-in, alerts do not arrive. | The direct connection in the background. Sign in again. |
| The phone cannot use the stored sign-in or pairing. | It tries again every 15 minutes. If it does not help, sign in and pair again. |
| The history cannot be read now. | The keystore does not answer. Try it later; new notifications come anyway. |

## Messages

| Message | Cause and what to do |
|---|---|
| Messages are missing in More | The Sentinel is older than 2026.12.198, or it has not answered yet. |
| The key of this phone may not read messages | It was made by an older version of the app or by hand. Choose *Allow messages*, or turn on Messages at the key on the web in *My API keys*. |
| Your account in this Sentinel may not read or write messages. | Ask the administrator. |
| Not sent: Sentinel cannot be reached. | The text stays in the field. Send it when the connection is back. |
| The connection broke and it is not certain whether the message was sent. | Send again: the app first looks whether the message is there. |
| Not sent: too many messages in a row. | At most 20 in a minute and 200 in an hour. |
| Not notified, because they do not see this conversation | The name does not exist here, or the person may not see that finding. |
| No notification of a message | Only a private message or your @name is notified, only to an administrator, and not while you have the conversation open. Check My notifications on the web. |

## Alert

| Message | Cause and what to do |
|---|---|
| No Alert is connected to this Sentinel. | The connection is set up on the server (`sso` and `alert_url` in its configuration). |
| Alert is an older version, the app needs 2026.12.090. | Update Sentinel Alert. |
| Your account sees only some machines, so it cannot open Alert. | Alert shows the whole network. Ask the administrator for a wider role. |
| The globe did not load: the phone cannot reach the address of Alert from here. | The lists come through Sentinel, the globe straight from Alert. Alert needs an `https` address the phone can reach. |
| Alert has a certificate the phone does not trust. | The globe works only with a certificate trusted by Android. |
| Alert refused the sign-in to the globe. | Choose *Try again*. If it repeats, the shared secret or the clocks of the two servers differ. |

## Duties and own settings

| Message | Cause and what to do |
|---|---|
| This Sentinel has no duties set up. | They are switched on on the server, see *Duty of the day* in its documentation. |
| The table of duties cannot be read now. | The data are older; the time says from when. |
| Your own settings need your name and password. | You are signed in only with a key, and the server does not know whose it is. |
| Only an administrator has own notifications. | Own notifications are for the roles admin and superadmin. |
| No way is switched on, so nothing is sent. | Switch one on on the web in My notifications. |
