// Value of Gain — "Should I sell these calves, or put more weight on them?"
//
// Android half of the pair; the iPhone screen is
// `HonestCattleApp/Views/Tools/ValueOfGainView.swift`. The arithmetic and
// every sentence come from `lib/models/value_of_gain.dart`, so the two screens
// can look like their own platform while answering identically.
//
// Two deliberate choices here:
//
//  1. The starting prices come from this week's statewide auction report over
//     the live feed, not from constants baked into the app. A calculator that
//     opens on a stale price teaches the wrong thing on the first screen.
//  2. The line-by-line arithmetic is always visible, not behind a disclosure.
//     The whole point is that the conclusion is counter-intuitive — a rancher
//     who cannot see the steps has no reason to believe the answer.

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../models/value_of_gain.dart';
import '../../services/hc_data_service.dart';
import '../../utils/theme.dart';
import '../../widgets/common_widgets.dart';

class ValueOfGainView extends StatefulWidget {
  const ValueOfGainView({super.key});

  @override
  State<ValueOfGainView> createState() => _ValueOfGainViewState();
}

class _ValueOfGainViewState extends State<ValueOfGainView> {
  // Held as text so a half-typed "4" doesn't snap to 4 and fight the keyboard.
  final _weightNow = TextEditingController();
  final _priceNow = TextEditingController();
  final _saleWeight = TextEditingController();
  final _salePrice = TextEditingController();
  final _costOfGain = TextEditingController();
  final _head = TextEditingController();

  ValueOfGainDefaults _defaults = ValueOfGainDefaults.fallback;
  bool _defaultsAreLive = false;

  @override
  void initState() {
    super.initState();
    // Seed from the fallback immediately so the screen is never empty, then
    // upgrade in place if this week's report comes back.
    _seed(_defaults);
    for (final c in _controllers) {
      c.addListener(() => setState(() {}));
    }
    _loadLiveDefaults();
  }

  List<TextEditingController> get _controllers =>
      [_weightNow, _priceNow, _saleWeight, _salePrice, _costOfGain, _head];

