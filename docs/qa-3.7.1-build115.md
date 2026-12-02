# Sin Rial 3.7.1 / build 115 — segunda APK de prueba

2 de diciembre de 2026. Correcciones sobre el feedback real de build 114. No se publica GitHub ni se modifica `release/latest.json`.

## Correcciones

- Bancaribe utiliza el logo existente de la marca en el diseño; eliminado el patrón de cuatro flechas dibujado.
- Todas las tarjetas de crédito completas comparten medidas según ancho y escala de texto. Venezuela ya no usa un cuerpo separado más alto. Logo, nombre, últimos dígitos, disponible, deuda, mínimo, corte y pago permanecen legibles.
- A petición final del usuario, los encabezados muestran solo el banco. No se añaden alias entre paréntesis ni etiquetas genéricas; se conservan los nombres guardados en los datos y en su formulario de edición.
- Detalle con acciones Pagar/Consumo/Editar, selector de mes y totales separados de abonos y consumos. Filtra los movimientos de la tarjeta del mes seleccionado.
- Inicio recupera el resplandor del acento seleccionado, degradado hacia el negro AMOLED. Navegación y fondo base siguen negros.
- Calendario con transición sin fundido de toda la superficie y sin abrir después el reloj. Cambiar el día conserva hora y minutos.
- Reloj siempre de 12 horas: desactiva la preferencia 24h del sistema dentro del selector y usa formato de localización 12h. Conserva textos en español y selección de mañana/tarde. Modo de escritura con teclado numérico.
- Descripción de transferencia con una sola instancia estable de campo al aparecer/desaparecer el teclado. Antes se recreaba en otra rama de la interfaz al cambiar el alto disponible; se reprodujo la pérdida de `EditableTextState` en `focus-before-115.log`.

## UVC: evidencia y alcance

El usuario confirmó que build 114 fallaba tanto con Wi-Fi como con datos. No había un dispositivo conectado para capturar su excepción exacta. Se revisó el manifiesto de la APK 114: INTERNET y ACCESS_NETWORK_STATE presentes, HTTPS permitido; el ciclo de vida ya consultaba el índice. El problema no se atribuye a un permiso faltante.

Ahora se intenta el BCV directamente (plazo 8 s en Flutter) y, al fallar, una lectura HTTPS de la misma página oficial mediante `https://r.jina.ai/https://www.bcv.org.ve/estadisticas/indice-de-inversion` (14 s). Se solicita HTML sin caché y se valida con el mismo parser. No se envían datos personales, financieros ni credenciales. La validación TLS se mantiene activa.

Se preservan fecha de publicación, fuente BCV y unidades/cupo del registro de crédito. Se guardan transporte y categoría del error para diagnosticar fallos de conexión, TLS, HTTP, formato o tiempo. La lectura inicial de caché nativa tiene un plazo de 2 s; abrir la wallet puede promover una consulta inicial pendiente aunque todavía no hubiera tarjetas indexadas.

La prueba LIVE de Flutter ejecutó el método de producción por ambas rutas: 50 publicaciones y último índice **4,55692153**, fecha **02/12/2026**, idénticos entre fuentes (`credit-index-live-flutter-115.log`). También se ejecuta una prueba LIVE del código nativo. Estas verificaciones de red desde el equipo no sustituyen la comprobación en el teléfono del usuario.

La prueba nativa completa confirmó `SSLHandshakeException` / `Trust anchor for certification path not found` en la conexión directa, y éxito mediante el lector: mismas 50 publicaciones y valor/fecha. Es un fallo real reproducido en ese cliente de prueba; sin logs del dispositivo no se afirma que sea exactamente la misma causa del teléfono. La excepción se conserva ahora en el estado de diagnóstico, en vez de descartarse como en build 114.

## Validación

- Suite completa de Flutter: **672 aprobadas, 1 omitida, 0 fallos** (`full-115-final.log`). Incluye foco de transferencia con teclado, calendarios de seis filas, formato 12 h con ajustes de sistema 24 h, tamaños uniformes y nombres visibles de las tarjetas.
- Android: **184 aprobadas en 17 suites, 0 fallos, 0 errores y 0 omitidas**. Incluye consulta LIVE con el cliente nativo y respaldo HTTPS (`native-115.log` y XML de `CreditIndexLiveProbe`).
- Análisis estático final: **0 errores, 0 advertencias, 509 avisos informativos** (`analyze-115-final.log`). Flutter devuelve código 1 por esos avisos; no se presenta el análisis como libre de observaciones.
- APK release compilada correctamente. Firma, alineación de 16 KB y metadatos verificados; no contiene `IntegrationTestPlugin` en los DEX.

Capturas con tipografías reales: `build/credit-115-qa/` (Venezuela, Bancaribe, Bancamiga, detalle mensual) y capturas de calendario/teclado en la carpeta de trabajo. Las pruebas cubren 320/390 px, texto ampliado, cambio de mes, vacíos, acciones de tarjeta y conservación de foco con cambios de insets y actualizaciones de estado.

## APK

- Archivo: `C:\Users\Arturo\Downloads\sin-rial-3.7.1-prueba-build115.apk`.
- Paquete `com.lacaprichosa.app`, versión **3.7.1**, build **115**; mínimo API 24, destino API 36; ARM de 32 y 64 bits y x86_64.
- Tamaño: **74.130.579 bytes**.
- SHA-256: `31e126582f717fa05a8acb271a2c18edc96f558ebeecd50b2e2f23ffff484f18`.
- Certificado SHA-256: `6e0965ff509debd2db0a5b628f6d55441457cf2fff320b44e70d2d33e62aa2a3`, idéntico al de la APK de prueba 114.
- La validación realizada no incluye instalación física ni medición de fluidez en el teléfono. Comprobar allí el UVC, el teclado de transferencia y las transiciones del calendario.

Instalar sobre la versión existente sin desinstalar. Se conserva la APK de prueba 114. No se realizó commit, push, tag ni release pública.
