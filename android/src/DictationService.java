package app.tinywhis;

import android.Manifest;
import android.accessibilityservice.AccessibilityService;
import android.accessibilityservice.InputMethod;
import android.app.KeyguardManager;
import android.content.*;
import android.content.pm.PackageManager;
import android.graphics.*;
import android.os.*;
import android.view.*;
import android.view.accessibility.*;
import android.view.inputmethod.EditorInfo;
import android.widget.*;
import java.util.Locale;
import static android.text.InputType.*;
import static android.view.WindowManager.LayoutParams.*;
import static app.tinywhis.Art.*;
import static app.tinywhis.Art.Icon.*;

public final class DictationService extends AccessibilityService {
    private final Handler main = new Handler(Looper.getMainLooper());
    private final Ui ui = new Ui(this);
    private SharedPreferences prefs;
    private WindowManager wm;
    private LinearLayout overlay;
    private Recorder session;
    private boolean processing;
    private final Runnable clearError = () -> {
        if (overlay != null && session == null) render();
    };
    private final Runnable refresh = this::sync;
    private final SharedPreferences.OnSharedPreferenceChangeListener changes = (p,key) -> sync();

    @Override protected void onServiceConnected() {
        wm = getSystemService(WindowManager.class);
        prefs = getSharedPreferences("settings",MODE_PRIVATE);
        prefs.registerOnSharedPreferenceChangeListener(changes);
        sync();
    }

    @Override public InputMethod onCreateInputMethod() {
        return new InputMethod(this) {
            @Override public void onStartInput(EditorInfo editor, boolean restarting) {
                super.onStartInput(editor,restarting);
                // Even two fields in the same window can share an editor ID.
                reset();
                main.post(refresh);
            }
            @Override public void onFinishInput() {
                reset();
                super.onFinishInput();
            }
        };
    }

    @Override public void onAccessibilityEvent(AccessibilityEvent event) { sync(); }

    static boolean accepts(int type) {
        if ((type & TYPE_MASK_CLASS) != TYPE_CLASS_TEXT) return false;
        int variation = type & TYPE_MASK_VARIATION;
        return variation != TYPE_TEXT_VARIATION_PASSWORD &&
                variation != TYPE_TEXT_VARIATION_VISIBLE_PASSWORD &&
                variation != TYPE_TEXT_VARIATION_WEB_PASSWORD;
    }

    private int keyboardTop() {
        InputMethod method = getInputMethod();
        if (prefs == null || !prefs.getBoolean("enabled",true) ||
                checkSelfPermission(Manifest.permission.RECORD_AUDIO) != PackageManager.PERMISSION_GRANTED ||
                getSystemService(KeyguardManager.class).isKeyguardLocked() ||
                !getSystemService(PowerManager.class).isInteractive() ||
                method == null || method.getCurrentInputConnection() == null) return 0;
        EditorInfo info = method.getCurrentInputEditorInfo();
        if (info == null || !accepts(info.inputType)) return 0;
        for (AccessibilityWindowInfo window : getWindows()) {
            if (window.getType() == AccessibilityWindowInfo.TYPE_INPUT_METHOD) {
                Rect bounds = new Rect();
                window.getBoundsInScreen(bounds);
                if (bounds.height() > ui.dp(55)) return bounds.top;
            }
        }
        return 0;
    }

    private void sync() {
        main.removeCallbacks(refresh);
        int top = keyboardTop();
        if (top <= 0) {
            reset();
            return;
        }
        if (overlay == null) {
            overlay = ui.stack(false);
            render();
            WindowManager.LayoutParams lp = new WindowManager.LayoutParams(
                    WRAP_CONTENT,ui.dp(54),TYPE_ACCESSIBILITY_OVERLAY,
                    FLAG_NOT_FOCUSABLE | FLAG_NOT_TOUCH_MODAL | FLAG_LAYOUT_IN_SCREEN,
                    PixelFormat.TRANSLUCENT);
            lp.setFitInsetsTypes(0);
            lp.setTitle("TinyWhis microphone");
            position(lp,top);
            wm.addView(overlay,lp);
        } else {
            WindowManager.LayoutParams lp = (WindowManager.LayoutParams) overlay.getLayoutParams();
            int y = lp.y, gravity = lp.gravity;
            position(lp,top);
            if (y != lp.y || gravity != lp.gravity) wm.updateViewLayout(overlay,lp);
        }
        // Some keyboards animate away without reporting their final bounds.
        main.postDelayed(refresh,session == null ? 800 : 250);
    }

    private void position(WindowManager.LayoutParams lp, int top) {
        lp.gravity = Gravity.TOP | (prefs.getInt("side",0)==0 ? Gravity.RIGHT : Gravity.LEFT);
        lp.x = ui.dp(14);
        lp.y = Math.max(ui.dp(24), top - ui.dp(66));
    }

