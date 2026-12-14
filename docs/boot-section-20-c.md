
### 20.3 AIDL device V1 against a V4 client: clean fallback

**Answer: the framework falls back to V1, and it does so by design.** Read in
AOSP `frameworks/av` of the Android 17 train:

1. `CameraProviderManager::ProviderInfo::DeviceInfo3::DeviceInfo3` builds the
   version of an AIDL device as **major 1, minor = the AIDL interface version**
   (`CameraProviderManager.cpp`, around line 3071):

   ```cpp
   hardware::hidl_version{
       static_cast<uint16_t>(
           parentProvider->getIPCTransport() == IPCTransport::HIDL ? 3 : 1),
       minorVersion}
   ```

2. `AidlProviderInfo::getDeviceInfo` reads that number from the device itself,
   one call, no guessing (`AidlProviderInfo.cpp`, around line 421):

   ```cpp
   int32_t interfaceVersion = 0;
   status = cameraInterface->getInterfaceVersion(&interfaceVersion);
   ```

3. `CameraProviderManager::findDeviceInfoLocked` accepts any AIDL device whose
   version is between **1.1 and 1000.0** (`CameraProviderManager.cpp`, around
   line 1040):

   ```cpp
   hidl_version minVersion =
           (transport == IPCTransport::HIDL) ? hidl_version{3, 2} : hidl_version{1, 1};
   ```

   A V1 device becomes 1.1, which is exactly the minimum. **It is accepted, not
   refused.**

4. The rest of the framework compares that minor number before it uses a newer
   feature, so a V1 server takes the older path instead of failing. Example in
   the same file: `deviceVersion < CAMERA_DEVICE_API_VERSION_1_3` sends the
   legacy default request (`AidlProviderInfo.cpp`, around lines 874 and 903).

On the provider side, no minimum version check was found: `AidlProviderInfo`
never reads a provider interface version, and every method of `ICameraProvider`
that the framework calls on this path belongs to V1.

AIDL itself does not negotiate downward at call time: the client asks the server
for its version once, then avoids the methods the server does not have. A call to
a method added after V1 returns `UNKNOWN_TRANSACTION`, which is why the guards in
point 4 exist.

**What this does not settle.** The vivo `cameraserver` is not AOSP's binary: it
is vivo's build of the same tree, patched (section 19.1). If vivo raised the
minimum, or added an unguarded call, the result is an error at device creation,
not a silent downgrade. The line to look for in `logcat` is the AIDL version in
the provider dump: `dumpsys media.camera` prints it next to each device. Until
that line is read, the verdict is "AOSP falls back cleanly", not "this phone
falls back cleanly".
