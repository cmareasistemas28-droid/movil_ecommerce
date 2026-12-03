# Cibermax Móvil

Aplicación Flutter organizada por funcionalidades, con separación de presentación, dominio y datos.

La presentación actual adapta el diseño de las nueve referencias visuales aportadas y usa el rojo principal #E60400 solicitado por el usuario: superficies blancas sobre fondo casi blanco, sombras suaves, esquinas de 18 px, botones cápsula, texto compacto e iconos finos. El tema central comparte el color entre botones, filtros, favoritos, navegación e identidad de la cuenta, con tonos derivados para el tema oscuro y los fondos suaves. Se mantienen las estrellas amarillas y los colores de estado. Conserva el contenido, las fotografías de impresoras, los textos en español, las cinco pestañas y las funciones del proyecto; Inicio incorpora el catálogo y las secciones de descubrimiento con los mismos componentes.

## Interfaz basada en las capturas de referencia

Inicio muestra el logo de Ciber-Max, notificaciones y carrito, búsqueda por nombre o marca, promociones navegables, categorías destacadas, productos más vendidos, ofertas, novedades, recomendaciones y beneficios de compra. La barra inferior conserva Inicio, Productos, Carrito, Pedidos y Perfil. Perfil abre el menú de cuenta, compras e información a pantalla completa.

- `features/home/presentation/pages/home_page.dart`: inicio y coordinación de sesión/tema.
- `shared/widgets/shop_bottom_navigation.dart`: barra inferior blanca/rojo coral con cinco destinos y contador del carrito. Productos muestra buscador, categorías y subcategorías en filas horizontales y productos en la misma pantalla. Pedidos muestra las compras confirmadas y permite abrir su detalle. Carrito integra la pantalla existente manteniendo la barra visible; «Explorar productos» abre Productos.
- `features/profile/presentation/widgets/customer_drawer.dart`: perfil de ancho completo con tarjeta de identidad, estadísticas calculadas de pedidos/favoritos/reseñas y grupos de opciones en tarjetas con separadores. La navegación inferior sigue visible, con Perfil seleccionado. No usa animación de apertura; todas las opciones y la versión del proyecto se conservan.
- `features/profile/presentation/pages/profile_page.dart`: «Mi perfil», avatar y nombre, nombres, apellidos, tipo/número de documento, fecha de nacimiento, edad calculada, dos celulares, correo bloqueado y contraseña de vista previa. Cada dato editable abre una pantalla con cabecera «Mi perfil», descripción, tarjeta de borde redondeado, campo gris y botón rojo coral para guardar. Tipo y número de documento comparten una pantalla (DNI/CE/RUC), y fecha de nacimiento/edad comparten el editor de fecha con calendario integrado. Volver sin guardar descarta los cambios. La edición es local, sin guardar en una cuenta real; el correo permanece de solo lectura. Solo se conserva un indicador de contraseña editada, no su texto. No se muestran código, fecha de registro ni interruptor de notificaciones. Se conserva el cierre de sesión.
- `app/theme/app_theme.dart`: tema blanco/rojo coral y variante oscura de la referencia. Las cuentas autenticadas muestran los datos recibidos de la API; no hay acceso de prueba con Google. La versión del menú es el texto de la referencia.
- `assets/images/reference/`: ilustraciones y promociones extraídas de los archivos aportados; procedencia y límites de resolución en su README.

El catálogo se abre desde la pestaña Productos. El menú se organiza en «Mi cuenta» (Mi perfil, Mis direcciones, Notificaciones), «Tus compras» (Mis pedidos, Mis favoritos, Devoluciones, Mis reseñas), «Ayuda» (Ayuda y soporte) e «Información» (Facebook, Instagram, WhatsApp, Libro de reclamaciones, Términos y condiciones y Cerrar sesión). El pie muestra `V1.0.0.0.1`. Las opciones sin recorrido implementado son visuales y no están conectadas a servicios externos. El splash existente se mantiene porque las referencias no incluyen una pantalla de arranque nueva.

«Mis favoritos» muestra únicamente los productos guardados con el corazón, sin buscador, categorías ni subcategorías, sin aplicar filtros del catálogo. Quitar un favorito lo retira inmediatamente de la lista; cuando no quedan productos, aparece la indicación para guardarlos con el corazón.

La apertura/cierre del menú y el acceso a Mi perfil son inmediatos. `app/router/instant_page_route.dart` elimina las transiciones de entrada y salida de los editores del perfil y del catálogo accesible desde Mis favoritos. Direcciones, notificaciones, pedidos y reseñas usan las mismas transiciones inmediatas. El splash conserva su comportamiento original.

