package net.gyogy6.deafcomm;

import android.Manifest;
import android.app.Activity;
import android.content.Intent;
import android.content.pm.PackageManager;
import android.graphics.Color;
import android.graphics.Insets;
import android.media.AudioAttributes;
import android.media.AudioFormat;
import android.media.AudioManager;
import android.media.AudioTrack;
import android.net.Uri;
import android.os.Build;
import android.os.Bundle;
import android.os.Handler;
import android.os.Looper;
import android.provider.Settings;
import android.util.Log;
import android.speech.RecognitionListener;
import android.speech.RecognitionSupport;
import android.speech.RecognitionSupportCallback;
import android.speech.RecognizerIntent;
import android.speech.SpeechRecognizer;
import android.speech.tts.TextToSpeech;
import android.speech.tts.UtteranceProgressListener;
import android.speech.tts.Voice;
import android.view.View;
import android.view.WindowInsets;
import android.view.WindowInsetsController;
import android.view.WindowManager;
import android.webkit.JavascriptInterface;
import android.webkit.WebResourceRequest;
import android.webkit.WebResourceResponse;
import android.webkit.WebSettings;
import android.webkit.WebView;
import android.webkit.WebViewClient;
import android.widget.FrameLayout;

import org.json.JSONArray;
import org.json.JSONException;
import org.json.JSONObject;

import java.io.ByteArrayInputStream;
import java.io.File;
import java.io.FileInputStream;
import java.io.FileOutputStream;
import java.io.IOException;
import java.io.InputStream;
import java.io.OutputStream;
import java.nio.charset.StandardCharsets;
import java.util.ArrayList;
import java.util.HashMap;
import java.util.List;
import java.util.Locale;
import java.util.concurrent.atomic.AtomicInteger;

public class MainActivity extends Activity {
    private static final String START = "file:///android_asset/index.html";
    private static final String ASSET_PREFIX = "file:///android_asset/";
    private static final int REQ_MIC = 1;
    private static final long MAX_LISTEN_MS = 60_000;
    private static final int SAMPLE_RATE = 44_100;

    private final Handler main = new Handler(Looper.getMainLooper());
    private WebView web;
    private File dataDir;

    private SpeechRecognizer recognizer;
    private boolean pendingStart;
    private boolean pendingAllowCloud;
    private final Runnable limitStop = () -> {
        if (recognizer != null) recognizer.stopListening();
    };

    private TextToSpeech tts;
    private volatile String ttsState = "init";
    private final AtomicInteger utteranceSeq = new AtomicInteger();

    private AudioTrack alarmTrack;
    private int savedAlarmVolume = -1;
    private final Runnable alarmDone = this::stopAlarm;

    @Override
    protected void onCreate(Bundle state) {
        super.onCreate(state);
        installCrashRecorder();
        File crash = crashFile();
        if (crash.isFile()) {
            showProblem("前回、アプリが止まりました。", readText(crash), crash);
            return;
        }
        try {
            start();
        } catch (Throwable e) {
            showProblem("アプリを起動できませんでした。", Log.getStackTraceString(e), null);
        }
    }


    private File crashFile() {
        return new File(getFilesDir(), "last-problem.txt");
    }

    private static String deviceLine() {
        return "Android " + Build.VERSION.RELEASE + "（API " + Build.VERSION.SDK_INT + "） "
                + Build.MANUFACTURER + " " + Build.MODEL + " / はなすボード";
    }

    private void installCrashRecorder() {
        final Thread.UncaughtExceptionHandler prev = Thread.getDefaultUncaughtExceptionHandler();
        final File f = crashFile();
        Thread.setDefaultUncaughtExceptionHandler((t, e) -> {
            try (OutputStream out = new FileOutputStream(f)) {
                out.write((deviceLine() + "\n" + Log.getStackTraceString(e)).getBytes(StandardCharsets.UTF_8));
            } catch (Throwable ignored) {
            }
            if (prev != null) prev.uncaughtException(t, e);
        });
    }

    private static String readText(File f) {
        try (InputStream in = new FileInputStream(f)) {
            byte[] buf = new byte[(int) Math.min(f.length(), 64_000)];
            int off = 0, n;
            while (off < buf.length && (n = in.read(buf, off, buf.length - off)) > 0) off += n;
            return new String(buf, 0, off, StandardCharsets.UTF_8);
        } catch (IOException e) {
            return "";
        }
    }

