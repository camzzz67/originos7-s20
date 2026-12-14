package android.hardware.biometrics.fingerprint.V2_3;

/**
 * Test-only copy of the shape of the HIDL 2.3 fingerprint client.
 *
 * 2.3 adds the under-display helpers: isUdfps, onFingerDown, onFingerUp.
 * NOT the real class; see ../V2_1/IBiometricsFingerprint.java.
 */
public interface IBiometricsFingerprint
        extends android.hardware.biometrics.fingerprint.V2_1.IBiometricsFingerprint {

    static IBiometricsFingerprint getService() throws android.os.RemoteException {
        throw new android.os.RemoteException("stub: no hwservicemanager here");
    }

    boolean isUdfps(int sensorId) throws android.os.RemoteException;

    void onFingerDown(int x, int y, float minor, float major) throws android.os.RemoteException;

    void onFingerUp() throws android.os.RemoteException;
}
