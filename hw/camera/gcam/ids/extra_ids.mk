# Extra camera IDs for the Samsung camera provider (reference only).
#
# WHAT THIS IS
# These lines are the exact values LineageOS uses to build its own camera
# provider for this device. They are a Soong configuration, read at BUILD time
# by hardware/samsung/camera (the AOSP replacement provider
# android.hardware.camera.provider-service.samsung). They are NOT read at
# runtime: there is no file, no property and no key in /vendor that carries
# them. The framework only sees the device list the provider returns.
#
# Source, x1s device tree, lineage-23.2:
#   https://github.com/LineageOS/android_device_samsung_x1s/blob/lineage-23.2/device.mk
#     # Camera
#     $(call soong_config_set,samsungCameraVars,extra_ids,52) # ID=52 is telephoto
#
# Other Samsung devices, same variable, for comparison:
#   sm6150  (2019): 50,52   # ID=50 ultrawide, ID=52 depthcam
#   a55x    (2024): 60      # ID=60 is macro
#
# WHAT IT MEANS FOR THIS PORT
# Our ROM keeps the Samsung provider from ArtisanROM (a One UI firmware port)
# and the vivo framework. Neither reads this file. Two real ways exist to add
# ID 52, and both are out of reach of a repack:
#   1. build android.hardware.camera.provider-service.samsung with this value
#      (needs an AOSP source build, not a repack);
#   2. patch the vivo libcameraservice to cast the provider to
#      vendor.samsung.hardware.camera.provider@3.0::ISehCameraProvider and add
#      the IDs (that is what phh's GSI patch does, see 10-camera-ids.prop).
# So this file documents the value; it does not change the ROM by itself.

# Main wide camera: ID 0 on every S20 report. Already in getCameraIdList().
# Nothing to add.

# Ultrawide: already in getCameraIdList() as ID 2 on the reports for this
# family. It is expected to work without extra_ids. Confirm with the probe.

# Telephoto (the 64 MP S5KGW2 module): hidden from AOSP frameworks, ID 52.
# This is the only ID x1s needs.
$(call soong_config_set,samsungCameraVars,extra_ids,52)
