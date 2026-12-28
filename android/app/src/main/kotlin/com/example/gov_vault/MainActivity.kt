package com.example.gov_vault

import android.os.Bundle
import android.view.WindowManager
import io.flutter.embedding.android.FlutterFragmentActivity

class MainActivity : FlutterFragmentActivity() {
    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        // Block screenshots and hide sensitive IDs/cards in the recent-apps switcher.
        window.addFlags(WindowManager.LayoutParams.FLAG_SECURE)
    }
}
