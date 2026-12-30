#!/system/bin/sh
# Starts the security services (Trustonic TEE, keymaster, gatekeeper) of the
# installed Android, so that TWRP can decrypt /data.
#
# - The programs are copied from the vendor partition into memory. TWRP can
#   still unmount and flash every partition.
# - The storage of the TEE is a copy. Nothing here writes to a partition.
# - keymaster gets the version and patch level of the installed Android. With
#   other values it would ask for a key upgrade.
# - tee.done is always set in the end, also after a failure. TWRP waits for
#   keystore2, which starts only then.
#
# Runs in its own mount namespace (see init.recovery.mt6765.rc).

W=/tmp/tee
MANIFEST=$W/ramdisk/vendor/etc/vintf/manifest.xml
[ -z "$(getprop tee.done)$(getprop tee.failing)" ] || exit 0
# keymaster opens its files relative to /.
cd /
SLOT=$(getprop ro.boot.slot_suffix)
[ -n "$SLOT" ] || SLOT=_a

log() { echo "tee_start: $*" > /dev/kmsg; echo "$*" >> $W/log.txt; }

# TWRP waits for keystore2 without a limit. So release it if this script hangs.
(sleep 45; [ -n "$(getprop tee.done)" ] || setprop tee.done timeout) &

fail() {
    log "failed: $*"
    [ -z "$PIDS" ] || kill $PIDS 2>/dev/null
    if [ -f $MANIFEST ]; then
        # A declared service that does not exist would block keystore2, and with
        # it TWRP. hwservicemanager forgets the manifest only with a restart.
        rm -f $MANIFEST
        setprop tee.failing 1
        setprop ctl.restart hwservicemanager
        sleep 1
    fi
    setprop tee.done failed
    exit 1
}

# wait_for SECONDS COMMAND...
wait_for() {
    n=$(($1 * 5)); shift
    while ! "$@" > /dev/null 2>&1; do
        n=$((n - 1))
        [ $n -gt 0 ] || return 1
        sleep 0.2
    done
}

prop_of() { grep -m 1 "^$2=" "$1" | cut -d = -f 2-; }

registered() { logcat -d -s HidlServiceManagement:I | grep -q "Registered $1"; }

PIDS=
mkdir -p $W/system $W/vendor_a $W/persist $W/storage $W/lib $W/ramdisk \
    $W/vendor/app $W/vendor/bin/hw $W/vendor/lib/hw $W/vendor/lib64/hw
chmod 0700 $W

# Mounts of TWRP and of this script must not affect each other.
mount -o rprivate none / || fail "cannot separate the mounts"
# The ramdisk itself, whatever TWRP has mounted on /vendor.
mount -o bind / $W/ramdisk || fail "cannot bind the ramdisk"

# TWRP itself maps the partitions inside super.
wait_for 20 test -b /dev/block/mapper/vendor$SLOT || fail "no vendor$SLOT"
wait_for 5 test -b /dev/block/mapper/system$SLOT || fail "no system$SLOT"
mount -t ext4 -o ro /dev/block/mapper/vendor$SLOT $W/vendor_a || fail "cannot mount vendor"
mount -t ext4 -o ro /dev/block/mapper/system$SLOT $W/system || fail "cannot mount system"
# TWRP mounts persist too, at any time. So use a copy of the whole partition.
cat /dev/block/by-name/persist > $W/persist.img || fail "cannot read persist"
mount -t ext4 -o loop,ro,noload $W/persist.img $W/persist || fail "cannot mount the copy of persist"

V=$W/vendor_a
KM=bin/hw/android.hardware.keymaster@4.1-service.trustonic
GK=bin/hw/android.hardware.gatekeeper@1.0-service
[ -x $V/$KM ] && [ -x $V/bin/mcDriverDaemon ] || fail "this system has no 64-bit Trustonic services"

RELEASE=$(prop_of $W/system/system/build.prop ro.build.version.release)
PATCH=$(prop_of $W/system/system/build.prop ro.build.version.security_patch)
VPATCH=$(prop_of $V/build.prop ro.vendor.build.security_patch)

cp -a $V/app/mcRegistry $W/vendor/app/
cp -a $V/bin/mcDriverDaemon $W/vendor/bin/
cp -a $V/$KM $V/$GK $W/vendor/bin/hw/
for f in 'android.hardware.keymaster@*.so' 'android.hardware.gatekeeper@1.0.so' 'libkeymaster*.so' \
        libMcClient.so libcppbor_external.so libcppcose_rkp.so libpuresoftkeymasterdevice.so \
        libsoft_attestation_cert.so; do
    cp -a $V/lib64/$f $W/vendor/lib64/
done
# gatekeeper is a 32-bit program and TWRP has no 32-bit libraries.
cp -a $V/lib/hw/*gatekeeper* $W/vendor/lib/hw/
cp -a $V/lib/android.hardware.gatekeeper@1.0.so $V/lib/libMcClient.so $V/lib/libteecl.so $W/vendor/lib/
S=$W/system/system
cp -a $S/bin/bootstrap/linker $S/lib/bootstrap/*.so $W/lib/
for f in ld-android libbase libc++ libcutils libgatekeeper libhardware libhidlbase liblog libutils libvndksupport; do
    cp -a $S/lib/$f.so $W/lib/
done
cp -a $W/persist/mcRegistry/. $W/storage/
umount $W/vendor_a $W/system $W/persist
rm -f $W/persist.img

[ -n "$RELEASE" ] && [ -n "$PATCH" ] && [ -n "$VPATCH" ] || fail "no version in build.prop"
[ -s $W/storage/Store_0.tf ] || fail "no TEE storage"
log "Android $RELEASE, patch $PATCH, vendor patch $VPATCH"
resetprop ro.build.version.release "$RELEASE"
resetprop ro.build.version.security_patch "$PATCH"
resetprop ro.vendor.build.security_patch "$VPATCH"
resetprop ro.hardware.gatekeeper trustonic

mount -o bind $W/vendor /vendor || fail "cannot bind /vendor"
export LD_LIBRARY_PATH=/vendor/lib64:/vendor/lib64/hw:/system/lib64

# hwservicemanager accepts only services that are declared.
mkdir -p $W/ramdisk/vendor/etc/vintf
cp /system/etc/tee/manifest.xml $MANIFEST || fail "cannot write the manifest"

DRIVERS=
for f in /vendor/app/mcRegistry/*.drbin; do DRIVERS="$DRIVERS -r $f"; done
# Never add --sfs-reformat here, it erases the storage of the TEE.
/vendor/bin/mcDriverDaemon --P0 $W/storage --P1 $W/storage $DRIVERS > $W/daemon.txt 2>&1 &
PIDS="$PIDS $!"
sleep 1
/vendor/$KM > $W/keymaster.txt 2>&1 &
PIDS="$PIDS $!"
LD_LIBRARY_PATH=/vendor/lib:/vendor/lib/hw:$W/lib $W/lib/linker /vendor/$GK > $W/gatekeeper.txt 2>&1 &
PIDS="$PIDS $!"

wait_for 15 registered android.hardware.keymaster@4.1::IKeymasterDevice/default || fail "keymaster did not start"
wait_for 5 registered android.hardware.gatekeeper@1.0::IGatekeeper/default || log "gatekeeper did not start"

log "ready"
setprop tee.done 1
# init stops the services when this script ends.
wait
