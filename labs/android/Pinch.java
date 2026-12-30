import android.app.Instrumentation;
import android.os.Looper;
import android.os.SystemClock;
import android.view.InputDevice;
import android.view.MotionEvent;

/**
 * Emulator-only two-pointer trace. Send real input events through the system
 * input dispatcher and Flutter hit-testing, never call the renderer directly.
 * Values are physical pixels; distances are measured from the centroid.
 */
public final class Pinch {
    public static void main(String[] args) throws Exception {
        if (args.length != 5) throw new IllegalArgumentException("x y radius ratio duration_ms");
        float x = Float.parseFloat(args[0]), y = Float.parseFloat(args[1]);
        float radius = Float.parseFloat(args[2]), ratio = Float.parseFloat(args[3]);
        long duration = Long.parseLong(args[4]);
        if (Looper.myLooper() == null) Looper.prepare();
        Instrumentation input = new Instrumentation();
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
            try { input.sendPointerSync(event); } finally { event.recycle(); }
        }
    }
}
