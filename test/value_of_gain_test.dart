import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:honest_cattle/models/value_of_gain.dart';
import 'package:honest_cattle/services/hc_data_service.dart';

// Android mirror of HonestCattleAppTests/ValueOfGainTests.swift.
//
// The calculator exists to correct one specific mistake: reading a lower price
// per hundredweight on heavier calves as proof that added weight does not pay.
// Most of these cases are about that — that a falling price slide and a
// positive value of gain can and usually do occur together, and that the app
// says so.
//
// The point of duplicating them is that the two apps must answer one set of
// numbers identically, down to the sentence under the answer. A rancher
// comparing an iPhone with an Android phone seeing two different values of
// gain is the failure these guard. No network: every case runs against
// literal numbers and literal JSON.

ValueOfGainInput montana({double costOfGain = 1.00, int head = 100}) =>
    ValueOfGainInput(
      weightNow: 575,
      priceNow: 415.95,
      saleWeight: 625,
      salePrice: 394.46,
      costOfGain: costOfGain,
      head: head,
    );

ValueOfGainResult evaluate(ValueOfGainInput input) {
  final r = ValueOfGain.evaluate(input);
  expect(r, isNotNull, reason: 'expected these inputs to be answerable');
  return r!;
}

MontanaAuctionSnapshot snapshot(String source) =>
    MontanaAuctionSnapshot.fromJson(
        json.decode(source) as Map<String, dynamic>);

