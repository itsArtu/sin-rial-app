# Sin Rial 3.7.2 / build 116 — APK de prueba

2 de diciembre de 2026. Ajustes solicitados después de probar build 115. El usuario confirmó que el UVC ya funciona. No se publica en GitHub ni se modifica el manifiesto público.

## Interfaz y movimiento

- Inicio recupera la tarjeta compacta de build 114. Los datos de mínimo, corte y pago permanecen en la wallet y el detalle, sin alargar la tarjeta del inicio.
- El fondo de Bancaribe usa el símbolo oficial transparente, sin el círculo del recurso anterior. Fuente original: https://d3olc33sy92l9e.cloudfront.net/wp-content/uploads/2024/10/Logo-Bancaribe-nuevo.png. El encabezado conserva el identificador de banco que usa la app.
- Wallet con tarjetas apiladas, selección animada y las mismas curvas y duraciones que navegación y controles. Continúan disponibles el mínimo, fechas, pagos, consumos, edición y resumen mensual.
- Cambios de pestaña con estado y scroll conservados; solo la pantalla entrante escucha la animación y la anterior permanece opaca. Se elimina una capa de opacidad adicional en la entrada de formularios.
- Menús esperan a finalizar su cierre antes de abrir el destino. Las pulsaciones repetidas no apilan páginas ni abren otro menú mientras el anterior está saliendo.
- Se conserva la fuente Manrope, el negro AMOLED con resplandor del tema y las preferencias de reducir animaciones.

## UVC y recordatorios

- BCV y UVC comparten el proceso de actualización manual y automática. La cotización diaria UVC también se revisa cuando BCV conserva una caché reciente; se agrupan solicitudes simultáneas.
- Se conserva el transporte HTTPS directo y su respaldo introducido en build 115, la fecha del índice, las unidades de deuda y el límite aprobado en bolívares. Un fallo de una fuente no impide actualizar la otra.
- El indicador de carga UVC es `RialLoadingIndicator`, el mismo de la app, con color del tema y reducción de animaciones.
- La wallet muestra cortes desde el día anterior y pagos desde 3 días antes cuando hay deuda pendiente. Se ajustan fechas al último día del mes y se omiten tarjetas saldadas.
- Los ajustes de avisos quedan accesibles desde la wallet: activar/desactivar, hora de los recordatorios y permisos de Android. Cambiar la hora no activa el recordatorio de movimientos si estaba desactivado. Se mantiene la agrupación y deduplicación de avisos nativos.

## Validación

- Flutter completo: **701 aprobadas, 1 omitida, 0 fallos** (`full-116.log`). Incluye calendario, teclado, formularios, preservación de cuentas y movimientos, pagos, privacidad y las nuevas pruebas de navegación, avisos y sincronización BCV/UVC.
- Android: **187 aprobadas y 1 prueba LIVE omitida de 188, en 17 suites; 0 fallos ni errores** (`native-116.log`). La prueba de red real es optativa; fuentes y transporte no se cambiaron desde build 115, cuyo funcionamiento confirmó el usuario.
- Análisis: **0 errores, 0 advertencias, 517 avisos informativos** (`analyze-116.log`). El comando devuelve código 1 por los avisos, no es un análisis libre de observaciones.
- APK release compilada; firma igual a build 115, alineación de 16 KB verificada y sin `IntegrationTestPlugin` en DEX.

Capturas con fuentes reales en `build/credit-116-qa`. No se han medido tiempos de fotograma en el teléfono del usuario; las mejoras de transición se validan mediante interacción y conservación de estado, sin prometer una medición de FPS.

## APK

- Archivo: `C:\Users\Arturo\Downloads\sin-rial-3.7.2-prueba-build116.apk`.
- Paquete `com.lacaprichosa.app`, versión **3.7.2**, código **116**; mínimo API 24, destino API 36; ARM de 32 y 64 bits, x86_64.
- Tamaño: **74.173.843 bytes**.
- SHA-256: `7cc4dbc5aafe9eba10d0bcaa2482146cb166f38a26ff5a7a152af05c184d21b3`.
- Certificado SHA-256: `6e0965ff509debd2db0a5b628f6d55441457cf2fff320b44e70d2d33e62aa2a3`.

Instalar sobre la versión existente sin desinstalar. Se conserva la APK 115 y una copia de los archivos fuente antes de sincronizar build 116. No se realizó commit, push, tag ni publicación.
