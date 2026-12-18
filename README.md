# I Love My Wife 🐦❤️

Un Twitter solo para dos: tweets con foto, comentarios, likes, perfiles (nombre, @usuario, foto y bio) y notificación push cuando el otro publica.

- **Android:** APK (se descarga de *Releases* del repo).
- **iPhone:** web instalable (PWA) en GitHub Pages; recibe notificaciones si iOS es 16.4 o posterior.
- **Backend:** tu proyecto de Supabase actual. Solo se crean tablas nuevas `tw_*` y un bucket `tw-media`.
- **Notificaciones:** Firebase Cloud Messaging (gratis).

## Configuración (ya hecha)

- **Supabase** (`dynamic-tracker`): tablas `tw_*`, bucket `tw-media`, función `tw-notify` y triggers que la llaman al publicar tweets y comentarios. El SQL está en `supabase/`.
- **Firebase** (`ilovemywife-2396c`): app web, app Android `com.anton.ilovemywife` y clave de notificaciones web. Sus valores públicos están en `config.json`.
- **Secreto de Supabase** `FCM_SERVICE_ACCOUNT`: el JSON de la cuenta de servicio de Firebase (Edge Functions → Secrets).
- **GitHub**: cada push a `main` compila el APK y el IPA (los deja en *Releases*) y publica la web en <https://antonsoto.github.io/ilovemywife/>.
  - Opcional: el secreto `ANDROID_DEBUG_KEYSTORE` (contenido de `ANDROID_DEBUG_KEYSTORE.txt`) mantiene la misma firma del APK entre versiones para poder actualizar sin desinstalar.

### Dar de alta a los dos usuarios

1. Supabase → **Authentication → Users → Add user**: crea los dos (email + contraseña, marca *Auto Confirm User*).
2. **SQL Editor**:
   ```sql
   insert into public.tw_members (user_id)
     select id from auth.users where email in ('tu@email.com', 'ella@email.com');
   ```

## 5. Instalar

- **Android:** en el repo, **Releases → el último → `ilovemywife.apk`**. Ábrelo en el móvil y permite "instalar apps desconocidas". Al entrar te pedirá permiso para las notificaciones.
- **iPhone:** abre <https://antonsoto.github.io/ilovemywife/> en **Safari** → botón Compartir → **Añadir a pantalla de inicio**. Abre I Love My Wife desde el icono y pulsa **Activar** en el aviso de notificaciones.

- **iPhone como app nativa (opcional, sin notificaciones):** en Releases también está `ilovemywife.ipa`. Instálala con [Sideloadly](https://sideloadly.io) (Windows o Mac, con cable) y un Apple ID gratuito. En el iPhone activa *Ajustes → Privacidad y seguridad → Modo de desarrollador* y confía en el perfil en *Ajustes → General → VPN y gestión de dispositivos*. Caduca a los 7 días y hay que volver a instalarla. Con un Apple ID gratuito iOS no permite notificaciones push, así que para recibirlas sigue usando la versión web.

Para actualizar: haz push a `main`. La web se actualiza sola y en Android basta con instalar el APK nuevo encima.

---

## Estructura

```
lib/main.dart        arranque, login y creación del primer perfil
lib/feed.dart        inicio, tweet, detalle con comentarios y redactar
lib/profile.dart     perfil y edición
lib/push.dart        registro de notificaciones
lib/common.dart      cliente Supabase, imágenes y utilidades
supabase/            SQL y la Edge Function
web/                 index.html, manifest y service worker de notificaciones
```
