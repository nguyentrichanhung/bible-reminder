package vn.biblereminder.bible_reminder

import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

class MainActivity : FlutterActivity() {
    private val reminder by lazy { ReminderBridge(this) }

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        val messenger = flutterEngine.dartExecutor.binaryMessenger
        MethodChannel(messenger, "vn.biblereminder/usage")
            .setMethodCallHandler(UsageAccessBridge(this))
        MethodChannel(messenger, "vn.biblereminder/reminder")
            .setMethodCallHandler(reminder)
    }

    override fun onRequestPermissionsResult(requestCode: Int, permissions: Array<out String>, grantResults: IntArray) {
        reminder.onRequestPermissionsResult(requestCode, grantResults)
        super.onRequestPermissionsResult(requestCode, permissions, grantResults)
    }

    override fun onDestroy() {
        reminder.onActivityDestroyed()
        super.onDestroy()
    }
}
