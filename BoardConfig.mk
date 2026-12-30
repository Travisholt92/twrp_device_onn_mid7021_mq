#
# Copyright (C) 2026 The Android Open Source Project
# Copyright (C) 2026 SebaUbuntu's TWRP device tree generator
#
# SPDX-License-Identifier: Apache-2.0
#

DEVICE_PATH := device/onn/mid7021_mq

# For building with minimal manifest
ALLOW_MISSING_DEPENDENCIES := true

# A/B
AB_OTA_UPDATER := true
AB_OTA_PARTITIONS += \
    vbmeta_vendor \
    system \
    system_ext \
    product \
    boot \
    vendor \
    vbmeta_system
BOARD_USES_RECOVERY_AS_BOOT := true
# One boot image for Android and TWRP: do not add twrpfastboot=1, so that init
# follows the bootloader (androidboot.force_normal_boot=1 starts Android).
TW_NO_FASTBOOT_BOOT := true

# Architecture
TARGET_ARCH := arm64
TARGET_ARCH_VARIANT := armv8-a
TARGET_CPU_ABI := arm64-v8a
TARGET_CPU_ABI2 := 
TARGET_CPU_VARIANT := generic
TARGET_CPU_VARIANT_RUNTIME := cortex-a53

TARGET_2ND_ARCH := arm
TARGET_2ND_ARCH_VARIANT := armv7-a-neon
TARGET_2ND_CPU_ABI := armeabi-v7a
TARGET_2ND_CPU_ABI2 := armeabi
TARGET_2ND_CPU_VARIANT := generic
TARGET_2ND_CPU_VARIANT_RUNTIME := cortex-a53
TARGET_SUPPORTS_64_BIT_APPS := true

# These two are for MTK Chipsets only
BOARD_USES_MTK_HARDWARE := true
BOARD_HAS_MTK_HARDWARE := true

# APEX
OVERRIDE_TARGET_FLATTEN_APEX := true

# Bootloader
TARGET_BOOTLOADER_BOARD_NAME := mid7021_mq_32
TARGET_NO_BOOTLOADER := true

# Display
TARGET_SCREEN_DENSITY := 320

# Kernel
BOARD_BOOTIMG_HEADER_VERSION := 2
BOARD_KERNEL_BASE := 0x40078000
BOARD_KERNEL_CMDLINE := bootopt=64S3,32N2,64N2 buildvariant=user androidboot.selinux=permissive printk.devkmsg=on initcall_blacklist=vibrator_driver_init,tscpu_init,tracer_init_tracefs,mt63xx_oc_debug_driver_init,pinctrl_mtk_debug_v2_init clk_ignore_unused log_buf_len=4M cst226se_core.nat_y=600
BOARD_KERNEL_PAGESIZE := 2048
BOARD_RAMDISK_OFFSET := 0x11a88000
BOARD_KERNEL_TAGS_OFFSET := 0x07808000
BOARD_MKBOOTIMG_ARGS += --header_version $(BOARD_BOOTIMG_HEADER_VERSION)
BOARD_MKBOOTIMG_ARGS += --ramdisk_offset $(BOARD_RAMDISK_OFFSET)
BOARD_MKBOOTIMG_ARGS += --tags_offset $(BOARD_KERNEL_TAGS_OFFSET)
BOARD_KERNEL_IMAGE_NAME := Image
BOARD_INCLUDE_DTB_IN_BOOTIMG := true
# Kernel source build — ONE-TIME TEST to check memory constraints.
#TARGET_KERNEL_CONFIG := mid7021_reconstructed_defconfig   # current target per kernel git history (HEAD 4f22ad1d6)
#TARGET_KERNEL_SOURCE := kernel/onn/mid7021_mq
# Use clang (LLVM) — the kernel's build.config.mtk.aarch64 sets LLVM=1, so clang is the intended
# compiler for this 4.19 source. GCC 4.9 prebuilt is the old toolchain. clang r416183b1 (~clang-12) suits 4.19.
# TARGET_KERNEL_CLANG_COMPILE := false