void main() {
  group('the arithmetic', () {
    test('value of gain on the documented Montana bands', () {
      final r = evaluate(montana());

      expect(r.valueNow, closeTo(2391.71, 0.005)); // 575 lb × $415.95
      expect(r.valueAtSale, closeTo(2465.375, 0.005)); // 625 lb × $394.46
      expect(r.poundsOfGain, closeTo(50, 0.0001));
      expect(r.extraValue, closeTo(73.6625, 0.005));
      expect(r.valueOfGainPerLb, closeTo(1.4733, 0.0005));
      expect(r.costToAddPounds, closeTo(50, 0.0001));
      expect(r.netPerHead, closeTo(23.6625, 0.005));
      expect(r.netOnHerd, closeTo(2366.25, 0.05));
    });

    // The headline finding, pinned: the price per hundredweight drops and the
    // added pounds still pay. If this ever fails, either the engine broke or
    // somebody "fixed" it into agreeing with the misconception.
    test('a falling price per cwt still leaves a positive value of gain', () {
      final r = evaluate(montana());
      expect(r.priceSlide, lessThan(0),
          reason: 'the heavier band sells for less per cwt');
      expect(r.valueOfGainPerLb, greaterThan(0),
          reason: 'and the added pounds are still worth money');
      expect(r.paysOff, isTrue);
      expect(r.gainIsWorthless, isFalse);
    });

    test('price slide is sale price minus price now', () {
      expect(evaluate(montana()).priceSlide, closeTo(-21.49, 0.0005));
    });

    test('net on the herd scales with head', () {
      final one = evaluate(montana(head: 1));
      final many = evaluate(montana(head: 240));
      expect(one.netOnHerd, closeTo(one.netPerHead, 0.0001));
      expect(many.netOnHerd, closeTo(one.netPerHead * 240, 0.0001));
    });

    test('head count does not move the per-pound answer', () {
      final small = evaluate(montana(head: 7));
      final large = evaluate(montana(head: 7000));
      expect(small.valueOfGainPerLb, closeTo(large.valueOfGainPerLb, 1e-9));
      expect(small.netPerHead, closeTo(large.netPerHead, 1e-9));
    });

    test('a flat price per cwt makes the value of gain equal that price', () {
      // At an unchanged $400/cwt, a pound of gain is worth exactly $4.00.
      final r = evaluate(const ValueOfGainInput(
        weightNow: 575,
        priceNow: 400,
        saleWeight: 625,
        salePrice: 400,
        costOfGain: 1.00,
        head: 1,
      ));
      expect(r.priceSlide, closeTo(0, 1e-9));
      expect(r.valueOfGainPerLb, closeTo(4.00, 1e-9));
    });
  });

  group('break-even', () {
    test('break-even cost of gain equals the value of gain', () {
      final r = evaluate(montana());
      expect(r.breakevenCostOfGain, closeTo(r.valueOfGainPerLb, 1e-9));
    });

    // The "set my cost to break-even" button has to land exactly on a wash,
    // not a cent either side of it.
    test('cost of gain at break-even nets zero', () {
      final base = montana();
      final be = ValueOfGain.breakevenCostOfGain(
        weightNow: base.weightNow,
        priceNow: base.priceNow,
        saleWeight: base.saleWeight,
        salePrice: base.salePrice,
      );
      expect(be, isNotNull);
      final r = evaluate(montana(costOfGain: be!));
      expect(r.netPerHead, closeTo(0, 1e-9));
      expect(r.netOnHerd, closeTo(0, 1e-6));
    });

    test('break-even refuses when the sale weight is not heavier', () {
      expect(
        ValueOfGain.breakevenCostOfGain(
          weightNow: 625,
          priceNow: 394.46,
          saleWeight: 575,
          salePrice: 415.95,
        ),
        isNull,
      );
    });

    test('a cost of gain above break-even loses money', () {
      final r = evaluate(montana(costOfGain: 2.00));
      expect(r.paysOff, isFalse);
      expect(r.netPerHead, lessThan(0));
      expect(r.netPerHead, closeTo(-26.3375, 0.005));
    });

    test('free gain keeps the whole extra value', () {
      final r = evaluate(montana(costOfGain: 0));
      expect(r.costToAddPounds, closeTo(0, 0.0001));
      expect(r.netPerHead, closeTo(r.extraValue, 1e-9));
    });
  });

  group('when the gain really is worthless', () {
    // A price slide steep enough that the heavier animal is worth less in
    // total. This is the one case where the misconception happens to be right,
    // and the engine has to call it as such rather than report a negative
    // value of gain as if it were a small one.
    test('the heavier animal is worth less in total', () {
      final r = evaluate(const ValueOfGainInput(
        weightNow: 575,
        priceNow: 415.95,
        saleWeight: 625,
        salePrice: 340.00,
        costOfGain: 1.00,
        head: 100,
      ));
      expect(r.extraValue, lessThan(0));
      expect(r.gainIsWorthless, isTrue);
      expect(r.paysOff, isFalse);
    });
  });

  group('refusals', () {
    test('empty boxes are refused before anything else', () {
      final input = ValueOfGainInput(
        weightNow: double.nan,
        priceNow: 415.95,
        saleWeight: 625,
        salePrice: 394.46,
        costOfGain: 1.00,
        head: 100,
      );
      expect(ValueOfGain.problem(input), ValueOfGainProblem.missingNumbers);
      expect(ValueOfGain.evaluate(input), isNull);
    });

    test('zero weight is refused', () {
      expect(ValueOfGain.problem(montana().copyWith(weightNow: 0)),
          ValueOfGainProblem.nonPositiveWeight);
    });

    test('the sale weight must be heavier', () {
      expect(ValueOfGain.problem(montana().copyWith(saleWeight: 575)),
          ValueOfGainProblem.saleWeightNotHeavier);
      expect(ValueOfGain.problem(montana().copyWith(saleWeight: 500)),
          ValueOfGainProblem.saleWeightNotHeavier);
    });

    test('a negative cost of gain is refused', () {
      expect(ValueOfGain.problem(montana().copyWith(costOfGain: -0.50)),
          ValueOfGainProblem.negativeCostOfGain);
    });

    test('at least one head', () {
      expect(ValueOfGain.problem(montana().copyWith(head: 0)),
          ValueOfGainProblem.noHead);
    });

    test('valid inputs have no problem', () {
      expect(ValueOfGain.problem(montana()), isNull);
    });

    test('every refusal message tells the rancher what to do', () {
      for (final p in ValueOfGainProblem.values) {
        expect(p.message, isNotEmpty);
        expect(p.message.endsWith('.'), isTrue, reason: p.name);
      }
    });
  });

  group('the sentence under the answer', () {
    test('names the falling slide and refuses the misreading', () {
      final input = montana();
      final text = ValueOfGain.explanation(evaluate(input), input);
      expect(text, contains('falls \$21.49'));
      expect(
          text,
          contains(
              'A falling price per hundredweight is not a falling value of gain'));
      expect(text, contains('\$1.47 a pound'));
      expect(text, contains('+\$23.66 a head'));
      expect(text, contains('+\$2,366 on 100 head'));
    });

    test('drops the slide lecture when the price rises', () {
      const input = ValueOfGainInput(
        weightNow: 575,
        priceNow: 380,
        saleWeight: 625,
        salePrice: 400,
        costOfGain: 1.00,
        head: 100,
      );
      final text = ValueOfGain.explanation(evaluate(input), input);
      expect(text, contains('rises \$20.00'));
      expect(text, isNot(contains('is not a falling value of gain')));
    });

    test('tells you what cost of gain you would need', () {
      final input = montana(costOfGain: 2.00);
      final text = ValueOfGain.explanation(evaluate(input), input);
      expect(text, contains('costs you **\$26.34 a head**'));
      expect(text, contains('cost of gain under \$1.47 a pound'));
    });

    test('says so plainly when the gain is worthless', () {
      const input = ValueOfGainInput(
        weightNow: 575,
        priceNow: 415.95,
        saleWeight: 625,
        salePrice: 340.00,
        costOfGain: 1.00,
        head: 100,
      );
      final text = ValueOfGain.explanation(evaluate(input), input);
      expect(
          text.startsWith(
              '**These pounds are worth nothing on these numbers.**'),
          isTrue);
      expect(text, contains('Check the sale price you entered.'));
    });

    test('bold runs survive the split and rejoin to the original text', () {
      final input = montana();
      final text = ValueOfGain.explanation(evaluate(input), input);
      final runs = valueOfGainRuns(text);
      expect(runs.where((r) => r.bold), isNotEmpty);
      expect(runs.map((r) => r.text).join(), text.replaceAll('**', ''));
    });
  });

  group('formatting', () {
    test('money', () {
      expect(ValueOfGainFormat.money(1.4733), '\$1.47');
      expect(ValueOfGainFormat.money(2366.6, 0), '\$2,367');
      expect(ValueOfGainFormat.money(2366.25, 0), '\$2,366');
      expect(ValueOfGainFormat.money(-23.667), '-\$23.67');
      expect(ValueOfGainFormat.money(double.nan), '—');
    });

    test('signed marks gains', () {
      expect(ValueOfGainFormat.signed(23.667), '+\$23.67');
      expect(ValueOfGainFormat.signed(-23.667), '-\$23.67');
      expect(ValueOfGainFormat.signed(0), '\$0.00');
    });

    test('counts group thousands', () {
      expect(ValueOfGainFormat.count(100), '100');
      expect(ValueOfGainFormat.count(2400), '2,400');
      expect(ValueOfGainFormat.count(1234567), '1,234,567');
    });
  });

  group('starting numbers from the live feed', () {
    test('come from the fall calf bands when both are solid', () {
      final snap = snapshot('''
        {"report_id":"AMS_1778","sale_date":"2026-11-30","total_receipts":480,
         "summary":{"steers":{
           "500_549":{"head":66,"wtd_avg_price":441.45,"thin":false},
           "550_599":{"head":96,"wtd_avg_price":422.54,"thin":false},
           "600_649":{"head":80,"wtd_avg_price":394.46,"thin":false}}}}
      ''');
      final d = ValueOfGainDefaults.fromBands(snap.steerBands,
          saleDate: snap.saleDate);
      expect(d, isNotNull);

      expect(d!.weightNow, closeTo(575, 0.0001), reason: '550–599 midpoint');
      expect(d.saleWeight, closeTo(625, 0.0001), reason: '600–649 midpoint');
      expect(d.priceNow, closeTo(422.54, 0.0001));
      expect(d.salePrice, closeTo(394.46, 0.0001));
      expect(d.costOfGain, closeTo(1.00, 0.0001));
      expect(d.head, 100);
      expect(d.headNow, 96);
      expect(d.headAtSale, 80);
      expect(d.thin, isFalse);
      expect(d.sourceLine, contains('Nov 30'));
      expect(d.bandLine, contains('550–599 lb steers \$422.54 on 96 head'));
      expect(d.midpointLine, 'taken at band midpoints of 575 and 625 pounds');
    });

    // The real week of Nov 30, 2026: 600–649 came in thin at 43 head and
    // $51/cwt under the band below it. Opening the screen on a 43-head average
    // would teach a rancher a lesson the report cannot support, so a pair with
    // solid head counts behind both sides wins — here 500–549 and 550–599,
    // which the same report backs with 66 and 96 head.
    test('skip a thin band when a solid pair exists', () {
      final snap = snapshot('''
        {"report_id":"AMS_1778","sale_date":"2026-11-30",
         "summary":{"steers":{
           "400_499":{"head":33,"wtd_avg_price":496.89,"thin":true},
           "500_549":{"head":66,"wtd_avg_price":441.45,"thin":false},
           "550_599":{"head":96,"wtd_avg_price":422.54,"thin":false},
           "600_649":{"head":43,"wtd_avg_price":371.58,"thin":true},
           "650_699":{"head":22,"wtd_avg_price":364.56,"thin":true}}}}
      ''');
      final d = ValueOfGainDefaults.fromBands(snap.steerBands,
          saleDate: snap.saleDate)!;

      expect(d.weightNow, closeTo(525, 0.0001));
      expect(d.saleWeight, closeTo(575, 0.0001));
      expect(d.priceNow, closeTo(441.45, 0.0001));
      expect(d.salePrice, closeTo(422.54, 0.0001));
      expect(d.thin, isFalse,
          reason: 'the chosen pair is the solid one, so no warning');

      // And the solid pair answers the way the calculator exists to show: the
      // price per cwt falls $18.91 and the pounds are still worth $2.24.
      final r = evaluate(d.input);
      expect(r.priceSlide, closeTo(-18.91, 0.0005));
      expect(r.valueOfGainPerLb, closeTo(2.2398, 0.0005));
      expect(r.paysOff, isTrue, reason: 'at a \$1.00 cost of gain');
    });

    // When every available pair is thin the screen still opens on numbers —
    // the thin flag rides along so it can say the average is noisy.
    test('fall back to a thin pair and flag it', () {
      final snap = snapshot('''
        {"sale_date":"2026-11-30",
         "summary":{"steers":{
           "550_599":{"head":12,"wtd_avg_price":422.54,"thin":true},
           "600_649":{"head":9,"wtd_avg_price":371.58,"thin":true}}}}
      ''');
      final d = ValueOfGainDefaults.fromBands(snap.steerBands,
          saleDate: snap.saleDate)!;
      expect(d.thin, isTrue);
      expect(d.priceNow, closeTo(422.54, 0.0001));

      // On a slide that steep the heavier animal is worth less in total, and
      // the engine says so rather than dressing it up.
      expect(evaluate(d.input).gainIsWorthless, isTrue);
    });

    // Half a comparison is worse than a dated one: the rancher cannot see
    // which half is missing, so the screen keeps its built-in figures and says
    // they are not this week's.
    test('refuse a snapshot with only one band', () {
      final snap = snapshot('''
        {"report_id":"AMS_1778","sale_date":"2026-11-30",
         "summary":{"steers":{"550_599":{"head":96,"wtd_avg_price":422.54}}}}
      ''');
      expect(
          ValueOfGainDefaults.fromBands(snap.steerBands,
              saleDate: snap.saleDate),
          isNull);
    });

    test('refuse a snapshot with no summary', () {
      final snap = snapshot(
          '{"report_id":"AMS_1778","sale_date":"2026-11-30","total_receipts":480}');
      expect(snap.steerBands, isEmpty);
      expect(
          ValueOfGainDefaults.fromBands(snap.steerBands,
              saleDate: snap.saleDate),
          isNull);
    });

    test('ignore a band priced at zero', () {
      final snap = snapshot('''
        {"sale_date":"2026-11-30",
         "summary":{"steers":{
           "550_599":{"head":96,"wtd_avg_price":0},
           "600_649":{"head":43,"wtd_avg_price":371.58,"thin":false}}}}
      ''');
      // 550–599 is unusable, so the only ascending pair left is gone too.
      expect(snap.steerBands.containsKey('550_599'), isFalse);
      expect(
          ValueOfGainDefaults.fromBands(snap.steerBands,
              saleDate: snap.saleDate),
          isNull);
    });

    test('use a band pair that skips a missing band', () {
      final snap = snapshot('''
        {"sale_date":"2026-11-30",
         "summary":{"steers":{
           "500_549":{"head":66,"wtd_avg_price":441.45,"thin":false},
           "600_649":{"head":80,"wtd_avg_price":394.46,"thin":false}}}}
      ''');
      final d = ValueOfGainDefaults.fromBands(snap.steerBands,
          saleDate: snap.saleDate)!;
      expect(d.weightNow, closeTo(525, 0.0001));
      expect(d.saleWeight, closeTo(625, 0.0001));
      expect(d.midpointLine, 'taken at band midpoints of 525 and 625 pounds');
    });

    test('every preferred pair is ascending and known', () {
      for (final pair in ValueOfGainDefaults.preferredPairs) {
        final lower = ValueOfGainDefaults.bands[pair.$1];
        final upper = ValueOfGainDefaults.bands[pair.$2];
        expect(lower, isNotNull, reason: '${pair.$1} has no midpoint');
        expect(upper, isNotNull, reason: '${pair.$2} has no midpoint');
        expect(lower!.$1, lessThan(upper!.$1),
            reason: '${pair.$1} → ${pair.$2} is not ascending');
      }
    });

    test('the fallback defaults are the documented Montana week', () {
      const d = ValueOfGainDefaults.fallback;
      expect(d.priceNow, closeTo(415.95, 0.0001));
      expect(d.salePrice, closeTo(394.46, 0.0001));
      expect(d.thin, isFalse);
      expect(d.bandLine, contains('550–599 lb steers \$415.95 on 666 head'));
      expect(ValueOfGain.problem(d.input), isNull);
    });

    test('short date matches the iOS auction date helper', () {
      expect(ValueOfGainDefaults.shortDate('2026-11-30'), 'Nov 30');
      expect(ValueOfGainDefaults.shortDate('2026-01-05'), 'Jan 5');
      expect(ValueOfGainDefaults.shortDate(''), '—');
      expect(ValueOfGainDefaults.shortDate(null), '—');
    });
  });
}
