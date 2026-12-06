package com.horizonloop.mobile.gallery

import android.graphics.Bitmap
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.wrapContentHeight
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.graphics.asAndroidBitmap
import androidx.compose.ui.test.captureToImage
import androidx.compose.ui.test.junit4.v2.createComposeRule
import androidx.compose.ui.test.onRoot
import androidx.test.ext.junit.runners.AndroidJUnit4
import com.horizonloop.core.HzScale
import com.horizonloop.mobile.HzTheme
import org.junit.Rule
import org.junit.Test
import org.junit.runner.RunWith
import org.robolectric.annotation.Config
import org.robolectric.annotation.GraphicsMode
import java.io.File

/**
 * The components board (buttons, lists, the tab bar tray, fields) at every [HzScale], light, 390pt wide @2x:
 * `scale-components-<scale>.png` in `android/build/hz-shots/`. The regular shot matches `components-light.png`.
 */
@RunWith(AndroidJUnit4::class)
@GraphicsMode(GraphicsMode.Mode.NATIVE)
@Config(sdk = [36], qualifiers = "w390dp-h1760dp-xhdpi")
class ScaleShotsTest {
    @get:Rule val rule = createComposeRule()

    @Test fun componentsAtEveryScale() {
        var scale by mutableStateOf(HzScale.Regular)
        rule.setContent {
            HzTheme(dark = false, scale = scale) {
                Box(Modifier.fillMaxSize()) {
                    ComponentsPage(Modifier.fillMaxWidth().wrapContentHeight(Alignment.Top, unbounded = true))
                }
            }
        }
        val dir = File(System.getProperty("hz.shots") ?: "build/hz-shots").apply { mkdirs() }
        for (s in HzScale.entries) {
            scale = s
            rule.waitForIdle()
            val bitmap = rule.onRoot().captureToImage().asAndroidBitmap()
            File(dir, "scale-components-${s.name.lowercase()}.png").outputStream().use {
                bitmap.compress(Bitmap.CompressFormat.PNG, 100, it)
            }
        }
    }
}
