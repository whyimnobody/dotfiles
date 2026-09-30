#!/usr/bin/env bash

set -euo pipefail

# Snapshots for the Arch Btrfs layout on Asura.
# Boot pins rootflags=subvol=@, so `snapper rollback` does not change what
# the next boot mounts. Restore files with `snapper undochange` or by copying
# them out of the snapshot. See docs/snapper.md.

root_uuid="23d57cef-1968-4687-8e83-ef654d9dcd29"
mount_opts="compress=zstd:3,ssd,discard=async,space_cache=v2"

if ! pacman -Q snapper >/dev/null 2>&1 || ! pacman -Q snap-pac >/dev/null 2>&1; then
	sudo pacman -S --needed --noconfirm snapper snap-pac
fi

# /.snapshots is the dedicated @.snapshots subvolume from archinstall.
# create-config refuses to run while that mount exists, and it would nest a
# second subvolume inside @. Swap in the dedicated one after create-config.
setup_root_config() {
	if [[ -f /etc/snapper/configs/root ]]; then
		return
	fi

	local source
	source="$(findmnt -n -o SOURCE /.snapshots)"
	[[ "$source" == *@.snapshots* ]] || {
		echo "snapper: /.snapshots is '$source', expected @.snapshots" >&2
		exit 1
	}

	sudo umount /.snapshots
	sudo rmdir /.snapshots
	sudo snapper -c root create-config /
	sudo btrfs subvolume delete /.snapshots
	sudo mkdir /.snapshots
	sudo mount /.snapshots

	source="$(findmnt -n -o SOURCE /.snapshots)"
	[[ "$source" == *@.snapshots* ]] || {
		echo "snapper: /.snapshots remounted as '$source'" >&2
		exit 1
	}
	sudo chmod 750 /.snapshots
}

# Home snapshots live in @home.snapshots, a sibling of @home, so a snapshot
# of @home does not contain its own snapshot history.
setup_home_config() {
	if [[ -f /etc/snapper/configs/home ]]; then
		return
	fi

	local toplevel
	toplevel="$(mktemp -d)"
	mount_toplevel() {
		sudo mount -o "subvolid=5,${mount_opts}" "UUID=${root_uuid}" "$toplevel"
	}
	umount_toplevel() {
		if mountpoint -q "$toplevel"; then
			sudo umount "$toplevel"
		fi
		rmdir "$toplevel"
	}
	trap umount_toplevel RETURN

	mount_toplevel
	if [[ ! -d "${toplevel}/@home.snapshots" ]]; then
		sudo btrfs subvolume create "${toplevel}/@home.snapshots"
	fi
	umount_toplevel
	trap - RETURN

	if ! grep -q 'subvol=/@home.snapshots' /etc/fstab; then
		printf '%s\n' "UUID=${root_uuid}	/home/.snapshots	btrfs     	rw,relatime,${mount_opts},subvol=/@home.snapshots	0 0" |
			sudo tee -a /etc/fstab >/dev/null
	fi

	sudo snapper -c home create-config /home
	sudo btrfs subvolume delete /home/.snapshots
	sudo mkdir /home/.snapshots
	sudo mount /home/.snapshots

	local source
	source="$(findmnt -n -o SOURCE /home/.snapshots)"
	[[ "$source" == *@home.snapshots* ]] || {
		echo "snapper: /home/.snapshots mounted as '$source'" >&2
		exit 1
	}
	sudo chmod 750 /home/.snapshots
}

apply_limits() {
	local config="$1"
	shift
	sudo snapper -c "$config" set-config \
		TIMELINE_CREATE=yes \
		TIMELINE_LIMIT_HOURLY=5 \
		TIMELINE_LIMIT_DAILY=7 \
		TIMELINE_LIMIT_WEEKLY=4 \
		TIMELINE_LIMIT_MONTHLY=0 \
		TIMELINE_LIMIT_YEARLY=0 \
		NUMBER_LIMIT=20 \
		NUMBER_LIMIT_IMPORTANT=10 \
		"$@"
}

# A nested subvolume is outside the parent's snapshot. ~/.cache and the
# Ollama models stay on this disk at the same paths, and @home snapshots
# no longer keep them.
make_subvolume() {
	local dir="$1"
	if sudo btrfs subvolume show "$dir" >/dev/null 2>&1; then
		echo "snapper: $dir is already a subvolume"
		return
	fi

	local mode owner tmp
	mode="$(stat -c %a "$dir")"
	owner="$(stat -c %u:%g "$dir")"
	tmp="${dir}.migrating.$$"
	echo "snapper: copying $dir into a subvolume"
	sudo mv "$dir" "$tmp"
	sudo btrfs subvolume create "$dir"
	sudo chown "$owner" "$dir"
	sudo chmod "$mode" "$dir"
	# 24 means a file vanished during the copy, which is expected while
	# caches are in use. A second pass picks up files created mid-copy.
	local pass status
	for pass in 1 2; do
		set +e
		sudo rsync -aH --numeric-ids --info=stats2 "$tmp"/ "$dir"/
		status=$?
		set -e
		[[ "$status" -eq 0 || "$status" -eq 24 ]] || exit "$status"
	done
	sudo find "$tmp" -mindepth 1 -depth -type d -empty -delete
	if [[ -d "$tmp" ]] && sudo find "$tmp" -mindepth 1 -print -quit | grep -q .; then
		echo "snapper: left busy files in $tmp" >&2
	else
		sudo rm -rf "$tmp"
	fi
}

make_subvolume /home/seven/.cache
make_subvolume /home/seven/.ollama

setup_root_config
setup_home_config
apply_limits root
apply_limits home ALLOW_USERS=seven SYNC_ACL=yes

sudo systemctl enable --now snapper-timeline.timer snapper-cleanup.timer

if ! sudo snapper -c root list | grep -q baseline; then
	sudo snapper -c root create --description baseline
fi
if ! sudo snapper -c home list | grep -q baseline; then
	sudo snapper -c home create --description baseline
fi

echo "==== root ===="
sudo snapper -c root list
echo "==== home ===="
sudo snapper -c home list
