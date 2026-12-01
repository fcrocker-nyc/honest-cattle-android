// Value of Gain — "Should I sell these calves, or put more weight on them?"
//
// Port of the iOS `Services/ValueOfGain.swift`. The arithmetic is small and
// the answer is unintuitive, which is exactly why it belongs in the app rather
// than in a rancher's head. Montana's weekly auction report almost always
// shows a LOWER price per hundredweight on heavier calves. Read carelessly,
// that looks like proof that added weight does not pay. It is not. What
// decides the question is whether the heavier animal is worth more IN TOTAL
// than the lighter one, and how much each added pound costs to put on.
//
//   value of gain = (total value at sale − total value now) ÷ pounds of gain
//
// Compare that with your own all-in cost of gain. The difference is yours.
// Equal cost of gain and value of gain is the break-even.
//
// Engine only: pure arithmetic, no widgets, no network. The wording of the
// explanation sentence and every refusal message is deliberately identical to
// the iOS engine, and `test/value_of_gain_test.dart` mirrors
// `HonestCattleAppTests/ValueOfGainTests.swift` case for case. A rancher
// comparing an iPhone with an Android phone must not get two different answers
// out of one set of numbers. Change one, change both.

// MARK: - Input

class ValueOfGainInput {
  /// What the calves weigh today, pounds.
  final double weightNow;

  /// What they are worth today, dollars per hundredweight.
  final double priceNow;

  /// What you expect them to weigh when they sell, pounds.
  final double saleWeight;

  /// What you expect them to bring then, dollars per hundredweight.
  final double salePrice;

  /// Your all-in cost to put on a pound — feed, interest, labour, yardage,
  /// health, shrink, death loss, and the market value of hay you already own.
  final double costOfGain;

  /// How many head the decision covers.
  final int head;

  const ValueOfGainInput({
    required this.weightNow,
    required this.priceNow,
    required this.saleWeight,
    required this.salePrice,
    required this.costOfGain,
    required this.head,
  });

  ValueOfGainInput copyWith({
    double? weightNow,
    double? priceNow,
    double? saleWeight,
    double? salePrice,
    double? costOfGain,
    int? head,
  }) =>
      ValueOfGainInput(
        weightNow: weightNow ?? this.weightNow,
        priceNow: priceNow ?? this.priceNow,
        saleWeight: saleWeight ?? this.saleWeight,
        salePrice: salePrice ?? this.salePrice,
        costOfGain: costOfGain ?? this.costOfGain,
        head: head ?? this.head,
      );
}

// MARK: - Problems

/// Why a set of inputs cannot be answered. Each case carries the message the
/// rancher sees — stated as what to do, not as a validation code.
enum ValueOfGainProblem {
  missingNumbers('Fill in every box.'),
  nonPositiveWeight('Weights have to be above zero.'),
  saleWeightNotHeavier(
      'Enter a sale weight heavier than the weight now. This calculator '
      'answers whether added pounds pay.'),
  negativeCostOfGain('A cost of gain cannot be negative.'),
  noHead('Enter at least one head.');

  final String message;
  const ValueOfGainProblem(this.message);
}

// MARK: - Result

class ValueOfGainResult {
  /// Total value of one animal today.
  final double valueNow;

  /// Total value of one animal at the sale weight and price.
  final double valueAtSale;

  /// Pounds added between the two.
  final double poundsOfGain;

  /// What those pounds add to the animal's total value.
  final double extraValue;

  /// Extra value divided by pounds added — the number that decides it.
  final double valueOfGainPerLb;

  /// What those pounds cost to put on, at the entered cost of gain.
  final double costToAddPounds;

  /// Extra value less the cost of putting it on, one animal.
  final double netPerHead;

  /// The same across the whole bunch.
  final double netOnHerd;

  /// Change in price per hundredweight between now and the sale. Usually
  /// negative on calves, and that is not the same thing as a loss.
  final double priceSlide;

