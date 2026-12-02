part of 'main.dart';

/// Keep each currency separate: a legacy USD card is never part of the Bs sum.
class CreditWalletTotals {
  CreditWalletTotals(Iterable<Map<String, dynamic>> cards, this.currency) {
    for (final card in cards) {
      if (!isCreditCard(card) || card['currency'] != currency) continue;
      available = moneyAdd(available, creditAvailable(card));
      debt = moneyAdd(debt, creditDebt(card));
      count++;
    }
  }
  final String currency;
  double available = 0, debt = 0;
  int count = 0;
}

List<Map<String, dynamic>> creditPaymentAccounts(
  _RialAppState app,
  String currency,
) => app
    .usableAccounts()
    .where(
      (account) =>
          !isCreditCard(account) &&
          !isCestaticketFood(account) &&
          account['currency'] == currency &&
          (account['kind'] == 'national' ||
              banks.any((bank) => bank.first == account['provider'])),
    )
    .toList();

Decimal _creditDecimal(String text, String label) {
  final value = Decimal.tryParse(text.trim().replaceAll(',', '.'));
  if (text.trim().isEmpty) return Decimal.zero;
  if (value == null) throw FormatException('$label: escribe un número válido.');
  return value;
}

class CreditWalletQuote extends StatelessWidget {
  const CreditWalletQuote({super.key, required this.app});
  final _RialAppState app;

  @override
  Widget build(BuildContext context) {
    final t = app.theme;
    final quote = app.officialCreditIndex;
    final loading = app.creditIndexLoading;
    final failed = app.creditIndexStatus == 'error';
    final date = quote == null
        ? null
        : DateTime.tryParse(quote['date'].toString());
    return Container(
      key: const ValueKey('wallet-uvc-quote'),
      padding: const EdgeInsets.fromLTRB(14, 12, 8, 12),
      decoration: RialSurface.control(t),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  quote == null
                      ? 'Valor UVC no disponible'
                      : '1 UVC = Bs. ${numberValue(quote['index']).toStringAsFixed(8).replaceAll('.', ',')}',
                  style: TextStyle(
                    color: t.ink,
                    fontSize: 14,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                const SizedBox(height: 4),
                if (date != null)
                  Text(
                    'Publicado ${formatDate(date)} · BCV',
                    style: TextStyle(color: t.muted, fontSize: 12),
                  ),
                if (loading || failed || quote == null)
                  Padding(
                    padding: const EdgeInsets.only(top: 3),
                    child: Text(
                      loading
                          ? 'Consultando el valor oficial…'
                          : failed && quote != null
                          ? '${app.creditIndexErrorLabel} Se muestra el último valor publicado.'
                          : failed
                          ? app.creditIndexErrorLabel
                          : 'Actualiza para consultar el valor oficial.',
                      style: TextStyle(
                        color: t.muted,
                        fontSize: 12,
                        height: 1.35,
                      ),
                    ),
                  ),
              ],
            ),
          ),
          if (loading)
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 14),
              child: RialLoadingIndicator(
                color: t.accent,
                size: 24,
                semanticsLabel: 'Consultando UVC',
              ),
            )
          else
            CircleTool(
              theme: t,
              icon: CupertinoIcons.refresh,
              label: 'Actualizar UVC',
              onTap: () => unawaited(
                app.refreshCreditIndex(force: true, forEditor: true),
              ),
            ),
        ],
      ),
    );
  }
}

class CreditWalletView extends StatefulWidget {
  const CreditWalletView({super.key, required this.app});
  final _RialAppState app;
  @override
  State<CreditWalletView> createState() => _CreditWalletViewState();
}

