# FTC_Pi_setup
**Repos:** [FTC_Display_Manager](https://github.com/thenetworkgrinch/FTC_Display_Manager) (OBS switcher) · FTC_Pi_setup (this one: Raspberry Pi field displays)

Turns Raspberry Pis into full-screen FTC field displays. Each Pi opens one event's audience display from the
FTC Live scoring system, `http://<scoring system>/event/<event code>/display`, in Chromium kiosk mode every time
it boots. You set the Pis up from a Windows computer over the network; you never need to log in to a Pi.

This is also part of [FTC_Display_Manager](https://github.com/thenetworkgrinch/FTC_Display_Manager) (an OBS
switcher for FTC events), but works on its own.

## What you need
- **The scoring system** (FTC Live) running, and its IP address on the scoring network.
- **A Windows computer** on the scoring network to run the setup. It uses the SSH client built into
  Windows 10 and 11; nothing else to install.
- **Raspberry Pis**, one per field display, each with a screen, power and a connection to the scoring
  network. We recommend the **Raspberry Pi 400**: the keyboard is built in, so you have one at hand at the
  field if something needs fixing, and it has an Ethernet port for a wired connection to the scoring
  network. It connects to the screen with a micro-HDMI to HDMI cable.

## 1. Get the files
Clone this repository:
```
git clone https://github.com/thenetworkgrinch/FTC_Pi_setup.git
```
or download it from GitHub (**Code → Download ZIP**) and extract it.

## 2. Find the scoring system's IP and event codes
1. Get the scoring system's IP from the scorekeeper (for example `192.168.6.198`).
2. Open `http://<that IP>/api/v1/events/` in a browser. It lists the event codes, such as
   `{"eventCodes":["ustxcehcm2","ustxcensm2"]}`.

## 3. Prepare each Raspberry Pi
Do this once per Pi, using **Raspberry Pi Imager** ([raspberrypi.com/software](https://www.raspberrypi.com/software/)):
1. Choose your Pi model (**Raspberry Pi 400**, recommended) and **Raspberry Pi OS (64-bit)**, the
   version with the desktop.
2. When it offers OS customisation, edit the settings:
   - **Hostname**: a different name for each display, such as `display1`, `display2`. Two Pis with the
     same name get mixed up on the network (see Troubleshooting). If you write the same image to every
     card, the setup can rename each Pi for you instead (step 4). Then turn on **one new Pi at a time**,
     set it up and rename it, before turning on the next.
   - **Username and password**: username `ftc` (the setup's default) and a password.
   - **Wi-Fi**: only if the Pi isn't wired to the scoring network.
   - **Services**: tick **Enable SSH** and use password authentication.
3. Write the card, put it in the Pi, connect the screen and network, and power it on. Wait for the desktop
   to appear the first time.

## 4. Set up the Pis
1. Double-click **Setup Display Pi.bat**. It asks for:
   - the **scoring system IP** (you can also paste it as `http://192.168.6.198/`),
   - the Pis' **username** (Enter for `ftc`),
   - the first Pi's **hostname or IP** (e.g. `display2`),
   - a **new hostname** for it, such as `display4` (press Enter to keep its name),
   - its **event code**,
   - its **password**.
2. It sets up that Pi, renames it if you gave a new name, and reboots it. About a minute after the desktop
   appears, the Pi shows the event's display full screen. From then on, use its new name.
3. It then asks **Set up another Pi?** Answer `y`, then give the next Pi's hostname or IP, its new hostname
   (Enter to keep), its event code (Enter keeps the last one), and whether its password differs from the
   last Pi's. Repeat for every Pi; press Enter when done.
4. Check the summary at the end. A Pi that fails doesn't stop the rest; run the setup again for any Pi
   marked **FAILED**.

Or set up several Pis in one command, from PowerShell in this folder. Pis listed together share the event
code and password, and it asks only for the password (and at the end, whether there's another Pi):
```
.\setup_display_pi.ps1 -PiHost display1,display2 -ScoringIp 192.168.6.198 -EventCode ustxcensm2
```
Add `-User <name>` if the Pis' username isn't `ftc`, and `-NoReboot` to skip the reboot. To rename a Pi
in the same command, give one `-PiHost` and `-NewHostname`:
```
.\setup_display_pi.ps1 -PiHost display2 -NewHostname display4 -ScoringIp 192.168.6.198 -EventCode ustxcehcm2
```
After a rename, the setup removes the old name's saved SSH key from this computer, so the next Pi that
answers to that name (e.g. the next freshly imaged one) connects without a warning.

It's safe to run again at any time, for example to change a Pi's event.

## What the setup does on each Pi
Everything that runs on the Pi is in [`pi/`](pi), so you can read exactly what it does.
`setup_display_pi.ps1` copies the folder to `~/ftc-pi-setup` on the Pi with `scp`, starts
[`pi/setup.sh`](pi/setup.sh) there in the background, and shows its output as it runs. If the connection
drops, the setup carries on on the Pi.

`setup.sh` shows the Pi's name and OS, then has one section per step. It uses `sudo`, so the Pi's user
must be allowed to use it (the user made in Raspberry Pi Imager is).
1. Installs Chromium if it's missing.
2. Turns on automatic login to the desktop (so the Pi starts the display without a keyboard) and turns off
   screen blanking.
3. Installs the launcher [`pi/ftc-display.sh`](pi/ftc-display.sh) as `~/ftc-display.sh`, its settings
   `~/ftc-display.conf`, and the desktop autostart entry `~/.config/autostart/ftc-display.desktop`.
4. Gives the Pi its new hostname, if you gave one.
5. Reboots the Pi 10 seconds later (unless `-NoReboot`).

The settings file and the autostart entry are filled in from [`pi/templates/`](pi/templates):
`@URL@`, `@SCORING@` and `@HOME@` are replaced with the display address, the scoring system and the
user's home folder.

On the Pi, `~/ftc-pi-setup/` keeps the scripts, the output of the last run (`setup.log`) and its exit code
(`status`, `0` when it worked). You can run the setup on the Pi itself, too:
```
PW='<password>' bash ~/ftc-pi-setup/setup.sh http://192.168.6.198/event/ustxcensm2/display 192.168.6.198
```

## What the Pi display does every time it boots
- Waits until the scoring system answers, so it never gets stuck on an error page.
- Opens `http://<scoring system>/event/<event code>/display` full screen in Chromium kiosk mode
  (no address bar, tabs or pop-ups).
- Plays the display's sounds without anyone clicking first.
- Reopens the display a couple of seconds after Chromium closes or crashes.
- Skips Chromium's "restore pages?" prompt after a power cut.
- Writes what it's doing to `~/ftc-display.log`.

## Changing the scoring system IP or a Pi's event
Run the setup again with the new IP or event code for each Pi. For example, to move two Pis to a new
scoring system:
```
.\setup_display_pi.ps1 -PiHost display1,display2 -ScoringIp 192.168.6.198 -EventCode ustxcensm2
```
It only updates `~/ftc-display.conf` and the launcher, then reboots the Pi.

## Stopping the kiosk on a Pi
Delete `~/.config/autostart/ftc-display.desktop` on the Pi and reboot it. Running the setup again turns it
back on.

## Checklist
- [ ] Each Pi shows its event's display full screen.
- [ ] It still does after you unplug it and plug it back in.
- [ ] If a Pi starts up while the scoring system is off, it waits on its desktop and shows the display
      once the scoring system is on.

## Troubleshooting
- **A Pi fails to set up**: check it's powered on and on the network, and the hostname and password are
  right.
- **"REMOTE HOST IDENTIFICATION HAS CHANGED"** (or the setup suggests `ssh-keygen -R`): the device answering
  to that name isn't the one this computer connected to before. Either the Pi was re-imaged, or **another
  device is using the same hostname**. Check which before you run `ssh-keygen -R <pi hostname>`: if two Pis
  share a name, turn one off and run the setup on the other with a new hostname instead. (You can also
  rename a Pi on the Pi itself: `sudo raspi-config` → System Options → Hostname.)
- **A Pi shows the desktop but no display**: it waits until the scoring system answers. Check the Pi is on
  the scoring network, and read its log with `ssh ftc@<pi hostname> cat ~/ftc-display.log`. If it keeps
  saying `waiting for <scoring IP>` while the scoring system works on the scoring computer itself,
  **check the firewall on the scoring computer**: if Windows marks its network as **Public**, Windows
  Firewall blocks other devices from FTC Live. Allow port 80 in an administrator PowerShell on the
  scoring computer:
  ```
  New-NetFirewallRule -DisplayName "FTC Live web server (TCP 80)" -Direction Inbound -Protocol TCP -LocalPort 80 -Action Allow -Profile Any
  ```
  The Pis open their displays within a few seconds once they can reach it; nothing needs rerunning.
- **A step failed**: the setup shows the step's output. The full output of the last run is on the Pi in
  `~/ftc-pi-setup/setup.log`, next to `setup.sh`.
- **A hostname doesn't work**: use the Pi's IP address instead (hover over the network icon on its
  desktop to see it).

## Thanks
Thank you to [obs.vens.co](https://obs.vens.co) for the inspiration.

## AI disclaimer
Much of this project, including its code, scripts and this README, was written with the help of an AI
assistant (Claude) and may contain mistakes. Review it and try it out before relying on it at your
event. It comes with no warranty (see LICENSE).
