package org.mavlink.qgroundcontrol;

import android.app.Notification;
import android.app.NotificationChannel;
import android.app.NotificationManager;
import android.app.Service;
import android.content.Context;
import android.content.Intent;
import android.content.pm.ServiceInfo;
import android.hardware.display.DisplayManager;
import android.hardware.display.VirtualDisplay;
import android.media.MediaCodec;
import android.media.MediaCodecInfo;
import android.media.MediaFormat;
import android.media.projection.MediaProjection;
import android.media.projection.MediaProjectionManager;
import android.os.Build;
import android.os.Handler;
import android.os.IBinder;
import android.os.Looper;
import android.util.DisplayMetrics;
import android.util.Log;
import android.view.Surface;
import android.view.WindowManager;

import java.io.ByteArrayOutputStream;
import java.nio.ByteBuffer;

public class QGCScreenCaptureService extends Service {
    public static final String ACTION_START = "arditi.sentinela.qgroundcontrol.SCREEN_START";
    public static final String ACTION_STOP = "arditi.sentinela.qgroundcontrol.SCREEN_STOP";
    public static final String EXTRA_RESULT_CODE = "resultCode";
    public static final String EXTRA_RESULT_DATA = "resultData";

    private static final String TAG = "QGCScreenCapture";
    private static final String CHANNEL_ID = "qgc_screen_stream";
    private static final int NOTIFICATION_ID = 0xA1B3;

    private static native void nativeScreenFrame(byte[] data, boolean keyFrame);
    private static native void nativeScreenCaptureStopped(String reason);

    private MediaProjection projection;
    private VirtualDisplay display;
    private MediaCodec encoder;
    private Surface inputSurface;
    private QGCScreenRenderer renderer;
    private Thread drainThread;
    private volatile boolean running;
    private volatile boolean stopping;
    private byte[] codecConfig;

    public static void reportStopped(String reason) {
        nativeScreenCaptureStopped(reason);
    }

    @Override
    public IBinder onBind(Intent intent) {
        return null;
    }

    @Override
    public int onStartCommand(Intent intent, int flags, int startId) {
        if (intent == null || ACTION_STOP.equals(intent.getAction())) {
            stopSelf();
            return START_NOT_STICKY;
        }
        if (!ACTION_START.equals(intent.getAction())) return START_NOT_STICKY;
        try {
            startNotification();
            int resultCode = intent.getIntExtra(EXTRA_RESULT_CODE, 0);
            Intent resultData = intent.getParcelableExtra(EXTRA_RESULT_DATA);
            if (resultCode == 0 || resultData == null) throw new IllegalStateException("Screen capture permission missing");
            startCapture(resultCode, resultData);
        } catch (Exception error) {
            Log.e(TAG, "Screen capture start failed", error);
            QGCActivity.onScreenCaptureStopped("Screen capture could not start");
            stopSelf();
        }
        return START_NOT_STICKY;
    }

