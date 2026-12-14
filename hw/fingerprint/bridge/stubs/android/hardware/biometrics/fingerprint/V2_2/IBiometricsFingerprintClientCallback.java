package android.hardware.biometrics.fingerprint.V2_2;

/**
 * Test-only copy of the shape of the HIDL 2.2 callback.
 *
 * 2.2 extends 2.1 with onAcquired_2_2(long, int, int). NOT the real class; see
 * ../V2_1/IBiometricsFingerprintClientCallback.java.
 */
public interface IBiometricsFingerprintClientCallback
        extends android.hardware.biometrics.fingerprint.V2_1.IBiometricsFingerprintClientCallback {

    void onAcquired_2_2(long deviceId, int acquiredInfo, int vendorCode)
            throws android.os.RemoteException;

    /** Shape of the hidl-gen Stub for 2.2. */
    abstract class Stub
            extends android.hardware.biometrics.fingerprint.V2_1.IBiometricsFingerprintClientCallback.Stub
            implements IBiometricsFingerprintClientCallback {
    }
}
