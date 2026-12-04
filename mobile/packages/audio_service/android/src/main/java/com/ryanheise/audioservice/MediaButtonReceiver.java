package com.ryanheise.audioservice;

import android.content.Context;
import android.content.Intent;
import android.view.KeyEvent;

public class MediaButtonReceiver extends androidx.media.session.MediaButtonReceiver {
    public static final String ACTION_NOTIFICATION_DELETE = "com.ryanheise.audioservice.intent.action.ACTION_NOTIFICATION_DELETE";

    @Override
    public void onReceive(Context context, Intent intent) {
        if (intent != null
                && ACTION_NOTIFICATION_DELETE.equals(intent.getAction())
                && AudioService.instance != null) {
            AudioService.instance.handleDeleteNotification();
            return;
        }
        if (AudioService.instance == null && isPlayRequest(intent)
                && AudioService.startForPlayback(context, AudioService::dispatchPlayRequest)) {
            return;
        }
        super.onReceive(context, intent);
    }

    private boolean isPlayRequest(Intent intent) {
        if (intent == null || !Intent.ACTION_MEDIA_BUTTON.equals(intent.getAction())) return false;
        @SuppressWarnings("deprecation")
        final KeyEvent key = intent.getParcelableExtra(Intent.EXTRA_KEY_EVENT);
        if (key == null || key.getAction() != KeyEvent.ACTION_DOWN || key.getRepeatCount() != 0) return false;
        return key.getKeyCode() == KeyEvent.KEYCODE_MEDIA_PLAY
                || key.getKeyCode() == KeyEvent.KEYCODE_MEDIA_PLAY_PAUSE
                || key.getKeyCode() == KeyEvent.KEYCODE_HEADSETHOOK;
    }
}
