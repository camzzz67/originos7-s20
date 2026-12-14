package org.originos7.fingerprint;

import android.hardware.biometrics.fingerprint.V2_1.IBiometricsFingerprint;
import android.hardware.biometrics.fingerprint.V2_1.RequestStatus;
import android.hardware.biometrics.fingerprint.V2_2.IBiometricsFingerprintClientCallback;
import android.os.RemoteException;
import android.util.Log;

import java.util.ArrayList;

/**
 * Client for the Samsung fingerprint HAL.
 *
 * The HAL is HIDL 2.3, instance "default", served by
 * /vendor/bin/hw/android.hardware.biometrics.fingerprint@2.3-service.samsung.
 *
 * The 2.1 surface covers every operation the framework needs. The 2.3 surface
 * adds the under-display helpers, which are optional here.
 *
 * Signatures verified against AOSP:
 * services/core/java/com/android/server/biometrics/sensors/fingerprint/hidl/
 * HidlToAidlCallbackConverter.java (Android 16). HIDL enums are int in Java,
 * and the auth token is ArrayList&lt;Byte&gt;.
 */
public final class SamsungHal {

    private static final String TAG = "VivoFpBridge";

    /** Length of a HardwareAuthToken, from the HAL: uint8_t[69]. */
    public static final int HAT_LENGTH = 69;

    /** RequestStatus values, as int. */
    public static final int SYS_OK = RequestStatus.SYS_OK;
    public static final int SYS_EINVAL = RequestStatus.SYS_EINVAL;
    public static final int SYS_EIO = RequestStatus.SYS_EIO;

    private final IBiometricsFingerprint mHal;
    private final android.hardware.biometrics.fingerprint.V2_3.IBiometricsFingerprint mHal23;
    private final Callback mCallback = new Callback();

    private volatile BridgeCallback mClient;
    private volatile long mDeviceId = 0;
    private volatile String mLastError = "";

    private SamsungHal(IBiometricsFingerprint hal21,
            android.hardware.biometrics.fingerprint.V2_3.IBiometricsFingerprint hal23) {
        mHal = hal21;
        mHal23 = hal23;
    }

    /**
     * Opens the HAL. Returns null when no Samsung fingerprint HAL is registered.
     *
     * Tries 2.3 first, then 2.1. Both are the same service; the version only
     * decides which methods exist.
     */
    public static SamsungHal open() {
        android.hardware.biometrics.fingerprint.V2_3.IBiometricsFingerprint hal23 = null;
        IBiometricsFingerprint hal21 = null;
        try {
            hal23 = android.hardware.biometrics.fingerprint.V2_3.IBiometricsFingerprint
                    .getService();
        } catch (Throwable t) {
            Log.w(TAG, "2.3 getService failed", t);
        }
        try {
            hal21 = IBiometricsFingerprint.getService();
        } catch (Throwable t) {
            Log.w(TAG, "2.1 getService failed", t);
        }
        if (hal21 == null && hal23 == null) {
            Log.e(TAG, "no android.hardware.biometrics.fingerprint HAL");
            return null;
        }
        if (hal21 == null) {
            hal21 = hal23;
        }
        Log.i(TAG, "Samsung fingerprint HAL open (2.3=" + (hal23 != null) + ")");
        return new SamsungHal(hal21, hal23);
    }

    public boolean isOpen() {
        return mHal != null;
    }

    public String lastError() {
        return mLastError;
    }

    // ---------------------------------------------------------------- session

    public long setNotify(BridgeCallback client) {
        mClient = client;
        try {
            mDeviceId = mHal.setNotify(mCallback);
            Log.i(TAG, "setNotify deviceId=" + mDeviceId);
            return mDeviceId;
        } catch (RemoteException e) {
            return fail("setNotify", e);
        }
    }

    // ------------------------------------------------------------ enrollment

    public long preEnroll() {
        try {
            return mHal.preEnroll();
        } catch (RemoteException e) {
            fail("preEnroll", e);
            return 0;
        }
    }

    public int enroll(byte[] hat, int gid, int timeoutSec) {
        try {
            return mHal.enroll(hat, gid, timeoutSec);
        } catch (RemoteException e) {
            return fail("enroll", e);
        }
    }

    public int postEnroll() {
        try {
            return mHal.postEnroll();
        } catch (RemoteException e) {
            return fail("postEnroll", e);
        }
    }