class _CreditWalletViewState extends State<CreditWalletView> {
  String? selectedId;
  final _expandedCardKey = GlobalKey();
  double? _expandedHeight;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) unawaited(widget.app.refreshCreditIndex(forEditor: true));
    });
  }

  @override
  Widget build(BuildContext context) {
    final app = widget.app;
    final t = app.theme;
    final all = app.maps('accounts').where(isCreditCard).toList();
    final cards = all.where((card) => card['currency'] == 'VES').toList();
    final legacy = all.where((card) => card['currency'] != 'VES').toList();
    final totals = CreditWalletTotals(all, 'VES');
    if (!cards.any((card) => card['id'] == selectedId)) {
      selectedId = cards.lastOrNull?['id']?.toString();
    }
    return CupertinoPageScaffold(
      backgroundColor: t.bg,
      navigationBar: RialNavigationBar(
        transitionBetweenRoutes: false,
        middle: const Text('Tarjetas de crédito'),
        trailing: CircleTool(
          theme: t,
          icon: CupertinoIcons.plus,
          label: 'Agregar tarjeta',
          onTap: () => app.openCreditEditor(context),
        ),
      ),
      child: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 600),
            child: ListView(
              padding: const EdgeInsets.fromLTRB(18, 22, 18, 30),
              children: [
                Text(
                  'Crédito disponible',
                  textAlign: TextAlign.center,
                  style: TextStyle(color: t.muted, fontSize: 15),
                ),
                const SizedBox(height: 8),
                FittedBox(
                  fit: BoxFit.scaleDown,
                  child: Text(
                    app.secureMoney(totals.available, 'VES'),
                    key: const ValueKey('wallet-available-ves'),
                    style: TextStyle(
                      color: t.ink,
                      fontSize: 36,
                      fontWeight: FontWeight.w700,
                      fontFeatures: const [ui.FontFeature.tabularFigures()],
                    ),
                  ),
                ),
                const SizedBox(height: 8),
                Text(
                  'Deuda total ${app.secureMoney(totals.debt, 'VES')}',
                  key: const ValueKey('wallet-debt-ves'),
                  textAlign: TextAlign.center,
                  style: TextStyle(color: t.muted, fontSize: 15),
                ),
                const SizedBox(height: 8),
                Text(
                  'Bolívares · Nominales e indexadas en UVC',
                  textAlign: TextAlign.center,
                  style: TextStyle(color: t.muted, fontSize: 12),
                ),
                const SizedBox(height: 16),
                CreditWalletQuote(app: app),
                const SizedBox(height: 24),
                if (cards.isNotEmpty) _walletStack(cards),
                if (all.isNotEmpty) CreditWalletNotices(app: app),
                if (all.isEmpty) ...[
                  Icon(CupertinoIcons.creditcard, color: t.accent, size: 48),
                  const SizedBox(height: 16),
                  Text(
                    'Tus tarjetas, en un solo lugar',
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      color: t.ink,
                      fontSize: 22,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  const SizedBox(height: 20),
                  PrimaryActionButton(
                    theme: t,
                    label: 'Agregar tarjeta',
                    onPressed: () => app.openCreditEditor(context),
                  ),
                ],
                if (legacy.isNotEmpty) ...[
                  const SizedBox(height: 24),
                  Text(
                    'Tarjetas en otras monedas',
                    style: TextStyle(
                      color: t.ink,
                      fontSize: 18,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  const SizedBox(height: 6),
                  Text(
                    'Se conservan por separado del total en bolívares.',
                    style: TextStyle(color: t.muted, fontSize: 13, height: 1.4),
                  ),
                  const SizedBox(height: 12),
                  for (final card in legacy)
                    Padding(
                      padding: const EdgeInsets.only(bottom: 12),
                      child: OptionField(
                        key: ValueKey('wallet-legacy-${card['id']}'),
                        theme: t,
                        label:
                            '${shortProviderName(card['provider']?.toString() ?? '')} · ${displayCurrency(card['currency'].toString())}',
                        value:
                            '${app.secureMoney(creditAvailable(card), card['currency'].toString())} disponibles',
                        logoProvider: card['provider']?.toString(),
                        onTap: () => _details(card),
                      ),
                    ),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }

  void _details(Map<String, dynamic> card) => widget.app.pushPage(
    context,
    (_) => CreditCardDetailPage(app: widget.app, cardId: card['id'].toString()),
  );

  Widget _walletStack(List<Map<String, dynamic>> cards) {
    final t = widget.app.theme;
    final selected = cards.indexWhere((card) => card['id'] == selectedId);
    final expandedHeight =
        _expandedHeight ?? MediaQuery.textScalerOf(context).scale(180) + 95;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      final measured = _expandedCardKey.currentContext?.size?.height;
      if (measured != null &&
          (_expandedHeight == null ||
              (_expandedHeight! - measured - 12).abs() > .5)) {
        setState(() => _expandedHeight = measured + 12);
      }
    });
    const peek = 62.0;
    final duration = RialMotion.duration(context, RialMotion.navigation);
    return SizedBox(
      height: expandedHeight + (cards.length - 1) * peek,
      child: Stack(
        clipBehavior: Clip.none,
        children: [
          for (var i = 0; i < cards.length; i++)
            AnimatedPositioned(
              key: ValueKey('wallet-position-${cards[i]['id']}'),
              duration: duration,
              curve: RialMotion.curve,
              left: 0,
              right: 0,
              top: i * peek + (i > selected ? expandedHeight - peek : 0),
              height: i == selected ? expandedHeight : peek + 12,
              // Lay out the card at its destination height while its viewport
              // animates. Otherwise the expanded text briefly receives the
              // collapsed header's constraints and overflows during the tap.
              child: ClipRect(
                child: OverflowBox(
                  alignment: Alignment.topCenter,
                  minHeight: i == selected ? 0 : peek + 12,
                  maxHeight: i == selected ? double.infinity : peek + 12,
                  child: Semantics(
                    button: true,
                    selected: i == selected,
                    label:
                        '${shortProviderName(cards[i]['provider']?.toString() ?? '')}, ${creditNetwork(cards[i])}, ${cards[i]['lastFour'] ?? ''}',
                    child: i == selected
                        ? Column(
                            key: _expandedCardKey,
                            mainAxisSize: MainAxisSize.min,
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              PressFeedback(
                                key: ValueKey('wallet-card-${cards[i]['id']}'),
                                onTap: () => _details(cards[i]),
                                child: BankCardFace(
                                  account: cards[i],
                                  app: widget.app,
                                  compact: true,
                                ),
                              ),
                              const SizedBox(height: 10),
                              Row(
                                children: [
                                  Expanded(
                                    child: SecondaryActionButton(
                                      theme: t,
                                      label: 'Detalles',
                                      onPressed: () => _details(cards[i]),
                                    ),
                                  ),
                                  const SizedBox(width: 10),
                                  Expanded(
                                    child: SecondaryActionButton(
                                      theme: t,
                                      label: 'Pagar',
                                      onPressed: () => widget.app.payCreditCard(
                                        context,
                                        cards[i],
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                            ],
                          )
                        : PressFeedback(
                            key: ValueKey('wallet-card-${cards[i]['id']}'),
                            onTap: () => setState(
                              () => selectedId = cards[i]['id'].toString(),
                            ),
                            child: _walletHeader(cards[i]),
                          ),
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }

  Widget _walletHeader(Map<String, dynamic> card) {
    final design = resolveCardDesign(card);
    final network = card['cardNetwork']?.toString() ?? 'visa';
    final light =
        design?.light ?? creditNetworkLight(network, creditTier(card));
    final ink = light ? const Color(0xFF202629) : const Color(0xFFF8FAFC);
    return Container(
      padding: const EdgeInsets.fromLTRB(14, 10, 14, 20),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: ink.withValues(alpha: .12)),
        gradient: LinearGradient(
          colors:
              design?.colors ?? creditNetworkColors(network, creditTier(card)),
        ),
      ),
      child: Row(
        children: [
          LogoBadge(
            provider: card['provider']?.toString() ?? '',
            kind: 'credit',
            theme: widget.app.theme,
            size: 30,
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              shortProviderName(card['provider']?.toString() ?? ''),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                color: ink,
                fontSize: 15,
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
          const SizedBox(width: 8),
          Text(
            card['lastFour']?.toString().isNotEmpty == true
                ? '•• ${card['lastFour']}'
                : creditNetwork(card),
            style: TextStyle(color: ink, fontSize: 12),
          ),
          const SizedBox(width: 6),
          Icon(CupertinoIcons.chevron_down, color: ink, size: 16),
        ],
      ),
    );
  }
}

extension _CreditCreationWizard on _CreditCardEditorState {
  void scrollWizardToTop() {
    FocusScope.of(context).unfocus();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted && wizardScroll.hasClients) wizardScroll.jumpTo(0);
    });
  }

  void wizardBack() {
    if (wizardStep == 0) {
      Navigator.pop(context);
    } else {
      changeCreditDraft(() {
        wizardStep--;
        reviewDraft = null;
      });
      scrollWizardToTop();
    }
  }

  void wizardNext() {
    if (wizardStep >= 2) {
      save();
      return;
    }
    try {
      if (wizardStep == 1) {
        if (basis == 'uvc') {
          if (indexLoading || parseAmount(index.text) <= 0) {
            throw const FormatException(
              'Actualiza el valor oficial de la UVC antes de continuar.',
            );
          }
          final approved = _creditDecimal(uvcLimit.text, 'Límite UVC');
          final owed = _creditDecimal(uvcDebt.text, 'Deuda UVC');
          if (approved <= Decimal.zero ||
              owed < Decimal.zero ||
              owed > approved) {
            throw const FormatException(
              'El límite debe ser mayor que cero y la deuda no puede superarlo.',
            );
          }
        } else if (parseAmount(limit.text) <= 0 || parseAmount(debt.text) < 0) {
          throw const FormatException(
            'Indica el límite aprobado y revisa la deuda actual.',
          );
        }
      }
      changeCreditDraft(() {
        wizardStep++;
        reviewDraft = null;
      });
      scrollWizardToTop();
    } on FormatException catch (e) {
      showModernNotice(context, title: 'Revisa la tarjeta', message: e.message);
    }
  }

  Widget paymentAccountField() {
    final t = widget.app.theme;
    final accounts = creditPaymentAccounts(widget.app, currency);
    final selected = accounts
        .where((account) => account['id'] == paymentAccountId)
        .firstOrNull;
    return Padding(
      padding: const EdgeInsets.only(top: 16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          OptionField(
            key: const ValueKey('credit-payment-account'),
            theme: t,
            label: 'Cuenta bancaria para pagar',
            value: selected == null
                ? (accounts.isEmpty
                      ? 'Sin cuenta de pago'
                      : 'Seleccionar cuenta')
                : '${accountPrimaryName(selected)} · ${displayCurrency(currency)}',
            logoProvider: selected?['provider']?.toString(),
            icon: CupertinoIcons.building_2_fill,
            onTap: () {
              if (accounts.isEmpty) {
                showModernNotice(
                  context,
                  title: 'Sin cuenta de pago',
                  message:
                      'Puedes guardar la tarjeta y luego agregar una cuenta bancaria en ${displayCurrency(currency)} desde Cuentas. Después podrás vincularla al editar esta tarjeta.',
                );
                return;
              }
              showModernActionSheet(
                context,
                title: 'Cuenta para pagar la tarjeta',
                actions: [
                  for (final account in accounts)
                    ModernSheetAction(
                      title: accountPrimaryName(account),
                      subtitle:
                          '${displayCurrency(currency)} · ${widget.app.secureMoney(numberValue(account['balance']), currency)}',
                      icon: CupertinoIcons.building_2_fill,
                      logoProvider: account['provider']?.toString(),
                      selected: account['id'] == paymentAccountId,
                      onPressed: () => changeCreditDraft(
                        () => paymentAccountId = account['id'].toString(),
                      ),
                    ),
                ],
              );
            },
          ),
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 8),
            child: Text(
              accounts.isEmpty
                  ? 'Agrega una cuenta bancaria en Cuentas y vincúlala al editar la tarjeta.'
                  : 'Usaremos esta cuenta al registrar un abono. Podrás cambiarla antes de guardar el pago.',
              style: TextStyle(color: t.muted, fontSize: 12, height: 1.45),
            ),
          ),
        ],
      ),
    );
  }

  Widget buildCreationWizard(
    Widget Function(String, TextEditingController) input,
  ) {
    final t = widget.app.theme;
    const titles = [
      'Tu tarjeta',
      'Límite y deuda',
      'Datos y pago',
      'Revisar tarjeta',
    ];
    return CupertinoPageScaffold(
      backgroundColor: t.bg,
      navigationBar: RialNavigationBar(
        transitionBetweenRoutes: false,
        middle: const Text('Nueva tarjeta'),
        leading: CircleTool(
          theme: t,
          icon: CupertinoIcons.chevron_left,
          label: wizardStep == 0 ? 'Cancelar' : 'Paso anterior',
          onTap: wizardBack,
        ),
      ),
      child: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 600),
            child: Column(
              children: [
                Expanded(
                  child: ListView(
                    controller: wizardScroll,
                    padding: const EdgeInsets.fromLTRB(18, 18, 18, 20),
                    children: [
                      Row(
                        children: [
                          for (var i = 0; i < titles.length; i++)
                            Expanded(
                              child: AnimatedContainer(
                                duration: RialMotion.duration(
                                  context,
                                  RialMotion.control,
                                ),
                                curve: RialMotion.curve,
                                height: 4,
                                margin: EdgeInsets.only(right: i == 3 ? 0 : 6),
                                decoration: BoxDecoration(
                                  color: i <= wizardStep ? t.accent : t.border,
                                  borderRadius: BorderRadius.circular(4),
                                ),
                              ),
                            ),
                        ],
                      ),
                      const SizedBox(height: 16),
                      Text(
                        'Paso ${wizardStep + 1} de 4',
                        style: TextStyle(color: t.muted, fontSize: 12),
                      ),
                      const SizedBox(height: 6),
                      Text(
                        titles[wizardStep],
                        key: ValueKey('credit-wizard-step-$wizardStep'),
                        style: TextStyle(
                          color: t.ink,
                          fontSize: 25,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      const SizedBox(height: 18),
                      if (wizardStep == 0) ..._identityStep(),
                      if (wizardStep == 1) ..._amountStep(input),
                      if (wizardStep == 2) ...[
                        input('Nombre personalizado (opcional)', label),
                        input('Titular de la tarjeta (opcional)', holder),
                        input('Últimos 4 dígitos (opcional)', lastFour),
                        paymentAccountField(),
                        input('Mínimo pendiente en bolívares', minimum),
                        const SizedBox(height: 14),
                        _dayField(
                          'Día de corte',
                          cutDay,
                          (value) => cutDay = value,
                        ),
                        _dayField(
                          'Día de pago',
                          dueDay,
                          (value) => dueDay = value,
                        ),
                      ],
                      if (wizardStep == 3 && reviewDraft != null)
                        ..._reviewStep(reviewDraft!),
                    ],
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(18, 8, 18, 8),
                  child: Row(
                    children: [
                      if (wizardStep > 0) ...[
                        Expanded(
                          child: SecondaryActionButton(
                            theme: t,
                            label: 'Atrás',
                            onPressed: wizardBack,
                          ),
                        ),
                        const SizedBox(width: 12),
                      ],
                      Expanded(
                        flex: 2,
                        child: PrimaryActionButton(
                          key: ValueKey(
                            wizardStep == 3
                                ? 'credit-wizard-confirm'
                                : 'credit-wizard-next',
                          ),
                          theme: t,
                          label: wizardStep == 3
                              ? 'Guardar tarjeta'
                              : wizardStep == 2
                              ? 'Revisar tarjeta'
                              : 'Continuar',
                          onPressed: wizardStep == 3 ? save : wizardNext,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  List<Widget> _identityStep() {
    final t = widget.app.theme;
    return [
      AppPillSelector(
        theme: t,
        value: network,
        items: [
          if (design != 'bancamiga-rio' && design != 'bancamiga-zona')
            const KindSelectorItem(
              value: 'visa',
              label: 'Visa',
              icon: CupertinoIcons.creditcard,
            ),
          const KindSelectorItem(
            value: 'mastercard',
            label: 'Mastercard',
            icon: CupertinoIcons.creditcard,
          ),
        ],
        onChanged: (value) => changeCreditDraft(() {
          network = value;
          tier = creditTierForNetwork(network, tier);
          for (final option in designsForBank(provider, credit: true)) {
            if (option.id == design &&
                option.network.isNotEmpty &&
                option.network != value)
              design = 'auto';
          }
        }),
      ),
      const SizedBox(height: 16),
      CreditCardFace(
        app: widget.app,
        card: {
          'kind': 'credit',
          'provider': provider,
          'label': label.text,
          'cardNetwork': network,
          'cardTier': tier,
          'cardDesign': design,
          'currency': 'VES',
          'creditLimit': 0,
          'balance': 0,
          'lastFour': lastFour.text,
          'creditMinimumDue': parseAmount(minimum.text),
          'cutDay': cutDay,
          'dueDay': dueDay,
        },
      ),
      const SizedBox(height: 18),
      OptionField(
        theme: t,
        label: 'Banco',
        value: providerName(provider),
        logoProvider: provider,
        onTap: () => showModernActionSheet(
          context,
          title: 'Banco',
          actions: [
            for (final bank in banks)
              ModernSheetAction(
                title: bank.last,
                icon: CupertinoIcons.building_2_fill,
                logoProvider: bank.first,
                selected: bank.first == provider,
                onPressed: () => changeCreditDraft(() {
                  provider = bank.first;
                  design = 'auto';
                }),
              ),
          ],
        ),
      ),
      CardDesignPicker(
        theme: t,
        provider: provider,
        value: design,
        credit: true,
        onChanged: (value) => changeCreditDraft(() {
          design = value;
          for (final option in designsForBank(provider, credit: true)) {
            if (option.id == value && option.network.isNotEmpty) {
              network = option.network;
              tier = creditTierForNetwork(network, tier);
            }
          }
        }),
      ),
      OptionField(
        key: const ValueKey('credit-tier-picker'),
        theme: t,
        label: 'Categoría de tarjeta',
        value: tier,
        icon: CupertinoIcons.creditcard,
        onTap: () => pickValue(
          context,
          creditCardTiersForNetwork(network),
          tier,
          (value) => changeCreditDraft(() {
            tier = value;
            if (design == 'auto') design = 'generic';
          }),
        ),
      ),
    ];
  }

  List<Widget> _amountStep(
    Widget Function(String, TextEditingController) input,
  ) {
    final t = widget.app.theme;
    return [
      AppPillSelector(
        theme: t,
        value: basis,
        items: const [
          KindSelectorItem(
            value: 'nominal',
            label: 'Bolívares',
            icon: CupertinoIcons.money_dollar_circle,
          ),
          KindSelectorItem(
            value: 'uvc',
            label: 'UVC',
            icon: CupertinoIcons.arrow_2_circlepath,
          ),
        ],
        onChanged: (value) {
          changeCreditDraft(() {
            basis = value;
            currency = 'VES';
          });
          if (value == 'uvc') unawaited(loadIndex());
        },
      ),
      const SizedBox(height: 14),
      if (basis == 'uvc') ...[
        _officialUvcValue(),
        input('Límite de crédito en UVC', uvcLimit),
        input('Deuda actual en UVC', uvcDebt),
        const SizedBox(height: 14),
        Text(
          'Usa las unidades de tu estado de cuenta. El cupo aprobado se guarda en bolívares; la deuda UVC se actualiza con el valor oficial.',
          style: TextStyle(color: t.muted, fontSize: 13, height: 1.45),
        ),
      ] else ...[
        input('Límite de crédito en bolívares', limit),
        input('Deuda actual en bolívares', debt),
        const SizedBox(height: 14),
        Text(
          'Registra el límite aprobado y la deuda que tienes hoy. El disponible se calcula con ambos.',
          style: TextStyle(color: t.muted, fontSize: 13, height: 1.45),
        ),
      ],
    ];
  }

  Widget _officialUvcValue() {
    final t = widget.app.theme;
    final available = parseAmount(index.text) > 0;
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: RialSurface.control(t),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  available
                      ? '1 UVC = Bs. ${parseAmount(index.text).toStringAsFixed(8).replaceAll('.', ',')}'
                      : 'Valor UVC no disponible',
                  style: TextStyle(
                    color: t.ink,
                    fontSize: 15,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const SizedBox(height: 6),
                Text(
                  indexLoading
                      ? 'Consultando el BCV…'
                      : available
                      ? 'Publicado ${formatDate(indexDate)} · BCV'
                      : 'Conéctate y actualiza para continuar.',
                  style: TextStyle(color: t.muted, fontSize: 12, height: 1.4),
                ),
                if (widget.app.creditIndexStatus == 'error' && !indexLoading)
                  Text(
                    '${widget.app.creditIndexErrorLabel}${available ? ' Se muestra el último valor publicado.' : ''}',
                    style: TextStyle(color: t.muted, fontSize: 12, height: 1.4),
                  ),
              ],
            ),
          ),
          if (indexLoading)
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 14),
              child: RialLoadingIndicator(
                color: t.accent,
                size: 24,
                semanticsLabel: 'Consultando UVC',
              ),
            )
          else
            CircleTool(
              theme: t,
              icon: CupertinoIcons.refresh,
              label: 'Actualizar UVC',
              onTap: () => unawaited(loadIndex(force: true)),
            ),
        ],
      ),
    );
  }

  Widget _dayField(String label, int value, void Function(int) change) =>
      OptionField(
        theme: widget.app.theme,
        label: label,
        value: '$value de cada mes',
        icon: CupertinoIcons.calendar,
        onTap: () => pickValue(
          context,
          [for (var day = 1; day <= 31; day++) '$day'],
          '$value',
          (selected) => changeCreditDraft(() => change(int.parse(selected))),
        ),
      );

  List<Widget> _reviewStep(Map<String, dynamic> card) {
    final t = widget.app.theme;
    final account = widget.app.accountById(
      card['creditPaymentAccountId']?.toString() ?? '',
    );
    Widget line(String label, String value) => Padding(
      padding: const EdgeInsets.symmetric(vertical: 9),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(label, style: TextStyle(color: t.muted, fontSize: 12)),
          const SizedBox(height: 4),
          Text(
            value,
            style: TextStyle(
              color: t.ink,
              fontSize: 15,
              fontWeight: FontWeight.w600,
            ),
          ),
        ],
      ),
    );
    return [
      Text(
        'Confirma los datos antes de guardar.',
        style: TextStyle(color: t.muted, fontSize: 14),
      ),
      const SizedBox(height: 16),
      CreditCardFace(app: widget.app, card: card),
      const SizedBox(height: 16),
      line('Banco', providerName(card['provider'].toString())),
      line('Red y categoría', '${creditNetwork(card)} · ${creditTier(card)}'),
      line(
        'Diseño',
        resolveCardDesign(card)?.label ??
            '${creditNetwork(card)} ${creditTier(card)}',
      ),
      line(
        'Tipo de tarjeta',
        card['creditBasis'] == 'uvc'
            ? 'Bolívares indexados en UVC'
            : 'Bolívares',
      ),
      if (card['creditBasis'] == 'uvc') ...[
        line(
          'Valor oficial utilizado',
          '1 UVC = Bs. ${numberValue(card['creditIndex']).toStringAsFixed(8).replaceAll('.', ',')} · ${formatDate(DateTime.parse(card['creditIndexDate'].toString()))}',
        ),
        line(
          'Unidades registradas',
          'Límite ${uvcLimit.text} UVC · Deuda ${uvcDebt.text.isEmpty ? '0' : uvcDebt.text} UVC',
        ),
      ],
      line(
        'Límite aprobado',
        widget.app.secureMoney(numberValue(card['creditLimit']), 'VES'),
      ),
      line('Deuda actual', widget.app.secureMoney(creditDebt(card), 'VES')),
      line(
        'Crédito disponible',
        widget.app.secureMoney(creditAvailable(card), 'VES'),
      ),
      line(
        'Cuenta bancaria para pagar',
        account == null
            ? 'Sin cuenta de pago'
            : '${accountPrimaryName(account)} · ${displayCurrency(account['currency'].toString())}',
      ),
      line(
        'Nombre personalizado',
        card['label'].toString().isEmpty
            ? 'Sin nombre personalizado'
            : card['label'].toString(),
      ),
      line(
        'Titular',
        card['cardholderName'].toString().isEmpty
            ? 'Sin especificar'
            : card['cardholderName'].toString(),
      ),
      line(
        'Últimos 4 dígitos',
        card['lastFour'].toString().isEmpty
            ? 'Sin especificar'
            : card['lastFour'].toString(),
      ),
      line(
        'Corte y pago',
        'Corte: día ${card['cutDay']} · Pago: día ${card['dueDay']}',
      ),
      line(
        'Mínimo pendiente',
        widget.app.secureMoney(numberValue(card['creditMinimumDue']), 'VES'),
      ),
      line('Mantenimiento bancario', 'No aplica a esta tarjeta de crédito'),
    ];
  }
}
