package android.hardware.biometrics.fingerprint.V2_1;

/**
 * Test-only copy of the HIDL 2.1 RequestStatus enum, as int constants.
 *
 * hidl-gen writes HIDL enums as int constants in Java, and the bridge relies
 * on that. Values are the ones in
 * hardware/interfaces/biometrics/fingerprint/2.1/IBiometricsFingerprint.hal.
 */
public final class RequestStatus {

    public static final int SYS_UNKNOWN = 0;
    public static final int SYS_OK = 1;
    public static final int SYS_EINVAL = 2;
    public static final int SYS_ENOENT = 3;
    public static final int SYS_ETIMEDOUT = 4;
    public static final int SYS_ESVC = 5;
    public static final int SYS_ECANCELED = 6;
    public static final int SYS_ENODEV = 7;
    public static final int SYS_EIO = 8;

    private RequestStatus() {
    }
}
