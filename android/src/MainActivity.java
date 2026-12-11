package ma.hota.app;

import android.Manifest;
import android.app.Activity;
import android.content.Intent;
import android.content.pm.PackageManager;
import android.net.Uri;
import android.os.Bundle;
import android.webkit.GeolocationPermissions;
import android.webkit.WebChromeClient;
import android.webkit.WebResourceError;
import android.webkit.WebResourceRequest;
import android.webkit.WebSettings;
import android.webkit.WebView;
import android.webkit.WebViewClient;

// يعرض موقع الريكلام بملء الشاشة. روابط المتاجر والهاتف تُفتح خارج التطبيق.
public class MainActivity extends Activity {
  static final String HOME = "https://imassi.github.io/hota/";
  WebView web;
  GeolocationPermissions.Callback geo;
  String geoOrigin;

  static boolean ours(Uri u) {
    String p = u.getPath();
    return "https".equals(u.getScheme()) && "imassi.github.io".equals(u.getHost()) && p != null && p.startsWith("/hota");
  }

  @Override protected void onCreate(Bundle b) {
    super.onCreate(b);
    web = new WebView(this);
    web.setBackgroundColor(0xFFF3B8A2);
    WebSettings s = web.getSettings();
    s.setJavaScriptEnabled(true);
    s.setDomStorageEnabled(true);
    s.setAllowFileAccess(false);
    s.setAllowContentAccess(false);
    web.setWebViewClient(new WebViewClient() {
      @Override public boolean shouldOverrideUrlLoading(WebView v, WebResourceRequest r) {
        Uri u = r.getUrl();
        if (ours(u)) return false;
        String k = u.getScheme();
        if ("https".equals(k) || "http".equals(k) || "tel".equals(k)) {
          try { startActivity(new Intent("tel".equals(k) ? Intent.ACTION_DIAL : Intent.ACTION_VIEW, u)); } catch (Exception e) { /* لا يوجد تطبيق يفتحه */ }
        }
        return true;
      }
      @Override public void onReceivedError(WebView v, WebResourceRequest r, WebResourceError e) {
        if (!r.isForMainFrame()) return;
        v.loadDataWithBaseURL(HOME, "<html dir='rtl'><meta name='viewport' content='width=device-width'><body style='background:#06312a;color:#fff;font:20px sans-serif;text-align:center;padding-top:35vh'>لا يوجد اتصال بالإنترنت<br><br><a style='color:#f4ae2b' href='" + HOME + "'>أعد المحاولة</a>", "text/html", "utf-8", null);
      }
    });
    web.setWebChromeClient(new WebChromeClient() {
      @Override public void onGeolocationPermissionsShowPrompt(String origin, GeolocationPermissions.Callback c) {
        if (!"https://imassi.github.io".equals(origin.replaceAll("/$", ""))) { c.invoke(origin, false, false); return; }
        if (checkSelfPermission(Manifest.permission.ACCESS_COARSE_LOCATION) == PackageManager.PERMISSION_GRANTED) { c.invoke(origin, true, false); return; }
        geo = c; geoOrigin = origin;
        requestPermissions(new String[] { Manifest.permission.ACCESS_COARSE_LOCATION }, 1);
      }
    });
    setContentView(web);
    web.loadUrl(HOME);
  }

  @Override public void onRequestPermissionsResult(int code, String[] p, int[] r) {
    if (geo != null) geo.invoke(geoOrigin, r.length > 0 && r[0] == PackageManager.PERMISSION_GRANTED, false);
    geo = null;
  }

  // زر الرجوع يغلق نافذة العرض المفتوحة، وإلا يخرج من التطبيق
  @Override public void onBackPressed() {
    web.evaluateJavascript("(function(){var d=document.getElementById('dlg');if(d&&d.open){d.close();return 1}return 0})()", x -> { if (!"1".equals(x)) finish(); });
  }
}
