package com.devasenan134.mybudget

import android.content.Context
import android.content.Intent
import android.os.Bundle
import androidx.activity.result.contract.ActivityResultContracts
import io.flutter.embedding.android.FlutterFragmentActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

// A FragmentActivity so local_auth can show the fingerprint and PIN prompt.
class MainActivity : FlutterFragmentActivity() {
    private var launch: MethodChannel? = null
    private var autoBackup: AutoBackup? = null
    private val backupFile = registerForActivityResult(
        ActivityResultContracts.CreateDocument("application/json"),
    ) { autoBackup?.chosen(it) }

    /** The add request this activity started with, until Flutter asks. */
    private var initialAdd: String? = null

    override fun onCreate(savedInstanceState: Bundle?) {
        // A recreated activity (rotation, theme) must not replay the request.
        if (savedInstanceState == null) initialAdd = intent?.getStringExtra(EXTRA_ADD)
        super.onCreate(savedInstanceState)
    }

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        val messenger = flutterEngine.dartExecutor.binaryMessenger
        MethodChannel(messenger, "mybudget/app_updates")
            .setMethodCallHandler(AppUpdates(this))
        MethodChannel(messenger, "mybudget/bank_alerts")
            .setMethodCallHandler(BankAlertsChannel(this))
        autoBackup = AutoBackup(this) { backupFile.launch(it) }
        MethodChannel(messenger, "mybudget/auto_backup").setMethodCallHandler(autoBackup)
        MethodChannel(messenger, "mybudget/app_icon")
            .setMethodCallHandler(AppIcon(applicationContext))
        MethodChannel(messenger, "mybudget/widgets").setMethodCallHandler { call, result ->
            if (call.method == "update") {
                BalanceWidget.save(
                    applicationContext,
                    call.argument<String>("label") ?: "",
                    call.argument<String>("balance") ?: "",
                    call.argument<String>("detail") ?: "",
                )
                result.success(null)
            } else {
                result.notImplemented()
            }
        }
        launch = MethodChannel(messenger, "mybudget/launch").apply {
            setMethodCallHandler { call, result ->
                if (call.method == "initial") {
                    result.success(initialAdd)
                    initialAdd = null
                } else {
                    result.notImplemented()
                }
            }
        }
    }

    override fun onNewIntent(intent: Intent) {
        super.onNewIntent(intent)
        setIntent(intent)
        intent.getStringExtra(EXTRA_ADD)?.let { launch?.invokeMethod("add", it) }
    }

    companion object {
        /**
         * "expense", "income" or "transfer" opens the new-transaction sheet;
         * "alerts" opens the bank alert inbox.
         */
        const val EXTRA_ADD = "margin.add"

        fun addIntent(context: Context, kind: String): Intent =
            Intent(context, MainActivity::class.java)
                .setAction("${context.packageName}.ADD_${kind.uppercase()}")
                .putExtra(EXTRA_ADD, kind)
                .addFlags(Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_SINGLE_TOP)
    }
}