  const ValueOfGainResult({
    required this.valueNow,
    required this.valueAtSale,
    required this.poundsOfGain,
    required this.extraValue,
    required this.valueOfGainPerLb,
    required this.costToAddPounds,
    required this.netPerHead,
    required this.netOnHerd,
    required this.priceSlide,
  });

  /// The cost of gain at which adding pounds neither makes nor loses money.
  /// Identical to the value of gain, by definition — kept as its own name
  /// because that is how a rancher asks the question.
  double get breakevenCostOfGain => valueOfGainPerLb;

  /// True when the added pounds are worth more than they cost.
  bool get paysOff => netPerHead > 0;

  /// True when the heavier animal is worth no more in total than the lighter
  /// one — the only case where added weight genuinely cannot pay.
  bool get gainIsWorthless => valueOfGainPerLb <= 0;
}

// MARK: - Engine

class ValueOfGain {
  const ValueOfGain._();

  /// Checks the inputs in the order a rancher fills them in, so the first
  /// complaint is about the first thing that is wrong.
  static ValueOfGainProblem? problem(ValueOfGainInput i) {
    final numbers = [
      i.weightNow,
      i.priceNow,
      i.saleWeight,
      i.salePrice,
      i.costOfGain,
    ];
    if (numbers.any((n) => !n.isFinite)) return ValueOfGainProblem.missingNumbers;
    if (i.weightNow <= 0 || i.saleWeight <= 0) {
      return ValueOfGainProblem.nonPositiveWeight;
    }
    if (i.saleWeight <= i.weightNow) {
      return ValueOfGainProblem.saleWeightNotHeavier;
    }
    if (i.costOfGain < 0) return ValueOfGainProblem.negativeCostOfGain;
    if (i.head < 1) return ValueOfGainProblem.noHead;
    return null;
  }

  /// Returns null when [problem] would return a problem. Callers that want to
  /// explain the refusal should ask for the problem first.
  static ValueOfGainResult? evaluate(ValueOfGainInput i) {
    if (problem(i) != null) return null;

    final valueNow = i.weightNow / 100 * i.priceNow;
    final valueAtSale = i.saleWeight / 100 * i.salePrice;
    final pounds = i.saleWeight - i.weightNow;
    final extra = valueAtSale - valueNow;
    final cost = pounds * i.costOfGain;
    final net = extra - cost;

    return ValueOfGainResult(
      valueNow: valueNow,
      valueAtSale: valueAtSale,
      poundsOfGain: pounds,
      extraValue: extra,
      valueOfGainPerLb: extra / pounds,
      costToAddPounds: cost,
      netPerHead: net,
      netOnHerd: net * i.head,
      priceSlide: i.salePrice - i.priceNow,
    );
  }

  /// The cost of gain that would make the decision a wash, for the "set my
  /// cost to break-even" button. Needs only the four weight-and-price boxes.
  static double? breakevenCostOfGain({
    required double weightNow,
    required double priceNow,
    required double saleWeight,
    required double salePrice,
  }) {
    if (!weightNow.isFinite ||
        !priceNow.isFinite ||
        !saleWeight.isFinite ||
        !salePrice.isFinite ||
        saleWeight <= weightNow ||
        weightNow <= 0) {
      return null;
    }
    final extra = (saleWeight / 100 * salePrice) - (weightNow / 100 * priceNow);
    return extra / (saleWeight - weightNow);
  }

