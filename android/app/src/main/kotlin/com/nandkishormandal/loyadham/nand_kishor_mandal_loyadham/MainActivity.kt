package com.nandkishormandal.loyadham.nand_kishor_mandal_loyadham

import android.Manifest
import android.app.Activity
import android.app.KeyguardManager
import android.content.Context
import android.content.Intent
import android.content.pm.PackageManager
import android.graphics.Bitmap
import android.graphics.BitmapFactory
import android.graphics.Matrix
import android.graphics.PointF
import android.hardware.biometrics.BiometricPrompt
import android.media.AudioAttributes
import android.media.ExifInterface
import android.media.FaceDetector
import android.media.MediaPlayer
import android.media.MediaRecorder
import android.net.Uri
import android.os.Build
import android.os.CancellationSignal
import android.os.PowerManager
import android.provider.Settings
import androidx.core.app.ActivityCompat
import androidx.core.content.ContextCompat
import androidx.core.content.FileProvider
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel
import java.io.ByteArrayInputStream
import java.io.ByteArrayOutputStream
import java.io.File
import kotlin.math.min
import kotlin.math.roundToInt

class MainActivity : FlutterActivity() {
    private val channelName = "mandal/device_settings"
    private val voiceChannelName = "mandal/voice_note"
    private val photoChannelName = "mandal/photo_processor"
    private val updaterChannelName = "mandal/app_updater"
    private val reqCodeBiometric = 9401
    private val reqCodeRecordAudio = 9402

    private var pendingBiometricResult: MethodChannel.Result? = null
    private var pendingAudioPermResult: MethodChannel.Result? = null

