# Direcciones, favoritos y reseñas del cliente

Integración basada en la [guía de flujos proporcionada](https://claude.ai/artifact/YDUmPLX5ptsUjVNYbQeK24#flujos), revisada el 17 de noviembre de 2026.

`main.dart` conecta `ApiCustomerRepository` a `CustomerController`. Las pantallas existentes reutilizan sus componentes, colores, fuentes, tarjetas y navegación. No se cambian las cinco pestañas inferiores.

## Sesión y privacidad

- Las rutas `/cliente/*` usan exclusivamente el token de la sesión validada por `AuthController`. No se envía `id_cliente` ni se interpreta el contenido del token.
- Al cerrar sesión, cambiar de cuenta o recibir 401 se borran inmediatamente las colecciones privadas en memoria. Las respuestas pendientes de otra sesión se descartan.
- Sin sesión, las acciones privadas muestran el acceso a iniciar sesión. El catálogo y las reseñas públicas siguen disponibles.
- Un 403 conserva el mensaje de la API. Si hay documentos pendientes, se descargan, se muestran y solo se aceptan después de marcar la casilla y pulsar el botón correspondiente.
- Los errores 422 aparecen junto a los campos. Se respeta el tiempo de espera de un 429 y se ofrece reintento manual para errores de conexión. No se repiten automáticamente escrituras.
- Todas las solicitudes llevan los encabezados JSON. El tiempo máximo es de 75 segundos para tolerar el arranque del servidor. La paginación solo sigue enlaces del mismo origen y ruta, con protección contra ciclos.

## Rutas utilizadas

| Función | Petición |
| --- | --- |
| Cobertura, ubigeos y tarifas | `GET /tienda` |
| Listar y consultar direcciones | `GET /cliente/direcciones`, `GET /cliente/direcciones/{id}` |
| Crear y editar dirección | `POST /cliente/direcciones`, `PUT /cliente/direcciones/{id}` |
| Dirección principal | `PATCH /cliente/direcciones/{id}/principal` |
| Eliminar dirección | `DELETE /cliente/direcciones/{id}` |
| Favoritos paginados | `GET /cliente/favoritos` |
| Guardar favorito | `POST /cliente/favoritos` con `id_producto` |
| Quitar favorito | `DELETE /cliente/favoritos/{id_producto}` |
| Ficha y permiso para reseñar | `GET /tienda/productos/{slug}` |
| Reseñas públicas paginadas | `GET /tienda/productos/{slug}/resenas` |
| Reseñas propias paginadas | `GET /cliente/resenas` |
| Crear y editar reseña propia | `POST /cliente/productos/{slug}/resenas`, `PUT /cliente/productos/{slug}/resenas` |
| Eliminar reseña propia | `DELETE /cliente/resenas/{id_resena}` |
| Documentos pendientes | `GET /cliente/documentos` |
| Aceptación expresa | `POST /cliente/documentos/aceptar` |

## Comportamiento

**Direcciones:** distrito y ubigeo proceden de la cobertura real. El formulario incluye dirección, referencia opcional y nombre/celular del contacto. La API determina cuál es principal; no se envía `es_principal` al crear. Después de cada cambio se actualiza la lista. El carrito utiliza la dirección seleccionada y su tarifa en céntimos, y bloquea la compra si la dirección no tiene cobertura o no pudo verificarse.

**Favoritos:** los corazones y «Mis favoritos» comparten el estado remoto. Se recorren todas las páginas para mantener los corazones del catálogo consistentes. Un 409 al guardar se considera «ya es favorito». Se elimina usando el ID del producto. El listado no depende de los filtros ni de los productos actualmente cargados en el catálogo.

**Reseñas:** el servidor decide si el cliente puede publicar, editar o si su reseña fue retirada. No se infiere una compra válida a partir de los pedidos locales. Se validan entre una y cinco estrellas y comentarios de 10 a 1000 caracteres. Eliminar exige confirmación. Las reseñas de productos inactivos permanecen en el historial, sin abrir ni editar el producto. Las fechas se muestran con horario de Perú. Un producto sin reseñas no muestra una valoración cero inventada.

Los pedidos, los pagos y las notificaciones push no forman parte de esta integración: la compra conserva su implementación local anterior.

## Verificación

Las pruebas de `test/features/customer/` cubren contratos HTTP, errores, paginación, cambios de sesión, respuestas tardías y recorridos visuales. Usan HTTP simulado, cuentas sintéticas y dominios `.test`; no crean direcciones, favoritos ni reseñas reales en el servidor. La comprobación integral con una cuenta real requiere que el usuario inicie sesión y ejecute las acciones en el emulador.
