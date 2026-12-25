# Bird frame

A Raspberry Pi picture frame that shows an eBird life list as an
[Everybird](https://everybird.yusuftaleb.com) collage, fullscreen on a 10" touchscreen. Tap a bird to see what it is
and when it was first seen. The frame refreshes the list every morning, sleeps when nobody touches it, and dims at
night.

- [How it works](#how-it-works)
- [Making changes](#making-changes)
- [Settings](#settings)
- [Everyday commands](#everyday-commands)
- [Troubleshooting](#troubleshooting)
- [Setting up a frame from scratch](#setting-up-a-frame-from-scratch)

---

## How it works

Scripts start in three ways: by hand, at desktop login, or on a timer. They never call each other across those
groups. They only share files.

```mermaid
flowchart TB
  subgraph hand["You, by hand"]
    install["install.sh<br/>setup, after pulls"]
    login["login.sh<br/>eBird sign-in, once"] --> fetchLogin["fetch-lifelist.mjs --login<br/>opens a visible browser"]
  end
  subgraph desktop["Desktop login (labwc autostart)"]
    kiosk["kiosk.sh<br/>shows the collage"]
    display["display.sh<br/>sleep and brightness"]
  end
  subgraph timer["Timer (systemd): 2 min after boot, 4:45 daily"]
    update["update.sh<br/>daily refresh"] --> fetch["fetch-lifelist.mjs<br/>downloads the CSV"]
    fetch --> link["linkgen/make-link.mjs<br/>CSV to collage link"]
  end
  data[("~/.local/share/bird-frame<br/>the life list, the link, logs")]
  cfg[("config.env<br/>title, sleep, brightness")]
  update -- "writes current-url" --> data
  data -- "reads current-url" --> kiosk
  cfg --> update
  cfg --> display
```

### 1. By hand

| Script | What it does |
|---|---|
| `install.sh` | Installs Node.js, Chromium and the screen tools. Registers the daily timer. Adds `kiosk.sh` and `display.sh` to the desktop's autostart file. Lets the frame set brightness without sudo. Adds any new settings to `config.env` without changing existing ones. Safe to run again after every `git pull`. |
| `login.sh` | Pauses the frame and runs `fetch-lifelist.mjs --login`, which opens a browser on the Pi's screen so you can sign in to eBird (tick **Remember me**). Works from SSH or the Connect remote shell: it finds the Pi's screen itself. Use Connect screen sharing to type. The sign-in is saved in a browser profile that the daily update reuses, so no password is stored in a file. When you close the window, it brings the frame back and runs an update. |

### 2. At desktop login

The Pi logs in to the desktop automatically. The desktop (labwc) runs each line of `~/.config/labwc/autostart`,
which starts two scripts that run until shutdown:

| Script | What it does |
|---|---|
| `kiosk.sh` | A loop: reads the link from `current-url` (or shows `waiting.html` if there's none yet), opens Chromium fullscreen on it, and reopens it whenever it closes. `update.sh` refreshes the screen by closing this browser. |
| `display.sh` | Starts `swayidle`, which turns the screen off after `SCREEN_OFF_AFTER_MIN` minutes without a touch and back on at a tap. Every 20 seconds it sets the brightness the day/night schedule wants. It checks the screen's actual value, because waking resets it to full, and does nothing while the screen is asleep. |

### 3. On the timer

`systemd/bird-frame-update.timer` runs `bird-frame-update.service` 2 minutes after every boot and at 4:45 every
morning. The service runs `update.sh`:

1. `fetch-lifelist.mjs` opens eBird's life list page in a hidden browser with the saved sign-in, then requests the
   CSV directly from `https://ebird.org/lifelist?r=world&time=life&fmt=csv`. It only replaces the last good file
   with something that looks like a life list. If eBird has signed out, it exits
   with code 10 and the update carries on with the last downloaded list.
2. `linkgen/make-link.mjs` turns the CSV into an Everybird share link. It's built from Everybird's own code, so it
   makes the same link as the site's "Copy link" button. The whole list lives inside the link.
3. If the link changed, `update.sh` writes it to `current-url` and closes the kiosk browser; `kiosk.sh` reopens it
   on the new link. If nothing changed, the screen isn't touched.

The update never wakes the screen. If the screen is asleep (the usual case at 4:45), it doesn't restart the browser
either, because a browser started while the screen is off opens at the wrong size. It leaves a `refresh-pending`
note instead, and `display.sh` restarts the browser on the new link at the next tap.

### The data folder: `~/.local/share/bird-frame`

Everything personal lives here, outside the repo, so it never goes to GitHub.

| File | Written by | Read by |
|---|---|---|
| `lifelist.csv` | `fetch-lifelist.mjs` | `make-link.mjs` |
| `current-url` | `update.sh` | `kiosk.sh` |
| `ebird-profile/` | browser, at `login.sh` | `fetch-lifelist.mjs` (the saved sign-in) |
| `kiosk-profile/` | the kiosk browser | the kiosk browser |
| `screen-asleep` | `swayidle` (exists only while the screen is off) | `display.sh`, `update.sh` |
| `refresh-pending` | `update.sh` (the collage changed while the screen was asleep) | `display.sh`, at the next tap |
| `display.log` | `display.sh` | you |
| `kiosk.log` | the kiosk browser's messages (if logging is turned on in `kiosk.sh`) | you |

---

## Making changes

All changes go through GitHub so the repo and the Pi stay the same.

1. Edit on your computer, in this folder.
2. **New or replaced scripts lose their "executable" flag** when downloaded. Before committing one, run:
   ```bash
   chmod +x the-script.sh
   git update-index --chmod=+x the-script.sh
   ```
3. Commit and push: `git add -A && git commit -m "What changed" && git push`
4. On the Pi (SSH or the Connect remote shell): `cd ~/bird-frame && git pull`

When a change takes effect after the pull:

| Changed | Takes effect |
|---|---|
| Brightness settings in `config.env` | Within 20 seconds |
| `TITLE` in `config.env` | Next update (or run one now: `systemctl --user start bird-frame-update`) |
| `update.sh`, `fetch-lifelist.mjs`, `make-link.mjs` | Next update |
| `SCREEN_OFF_AFTER_MIN`, `kiosk.sh`, `display.sh` | After `sudo reboot` (they start at login) |
| `install.sh` or the files in `systemd/` | Run `./install.sh` again |

---

## Settings

`config.env`, read by `update.sh` and `display.sh`:

| Setting | Meaning | Default |
|---|---|---|
| `TITLE` | Title on the collage, 40 characters max. Empty = the site's default. | `""` |
| `SCREEN_OFF_AFTER_MIN` | Minutes without a touch before the screen turns off. `0` = never. A tap wakes it. | `10` |
| `DAY_BRIGHTNESS` | Brightness by day, in percent of the screen's maximum (this screen's maximum is 31). | `60` |
| `NIGHT_BRIGHTNESS` | Brightness at night, in percent. Keep it above 0, or a tap won't visibly wake the screen. | `15` |
| `NIGHT_STARTS` / `DAY_STARTS` | When night brightness starts and ends, 24-hour clock. | `21:00` / `08:00` |

---

## Everyday commands

Over SSH (`ssh <user>@<hostname>.local`) or in the Raspberry Pi Connect remote shell (connect.raspberrypi.com).

| What | Command |
|---|---|
| Update now | `systemctl --user start bird-frame-update` |
| Run the update and see its messages | `~/bird-frame/update.sh` |
| What the last update did | `systemctl --user status bird-frame-update` |
| When the next update runs | `systemctl --user list-timers bird-frame-update.timer` |
| The current collage link | `cat ~/.local/share/bird-frame/current-url` |
| Brightness log | `tail ~/.local/share/bird-frame/display.log` |
| Current brightness (value, maximum) | `cat /sys/class/backlight/*/brightness /sys/class/backlight/*/max_brightness` |
| Is the power supply good enough? | `vcgencmd get_throttled` (`0x0` = no trouble since boot) |
| Restart the screen | `pkill -f kiosk-profile` (it reopens itself) |
| Get the desktop back until the next reboot | `pkill -f bird-frame/kiosk.sh; pkill -f kiosk-profile` |
| Saved Wi-Fi networks | `nmcli connection show` |

---

## Troubleshooting

- **The update says "Not signed in"** → run `~/bird-frame/login.sh` (with Connect screen sharing open to type the
  sign-in). The frame keeps showing the last collage meanwhile.
- **"Missing X server or $DISPLAY"** → the sign-in browser couldn't find the Pi's screen. `login.sh` sets this up
  itself; if you see it anyway, check the desktop is logged in (not a text console).
- **The update says the download "doesn't look like a life list"** → eBird may have changed how the download works.
  What came back is saved as `fetch-debug.txt`, with a screenshot of the life list page as `fetch-debug.png`, in the
  data folder. The last good list is kept.
- **Black screen, frozen Pi, no green light, or a "power supply" warning** → the power supply is too weak. Use the
  official 27W supply, then check `vcgencmd get_throttled`.
- **"Permission denied" running a script** → it lost its executable flag. See [Making changes](#making-changes).
- **The screen doesn't sleep or doesn't dim** → check `pgrep -af display.sh` (it should be running) and
  `tail ~/.local/share/bird-frame/display.log`. It writes a "screen sleeps after…" line every time it starts.
- **A "choose a password for a new keyring" window** → Chromium was asked to store passwords in the system keyring.
  Both `kiosk.sh` and `fetch-lifelist.mjs` pass `--password-store=basic` to prevent this. Check that flag is still
  there.
- **The collage fills only part of the screen** → the browser was started while the screen was off. Run
  `pkill -f kiosk-profile` with the screen awake; it reopens full-size.
- **Very large lists (about 900+ species):** links have a 2,000-character limit, so the link drops first-seen dates
  and places before it drops any birds. Every bird still shows.

---

## Setting up a frame from scratch

### 1. Flash the SD card (on your computer)

1. Install **Raspberry Pi Imager** from raspberrypi.com/software and insert the SD card.
2. **Device:** Raspberry Pi 5. **OS:** Raspberry Pi OS (64-bit), the normal one *with desktop*. **Storage:** the card.
3. Under **OS customisation → Edit settings**, set a hostname, a username and password, the Wi-Fi network and
   country, the time zone where the frame will live (the morning update follows it), and on the Services tab **Enable SSH** with password
   authentication. The commands below write these as `<hostname>` and `<user>`.
4. Write the card.

### 2. Put the hardware together

1. Ribbon cable: the screen's connector to either **DISP** port on the Pi 5 (Mini–Mini 22-way cable, latches closed).
2. Screen power: the screen's lead to the Pi's GPIO **5V** and **GND** pins. Red to 5V (pin 2 or 4), black to GND
   (pin 6). Check before powering on.
3. Screw the Pi to the back of the screen and fit the Active Cooler.
4. Insert the card and plug the **official 27W supply** into the Pi (the Pi powers the screen). Other chargers can
   leave it short of power.

### 3. Update the Pi

```bash
ssh <user>@<hostname>.local
sudo apt update && sudo apt full-upgrade -y
sudo rpi-eeprom-update -a
sudo reboot
```

Turn on Raspberry Pi Connect for access from anywhere: `rpi-connect on`, then `rpi-connect signin` and open the link
it prints.

### 4. Get this repo onto the Pi and install

```bash
sudo apt install -y gh
gh auth login          # GitHub.com → HTTPS → Login with a web browser; enter the code at github.com/login/device
gh repo clone <your-github-username>/bird-frame ~/bird-frame
cd ~/bird-frame && ./install.sh
```

Don't reboot yet.

### 5. Turn the screen sideways

On the Pi's screen with a mouse, or over Connect screen sharing:

1. **Preferences → Control Centre → Screens**. Right-click `DSI-1` → **Orientation** → **Left** or **Right**,
   whichever is upright in the frame. **Apply**.
2. Tap near a corner. If the tap lands in the wrong place, add this line to the end of
   `/boot/firmware/config.txt`, reboot and test again (if taps are mirrored, change `invx` to `invy`):
   ```
   dtoverlay=vc4-kms-dsi-ili79600-10-1inch,swapxy,invx
   ```

### 6. Add Wi-Fi networks

The Pi remembers several networks and joins whichever is in range. Add them before moving the frame, because a frame
with no network can't be reached. Keep single quotes around passwords.

```bash
# The network where the frame will live
sudo nmcli connection add type wifi ifname wlan0 con-name home \
  ssid "NETWORK NAME" wifi-sec.key-mgmt wpa-psk wifi-sec.psk 'PASSWORD'

# A phone hotspot as a way back in, at low priority
sudo nmcli connection add type wifi ifname wlan0 con-name hotspot \
  ssid "PHONE NAME" wifi-sec.key-mgmt wpa-psk wifi-sec.psk 'PASSWORD' connection.autoconnect-priority -10
```

On an iPhone, the hotspot name is the phone's name. Avoid apostrophes in it: iPhones use a curly one that's hard to
type. Turn on **Maximize Compatibility**, and keep the Personal Hotspot screen open while the Pi connects.

### 7. Sign in to eBird and reboot

Open Connect screen sharing so you can see the Pi's screen, then run `~/bird-frame/login.sh` in the remote shell or
over SSH. The eBird window opens on the Pi's screen. Sign in with the eBird account whose life list the frame
should show, tick **Remember me**, and close the window when the life list shows. Then `sudo reboot`.

**To sign the frame out** (for example after testing with another account): `rm -rf ~/.local/share/bird-frame/ebird-profile`.

**No sign-in yet?** Put a life list CSV (the "Download (CSV)" file from the life list page) at
`~/.local/share/bird-frame/lifelist.csv` and run `~/bird-frame/update.sh`. The update uses that file whenever it
can't sign in.

---

## Rebuilding the link generator

`linkgen/make-link.mjs` is prebuilt from Everybird commit `97dffee` (Nov 2026). Rebuild it after eBird's yearly
taxonomy update or a big Everybird change:

```bash
git clone https://github.com/yusuftaleb/everybird.git
cd bird-frame/linkgen && npm install && ./build.sh ../../everybird
```

## Credits

The collage, its layout, the link format and the parsing code are from **Everybird** by Yusuf Taleb (MIT licence),
https://github.com/yusuftaleb/everybird. The bird stickers are from **huashu-bird-sticker** (CC BY 4.0). The
taxonomy is the eBird/Clements checklist.
