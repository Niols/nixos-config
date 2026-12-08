# ZFS

A lot of ZFS-related Disko options only ever have an impact during initial
installation, and changing them later will have no effect. We still set them in
our configuration for documentation purposes, but one needs to also apply the
change manually to ZFS. This document describes how to apply modifications to an
existing ZFS. It is not meant as a ZFS cheatsheet but really as a ZFS+disko
cheatsheet.

## Test the quality of a disk

```console
# smartctl -A /dev/disk/by-id/<disk id>
[...]
Vendor Specific SMART Attributes with Thresholds:
ID# ATTRIBUTE_NAME          FLAG     VALUE WORST THRESH TYPE      UPDATED  WHEN_FAILED RAW_VALUE
  1 Raw_Read_Error_Rate     0x000b   100   100   050    Pre-fail  Always       -       0
  2 Throughput_Performance  0x0005   100   100   050    Pre-fail  Offline      -       0
  3 Spin_Up_Time            0x0027   100   100   001    Pre-fail  Always       -       3410
  4 Start_Stop_Count        0x0032   100   100   000    Old_age   Always       -       15
  5 Reallocated_Sector_Ct   0x0033   100   100   050    Pre-fail  Always       -       0
  7 Seek_Error_Rate         0x000b   100   100   050    Pre-fail  Always       -       0
  8 Seek_Time_Performance   0x0005   100   100   050    Pre-fail  Offline      -       0
  9 Power_On_Hours          0x0032   092   092   000    Old_age   Always       -       3405
 10 Spin_Retry_Count        0x0033   100   100   030    Pre-fail  Always       -       0
 12 Power_Cycle_Count       0x0032   100   100   000    Old_age   Always       -       15
191 G-Sense_Error_Rate      0x0032   100   100   000    Old_age   Always       -       0
192 Power-Off_Retract_Count 0x0032   100   100   000    Old_age   Always       -       11
193 Load_Cycle_Count        0x0032   100   100   000    Old_age   Always       -       70
194 Temperature_Celsius     0x0022   100   100   000    Old_age   Always       -       27 (Min/Max 16/41)
196 Reallocated_Event_Count 0x0032   100   100   000    Old_age   Always       -       0
197 Current_Pending_Sector  0x0032   100   100   000    Old_age   Always       -       0
198 Offline_Uncorrectable   0x0030   100   100   000    Old_age   Offline      -       0
199 UDMA_CRC_Error_Count    0x0032   200   253   000    Old_age   Always       -       0
220 Disk_Shift              0x0002   100   100   000    Old_age   Always       -       0
222 Loaded_Hours            0x0032   092   092   000    Old_age   Always       -       3364
223 Load_Retry_Count        0x0032   100   100   000    Old_age   Always       -       0
224 Load_Friction           0x0022   100   100   000    Old_age   Always       -       0
226 Load-in_Time            0x0026   100   100   000    Old_age   Always       -       556
240 Head_Flying_Hours       0x0001   100   100   001    Pre-fail  Offline      -       0
```

Start a long test:

```console
# smartctl -t long /dev/disk/by-id/<disk id>
[...]
Testing has begun.
Please wait 243 minutes for test to complete.
Test will complete after Tue Dec  8 16:08:57 2026 UTC
[...]
```

check progress with

```console
# smartctl -c /dev/disk/by-id/ata-TOSHIBA_MG04ACA200E_90IVK4QXFJSA
[...]
Self-test execution status:      ( 249) Self-test routine in progress...
                                        90% of test remaining.
[...]
```

then check the result with

```console
# smartctl -H /dev/disk/by-id/<disk id>
[...]
SMART overall-health self-assessment test result: PASSED

# smartctl -l selftest /dev/disk/by-id/<disk id>
[...]
Num  Test_Description    Status                  Remaining  LifeTime(hours)  LBA_of_first_error
# 1  Extended offline    Completed without error       00%      3409         -

# smartctl -A /dev/disk/by-id/<disk id>
[...]

# smartctl -l error /dev/disk/by-id/<disk id>
[...]
No Errors Logged
```

## Format a disk how disko would do it

Add it to the configuration and push the configuration to some branch, then run `disko --dry-run`. For instance:

```console
# disko --dry-run --mode format,mount --flake github:niols/nixos-config/<branch>#anastasia
disko version 1.13.0
/nix/store/<hash>-disko-format-mount/bin/disko-format-mount
```

