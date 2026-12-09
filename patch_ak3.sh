#!/bin/bash
# Write the AnyKernel3 install script for light (MT6833, A/B, Image.gz only).
# usage: patch_ak3.sh /path/to/anykernel.sh
set -e
f="$1"
cat > "$f" <<'AKEOF'
### AnyKernel3 Ramdisk Mod Script
## osm0sis @ xda-developers

### AnyKernel setup
# global properties
properties() { '
kernel.string=Xiaomi_Kernel_light
do.devicecheck=1
do.modules=0
do.systemless=1
do.cleanup=1
do.cleanuponabort=0
device.name1=light
supported.versions=
supported.patchlevels=
supported.vendorpatchlevels=
'; } # end properties


### AnyKernel install
# boot shell variables
BLOCK=boot;
IS_SLOT_DEVICE=auto;
RAMDISK_COMPRESSION=auto;
PATCH_VBMETA_FLAG=auto;
NO_BLOCK_DISPLAY=1;

# import functions/variables and setup patching - see for reference (DO NOT REMOVE)
. tools/ak3-core.sh;

# Select the kernel matching the installed ROM
userflavor="$(file_getprop /system/build.prop "ro.build.flavor")";
case "$userflavor" in
    missi*|qssi*) os="miui"; os_string="MIUI/HyperOS ROM";;
    *) os="aosp"; os_string="AOSP ROM";;
esac;
ui_print "  -> $os_string is detected!";

if [ ! -f $AKHOME/kernels/$os/Image.gz ]; then
    other="$(ls $AKHOME/kernels 2>/dev/null | head -n1)";
    if [ -n "$other" ] && [ -f $AKHOME/kernels/$other/Image.gz ]; then
        ui_print "  -> Warning: this zip was built for $other, flashing it anyway";
        os="$other";
    else
        abort "  -> No kernel image found in this zip! Aborting...";
    fi;
fi;
mv $AKHOME/kernels/$os/Image.gz $AKHOME/Image.gz;

# boot install
dump_boot; # unpack boot image, keep the existing ramdisk (Magisk etc.)

write_boot; # repack with the new Image.gz and flash
## end boot install
AKEOF
echo "patched ok"
