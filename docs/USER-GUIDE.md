# Vistara user guide

Vistara connects your Mac to Windows computers and other Remote Desktop (RDP)
servers. This guide covers everything it does; the [README](../README.md) has
the short version.

- [Your connections](#your-connections)
- [Connecting](#connecting)
- [Opening a program instead of the desktop](#opening-a-program-instead-of-the-desktop)
- [The session window](#the-session-window)
- [Keyboard](#keyboard)
- [Clipboard, printing, smart cards, sound, and shared folders](#clipboard-printing-smart-cards-sound-and-shared-folders)
- [When the connection drops](#when-the-connection-drops)
- [Importing and exporting .rdp files](#importing-and-exporting-rdp-files)
- [Your connections on several Macs](#your-connections-on-several-macs)
- [Settings](#settings)
- [Privacy and security](#privacy-and-security)
- [Known limits](#known-limits)
- [Troubleshooting](#troubleshooting)

## Your connections

The Connections window (Window > Connections, Command-0) lists the computers
you connect to. The sidebar shows All Connections, Favorites, Recents (the 20
used last), your folders, and your tags. The search field filters by name,
computer, user, and tag as you type.

![The Connections window](images/library.png)

| To | Do |
| --- | --- |
| Add a connection | File > New Connection… (Command-N), or the + button |
| Connect | Double-click it, press Return, or File > Connect (Command-O) |
| Change it | Edit > Edit Connection… (Command-I) |
| Copy it | Edit > Duplicate (Command-D) |
| Delete it | Edit > Delete Connection (Command-Delete); Edit > Undo brings it back |
| Make a folder | File > New Folder (Shift-Command-N) |
| File it | Drag it onto a folder or onto Favorites, or Edit > Move to Folder |

Every command is also in the connection's context menu.

### The connection editor

Only the computer's name or address is required. Everything else has a
sensible default, and new connections start with the defaults you choose in
Settings > General.

![The connection editor](images/editor.png)

- **Open**: *The Desktop*, or *A Program* of the remote computer in windows
  of its own; see [Opening a program instead of the
  desktop](#opening-a-program-instead-of-the-desktop).
- **General**: a name, the computer (with a port if it isn't 3389), the user
  name and domain to suggest when signing in, a folder, and tags. You can type
  `DOMAIN\user` in the User field.
- **Gateway**: whether the connection goes through a Remote Desktop Gateway,
  which passes it on to a computer inside its network. *Never*, the default,
  connects directly. *Always* asks for the gateway's address (add a port
  after a colon if it isn't 443) and how to sign in to it: as the computer's
  account, or as another account with its own user name and domain.
- **Display**: *Match Window* resizes the remote desktop to fill the window;
  *Keep Size, Scale to Fit* keeps the desktop's size and scales it; *Fixed
  Size* asks for a size you choose. *Optimize for Retina displays* gives the
  desktop every pixel and tells Windows to scale it up, so text stays sharp.
  *Displays: All Displays* spreads the remote desktop across every display of
  your Mac; see below.
- **Devices and Audio**: whether to share the clipboard and copy files
  through it, whether to print on this Mac, whether the remote computer may
  use your smart cards, and where sound plays.
- **Shared Folders**: Mac folders the remote computer may use. See below.
- **Security**: whether to reconnect when the connection drops, whether to
  require Network Level Authentication, and how to treat certificates. A
  choice that weakens security says so beneath it.

There is no password field. Vistara asks for the password when you connect.

<picture>
  <source media="(prefers-color-scheme: dark)" srcset="images/editor-gateway-dark.png">
  <img alt="The Gateway section, signing in to the gateway as another account" src="images/editor-gateway.png" width="480">
</picture>

## Opening a program instead of the desktop

A connection can open one program of the remote computer, such as Word,
instead of its whole desktop (RemoteApp). The program's windows appear on
your Mac beside your own, without the remote desktop around them.

<picture>
  <source media="(prefers-color-scheme: dark)" srcset="images/program-window-dark.png">
  <img alt="A program's window beside a Mac window" src="images/program-window.png" width="560">
</picture>

1. In the connection editor, choose **Open: A Program**.
2. Enter the program as the remote computer publishes it: `||` and its
   name, such as `||WINWORD`, or a path. Ask whoever runs the computer if
   you don't know it. Add arguments if the program needs any.
3. Connect as usual. A small panel says Vistara is connecting, and asks for
   your password or about the certificate if it must. It goes away when the
   program's first window appears.

An `.rdp` file for a published program, such as one from a company's
RD Web Access page, imports as a program connection named after the program.

<picture>
  <source media="(prefers-color-scheme: dark)" srcset="images/editor-program-dark.png">
  <img alt="The connection editor opening a program" src="images/editor-program.png" width="480">
</picture>

- **The windows** have the program's own title bar and buttons. Drag the
  title bar to move a window and its edges to resize it; the buttons
  minimize, maximize, and close it. Menus and tooltips appear above the
  window they belong to.
- **Displays** you plug in, unplug, or rearrange while a program runs are
  followed: a window whose display went away comes to the main display.
- **Each window** is in the Window menu, Mission Control, and Command-`. A
  minimized window goes to the Dock with the program's icon, which the
  Connections window shows too once you've opened the program.
- **Keys, the clipboard, copying files, printing, sound, and shared folders**
  work as in a desktop session, following the connection's choices.
- **Several programs on the same computer** share one session: opening a
  second program connection to the same computer, with the same user and
  gateway, starts it without signing in again.
- **Closing** a program's window asks the program to close it, so it can ask
  you to save. When its last window has closed, the session ends.
- **If the program can't start**, because the computer doesn't publish it or
  can't find it, the panel says so, with Edit Connection to fix the
  program's name.

<picture>
  <source media="(prefers-color-scheme: dark)" srcset="images/program-not-published-dark.png">
  <img alt="The panel saying a program isn't published" src="images/program-not-published.png" width="440">
</picture>

## Connecting

### Signing in

The first time, Vistara asks for your user name and password. Turn on
*Remember this password in my keychain* to sign in without asking next time.
The password is saved in your login keychain and nowhere else. If the
computer refuses it, the same sheet comes back and says so.

![Signing in](images/credentials.png)

Through a gateway that signs in as the computer's account, the same sheet
asks once for both. One that signs in as another account asks first, in a
sheet of its own that names the gateway and the connection:

<picture>
  <source media="(prefers-color-scheme: dark)" srcset="images/gateway-credentials-dark.png">
  <img alt="Signing in to a gateway, in a sheet that names the gateway and the connection" src="images/gateway-credentials.png" width="420">
</picture>

A remembered gateway password belongs to the gateway and that user name, so
every connection through the same gateway uses it.

A gateway may show a message before it connects: a notice, or terms to
accept. **Cancel** doesn't connect.

<picture>
  <source media="(prefers-color-scheme: dark)" srcset="images/gateway-consent-dark.png">
  <img alt="Terms from a gateway, with Accept and Cancel" src="images/gateway-consent.png" width="480">
</picture>

### Certificates

Every Remote Desktop computer proves its identity with a certificate. Windows
computers usually make their own, which your Mac has never seen, so the first
connection asks whether to trust it:

![An unknown certificate](images/certificate.png)

Compare the SHA-256 fingerprint with the one on the remote computer (on
Windows, in the Remote Desktop certificate's details). Then:

- **Always Trust** remembers the certificate for this computer. Next time
  Vistara connects without asking, as long as the certificate is the same.
- **Trust Once** connects this time and asks again next time.
- **Cancel** doesn't connect.

Certificates your Mac already trusts, for example ones issued by your
company's certificate authority, are accepted without a question.

A gateway has a certificate too. Most gateways have one your Mac trusts;
otherwise the same sheet asks about it first, naming the gateway, and
**Always Trust** remembers it for the gateway's address. Settings > Security
lists gateways beside computers, marked as gateways.

<picture>
  <source media="(prefers-color-scheme: dark)" srcset="images/gateway-certificate-dark.png">
  <img alt="An unknown gateway certificate" src="images/gateway-certificate.png" width="520">
</picture>

If a computer you trusted presents a *different* certificate, Vistara warns
you before anything else happens:

![A changed certificate](images/certificate-changed.png)

That can mean the computer was reinstalled, or that someone is intercepting
the connection. **Connect Anyway** connects once; to trust the new certificate
for good, remove the old one in Settings > Security and connect again. A
connection set to *Require a Trusted Certificate* never asks: it connects only
to certificates you or your Mac already trust.

## The session window

Each connection opens in a window of its own, titled with the connection's
name. The remote desktop fills the window and follows its size: a quarter of
a second after you stop resizing, the remote computer is asked for a desktop
that fits. View > Enter Full Screen (Control-Command-F) works as in any Mac
app.

The Session menu acts on the session in front:

| Command | Shortcut |
| --- | --- |
| Reconnect | Command-R |
| Disconnect | (closes the window) |
| Send Ctrl+Alt+Del | Control-Option-Delete |
| Send Windows Key | |

Closing the window disconnects without asking. The remote session keeps
running on the computer, so Reconnect brings you back to it. Quitting Vistara
with sessions open asks once.

Open sessions are listed in the Window menu and in Vistara's Dock menu, which
also lists your favorites.

### All displays

A connection set to *All Displays* (in the editor's Display section) opens
in full screen on every display of your Mac, as one remote desktop: Windows
sees a monitor for each display, arranged as they are in System Settings >
Displays, with its taskbar on the display that has the menu bar. The pointer
moves across them freely. Connecting, removing, or rearranging a display
during the session changes the remote desktop to match; with one display
left, the session goes on in full screen on it, and spreads out again when
you connect another.

It is still one session: closing any of its windows, or Session >
Disconnect, ends it. Leaving full screen on any display brings the session
back into one window. All Displays needs *Displays have separate Spaces* in
System Settings > Desktop & Dock; while that is off, the session uses one
display. New connections start with the choice in Settings > General.

### Tabs

Several sessions can share one window as tabs. Where a new session opens
follows your Mac's setting *Prefer tabs when opening documents* (System
Settings > Desktop & Dock): *Always* opens it as a tab of the session window
in front, *In Full Screen* does so when that window is in full screen, and
*Never* gives it a window of its own. Hold Option to do the other: File >
Connect becomes *Connect in New Tab* or *Connect in New Window*, in the
connection's context menu too, and Option-double-click or Option-Return work
the same way.

Window > Merge All Windows puts every session window into one; drag a tab
out, or choose Window > Move Tab to New Window, to give it a window of its
own again. Connecting to a computer whose session is in a tab brings that
tab to the front.

A session nobody can see, in a background tab, a minimized window, or a
window entirely covered, stays connected but asks the remote computer to stop
sending its screen, which saves network and processor time on both ends. Its
picture is complete again as soon as you look at it. Sound keeps playing.

A tab shows how its session is doing without your selecting it: a spinner
while it connects or reconnects, and a symbol once it has ended; point at the
symbol to see why. VoiceOver announces a background tab's news with the
connection's name. Shift-Command-] and
Shift-Command-[ show the next and previous tab. Control-Tab and
Control-Shift-Tab stay with the remote computer, where Windows apps use them
to switch their own tabs.

Each tab is a session of its own: closing a tab (Command-W) disconnects only
that session, and File > Close Window (Shift-Command-W) closes the window with
all its tabs. The tabs share the window's size, and a tab you bring to the
front asks its computer for that size. Only the tab in front gets your
keyboard and is offered your Mac's clipboard.

## Keyboard

While a session window is in front:

1. **macOS keeps its own shortcuts.** Command-Tab, Command-Space, Mission
   Control and the like never reach the remote computer.
2. **Command belongs to the Mac.** Every Command shortcut in Vistara's menus
   works as usual, so Command-W, Command-Q and Command-Backtick always get you
   out of a session.
3. **Editing shortcuts are translated.** Command-C, V, X, A, Z, F, S and
   Shift-Command-Z reach the remote computer as Control-C, V, and so on. Turn
   this off in Settings > Keyboard.
4. **Everything else goes to the remote computer**: Control, Option (as Alt),
   Shift, the function keys, and Tab.

Keys are sent by their position on the keyboard, and the remote computer's
keyboard layout decides what they type. When you connect, Vistara tells the
remote computer which layout your Mac uses (German, French, Japanese, and
other common ones), and a new Windows session starts with it. An account that
already has a layout of its own keeps it.

A few keys have no exact counterpart: Delete is Backspace, Forward Delete is
Delete, Help is Insert, and F13 and F14 are Print Screen and Scroll Lock.

The Windows key has no free counterpart on a Mac keyboard. Use Session > Send
Windows Key, or turn on *Use Right Command as the Windows key* in Settings >
Keyboard. Right Command then works as the Windows key, so Right Command-R
opens Run; Left Command stays with the Mac.

## Clipboard, printing, smart cards, sound, and shared folders

All of these are set per connection in the editor.

**Clipboard.** With *Share clipboard* on, text copied on the remote computer
is on your Mac's clipboard right away, and text you copy on the Mac can be
pasted there. Line endings are converted. Your Mac's clipboard is offered
only while the session window is in front, and items your password manager
marks as concealed are never shared. Images are not shared. With the option
off, nothing is shared in either direction.

**Copying files.** With *Copy files* on as well, files and folders go through
the clipboard both ways, as in the Finder: copy them on one side and paste on
the other. A folder brings everything in it; symbolic links are left out.

- Files the remote computer copied are fetched only when you paste them. A
  large paste shows its progress in a small panel, where you can cancel it.
  Vistara keeps working meanwhile, and so do your other sessions.
- Pasted files are marked as downloaded, so macOS checks them before anything
  in them runs. Vistara removes its own copies when the session ends or
  something else is copied.
- *Copy files* is off unless you turn it on, because while the session window
  is in front, the remote computer can read whatever you copy on the Mac
  without anyone pasting it there. For text that is usually what you meant to
  share; for a file it is all of the file, which is often more.

<picture>
  <source media="(prefers-color-scheme: dark)" srcset="images/editor-copy-files-dark.png">
  <img alt="Copy files beneath Share clipboard in the editor" src="images/editor-copy-files.png" width="480">
</picture>

<picture>
  <source media="(prefers-color-scheme: dark)" srcset="images/file-paste-progress-dark.png">
  <img alt="A paste of a file from the remote computer in progress, with Cancel" src="images/file-paste-progress.png" width="380">
</picture>

**Printing.** With *Print on this Mac* on, which it is unless you turn it
off, the remote computer has a printer named **Vistara**. Print to it, and
the Mac's print panel opens on that session's window with a preview of the
document. Choose any of your Mac's printers, or save the document as a PDF
from the panel's PDF menu; Cancel throws it away. Documents printed while a
panel is open wait their turn, and if Vistara isn't in front, its Dock icon
bounces once.

- The Vistara printer uses Windows' Microsoft Print to PDF driver, which
  Windows 10, Windows Server 2016, and newer have. Keep that driver: Vistara
  prints only PDF documents, and says so if anything else arrives.
- Documents are kept only until you print or cancel them, or the session
  ends. A document larger than 512 MB isn't shown.

<picture>
  <source media="(prefers-color-scheme: dark)" srcset="images/print-panel-dark.png">
  <img alt="The print panel on a session window, with a document from the remote computer" src="images/print-panel.png" width="560">
</picture>

**Smart cards.** With *Use smart cards* on, the remote computer can use the
smart cards in your Mac's readers: to sign in to a program, sign a document,
or anything else a card does there. It sees every reader and the card in
each, and readers and cards as you plug them in or take them out during the
session. *Use smart cards* is off unless you turn it on, because while a card
is in a reader, it can sign for whoever uses the session.

- Type a card's PIN where the remote computer asks for it, on its screen.
  Vistara never asks for a PIN, sees one, or keeps one, and a card's keys
  never leave it.
- To sign in to the computer with a card, turn off *Require Network Level
  Authentication*: the card then works on Windows' own sign-in screen. With
  it on, the card works in the session, and the editor says so beneath the
  choice.
- Cards are reached through macOS's own smart card support, so any card your
  Mac can use works. Vistara installs no driver.

<picture>
  <source media="(prefers-color-scheme: dark)" srcset="images/editor-smart-cards-dark.png">
  <img alt="Use smart cards in the editor, with the note about signing in" src="images/editor-smart-cards.png" width="480">
</picture>

**Sound.** *Play on This Mac* plays the remote computer's sound through your
Mac's current output, and follows you when you switch to headphones. *Play on
Remote Computer* leaves it there; *Off* plays it nowhere. Vistara never uses
your microphone.

**Shared folders.** Add folders with *Add Folder…*. The remote computer sees
each one as a drive named after the folder, and nothing else on your Mac.
Turn on *Read only* to let it read a folder but not change anything in it. If
you move or rename a shared folder, Vistara finds it and, from the next
connection, shows it in its new place. A folder that has been deleted, or
that Vistara cannot find any more, says so in the editor and isn't shared.

![Shared folders in the editor](images/editor-shared-folders.png)

## When the connection drops

If your network goes away during a session, and *Reconnect if the connection
drops* is on, Vistara keeps the last picture, dimmed, and tries again for
about a minute. It tries at once when your Mac wakes from sleep or the network
comes back. **Reconnect Now** tries without waiting; **Cancel** stops.

![Reconnecting](images/reconnecting.png)

Each attempt is a new connection: the certificate is checked again, and if
the password isn't saved, you are asked for it. A session that the remote
computer, an administrator, or you ended is not reconnected. If no attempt
succeeds, the window says so and offers Reconnect.

## Importing and exporting .rdp files

- **File > Import…** adds a connection for each `.rdp` file you choose, named
  after the file. Opening an `.rdp` file from the Finder, or dropping one on
  the Connections window or the Dock icon, does the same.
- **File > Export…** writes the selected connections as `.rdp` files, in the
  format Microsoft's Remote Desktop app uses.

Passwords are never imported or exported. A notice above the list says what
an import did, including any password it left out and any line it didn't
understand.

`.rdp` files have no setting for *Copy files*: an import leaves it off, and
an export writes nothing for it.

A file's gateway comes with it. Vistara uses a gateway always or never: a
file that uses its gateway only when the computer can't be reached directly,
or not for local addresses, imports as Always, and the notice says so.

## Your connections on several Macs

Your connections can live in a folder that several Macs share, such as one in
iCloud Drive. Every Mac that keeps its connections in the same folder has the
same connections, and a change on one shows on the others within seconds.

1. Open Vistara > Settings… and choose **Sync**.
2. Choose **In a Folder…**, then the folder. The panel starts in iCloud Drive;
   any folder another Mac can reach works, including ones from other sync
   services. Vistara keeps its own folder in it, "Vistara Connections".
3. Do the same on each Mac.

![Settings > Sync](images/settings-sync.png)

- **Choosing the folder** adds this Mac's connections to the ones already
  there. Nothing is deleted.
- **What stays on each Mac**: passwords, trusted certificates, shared
  folders, when a connection was last used, and Settings. A connection
  deleted on another Mac takes its saved password on this one with it.
- **When two Macs change the same connection**, the later change wins, all
  of it. An editor that's open keeps what you typed; saving it is the later
  change.
- **When the folder can't be reached**, for example with iCloud Drive turned
  off or a disk unplugged, you keep working with your connections as this Mac
  last saw them. A notice above the list says so, and your changes are written
  to the folder when it's back.

  ![The notice when the folder can't be reached](images/library-sync-unreachable.png)
- **Choosing On This Mac** keeps the connections you have, on this Mac only,
  and leaves the folder as it is.

The folder never holds a password. Anyone who can change the folder can
change a connection's address, but each Mac still checks the computer's
certificate, so a different computer at that address is a question, not a
silent connection.

## Settings

Vistara > Settings… (Command-Comma):

- **General**: what new connections start with, and whether to ask before
  quitting with sessions open.
- **Keyboard**: editing shortcuts, and Right Command as the Windows key.
- **Sync**: whether your connections are kept on this Mac only or in a folder
  other Macs share; see [Your connections on several
  Macs](#your-connections-on-several-macs).
- **Security**: the certificates you chose to always trust, with their full
  fingerprints. Removing one needs no confirmation; the next connection to
  that computer simply asks again.

Vistara follows your Mac's appearance, accent colour, and accessibility
settings; it has no settings of its own for them.

## Privacy and security

- **Passwords** are kept only in your login keychain, and only when you ask.
  They never appear in Vistara's files, its logs, or exported `.rdp` files.
- **Certificates** are always checked. An unknown one is shown with its
  fingerprint before you trust it, and a changed one is a warning, never a
  silent reconnect.
- **Connections** use Network Level Authentication and TLS 1.2 or newer by
  default. Turning NLA off for an older computer is a per-connection choice,
  explained in the editor.
- **Your Mac** shares only what a connection allows: the clipboard while the
  session window is in front (files only with *Copy files*), sound, the
  folders you chose, and your smart cards only with *Use smart cards*. A
  printed document only comes to your Mac; nothing is printed until you
  choose to in the print panel. Logs count smart card requests and readers,
  and never name a reader or show a card's data or PIN.
- Vistara runs in the **App Sandbox** with the hardened runtime. It contacts
  only the computers you connect to; Help opens this guide in your browser.

For the details, see [Security posture](ARCHITECTURE.md#security-posture) in
the architecture document.

## Known limits

Vistara is new. It does not yet support:

- using only some of your displays (All Displays uses every one);
- USB devices;
- signing in with a smart card while Network Level Authentication is on, or
  through a Remote Desktop Gateway (a card works in the session either way);
- subscribing to a workspace or RD Web Access feed (import a program's
  `.rdp` file instead), or icons in the notification area;
- choosing which of your Mac's printers the remote computer sees (it sees
  one, Vistara, which is the print panel);
- copying images through the clipboard, or dragging files into a session;
- pasting files that one session copied straight into another session (paste
  them on the Mac first);
- the microphone (by design for now);
- keeping sessions across a restart of Vistara.

The remote desktop is a picture of the remote screen. VoiceOver reads
Vistara's own windows, menus, and messages, and announces when a session
connects or ends, but it cannot read what is on the remote screen; use the
remote computer's own screen reader for that.

## Troubleshooting

When a connection fails, the window says what happened and what to try, with
a button that does it. *Details* shows the technical cause, and *Copy Details*
copies it for a bug report.

![A lost connection](images/lost.png)

Through a gateway, the window says whether the gateway is what failed: it
can't be reached, it didn't accept the user name or password (*Use Another
Account* asks again for the account that signs in to it), or it doesn't allow
a connection to this computer. That last one is the gateway's policy; ask
whoever runs the gateway.

<p>
  <img alt="Can’t reach the gateway" src="images/gateway-unreachable.png" width="240">
  <img alt="The gateway didn’t accept the user name or password" src="images/gateway-sign-in-refused.png" width="240">
  <img alt="The gateway doesn’t allow a connection to this computer" src="images/gateway-refused-computer.png" width="240">
</p>

To see more, collect Vistara's log while you reproduce the problem:

```bash
log stream --level debug --predicate 'subsystem == "io.github.sysmike.vistara"'
```

Host names, user names, domains, passwords, and IP addresses are replaced
with placeholders before anything is logged, so the output is meant to be
safe to share. Read it before you post it anyway.

Report problems in the [issues](https://github.com/sysmike/vistara/issues).
