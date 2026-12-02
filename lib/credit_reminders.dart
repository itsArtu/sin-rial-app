part of 'main.dart';

class CreditCardNotice {
  const CreditCardNotice(
    this.card,
    this.date,
    this.daysRemaining,
    this.payment,
  );
  final Map<String, dynamic> card;
  final DateTime date;
  final int daysRemaining;
  final bool payment;

  String get label {
    final event = payment ? 'Pago' : 'Corte';
    final when = switch (daysRemaining) {
      0 => 'hoy',
      1 => 'mañana',
      _ => 'en $daysRemaining días',
    };
    return '$event $when';
  }
}

/// Same calendar windows as Android CardReminder: payment 0–3, cutoff 0–1 days.
/// Calendar arithmetic avoids shortening a day when the device changes DST.
List<CreditCardNotice> upcomingCreditNotices(
  Iterable<Map<String, dynamic>> cards, {
  DateTime? now,
}) {
  final local = now ?? DateTime.now();
  final today = DateTime.utc(local.year, local.month, local.day);
  final notices = <CreditCardNotice>[];
  for (final card in cards) {
    final balance = numberValue(card['balance']);
    if (!isCreditCard(card) || !balance.isFinite || balance >= -.005) continue;
    for (final payment in [true, false]) {
      final day = numberValue(card[payment ? 'dueDay' : 'cutDay']).round();
      if (day < 1 || day > 31) continue;
      for (var month = 0; month <= 1; month++) {
        final lastDay = DateTime.utc(today.year, today.month + month + 1, 0);
        final date = DateTime.utc(
          lastDay.year,
          lastDay.month,
          math.min(day, lastDay.day),
        );
        final remaining = date.difference(today).inDays;
        if (remaining < 0 || remaining > (payment ? 3 : 1)) continue;
        notices.add(CreditCardNotice(card, date, remaining, payment));
      }
    }
  }
  notices.sort((a, b) {
    final date = a.date.compareTo(b.date);
    if (date != 0) return date;
    if (a.payment != b.payment) return a.payment ? -1 : 1;
    return a.card['id'].toString().compareTo(b.card['id'].toString());
  });
  return notices;
}

class CreditWalletNotices extends StatelessWidget {
  const CreditWalletNotices({super.key, required this.app});
  final _RialAppState app;

  @override
  Widget build(BuildContext context) {
    final cards = app.maps('accounts').where(isCreditCard).toList();
    if (cards.isEmpty) return const SizedBox.shrink();
    final t = app.theme;
    final enabled = app.state['creditRemindersEnabled'] != false;
    final notices = upcomingCreditNotices(cards);
    return Padding(
      key: const ValueKey('wallet-credit-notices'),
      padding: const EdgeInsets.only(top: 24),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  'Cortes y pagos',
                  style: TextStyle(
                    color: t.ink,
                    fontSize: 17,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
              CircleTool(
                theme: t,
                icon: CupertinoIcons.bell,
                label: 'Configurar avisos de tarjetas',
                onTap: () => app.pushPage(
                  context,
                  (_) => CreditReminderSettingsPage(app: app),
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          if (!enabled || notices.isEmpty)
            Text(
              !enabled ? 'Los avisos de tarjetas están desactivados.' : 'Sin cortes ni pagos próximos. Te avisaremos antes de cada fecha si hay deuda pendiente.',
              style: TextStyle(color: t.muted, fontSize: 13, height: 1.4),
            )
          else
            for (final notice in notices)
              Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: PressFeedback(
                  onTap: () => app.pushPage(
                    context,
                    (_) => CreditCardDetailPage(
                      app: app,
                      cardId: notice.card['id'].toString(),
                    ),
                  ),
                  child: Container(
                    padding: const EdgeInsets.all(14),
                    decoration: RialSurface.control(t),
                    child: Row(
                      children: [
                        Icon(
                          notice.payment
                              ? CupertinoIcons.calendar_badge_plus
                              : CupertinoIcons.calendar,
                          color: t.accent,
                          size: 22,
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                '${shortProviderName(notice.card['provider']?.toString() ?? '')} · ${notice.label}',
                                style: TextStyle(
                                  color: t.ink,
                                  fontSize: 14,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                              const SizedBox(height: 4),
                              Text(
                                notice.payment &&
                                        numberValue(
                                              notice.card['creditMinimumDue'],
                                            ) >
                                            0
                                    ? 'Mínimo ${app.secureMoney(numberValue(notice.card['creditMinimumDue']), notice.card['currency']?.toString() ?? 'VES')}'
                                    : formatDate(notice.date),
                                style: TextStyle(color: t.muted, fontSize: 12),
                              ),
                            ],
                          ),
                        ),
                        Icon(
                          CupertinoIcons.chevron_right,
                          color: t.muted,
                          size: 14,
                        ),
                      ],
                    ),
                  ),
                ),
              ),
        ],
      ),
    );
  }
}

class CreditReminderSettingsPage extends StatelessWidget {
  const CreditReminderSettingsPage({super.key, required this.app});
  final _RialAppState app;

  @override
  Widget build(BuildContext context) {
    final t = app.theme;
    return CupertinoPageScaffold(
      backgroundColor: t.bg,
      navigationBar: const RialNavigationBar(
        middle: Text('Avisos de tarjetas'),
      ),
      child: SafeArea(
        child: ListView(
          padding: const EdgeInsets.all(18),
          children: [
            SettingsSwitchTile(
              theme: t,
              icon: CupertinoIcons.creditcard,
              title: 'Cortes y pagos',
              subtitle: 'Corte: desde el día anterior. Pago: desde 3 días antes. Solo si hay deuda pendiente.',
              value: app.state['creditRemindersEnabled'] != false,
              onTap: () {
                app.mutate(
                  () => app.state['creditRemindersEnabled'] =
                      app.state['creditRemindersEnabled'] == false,
                );
                app.scheduleDailyReminderFromState();
              },
            ),
            SecondaryActionButton(
              theme: t,
              label: 'Hora del aviso · ${app.dailyReminderLabel}',
              onPressed: () async {
                final picked = await pickModernTime(
                  context: context,
                  theme: t,
                  initial: DateTime(
                    2000,
                    1,
                    1,
                    app.dailyReminderHour,
                    app.dailyReminderMinute,
                  ),
                );
                if (picked == null || !context.mounted) return;
                app.mutate(() {
                  app.state['dailyReminderHour'] = picked.hour;
                  app.state['dailyReminderMinute'] = picked.minute;
                });
                app.scheduleDailyReminderFromState();
              },
            ),
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 12),
              child: Text(
                'Esta hora se comparte con los demás recordatorios. Los avisos se agrupan para evitar repeticiones y se retiran al saldar la deuda.',
                style: TextStyle(color: t.muted, fontSize: 13, height: 1.4),
              ),
            ),
            ReminderPermissions(theme: t),
          ],
        ),
      ),
    );
  }
}
