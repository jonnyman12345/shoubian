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
  private var webView: WebView? = null

  override fun onCreate(savedInstanceState: Bundle?) {
    enableEdgeToEdge()
    super.onCreate(savedInstanceState)

    val decor = window.decorView
    ViewCompat.setOnApplyWindowInsetsListener(decor) { _, insets ->
      readInsets(insets)
      pushCssVars()
      insets
    }

    // WebView 由 Tauri 稍后创建：找到后注册 JS 桥 + 周期性把系统栏高度写进 CSS 变量
    // （addJavascriptInterface 若晚于页面加载，已有页面上下文拿不到，所以再用 evaluateJavascript 兜底）
    object : Runnable {
      private var ticks = 0
      override fun run() {
        if (webView == null) {
          webView = findWebView(decor)
          webView?.let {
            it.addJavascriptInterface(SafeAreaBridge(), "__sbInsets")
            ViewCompat.getRootWindowInsets(decor)?.let { ins -> readInsets(ins) }
          }
        }
        pushCssVars()
        ticks++
        if (ticks < 60) decor.postDelayed(this, 500)
      }
    }.run()
  }

  private fun readInsets(insets: androidx.core.view.WindowInsetsCompat) {
    val sys = insets.getInsets(
      WindowInsetsCompat.Type.systemBars() or
        WindowInsetsCompat.Type.tappableElement() or
        WindowInsetsCompat.Type.mandatorySystemGestures() or
        WindowInsetsCompat.Type.displayCutout()
    )
    insetTopPx = sys.top.toFloat()
    insetBottomPx = sys.bottom.toFloat()
  }

  private fun pushCssVars() {
    val wv = webView ?: return
    val d = resources.displayMetrics.density
    val top = insetTopPx / d
    val bottom = insetBottomPx / d
    if (top <= 0f && bottom <= 0f) return
    val js = "document.documentElement.style.setProperty('--sb-top','" + top +
      "px');document.documentElement.style.setProperty('--sb-bottom','" + bottom + "px');"
    wv.post { wv.evaluateJavascript(js, null) }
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
