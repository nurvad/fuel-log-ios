/* ios-config.js — iOS-переопределения конфигурации веб-слоя.
   Загружается сразу после config.js; Android-копию не затрагивает. */
(function(){
  "use strict";
  var wc = window.webkit;
  if(!(wc && wc.messageHandlers && wc.messageHandlers.iosFiles)) return;
  if(!window.FL) return;
  /* Проверка обновлений для iOS смотрит в version.txt репозитория fuel-log-ios,
     чтобы не предлагать установку APK из Android-репозитория. */
  FL.UPDATE_INFO_URL = "https://raw.githubusercontent.com/nurvad/fuel-log-ios/main/version.txt";
})();