Las capturas de la implementación están en `design-review/reference-*.png`. Para regenerarlas con las fuentes del SDK:

```sh
flutter test test/reference_capture_test.dart --dart-define=CAPTURE_REFERENCE=true --dart-define=FONT_DIR=<flutter-sdk>/bin/cache/artifacts/material_fonts
```

Las capturas renderizadas no imitan la hora, batería o botones del sistema Android; esos elementos los dibuja el dispositivo. La resolución y las fuentes del teléfono pueden producir diferencias respecto de los JPG originales.

## Categorías y subcategorías

`features/categories/domain/` define categorías y subcategorías, que la app obtiene de la API. Cada producto conserva el `subcategoryId` original y, cuando la API tiene niveles adicionales, sus identificadores antecesores en `categoryAncestorIds`. La categoría visible se obtiene mediante `ProductSubcategory.categoryId`. `ShopController` recibe ambos repositorios, verifica las relaciones y proporciona las consultas del catálogo. No se duplican nombres de categoría dentro de los productos.

Se retiraron todos los productos de prueba de la aplicación. `CibermaxApp` usa `EmptyProductRepository` como estado inicial y `main.dart` conecta `ApiProductRepository` para cargar los productos del servidor. El catálogo de 80 impresoras y sus datos ficticios se conserva exclusivamente en `test/support/` como datos de pruebas; ningún archivo de `lib/` lo importa. Las carpetas originales de imágenes aportadas por el usuario se conservan.

Los componentes de galería, grilla, favoritos y carrito utilizan los productos de la API. La grilla usa filas de construcción diferida para cargar el catálogo según se desplaza la pantalla.

El detalle comienza con una imagen a todo el ancho, sin barra de título; volver y favoritos se superponen a la foto. Debajo aparecen el nombre, precio, descripción, especificaciones y reseñas sobre la superficie blanca del tema claro. Se pueden escribir y editar reseñas propias, que también aparecen en Mis reseñas. `product_purchase_bar.dart` mantiene «Tu producto», el total según la cantidad, el selector y el botón «Agregar» visibles al desplazar la información; el selector respeta el stock restante y agrega esa cantidad al carrito local. Se mantienen las transiciones inmediatas.

Las superficies del tema usan blancos y grises neutros, sin tintes de color generados por Material. El buscador usa una cápsula blanca con sombra suave; los filtros seleccionados tienen fondo rojo coral, texto y marca blancos; los demás mantienen fondo blanco. Tanto las tarjetas como el detalle confirman las adiciones con «Se agregó al carrito»: texto pequeño, fondo transparente y duración de dos segundos, sin nombre del producto ni acción adicional. La línea del aviso queda reservada debajo de los controles para evitar superponerlo al contenido o desplazar los botones. Volver a agregar el mismo producto renueva el aviso.

La pestaña Productos reutiliza `features/products/presentation/pages/catalog_page.dart`: buscador arriba, una fila desplazable de categorías y otra de subcategorías, sin columnas de navegación ni páginas intermedias. «Todos» está seleccionado por defecto y muestra el catálogo del servidor. Elegir una categoría actualiza sus subcategorías y selecciona «Todos»; elegir una subcategoría muestra únicamente sus productos, comparando los identificadores del servidor. La búsqueda por nombre o marca se combina con ambos filtros. El catálogo general mantiene estos filtros; Mis favoritos muestra solo los productos guardados. El detalle y el carrito usan cambios de página inmediatos.

## Estructura

### Interfaz de cambios y devoluciones

La opción Devoluciones del perfil y el detalle de un pedido abren el nuevo recorrido visual de `features/returns/`. Incluye selección de pedido/producto/cantidad, tipo de solicitud, motivo, descripción, fotos de galería o cámara, videos con vista previa, resumen y borradores consultables durante la sesión. Conserva los componentes del proyecto y las rutas inmediatas.

Esta etapa es exclusivamente de interfaz: **Enviar solicitud está deshabilitado**. No se consumen rutas de RMA ni se generan códigos, aprobaciones, reembolsos, documentos o notificaciones ficticios. Los pedidos existentes se usan para preparar la vista del formulario; la elegibilidad real y los límites de archivos dependen de una futura integración documentada. Los borradores y las referencias a archivos son temporales y se limpian al cerrar sesión o cambiar de cuenta. La guía de seguimiento presenta las modalidades, estados, plazos y documentos previstos, sin atribuirlos a una solicitud registrada.