  @override
  void dispose() {
    for (final c in _controllers) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> _loadLiveDefaults() async {
    final snap = await HcDataService().fetchLatestAuction();
    if (!mounted || snap == null) return;
    final live = ValueOfGainDefaults.fromBands(
      snap.steerBands,
      saleDate: snap.saleDate,
    );
    if (live == null) return;
    setState(() {
      _defaults = live;
      _defaultsAreLive = true;
      _seed(live);
    });
  }

  void _seed(ValueOfGainDefaults d) {
    _weightNow.text = _trimmed(d.weightNow);
    _priceNow.text = d.priceNow.toStringAsFixed(2);
    _saleWeight.text = _trimmed(d.saleWeight);
    _salePrice.text = d.salePrice.toStringAsFixed(2);
    _costOfGain.text = d.costOfGain.toStringAsFixed(2);
    _head.text = d.head.toString();
  }

  String _trimmed(double v) =>
      v == v.roundToDouble() ? v.round().toString() : v.toStringAsFixed(1);

  double _number(TextEditingController c) =>
      double.tryParse(c.text.trim()) ?? double.nan;

  ValueOfGainInput get _input => ValueOfGainInput(
        weightNow: _number(_weightNow),
        priceNow: _number(_priceNow),
        saleWeight: _number(_saleWeight),
        salePrice: _number(_salePrice),
        costOfGain: _number(_costOfGain),
        head: _number(_head).isFinite ? _number(_head).round() : 0,
      );

  @override
  Widget build(BuildContext context) {
    final input = _input;
    final problem = ValueOfGain.problem(input);
    final result = ValueOfGain.evaluate(input);

    return Scaffold(
      appBar: AppBar(title: const Text('Value of Gain')),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(AppTheme.standardPadding),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Put in what your calves weigh and what they are worth now, what '
              'you expect them to weigh and be worth when you sell, and what a '
              'pound of gain costs you all in. The number that decides it is '
              'the value of gain.',
              style: TextStyle(fontSize: 14, color: Colors.grey[700], height: 1.4),
            ),
            const SizedBox(height: 16),
            _inputsCard(input),
            const SizedBox(height: 16),
            if (problem != null)
              Text(
                problem.message,
                style: const TextStyle(
                  color: AppTheme.hcAlert,
                  fontWeight: FontWeight.w600,
                ),
              )
            else if (result != null) ...[
              _answerCard(result, input),
              const SizedBox(height: 16),
              _explanationCard(result, input),
              const SizedBox(height: 16),
              _arithmeticCard(result, input),
            ],
            const SizedBox(height: 20),
            _notes(),
            const SizedBox(height: 16),
            _sourceFooter(),
          ],
        ),
      ),
    );
  }

  // MARK: Inputs

  Widget _inputsCard(ValueOfGainInput input) {
    final problem = ValueOfGain.problem(input);
    final canBreakeven = problem == null ||
        problem == ValueOfGainProblem.negativeCostOfGain ||
        problem == ValueOfGainProblem.noHead;

    return AppCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _capsLabel('Your cattle'),
          const SizedBox(height: 8),
          _field('Weight now', 'lb', _weightNow),
          _field('Price now', '\$/cwt', _priceNow),
          _field('Expected sale weight', 'lb', _saleWeight),
          _field('Expected sale price', '\$/cwt', _salePrice),
          _field('Your cost of gain, all in', '\$/lb', _costOfGain),
          _field('Head', 'head', _head, decimal: false, last: true),
          const SizedBox(height: 12),
          Wrap(
            spacing: 10,
            runSpacing: 8,
            children: [
              OutlinedButton(
                onPressed: () {
                  _seed(_defaults);
                  FocusScope.of(context).unfocus();
                  setState(() {});
                },
                child: Text(
                  _defaultsAreLive
                      ? "Reset to this week's Montana prices"
                      : 'Reset to Montana prices',
                  style: const TextStyle(fontSize: 13),
                ),
              ),
              OutlinedButton(
                onPressed: canBreakeven
                    ? () {
                        final be = ValueOfGain.breakevenCostOfGain(
                          weightNow: input.weightNow,
                          priceNow: input.priceNow,
                          saleWeight: input.saleWeight,
                          salePrice: input.salePrice,
                        );
                        if (be == null) return;
                        _costOfGain.text = be.toStringAsFixed(2);
                        FocusScope.of(context).unfocus();
                        setState(() {});
                      }
                    : null,
                child: const Text(
                  'Set my cost to break-even',
                  style: TextStyle(fontSize: 13),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _field(
    String label,
    String unit,
    TextEditingController controller, {
    bool decimal = true,
    bool last = false,
  }) {
    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.symmetric(vertical: 4),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              Expanded(
                child: Text(
                  label,
                  style: TextStyle(fontSize: 14, color: Colors.grey[700]),
                ),
              ),
              SizedBox(
                width: 108,
                child: TextField(
                  controller: controller,
                  textAlign: TextAlign.right,
                  keyboardType: TextInputType.numberWithOptions(decimal: decimal),
                  inputFormatters: [
                    FilteringTextInputFormatter.allow(
                      decimal ? RegExp(r'[0-9.]') : RegExp(r'[0-9]'),
                    ),
                  ],
                  style: const TextStyle(
                    fontSize: 18,
                    fontWeight: FontWeight.w600,
                    fontFeatures: [FontFeature.tabularFigures()],
                  ),
                  decoration: const InputDecoration(
                    isDense: true,
                    contentPadding: EdgeInsets.symmetric(vertical: 8),
                  ),
                ),
              ),
              SizedBox(
                width: 46,
                child: Padding(
                  padding: const EdgeInsets.only(left: 8),
                  child: Text(
                    unit,
                    style: TextStyle(fontSize: 12, color: Colors.grey[500]),
                  ),
                ),
              ),
            ],
          ),
        ),
        if (!last) const Divider(height: 1),
      ],
    );
  }

  // MARK: Answer

  Widget _answerCard(ValueOfGainResult r, ValueOfGainInput input) {
    final good = r.paysOff ? AppTheme.hcForest : AppTheme.hcAlert;
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: AppTheme.hcCallout,
        borderRadius: BorderRadius.circular(AppTheme.cardCornerRadius),
        border: Border.all(color: AppTheme.hcInk),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _capsLabel('Value of gain'),
          const SizedBox(height: 6),
          Row(
            crossAxisAlignment: CrossAxisAlignment.baseline,
            textBaseline: TextBaseline.alphabetic,
            children: [
              Text(
                ValueOfGainFormat.money(r.valueOfGainPerLb),
                style: TextStyle(
                  fontSize: 40,
                  fontWeight: FontWeight.bold,
                  color: r.gainIsWorthless ? AppTheme.hcAlert : AppTheme.hcForest,
                ),
              ),
              const SizedBox(width: 6),
              Text(
                'a pound',
                style: TextStyle(fontSize: 14, color: Colors.grey[600]),
              ),
            ],
          ),
          const Divider(height: 24),
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: _figure(
                  'Net per head, after your cost of gain',
                  ValueOfGainFormat.signed(r.netPerHead),
                  good,
                ),
              ),
              const SizedBox(width: 14),
              Expanded(
                child: _figure(
                  'Net on ${ValueOfGainFormat.count(input.head)} head',
                  ValueOfGainFormat.signed(r.netOnHerd, 0),
                  good,
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _figure(String label, String value, Color color) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        SizedBox(height: 28, child: _capsLabel(label, maxLines: 2)),
        const SizedBox(height: 4),
        Text(
          value,
          style: TextStyle(
            fontSize: 22,
            fontWeight: FontWeight.bold,
            color: color,
          ),
        ),
      ],
    );
  }

  // MARK: Explanation

  Widget _explanationCard(ValueOfGainResult r, ValueOfGainInput input) {
    final runs = valueOfGainRuns(ValueOfGain.explanation(r, input));
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.fromLTRB(14, 12, 14, 12),
      decoration: BoxDecoration(
        color: AppTheme.hcCallout,
        borderRadius: BorderRadius.circular(8),
        border: const Border(
          left: BorderSide(color: AppTheme.hcSaddle, width: 4),
        ),
      ),
      child: RichText(
        text: TextSpan(
          style: const TextStyle(
            fontSize: 14,
            height: 1.45,
            color: AppTheme.hcInk,
          ),
          children: [
            for (final run in runs)
              TextSpan(
                text: run.text,
                style: run.bold
                    ? const TextStyle(fontWeight: FontWeight.bold)
                    : null,
              ),
          ],
        ),
      ),
    );
  }

  // MARK: Line by line

  Widget _arithmeticCard(ValueOfGainResult r, ValueOfGainInput input) {
    String money(double v, [int dp = 2]) => ValueOfGainFormat.money(v, dp);

    return AppCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _capsLabel('The arithmetic, line by line'),
          const SizedBox(height: 4),
          _row('Value now', money(r.valueNow),
              note: '${ValueOfGainFormat.count(input.weightNow.round())} lb at '
                  '${money(input.priceNow)}/cwt'),
          _row('Value at sale', money(r.valueAtSale),
              note: '${ValueOfGainFormat.count(input.saleWeight.round())} lb at '
                  '${money(input.salePrice)}/cwt'),
          _row('Pounds of gain',
              '${ValueOfGainFormat.count(r.poundsOfGain.round())} lb'),
          _row('Extra value those pounds bring', money(r.extraValue)),
          _row('Value of gain, per pound',
              '${money(r.valueOfGainPerLb)} a pound'),
          _row('Your cost of gain, per pound',
              '${money(input.costOfGain)} a pound'),
          _row('Cost to put those pounds on', money(r.costToAddPounds)),
          _row('Break-even cost of gain',
              '${money(r.breakevenCostOfGain)} a pound'),
          _row('Change in price per hundredweight',
              '${ValueOfGainFormat.signed(r.priceSlide)}/cwt',
              last: true),
        ],
      ),
    );
  }

  Widget _row(String label, String value, {String? note, bool last = false}) {
    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.symmetric(vertical: 8),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      label,
                      style: const TextStyle(
                        fontSize: 14,
                        fontWeight: FontWeight.w500,
                      ),
                    ),
                    if (note != null)
                      Padding(
                        padding: const EdgeInsets.only(top: 2),
                        child: Text(
                          note,
                          style:
                              TextStyle(fontSize: 11, color: Colors.grey[500]),
                        ),
                      ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              Text(
                value,
                style: const TextStyle(
                  fontSize: 14,
                  fontWeight: FontWeight.w600,
                  fontFeatures: [FontFeature.tabularFigures()],
                ),
              ),
            ],
          ),
        ),
        if (!last) const Divider(height: 1),
      ],
    );
  }

  // MARK: Notes

  Widget _notes() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _note(
          'What belongs in your cost of gain.',
          ' Feed, interest, labour, yardage, health, shrink and death loss — '
              'and the value of hay you already own, because you could have '
              'sold it or fed it to the cows instead. Hay in your own yard is '
              'not free. If you only count purchased feed, the number above '
              'will flatter the decision.',
        ),
        const SizedBox(height: 12),
        _note(
          'What this cannot tell you.',
          ' The sale price is a guess until the cattle sell, and nobody’s '
              'guess is reliable. ${ValueOfGainDefaults.caveat} A lower price '
              'per hundredweight on heavier calves does not mean weight does '
              'not pay — that is the mistake this calculator exists to '
              'prevent. This is arithmetic on figures you supply, not a '
              'forecast and not advice.',
        ),
      ],
    );
  }

  Widget _note(String title, String body) {
    return RichText(
      text: TextSpan(
        style: TextStyle(fontSize: 12, height: 1.45, color: Colors.grey[700]),
        children: [
          TextSpan(
            text: title,
            style: const TextStyle(
              fontWeight: FontWeight.bold,
              color: AppTheme.hcInk,
            ),
          ),
          TextSpan(text: body),
        ],
      ),
    );
  }

  // MARK: Source

  Widget _sourceFooter() {
    final style = TextStyle(fontSize: 11, height: 1.4, color: Colors.grey[500]);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Divider(),
        const SizedBox(height: 6),
        Text(
          '${_defaults.sourceLine}: ${_defaults.bandLine}, '
          '${_defaults.midpointLine}. The '
          '${ValueOfGainFormat.money(ValueOfGainDefaults.placeholderCostOfGain)} '
          'cost of gain is a placeholder — put your own in.',
          style: style,
        ),
        if (!_defaultsAreLive) ...[
          const SizedBox(height: 6),
          Text(
            "Showing the last figures built into the app — this week's "
            "statewide report didn't load.",
            style: style.copyWith(color: AppTheme.hcAlert),
          ),
        ],
        if (_defaults.thin) ...[
          const SizedBox(height: 6),
          Text(
            ValueOfGainDefaults.thinWarning,
            style: style.copyWith(color: AppTheme.hcAlert),
          ),
        ],
      ],
    );
  }

  // MARK: Chrome

  Widget _capsLabel(String text, {int maxLines = 1}) {
    return Text(
      text.toUpperCase(),
      maxLines: maxLines,
      overflow: TextOverflow.visible,
      style: TextStyle(
        fontSize: 10,
        fontWeight: FontWeight.bold,
        letterSpacing: 0.8,
        color: Colors.grey[600],
      ),
    );
  }
}