    private void showProblem(String title, String detail, File toDelete) {
        getWindow().clearFlags(WindowManager.LayoutParams.FLAG_SECURE);
        android.widget.LinearLayout box = new android.widget.LinearLayout(this);
        box.setOrientation(android.widget.LinearLayout.VERTICAL);
        int pad = (int) (20 * getResources().getDisplayMetrics().density);
        box.setPadding(pad, pad * 2, pad, pad);
        box.setBackgroundColor(Color.rgb(0xF2, 0xEF, 0xE8));

        android.widget.TextView head = new android.widget.TextView(this);
        head.setText(title + "\nこの画面を写真に撮って、作った人に送ってください。");
        head.setTextSize(20);
        head.setTextColor(Color.rgb(0x2A, 0x2D, 0x31));
        box.addView(head);

        android.widget.TextView body = new android.widget.TextView(this);
        body.setText(detail.startsWith("Android") ? detail : deviceLine() + "\n" + detail);
        body.setTextSize(12);
        body.setTypeface(android.graphics.Typeface.MONOSPACE);
        body.setTextColor(Color.rgb(0x2A, 0x2D, 0x31));
        body.setTextIsSelectable(true);
        android.widget.ScrollView sv = new android.widget.ScrollView(this);
        sv.addView(body);
        box.addView(sv, new android.widget.LinearLayout.LayoutParams(
                android.widget.LinearLayout.LayoutParams.MATCH_PARENT, 0, 1f));

        android.widget.Button again = new android.widget.Button(this);
        again.setText("もう一度開く");
        again.setTextSize(20);
        again.setOnClickListener(v -> {
            if (toDelete != null)
                toDelete.delete();
            recreate();
        });
        box.addView(again);
        setContentView(box);
    }

    private void start() {
        setSecure(true);
        dataDir = new File(getFilesDir(), "data");
        dataDir.mkdirs();

        try {
            setupWindow();
        } catch (RuntimeException ignored) {
        }
        WebView.setWebContentsDebuggingEnabled(false);
        web = new WebView(this);
        FrameLayout root = new FrameLayout(this);
        root.setBackgroundColor(Color.WHITE);
        root.addView(web, new FrameLayout.LayoutParams(
                FrameLayout.LayoutParams.MATCH_PARENT, FrameLayout.LayoutParams.MATCH_PARENT));
        setContentView(root);
        root.setOnApplyWindowInsetsListener(this::applyInsets);

        WebSettings s = web.getSettings();
        s.setJavaScriptEnabled(true);
        s.setDomStorageEnabled(true);
        s.setAllowFileAccess(false);
        s.setAllowContentAccess(false);
        s.setAllowFileAccessFromFileURLs(false);
        s.setAllowUniversalAccessFromFileURLs(false);
        s.setGeolocationEnabled(false);
        s.setSupportMultipleWindows(false);
        s.setJavaScriptCanOpenWindowsAutomatically(false);
        s.setSafeBrowsingEnabled(false);
        s.setSupportZoom(false);
        s.setBuiltInZoomControls(false);
        s.setTextZoom(100);
        web.setWebViewClient(new LocalOnlyClient());
        web.addJavascriptInterface(new Bridge(), "Bridge");
        web.loadUrl(START);

        ttsState = "none";
    }

    @Override
    protected void onPause() {
        super.onPause();
        if (recognizer != null) {
            destroyRecognizer();
            emit("rec-error", obj("reason", "paused"));
        }
    }

    @Override
    protected void onResume() {
        super.onResume();
        emit("status", statusJson());
    }

    @Override
    protected void onDestroy() {
        destroyRecognizer();
        stopAlarm();
        if (tts != null) {
            tts.stop();
            tts.shutdown();
            tts = null;
        }
        if (web != null) {
            web.destroy();
            web = null;
        }
        super.onDestroy();
    }

    @Override
    @SuppressWarnings("deprecation")
    public void onBackPressed() {
        if (web == null) {
            super.onBackPressed();
            return;
        }
        web.evaluateJavascript("window.onBack ? window.onBack() : false", v -> {
            if (!"true".equals(v)) moveTaskToBack(true);
        });
    }