  /// The paragraph under the answer. `**bold**` marks the phrases that carry
  /// the point; both apps render those and the wording is identical.
  ///
  /// The whole purpose of this paragraph is to say out loud that a falling
  /// price per hundredweight is not a falling value of gain. Without it the
  /// calculator produces a right answer that still reads wrong.
  static String explanation(ValueOfGainResult r, ValueOfGainInput i) {
    String money(double v, [int dp = 2]) => ValueOfGainFormat.money(v, dp);
    String signed(double v, [int dp = 2]) => ValueOfGainFormat.signed(v, dp);

    if (r.gainIsWorthless) {
      return '**These pounds are worth nothing on these numbers.** At '
          '${money(i.salePrice)} a hundredweight the heavier calf is worth '
          '${money(r.extraValue.abs())} less in total than the lighter one, so '
          'there is no gain to pay for. Check the sale price you entered.';
    }

    final slide = r.priceSlide;
    var text = '**Your price per hundredweight '
        '${slide < 0 ? 'falls ${money(slide.abs())}' : 'rises ${money(slide)}'}'
        '**, and the value of gain is **${money(r.valueOfGainPerLb)} a pound**. ';

    if (slide < 0) {
      text += 'A falling price per hundredweight is not a falling value of '
          'gain — what decides it is whether the heavier animal is worth more '
          'in total, and here it is worth ${money(r.extraValue)} more. ';
    }

    text += 'You keep the difference between ${money(r.valueOfGainPerLb)} and '
        'your own cost of gain. ';

    if (r.paysOff) {
      text += 'At ${money(i.costOfGain)} a pound that is '
          '**${signed(r.netPerHead)} a head**, or ${signed(r.netOnHerd, 0)} on '
          '${ValueOfGainFormat.count(i.head)} head.';
    } else {
      text += 'At ${money(i.costOfGain)} a pound it costs you '
          '**${money(r.netPerHead.abs())} a head** to add them. You would need '
          'a cost of gain under ${money(r.valueOfGainPerLb)} a pound to come '
          'out ahead.';
    }

    return text;
  }
}

// MARK: - Formatting

/// Shared number formatting, so the engine's sentences and the screen's tables
/// never disagree about how a figure is written. Hand-rolled rather than
/// `intl`'s NumberFormat so that it rounds and groups exactly as the Swift
/// side does — the two apps' strings are compared in both test suites.
class ValueOfGainFormat {
  const ValueOfGainFormat._();

  /// "$1.47", "-$23.66", "$2,366".
  static String money(double value, [int decimals = 2]) {
    if (!value.isFinite) return '—';
    final body = _grouped(value.abs(), decimals);
    return (value < 0 ? '-\$' : '\$') + body;
  }

  /// Same, with an explicit "+" on gains — for figures whose sign is the point
  /// of them.
  static String signed(double value, [int decimals = 2]) {
    if (!value.isFinite) return '—';
    return (value > 0 ? '+' : '') + money(value, decimals);
  }

  /// "1,000" — head counts and pounds.
  static String count(int value) => _grouped(value.toDouble(), 0);

  static String _grouped(double magnitude, int decimals) {
    final fixed = magnitude.toStringAsFixed(decimals);
    final parts = fixed.split('.');
    final digits = parts.first;
    final buffer = StringBuffer();
    for (var i = 0; i < digits.length; i++) {
      if (i > 0 && (digits.length - i) % 3 == 0) buffer.write(',');
      buffer.write(digits[i]);
    }
    return parts.length > 1 ? '${buffer.toString()}.${parts[1]}' : buffer.toString();
  }
}

// MARK: - Starting numbers

/// One steer weight band out of the statewide weekly report.
class ValueOfGainBand {
  final String key;
  final double price;
  final int? head;
  final bool thin;

  const ValueOfGainBand({
    required this.key,
    required this.price,
    this.head,
    this.thin = false,
  });

  static ValueOfGainBand? fromJson(String key, Object? raw) {
    if (raw is! Map) return null;
    final price = (raw['wtd_avg_price'] as num?)?.toDouble();
    if (price == null || price <= 0) return null;
    return ValueOfGainBand(
      key: key,
      price: price,
      head: (raw['head'] as num?)?.toInt(),
      thin: raw['thin'] == true,
    );
  }
}

