/**
 * Foreground service that keeps the SPICE session alive while VV Viewer is in the background.
 *
 * The native SPICE threads and socket live in the app process. Without a foreground service
 * MIUI freezes the process shortly after it goes to background, which drops the session and
 * forces the user to reconnect. The user ends the session explicitly via "Disconnect".
 */
package com.iiordanov.bVNC;

import android.app.Notification;
import android.app.NotificationChannel;
import android.app.NotificationManager;
import android.app.PendingIntent;
import android.app.Service;
import android.content.Context;
import android.content.Intent;
import android.os.Build;
import android.os.IBinder;
import android.util.Log;

import androidx.core.app.NotificationCompat;

import com.undatech.remoteClientUi.R;

public class SpiceSessionService extends Service {
    /** True while a SPICE session is active; used by MainActivity to return to the canvas. */
    public static volatile boolean isRunning = false;
    /** Action used by the notification to bring the existing canvas task back to the front. */
    public static final String ACTION_BRING_CANVAS_TO_FRONT =
            "com.vvviewer.vv_viewer.action.BRING_CANVAS_TO_FRONT";
    public static final String EXTRA_CANVAS_TASK_ID = "canvas_task_id";
    private static int canvasTaskId = -1;
    private static final String TAG = "SpiceSessionService";
    private static final String CHANNEL_ID = "spice_session";
    private static final int NOTIFICATION_ID = 2026;

    @Override
    public void onCreate() {
        super.onCreate();
        createChannel();
        startForeground(NOTIFICATION_ID, buildNotification());
        isRunning = true;
        Log.i(TAG, "foreground service started");
    }

    @Override
    public int onStartCommand(Intent intent, int flags, int startId) {
        if (intent != null) {
            if (ACTION_BRING_CANVAS_TO_FRONT.equals(intent.getAction())) {
                bringCanvasToFront();
                return START_NOT_STICKY;
            }
            int taskId = intent.getIntExtra(EXTRA_CANVAS_TASK_ID, -1);
            if (taskId != -1)
                canvasTaskId = taskId;
        }
        startForeground(NOTIFICATION_ID, buildNotification());
        return START_NOT_STICKY;
    }

    /**
     * Brings the running canvas to the front. Deliberately does not start a new
     * RemoteCanvasActivity intent: that would look like a different connection and tear down
     * the live session.
     */
    private void bringCanvasToFront() {
        if (canvasTaskId == -1) {
            Log.w(TAG, "no canvas task recorded, nothing to bring forward");
            return;
        }
        try {
            android.app.ActivityManager am = (android.app.ActivityManager)
                    getSystemService(Context.ACTIVITY_SERVICE);
            if (am != null) {
                am.moveTaskToFront(canvasTaskId, 0);
                Log.i(TAG, "moved canvas task " + canvasTaskId + " to front");
            }
        } catch (Throwable t) {
            Log.e(TAG, "could not move canvas task to front: " + Log.getStackTraceString(t));
        }
    }

    @Override
    public IBinder onBind(Intent intent) {
        return null;
    }

    @Override
    public void onDestroy() {
        Log.i(TAG, "foreground service stopped");
        isRunning = false;
        stopForeground(true);
        super.onDestroy();
    }

    private void createChannel() {
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
            NotificationChannel channel = new NotificationChannel(
                    CHANNEL_ID, getString(R.string.spice_service_channel),
                    NotificationManager.IMPORTANCE_LOW);
            channel.setDescription(getString(R.string.spice_service_text));
            NotificationManager nm = getSystemService(NotificationManager.class);
            if (nm != null)
                nm.createNotificationChannel(channel);
        }
    }

    private Notification buildNotification() {
        // MIUI normalises every task affinity, so a NEW_TASK launch of RemoteCanvasActivity can
        // pick a stale task and start a fresh (connection-less) instance. Going through the
        // launcher activity instead lets MainActivity forward a bring-to-front to the *running*
        // canvas, which is the path that is verified to work from the app icon.
        Intent launch = getPackageManager().getLaunchIntentForPackage(getPackageName());
        if (launch != null) {
            launch.addFlags(Intent.FLAG_ACTIVITY_NEW_TASK);
        } else {
            launch = new Intent(this, SpiceSessionService.class);
            launch.setAction(ACTION_BRING_CANVAS_TO_FRONT);
        }
        int pendingFlags = PendingIntent.FLAG_UPDATE_CURRENT
                | (Build.VERSION.SDK_INT >= Build.VERSION_CODES.M ? PendingIntent.FLAG_IMMUTABLE : 0);
        PendingIntent pendingIntent = PendingIntent.getActivity(this, 0, launch, pendingFlags);
        return new NotificationCompat.Builder(this, CHANNEL_ID)
                .setSmallIcon(R.drawable.ic_launcher)
                .setContentTitle(getString(R.string.spice_service_title))
                .setContentText(getString(R.string.spice_service_text))
                .setContentIntent(pendingIntent)
                .setOngoing(true)
                .setSilent(true)
                .setCategory(Notification.CATEGORY_SERVICE)
                .build();
    }
}
