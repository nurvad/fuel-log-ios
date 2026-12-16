/* ios-bridge.js — адаптер iOS: предоставляет iOS-реализации объектов Android*
   поверх WKWebView. Загружается до остальных скриптов. Если нативная iOS-оболочка
   недоступна (обычный браузер или Android WebView), ничего не делает. */
(function(){
  "use strict";
  var wc = window.webkit;
  var handlers = wc && wc.messageHandlers;
  if(!handlers || !handlers.iosFiles) return;

  function post(name, payload){
    try{
      if(handlers[name] && typeof handlers[name].postMessage === "function"){
        handlers[name].postMessage(payload);
        return true;
      }
    }catch(e){}
    return false;
  }

  /* ---------- одноразовые действия из уведомлений и виджетов ---------- */
  var pendingNotifyAction = "";
  var pendingWidgetAction = "";
  window.__flIosSetNotifyAction = function(a){ pendingNotifyAction = a ? String(a) : ""; };
  window.__flIosSetWidgetAction = function(a){ pendingWidgetAction = a ? String(a) : ""; };

  /* ---------- журнал (как AndroidFiles.log/getLog/clearLog) ---------- */
  var LOG_MAX = 200000;
  var logText = "";
  function pad2(n){ return n < 10 ? "0" + n : "" + n; }
  function stamp(){
    var d = new Date();
    return d.getFullYear() + "-" + pad2(d.getMonth() + 1) + "-" + pad2(d.getDate()) + " " +
      pad2(d.getHours()) + ":" + pad2(d.getMinutes()) + ":" + pad2(d.getSeconds());
  }
  function appendLog(level, msg){
    try{
      logText += stamp() + " [" + (level || "I") + "] " + (msg == null ? "" : String(msg)) + "\n";
      if(logText.length > LOG_MAX) logText = logText.slice(-Math.floor(LOG_MAX / 2));
    }catch(e){}
  }

  /* ---------- файлы, шаринг, печать, сеть, ссылки ---------- */
  window.AndroidFiles = {
    save: function(name, mime, base64){
      post("iosFiles", {op:"save", name:String(name == null ? "" : name), mime:String(mime == null ? "" : mime), data:String(base64 == null ? "" : base64)});
    },
    safSave: function(name, mime, text){
      post("iosFiles", {op:"safSave", name:String(name == null ? "" : name), mime:String(mime == null ? "" : mime), text:String(text == null ? "" : text)});
    },
    safOpen: function(){ post("iosFiles", {op:"safOpen"}); },
    shareFile: function(name, mime, base64){
      return post("iosFiles", {op:"shareFile", name:String(name == null ? "" : name), mime:String(mime == null ? "" : mime), data:String(base64 == null ? "" : base64)});
    },
    shareText: function(title, text){
      post("iosFiles", {op:"shareText", title:String(title == null ? "" : title), text:String(text == null ? "" : text)});
    },
    emailText: function(to, subject, text){
      post("iosFiles", {op:"emailText", to:String(to == null ? "" : to), subject:String(subject == null ? "" : subject), text:String(text == null ? "" : text)});
    },
    printHtml: function(base64){
      post("iosFiles", {op:"printHtml", data:String(base64 == null ? "" : base64)});
    },
    fetchText: function(callback, url){
      post("iosFiles", {op:"fetchText", callback:String(callback == null ? "" : callback), url:String(url == null ? "" : url)});
    },
    openUrl: function(url){
      post("iosFiles", {op:"openUrl", url:String(url == null ? "" : url)});
    },
    log: function(level, msg){ appendLog(level, msg); },
    getLog: function(){ return logText.length > 20000 ? logText.slice(-20000) : logText; },
    clearLog: function(){ logText = ""; }
  };
  /* saveToDownloads и downloadAndInstall намеренно отсутствуют:
     автосохранение в «Downloads» и установка APK в iOS недоступны,
     JS корректно переходит на ручной выбор папки и не предлагает APK. */

  /* ---------- уведомления ---------- */
  var NOTIFY_KEY = "fuel-log.ios.notifyEnabled";
  function notifyEnabled(){
    try{ return localStorage.getItem(NOTIFY_KEY) === "1"; }catch(e){ return false; }
  }
  window.AndroidNotify = {
    isEnabled: function(){ return notifyEnabled(); },
    setEnabled: function(on){
      var v = !!on;
      try{ localStorage.setItem(NOTIFY_KEY, v ? "1" : "0"); }catch(e){}
      post("iosNotify", {op:"setEnabled", enabled: v});
    },
    sync: function(json){ post("iosNotify", {op:"sync", payload: String(json == null ? "[]" : json)}); },
    requestPermission: function(){ post("iosNotify", {op:"requestPermission"}); },
    takeAction: function(){
      var a = pendingNotifyAction;
      pendingNotifyAction = "";
      return a;
    }
  };

  /* ---------- виджет (снимок для WidgetKit готовится на этапе 4) ---------- */
  window.AndroidWidget = {
    pushState: function(json){ post("iosWidget", {op:"pushState", payload: String(json == null ? "" : json)}); },
    takeAction: function(){
      var a = pendingWidgetAction;
      pendingWidgetAction = "";
      return a;
    }
  };

  /* ---------- голос ---------- */
  var lastPartial = "";
  var voiceWrapped = false;

  function wrapVoiceCallbacks(){
    if(voiceWrapped) return;
    var orig = window.__voiceOnResult;
    if(typeof orig !== "function") return;
    voiceWrapped = true;
    window.__voiceOnResult = function(text, isFinal){
      var t = text == null ? "" : String(text);
      if(isFinal) lastPartial = "";
      else lastPartial = t;
      try{ return orig.call(this, t, !!isFinal); }catch(e){}
    };
  }

  // voice.js загружается после адаптера — оборачиваем колбэк, когда он уже определён.
  document.addEventListener("DOMContentLoaded", wrapVoiceCallbacks);

  window.AndroidVoice = {
    start: function(){
      lastPartial = "";
      post("iosVoice", {op:"start"});
    },
    stop: function(){
      /* JS stopVoice() сразу после stop() читает накопленный текст, а финальный
         результат нативного распознавания приходит асинхронно. Поэтому последний
         промежуточный фрагмент фиксируем синхронно как финальный. */
      try{
        wrapVoiceCallbacks();
        if(lastPartial && typeof window.__voiceOnResult === "function"){
          window.__voiceOnResult(lastPartial, true);
        }
      }catch(e){}
      post("iosVoice", {op:"stop"});
    }
  };
})();