/// What the boxes hold before the rancher touches them, and where those
/// figures came from.
///
/// Two weight bands out of Montana's weekly auction report, taken at their
/// midpoints. They are **not the same cattle** — part of the price difference
/// between them is quality, weaning, lot size and marketing method rather than
/// weight — so the caveat travels with the numbers instead of being hard-coded
/// into a widget.
class ValueOfGainDefaults {
  final double weightNow;
  final double priceNow;
  final double saleWeight;
  final double salePrice;
  final double costOfGain;
  final int head;

  /// "550–599 lb steers", for the source line.
  final String lowerBandLabel;
  final String upperBandLabel;

  /// "USDA Montana weekly auction averages, week ending Nov 30, 2026"
  final String sourceLine;

  /// Head behind each band, when known — a 40-head band is a noisy average.
  final int? headNow;
  final int? headAtSale;

  /// True when either band was reported thin by the pipeline. The screen says
  /// so; it does not quietly drop the band.
  final bool thin;

  const ValueOfGainDefaults({
    required this.weightNow,
    required this.priceNow,
    required this.saleWeight,
    required this.salePrice,
    required this.costOfGain,
    required this.head,
    required this.lowerBandLabel,
    required this.upperBandLabel,
    required this.sourceLine,
    this.headNow,
    this.headAtSale,
    this.thin = false,
  });

  ValueOfGainInput get input => ValueOfGainInput(
        weightNow: weightNow,
        priceNow: priceNow,
        saleWeight: saleWeight,
        salePrice: salePrice,
        costOfGain: costOfGain,
        head: head,
      );

  /// The cost of gain is a placeholder in every case — there is no honest way
  /// to guess what a pound costs on somebody else's outfit.
  static const double placeholderCostOfGain = 1.00;

  static const int defaultHead = 100;

  /// The report's steer weight bands, with the single weight each one can
  /// defensibly be hung on and how to write it out.
  static const Map<String, (double, String)> bands = {
    '400_499': (450, '400–499 lb steers'),
    '500_549': (525, '500–549 lb steers'),
    '550_599': (575, '550–599 lb steers'),
    '600_649': (625, '600–649 lb steers'),
    '650_699': (675, '650–699 lb steers'),
    '700_749': (725, '700–749 lb steers'),
  };

  /// Which pair of bands to open on, best first.
  ///
  /// 550–599 → 600–649 is the question a Montana cow-calf outfit actually asks
  /// in the fall, so it leads. The rest are fallbacks for a week where the
  /// report is thin or a band is missing. Every pair is ascending in weight,
  /// which is what makes the comparison answerable at all.
  static const List<(String, String)> preferredPairs = [
    ('550_599', '600_649'),
    ('500_549', '550_599'),
    ('500_549', '600_649'),
    ('600_649', '650_699'),
    ('400_499', '500_549'),
    ('650_699', '700_749'),
  ];

  /// Used when the live feed cannot be reached. USDA's Montana weekly auction
  /// averages for the week ending November 21, 2026.
  static const ValueOfGainDefaults fallback = ValueOfGainDefaults(
    weightNow: 575,
    priceNow: 415.95,
    saleWeight: 625,
    salePrice: 394.46,
    costOfGain: placeholderCostOfGain,
    head: defaultHead,
    lowerBandLabel: '550–599 lb steers',
    upperBandLabel: '600–649 lb steers',
    sourceLine:
        'USDA Montana weekly auction averages, week ending Nov 21, 2026',
    headNow: 666,
    headAtSale: 649,
    thin: false,
  );

