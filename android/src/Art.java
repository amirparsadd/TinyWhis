package app.tinywhis;

import android.content.Context;
import android.graphics.*;
import android.view.View;

final class Art extends View {
    enum Icon { BRAND, MIC, INFO, ACCESS, GLOBE, SIDE, CHECK, CLOSE, ARROW, STOP, SHIELD, KEYBOARD }
    static final int BLUE = 0xff395bfa, INK = 0xff141c38, GRAY = 0xff5d6883, PALE = 0xffeef2ff;
    private final Icon icon;
    private final Paint p = new Paint(Paint.ANTI_ALIAS_FLAG);

    Art(Context c, Icon icon, int color) {
        super(c);
        this.icon = icon;
        p.setColor(color);
        p.setStrokeWidth(1.9f);
        p.setStrokeCap(Paint.Cap.ROUND);
        p.setStrokeJoin(Paint.Join.ROUND);
        p.setStyle(Paint.Style.STROKE);
    }

    @Override protected void onDraw(Canvas c) {
        float s = Math.min(getWidth(), getHeight()) / 24f;
        c.translate(getWidth()/2f - s*12, getHeight()/2f - s*12);
        c.scale(s, s);
        Path path = new Path();
        switch (icon) {
            case BRAND -> {
                p.setStrokeWidth(2.15f);
                path.moveTo(1,12);
                path.lineTo(3,12);
                path.cubicTo(5,12,5,4,6.5f,6);
                path.lineTo(7.3f,18);
                path.cubicTo(8,21,9,16,12,3);
                path.cubicTo(13,0,13,5,13.4f,20);
                path.cubicTo(14,24,15,20,18,9);
                path.cubicTo(19,5,19,12,20,12);
                path.lineTo(23,12);
            }
            case MIC -> {
                c.drawRoundRect(8.7f,2,15.3f,14,4,4,p);
                c.drawArc(5,4,19,18,0,180,false,p);
                c.drawLine(12,18,12,22,p);
                c.drawLine(9,22,15,22,p);
            }
            case INFO -> {
                c.drawCircle(12,12,9,p);
                c.drawPoint(12,8,p);
                c.drawLine(12,11.5f,12,16,p);
            }
            case ACCESS -> {
                c.drawCircle(12,4,2,p);
                c.drawLine(3,8,21,8,p);
                c.drawLine(12,8,12,14,p);
                path.moveTo(7,22); path.lineTo(12,14); path.lineTo(17,22);
            }
            case GLOBE -> {
                c.drawCircle(12,12,9.5f,p);
                c.drawOval(8,2.5f,16,21.5f,p);
                c.drawLine(3,12,21,12,p);
            }
            case SIDE -> {
                c.drawRoundRect(2,4,22,20,4,4,p);
                p.setStyle(Paint.Style.FILL);
                c.drawCircle(16,12,3,p);
                p.setStyle(Paint.Style.STROKE);
            }
            case CHECK -> { path.moveTo(5,12); path.lineTo(10,17); path.lineTo(20,7); }
            case CLOSE -> { c.drawLine(6,6,18,18,p); c.drawLine(6,18,18,6,p); }
            case ARROW -> { path.moveTo(9,6); path.lineTo(15,12); path.lineTo(9,18); }
            case STOP -> {
                p.setStyle(Paint.Style.FILL);
                c.drawRoundRect(5,5,19,19,3,3,p);
            }
            case SHIELD -> {
                path.moveTo(12,2); path.lineTo(20,5); path.lineTo(20,11);
                path.quadTo(20,18,12,22); path.quadTo(4,18,4,11);
                path.lineTo(4,5); path.close();
                path.moveTo(9,12); path.lineTo(11,14); path.lineTo(15,10);
            }
            case KEYBOARD -> {
                c.drawRoundRect(1,5,23,19,3,3,p);
                for (int x=6; x<=18; x+=4) for (int y=9; y<=12; y+=3) c.drawPoint(x,y,p);
                c.drawLine(9,15.5f,15,15.5f,p);
            }
        }
        c.drawPath(path,p);
    }

    // Layer fine, phase-shifted contours into two crossing voice ribbons.
    static final class Waves extends View {
        private final Paint p = new Paint(Paint.ANTI_ALIAS_FLAG);
        private final Path path = new Path();
        Waves(Context context) { super(context); }

        @Override protected void onSizeChanged(int w, int h, int oldW, int oldH) {
            p.setShader(new LinearGradient(0,0,w,h,
                    new int[]{0xff202fba, 0xff395bfa, 0xff7862fe}, null, Shader.TileMode.CLAMP));
        }

        @Override protected void onDraw(Canvas c) {
            int w = getWidth(), h = getHeight();
            p.setStyle(Paint.Style.FILL);
            c.drawPaint(p);
            Paint line = new Paint(Paint.ANTI_ALIAS_FLAG);
            line.setStyle(Paint.Style.STROKE);
            line.setStrokeWidth(getResources().getDisplayMetrics().density * .8f);
            for (int i=0; i<56; i++) {
                float t = i/55f;
                line.setColor(i<28 ? 0x6095efff : 0x66eeeaff);
                path.reset();
                path.moveTo(-2,h*(.18f+.53f*t));
                path.cubicTo(.20f*w,h*(1.17f-.99f*t),.30f*w,h*(-.48f+1.18f*t),.54f*w,h*(.30f+.14f*t));
                path.cubicTo(.75f*w,h*(1.1f-1.23f*t),.83f*w,h*(-.60f+1.55f*t),w+2,h*(.43f-.32f*t));
                c.drawPath(path,line);
            }
            line.setStyle(Paint.Style.FILL);
            for (int i=0; i<80; i++) {
                line.setColor(i%4==0 ? 0x99ffffff : 0x55ffffff);
                c.drawCircle(w*((i*71)%83)/83f, h*((i*i*31+21)%79)/121f,
                        getResources().getDisplayMetrics().density*(i%3==0 ? 1f : .5f),line);
            }
        }
    }
}