TARGET_FORCE_PREBUILT_KERNEL := true
ifeq ($(TARGET_FORCE_PREBUILT_KERNEL),true)
TARGET_PREBUILT_KERNEL := $(DEVICE_PATH)/prebuilt/kernel
TARGET_PREBUILT_DTB := $(DEVICE_PATH)/prebuilt/dtb.img
BOARD_MKBOOTIMG_ARGS += --dtb $(TARGET_PREBUILT_DTB)
BOARD_INCLUDE_DTB_IN_BOOTIMG := 
endif

# The header also applies to Android, so keep the values of the system's boot
# image. Later arguments win over the ones the build system adds. The 2099
# patch level below must never get in here: Android could then upgrade its
# keys and /data would no longer open with a normal boot image.
BOARD_MKBOOTIMG_ARGS += --os_patch_level 2025-11
BOARD_MKBOOTIMG_ARGS += --cmdline "$(BOARD_KERNEL_CMDLINE)"

# Last step before the ramdisk is packed:
# - /init is the first stage init of the system's boot image
# - without magiskboot TWRP hides its options that install a ramdisk. They
#   would rewrite the boot image of both slots.
BOARD_RECOVERY_IMAGE_PREPARE = \
    rm -f $(TARGET_RECOVERY_ROOT_OUT)/init $(TARGET_RECOVERY_ROOT_OUT)/system/bin/magiskboot \
        $(TARGET_RECOVERY_ROOT_OUT)/ramdisk-files.txt $(TARGET_RECOVERY_ROOT_OUT)/ramdisk-files.sha256sum \
        $(TARGET_RECOVERY_ROOT_OUT)/system/bin/keystore_cli $(TARGET_RECOVERY_ROOT_OUT)/system/bin/keystore_cli_v2 && \
    rm -f $(TARGET_RECOVERY_ROOT_OUT)/vendor/etc/vintf/manifest/android.hardware.boot@*.xml && \
    sed -i 's/^on late-init$$/on property:tee.done=*/' $(TARGET_RECOVERY_ROOT_OUT)/system/etc/init/keystore2.rc && \
    cp $(DEVICE_PATH)/prebuilt/first_stage_init $(TARGET_RECOVERY_ROOT_OUT)/init && \
    chmod 0755 $(TARGET_RECOVERY_ROOT_OUT)/init

# Partitions
BOARD_FLASH_BLOCK_SIZE := 131072 # (BOARD_KERNEL_PAGESIZE * 64)
BOARD_BOOTIMAGE_PARTITION_SIZE := 33554432
BOARD_HAS_LARGE_FILESYSTEM := true
BOARD_SYSTEMIMAGE_PARTITION_TYPE := ext4
BOARD_USERDATAIMAGE_FILE_SYSTEM_TYPE := ext4
BOARD_VENDORIMAGE_FILE_SYSTEM_TYPE := ext4
TARGET_COPY_OUT_VENDOR := vendor
BOARD_SUPER_PARTITION_SIZE := 3301851136
BOARD_SUPER_PARTITION_GROUPS := main_a
BOARD_MAIN_A_PARTITION_LIST := system system_ext product vendor
BOARD_MAIN_A_SIZE := 3299729408

# Platform
TARGET_BOARD_PLATFORM := mt6765

# Recovery
TARGET_RECOVERY_PIXEL_FORMAT := BGRA_8888
TARGET_USERIMAGES_USE_EXT4 := true
TARGET_USERIMAGES_USE_F2FS := true

# Set FSTAB
TARGET_RECOVERY_FSTAB := $(DEVICE_PATH)/twrp.fstab

# Security patch level
VENDOR_SECURITY_PATCH := 2021-08-01