`image_picker` permite adjuntar archivos locales y `video_player` reproduce la vista previa en Android/iOS. Ninguna evidencia se sube a un servidor. iOS declara el uso de cámara y galería; la prueba nativa de iOS requiere macOS. Las pruebas de la interfaz inyectan el selector de evidencias y no activan cámaras ni galerías reales.

### Datos de Inicio

`features/home/presentation/providers/home_catalog.dart` consume exclusivamente el catálogo inyectado en `ShopController`; no crea otros productos, precios ni imágenes. Productos y categorías se consultan a las APIs descritas a continuación. Las ofertas requieren un precio anterior mayor que el actual y su porcentaje se calcula desde esos precios. Los más vendidos se ordenan por unidades en los pedidos guardados, con destacados y valoración como alternativa cuando no hay ventas. Nuevos productos usa `created_at` y mantiene el orden de origen si no hay fechas. Las recomendaciones priorizan subcategorías y categorías de favoritos, carrito, reseñas y pedidos. No se inventan productos, estadísticas de ventas, reseñas ni fechas.

Inicio muestra dos productos por selección para mantener la pantalla ligera. «Ver todos» abre el listado completo de esa selección, y las categorías abren el catálogo existente filtrado. Búsqueda, favoritos, carrito y notificaciones comparten el estado de la aplicación. Las promociones se cambian mediante controles manuales, sin temporizadores ni reproducción automática. Las tarjetas de producto, imágenes, superficies, tipografía y colores son los mismos de las demás pantallas; la navegación inferior no cambia.

### Categorías y subcategorías desde la API

`main.dart` inyecta `ApiCategoryRepository`, que consulta `GET https://ecomers-ciber-max-laravel.onrender.com/api/v1/categorias` con `Accept: application/json`. Convierte `id_categoria`, `nombre`, `descripcion`, `slug` y las `subcategorias` anidadas a las entidades existentes, conserva los identificadores del servidor como cadenas, respeta `orden` y omite registros inactivos. Sigue `links.next` del mismo endpoint si hay varias páginas y limita cada consulta a 60 segundos. La jerarquía completa se publica de forma atómica; las filas horizontales de Productos mantienen su diseño. Elegir una categoría reinicia su subcategoría a «Todos» y muestra exclusivamente sus hijos. La misma jerarquía se comparte con las categorías de Inicio.

La carga no bloquea el arranque. Se muestran carga, error con «Reintentar» y estados vacíos, sin presentar categorías de prueba como si fueran datos remotos. Si una recarga falla se conserva la última respuesta válida de la sesión. Las pruebas inyectan explícitamente `TestCatalogApp`, repositorios de `test/support/` o HTTP simulado para funcionar sin red; `test/fixtures/categories_api.json` conserva una respuesta real de ejemplo.

### Productos desde la API

`ApiProductRepository` consulta `GET https://ecomers-ciber-max-laravel.onrender.com/api/v1/productos`. En los objetos de respuesta, `id_categoria` es el identificador de la **hoja** de clasificación, que coincide con `subcategoria.id_categoria`. Se recorre la cadena de antecesores, validando sus identificadores y evitando ciclos. La interfaz presenta **Categorías → Clases → Subclases** con filas horizontales compactas. Cada selección muestra únicamente sus hijos y reinicia los niveles inferiores. Las clases conservan internamente `ProductSubcategory` por compatibilidad; `ProductSubclass` representa el tercer nivel. El ID original del producto se mantiene para filtrar su subclase real.

Las subclases se consultan al elegir una clase mediante `GET /categorias/{id_clase}`. Solo se aceptan hijos activos del padre solicitado, sin duplicados. Se guardan en memoria por clase, se invalidan al actualizar las categorías y disponen de carga y reintento; una respuesta tardía de otra clase no reemplaza las opciones actuales. Las tarjetas de Productos usan una variante compacta para mostrar cuatro productos completos sobre la navegación inferior en el tamaño de teléfono de referencia. Con texto ampliado se conserva el contenido legible y la grilla puede pasar a una columna; Inicio y Mis favoritos mantienen sus tarjetas anteriores.

