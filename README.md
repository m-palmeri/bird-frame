# Bird frame — setup guide (step 1: the Christmas MVP)

The frame shows her eBird life list as an [Everybird](https://everybird.yusuftaleb.com) collage, fullscreen, and
refreshes it every morning at about 4:45 and after every boot.

How it works:

1. `fetch-lifelist.mjs` opens eBird in a hidden browser, using a saved sign-in, and downloads her life list CSV.
2. `linkgen/make-link.mjs` turns the CSV into an Everybird share link. It's built from Everybird's own code, so it
   makes the same link the site's "Copy link" button would. The whole list lives inside the link.
3. `kiosk.sh` shows that link fullscreen. `update.sh` refreshes it only when the list changed.

---

## 1. Flash the SD card (on your computer)

1. Install **Raspberry Pi Imager** from raspberrypi.com/software and insert the SD card.
2. Choose **Device:** Raspberry Pi 5. **OS:** Raspberry Pi OS (64-bit), the normal one *with desktop*.
   **Storage:** your SD card.
3. When it offers **OS customisation**, choose **Edit settings** and set:
   - Hostname: `birdframe`
   - Username and password: anything you'll remember (the guide uses `you`)
   - Wi-Fi: the network the frame will live on, and your country
   - Time zone: hers (the morning update follows it)
   - Services tab: **Enable SSH**, with password authentication
4. Write the card.

## 2. Put the hardware together

1. Ribbon cable: the screen's FFC connector to either **DISP** port on the Pi 5 (Mini–Mini 22-way cable, gold
   contacts facing the right way, latches closed).
2. Power cable: the screen's power lead to the Pi's GPIO **5V** and **GND** pins. Check the polarity before
   powering on: red to 5V (pin 2 or 4), black to GND (pin 6).
3. Screw the Pi to the back of the screen. Put the Active Cooler on the Pi.
4. Insert the SD card and plug the 27W supply into the **Pi** (the Pi powers the screen).

The first boot takes a few minutes and may restart once.

## 3. Update the Pi (from your computer)

```bash
ssh you@birdframe.local
sudo apt update && sudo apt full-upgrade -y
sudo rpi-eeprom-update -a
sudo reboot
```

Raspberry Pi's 10" screen guide asks for this update. If `birdframe.local` isn't found, use the Pi's IP address
from your router's device list.

## 4. Copy this folder over and install

From your computer, in the folder that contains `bird-frame`:

```bash
scp -r bird-frame you@birdframe.local:~
ssh you@birdframe.local
cd ~/bird-frame && ./install.sh
```

`install.sh` does the following:
- installs Node.js (and Chromium, if it's missing)
- adds the daily update timer
- starts the frame when the desktop starts
- turns off screen blanking
- turns on desktop auto-login

**Don't reboot yet.**

## 5. Turn the screen sideways (landscape)

Do this on the Pi's own screen with a USB mouse plugged in, or over VNC (see the tip below).

1. **Preferences → Control Centre → Screens**. Right-click the `DSI-1` rectangle → **Orientation** → **Left**
   or **Right**, whichever makes it upright the way it sits in your frame. **Apply**.
2. **Test touch:** tap something near a corner. If the tap lands in the right place, you're done.
3. If taps land in the wrong place, the touch layer needs rotating too. Run `sudo nano /boot/firmware/config.txt`
   and add this line at the end:

   ```
   dtoverlay=vc4-kms-dsi-ili79600-10-1inch,swapxy,invx
   ```

   Reboot and test again. If taps are mirrored, change `invx` to `invy`. One of the two is right; which one depends
   on whether you chose Left or Right. Raspberry Pi's docs list these options without saying which combination
   goes with which direction.

> **Tip, using VNC instead of a mouse:** run `sudo raspi-config` → Interface Options → VNC → enable. Then connect
> with RealVNC Viewer from your computer to `birdframe.local`, and you get the Pi's desktop in a window.

## 6. Sign in to eBird (once)

On the Pi's screen, or over VNC, open a Terminal and run:

```bash
~/bird-frame/login.sh
```

A browser window opens on eBird. Sign in with **her** eBird account and tick **Remember me**. When her life list
shows, close the window. The script then runs the first update.

The sign-in is saved in the frame's own browser profile, like any browser remembering a login, so no password is
kept in a file. If eBird ever signs it out, the frame keeps showing the last collage. The log will then say to run
`login.sh` again.

**Keeping it a surprise:** if you can't sign in as her before Christmas, you can still load the frame. Put any
life list CSV at `~/.local/share/bird-frame/lifelist.csv` and run `systemctl --user start bird-frame-update`.
For example, use one she exported earlier, or your own list for testing. The update uses that file whenever it
can't sign in. Then do the sign-in together on Christmas morning.

## 7. Reboot and enjoy

```bash
sudo reboot
```

The Pi logs in by itself and opens the collage fullscreen. Until the first update finishes, it shows "Gathering
the birds…".

Optional: to put a title on the collage (40 characters max), edit `~/bird-frame/config.env` and set, for example,
`TITLE="Sam's life list"`. Then run `systemctl --user start bird-frame-update`.

---

## Everyday commands (over SSH)

| What | Command |
|---|---|
| Update now | `systemctl --user start bird-frame-update` |
| See what the last updates did | `journalctl --user -u bird-frame-update -n 30` |
| When is the next update | `systemctl --user list-timers bird-frame-update.timer` |
| The current collage link | `cat ~/.local/share/bird-frame/current-url` |
| Restart the screen | `pkill -f kiosk-profile` (it reopens itself) |
| Get the desktop back (until the next reboot) | `pkill -f bird-frame/kiosk.sh; pkill -f kiosk-profile` |

## Troubleshooting

- **The log says "Not signed in"** → run `~/bird-frame/login.sh` on the Pi's screen.
- **The log says the download "doesn't look like a life list"** → eBird may have changed their page. The partial
  file is kept next to the real one as `lifelist.csv.part`, so it can be examined.
- **A mouse pointer sits on the screen** → it often disappears once touch is used. If not, a fix is planned for
  step 2.
- **Very large lists (about 900+ species):** links have a 2,000-character limit, so the link drops first-seen dates
  and places before it drops any birds. Every bird still shows. Step 2 (your own page) removes this limit.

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