    private void startNotification() {
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
            NotificationChannel channel = new NotificationChannel(CHANNEL_ID, "QGC screen stream",
                    NotificationManager.IMPORTANCE_LOW);
            NotificationManager manager = (NotificationManager) getSystemService(NOTIFICATION_SERVICE);
            if (manager != null) manager.createNotificationChannel(channel);
        }
        Notification.Builder builder = Build.VERSION.SDK_INT >= Build.VERSION_CODES.O
                ? new Notification.Builder(this, CHANNEL_ID) : new Notification.Builder(this);
        Notification notification = builder.setContentTitle("QGroundControl")
                .setContentText("Screen sharing active")
                .setSmallIcon(android.R.drawable.presence_video_online)
                .setOngoing(true).build();
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.Q) {
            startForeground(NOTIFICATION_ID, notification,
                    ServiceInfo.FOREGROUND_SERVICE_TYPE_MEDIA_PROJECTION);
        } else startForeground(NOTIFICATION_ID, notification);
    }

    private void startCapture(int resultCode, Intent resultData) throws Exception {
        if (projection != null || encoder != null || renderer != null) stopCapture();
        stopping = false;
        MediaProjectionManager manager = (MediaProjectionManager) getSystemService(Context.MEDIA_PROJECTION_SERVICE);
        if (manager == null) throw new IllegalStateException("Media projection unavailable");
        projection = manager.getMediaProjection(resultCode, resultData);
        if (projection == null) throw new IllegalStateException("Screen capture permission rejected");
        MediaProjection currentProjection = projection;
        projection.registerCallback(new MediaProjection.Callback() {
            @Override
            public void onStop() {
                if (!stopping && projection == currentProjection) {
                    QGCActivity.onScreenCaptureStopped("Screen capture stopped");
                    stopSelf();
                }
            }
        }, new Handler(Looper.getMainLooper()));

        DisplayMetrics metrics = new DisplayMetrics();
        WindowManager windows = (WindowManager) getSystemService(WINDOW_SERVICE);
        if (windows == null) throw new IllegalStateException("Display unavailable");
        windows.getDefaultDisplay().getRealMetrics(metrics);
        int width = metrics.widthPixels;
        int height = metrics.heightPixels;
        if (width < 1 || height < 1) throw new IllegalStateException("Display size unavailable");
        float scale = Math.min(1f, Math.min(1280f / width, 720f / height));
        width = Math.max(16, Math.round(width * scale / 16f) * 16);
        height = Math.max(16, Math.round(height * scale / 16f) * 16);

        MediaFormat format = MediaFormat.createVideoFormat(MediaFormat.MIMETYPE_VIDEO_AVC, width, height);
        format.setInteger(MediaFormat.KEY_COLOR_FORMAT, MediaCodecInfo.CodecCapabilities.COLOR_FormatSurface);
        format.setInteger(MediaFormat.KEY_BIT_RATE, 2500000);
        format.setInteger(MediaFormat.KEY_FRAME_RATE, 15);
        format.setInteger(MediaFormat.KEY_I_FRAME_INTERVAL, 1);
        format.setInteger(MediaFormat.KEY_PROFILE, MediaCodecInfo.CodecProfileLevel.AVCProfileConstrainedBaseline);
        encoder = MediaCodec.createEncoderByType(MediaFormat.MIMETYPE_VIDEO_AVC);
        encoder.configure(format, null, null, MediaCodec.CONFIGURE_FLAG_ENCODE);
        inputSurface = encoder.createInputSurface();
        encoder.start();
        running = true;
        renderer = new QGCScreenRenderer(inputSurface, width, height, () -> {
            if (running && !stopping) {
                QGCActivity.onScreenCaptureStopped("Screen renderer stopped");
                stopSelf();
            }
        });
        renderer.start();
        display = projection.createVirtualDisplay("QGC screen stream", width, height,
                metrics.densityDpi, DisplayManager.VIRTUAL_DISPLAY_FLAG_AUTO_MIRROR,
                renderer.captureSurface(), null, null);
        if (display == null) throw new IllegalStateException("Virtual display unavailable");
        drainThread = new Thread(this::drainEncoder, "QGCScreenEncoder");
        drainThread.start();
    }

    private void drainEncoder() {
        MediaCodec.BufferInfo info = new MediaCodec.BufferInfo();
        try {
            while (running) {
                int index = encoder.dequeueOutputBuffer(info, 10000);
                if (index == MediaCodec.INFO_OUTPUT_FORMAT_CHANGED) {
                    MediaFormat format = encoder.getOutputFormat();
                    ByteArrayOutputStream config = new ByteArrayOutputStream();
                    appendFormatBuffer(config, format, "csd-0");
                    appendFormatBuffer(config, format, "csd-1");
                    codecConfig = config.toByteArray();
                } else if (index >= 0) {
                    ByteBuffer output = encoder.getOutputBuffer(index);
                    if (output != null && info.size > 0) {
                        output.position(info.offset);
                        output.limit(info.offset + info.size);
                        byte[] encoded = new byte[info.size];
                        output.get(encoded);
                        byte[] annexB = toAnnexB(encoded);
                        if (annexB != null) {
                            boolean config = (info.flags & MediaCodec.BUFFER_FLAG_CODEC_CONFIG) != 0;
                            boolean key = (info.flags & MediaCodec.BUFFER_FLAG_KEY_FRAME) != 0;
                            if (config) codecConfig = annexB;
                            else if (key && codecConfig != null && codecConfig.length > 0) {
                                nativeScreenFrame(codecConfig, true);
                                nativeScreenFrame(annexB, true);
                            } else if (!config) {
                                nativeScreenFrame(annexB, key);
                            }
                        }
                    }
                    encoder.releaseOutputBuffer(index, false);
                }
            }
        } catch (Exception error) {
            if (running) {
                Log.e(TAG, "Screen encoder stopped", error);
                QGCActivity.onScreenCaptureStopped("Screen encoder stopped");
                stopSelf();
            }
        }
    }

    private static void appendFormatBuffer(ByteArrayOutputStream output, MediaFormat format, String key) {
        ByteBuffer buffer = format.getByteBuffer(key);
        if (buffer == null) return;
        byte[] bytes = new byte[buffer.remaining()];
        buffer.get(bytes);
        byte[] annexB = toAnnexB(bytes);
        if (annexB != null) output.write(annexB, 0, annexB.length);
    }

    private static byte[] toAnnexB(byte[] data) {
        if (data.length >= 4 && data[0] == 0 && data[1] == 0
                && (data[2] == 1 || (data[2] == 0 && data[3] == 1))) {
            normalizeSps(data);
            return data;
        }
        ByteArrayOutputStream output = new ByteArrayOutputStream(data.length + 32);
        int offset = 0;
        while (offset + 4 <= data.length) {
            int size = ((data[offset] & 255) << 24) | ((data[offset + 1] & 255) << 16)
                    | ((data[offset + 2] & 255) << 8) | (data[offset + 3] & 255);
            offset += 4;
            if (size <= 0 || size > data.length - offset) return null;
            output.write(0);
            output.write(0);
            output.write(0);
            output.write(1);
            output.write(data, offset, size);
            offset += size;
        }
        if (offset != data.length) return null;
        byte[] result = output.toByteArray();
        normalizeSps(result);
        return result;
    }

    private static void normalizeSps(byte[] data) {
        for (int offset = 0; offset + 5 < data.length; offset++) {
            if (data[offset] != 0 || data[offset + 1] != 0) continue;
            int prefix = data[offset + 2] == 1 ? 3
                    : data[offset + 2] == 0 && data[offset + 3] == 1 ? 4 : 0;
            int start = offset + prefix;
            if (prefix == 0 || start + 2 >= data.length) continue;
            if ((data[start] & 31) == 7 && data[start + 1] == 0x42
                    && (data[start + 2] & 0xe0) == 0xc0)
                data[start + 2] |= 0x20;
            offset = start;
        }
    }

    private void stopCapture() {
        stopping = true;
        running = false;
        if (display != null) { display.release(); display = null; }
        if (renderer != null) { renderer.stop(); renderer = null; }
        if (drainThread != null && drainThread != Thread.currentThread()) {
            try { drainThread.join(250); } catch (InterruptedException error) {
                Thread.currentThread().interrupt();
            }
        }
        drainThread = null;
        if (inputSurface != null) { inputSurface.release(); inputSurface = null; }
        if (encoder != null) {
            try { encoder.stop(); } catch (Exception ignored) {}
            encoder.release();
            encoder = null;
        }
        if (projection != null) {
            MediaProjection current = projection;
            projection = null;
            current.stop();
        }
    }

    @Override
    public void onDestroy() {
        stopCapture();
        super.onDestroy();
    }
}