Comprobación del 18 de noviembre de 2026: la API devuelve seis categorías, 21 subcategorías visibles y cuatro productos. Los productos pertenecen a `91` (Multifuncionales), bajo `22` (Impresión) y `4` (Informática). Antes, la app rechazaba esa tercera capa y mostraba un error de conexión. Las pruebas con `categories_api_three_levels.json` y `products_api_three_levels.json` cubren esta respuesta y mantienen la compatibilidad con los ejemplos anteriores de dos niveles. El catálogo no incorpora productos ficticios para completar las secciones vacías.

El servidor admite el filtro `id_categoria` para consultar una categoría padre y `id_subcategoria` para consultar una subcategoría. La paginación general observada repetía identificadores y omitía otros entre páginas. La app consulta cada categoría padre usando el filtro comprobado, con un máximo de cuatro solicitudes concurrentes, y sigue las páginas de cada consulta conservando el filtro. Los archivos históricos `products_api_category_*.json` contienen respuestas reales filtradas de un catálogo anterior con 61 productos; `products_api_page_*.json` conservan ejemplos de la paginación general para comprobar sus fallos. No se mezclan productos de prueba con los del servidor.

`precio_final` se convierte a céntimos con aritmética decimal y se usa como precio actual; `precio_venta_con_igv` aparece tachado únicamente cuando es mayor. No se vuelve a aplicar `descuento_vigente` al precio ya calculado por el servidor. Se utilizan `stock_libre`, marca, SKU, garantía, destacado y fecha de alta, y se omiten productos o categorías inactivos. La carga es atómica, con espera, error, reintento y conservación del último catálogo válido; las recargas actualizan los precios y cantidades del carrito sin modificar los pedidos guardados.

Las URL de imagen se admiten en tarjetas, detalle, carrito y pedidos, con un ícono neutro cuando no existen o fallan. La ficha remota aporta el resumen y los permisos de las reseñas. Direcciones, favoritos y reseñas utilizan la API del cliente autenticado; la compra conserva su implementación local, sin realizar pedidos ni cobros en el servidor. El contrato y los flujos están documentados en [docs/customer-api.md](docs/customer-api.md).

- `lib/main.dart`: punto de entrada; inicia `CibermaxApp`.
- `lib/app/`: composición de la aplicación, rutas y tema. Aquí se puede incorporar la inyección de dependencias cuando sea necesaria.
- `lib/core/`: infraestructura común: configuración, red, errores, almacenamiento, constantes y utilidades. No depende de funcionalidades.
- `lib/features/`: auth, home, products, categories, search, cart, checkout, orders, favorites, addresses y profile.
- `lib/shared/`: widgets, extensiones y enumeraciones reutilizables entre funcionalidades. Los componentes específicos permanecen en su funcionalidad.
- `assets/`: imágenes, iconos y fuentes.
- `test/`: pruebas; al añadir pruebas de funcionalidades, reflejar la ruta de `lib/` (por ejemplo, `test/features/products/domain/usecases/`).

Cada funcionalidad dispone de:

```text
data/
  datasources/      # Acceso a API, base de datos o caché.
  models/           # Serialización y conversión hacia entidades.
  repositories/     # Implementaciones de contratos del dominio.
domain/
  entities/         # Objetos y reglas de negocio.
  repositories/     # Contratos independientes de infraestructura.
  usecases/         # Operaciones de negocio cuando aporten valor.
presentation/
  pages/            # Pantallas.
  providers/        # Estado y coordinación de la interfaz.
  widgets/          # Componentes propios de la funcionalidad.
```

## Reglas de organización

El dominio utiliza Dart puro, sin depender de Flutter, presentación o datos. Datos implementa los contratos del dominio; presentación consume el dominio. La conexión con implementaciones concretas se resuelve desde `app/`.

Evitar importar detalles internos de otra funcionalidad. Mover a `shared/` o `core/` únicamente elementos realmente compartidos. No crear servicios, repositorios ni casos de uso vacíos: las carpetas están preparadas para incorporar código conforme se implemente cada funcionalidad. Los archivos `.gitkeep` permiten conservar las carpetas vacías en Git y se pueden retirar al añadir contenido.

La navegación y el estado usan herramientas de Flutter: MaterialPageRoute, ChangeNotifier e InheritedNotifier. Se añadió flutter_localizations del SDK para los controles en español. `providers/` reserva el espacio para el estado sin imponer una biblioteca. Inicio y Productos consumen el mismo catálogo a través de ShopScope.

## Recursos

Las ilustraciones originales de productos están registradas en pubspec.yaml y su procedencia se explica en assets/images/README.md. Registrar los recursos adicionales al incorporarlos. Las fuentes necesitan declarar su familia y sus archivos en `flutter.fonts`.