    @SuppressWarnings("deprecation")
    private void setupWindow() {
        if (Build.VERSION.SDK_INT >= 30) {
            getWindow().setDecorFitsSystemWindows(false);
            getWindow().setStatusBarColor(Color.WHITE);
            getWindow().setNavigationBarColor(Color.WHITE);
            WindowInsetsController c = getWindow().getInsetsController();
            if (c != null) {
                int light = WindowInsetsController.APPEARANCE_LIGHT_STATUS_BARS
                        | WindowInsetsController.APPEARANCE_LIGHT_NAVIGATION_BARS;
                c.setSystemBarsAppearance(light, light);
            }
        } else {
            getWindow().getDecorView().setSystemUiVisibility(View.SYSTEM_UI_FLAG_LAYOUT_STABLE
                    | View.SYSTEM_UI_FLAG_LAYOUT_FULLSCREEN
                    | View.SYSTEM_UI_FLAG_LAYOUT_HIDE_NAVIGATION);
            getWindow().setStatusBarColor(Color.BLACK);
            getWindow().setNavigationBarColor(Color.BLACK);
        }
    }

    @SuppressWarnings("deprecation")
    private WindowInsets applyInsets(View v, WindowInsets insets) {
        if (Build.VERSION.SDK_INT >= 30) {
            Insets i = insets.getInsets(WindowInsets.Type.systemBars()
                    | WindowInsets.Type.displayCutout()
                    | WindowInsets.Type.ime());
            v.setPadding(i.left, i.top, i.right, i.bottom);
            return WindowInsets.CONSUMED;
        }
        v.setPadding(insets.getSystemWindowInsetLeft(), insets.getSystemWindowInsetTop(),
                insets.getSystemWindowInsetRight(), insets.getSystemWindowInsetBottom());
        return insets.consumeSystemWindowInsets();
    }

    private void setSecure(boolean on) {
        if (on) {
            getWindow().setFlags(WindowManager.LayoutParams.FLAG_SECURE, WindowManager.LayoutParams.FLAG_SECURE);
        } else {
            getWindow().clearFlags(WindowManager.LayoutParams.FLAG_SECURE);
        }
    }

    private static class LocalOnlyClient extends WebViewClient {
        @Override
        public boolean shouldOverrideUrlLoading(WebView view, WebResourceRequest request) {
            return true;
        }

        @Override
        public WebResourceResponse shouldInterceptRequest(WebView view, WebResourceRequest request) {
            String url = request.getUrl().toString();
            if (url.startsWith(ASSET_PREFIX) || url.startsWith("data:") || url.startsWith("blob:")) return null;
            return new WebResourceResponse("text/plain", "UTF-8", 403, "Forbidden",
                    new HashMap<>(), new ByteArrayInputStream(new byte[0]));
        }
    }


    private void emit(String type, JSONObject data) {
        try {
            data.put("type", type);
        } catch (JSONException ignored) {
        }
        final String js = "window.onNative && window.onNative(" + data + ")";
        main.post(() -> {
            if (web != null) web.evaluateJavascript(js, null);
        });
    }

    private static JSONObject obj(Object... kv) {
        JSONObject o = new JSONObject();
        try {
            for (int i = 0; i + 1 < kv.length; i += 2) o.put((String) kv[i], kv[i + 1]);
        } catch (JSONException ignored) {
        }
        return o;
    }

    private JSONObject statusJson() {
        boolean onDevice = Build.VERSION.SDK_INT >= 31 && SpeechRecognizer.isOnDeviceRecognitionAvailable(this);
        String mic;
        if (checkSelfPermission(Manifest.permission.RECORD_AUDIO) == PackageManager.PERMISSION_GRANTED) mic = "granted";
        else mic = "ask";
        return obj("sdk", Build.VERSION.SDK_INT,
                "onDevice", onDevice,
                "anyRecognizer", SpeechRecognizer.isRecognitionAvailable(this),
                "mic", mic,
                "tts", ttsState);
    }


    private Intent jaIntent() {
        Intent i = new Intent(RecognizerIntent.ACTION_RECOGNIZE_SPEECH);
        i.putExtra(RecognizerIntent.EXTRA_LANGUAGE_MODEL, RecognizerIntent.LANGUAGE_MODEL_FREE_FORM);
        i.putExtra(RecognizerIntent.EXTRA_LANGUAGE, "ja-JP");
        i.putExtra(RecognizerIntent.EXTRA_PARTIAL_RESULTS, true);
        i.putExtra(RecognizerIntent.EXTRA_PREFER_OFFLINE, true);
        i.putExtra(RecognizerIntent.EXTRA_MAX_RESULTS, 1);
        i.putExtra(RecognizerIntent.EXTRA_CALLING_PACKAGE, getPackageName());
        return i;
    }

