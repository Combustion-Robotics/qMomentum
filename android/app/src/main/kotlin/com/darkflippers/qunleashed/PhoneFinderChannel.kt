package com.darkflippers.qunleashed

import android.app.Activity
import android.content.ActivityNotFoundException
import android.content.Context
import android.content.Intent
import android.hardware.camera2.CameraAccessException
import android.hardware.camera2.CameraCharacteristics
import android.hardware.camera2.CameraManager
import android.media.RingtoneManager
import android.net.Uri
import android.os.Build
import android.os.Handler
import android.os.Looper
import android.util.Log
import com.darkflippers.qunleashed.widget.HomeWidgetChannel
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

/**
 * What Phone Finder needs of Android and no plugin here gives: the system's
 * sound picker, and the flashlight. The Dart half is
 * lib/services/phone_finder/ringer.dart.
 *
 * Attached to the process's engine and not to the activity: the flashlight
 * blinks while the phone rings in a pocket, with no activity.
 */
object PhoneFinderChannel {
    private const val TAG = "PhoneFinder"
    private const val PICK_SOUND = 7301
    private const val BLINK_MS = 400L

    private val handler = Handler(Looper.getMainLooper())
    private var channel: MethodChannel? = null
    private var pending: MethodChannel.Result? = null
    private var blink: Runnable? = null

    fun attach(context: Context, engine: FlutterEngine) {
        if (channel != null) return
        val appContext = context.applicationContext
        channel = MethodChannel(engine.dartExecutor.binaryMessenger, "qunleashed/phone_finder").apply {
            setMethodCallHandler { call, result ->
                when (call.method) {
                    "pickSound" -> pickSound(call.arguments as? String, result)
                    "blink" -> {
                        if (call.arguments == true) startBlinking(appContext) else stopBlinking(appContext)
                        result.success(null)
                    }
                    else -> result.notImplemented()
                }
            }
        }
    }

    private fun pickSound(current: String?, result: MethodChannel.Result) {
        val activity = HomeWidgetChannel.activity
        if (activity == null || pending != null) {
            result.error("unavailable", "No activity, or already picking", null)
            return
        }
        val alarm = RingtoneManager.getDefaultUri(RingtoneManager.TYPE_ALARM)
        val intent = Intent(RingtoneManager.ACTION_RINGTONE_PICKER)
            .putExtra(RingtoneManager.EXTRA_RINGTONE_TYPE, RingtoneManager.TYPE_ALL)
            .putExtra(RingtoneManager.EXTRA_RINGTONE_SHOW_SILENT, false)
            .putExtra(RingtoneManager.EXTRA_RINGTONE_SHOW_DEFAULT, true)
            .putExtra(RingtoneManager.EXTRA_RINGTONE_DEFAULT_URI, alarm)
            .putExtra(RingtoneManager.EXTRA_RINGTONE_EXISTING_URI, current?.let(Uri::parse) ?: alarm)
        pending = result
        try {
            @Suppress("DEPRECATION")
            activity.startActivityForResult(intent, PICK_SOUND)
        } catch (error: ActivityNotFoundException) {
            pending = null
            result.error("unavailable", error.message, null)
        }
    }

    /** True when the result was the picker's. */
    fun onActivityResult(activity: Activity, requestCode: Int, resultCode: Int, data: Intent?): Boolean {
        if (requestCode != PICK_SOUND) return false
        val result = pending ?: return true
        pending = null
        val uri = if (resultCode == Activity.RESULT_OK && data != null) soundExtra(data) else null
        if (uri == null) {
            result.success(null)
            return true
        }
        val name = runCatching { RingtoneManager.getRingtone(activity, uri)?.getTitle(activity) }.getOrNull()
        result.success(mapOf("uri" to uri.toString(), "name" to name))
        return true
    }

    private fun soundExtra(data: Intent): Uri? =
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU) {
            data.getParcelableExtra(RingtoneManager.EXTRA_RINGTONE_PICKED_URI, Uri::class.java)
        } else {
            @Suppress("DEPRECATION")
            data.getParcelableExtra(RingtoneManager.EXTRA_RINGTONE_PICKED_URI)
        }

    private fun startBlinking(context: Context) {
        if (blink != null) return
        val manager = context.getSystemService(Context.CAMERA_SERVICE) as? CameraManager ?: return
        val camera = flashCamera(manager) ?: return
        val step = object : Runnable {
            private var on = false

            override fun run() {
                on = !on
                setTorch(manager, camera, on)
                handler.postDelayed(this, BLINK_MS)
            }
        }
        blink = step
        step.run()
    }

    private fun stopBlinking(context: Context) {
        handler.removeCallbacks(blink ?: return)
        blink = null
        val manager = context.getSystemService(Context.CAMERA_SERVICE) as? CameraManager ?: return
        setTorch(manager, flashCamera(manager) ?: return, false)
    }

    // The torch needs no camera permission. It is refused while another app has
    // the camera open, and the next blink simply tries again.
    private fun setTorch(manager: CameraManager, camera: String, on: Boolean) {
        try {
            manager.setTorchMode(camera, on)
        } catch (error: CameraAccessException) {
            Log.d(TAG, "Torch refused: ${error.message}")
        } catch (error: IllegalArgumentException) {
            Log.d(TAG, "Torch gone: ${error.message}")
        }
    }

    private fun flashCamera(manager: CameraManager): String? = try {
        manager.cameraIdList.firstOrNull {
            manager.getCameraCharacteristics(it)
                .get(CameraCharacteristics.FLASH_INFO_AVAILABLE) == true
        }
    } catch (error: CameraAccessException) {
        Log.d(TAG, "No flashlight: ${error.message}")
        null
    }
}
