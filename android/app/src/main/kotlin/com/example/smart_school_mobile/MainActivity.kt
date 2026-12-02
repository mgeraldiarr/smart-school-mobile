package com.example.smart_school_mobile

import android.app.NotificationChannel
import android.app.NotificationManager
import android.os.Build
import android.os.Bundle
import io.flutter.embedding.android.FlutterActivity

class MainActivity : FlutterActivity() {
    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        createNotificationChannel()
    }

    // Kanal "smart_school" untuk push FCM (server mengirim channel_id ini).
    // Penting = muncul sebagai heads-up dengan suara.
    private fun createNotificationChannel() {
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.O) return
        val channel = NotificationChannel(
            "smart_school",
            "Notifikasi Sekolah",
            NotificationManager.IMPORTANCE_HIGH,
        ).apply { description = "Presensi, nilai, jadwal, dan guru pengganti" }
        getSystemService(NotificationManager::class.java).createNotificationChannel(channel)
    }
}
