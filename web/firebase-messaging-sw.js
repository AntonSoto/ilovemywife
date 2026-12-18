// Muestra las notificaciones push con la app cerrada. Los __VALORES__ los rellena el workflow de GitHub.
importScripts('https://www.gstatic.com/firebasejs/10.13.2/firebase-app-compat.js');
importScripts('https://www.gstatic.com/firebasejs/10.13.2/firebase-messaging-compat.js');

firebase.initializeApp({
  apiKey: '__FB_API_KEY__',
  projectId: '__FB_PROJECT_ID__',
  messagingSenderId: '__FB_SENDER_ID__',
  appId: '__FB_WEB_APP_ID__',
});
firebase.messaging();