  /// Builds the starting numbers from this week's statewide report.
  ///
  /// Takes the best available pair of bands: the fall calf question first, and
  /// a pair where **neither band was reported thin** before one where a band
  /// is. That preference is about the quality of the average, not about which
  /// answer it produces — no pair is passed over for landing on a value of
  /// gain somebody would rather not see. When only a thin pair exists the
  /// screen opens on it and says it is thin.
  ///
  /// Returns null when no ascending pair of priced bands exists. Half a
  /// comparison is worse than a dated one, because the rancher cannot see
  /// which half is missing.
  static ValueOfGainDefaults? fromBands(
    Map<String, ValueOfGainBand> steers, {
    String? saleDate,
  }) {
    ValueOfGainDefaults? build(String lowerKey, String upperKey) {
      final lower = steers[lowerKey];
      final upper = steers[upperKey];
      final lowerBand = bands[lowerKey];
      final upperBand = bands[upperKey];
      if (lower == null ||
          upper == null ||
          lowerBand == null ||
          upperBand == null ||
          upperBand.$1 <= lowerBand.$1) {
        return null;
      }
      return ValueOfGainDefaults(
        weightNow: lowerBand.$1,
        priceNow: lower.price,
        saleWeight: upperBand.$1,
        salePrice: upper.price,
        costOfGain: placeholderCostOfGain,
        head: defaultHead,
        lowerBandLabel: lowerBand.$2,
        upperBandLabel: upperBand.$2,
        sourceLine: 'USDA Montana weekly auction averages, week ending '
            '${shortDate(saleDate)}',
        headNow: lower.head,
        headAtSale: upper.head,
        thin: lower.thin || upper.thin,
      );
    }

    // First pass: a pair with solid head counts behind both averages.
    for (final pair in preferredPairs) {
      final d = build(pair.$1, pair.$2);
      if (d != null && !d.thin) return d;
    }
    // Second pass: take a thin pair rather than show nothing, and warn.
    for (final pair in preferredPairs) {
      final d = build(pair.$1, pair.$2);
      if (d != null) return d;
    }
    return null;
  }

  /// "2026-11-30" → "Nov 30". Matches the iOS `AuctionDate.short`.
  static String shortDate(String? iso) {
    if (iso == null || iso.isEmpty) return '—';
    final d = DateTime.tryParse(iso);
    if (d == null) return iso;
    const months = [
      'Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun',
      'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec',
    ];
    return '${months[d.month - 1]} ${d.day}';
  }

  /// "550–599 lb steers $422.54 on 96 head · 600–649 lb steers $371.58 on 43 head"
  String get bandLine {
    String band(String label, double price, int? head) {
      var s = '$label ${ValueOfGainFormat.money(price)}';
      if (head != null) s += ' on ${ValueOfGainFormat.count(head)} head';
      return s;
    }

    return '${band(lowerBandLabel, priceNow, headNow)} · '
        '${band(upperBandLabel, salePrice, headAtSale)}';
  }

  /// "taken at band midpoints of 575 and 625 pounds"
  String get midpointLine =>
      'taken at band midpoints of ${ValueOfGainFormat.count(weightNow.round())}'
      ' and ${ValueOfGainFormat.count(saleWeight.round())} pounds';

  static const String caveat =
      "The two weight bands in USDA's Montana report are not the same cattle, "
      'so part of the price difference between them is quality, weaning, lot '
      'size and marketing method rather than weight alone.';

  static const String thinWarning =
      'One of these bands is thin this week — few head behind the average, so '
      'the price is noisy. Put your own numbers in if you have them.';
}

/// Splits a `**bold**` string into runs for rendering. Keeps the engine's one
/// wording and lets each platform mark the emphasis its own way.
List<({String text, bool bold})> valueOfGainRuns(String source) {
  final runs = <({String text, bool bold})>[];
  var rest = source;
  while (true) {
    final open = rest.indexOf('**');
    if (open < 0) break;
    final close = rest.indexOf('**', open + 2);
    if (close < 0) break;
    if (open > 0) runs.add((text: rest.substring(0, open), bold: false));
    runs.add((text: rest.substring(open + 2, close), bold: true));
    rest = rest.substring(close + 2);
  }
  if (rest.isNotEmpty) runs.add((text: rest, bold: false));
  return runs;
}