# Hack: prevent anti rollback
PLATFORM_SECURITY_PATCH := 2099-12-31
VENDOR_SECURITY_PATCH := 2099-12-31
PLATFORM_VERSION := 16.1.0

# Crypto
#TW_INCLUDE_CRYPTO := true
#TW_INCLUDE_CRYPTO_FBE := true
#TW_INCLUDE_FBE_METADATA_DECRYPT := true
BOARD_USES_METADATA_PARTITION := true

BOARD_AVB_ENABLE := true
BOARD_AVB_RECOVERY_ALGORITHM := SHA256_RSA4096
BOARD_AVB_RECOVERY_KEY_PATH := external/avb/test/data/testkey_rsa4096.pem
BOARD_AVB_RECOVERY_ROLLBACK_INDEX := 1
BOARD_AVB_RECOVERY_ROLLBACK_INDEX_LOCATION := 1
BOARD_AVB_MAKE_VBMETA_IMAGE_ARGS += --flags 3
BOARD_AVB_VBMETA_SYSTEM := system
BOARD_AVB_VBMETA_SYSTEM_KEY_PATH := external/avb/test/data/testkey_rsa2048.pem
BOARD_AVB_VBMETA_SYSTEM_ALGORITHM := SHA256_RSA2048
BOARD_AVB_VBMETA_SYSTEM_ROLLBACK_INDEX_LOCATION := 1
BOARD_AVB_VBMETA_SYSTEM_ROLLBACK_INDEX := 1

# TWRP Configuration
TW_ROTATION := 270
TW_THEME := portrait_hdpi
TW_EXTRA_LANGUAGES := false
# Size trims to fit the 32MiB boot partition (shave ~2MB compressed off ramdisk)
TW_EXCLUDE_TWRPAPP := true
TW_EXCLUDE_APEX := true
TW_EXCLUDE_BASH := true
TW_EXCLUDE_NANO := true
TW_EXCLUDE_ZIP := true
TW_EXCLUDE_TZDATA := true
TW_EXCLUDE_LIBXML2 := true
TW_NO_FLASH_CURRENT_TWRP := true
# TW_EXCLUDE_ENCRYPTED_BACKUPS := true
TW_SCREEN_BLANK_ON_BOOT := true
TW_INPUT_BLACKLIST := "hbtp_vm"
TW_USE_TOOLBOX := true
TW_OVERRIDE_SYSTEM_PROPS := true
TW_INCLUDE_RESETPROP := true
TW_INCLUDE_LIBRESETPROP := true
#TW_INCLUDE_REPACKTOOLS := true

# The shared TWRP init.recovery.usb.rc writes legacy /sys/class/android_usb/* nodes
# that do not exist on this kernel (USB is configfs-only) -> "Permission denied"
# spam at every sys.usb.config trigger. init.recovery.mt6765.rc already configures
# the configfs gadget (ffs.adb + mtp.gs0) and starts adbd, so exclude the legacy rc.
# bootable/recovery/etc/init.rc's `import /init.recovery.usb.rc` degrades gracefully
# (parser.cpp logs "could not import file" and continues).
TW_EXCLUDE_DEFAULT_USB_INIT := true

# Recovery USB is adb-only. Without this, TWRP starts MTP once /data is decrypted
# and sets sys.usb.config to "mtp,adb". No trigger handles that value here, so the
# gadget stays unbound and adb is lost.
TW_EXCLUDE_MTP := true

# Debug
TWRP_INCLUDE_LOGCAT := true
TARGET_USES_LOGD := true

# Decryption of /data (file based encryption v2 with metadata encryption).
# recovery/root/system/bin/tee_start.sh starts the services it needs.
TW_INCLUDE_CRYPTO := true
TW_INCLUDE_CRYPTO_FBE := true
TW_INCLUDE_FBE_METADATA_DECRYPT := true
TW_USE_FSCRYPT_POLICY := 2