## Validación

```sh
flutter analyze
flutter test
```


## Demo de ecommerce

- Inicio con búsqueda, promociones y selecciones del catálogo; Productos conserva sus filtros y el perfil conserva los favoritos.
- Detalle con ilustración, descripción, especificaciones, valoración de ejemplo y cantidades limitadas al stock de demostración.
- Carrito con cantidades editables, eliminación, subtotal, envío y total. Los importes se calculan con enteros en céntimos; envío S/ 15 por debajo de S/ 299 y gratuito desde ese importe.
- Estado compartido por la sesión en `app/store/`. La lógica del carrito está en `features/cart/domain/`, y el repositorio de catálogo de ejemplo en `features/products/data/` implementa el contrato de dominio.
- Ilustraciones locales sin acceso a red, con alternativa cuando una imagen falla.
- Interfaz clara en español, con áreas seguras, controles táctiles de 48 dp y rejilla que se convierte en una columna con texto grande.

El diseño toma como referencia las imágenes aportadas: rojo coral, superficies claras y tarjetas redondeadas. Se usaron las referencias de UI/UX Pro Max y sus datos locales de ecommerce/Flutter. El buscador Python del skill no pudo ejecutarse porque Python no está disponible; se consultaron manualmente sus guías y datos. No se presenta esa consulta manual como un sistema generado por el script.

`design-review/` contiene capturas de revisión en un viewport de 390 × 844, renderizadas al doble de resolución con las fuentes del SDK.

Pendiente para producción: envío de pedidos al servidor, edición remota del perfil, pagos y notificaciones push. Catálogo, categorías, autenticación, direcciones con tarifas de cobertura, favoritos y reseñas consumen la API. La compra actual crea pedidos locales persistentes, sin enviar pedidos a una tienda ni realizar cobros. Los estados pueden actualizarse desde ShopController.updateOrderStatus; no se simulan entregas ni se cambian estados por temporizadores. Los temas claro y oscuro están disponibles.

## Compra local, direcciones, pedidos y reseñas

