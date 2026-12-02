# Sin Rial 3.7.3 / build 117 — APK de prueba

2 de diciembre de 2026. Correcciones a partir de las grabaciones y capturas de build 116. Entrega local para probar antes de publicar.

## Navegación y distribución

- Las grabaciones muestran textos de dos pestañas superpuestos y una página nueva que aparece casi completa desde el primer fotograma. Las pestañas ahora salen y entran de forma secuencial, sin pintar ambas a la vez; conservan su estado y desplazamiento. Las páginas usan el deslizamiento completo y el gesto de regreso de `CupertinoPageRoute`.
- Los menús de acciones evitan duplicar textos al cambiar de contenido. Los selectores encadenados esperan a que termine de cerrarse el anterior.
- El carrusel de balances ocupa todo el ancho: el margen pertenece a las tarjetas y no recorta el área desplazable. Se conserva el tamaño compacto de las tarjetas de crédito del inicio.
- Los detalles de crédito tienen separaciones explícitas entre botones, notas y datos. Las acciones largas pasan a una columna cuando el ancho o el tamaño de texto lo requiere.
- Los detalles de cuentas y tarjetas filtran los movimientos antes de ordenarlos y usan listas de construcción diferida. Las pruebas con 10.000 movimientos comprueban que hay menos de 40 filas montadas, acceso al último registro y conservación de datos al cancelar una edición. Se añade separación explícita a las acciones de ahorros.
- El contraste de los controles seleccionados usa el mismo criterio del tema. Se conservan la fuente Manrope, el negro AMOLED, el resplandor del tema, la wallet, los avisos y la sincronización BCV/UVC.

## Validación

- Flutter: **735 casos validados y 1 omitido**. La primera suite completa terminó con 729 aprobados y 6 fallos por expectativas que aún buscaban el título anterior de novedades (`full-117.log`). Se actualizaron solo esas tres cadenas en dos archivos de pruebas; su repetición completa terminó con **20/20 aprobados** (`release-regressions-117.log`). No hubo cambios de producto después de esa suite.
- Historial sintético: 10.000 registros totales; cuenta con 9.000 coincidentes, **2 filas montadas al abrir y 11 al final**; tarjeta con 8.000 coincidentes en el mes, **4 al abrir y 11 al final**. Las pruebas comprueban el último registro, cancelación sin cambios financieros y conservación del desplazamiento al volver.
- Análisis final: **0 errores, 0 advertencias y 517 avisos informativos** (`analyze-final-117.log`). No se presenta como análisis libre de observaciones.
- Capturas con fuentes reales: `build/credit-117-qa`, `build/balances-117-qa` y secuencias de fotogramas en `build/design-117/navigation`. Revisadas en tamaños de 320 y 390 px, temas claro/oscuro y texto ampliado.

- Android en modo profile: recorrido completo **aprobado** en `emulator-5580`, paquete aislado `com.lacaprichosa.benchmark` y 10.000 movimientos sintéticos. Comprueba cambios repetidos de pestaña, historial y gesto de regresar, wallet, detalles, escritura real mediante el teclado de Android con texto/foco conservados, calendario y regreso. El teclado ocupó 343,24 dp; el botón de guardar siguió visible. Las cinco capturas finales se revisaron visualmente.
- La ejecución final y sus capturas están en `build/performance117-isolated`; [el informe del emulador](qa-3.7.3-build117-emulator.md) conserva métricas y procedimiento de repetición. Los intentos anteriores corrigieron exclusivamente el ejecutor de pruebas: conexión local del medidor, entrada de texto nativa en profile y medición de los márgenes de la ventana en lugar de los consumidos por el formulario. No requirieron cambios en el producto.
- Datos y solicitudes HTTP sintéticos; almacenamiento y programación nativa interceptados. La única llamada nativa de privacidad permitió capturar la actividad del paquete de pruebas. Se verificó el identificador antes de instalar y se conservó el paquete principal del emulador. No se conectó ni modificó un teléfono personal.

Las capturas y pruebas de fotogramas comprueban composición, interacción y ausencia de superposición. El emulador usa renderizado por software: sus tiempos no representan el rendimiento del teléfono del usuario ni permiten garantizar una tasa de FPS en él.

No se modifica el manifiesto público ni se realiza publicación en GitHub.

## APK

- Archivo: `C:\Users\Arturo\Downloads\sin-rial-3.7.3-prueba-build117.apk` y comprobante `.sha256`.
- Paquete `com.lacaprichosa.app`, versión **3.7.3**, código **117**; mínimo API 24, destino API 36; ARM de 32/64 bits y x86_64.
- Tamaño: **74.190.303 bytes**.
- SHA-256: `b9e117de29ab34f9f7c3e5d33e23a629729a2acdb3094b8e2c07e18232435778`.
- Certificado SHA-256: `6e0965ff509debd2db0a5b628f6d55441457cf2fff320b44e70d2d33e62aa2a3`, idéntico al de build 116. Firma APK v2 válida.
- ZIP alineado a 16 KB y segmentos ELF compatibles; los DEX no contienen `IntegrationTestPlugin`. Manrope y los recursos de Bancaribe coinciden con los fuentes.

Instalar sobre la versión actual sin desinstalar. Se conserva la APK anterior y una copia de los fuentes previos antes de sincronizar.

## Compilación reproducible

Ejecutar la compilación release después de las pruebas, con `flutter build apk --release` y sin `--no-pub`. Esto regenera el registro de plugins de producción, excluyendo `IntegrationTestPlugin`. No ejecutar pruebas Flutter en el mismo staging durante esa compilación. La verificación final inspecciona todos los archivos DEX de la APK.

## Publicación autorizada

El 2 de diciembre de 2026 el usuario autorizó publicar esta misma build 117. El apartado anterior documenta la entrega de prueba previa. La publicación conserva el binario, su hash y su firma; solo cambia el nombre del archivo a sin-rial-3.7.3-build117.apk. El manifiesto y las notas de GitHub corresponden a 3.7.3+117.
