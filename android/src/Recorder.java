package app.tinywhis;

import android.media.AudioFormat;
import android.media.AudioRecord;
import android.media.MediaRecorder;
import android.os.Handler;
import android.os.Looper;
import java.util.concurrent.ExecutorService;
import java.util.concurrent.Executors;

final class Recorder {
    private static final ExecutorService worker = Executors.newSingleThreadExecutor();
    private static final int RATE = 16000;
    static final int LIMIT = 60;
    private static native String decode(short[] pcm, int length, int language);

    interface Listener {
        void processing();
        void done(String text, String error);
    }

    private final Handler main = new Handler(Looper.getMainLooper());
    private volatile boolean stopped, cancelled;
    volatile float level;
    volatile int seconds;

    void stop() { stopped = true; }
    void cancel() { cancelled = true; stopped = true; }

    void start(int language, Listener listener) {
        worker.execute(() -> {
            short[] pcm = new short[RATE * LIMIT];
            int count;
            try {
                count = record(pcm);
            } catch (RuntimeException e) {
                main.post(() -> listener.done(null, "Microphone unavailable"));
                return;
            }
            if (cancelled) return;
            main.post(listener::processing);
            String transcript;
            try {
                System.loadLibrary("tinywhis");
                transcript = decode(pcm, count, language);
            } catch (LinkageError e) {
                transcript = null;
            }
            String text = transcript == null ? null : transcript.trim();
            String error = text == null ? "Couldn’t load the speech model"
                    : text.isEmpty() ? "No speech detected" : null;
            main.post(() -> listener.done(text, error));
        });
    }

    private int record(short[] pcm) {
        int mono = AudioFormat.CHANNEL_IN_MONO;
        int format = AudioFormat.ENCODING_PCM_16BIT;
        int buffer = Math.max(8192, AudioRecord.getMinBufferSize(RATE, mono, format));
        AudioRecord mic = new AudioRecord(MediaRecorder.AudioSource.VOICE_RECOGNITION,
                RATE, mono, format, buffer);
        try {
            mic.startRecording();
            if (mic.getRecordingState() != AudioRecord.RECORDSTATE_RECORDING)
                throw new IllegalStateException();
            int count = 0;
            while (!stopped && count < pcm.length) {
                int n = mic.read(pcm, count, Math.min(640, pcm.length - count));
                if (n <= 0) throw new IllegalStateException();
                int peak = 0;
                for (int i = count; i < count + n; i++)
                    peak = Math.max(peak, Math.abs((int) pcm[i]));
                level = Math.min(1f, peak / 8000f);
                count += n;
                seconds = count / RATE;
            }
            return count;
        } finally {
            mic.release();
        }
    }
}