This outputs a path to the script that disko would run. Reading it shows
the exact commands that disko would run for each disk, which one can then
run themselves. As of November 2026, this looks like:

```console
# blkid "/dev/disk/by-id/<disk id>"
/dev/disk/by-id/<disk id>: PTUUID="<uuid>" PTTYPE="gpt"

# sgdisk --clear "/dev/disk/by-id/<disk id>"
The operation has completed successfully.

# sgdisk --align-end --new=1:0:-0 --partition-guid="1:R" --change-name="1:<some name>" --typecode=1:8300 --attributes=1:=:0 "/dev/disk/by-id/<disk id>"
The operation has completed successfully.

# partprobe "/dev/disk/by-id/<disk id>"

# udevadm trigger --subsystem-match=block

# udevadm settle --timeout 120
```

`sgdisk` comes from `gptfdisk` and `partprobe` from (among others) `busybox`.

Then proceed to attaching the new disks to their ZFS pool (see below).

## Add or remove a dataset to/from an existing pool

```console
# zfs create -o mountpoint=legacy <pool>/<dataset>
# zfs destroy <pool>/<dataset>
```

Then redeploy the machine to actually make the directory. This does not contain
the actual mountpoint, because that is only for the mounting systemd unit, not
for ZFS.

## Replace a disk in an existing pool:

```console
# zpool replace <zpool> <vdev> /dev/disk/by-id/<disk id>-part1
```

where:

- `zpool` is the name of the pool, eg. `important`
- `vdev` is an existing device in the pool to resilver from, typically an
  already-plugged-in, healthy disk
- Mind the `-part1`. Without it, we give the whole disk to ZFS, which will then
  reformat it in its own way, which would disalign reality and disko.

The replace command returns immediately (~15s) but the resilver happens in the
background and can take hours. Check with `zpool status <zpool>`. For
instance:

```console
# zpool status <zpool>
  pool: <zpool>
 state: ONLINE
status: One or more devices is currently being resilvered.  The pool will
        continue to function, possibly in a degraded state.
action: Wait for the resilver to complete.
  scan: resilver in progress since Tue Dec  8 16:26:42 2026
        796G / 5.12T scanned at 5.17G/s, 27.7G / 5.12T issued at 184M/s
        9.24G resilvered, 0.53% done, 08:02:28 to go
config:

        NAME                 STATE     READ WRITE CKSUM
        <zpool>              ONLINE       0     0     0
          raidz1-0           ONLINE       0     0     0
            <disk A>         ONLINE       0     0     0
            <disk B>         ONLINE       0     0     0
            replacing-2      ONLINE       0     0     0
              <disk C>       ONLINE       0     0     0
              <disk D>       ONLINE       0     0     0  (resilvering)

errors: No known data errors
```

## Add a disk to an existing pool:

```console
# zpool attach <zpool> <vdev> /dev/disk/by-id/<disk id>-part1
```

The attach command returns immediately (~15s) but the resilver happens in the
background and can take hours. Check with `zpool status <zpool>`. For
instance:

```console
# zpool status <zpool>
  pool: <zpool>
 state: DEGRADED
status: One or more devices is currently being resilvered.  The pool will
        continue to function, possibly in a degraded state.
action: Wait for the resilver to complete.
  scan: resilver in progress since Fri Nov 13 10:30:03 2026
        418G / 580G scanned at 17.4G/s, 1.58G / 580G issued at 67.4M/s
        1.56G resilvered, 0.27% done, 02:26:34 to go
config:

        NAME                 STATE     READ WRITE CKSUM
        <zpool>              DEGRADED     0     0     0
          mirror-0           DEGRADED     0     0     0
            <disk A>         ONLINE       0     0     0
            <disk B>         UNAVAIL      0     0     0  was /dev/disk/by-id/...
            <disk C>         ONLINE       0     0     0  (resilvering)

errors: No known data errors
```

Alternatively, `-w` can be passed to make the `attach` command wait until
resilvering is finished.

## Remove a disk from an existing pool

```console
# zpool detach <zpool> <disk id>
```

If the disk is being replaced, it is preferable to wait until the resilvering of
the new disk is done before detaching this one; otherwise, the pool will
consider itself healthy (even with just one disk!) even though we are in an
unsafe situation.
