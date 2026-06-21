package org.givelocally.app

import android.util.Log
import io.flutter.embedding.android.FlutterActivity
import android.os.Bundle
import com.google.firebase.FirebaseApp
import com.google.firebase.appcheck.FirebaseAppCheck
import com.google.firebase.appcheck.debug.DebugAppCheckProviderFactory

class MainActivity : FlutterActivity() {
    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        
        // Force App Check Debug Provider
        try {
            FirebaseApp.initializeApp(this)
            val firebaseAppCheck = FirebaseAppCheck.getInstance()
            firebaseAppCheck.installAppCheckProviderFactory(
                DebugAppCheckProviderFactory.getInstance()
            )
            // This will trigger the SDK to print the debug secret to logcat
            Log.d("GIVELOCALLY_DEBUG", "App Check Debug Provider installed. Look for 'Enter this debug secret' in logs.")
        } catch (e: Exception) {
            // Silently fail if already initialized or other issues
        }
    }
}
