package app.tinywhis;

import android.Manifest;
import android.accessibilityservice.AccessibilityServiceInfo;
import android.app.*;
import android.content.*;
import android.content.pm.PackageManager;
import android.graphics.*;
import android.net.Uri;
import android.os.Bundle;
import android.provider.Settings;
import android.text.InputType;
import android.view.*;
import android.view.accessibility.AccessibilityManager;
import android.widget.*;
import static android.view.ViewGroup.LayoutParams.*;
import static app.tinywhis.Art.*;
import static app.tinywhis.Art.Icon.*;

public final class MainActivity extends Activity {
    private final Ui ui = new Ui(this);
    private SharedPreferences prefs;
    private LinearLayout body;
    private ScrollView scroll;
    private boolean mic, access;
    private static final String[] LANGUAGES = {"Automatic", "English", "فارسی"};

    @Override public void onCreate(Bundle state) {
        super.onCreate(state);
        prefs = getSharedPreferences("settings", MODE_PRIVATE);
        getWindow().setDecorFitsSystemWindows(false);
        scroll = new ScrollView(this);
        scroll.setOnApplyWindowInsetsListener((view, insets) -> {
            Insets bars = insets.getInsets(WindowInsets.Type.systemBars() |
                    WindowInsets.Type.displayCutout() | WindowInsets.Type.ime());
            view.setPadding(bars.left,bars.top,bars.right,bars.bottom);
            return insets;
        });
        body = ui.stack(true);
        body.setPadding(ui.dp(20),ui.dp(14),ui.dp(20),ui.dp(28));
        scroll.addView(body, MATCH_PARENT, WRAP_CONTENT);
        setContentView(scroll);
    }

    @Override protected void onResume() {
        super.onResume();
        render();
    }

    private boolean connected() {
        AccessibilityManager manager = getSystemService(AccessibilityManager.class);
        for (AccessibilityServiceInfo info : manager.getEnabledAccessibilityServiceList(
                AccessibilityServiceInfo.FEEDBACK_ALL_MASK)) {
            if (getPackageName().equals(info.getResolveInfo().serviceInfo.packageName)) return true;
        }
        return false;
    }

    private void render() {
        mic = checkSelfPermission(Manifest.permission.RECORD_AUDIO) == PackageManager.PERMISSION_GRANTED;
        access = connected();
        boolean ready = mic && access;
        boolean enabled = ready && prefs.getBoolean("enabled",true);
        body.removeAllViews();
        LinearLayout header = ui.stack(false);
        ui.add(header,new Art(this,BRAND,BLUE),34,34,0,0,0);
        ui.add(header,ui.text("TinyWhis",25,INK,true),0,WRAP_CONTENT,9,0,1);
        FrameLayout info = ui.icon(INFO,23,INK,Color.WHITE);
        ui.button(info,Color.WHITE,24,"How TinyWhis works",this::about);
        ui.add(header,info,46,46,0,0,0);
        section(header,0);
        hero(!ready ? "Speak where you type" : enabled ? "Ready to dictate" : "Dictation paused",
                !ready ? "Keep your keyboard. Add a mic." :
                enabled ? "Tap the mic above your keyboard." : "Turn on the floating mic to resume.");

        if (!ready) {
            heading("Set up dictation");
            LinearLayout card = card();
            row(card,MIC,"Microphone",mic ? "Allowed" : "Record when you tap the mic",mic,this::microphone);
            divider(card);
            row(card,ACCESS,"Accessibility",access ? "Connected" : "Show the mic and insert text",access,this::accessibility);
        } else {
            heading("Dictation");
            LinearLayout card = card();
            LinearLayout control = line(SIDE,"Floating mic",enabled ? "Visible with your keyboard" : "Hidden everywhere");
            Switch toggle = new Switch(this);
            toggle.setContentDescription("Floating mic");
            toggle.setChecked(enabled);
            toggle.setOnCheckedChangeListener((v,checked) -> {
                prefs.edit().putBoolean("enabled",checked).apply();
                render();
            });
            ui.add(control,toggle,WRAP_CONTENT,48,4,0,0);
            control.setOnClickListener(v -> toggle.toggle());
            card.addView(control);
            if (enabled) {
                divider(card);
                row(card,KEYBOARD,"Try it here","Open your keyboard",false,this::practice);
            }
        }
        heading("Preferences");
        LinearLayout card = card();
        row(card,GLOBE,"Spoken language",LANGUAGES[prefs.getInt("language",0)],false,() ->
                pick("Spoken language","language",new String[]{"Automatic · English or Persian","English","فارسی"}));
        divider(card);
        row(card,SIDE,"Mic position",prefs.getInt("side",0)==0 ? "Right" : "Left",false,() ->
                pick("Mic position","side",new String[]{"Right","Left"}));

        LinearLayout privacy = ui.stack(false);
        privacy.setGravity(Gravity.CENTER);
        ui.add(privacy,new Art(this,SHIELD,GRAY),17,17,0,0,0);
        ui.add(privacy,ui.text("Offline  ·  No recordings saved",14,GRAY,false),WRAP_CONTENT,WRAP_CONTENT,6,0,0);
        section(privacy,24);
    }