    private void startListeningMain(boolean allowCloud) {
        if (checkSelfPermission(Manifest.permission.RECORD_AUDIO) != PackageManager.PERMISSION_GRANTED) {
            pendingStart = true;
            pendingAllowCloud = allowCloud;
            requestPermissions(new String[]{Manifest.permission.RECORD_AUDIO}, REQ_MIC);
            return;
        }
        destroyRecognizer();
        if (tts != null) tts.stop();

        boolean onDevice = Build.VERSION.SDK_INT >= 31 && SpeechRecognizer.isOnDeviceRecognitionAvailable(this);
        SpeechRecognizer r;
        try {
            if (onDevice) {
                r = SpeechRecognizer.createOnDeviceSpeechRecognizer(this);
            } else if (allowCloud && SpeechRecognizer.isRecognitionAvailable(this)) {
                r = SpeechRecognizer.createSpeechRecognizer(this);
            } else {
                emit("rec-error", obj("reason",
                        SpeechRecognizer.isRecognitionAvailable(this) ? "noOnDevice" : "noRecognizer"));
                return;
            }
        } catch (RuntimeException e) {
            emit("rec-error", obj("reason", "start"));
            return;
        }
        recognizer = r;
        r.setRecognitionListener(new Listener(r));
        try {
            r.startListening(jaIntent());
        } catch (RuntimeException e) {
            destroyRecognizer();
            emit("rec-error", obj("reason", "start"));
            return;
        }
        emit("rec-start", obj("onDevice", onDevice));
        main.postDelayed(limitStop, MAX_LISTEN_MS);
    }

    private void destroyRecognizer() {
        main.removeCallbacks(limitStop);
        SpeechRecognizer r = recognizer;
        recognizer = null;
        if (r != null) {
            try {
                r.cancel();
            } catch (RuntimeException ignored) {
            }
            try {
                r.destroy();
            } catch (RuntimeException ignored) {
            }
        }
    }

    @Override
    public void onRequestPermissionsResult(int requestCode, String[] permissions, int[] results) {
        super.onRequestPermissionsResult(requestCode, permissions, results);
        if (requestCode != REQ_MIC) return;
        boolean granted = results.length > 0 && results[0] == PackageManager.PERMISSION_GRANTED;
        boolean wasPending = pendingStart;
        pendingStart = false;
        if (granted) {
            if (wasPending) startListeningMain(pendingAllowCloud);
        } else {
            boolean blocked = !shouldShowRequestPermissionRationale(Manifest.permission.RECORD_AUDIO);
            emit("rec-error", obj("reason", blocked ? "micBlocked" : "mic"));
        }
        emit("status", statusJson());
    }

    private static String errorReason(int code) {
        switch (code) {
            case 6:
            case 7:
                return "notHeard";
            case 1:
            case 2:
            case 4:
                return "network";
            case 9:
                return "mic";
            case 8:
            case 10:
            case 11:
                return "busy";
            case 12:
            case 13:
                return "language";
            case 3:
                return "audio";
            default:
                return "other" + code;
        }
    }

    private class Listener implements RecognitionListener {
        private final SpeechRecognizer owner;

        Listener(SpeechRecognizer owner) {
            this.owner = owner;
        }

        private boolean current() {
            return owner == recognizer;
        }

        @Override public void onReadyForSpeech(Bundle params) {
            if (current()) emit("rec-ready", new JSONObject());
        }
        @Override public void onBeginningOfSpeech() { }
        @Override public void onRmsChanged(float rmsdB) { }
        @Override public void onBufferReceived(byte[] buffer) { }
        @Override public void onEndOfSpeech() { }
        @Override public void onEvent(int eventType, Bundle params) { }

        @Override
        public void onError(int error) {
            if (!current()) return;
            destroyRecognizer();
            emit("rec-error", obj("reason", errorReason(error)));
        }

        @Override
        public void onPartialResults(Bundle partial) {
            if (!current()) return;
            String t = firstText(partial);
            if (t != null && !t.isEmpty()) emit("rec-partial", obj("text", t));
        }

        @Override
        public void onResults(Bundle results) {
            if (!current()) return;
            String t = firstText(results);
            double conf = -1;
            float[] scores = results.getFloatArray(SpeechRecognizer.CONFIDENCE_SCORES);
            if (scores != null && scores.length > 0) conf = scores[0];
            destroyRecognizer();
            emit("rec-final", obj("text", t == null ? "" : t, "conf", conf));
        }
    }