    private var mediaRecorder: MediaRecorder? = null
    private var currentRecordFile: String? = null
    private var mediaPlayer: MediaPlayer? = null

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, channelName)
            .setMethodCallHandler { call, result ->
                when (call.method) {
                    "isIgnoringBatteryOptimizations" -> {
                        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.M) {
                            val pm = getSystemService(Context.POWER_SERVICE) as PowerManager
                            result.success(pm.isIgnoringBatteryOptimizations(packageName))
                        } else {
                            result.success(true)
                        }
                    }
                    "requestIgnoreBatteryOptimizations" -> {
                        try {
                            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.M) {
                                val intent = Intent(
                                    Settings.ACTION_REQUEST_IGNORE_BATTERY_OPTIMIZATIONS,
                                    Uri.parse("package:$packageName")
                                )
                                startActivity(intent)
                                result.success(true)
                            } else {
                                result.success(true)
                            }
                        } catch (_: Exception) {
                            try {
                                val fallback = Intent(Settings.ACTION_IGNORE_BATTERY_OPTIMIZATION_SETTINGS)
                                startActivity(fallback)
                                result.success(true)
                            } catch (_: Exception) {
                                val details = Intent(
                                    Settings.ACTION_APPLICATION_DETAILS_SETTINGS,
                                    Uri.parse("package:$packageName")
                                )
                                startActivity(details)
                                result.success(true)
                            }
                        }
                    }
                    "openAppNotificationSettings" -> {
                        try {
                            val intent = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
                                Intent(Settings.ACTION_APP_NOTIFICATION_SETTINGS).apply {
                                    putExtra(Settings.EXTRA_APP_PACKAGE, packageName)
                                }
                            } else {
                                Intent(
                                    Settings.ACTION_APPLICATION_DETAILS_SETTINGS,
                                    Uri.parse("package:$packageName")
                                )
                            }
                            startActivity(intent)
                            result.success(true)
                        } catch (_: Exception) {
                            result.success(false)
                        }
                    }
                    "authenticateBiometric" -> {
                        val title = call.argument<String>("title") ?: "Main Admin Lock"
                        val subtitle = call.argument<String>("subtitle") ?: "Unlock with Fingerprint, Face ID, or PIN"
                        authenticateDevice(title, subtitle, result)
                    }
                    else -> result.notImplemented()
                }
            }

        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, voiceChannelName)
            .setMethodCallHandler { call, result ->
                when (call.method) {
                    "startRecording" -> {
                        if (ContextCompat.checkSelfPermission(this, Manifest.permission.RECORD_AUDIO)
                            != PackageManager.PERMISSION_GRANTED
                        ) {
                            pendingAudioPermResult = result
                            ActivityCompat.requestPermissions(
                                this,
                                arrayOf(Manifest.permission.RECORD_AUDIO),
                                reqCodeRecordAudio
                            )
                        } else {
                            startVoiceRecording(result)
                        }
                    }
                    "stopRecording" -> stopVoiceRecording(result)
                    "playAudioUrl" -> {
                        val url = call.argument<String>("url") ?: ""
                        playAudioFromUrl(url, result)
                    }
                    "stopAudio" -> {
                        try {
                            mediaPlayer?.stop()
                            mediaPlayer?.release()
                        } catch (_: Exception) {}
                        mediaPlayer = null
                        result.success(true)
                    }
                    else -> result.notImplemented()
                }
            }

        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, photoChannelName)
            .setMethodCallHandler { call, result ->
                if (call.method == "processProfilePhoto") {
                    val bytes = call.argument<ByteArray>("bytes")
                    if (bytes == null || bytes.isEmpty()) {
                        result.success(bytes)
                    } else {
                        Thread {
                            val out = processProfilePhotoBytes(bytes)
                            runOnUiThread { result.success(out) }
                        }.start()
                    }
                } else {
                    result.notImplemented()
                }
            }

        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, updaterChannelName)
            .setMethodCallHandler { call, result ->
                when (call.method) {
                    "installApk" -> {
                        val path = call.argument<String>("path") ?: ""
                        result.success(installApkFile(path))
                    }
                    else -> result.notImplemented()
                }
            }
    }

    private fun authenticateDevice(title: String, subtitle: String, result: MethodChannel.Result) {
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.P) {
            try {
                val builder = BiometricPrompt.Builder(this)
                    .setTitle(title)
                    .setSubtitle(subtitle)
                if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.R) {
                    builder.setAllowedAuthenticators(
                        android.hardware.biometrics.BiometricManager.Authenticators.BIOMETRIC_STRONG or
                            android.hardware.biometrics.BiometricManager.Authenticators.BIOMETRIC_WEAK or
                            android.hardware.biometrics.BiometricManager.Authenticators.DEVICE_CREDENTIAL
                    )
                } else {
                    @Suppress("DEPRECATION")
                    builder.setNegativeButton("PIN / Cancel", mainExecutor) { _, _ ->
                        launchKeyguardFallback(title, subtitle, result)
                    }
                }
                val prompt = builder.build()
                prompt.authenticate(
                    CancellationSignal(),
                    mainExecutor,
                    object : BiometricPrompt.AuthenticationCallback() {
                        override fun onAuthenticationSucceeded(res: BiometricPrompt.AuthenticationResult?) {
                            result.success(true)
                        }

                        override fun onAuthenticationError(errorCode: Int, errString: CharSequence?) {
                            if (Build.VERSION.SDK_INT < Build.VERSION_CODES.R) {
                                launchKeyguardFallback(title, subtitle, result)
                            } else {
                                result.success(false)
                            }
                        }
                    }
                )
                return
            } catch (_: Exception) {}
        }
        launchKeyguardFallback(title, subtitle, result)
    }

    private fun launchKeyguardFallback(title: String, subtitle: String, result: MethodChannel.Result) {
        val km = getSystemService(Context.KEYGUARD_SERVICE) as KeyguardManager
        if (!km.isDeviceSecure) {
            result.success(true)
            return
        }
        @Suppress("DEPRECATION")
        val intent = km.createConfirmDeviceCredentialIntent(title, subtitle)
        if (intent != null) {
            pendingBiometricResult = result
            @Suppress("DEPRECATION")
            startActivityForResult(intent, reqCodeBiometric)
        } else {
            result.success(true)
        }
    }

    @Suppress("DEPRECATION")
    override fun onActivityResult(requestCode: Int, resultCode: Int, data: Intent?) {
        if (requestCode == reqCodeBiometric) {
            pendingBiometricResult?.success(resultCode == Activity.RESULT_OK)
            pendingBiometricResult = null
            return
        }
        super.onActivityResult(requestCode, resultCode, data)
    }

    override fun onRequestPermissionsResult(
        requestCode: Int,
        permissions: Array<out String>,
        grantResults: IntArray
    ) {
        if (requestCode == reqCodeRecordAudio) {
            val res = pendingAudioPermResult
            pendingAudioPermResult = null
            if (res != null) {
                if (grantResults.isNotEmpty() && grantResults[0] == PackageManager.PERMISSION_GRANTED) {
                    startVoiceRecording(res)
                } else {
                    res.success(null)
                }
            }
            return
        }
        super.onRequestPermissionsResult(requestCode, permissions, grantResults)
    }

    private fun startVoiceRecording(result: MethodChannel.Result) {
        try {
            mediaRecorder?.release()
            val outFile = File(cacheDir, "voice_${System.currentTimeMillis()}.m4a")
            currentRecordFile = outFile.absolutePath
            val rec = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S) {
                MediaRecorder(this)
            } else {
                @Suppress("DEPRECATION")
                MediaRecorder()
            }
            rec.setAudioSource(MediaRecorder.AudioSource.MIC)
            rec.setOutputFormat(MediaRecorder.OutputFormat.MPEG_4)
            rec.setAudioEncoder(MediaRecorder.AudioEncoder.AAC)
            rec.setAudioEncodingBitRate(64000)
            rec.setAudioSamplingRate(22050)
            rec.setOutputFile(currentRecordFile)
            rec.prepare()
            rec.start()
            mediaRecorder = rec
            result.success(currentRecordFile)
        } catch (_: Exception) {
            currentRecordFile = null
            result.success(null)
        }
    }

    private fun stopVoiceRecording(result: MethodChannel.Result) {
        try {
            mediaRecorder?.stop()
            mediaRecorder?.release()
            mediaRecorder = null
            result.success(currentRecordFile)
        } catch (_: Exception) {
            mediaRecorder = null
            result.success(null)
        }
    }

    private fun playAudioFromUrl(url: String, result: MethodChannel.Result) {
        if (url.isEmpty()) {
            result.success(false)
            return
        }
        try {
            mediaPlayer?.stop()
            mediaPlayer?.release()
            val mp = MediaPlayer().apply {
                setAudioAttributes(
                    AudioAttributes.Builder()
                        .setContentType(AudioAttributes.CONTENT_TYPE_SPEECH)
                        .setUsage(AudioAttributes.USAGE_MEDIA)
                        .build()
                )
                setDataSource(url)
                setOnPreparedListener { it.start() }
                setOnCompletionListener {
                    it.release()
                    if (mediaPlayer === it) mediaPlayer = null
                }
                prepareAsync()
            }
            mediaPlayer = mp
            result.success(true)
        } catch (_: Exception) {
            result.success(false)
        }
    }

    private fun processProfilePhotoBytes(rawBytes: ByteArray): ByteArray {
        return try {
            var orientation = ExifInterface.ORIENTATION_NORMAL
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.N) {
                try {
                    val exif = ExifInterface(ByteArrayInputStream(rawBytes))
                    orientation = exif.getAttributeInt(
                        ExifInterface.TAG_ORIENTATION,
                        ExifInterface.ORIENTATION_NORMAL
                    )
                } catch (_: Exception) {}
            }

            val opts = BitmapFactory.Options().apply {
                inPreferredConfig = Bitmap.Config.ARGB_8888
            }
            var bmp = BitmapFactory.decodeByteArray(rawBytes, 0, rawBytes.size, opts)
                ?: return rawBytes

            val matrix = Matrix()
            when (orientation) {
                ExifInterface.ORIENTATION_ROTATE_90 -> matrix.postRotate(90f)
                ExifInterface.ORIENTATION_ROTATE_180 -> matrix.postRotate(180f)
                ExifInterface.ORIENTATION_ROTATE_270 -> matrix.postRotate(270f)
                ExifInterface.ORIENTATION_FLIP_HORIZONTAL -> matrix.preScale(-1f, 1f)
                ExifInterface.ORIENTATION_FLIP_VERTICAL -> matrix.preScale(1f, -1f)
                ExifInterface.ORIENTATION_TRANSPOSE -> {
                    matrix.postRotate(90f)
                    matrix.preScale(-1f, 1f)
                }
                ExifInterface.ORIENTATION_TRANSVERSE -> {
                    matrix.postRotate(270f)
                    matrix.preScale(-1f, 1f)
                }
            }
            if (!matrix.isIdentity) {
                val rotated = Bitmap.createBitmap(bmp, 0, 0, bmp.width, bmp.height, matrix, true)
                if (rotated !== bmp) {
                    bmp.recycle()
                    bmp = rotated
                }
            }

            val w = bmp.width
            val h = bmp.height
            var cropSide = min(w, h)
            var left = (w - cropSide) / 2
            var top = (h - cropSide) / 2

            try {
                // FaceDetector requires even width and RGB_565
                val evenW = if (w % 2 == 0) w else w - 1
                if (evenW >= 32 && h >= 32) {
                    val sourceForFace = if (evenW == w) bmp else Bitmap.createBitmap(bmp, 0, 0, evenW, h)
                    val rgb565 = sourceForFace.copy(Bitmap.Config.RGB_565, false)
                    if (sourceForFace !== bmp) sourceForFace.recycle()
                    if (rgb565 != null) {
                        val faces = arrayOfNulls<FaceDetector.Face>(1)
                        val found = FaceDetector(evenW, h, 1).findFaces(rgb565, faces)
                        rgb565.recycle()
                        val face = if (found > 0) faces[0] else null
                        if (face != null) {
                            val mid = PointF()
                            face.getMidPoint(mid)
                            val eyeDist = face.eyesDistance()
                            val desired = (eyeDist * 4.4f).roundToInt()
                            val minAllowed = (min(w, h) * 0.42f).roundToInt()
                            cropSide = desired.coerceIn(minAllowed, min(w, h))
                            val centerY = mid.y + eyeDist * 0.25f
                            left = (mid.x - cropSide / 2f).roundToInt().coerceIn(0, w - cropSide)
                            top = (centerY - cropSide / 2f).roundToInt().coerceIn(0, h - cropSide)
                        }
                    }
                }
            } catch (_: Exception) {}

            val cropped = Bitmap.createBitmap(bmp, left, top, cropSide, cropSide)
            if (cropped !== bmp) bmp.recycle()
            val finalBmp = if (cropSide > 512) {
                Bitmap.createScaledBitmap(cropped, 512, 512, true).also {
                    if (it !== cropped) cropped.recycle()
                }
            } else {
                cropped
            }

            val baos = ByteArrayOutputStream()
            finalBmp.compress(Bitmap.CompressFormat.JPEG, 88, baos)
            finalBmp.recycle()
            baos.toByteArray()
        } catch (_: Exception) {
            rawBytes
        }
    }

    private fun installApkFile(filePath: String): String {
        val file = File(filePath)
        if (!file.exists() || file.length() == 0L) {
            return "file_not_found"
        }
        return try {
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O &&
                !packageManager.canRequestPackageInstalls()
            ) {
                val permIntent = Intent(
                    Settings.ACTION_MANAGE_UNKNOWN_APP_SOURCES,
                    Uri.parse("package:$packageName")
                ).apply {
                    addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
                }
                startActivity(permIntent)
                return "needs_permission"
            }

            val apkUri = FileProvider.getUriForFile(
                this,
                "$packageName.fileprovider",
                file
            )
            val installIntent = Intent(Intent.ACTION_VIEW).apply {
                setDataAndType(apkUri, "application/vnd.android.package-archive")
                addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
                addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION)
            }
            startActivity(installIntent)
            "started"
        } catch (_: Exception) {
            "error"
        }
    }
}
