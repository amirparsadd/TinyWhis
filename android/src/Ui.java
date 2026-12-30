package app.tinywhis;

import android.content.Context;
import android.content.res.ColorStateList;
import android.graphics.Typeface;
import android.graphics.drawable.GradientDrawable;
import android.graphics.drawable.RippleDrawable;
import android.view.*;
import android.widget.*;

final class Ui {
    private final Context context;
    Ui(Context context) { this.context = context; }

    int dp(int value) {
        return value < 0 ? value : Math.round(value * context.getResources().getDisplayMetrics().density);
    }

    GradientDrawable shape(int color, int radius) {
        GradientDrawable bg = new GradientDrawable();
        bg.setColor(color);
        bg.setCornerRadius(dp(radius));
        return bg;
    }

    void button(View view, int color, int radius, String label, Runnable action) {
        view.setBackground(new RippleDrawable(ColorStateList.valueOf(0x22465892),
                shape(color,radius), shape(0xffffffff,radius)));
        view.setContentDescription(label);
        view.setOnClickListener(v -> action.run());
    }

    LinearLayout stack(boolean vertical) {
        LinearLayout l = new LinearLayout(context);
        l.setOrientation(vertical ? LinearLayout.VERTICAL : LinearLayout.HORIZONTAL);
        l.setGravity(Gravity.CENTER_VERTICAL);
        return l;
    }

    TextView text(String value, int size, int color, boolean bold) {
        TextView t = new TextView(context);
        t.setText(value);
        t.setTextSize(size);
        t.setTextColor(color);
        t.setTypeface(Typeface.create(Typeface.SANS_SERIF, bold ? 650 : 400, false));
        t.setLetterSpacing(bold ? -.025f : 0);
        t.setIncludeFontPadding(false);
        t.setGravity(Gravity.CENTER_VERTICAL);
        return t;
    }

    void add(LinearLayout parent, View child, int width, int height, int left, int top, float weight) {
        LinearLayout.LayoutParams lp = new LinearLayout.LayoutParams(dp(width), dp(height), weight);
        lp.setMargins(dp(left),dp(top),0,0);
        parent.addView(child,lp);
    }

    FrameLayout icon(Art.Icon icon, int size, int color, int bg) {
        FrameLayout tile = new FrameLayout(context);
        tile.setBackground(shape(bg,14));
        tile.addView(new Art(context,icon,color), new FrameLayout.LayoutParams(dp(size),dp(size),Gravity.CENTER));
        return tile;
    }
}