    private static String firstText(Bundle b) {
        if (b == null) return null;
        ArrayList<String> list = b.getStringArrayList(SpeechRecognizer.RESULTS_RECOGNITION);
        return (list == null || list.isEmpty()) ? null : list.get(0);
    }

    private void checkJaModel() {
        if (Build.VERSION.SDK_INT < 31 || !SpeechRecognizer.isOnDeviceRecognitionAvailable(this)) {
            emit("model", obj("state", "none"));
            return;
        }
        if (Build.VERSION.SDK_INT < 33) {
            emit("model", obj("state", "unknown"));
            return;
        }
        final SpeechRecognizer r;
        try {
            r = SpeechRecognizer.createOnDeviceSpeechRecognizer(this);
        } catch (RuntimeException e) {
            emit("model", obj("state", "unknown"));
            return;
        }
        r.checkRecognitionSupport(jaIntent(), getMainExecutor(), new RecognitionSupportCallback() {
            @Override
            public void onSupportResult(RecognitionSupport s) {
                String st;
                if (hasJa(s.getInstalledOnDeviceLanguages())) st = "installed";
                else if (hasJa(s.getPendingOnDeviceLanguages())) st = "pending";
                else if (hasJa(s.getSupportedOnDeviceLanguages())) st = "downloadable";
                else st = "unsupported";
                emit("model", obj("state", st));
                r.destroy();
            }

            @Override
            public void onError(int error) {
                emit("model", obj("state", "unknown"));
                r.destroy();
            }
        });
    }

    private static boolean hasJa(List<String> tags) {
        if (tags == null) return false;
        for (String t : tags) if (t != null && t.toLowerCase(Locale.ROOT).startsWith("ja")) return true;
        return false;
    }

    private void downloadJaModel() {
        if (Build.VERSION.SDK_INT < 33 || !SpeechRecognizer.isOnDeviceRecognitionAvailable(this)) {
            emit("model-download", obj("ok", false));
            return;
        }
        try {
            SpeechRecognizer r = SpeechRecognizer.createOnDeviceSpeechRecognizer(this);
            r.triggerModelDownload(jaIntent());
            main.postDelayed(r::destroy, 5_000);
            emit("model-download", obj("ok", true));
        } catch (RuntimeException e) {
            emit("model-download", obj("ok", false));
        }
    }


    private void onTtsInit(int status) {
        if (tts == null) return;
        if (status != TextToSpeech.SUCCESS) {
            ttsState = "none";
            emit("status", statusJson());
            return;
        }
        tts.setAudioAttributes(new AudioAttributes.Builder()
                .setUsage(AudioAttributes.USAGE_MEDIA)
                .setContentType(AudioAttributes.CONTENT_TYPE_SPEECH)
                .build());
        tts.setOnUtteranceProgressListener(new UtteranceProgressListener() {
            @Override public void onStart(String id) { emit("tts-start", obj("id", id)); }
            @Override public void onDone(String id) { emit("tts-done", obj("id", id)); }
            @Override @SuppressWarnings("deprecation")
            public void onError(String id) { emit("tts-done", obj("id", id, "error", true)); }
            @Override public void onError(String id, int code) { emit("tts-done", obj("id", id, "error", true)); }
            @Override public void onStop(String id, boolean interrupted) { emit("tts-done", obj("id", id)); }
            @Override public void onRangeStart(String id, int start, int end, int frame) {
                emit("tts-range", obj("id", id, "start", start, "end", end));
            }
        });
        int r = tts.setLanguage(Locale.JAPAN);
        if (r == TextToSpeech.LANG_MISSING_DATA || r == TextToSpeech.LANG_NOT_SUPPORTED) ttsState = "missing";
        else ttsState = offlineJaVoices().isEmpty() ? "noOffline" : "ok";
        emit("status", statusJson());
    }

    private List<Voice> jaVoices(boolean offlineOnly) {
        List<Voice> out = new ArrayList<>();
        if (tts == null) return out;
        java.util.Set<Voice> all;
        try {
            all = tts.getVoices();
        } catch (RuntimeException e) {
            return out;
        }
        if (all == null) return out;
        for (Voice v : all) {
            if (v.getLocale() == null || !"ja".equals(v.getLocale().getLanguage())) continue;
            if (v.getFeatures() != null && v.getFeatures().contains(TextToSpeech.Engine.KEY_FEATURE_NOT_INSTALLED)) continue;
            if (offlineOnly && v.isNetworkConnectionRequired()) continue;
            out.add(v);
        }
        out.sort((a, b) -> b.getQuality() - a.getQuality());
        return out;
    }

