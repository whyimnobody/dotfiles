# Snapper on Asura

Snapper is the same-disk undo. It is not the copy that survives this SSD.
`@` is snapshotted at `/.snapshots` (`@.snapshots`). `@home` is snapshotted
at `/home/.snapshots` (`@home.snapshots`). `/var/log` and the pacman cache
are separate subvolumes and are left out.

`snap-pac` takes a pre/post pair around every pacman transaction, for the
`root` config only. Timeline snapshots run hourly for both configs. Cleanup
keeps 5 hourly, 7 daily, and 4 weekly snapshots, plus 20 numbered pacman
snapshots. A full `pacman -Syu` is not marked important.

`@home` includes Downloads. `~/.cache` and `~/.ollama` are their own
subvolumes, so home snapshots do not keep them. Both can be downloaded
again. The paths and the programs that use them are unchanged.

The boot entry is `rootflags=subvol=@`. `snapper rollback` changes the
default subvolume and does not change the next boot. Restore a file in
place, or copy it out of the snapshot.

## Commands

```sh
snapper -c root list
snapper -c home list
sudo snapper -c home undochange 1..0 /home/seven/Downloads/some-file
```

`1..0` copies that path from snapshot 1 back onto the live subvolume.
The snapshot itself is also a directory:

```sh
ls /home/.snapshots/1/snapshot/seven/Downloads
```

`scripts/snapper.sh` installs the packages, creates the configs, and takes
a baseline snapshot of each. Re-running it leaves an existing config alone
and refreshes the retention limits.
