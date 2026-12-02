# QA aislada build 117 — 2026-12-02

Resultado final: PASS, un recorrido de integración con 26 pasos, 10.000 movimientos sintéticos (2.500 de crédito), en `emulator-5580` / `SinRialInstallQA35`.

Verificados: tres vueltas Inicio/Plan/Menú, lista de movimientos y gesto real de regreso, billetera, detalle de crédito expandido, descripción de transferencia con teclado Android y texto exacto retenido, calendario y confirmación. Insets de teclado: 343,238 dp. No se guardó ningún movimiento nuevo ni cambió el saldo sintético del banco.

Los cinco PNG de esta carpeta pertenecen a la pasada final y fueron abiertos y revisados visualmente. Los intentos anteriores de captura mediante conversión de superficie o ADB produjeron imágenes obsoletas/negras; no se usan como evidencia. La pasada final usa ADB `exec-out screencap` con confirmación por extensión VM antes de continuar.

## Aislamiento

El APK profile se compiló en `C:\Users\Arturo\AppData\Local\Temp\sin-rial-benchmark117-20261202`, con `applicationId=com.lacaprichosa.benchmark` y namespace original intacto. AAPT verificó ese identificador antes de instalar. El script comprueba además `ro.kernel.qemu=1`, serial fijo y ventana de benchmark antes de cada escritura nativa. Se ejecutó `flutter drive --use-application-binary=... --keep-app-running -d emulator-5580`. No hubo desinstalaciones. Los archivos `product-package-before/after-117.txt` son idénticos.

La única llamada nativa de UI previa al mock configura privacidad desactivada en la ventana del benchmark, igual que la fixture. Todas las lecturas/guardados de estado y programación nativa se simulan. El tráfico HTTP de la app también se simula; la única solicitud interceptada fue la consulta USDT de apertura. Las tasas, fechas y balances de las capturas son datos de prueba, no una consulta financiera en vivo.

El registrador VM se conecta localmente antes de instalar el mock HTTP. En profile, `tester.enterText` envía el cliente ficticio -1 que Flutter solo admite en debug; por eso se sustituyó por `adb shell input text` real. La apertura del teclado se mide en `tester.view.viewInsets`, porque CupertinoPageScaffold consume los insets del MediaQuery de sus descendientes.

## Métricas y límites

Pestañas: 38 frames; construcción media 3,746 ms, rasterizado medio 56,177 ms. Rutas/menús: 106 frames; construcción media 3,750 ms, rasterizado medio 55,717 ms. Inicio hasta estabilizar: 2.426 ms, incluyendo el bombeo del test. RSS al terminar: 309.239.808 bytes. El JSON conserva percentiles y muestras.

Estas cifras describen una ejecución con Impeller/OpenGLES en un emulador headless con renderizado por software. No validan 60/120 FPS, batería ni fluidez en un teléfono y no constituyen una comparación antes/después.

## Repetición

Conservar el procedimiento de `docs/performance-20260916.md`: crear una copia temporal, cambiar únicamente el applicationId de Gradle a benchmark, mantener el namespace, preparar dependencias y compilar profile x64 con `integration_test/navigation_117_test.dart`. Ejecutar `scripts/profile-navigation-117.ps1` únicamente desde esa copia. Nunca ejecutar este target con Flutter drive contra la app personal o un teléfono. El driver y script aplican guardas adicionales y los pasos tienen tiempos máximos de espera.
