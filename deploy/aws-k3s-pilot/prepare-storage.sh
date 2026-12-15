#!/usr/bin/env bash
set -eEuo pipefail
trap 'echo "storage preparation failed at line $LINENO" >&2' ERR
volume_id="${1:?Expected EC2 EBS volume ID}"
[[ "$volume_id" =~ ^vol-[0-9a-f]{17}$ ]]
device="/dev/disk/by-id/nvme-Amazon_Elastic_Block_Store_${volume_id//-/}"
[[ -b "$device" ]]
device=$(readlink -f "$device")
[[ "$(lsblk -b -d -n -o SIZE "$device" | tr -d "[:space:]")" == 10737418240 ]]
[[ "$(lsblk -dn -o SERIAL "$device" | tr -d "[:space:]")" == "${volume_id//-/}" ]]
root_device=$(findmnt -n -o SOURCE /)
[[ "$(readlink -f "$device")" != "$root_device" ]]
if lsblk -nr -o TYPE "$device" | grep -qx part; then
  echo 'Unexpected partition table on pilot volume' >&2
  exit 1
fi
if ! blkid -p "$device"; then
  # A verified new EBS disk must be completely signature-free.
  [[ -z "$(wipefs --noheadings --output TYPE "$device")" ]]
  mkfs.xfs "$device"
fi
[[ "$(blkid -s TYPE -o value "$device")" == xfs ]]
uuid=$(blkid -s UUID -o value "$device")
[[ "$uuid" =~ ^[0-9a-f-]+$ ]]
mount_dir=/mnt/flashcard-pilot-db
install -d -m 0755 "$mount_dir"
if ! grep -qE "[[:space:]]$mount_dir[[:space:]]" /etc/fstab; then
  printf 'UUID=%s %s xfs defaults,nofail 0 0\n' "$uuid" "$mount_dir" >> /etc/fstab
  systemctl daemon-reload
fi
if ! mountpoint -q "$mount_dir"; then mount "$mount_dir"; fi
[[ "$(findmnt -n -o UUID --target "$mount_dir")" == "$uuid" ]]
install -d -m 0755 "$mount_dir/pgdata-volume"
findmnt --mountpoint "$mount_dir"
