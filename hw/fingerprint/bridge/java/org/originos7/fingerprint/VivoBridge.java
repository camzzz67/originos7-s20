package org.originos7.fingerprint;

import android.os.RemoteException;
import android.util.Log;

/**
 * The vivo-shaped fingerprint operations, implemented over the Samsung HIDL 2.3
 * HAL.
 *
 * This class is the whole compatibility layer. It holds no key and no template:
 * the Samsung HAL and the Samsung trustlet keep the trust chain.
 *
 * Status convention: RequestStatus.SYS_OK (1) means success. Any other value is
 * a HIDL RequestStatus value passed through unchanged, so the framework sees the
 * real error.
 */
public final class VivoBridge {

    private static final String TAG = "VivoFpBridge";

    public static final int OK = SamsungHal.SYS_OK;

    private static VivoBridge sInstance;

    private final SamsungHal mHal;

    private VivoBridge(SamsungHal hal) {
        mHal = hal;
    }

    /** Returns the bridge, or null when the Samsung HAL is not available. */
    public static synchronized VivoBridge get() {
        if (sInstance == null) {
            SamsungHal hal = SamsungHal.open();
            if (hal == null) {
                Log.e(TAG, "Samsung fingerprint HAL not available");
                return null;
            }
            sInstance = new VivoBridge(hal);
        }
        return sInstance;
    }

    /** Drops the cached instance. Used after a HAL restart. */
    public static synchronized void reset() {
        sInstance = null;
    }

    // ---------------------------------------------------------------- session

    /** Registers the callback. Returns the HAL device id, or 0 on failure. */
    public long setNotify(BridgeCallback callback) {
        return mHal.setNotify(callback);
    }

    // ------------------------------------------------------------ enrollment

    /** Returns the pre-enroll challenge, or 0 on failure. */
    public long preEnroll() {
        return mHal.preEnroll();
    }

    /**
     * Starts an enrollment.
     *
     * @param hat        the 69-byte HardwareAuthToken from the credential check
     * @param gid        group id, normally the user id
     * @param timeoutSec how long the sensor stays open
     */
    public int enroll(byte[] hat, int gid, int timeoutSec) {
        if (hat == null || hat.length != SamsungHal.HAT_LENGTH) {
            Log.e(TAG, "enroll: hat must be " + SamsungHal.HAT_LENGTH + " bytes, got "
                    + (hat == null ? "null" : String.valueOf(hat.length)));
            return SamsungHal.SYS_EINVAL;
        }
        return mHal.enroll(hat, gid, timeoutSec);
    }

    /** Ends the enrollment session and drops the challenge. */
    public int postEnroll() {
        return mHal.postEnroll();
    }

    // ---------------------------------------------------------- authentication

    /** Starts an authentication for the given operation. */
    public int authenticate(long operationId, int gid) {
        return mHal.authenticate(operationId, gid);
    }

    /** Cancels the current operation. */
    public int cancel() {
        return mHal.cancel();
    }

    // -------------------------------------------------------------- templates

    /** Lists the templates of the active group. Results arrive as callbacks. */
    public int enumerate() {
        return mHal.enumerate();
    }

    /** Removes one template, or all of them when fid is 0. */
    public int remove(int gid, int fid) {
        return mHal.remove(gid, fid);
    }

    /** Selects the group and its storage path. */
    public int setActiveGroup(int gid, String storePath) {
        return mHal.setActiveGroup(gid, storePath);
    }

    /** Changes when the template set changes. */
    public long getAuthenticatorId() {
        return mHal.getAuthenticatorId();
    }

    // ------------------------------------------------------------------ UDFPS

    /**
     * The S20 sensor is in the display, so this is true.
     *
     * The vivo framework may use it to decide whether to draw the fingerprint
     * circle. The Samsung HAL 2.3 answers for itself; this only forwards.
     */
    public boolean isUdfps(int sensorId) {
        return mHal.isUdfps(sensorId);
    }

    /** Forwards a touch inside the sensor area. */
    public void onFingerDown(int x, int y, float minor, float major) {
        mHal.onFingerDown(x, y, minor, major);
    }

    /** Forwards the end of a touch. */
    public void onFingerUp() {
        mHal.onFingerUp();
    }

    // ------------------------------------------------------------------ debug

    /** True when the HAL object is open. */
    public boolean isOpen() {
        return mHal.isOpen();
    }

    /** Last HAL error, for the probe and for dumpsys. */
    public String lastError() {
        return mHal.lastError();
    }

    /** Unused import guard: keeps RemoteException visible to the compiler. */
    static int fromRemote(RemoteException e) {
        Log.e(TAG, "HAL call failed", e);
        return SamsungHal.SYS_EIO;
    }
}
