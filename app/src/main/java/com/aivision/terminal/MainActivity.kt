package com.aivision.terminal

import android.Manifest
import android.app.Activity
import android.content.Intent
import android.content.pm.PackageManager
import android.media.projection.MediaProjectionConfig
import android.media.projection.MediaProjectionManager
import android.net.Uri
import android.os.Build
import android.os.Bundle
import android.os.PowerManager
import android.provider.Settings
import android.view.View
import android.widget.AdapterView
import android.widget.ArrayAdapter
import android.widget.Button
import android.widget.Spinner
import android.widget.TextView
import android.widget.Toast
import androidx.activity.enableEdgeToEdge
import androidx.activity.result.contract.ActivityResultContracts
import androidx.appcompat.app.AppCompatActivity
import androidx.core.content.ContextCompat

class MainActivity : AppCompatActivity() {

    private lateinit var tvStatus: TextView
    private lateinit var tvPermHint: TextView
    private lateinit var spinnerPlatform: Spinner
    private lateinit var prefs: OverlayPreferences

    private val screenCaptureLauncher =
        registerForActivityResult(ActivityResultContracts.StartActivityForResult()) { result ->
            if (result.resultCode == Activity.RESULT_OK && result.data != null) {
                val serviceIntent = Intent(this, OverlayService::class.java).apply {
                    action = OverlayService.ACTION_START_PROJECTION
                    putExtra(OverlayService.EXTRA_RESULT_CODE, result.resultCode)
                    putExtra(OverlayService.EXTRA_RESULT_DATA, result.data)
                    putExtra(OverlayService.EXTRA_PLATFORM_ID, prefs.selectedPlatformId)
                }
                if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
                    startForegroundService(serviceIntent)
                } else {
                    startService(serviceIntent)
                }
                updateStatusLabel(true)
            } else {
                Toast.makeText(this, "تم إلغاء إذن التقاط الشاشة", Toast.LENGTH_SHORT).show()
            }
        }

    private val notifPermLauncher =
        registerForActivityResult(ActivityResultContracts.RequestPermission()) { isGranted ->
            if (!isGranted) {
                Toast.makeText(this, "يُنصح بتفعيل الإشعارات لإبقاء الخدمة مستقرة", Toast.LENGTH_SHORT).show()
            }
            refreshPermissionHint()
        }

    override fun onCreate(savedInstanceState: Bundle?) {
        enableEdgeToEdge()
        super.onCreate(savedInstanceState)
        setContentView(R.layout.activity_main)
        prefs = OverlayPreferences(this)

        tvStatus = findViewById(R.id.tvStatus)
        tvPermHint = findViewById(R.id.tvPermHint)
        spinnerPlatform = findViewById(R.id.spinnerPlatform)

        setupPlatformSpinner()
        requestNotificationPermissionIfNeeded()

        findViewById<Button>(R.id.btnOverlayPerm).setOnClickListener {
            if (!Settings.canDrawOverlays(this)) {
                val intent = Intent(
                    Settings.ACTION_MANAGE_OVERLAY_PERMISSION,
                    Uri.parse("package:$packageName")
                )
                startActivity(intent)
            } else {
                Toast.makeText(this, "إذن الظهور فوق التطبيقات مفعّل بالفعل", Toast.LENGTH_SHORT).show()
            }
        }

        findViewById<Button>(R.id.btnBatteryPerm).setOnClickListener {
            val pm = getSystemService(POWER_SERVICE) as PowerManager
            if (!pm.isIgnoringBatteryOptimizations(packageName)) {
                val intent = Intent(
                    Settings.ACTION_REQUEST_IGNORE_BATTERY_OPTIMIZATIONS,
                    Uri.parse("package:$packageName")
                )
                runCatching { startActivity(intent) }
            } else {
                Toast.makeText(this, "التطبيق مستثنى من تحسين البطارية بالفعل", Toast.LENGTH_SHORT).show()
            }
        }

        findViewById<Button>(R.id.btnStartHud).setOnClickListener {
            if (!Settings.canDrawOverlays(this)) {
                Toast.makeText(this, "فعّل إذن الظهور فوق التطبيقات أولًا", Toast.LENGTH_SHORT).show()
                return@setOnClickListener
            }
            val mgr = getSystemService(MEDIA_PROJECTION_SERVICE) as MediaProjectionManager
            val captureIntent = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.UPSIDE_DOWN_CAKE) {
                mgr.createScreenCaptureIntent(MediaProjectionConfig.createConfigForDefaultDisplay())
            } else {
                mgr.createScreenCaptureIntent()
            }
            screenCaptureLauncher.launch(captureIntent)
        }

        findViewById<Button>(R.id.btnStopHud).setOnClickListener {
            stopService(Intent(this, OverlayService::class.java))
            updateStatusLabel(false)
        }
    }

    override fun onResume() {
        super.onResume()
        updateStatusLabel(OverlayService.isRunning)
        refreshPermissionHint()
    }

    private fun setupPlatformSpinner() {
        val names = TradingPlatformProfile.ALL.map { it.displayName }
        val adapter = ArrayAdapter(this, android.R.layout.simple_spinner_dropdown_item, names)
        spinnerPlatform.adapter = adapter
        val savedIdx = TradingPlatformProfile.ALL.indexOfFirst { it.id == prefs.selectedPlatformId }
        if (savedIdx >= 0) spinnerPlatform.setSelection(savedIdx)

        spinnerPlatform.onItemSelectedListener = object : AdapterView.OnItemSelectedListener {
            override fun onItemSelected(parent: AdapterView<*>?, view: View?, position: Int, id: Long) {
                val chosen = TradingPlatformProfile.ALL[position]
                prefs.selectedPlatformId = chosen.id
                if (OverlayService.isRunning) {
                    val i = Intent(this@MainActivity, OverlayService::class.java).apply {
                        action = OverlayService.ACTION_SET_PLATFORM
                        putExtra(OverlayService.EXTRA_PLATFORM_ID, chosen.id)
                    }
                    startService(i)
                }
            }
            override fun onNothingSelected(parent: AdapterView<*>?) {}
        }
    }

    private fun updateStatusLabel(running: Boolean) {
        val platform = TradingPlatformProfile.byId(prefs.selectedPlatformId).displayName
        tvStatus.text = if (running) {
            "الحالة: النافذة العائمة تعمل فوق ($platform)"
        } else {
            "الحالة: متوقف"
        }
    }

    private fun refreshPermissionHint() {
        val overlayOk = Settings.canDrawOverlays(this)
        val notifOk = Build.VERSION.SDK_INT < Build.VERSION_CODES.TIRAMISU ||
            ContextCompat.checkSelfPermission(this, Manifest.permission.POST_NOTIFICATIONS) ==
            PackageManager.PERMISSION_GRANTED
        tvPermHint.text = "الظهور فوق التطبيقات: ${if (overlayOk) "مفعّل" else "مطلوب"} · الإشعارات: ${if (notifOk) "مفعّلة" else "مطلوبة"}"
    }

    private fun requestNotificationPermissionIfNeeded() {
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU) {
            if (ContextCompat.checkSelfPermission(this, Manifest.permission.POST_NOTIFICATIONS)
                != PackageManager.PERMISSION_GRANTED
            ) {
                notifPermLauncher.launch(Manifest.permission.POST_NOTIFICATIONS)
            }
        }
    }
}
