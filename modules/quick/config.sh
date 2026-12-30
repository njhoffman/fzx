#!/usr/bin/env bash
# quick defaults: one-off lists defined here instead of a module directory of their own. Add your own in
# ~/.config/fzx/config.sh or ~/.config/fzx/modules/quick/config.sh; remove a shipped one with
# `unset 'FZX_QUICK[name]'`. Each list is a mode, quick:NAME (fzx quick:path), with its menu entry.
#   FZX_QUICK[NAME]               its description (the menu entry and f1); the list exists when this is set
#   FZX_QUICK_SOURCE[NAME]        the command printing the rows, run with bash in the current directory (required)
#   FZX_QUICK_PREVIEW[NAME]       the preview command
#   FZX_QUICK_RUN[NAME]           what alt-enter runs, once per selected row, on the terminal
#   FZX_QUICK_ACCEPT[NAME]        the field enter prints (fzf's --accept-nth: 1, 2..3); default the whole row
#   FZX_QUICK_ID[NAME]            the fields unique to a row, keeping the cursor on it (2,4); default ACCEPT
#   FZX_QUICK_DELIM[NAME]         the field separator: "tab", else fzf's whitespace fields
#   FZX_QUICK_HEADER_LINES[NAME]  rows at the top kept as a column header (a tool's own heading)
#   FZX_QUICK_NEEDS[NAME]         commands that must be installed for the list to be offered
# In PREVIEW and RUN, {} is the whole row and {N} its Nth field ({-1}: the last), passed to the command as
# arguments, so nothing in a row is evaluated; a placeholder may stand bare, or inside "..." or '...'. \{ is a
# literal brace (a regex's [0-9]\{2}); braces that are no placeholder ({print}, ${x}) stay as written.

# shellcheck disable=SC2034,SC2016  # read by lib/ and the module; the commands are kept unexpanded
declare -gA FZX_COLORS FZX_QUICK FZX_QUICK_SOURCE FZX_QUICK_PREVIEW FZX_QUICK_RUN FZX_QUICK_ACCEPT FZX_QUICK_DELIM \
  FZX_QUICK_HEADER_LINES FZX_QUICK_NEEDS FZX_QUICK_ID

# prompt icon (Nerd Font); FZX_ICON="" keeps fzf's own prompt
FZX_ICON="󱐋"
FZX_COLORS[quick_icon]="38;5;179"

# the directories in $PATH, in order, with how many commands each holds; enter prints the directory
FZX_QUICK[path]='the directories in $PATH, in order, with how many commands each holds'
FZX_QUICK_SOURCE[path]='IFS=: read -ra ds <<< "$PATH"; for d in "${ds[@]}"; do
  n="$(find -L "$d" -maxdepth 1 -type f -executable 2> /dev/null | wc -l)"
  printf "%s\t%5d command%s%s\n" "$d" "$n" "$( ((n == 1)) || echo s)" "$([[ -d "$d" ]] || echo ", missing")"; done'
FZX_QUICK_PREVIEW[path]='ls -C --color=always -w "${FZF_PREVIEW_COLUMNS:-80}" -- {1} 2> /dev/null'
FZX_QUICK_ACCEPT[path]=1
FZX_QUICK_DELIM[path]=tab

# mounted filesystems, snap's squashfs images and tmpfs left out; enter prints the mount point
FZX_QUICK[mounts]='mounted filesystems: where, from what, type, size and use'
# raw output (a blank in a path is \x20) aligned by column, so each field is one word; the preview decodes it
FZX_QUICK_SOURCE[mounts]='findmnt --real -r -t nosquashfs,notmpfs,nodevtmpfs -o TARGET,SOURCE,FSTYPE,SIZE,USE% | column -t'
FZX_QUICK_PREVIEW[mounts]='t=$(printf %b {1}); findmnt -o TARGET,SOURCE,FSTYPE,OPTIONS -T "$t"; echo
  df -h --output=size,used,avail,pcent,itotal,iused -- "$t"'
FZX_QUICK_ACCEPT[mounts]=1
FZX_QUICK_HEADER_LINES[mounts]=1
FZX_QUICK_NEEDS[mounts]='findmnt column'

# block devices and partitions (loop devices left out); enter prints the device
FZX_QUICK[disks]='block devices and partitions: size, type, filesystem, mount point, model'
FZX_QUICK_SOURCE[disks]='lsblk -lp -e 7 -o NAME,SIZE,TYPE,FSTYPE,MOUNTPOINT,MODEL'
FZX_QUICK_PREVIEW[disks]='lsblk -p -o NAME,SIZE,FSTYPE,FSVER,LABEL,UUID,MOUNTPOINTS -- {1}; echo
  udevadm info --query=property --name={1} 2> /dev/null | grep -E "^ID_(VENDOR|MODEL|SERIAL_SHORT|BUS|PART_TABLE_TYPE)="'
FZX_QUICK_ACCEPT[disks]=1
FZX_QUICK_HEADER_LINES[disks]=1
FZX_QUICK_NEEDS[disks]=lsblk

# USB devices; the preview is the device's descriptors (some fields only as root); enter prints vendor:product
FZX_QUICK[usb]='USB devices: bus, device, vendor:product and name'
FZX_QUICK_SOURCE[usb]='lsusb | sort'
FZX_QUICK_PREVIEW[usb]='d={4}; lsusb -v -s {2}:${d%:} 2> /dev/null | grep -E "^ *(idVendor|idProduct|bcdUSB|iManufacturer|iProduct|iSerial|bMaxPower|bInterfaceClass) " | sed "s/^ *//"'
FZX_QUICK_ACCEPT[usb]=6
# vendor:product is the same for alike devices (two root hubs): bus and device name one
FZX_QUICK_ID[usb]=2,4
FZX_QUICK_NEEDS[usb]=lsusb

# lists are read again on every open: what they show changes (mounts, devices)
FZX_PERSIST=none

FZX_PREVIEW_LAYOUTS=("0:down,50%,border-top" "120:right,50%")

# the menu group this module is listed under (menu mode groups)
FZX_MENU_GROUP=system
