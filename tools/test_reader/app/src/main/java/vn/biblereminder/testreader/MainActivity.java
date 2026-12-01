package vn.biblereminder.testreader;

import android.app.Activity;
import android.os.Bundle;
import android.os.Handler;
import android.widget.TextView;

public class MainActivity extends Activity {
    @Override public void onCreate(Bundle state) {
        super.onCreate(state);
        TextView text = new TextView(this);
        text.setTextSize(32);
        setContentView(text);
        long started = android.os.SystemClock.elapsedRealtime();
        Handler handler = new Handler();
        Runnable update = new Runnable() {
            @Override public void run() {
                text.setText("Reading: " + (android.os.SystemClock.elapsedRealtime() - started) / 1000 + " s");
                handler.postDelayed(this, 1000);
            }
        };
        handler.post(update);
    }
}
