# Autenticación móvil

La aplicación usa el contrato Ciber-Max API v1 proporcionado el 14 de noviembre de 2026. Conserva los componentes, tema, navegación inferior y transiciones inmediatas existentes.

- Correo: `POST /auth/login`, con `usuario`, `password` y `device_name`.
- Registro: `POST /auth/registro`; conserva la sesión devuelta sin repetir automáticamente la petición.
- Google: Google Sign-In 7 obtiene un `idToken` nuevo. `POST /auth/google` devuelve una sesión o un registro pendiente. Este último solo vive en memoria y abre el formulario con nombres/apellidos prellenados y correo bloqueado. `POST /auth/google/registro` envía documento, celular, consentimientos y `registro_token`, sin email ni contraseñas. Un registro vencido vuelve al acceso para elegir Google otra vez.
- Perfil: `GET /auth/perfil` verifica el token y carga los datos antes de mostrar la cuenta, tanto al acceder como al reabrir la app. Ante 401 se borra la sesión. Ante fallos temporales se ofrece «Cargar mi perfil». Un fallo de carga posterior a un registro exitoso permite reintentar el perfil sin crear otra cuenta.
- Salida: `POST /auth/logout`, Bearer, sin cuerpo; acepta 204 sin intentar leer JSON. Después se borra el almacenamiento seguro y se cierra Google. Un fallo de red mantiene la sesión para reintentar. Si borrar el almacenamiento falla después de revocar, se cierra igualmente la cuenta en memoria y se informa; el token revocado se verificará al volver a abrir.
- Recuperación: `POST /auth/recuperar`, con `email`. Se muestra exactamente el mensaje de éxito de la API, sin revelar si existe la cuenta. La contraseña se restablece en el enlace web del correo; no se añade un enlace profundo sin configurar.

Todas las solicitudes llevan Accept/Content-Type JSON y las protegidas Bearer. El timeout es 75 segundos para permitir el arranque en frío de Render. Los POST nunca se reintentan automáticamente. Los errores 422 se muestran en sus campos; 403, 429 y 503 conservan el mensaje del servidor. No se guardan ni se registran contraseñas, hashes o tokens de Google. El token de Ciber-Max y los campos permitidos del perfil se guardan con `flutter_secure_storage`.

## Google en Android

El ID **web** proporcionado está en `NativeGoogleIdentity.serverClientId`; se puede sustituir al compilar con `--dart-define=GOOGLE_SERVER_CLIENT_ID=...`. No se necesita un secreto OAuth ni Firebase para este flujo. La integración sigue la [documentación oficial del plugin Android](https://pub.dev/packages/google_sign_in_android).

ID web utilizado: `127553249422-7u24jr0rf2j8epecrmq9342plb2d6k2k.apps.googleusercontent.com`.

En el proyecto Google Cloud **CiberMaxSaul**, el cliente OAuth **Android** debe coincidir con:

- Paquete actual: `com.example.cibermax_movil`.
- SHA-1 de desarrollo comprobada con `gradlew signingReport`: `C2:5B:B9:B8:97:0E:06:CB:26:25:A0:B9:EB:08:91:55:6A:8D:1C:2D`.

La configuración de Google Cloud y la habilitación del servidor se administran fuera de este repositorio. Para publicar, registrar además las huellas de la firma de distribución y de Play App Signing. iOS requiere su propio cliente OAuth y esquema URL; no se inventaron esos identificadores.

### Revisión del acceso sin respuesta (16 de noviembre de 2026)

Credential Manager en Android puede devolver `canceled` tanto al cerrar el selector como después de elegir una cuenta si la configuración OAuth falla. La versión anterior lo convertía en `null`, ocultando el fallo. Ahora muestra un mensaje que permite reintentar y distingue configuración, proveedor e interrupción; una inicialización fallida también permite un intento nuevo.

Se verificó directamente la firma de `apkdescargas/cibermax_1.apk`: coincide con la SHA-1 indicada arriba. El APK actualizado `cibermax_2.apk` conserva el paquete y la firma, con código de versión 2 para poder actualizar la instalación.

El administrador de **CiberMaxSaul** debe comprobar que existe un cliente OAuth de tipo **Android** con ese paquete y SHA-1, dentro del mismo proyecto del cliente **web** que valida la API. El correo del cliente sirve para elegir la cuenta; el registro Android autoriza a la aplicación que pide esa identificación. Este flujo solo solicita identidad básica: Google contempla una excepción a la lista de usuarios de prueba para `openid`, email y perfil. Deben revisarse las restricciones de audiencia interna si las hubiera, según la [documentación oficial sobre el estado de una app OAuth](https://developers.google.com/identity/protocols/oauth2/production-readiness/overview).

La ruta `/auth/google` respondió 422 al token deliberadamente inválido utilizado en el diagnóstico; la ruta está accesible y no respondió 503 de Google deshabilitado. Esto no verifica un inicio real ni confirma que la configuración OAuth sea correcta. No se creó ninguna cuenta ni se envió un token de una persona durante la revisión. La configuración privada de Google Cloud quedó pendiente porque no se pudo inspeccionar mediante el navegador disponible.

Al incorporar el plugin nativo hay que detener la app y ejecutarla de nuevo; hot reload no lo incorpora. En este equipo, `flutter run --no-pub` permite usar las dependencias ya resueltas sin el paso de enlaces simbólicos de Windows.

## Alcance y verificación

### Confirmación del administrador (16 de noviembre de 2026)

Saúl comunicó que registró la aplicación Android en Google Cloud y confirmó el mismo ID web que ya utiliza `NativeGoogleIdentity.serverClientId`. El proyecto usa `google_sign_in` 7: se configura con `GoogleSignIn.instance.initialize(serverClientId: ...)`, equivalente al constructor de versiones anteriores mostrado en su mensaje.

Se preparó `apkdescargas/cibermax_3.apk`, con código de versión 3 y el ID confirmado explícito en la compilación. Se conserva el paquete y la firma que se enviaron al administrador. Para la prueba, Saúl indicó esperar unos 10 minutos desde su cambio, desinstalar la versión anterior, reinstalar y elegir `heartsdev2399@gmail.com`. La desinstalación elimina los datos locales de la app. El acceso real debe confirmarse en el dispositivo; preparar el APK no valida por sí solo la propagación de Google ni el inicio de sesión.

La edición de campos del perfil y las colecciones de direcciones, pedidos, reseñas y notificaciones conservan su implementación local anterior. Este cambio conecta autenticación, lectura del perfil y recuperación; no presupone endpoints de compra ni conecta PUT /auth/perfil o los documentos legales.

Pruebas HTTP simuladas y de interfaz cubren sesión, restauración, cierre, errores, espera de perfil, elección cancelada de Google, registro en dos etapas, vencimiento del registro y recuperación. No se crearon cuentas ni se enviaron correos reales durante las pruebas. El acceso con una cuenta Google real requiere probarse en el dispositivo con la configuración Cloud indicada.