- El carrito exige seleccionar una dirección y muestra esa sección antes de los productos. Permite crear direcciones desde el carrito o desde Mis direcciones, con departamento, provincia, distrito y dirección. Se pueden editar y eliminar; los pedidos históricos conservan su copia original.
- «Realizar compra» guarda un pedido con identificador único, cantidades, precios confirmados, costo de envío y dirección; después vacía el carrito y abre Mis pedidos. La confirmación bloquea compras repetidas mientras guarda. Si falla el guardado, conserva el carrito para reintentar.
- Mis pedidos y la pestaña Pedidos abren la misma lista. El detalle incluye productos, dirección, subtotal, envío, total y seguimiento con fechas de las actualizaciones recibidas.
- Notificaciones guarda la confirmación y cada avance de estado (recibido, preparación, listo para enviar, en camino y entregado). Los avisos abren el pedido y se pueden marcar como leídos. No son notificaciones push ni cambios de estado automáticos.
- Las direcciones, los favoritos y las reseñas de la aplicación se obtienen de la cuenta autenticada en el servidor. Las reseñas solo se habilitan si la API confirma que el cliente puede opinar; Mis reseñas incluye paginación, edición y eliminación con confirmación. Los repositorios locales se conservan como alternativa explícita para las pruebas existentes.
- `CustomerAccountRepository` separa el estado de la cuenta de su almacenamiento. En la aplicación iniciada desde `main.dart`, `app/data/preferences_customer_account_repository.dart` guarda una instantánea JSON mediante [shared_preferences](https://pub.dev/packages/shared_preferences). Las pruebas y las instancias de `CibermaxApp` sin repositorio explícito usan almacenamiento en memoria. Es una implementación local del catálogo de ejemplo; para pedidos comerciales y consistencia entre dispositivos debe sustituirse por el servidor de la tienda.
- Las pruebas cubren creación y recuperación de pedidos, bloqueo de duplicados, fallos al guardar, copias históricas de direcciones/precios, reserva de stock local, cambios de estado sin avisos duplicados, edición de reseñas y pantallas con texto ampliado en tema claro/oscuro.

## Sesión visual

La app verifica la sesión guardada cuando existe; de lo contrario presenta la bienvenida. «Crear cuenta», disponible en Perfil, abre el formulario de registro real.

«Continuar con Google» solicita una cuenta mediante Google Sign-In, envía el idToken a la API y espera su confirmación. Si la cuenta es nueva, solicita completar documento, celular y términos antes de iniciar la sesión. No hay identidad ni sesión simulada.

«Cerrar sesión» llama a POST /auth/logout con el token actual, borra la sesión segura y cierra Google cuando corresponde. Si el servidor falla, mantiene la sesión para reintentar; un 401 también elimina la sesión inválida.

## Registro y sesión

`features/auth/` separa el contrato de registro, la validación, el repositorio HTTP, el almacenamiento seguro y el estado de la sesión. `main.dart` inyecta `ApiAuthRepository` y `SecureSessionStorage`; las pruebas usan HTTP simulado y almacenamiento en memoria. El formulario conserva las superficies, campos, botones y rutas inmediatas del proyecto y funciona con texto ampliado y teclado visible.

«Crear mi cuenta» envía una sola petición JSON a `POST https://ecomers-ciber-max-laravel.onrender.com/api/v1/auth/registro` con los campos de la documentación aportada: nombres, apellidos, DNI/CE/RUC, número de documento, email, teléfono, contraseña/confirmación, términos obligatorios, finalidades publicitarias opcionales (false por defecto) y nombre del dispositivo. Se valida el formato de documentos, los prefijos del RUC, el celular de nueve dígitos que empieza con 9, los límites de longitud y la regla de contraseña: mínimo ocho caracteres, dos mayúsculas, dos minúsculas, dos números, dos símbolos y ningún espacio. Las contraseñas admiten pegado y autocompletado; no se registran en logs ni se guardan en preferencias.

La respuesta HTTP 201 contiene `token`, `token_type` y `usuario`. Se guarda el token, se verifica GET /auth/perfil y se vuelve al menú de Perfil y se muestran nombre, celular, documento y correo de la cuenta creada. Se conserva el token en almacenamiento seguro de la plataforma (`flutter_secure_storage`), junto a un perfil con campos permitidos, sin almacenar contraseñas ni hashes del servidor. Android tiene las copias de seguridad desactivadas para no restaurar datos cifrados sin su clave. Si guardar la sesión falla después del 201, la cuenta queda iniciada en memoria y se informa de que no podrá recuperarse al reiniciar: no se repite el registro automáticamente.

Los HTTP 422 se muestran en sus campos y mantienen lo escrito; los errores generales se desplazan a la vista. Se impiden envíos duplicados y no se reintenta automáticamente un POST que pudiera haber creado una cuenta. Los pedidos y avisos locales usan claves separadas por usuario, preservando los datos de invitado. Direcciones, favoritos y reseñas se consultan mediante el token y se borran de la memoria al cambiar o cerrar la sesión; se descartan las respuestas pendientes de otras cuentas.

Las pruebas cubren el contrato HTTP, validación, 201 con sesión automática, 422, errores de almacenamiento, cierre, restauración y separación de cuentas. No se crearon cuentas de prueba en el servidor; el primer registro real lo envía el usuario al completar el formulario.

## Pantalla de arranque

- `features/splash/presentation/pages/splash_page.dart`: fondo #F6F9FA tomado de los bordes de la imagen y márgenes suavizados, logo original, fade in, escala de 0.94 a 1 y desplazamiento vertical de solo 2.5 % de la altura del logo, seguido de fade out. Se libera el AnimationController en dispose y se evita navegar tras desmontar el widget.
- Duración Flutter configurada: 400 ms de animación + 100 ms de entrada al inicio = 500 milisegundos. El tiempo de arranque del sistema operativo es adicional y depende del dispositivo.
- La ruta inicial `/` se reemplaza por `/home`, por lo que Atrás no regresa al splash. La sesión se recupera en paralelo sin bloquear el arranque.
- Con movimiento reducido se muestra el logo estático y se mantiene la navegación automática.
- Android: LaunchTheme y NormalTheme en #F6F9FA en modo claro y oscuro, imagen centrada antes de Android 12 y recurso compatible con la máscara del splash del sistema desde API 31.
- iOS: LaunchScreen.storyboard en #F6F9FA con LaunchImage centrado, aspect fit y restricciones de tamaño para móvil y tableta.
- No se añadieron dependencias. Los recursos nativos se configuraron manualmente siguiendo la documentación de Flutter: https://docs.flutter.dev/platform-integration/android/splash-screen y Android: https://developer.android.com/develop/ui/views/launch/splash-screen

Para revisar el splash nativo, detener la app completamente y abrirla desde el lanzador; hot reload no actualiza el arranque nativo. La validación de iOS requiere macOS y Xcode.
