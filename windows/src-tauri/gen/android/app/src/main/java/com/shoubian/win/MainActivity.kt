package com.shoubian.win

import android.os.Bundle
import android.view.View
import android.view.ViewGroup
import android.webkit.JavascriptInterface
import android.webkit.WebView
import androidx.activity.enableEdgeToEdge
import androidx.core.view.ViewCompat
import androidx.core.view.WindowInsetsCompat

class MainActivity : TauriActivity() {
  private var insetTopPx = 0f
  private var insetBottomPx = 0f

  override fun onCreate(savedInstanceState: Bundle?) {
    enableEdgeToEdge()
    super.onCreate(savedInstanceState)

    val root = findViewById<View>(android.R.id.content)
    ViewCompat.setOnApplyWindowInsetsListener(root) { _, insets ->
      val sys = insets.getInsets(
        WindowInsetsCompat.Type.systemBars() or
          WindowInsetsCompat.Type.tappableElement() or
          WindowInsetsCompat.Type.mandatorySystemGestures() or
          WindowInsetsCompat.Type.displayCutout()
      )
      insetTopPx = sys.top.toFloat()
      insetBottomPx = sys.bottom.toFloat()
      insets
    }

    // edge-to-edge 下 WebView 会画到状态栏 / 导航栏下面，把系统栏高度暴露给页面
    // WebView 由 Tauri 稍后创建，轮询直到找到为止
    val decor = window.decorView
    object : Runnable {
      var tries = 0
      override fun run() {
        val wv = findWebView(decor)
        if (wv != null) {
          wv.addJavascriptInterface(SafeAreaBridge(), "__sbInsets")
          return
        }
        if (tries++ < 60) decor.postDelayed(this, 200)
      }
    }.run()
  }

  inner class SafeAreaBridge {
    @JavascriptInterface
    fun top(): Float = insetTopPx / resources.displayMetrics.density

    @JavascriptInterface
    fun bottom(): Float = insetBottomPx / resources.displayMetrics.density
  }

  private fun findWebView(v: View): WebView? {
    if (v is WebView) return v
    if (v is ViewGroup) {
      for (i in 0 until v.childCount) {
        val found = findWebView(v.getChildAt(i))
        if (found != null) return found
      }
    }
    return null
  }
}