    private void render() {
        overlay.removeAllViews();
        if (session == null) {
            overlay.setBackground(ui.shape(Color.WHITE,30));
            FrameLayout mic = ui.icon(MIC,25,Color.WHITE,BLUE);
            ui.button(mic,BLUE,26,"Start dictation",this::start);
            ui.add(overlay,mic,50,50,2,0,0);
            overlay.setPadding(0,0,ui.dp(2),0);
            return;
        }
        overlay.setPadding(0,0,ui.dp(4),0);
        overlay.setBackground(ui.shape(INK,30));
        FrameLayout cancel = ui.icon(CLOSE,21,Color.WHITE,0);
        ui.button(cancel,0,24,"Discard dictation",this::discard);
        ui.add(overlay,cancel,48,48,0,0,0);
        if (processing) {
            ui.add(overlay,ui.text("Transcribing…",15,Color.WHITE,true),WRAP_CONTENT,WRAP_CONTENT,2,0,0);
            overlay.setPadding(0,0,ui.dp(20),0);
            return;
        }
        TextView timer = ui.text("0:00",15,Color.WHITE,true);
        timer.setTypeface(Typeface.MONOSPACE);
        ui.add(overlay,new Meter(timer),70,32,0,0,0);
        ui.add(overlay,timer,WRAP_CONTENT,WRAP_CONTENT,10,0,0);
        FrameLayout stop = ui.icon(STOP,22,Color.WHITE,BLUE);
        ui.button(stop,BLUE,24,"Stop and insert",() -> {
            session.stop();
            processing = true;
            render();
        });
        ui.add(overlay,stop,46,46,10,0,0);
    }

    private void start() {
        if (keyboardTop() <= 0 || session != null) return;
        main.removeCallbacks(clearError);
        Recorder recording = new Recorder();
        session = recording;
        render();
        recording.start(prefs.getInt("language",0),new Recorder.Listener() {
            @Override public void processing() {
                if (session != recording || processing) return;
                processing = true;
                render();
            }
            @Override public void done(String text,String error) {
                if (session != recording) return;
                if (keyboardTop() <= 0) {
                    reset();
                    return;
                }
                if (error == null) {
                    getInputMethod().getCurrentInputConnection().commitText(text,1,null);
                }
                discard();
                if (error != null && overlay != null) {
                    TextView message = ui.text(error,14,Color.WHITE,true);
                    message.setAccessibilityLiveRegion(View.ACCESSIBILITY_LIVE_REGION_POLITE);
                    overlay.setBackground(ui.shape(INK,30));
                    overlay.setPadding(ui.dp(14),0,ui.dp(2),0);
                    overlay.addView(message,0);
                    main.postDelayed(clearError,2500);
                }
            }
        });
    }

    private void discard() {
        if (session != null) session.cancel();
        session = null;
        processing = false;
        if (overlay != null) render();
    }

    private void reset() {
        main.removeCallbacks(refresh);
        main.removeCallbacks(clearError);
        if (overlay != null) wm.removeViewImmediate(overlay);
        overlay = null;
        discard();
    }

    @Override public void onInterrupt() { reset(); }
    @Override public void onDestroy() {
        if (prefs != null) prefs.unregisterOnSharedPreferenceChangeListener(changes);
        reset();
        super.onDestroy();
    }

    private final class Meter extends View {
        private final Paint paint = new Paint(Paint.ANTI_ALIAS_FLAG);
        private final float[] history = new float[15];
        private final TextView timer;
        private int lastSecond;
        Meter(TextView timer) {
            super(DictationService.this);
            this.timer = timer;
            paint.setStrokeCap(Paint.Cap.ROUND);
            paint.setStrokeWidth(ui.dp(3));
        }
        @Override protected void onDraw(Canvas c) {
            if (session == null) return;
            int seconds = session.seconds;
            if (lastSecond != seconds) {
                timer.setText(String.format(Locale.ROOT,"%d:%02d",seconds/60,seconds%60));
                lastSecond = seconds;
            }
            System.arraycopy(history,1,history,0,history.length-1);
            history[history.length-1] = session.level;
            for (int i=0;i<history.length;i++) {
                float x = (i+.5f)*getWidth()/history.length;
                float y = getHeight()/2f;
                float amplitude = ui.dp(1)+history[i]*(y-ui.dp(3));
                paint.setColor(Color.rgb(110+7*i,148+6*i,255));
                c.drawLine(x,y-amplitude,x,y+amplitude,paint);
            }
            postInvalidateDelayed(65);
        }
    }
}
