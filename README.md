# Porch Mail for Omarchy

A bar widget for [Porch Mail](https://porch.email) in the Omarchy bar. The envelope icon shows
how much new mail you have, and clicking it opens a panel with what needs your attention.

![Porch Mail panel in the Omarchy bar](preview.png)

- **Bar icon**: the number of new emails in your Inbox. It turns your theme's alert colour
  when important mail arrives.
- **Panel**:
  - counts for new Inbox mail, Important, At the Gate and the Reply Queue
  - new Newsletters and Updates, Gate senders, and threads waiting for a reply
  - **Inbox**: new and important emails with sender, time, subject and preview. Important
    ones are flagged, and emails Porch thinks may not be from who they say are shown in red.
  - **At the Gate**: the latest new senders, how many messages they sent, their newest
    subject, when they first wrote, and Porch's AI suggestion if you've set that up
  - **Reply Queue**: threads waiting for your reply
- **Click an email** to open that thread in Porch. If Porch isn't running, it starts on that
  thread.

| Action | Does |
|---|---|
| Left click | Open the panel |
| Right click | Refresh |
| Middle click | Open Porch Mail |
| `R` / `O` in the panel | Refresh / open Porch Mail |

## How it works

No setup or token is needed. While Porch Mail is running it writes its own local session to
`$XDG_RUNTIME_DIR/porch-mail/daemon.json`, which only your user can read. The `porch` CLI
uses the same file. The widget uses it to talk to the app on `127.0.0.1`:

- `status.py` reads your boxes, the Gate, the Reply Queue and your licence with the app's
  *user* session. It only sends GET requests.
- `open.py` asks the app to open a thread with the same request Porch makes when you click
  one of its own notifications. Porch only accepts that request from the desktop session, so
  this is the one call that uses it.

Nothing leaves your machine. The widget refreshes every 60 seconds and whenever you open the
panel. You can change the interval in the widget's settings (`refreshIntervalSec`).

Porch's local API isn't documented, so a Porch update could change it. If that happens, the
widget says Porch Mail isn't running instead of showing wrong numbers.

## Requirements

- Omarchy with the Quickshell bar
- Porch Mail (`porch-mail-bin` from the AUR)
- `python3`

## Install

```bash
omarchy plugin add https://github.com/aesthytik/omarchy-porch-mail --enable
```

To place it somewhere else in the bar:

```bash
omarchy bar move io.github.aesthytik.porch-mail --section right --index 0
```

If you edit `Panel.qml`, run `omarchy restart shell` to load the change.

## Remove

```bash
omarchy plugin remove io.github.aesthytik.porch-mail
```

This removes the widget from the bar and deletes its folder. The plugin writes no other
files and never changes your Porch Mail data or settings.

## Licence

MIT
