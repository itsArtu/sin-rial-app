part of 'main.dart';

Future<material.TimeOfDay?> pickClockTime(
  BuildContext context,
  RTheme theme,
  DateTime initial,
) => material.showTimePicker(
  context: context,
  initialTime: material.TimeOfDay.fromDateTime(initial),
  initialEntryMode: material.TimePickerEntryMode.dial,
  helpText: 'Seleccionar hora',
  cancelText: 'Cancelar',
  confirmText: 'Aceptar',
  hourLabelText: 'Hora',
  minuteLabelText: 'Minutos',
  errorInvalidText: 'Hora no válida',
  builder: (context, child) => Localizations.override(
    context: context,
    // Spanish's default time pattern is 24-hour even when the OS flag is false.
    // Use a Spanish 12-hour locale as well as disabling the device override.
    locale: Locale(
      Localizations.localeOf(context).languageCode == 'es' ? 'es' : 'en',
      'US',
    ),
    delegates: const [GlobalMaterialLocalizations.delegate],
    child: MediaQuery(
      data: MediaQuery.of(context).copyWith(alwaysUse24HourFormat: false),
      child: material.Theme(
        data: material.ThemeData(
          useMaterial3: true,
          brightness: theme.dark ? Brightness.dark : Brightness.light,
          fontFamily: 'Manrope',
          colorScheme: material.ColorScheme.fromSeed(
            seedColor: theme.accent,
            brightness: theme.dark ? Brightness.dark : Brightness.light,
            primary: theme.accent,
            onPrimary: foregroundOn(theme.accent),
            surface: theme.card,
            onSurface: theme.ink,
          ),
          timePickerTheme: material.TimePickerThemeData(
            backgroundColor: theme.card,
            dialBackgroundColor: theme.field,
            dialHandColor: theme.accent,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(28),
            ),
          ),
        ),
        child: child!,
      ),
    ),
  ),
);