    private List<Voice> offlineJaVoices() {
        return jaVoices(true);
    }

    private void speakMain(String id, String text, float rate, String voiceName, boolean allowCloud) {
        if (tts == null || !("ok".equals(ttsState) || ("noOffline".equals(ttsState) && allowCloud))) {
            emit("tts-done", obj("id", id, "error", true, "reason", "unavailable"));
            return;
        }
        List<Voice> voices = jaVoices(!allowCloud);
        Voice chosen = null;
        for (Voice v : voices) if (v.getName().equals(voiceName)) chosen = v;
        if (chosen == null && !voices.isEmpty()) chosen = voices.get(0);
        if (chosen == null) {
            emit("tts-done", obj("id", id, "error", true, "reason", "unavailable"));
            return;
        }
        tts.setVoice(chosen);
        tts.setSpeechRate(Math.max(0.5f, Math.min(2.0f, rate)));
        tts.speak(text, TextToSpeech.QUEUE_FLUSH, null, id);
    }

    private String voicesJson(boolean allowCloud) {
        JSONArray a = new JSONArray();
        for (Voice v : jaVoices(!allowCloud)) {
            a.put(obj("name", v.getName(), "online", v.isNetworkConnectionRequired()));
        }
        return a.toString();
    }


    private void playAlarm() {
        stopAlarm();
        AudioManager am = (AudioManager) getSystemService(AUDIO_SERVICE);
        try {
            savedAlarmVolume = am.getStreamVolume(AudioManager.STREAM_ALARM);
            am.setStreamVolume(AudioManager.STREAM_ALARM, am.getStreamMaxVolume(AudioManager.STREAM_ALARM), 0);
        } catch (RuntimeException e) {
            savedAlarmVolume = -1;
        }
        short[] pcm = makeBeeps(3);
        try {
            alarmTrack = new AudioTrack.Builder()
                    .setAudioAttributes(new AudioAttributes.Builder()
                            .setUsage(AudioAttributes.USAGE_ALARM)
                            .setContentType(AudioAttributes.CONTENT_TYPE_SONIFICATION)
                            .build())
                    .setAudioFormat(new AudioFormat.Builder()
                            .setEncoding(AudioFormat.ENCODING_PCM_16BIT)
                            .setSampleRate(SAMPLE_RATE)
                            .setChannelMask(AudioFormat.CHANNEL_OUT_MONO)
                            .build())
                    .setBufferSizeInBytes(pcm.length * 2)
                    .setTransferMode(AudioTrack.MODE_STATIC)
                    .build();
            alarmTrack.write(pcm, 0, pcm.length);
            alarmTrack.play();
        } catch (RuntimeException e) {
            stopAlarm();
            return;
        }
        main.postDelayed(alarmDone, pcm.length * 1000L / SAMPLE_RATE + 300);
    }

    private void stopAlarm() {
        main.removeCallbacks(alarmDone);
        if (alarmTrack != null) {
            try {
                alarmTrack.stop();
            } catch (RuntimeException ignored) {
            }
            alarmTrack.release();
            alarmTrack = null;
        }
        if (savedAlarmVolume >= 0) {
            try {
                AudioManager am = (AudioManager) getSystemService(AUDIO_SERVICE);
                am.setStreamVolume(AudioManager.STREAM_ALARM, savedAlarmVolume, 0);
            } catch (RuntimeException ignored) {
            }
            savedAlarmVolume = -1;
        }
    }

    private static short[] makeBeeps(int times) {
        double beep = 0.9, gap = 0.35, step = 0.15;
        int total = (int) (times * (beep + gap) * SAMPLE_RATE);
        short[] out = new short[total];
        double phase = 0;
        for (int i = 0; i < total; i++) {
            double t = (double) i / SAMPLE_RATE;
            double local = t % (beep + gap);
            double v = 0;
            if (local < beep) {
                double freq = ((int) (local / step)) % 2 == 0 ? 1000 : 1500;
                phase += 2 * Math.PI * freq / SAMPLE_RATE;
                double env = Math.min(1, Math.min(local / 0.01, (beep - local) / 0.01));
                v = (Math.sin(phase) + 0.3 * Math.sin(3 * phase)) * 0.7 * env;
            }
            out[i] = (short) Math.max(-32767, Math.min(32767, v * 32767));
        }
        return out;
    }


