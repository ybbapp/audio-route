# AudioRoute

Keep your Mac's audio on the TV over HDMI, automatically, and go back to the
built-in speaker when the cable is unplugged.

macOS does not do this on its own when a Mac mini has both an HDMI output and a
built-in speaker: after the display sleeps, or after a virtual audio driver such
as eqMac takes the default output, audio silently ends up on the wrong device.
AudioRoute is a small Swift CLI plus LaunchAgent that fixes that.

## What it does

- Switches the default output to HDMI as soon as an HDMI output appears.
- Restores the previous output (or the built-in speaker) when HDMI disappears.
- Debounces hot-plug events for 5 seconds, so a flapping handshake does not
  cause repeated switching.
- Re-checks every 10 seconds while idle, so a virtual driver that quietly grabs
  the default output cannot keep it.
- Never touches the "system sounds" device; only the default output.

## Install

```sh
git clone https://github.com/ybbapp/audio-route.git
cd audio-route
./scripts/install.sh
```

That builds a release binary, installs it to
`~/Library/Application Support/AudioRoute/AudioRoute`, and loads a LaunchAgent
so it runs at login.

Uninstall with `./scripts/uninstall.sh`.

## Usage

```sh
AudioRoute list              # show output devices
AudioRoute status            # show default output and HDMI state
AudioRoute set "Mac mini Speakers"
AudioRoute watch             # run in the foreground (what the agent does)
AudioRoute watch <name|uid>  # use a specific fallback device
```

Environment knobs for `watch`:

| Variable | Default | Meaning |
| --- | --- | --- |
| `SETTLE_SECONDS` | `5` | Debounce window for hot-plug events |
| `SAFETY_SECONDS` | `10` | Idle re-check interval; `0` disables |

## Why UID, not name

Virtual audio drivers rename themselves after their current target: eqMac's
capture device appears as `Speakers (eqMac)` and later as
`TV (eqMac)`. Matching by UID keeps routing stable when names change.

## Build and test

```sh
swift build -c release
swift test
```

Requires macOS 13 or newer. CI runs on `macos-14`.

## Layout

```text
Sources/AudioRouteCore/     CoreAudio wrappers, device model, watcher
Sources/AudioRoute/         CLI entry point
Tests/                      Unit tests for matching and fallback logic
packaging/                  LaunchAgent template
scripts/                    install / uninstall
docs/                       Field notes from a real incident
```

## Notes and limits

- Only the default output is changed. Per-app routing is out of scope.
- If a device disappears while the machine is asleep, the first safety check
  after wake corrects it.
- See `docs/incident-usb-uas-reset-loop.md` for an unrelated but instructive
  case of `kernel_task` saturating a core: it turned out to be a USB mass
  storage reset loop, not audio.

## License

MIT. See [LICENSE](LICENSE).
