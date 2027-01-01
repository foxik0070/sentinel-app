# Getting started

You need the address of your Sentinel Commander, a name and a password (or an API key), and a phone with Android 8 or newer that can reach that address. Installation of the APK and the check of its signature are in the [README](../README.md#installation).

## 1. Sign in

<img src="img/sign-in-light.webp" alt="Sign-in form" width="240">

| Field | What to write |
|---|---|
| Name | How the app should call this Sentinel, for example `Home`. Optional. |
| Address | `https://sentinel.example.org`, with a port if there is one. |
| Username, Password | The same as on the web. |

**Sign in with a key** replaces the name and the password with an API key made on the web. Use it for an account with a second factor (the server refuses its password outside the web login) or when the phone should have only limited rights. With a key alone your own notification settings and the marks of your duty are missing, because the server does not know whose phone it is.

After a sign-in with a password the app asks the server for a permanent key with the scope `write`, named after the phone. Only a **superadmin** may create keys; everybody else goes on with the password and nothing is missing.

A plain `http://` address works, but the app warns: the key and the password then travel readable over the network.

## 2. Confirm the certificate

This step comes only when Android does not trust the certificate of the server, typically a self-signed one. The app shows the address, the subject and the SHA-256 fingerprint. Compare it with the server, not with a browser on the same network:

```bash
openssl x509 -in /path/to/server.crt -noout -fingerprint -sha256
```

**Trust** accepts exactly this certificate for exactly this address and port. When the certificate changes later, the app stops and says so, see [Certificate does not match](troubleshooting.md#certificate-does-not-match).

## 3. Turn on the lock

The app offers it after the first sign-in; later it is in **More → Lock and fingerprint**. It uses the fingerprint or the PIN of the phone, at the start and after 5 minutes away from the app.

Without the lock the app does not fill in the stored password by itself: it asks for it at every start. With the lock a fingerprint is enough.

## 4. Notifications

- **In the network of Sentinel or on a VPN:** *Announce critical findings* works while the app runs, *Direct connection in the background* also with the app closed. Both are in **More → Notifications and schedule**.
- **Everywhere:** pair the phone with Sentinel Notify, see [Notifications](notifications.md#pairing-with-sentinel-notify).

Allow notifications when Android asks, and switch off battery optimisation for the app.

## 5. Add another Sentinel

**More → Add a Sentinel** repeats the steps above. Sentinels do not share anything: each has its own sign-in, certificate, pairing, schedule and stored data. The switch in the header chooses one or all of them.

<img src="img/modes-light.webp" alt="The switch of Sentinels with the state of each" width="240">

A different address or a different user name counts as another Sentinel. If you change them in an existing one, its stored findings and pairing are deleted from the phone.

## Widget

Long press the home screen of the phone, choose Widgets and Sentinel App. The widget shows the number of critical findings and offline machines of all Sentinels together. While one of them has no numbers yet, the widget says so and names it by the name you gave it, never by its address; with the app lock on it says only how many there are. A second, larger size adds the last critical finding with its machine; while the app lock is on it shows only the time of the finding. It is refreshed by the open app and by the background service, at most every 30 minutes and only for a Sentinel with an API key. Numbers older than 45 minutes are grey.

## Leaving

In **More → the name of the Sentinel**:

- **Sign out** deletes the password, the key, the loaded findings and the pairing from the phone and revokes the key on the server. The address and the name stay.
- **Remove the Sentinel** does the same and forgets the rest too. Nothing changes on the server.

Do this before you uninstall the app: uninstalling deletes everything in the phone, but the server is not told.
