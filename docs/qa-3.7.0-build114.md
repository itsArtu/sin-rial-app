# Sin Rial 3.7.0 / build 114 — APK de prueba

Revisión del 2 de diciembre de 2026. El usuario solicitó probar la APK antes de publicar: no se modifica GitHub ni el manifiesto público `release/latest.json` (build 113).

## Cambios

- Wallet de crédito con tarjetas apiladas, selección animada, disponible y deuda total en bolívares. Suma tarjetas nominales e indexadas; conserva por separado las tarjetas antiguas en otras monedas.
- Alta en cuatro pasos: marca/banco/diseño, bolívares o UVC y sus importes, datos de pago, revisión completa antes de guardar. Cuenta bancaria de pago vinculada, nombre y últimos cuatro opcionales, corte, vencimiento y mínimo. No se crean nuevas tarjetas en dólares.
- Editar datos visuales conserva el saldo, cupo y mínimo vigentes. La tarjeta mantiene su propio registro contable y no recibe comisiones mensuales de cuenta bancaria.
- Consumos de crédito sin comisiones, incluidos campos heredados al editar. Transferencias con cargo y recibido independientes: Bs. 3.200 cargados y Bs. 3.000 recibidos no generan un segundo débito por la diferencia.
- Visa/Mastercard siguen la selección únicamente en tarjetas de crédito; las cuentas BDV/OKX no muestran estas marcas. Se mantienen las excepciones de diseños asociados.
- Calendario de seis filas con altura suficiente y desplazamiento en pantallas bajas; noviembre de 2026 incluye el lunes 30.
- Fondo AMOLED negro en todos los acentos. Huella junto a Desbloquear, con alineación del botón pintado y acceso con teclado abierto.
- Wally reemplaza WallyTech, incluso en nombres automáticos guardados; se preservan etiquetas personales. El diseño reutiliza el recurso oficial sin redibujar el logo.
- La selección de tarjeta mide el contenido a su altura final mientras anima el área visible, evitando desbordamientos transitorios y espacios vacíos entre tarjetas.

## UVC

Se consultó la fuente oficial https://www.bcv.org.ve/estadisticas/indice-de-inversion el 02/12/2026: HTTP 200, tabla de 50 publicaciones, último IDI **4,55692153 Bs/UVC**, fecha **02/12/2026**. El parser usa la columna actual `views-field-nothing`, no la cotización USD ni el índice anterior.

La tarea nativa de tasas ahora consulta también el índice, incluso cuando falla la consulta de divisas. Guarda únicamente cotizaciones públicas; el código Dart aplica la valoración al abrir/reanudar/desbloquear y al cambiar el día. Se conservan unidades UVC, límite aprobado en bolívares y movimientos. Consultas simultáneas, respuestas antiguas y escrituras de estado atrasadas están protegidas. Sin conexión se mantiene la última cotización con su fecha y se informa del fallo.

El trabajo en segundo plano está sujeto a la programación y restricciones de batería de Android; no se garantiza una hora exacta con la app cerrada.

## Validación

- Suite Flutter completa: **648 aprobadas, 0 fallidas, 1 omitida** (`full-114.log`).
- Android: **180 pruebas aprobadas, 0 fallos, errores u omisiones** (`native-114-final.log`), incluidos cinco casos nuevos del índice sobre API 24.
- Análisis estático de `lib` y `test`: **0 errores, 0 advertencias, 495 observaciones informativas** (`analyze-114-final.log`).
- Pruebas nuevas: 7 de wallet/creación, 5 de movimientos, 11 de calendario/biometría/marcas y 5 de UVC en Flutter; 5 de consulta y persistencia nativa. Se comprueban creación, revisión, edición, pago vinculado, cargos sin comisión, transferencias nominales/UVC, edición/borrado/deshacer y rechazo de destinos no válidos.

Las capturas con tipografías reales están en `build/design-114/` y `build/wallet-qa/` de la carpeta de trabajo. Se revisaron calendario 320/390 px en ambos temas, texto ampliado, huella con teclado, logo Wally, wallet inicial/seleccionada y pasos del formulario. Las pruebas incluyen orientación horizontal corta y un fotograma intermedio de la animación.

No había teléfono ni emulador conectado (`adb devices` vacío). La fluidez en hardware y la presentación de la biometría del fabricante quedan para la prueba del usuario; las pruebas automatizadas verifican geometría, navegación y lógica.

Fuente del logo: https://www.wally.tech/home y https://www.wally.tech/hubfs/WallyLogo-Desde062026.png. El archivo original queda en `assets/logos/wally_official_wordmark.png`.

## APK

- Archivo: `sin-rial-3.7.0-prueba-build114.apk`, en Descargas.
- Paquete `com.lacaprichosa.app`; versionName `3.7.0`; versionCode `114`.
- Android mínimo API 24, objetivo API 36; ARM32, ARM64 y x86_64.
- Tamaño: **74114199 bytes**.
- SHA-256: `34b320dbf47ae7cabd7b0750bfe39a018cb19db192c9b11d64b8ceaf6771f2fd`.
- Firma APK v2 válida; certificado SHA-256 `6e0965ff509debd2db0a5b628f6d55441457cf2fff320b44e70d2d33e62aa2a3`, comparado con la APK build 113 de Descargas.
- Alineación ZIP de 16 KiB aprobada; DEX sin `IntegrationTestPlugin`; recurso oficial Wally incluido.
- Registros: `build-114.log`, `apk-signature-114.log`, `apk-signature-113-reference.log`, `apk-metadata-114.log`, `apk-alignment-114.log`.
- Último ajuste del rótulo de diseño automático: formulario completo aprobado de nuevo (`wizard-114-final.log`).

Instalar sobre la app existente sin desinstalar. No se realizó commit, push, tag ni publicación de una release.