    // ---------------------------------------------------------- authentication

    public int authenticate(long operationId, int gid) {
        try {
            return mHal.authenticate(operationId, gid);
        } catch (RemoteException e) {
            return fail("authenticate", e);
        }
    }

    public int cancel() {
        try {
            return mHal.cancel();
        } catch (RemoteException e) {
            return fail("cancel", e);
        }
    }

    // -------------------------------------------------------------- templates

    public int enumerate() {
        try {
            return mHal.enumerate();
        } catch (RemoteException e) {
            return fail("enumerate", e);
        }
    }

    public int remove(int gid, int fid) {
        try {
            return mHal.remove(gid, fid);
        } catch (RemoteException e) {
            return fail("remove", e);
        }
    }

    public int setActiveGroup(int gid, String storePath) {
        try {
            return mHal.setActiveGroup(gid, storePath);
        } catch (RemoteException e) {
            return fail("setActiveGroup", e);
        }
    }

    public long getAuthenticatorId() {
        try {
            return mHal.getAuthenticatorId();
        } catch (RemoteException e) {
            fail("getAuthenticatorId", e);
            return 0;
        }
    }

    // ------------------------------------------------------------------ UDFPS

    public boolean isUdfps(int sensorId) {
        if (mHal23 == null) {
            // The S20 sensor is in the display. Without the 2.3 method, say so.
            return true;
        }
        try {
            return mHal23.isUdfps(sensorId);
        } catch (RemoteException e) {
            fail("isUdfps", e);
            return true;
        }
    }

    public void onFingerDown(int x, int y, float minor, float major) {
        if (mHal23 == null) {
            return;
        }
        try {
            mHal23.onFingerDown(x, y, minor, major);
        } catch (RemoteException e) {
            fail("onFingerDown", e);
        }
    }

    public void onFingerUp() {
        if (mHal23 == null) {
            return;
        }
        try {
            mHal23.onFingerUp();
        } catch (RemoteException e) {
            fail("onFingerUp", e);
        }
    }

    // ------------------------------------------------------------------ error

    private int fail(String what, RemoteException e) {
        mLastError = what + ": " + e.getMessage();
        Log.e(TAG, what + " failed", e);
        return SYS_EIO;
    }

    // --------------------------------------------------------------- callback

    /**
     * Receives the HAL callbacks and forwards them to the vivo side.
     *
     * Extends the 2.2 stub so onAcquired_2_2 is delivered. The 2.1 onAcquired is
     * kept for HALs that still call it.
     */
    private final class Callback extends IBiometricsFingerprintClientCallback.Stub {

        @Override
        public void onEnrollResult(long deviceId, int fingerId, int groupId, int remaining) {
            BridgeCallback c = mClient;
            if (c != null) {
                c.onEnrollResult(deviceId, fingerId, groupId, remaining);
            }
        }

        @Override
        public void onAcquired(long deviceId, int acquiredInfo, int vendorCode) {
            onAcquired_2_2(deviceId, acquiredInfo, vendorCode);
        }

        @Override
        public void onAcquired_2_2(long deviceId, int acquiredInfo, int vendorCode) {
            BridgeCallback c = mClient;
            if (c != null) {
                c.onAcquired(deviceId, acquiredInfo, vendorCode);
            }
        }

        @Override
        public void onAuthenticated(long deviceId, int fingerId, int groupId,
                ArrayList<Byte> token) {
            BridgeCallback c = mClient;
            if (c == null) {
                return;
            }
            byte[] hat = new byte[token.size()];
            for (int i = 0; i < token.size(); i++) {
                hat[i] = token.get(i);
            }
            c.onAuthenticated(deviceId, fingerId, groupId, hat);
        }

        @Override
        public void onError(long deviceId, int error, int vendorCode) {
            BridgeCallback c = mClient;
            if (c != null) {
                c.onError(deviceId, error, vendorCode);
            }
        }

        @Override
        public void onRemoved(long deviceId, int fingerId, int groupId, int remaining) {
            BridgeCallback c = mClient;
            if (c != null) {
                c.onRemoved(deviceId, fingerId, groupId, remaining);
            }
        }

        @Override
        public void onEnumerate(long deviceId, int fingerId, int groupId, int remaining) {
            BridgeCallback c = mClient;
            if (c != null) {
                c.onEnumerate(deviceId, fingerId, groupId, remaining);
            }
        }
    }
}
