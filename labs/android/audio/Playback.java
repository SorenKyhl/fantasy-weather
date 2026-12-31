package dev.snowfall.playback;

import android.app.Activity;
import android.media.AudioAttributes;
import android.media.AudioFocusRequest;
import android.media.AudioFormat;
import android.media.AudioManager;
import android.media.AudioTrack;
import android.os.Bundle;
import android.os.Handler;
import android.os.Looper;
import android.os.SystemClock;
import android.util.Log;
import android.widget.TextView;

/** A separate, permission-free media client for the emulator launch check. */
public final class Playback extends Activity {
    private static final String TAG = "SnowfallPlayback";
    private static final int RATE = 48000;
    private final Handler main = new Handler(Looper.getMainLooper());
    private AudioManager audio;
    private AudioFocusRequest request;
    private AudioTrack track;
    private volatile boolean running;
    private Thread writer;

    @Override
    public void onCreate(Bundle state) {
        super.onCreate(state);
        TextView label = new TextView(this);
        label.setText("Checking media playback during launch");
        label.setGravity(android.view.Gravity.CENTER);
        setContentView(label);
        // API 35+ requires a foreground owner when requesting focus.
        label.postDelayed(this::startPlayback, 500);
    }

    private void startPlayback() {
        audio = getSystemService(AudioManager.class);
        AudioAttributes attrs = new AudioAttributes.Builder()
                .setContentType(AudioAttributes.CONTENT_TYPE_MUSIC)
                .setUsage(AudioAttributes.USAGE_MEDIA).build();
        request = new AudioFocusRequest.Builder(AudioManager.AUDIOFOCUS_GAIN)
                .setAudioAttributes(attrs)
                .setWillPauseWhenDucked(true)
                .setOnAudioFocusChangeListener(change -> Log.i(TAG, "focus " + change), main)
                .build();
        int grant = audio.requestAudioFocus(request);
        Log.i(TAG, "grant " + grant);
        if (grant != AudioManager.AUDIOFOCUS_REQUEST_GRANTED) return;
        AudioFormat format = new AudioFormat.Builder()
                .setChannelMask(AudioFormat.CHANNEL_OUT_MONO)
                .setEncoding(AudioFormat.ENCODING_PCM_16BIT).setSampleRate(RATE).build();
        track = new AudioTrack.Builder().setAudioAttributes(attrs).setAudioFormat(format)
                .setBufferSizeInBytes(RATE).setTransferMode(AudioTrack.MODE_STREAM).build();
        // A very quiet, locally synthesized reference signal. No audio
        // assets, microphones, stream volume changes or network access.
        short[] pcm = new short[RATE / 10];
        for (int i = 0; i < pcm.length; i++) {
            pcm[i] = (short) (24 * Math.sin(2 * Math.PI * 240 * i / RATE));
        }
        running = true;
        track.play();
        writer = new Thread(() -> {
            while (running) {
                if (track.write(pcm, 0, pcm.length) <= 0 && running) {
                    Log.e(TAG, "write failed");
                    return;
                }
            }
        }, "PlaybackWriter");
        writer.start();
        main.post(this::measure);
        main.postDelayed(this::finish, 60000);
    }

    private void measure() {
        if (!running) return;
        Log.i(TAG, "sample " + SystemClock.elapsedRealtime() + " "
                + track.getPlaybackHeadPosition() + " " + track.getPlayState()
                + " " + track.getUnderrunCount() + " " + audio.getMode());
        main.postDelayed(this::measure, 250);
    }

    @Override
    protected void onDestroy() {
        running = false;
        main.removeCallbacksAndMessages(null);
        if (track != null) {
            track.pause();
            try {
                writer.join(1000);
            } catch (InterruptedException exception) {
                Thread.currentThread().interrupt();
            }
            track.release();
        }
        if (request != null) audio.abandonAudioFocusRequest(request);
        super.onDestroy();
    }
}
