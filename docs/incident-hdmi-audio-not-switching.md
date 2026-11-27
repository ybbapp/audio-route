# Incident: HDMI audio silently stopped being selected

Field notes from the session that produced this tool. Hardware details are
generalized; no serial numbers or network addresses are included.

## Symptom

Mac mini (Apple silicon, 16 GB) with a TV on HDMI and eqMac installed.
Audio was playing on the built-in speaker although the TV was connected.

At first the complaint looked like "the Mac is slow": `kernel_task` sat at
90–110% and the machine felt sluggish. That turned out to be a separate problem
(see `incident-usb-uas-reset-loop.md`). This document covers the audio part.

## First findings

`system_profiler SPAudioDataType` showed three outputs:

| Device | Transport | Notes |
| --- | --- | --- |
| TV | HDMI | 8 channels, present |
| Built-in speaker | Built-in | 2 channels |
| Speaker (eqMac) | USB | virtual capture device, default |

The key detail: eqMac exposes a virtual device and **renames it after its
current target**. When eqMac follows the TV, the virtual device is called
`TV (eqMac)`; when it follows the speaker, `Speaker (eqMac)`. Matching devices
by name is therefore unreliable — UID matching is required
(`EQMOutputCapture` stays constant).

Two CoreAudio properties matter and they are different:

```text
DefaultOutputDevice        -> the app/audio routing default
DefaultSystemOutputDevice  -> the system alert sounds default
```

eqMac takes over the first one. Changing only the second one does not move
music playback, which is why an early attempt looked like it "worked" but
changed nothing audible.

## Why a one-shot switch is not enough

Switching the default output to HDMI works, but eqMac reclaims the default
within roughly a second: it sees "a physical device became default" and
re-publishes its virtual device as the default again. A naive `set` command
fights it forever.

The working model is:

1. Set the physical default output to HDMI.
2. Let eqMac follow that physical output.
3. Never treat "eqMac is default" as an error while its target is HDMI.

## Root cause of the specific "stuck on speaker" case

The watcher only reacted to HDMI **hot-plug transitions**. HDMI had been
connected continuously since 16:39, so no transition fired. At 22:57 eqMac's
preferences were rewritten and it pointed back at the built-in speaker; the
default output followed, and nothing corrected it.

Evidence:

- `audio-route.log` showed the last switch at 16:39 and nothing after.
- `ioreg` reported `HDMI_HPD = Yes` the whole time.
- eqMac's `com.bitgapp.eqmac.plist` had a modification time of 22:57, with
  `doAutoSelect = false` for both the speaker and the TV.
- A manual `set` to HDMI held for at least 6 seconds and did not get stolen,
  proving the switch path itself was fine.

## Fix in this tool

- Debounce hot-plug events (5 s) so a flapping handshake does not cause churn.
- Re-check every 10 s while idle and re-apply HDMI if it is connected but no
  longer the default.
- Remember the pre-HDMI output by UID and restore it on unplug.
- Skip the built-in fallback when the current default is already a virtual
  device that is following the built-in speaker, to avoid pointless writes.

## Debugging recipes

List outputs with transport and channel count:

```sh
AudioRoute list
```

Confirm the two different "default" properties:

```sh
osascript -e 'get volume settings'
# or use a tiny Swift/CoreAudio probe
```

Find who is holding a device or file (useful when unmounting fails):

```sh
sudo lsof +f -- /Volumes/SomeVolume
```

Check the watcher's own view:

```sh
tail -f ~/Library/Logs/audio-route.log
```

## Lessons

- Name-based device matching breaks with virtual drivers. Use UIDs.
- "The default output" and "the system sound output" are different knobs.
- Event-driven code needs a low-frequency reconciliation loop, otherwise any
  third party that silently changes state wins permanently.
- Do not fight a virtual driver for the default device. Drive the physical
  device it follows.
