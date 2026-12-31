package com.mcmackmedia.fantasysnowfall;

import android.content.Intent;
import android.app.Instrumentation;
import android.os.Bundle;
import android.os.SystemClock;
import android.view.InputDevice;
import android.view.MotionEvent;
import java.io.File;
import java.nio.file.Files;

/**
 * Emulator-only two-pointer trace. Send real input events through the system
 * input dispatcher and Flutter hit-testing, never call the renderer directly.
 * Values are physical pixels; distances are measured from the centroid.
 */
public final class Pinch extends Instrumentation {
    @Override
    public void onCreate(Bundle args) {
        super.onCreate(args);
        start();
    }

    @Override
    public void onStart() {
        // Only a registered runner can use sendPointerSync on API 36.
        // This debug-only test targets the app being instrumented.
        Intent study = new Intent(getTargetContext(), MainActivity.class);
        study.addFlags(Intent.FLAG_ACTIVITY_NEW_TASK);
        study.putExtra("earth.study", true);
        startActivitySync(study);
        File root = getTargetContext().getCodeCacheDir();
        File request = new File(root, "earth-pinch.txt");
        File complete = new File(root, "earth-pinch-result.txt");
        long until = SystemClock.uptimeMillis() + 35000;
        try {
            while (SystemClock.uptimeMillis() < until) {
                if (request.length() > 0) {
                    byte[] args = Files.readAllBytes(request.toPath());
                    pinch(new String(args).split(" "));
                    Files.write(complete.toPath(), args);
                    return;
                }
                SystemClock.sleep(30);
            }
        } catch (Exception e) {
            android.util.Log.e("Snowfall", "Gesture failed", e);
        }
    }

    private void pinch(String[] args) {
        if (args.length != 5) throw new IllegalArgumentException("x y radius ratio duration_ms");
        float x = Float.parseFloat(args[0]), y = Float.parseFloat(args[1]);
        float radius = Float.parseFloat(args[2]), ratio = Float.parseFloat(args[3]);
        long duration = Long.parseLong(args[4]);
        long down = SystemClock.uptimeMillis();
        MotionEvent.PointerCoords[] coords = new MotionEvent.PointerCoords[2];
        MotionEvent.PointerProperties[] props = new MotionEvent.PointerProperties[2];
        for (int i = 0; i < 2; i++) {
            props[i] = new MotionEvent.PointerProperties();
            props[i].id = i;
            props[i].toolType = MotionEvent.TOOL_TYPE_FINGER;
            coords[i] = new MotionEvent.PointerCoords();
            coords[i].pressure = 1;
            coords[i].size = 1;
            coords[i].y = y;
        }
        int steps = 36;
        for (int i = -1; i <= steps + 2; i++) {
            double phase = Math.min(1.0, Math.max(0.0, i / (double)steps));
            float r = radius * (1 + (ratio - 1) * (float)phase);
            coords[0].x = x - r;
            coords[1].x = x + r;
            int n = 2, action = MotionEvent.ACTION_MOVE;
            if (i == -1) { n = 1; action = MotionEvent.ACTION_DOWN; }
            if (i == 0) action = MotionEvent.ACTION_POINTER_DOWN | (1 << MotionEvent.ACTION_POINTER_INDEX_SHIFT);
            if (i == steps + 1) action = MotionEvent.ACTION_POINTER_UP | (1 << MotionEvent.ACTION_POINTER_INDEX_SHIFT);
            if (i == steps + 2) { n = 1; action = MotionEvent.ACTION_UP; }
            long remaining = down + (long)(duration * phase) - SystemClock.uptimeMillis();
            if (remaining > 0) SystemClock.sleep(remaining);
            MotionEvent event = MotionEvent.obtain(down, SystemClock.uptimeMillis(), action, n, props,
                coords, 0, 0, 1, 1, 0, 0, InputDevice.SOURCE_TOUCHSCREEN, 0);
            try { sendPointerSync(event); } finally { event.recycle(); }
        }
    }
}