    private File safeFile(String name) {
        if (name == null || !name.matches("[a-z0-9_-][a-z0-9_.-]{0,63}")) return null;
        return new File(dataDir, name);
    }

    private String readFile(String name) {
        File f = safeFile(name);
        if (f == null || !f.isFile()) return null;
        try (InputStream in = new FileInputStream(f)) {
            byte[] buf = new byte[(int) f.length()];
            int off = 0;
            while (off < buf.length) {
                int n = in.read(buf, off, buf.length - off);
                if (n < 0) break;
                off += n;
            }
            return new String(buf, 0, off, StandardCharsets.UTF_8);
        } catch (IOException e) {
            return null;
        }
    }

    private boolean writeFile(String name, String content) {
        File f = safeFile(name);
        if (f == null || content == null) return false;
        File tmp = new File(dataDir, name + ".tmp");
        try (OutputStream out = new FileOutputStream(tmp)) {
            out.write(content.getBytes(StandardCharsets.UTF_8));
            out.flush();
        } catch (IOException e) {
            tmp.delete();
            return false;
        }
        return tmp.renameTo(f);
    }

    private void openIntent(Intent i) {
        try {
            i.addFlags(Intent.FLAG_ACTIVITY_NEW_TASK);
            startActivity(i);
        } catch (RuntimeException e) {
            emit("open-failed", new JSONObject());
        }
    }


    private class Bridge {
        @JavascriptInterface public String status() { return statusJson().toString(); }

        @JavascriptInterface public void startListening(boolean allowCloud) { main.post(() -> startListeningMain(allowCloud)); }
        @JavascriptInterface public void stopListening() {
            main.post(() -> { if (recognizer != null) recognizer.stopListening(); });
        }
        @JavascriptInterface public void cancelListening() { main.post(MainActivity.this::destroyRecognizer); }
        @JavascriptInterface public void checkJaModel() { main.post(MainActivity.this::checkJaModel); }
        @JavascriptInterface public void downloadJaModel() { main.post(MainActivity.this::downloadJaModel); }

        @JavascriptInterface public String speak(String text, float rate, String voice, boolean allowCloud) {
            final String id = "u" + utteranceSeq.incrementAndGet();
            main.post(() -> speakMain(id, text, rate, voice, allowCloud));
            return id;
        }
        @JavascriptInterface public void stopSpeaking() { main.post(() -> { if (tts != null) tts.stop(); }); }
        @JavascriptInterface public String voices(boolean allowCloud) {
            final String[] out = {"[]"};
            final Object lock = new Object();
            synchronized (lock) {
                main.post(() -> {
                    synchronized (lock) {
                        out[0] = voicesJson(allowCloud);
                        lock.notifyAll();
                    }
                });
                try {
                    lock.wait(2_000);
                } catch (InterruptedException ignored) {
                }
            }
            return out[0];
        }

        @JavascriptInterface public void playAlarm() { main.post(MainActivity.this::playAlarm); }
        @JavascriptInterface public void stopAlarm() { main.post(MainActivity.this::stopAlarm); }
        @JavascriptInterface public void setSecure(boolean on) { main.post(() -> MainActivity.this.setSecure(on)); }

        @JavascriptInterface public void openTtsSettings() {
            main.post(() -> openIntent(new Intent("com.android.settings.TTS_SETTINGS")));
        }
        @JavascriptInterface public void openAppSettings() {
            main.post(() -> openIntent(new Intent(Settings.ACTION_APPLICATION_DETAILS_SETTINGS,
                    Uri.fromParts("package", getPackageName(), null))));
        }

        @JavascriptInterface public String read(String name) { return readFile(name); }
        @JavascriptInterface public boolean write(String name, String content) { return writeFile(name, content); }
        @JavascriptInterface public void remove(String name) {
            File f = safeFile(name);
            if (f != null) f.delete();
        }
        @JavascriptInterface public String list() {
            JSONArray a = new JSONArray();
            String[] names = dataDir.list();
            if (names != null) for (String n : names) if (!n.endsWith(".tmp")) a.put(n);
            return a.toString();
        }
    }
}
