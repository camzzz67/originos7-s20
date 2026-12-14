package org.originos7.fingerprint;

/**
 * Neutral callback between the Samsung HAL and the vivo side.
 *
 * The core never mentions a vivo type. The generated adapter implements this
 * interface and calls the vivo callback object.
 *
 * All values are ints so the core does not depend on how hidl-gen generated the
 * HIDL enums.
 */
public interface BridgeCallback {

    /** A template was enrolled. remaining is the number of steps left. */
    void onEnrollResult(long deviceId, int fingerId, int groupId, int remaining);

    /** The sensor acquired an image. */
    void onAcquired(long deviceId, int acquiredInfo, int vendorCode);

    /** A finger matched. token is the HardwareAuthToken. */
    void onAuthenticated(long deviceId, int fingerId, int groupId, byte[] token);

    /** The HAL reported an error. */
    void onError(long deviceId, int error, int vendorCode);

    /** A template was removed. */
    void onRemoved(long deviceId, int fingerId, int groupId, int remaining);

    /** A template was listed. */
    void onEnumerate(long deviceId, int fingerId, int groupId, int remaining);
}