    private void hero(String title, String subtitle) {
        FrameLayout card = new FrameLayout(this);
        card.setBackground(ui.shape(BLUE,28));
        card.setClipToOutline(true);
        card.addView(new Waves(this),MATCH_PARENT,MATCH_PARENT);
        LinearLayout center = ui.stack(true);
        center.setGravity(Gravity.CENTER);
        center.setPadding(ui.dp(12),ui.dp(34),ui.dp(12),ui.dp(24));
        FrameLayout halo = ui.icon(MIC,32,BLUE,Color.WHITE);
        halo.setBackground(ui.shape(Color.WHITE,40));
        halo.setElevation(ui.dp(5));
        ui.add(center,halo,68,68,0,0,0);
        TextView headline = ui.text(title,26,Color.WHITE,true);
        headline.setGravity(Gravity.CENTER);
        ui.add(center,headline,WRAP_CONTENT,WRAP_CONTENT,0,24,0);
        TextView detail = ui.text(subtitle,15,0xffeff2ff,false);
        detail.setGravity(Gravity.CENTER);
        ui.add(center,detail,WRAP_CONTENT,WRAP_CONTENT,0,7,0);
        card.addView(center,MATCH_PARENT,WRAP_CONTENT);
        section(card,18);
    }

    private void section(View child,int gap) { ui.add(body,child,MATCH_PARENT,WRAP_CONTENT,0,gap,0); }
    private void heading(String label) { section(ui.text(label,19,INK,true),25); }
    private LinearLayout card() {
        LinearLayout box = ui.stack(true);
        box.setBackground(ui.shape(Color.WHITE,23));
        section(box,12);
        return box;
    }
    private void divider(LinearLayout card) {
        View divider = new View(this);
        divider.setBackgroundColor(0xffedf0f7);
        ui.add(card,divider,MATCH_PARENT,1,69,0,0);
    }
    private LinearLayout line(Icon icon,String title,String subtitle) {
        LinearLayout row = ui.stack(false);
        row.setPadding(ui.dp(15),ui.dp(15),ui.dp(15),ui.dp(15));
        ui.add(row,ui.icon(icon,22,BLUE,PALE),42,42,0,0,0);
        LinearLayout labels = ui.stack(true);
        ui.add(labels,ui.text(title,16,INK,true),MATCH_PARENT,WRAP_CONTENT,0,0,0);
        ui.add(labels,ui.text(subtitle,14,GRAY,false),MATCH_PARENT,WRAP_CONTENT,0,4,0);
        ui.add(row,labels,0,WRAP_CONTENT,12,0,1);
        return row;
    }
    private void row(LinearLayout card, Icon icon, String title, String subtitle, boolean done, Runnable click) {
        LinearLayout row = line(icon,title,subtitle);
        ui.button(row,Color.TRANSPARENT,22,title+", "+subtitle,click);
        ui.add(row,new Art(this,done ? CHECK : ARROW,done ? 0xff078668 : GRAY),19,19,6,0,0);
        card.addView(row);
    }
    private void pick(String title,String key,String[] options) {
        new AlertDialog.Builder(this).setTitle(title)
                .setSingleChoiceItems(options,prefs.getInt(key,0),(dialog,which) -> {
                    prefs.edit().putInt(key,which).apply();
                    dialog.dismiss();
                    render();
                }).setNegativeButton("Cancel",null).show();
    }
    private void about() {
        new AlertDialog.Builder(this).setTitle("Dictate in any app")
                .setMessage("Open a text field and tap the floating mic. Speak in English or Persian, then tap stop to insert. Tap × to discard. Each recording lasts up to one minute.\n\nTinyWhis uses Accessibility to locate the keyboard and type at your cursor. It skips password fields. Recognition runs on this device with TinyASR. No clipboard or network access is needed.")
                .setPositiveButton("Got it",null).show();
    }
    private void microphone() {
        if (mic || (prefs.getBoolean("asked",false) &&
                !shouldShowRequestPermissionRationale(Manifest.permission.RECORD_AUDIO))) {
            startActivity(new Intent(Settings.ACTION_APPLICATION_DETAILS_SETTINGS,Uri.parse("package:"+getPackageName())));
        } else {
            prefs.edit().putBoolean("asked",true).apply();
            requestPermissions(new String[]{Manifest.permission.RECORD_AUDIO},1);
        }
    }
    @Override public void onRequestPermissionsResult(int code,String[] permissions,int[] results) {
        super.onRequestPermissionsResult(code,permissions,results);
        render();
    }
    private void accessibility() {
        new AlertDialog.Builder(this).setTitle("Connect TinyWhis")
                .setMessage("Android grants broad access to screen content and actions. TinyWhis uses window and editor information to show a mic above your keyboard and insert speech into the active field. It doesn’t store or send your text.\n\nIn Accessibility, select TinyWhis and turn on Use TinyWhis. You can turn it off there anytime.")
                .setNegativeButton("Cancel",null).setPositiveButton("Open settings",(d,w) ->
                        startActivity(new Intent(Settings.ACTION_ACCESSIBILITY_SETTINGS))).show();
    }
    private void practice() {
        EditText field = new EditText(this);
        field.setHint("Tap the floating mic");
        field.setInputType(InputType.TYPE_CLASS_TEXT | InputType.TYPE_TEXT_FLAG_MULTI_LINE);
        field.setMinLines(2);
        field.setMaxLines(5);
        field.setGravity(Gravity.TOP);
        FrameLayout content = new FrameLayout(this);
        content.setPadding(ui.dp(24),ui.dp(16),ui.dp(24),ui.dp(8));
        content.addView(field);
        AlertDialog dialog = new AlertDialog.Builder(this).setTitle("Try dictation")
                .setView(content)
                .setPositiveButton("Done",null).create();
        dialog.getWindow().setSoftInputMode(WindowManager.LayoutParams.SOFT_INPUT_STATE_ALWAYS_VISIBLE);
        field.requestFocus();
        dialog.show();
    }
}
