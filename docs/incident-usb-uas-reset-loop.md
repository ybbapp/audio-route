# Incident: `kernel_task` at ~100% from a USB UASP reset loop

An unrelated incident from the same machine, kept because the debugging path is
reusable. Hardware details are generalized.

## Symptom

The whole Mac felt sluggish. Activity Monitor showed `kernel_task` between 90%
and 110% for minutes at a time — roughly one full CPU core.

Initial suspects did not pan out:

| Suspect | Test | Result |
| --- | --- | --- |
| Thermal throttling | `pmset -g therm`, `powermetrics --samplers thermal` | Pressure `Nominal` |
| Memory pressure | `vm_stat`, `sysctl vm.swapusage` | Tight, but freeing memory did not help |
| OrbStack | Quit it entirely | `kernel_task` stayed high |
| Disk speed | `iostat` | 6–10 MB/s, nowhere near saturated |
| Stale NFS mount | `nfsstat -m` showed `not responding` | Contributed, but not the main cause |

## Root cause

A USB mass-storage device was stuck in a reset loop:

```text
IOUSBMassStorageUASDriver::HandleErrorRecovery()
  -> IOUSBMassStorageUASDriver::ResetDevice()
    -> IOUSBMassStorageDriverNub::ResetDevice()
```

`spindump` showed the kernel thread
`IOConfigThread_'IOUSBMassStorageInterfaceNub'` burning 1.7–1.9 seconds of CPU
per 2-second sample. While it held the USB work loop, other processes blocked
in `IOWorkLoop::closeGate()` waiting for `kernel_task`.

The device negotiated UASP (`bInterfaceProtocol = 98`). Three sibling drives on
the same bridge used BOT (`bInterfaceProtocol = 80`) and stayed stable.

## What did not work

`umount` alone cannot fix this. The reset loop lives in the USB driver layer,
below the filesystem: the volume disappears, then gets remounted, and the loop
continues.

`diskutil eject` initially failed with:

```text
Unmount was dissented by PID 256 (/usr/libexec/syspolicyd)
```

`syspolicyd` was scanning a large installer package on the volume and holding
open file descriptors. `sudo lsof +f -- /Volumes/NAS` identified it.

## What worked

1. Stop containers mounting the volume (avoid writing during teardown).
2. End the dissenting scanner (`syspolicyd` restarts automatically).
3. Force-unmount: `diskutil unmountDisk force /dev/disk4`.
4. Reseat the USB cable so the device re-enumerates and renegotiates UASP.
5. Verify with a short `spindump` that the reset frames are gone.
6. Restart the consumers one at a time and watch `kernel_task`.

After re-enumeration, `SMART status` went from `Not Supported` to `Verified`,
the reset frames disappeared, and load dropped from ~4.5–5 to ~2.0–2.3.

## Reusable check

```sh
sudo spindump -noTarget 3 10 -o /tmp/spindump.out
rg 'IOUSBMassStorageUASDriver|ResetDevice|IOConfigThread_' /tmp/spindump.out
```

A hit means the kernel is still resetting a USB storage device. If there is no
hit but `kernel_task` is still high, look at memory compression and swap, stale
network mounts, and thermal pressure instead.

## Lessons

- `kernel_task` at ~100% is a symptom. Find the kernel thread, not the number.
- `spindump` with `-noTarget` is the cheapest way to attribute kernel CPU.
- Unmounting a filesystem does not reset the device underneath it.
- Check `lsof` before concluding that an unmount is impossible.
- When a peripheral misbehaves, re-enumeration (reseat / different port) is a
  legitimate first experiment.
