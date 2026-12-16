import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:retail_pos/app/theme/app_theme.dart';
import 'package:retail_pos/entities/product/index.dart';
import 'package:retail_pos/features/product_catalog/index.dart';
import 'package:retail_pos/shared/l10n/index.dart';
import 'package:retail_pos/shared/ui/components/index.dart';
import 'package:retail_pos/shared/ui/theme/index.dart';

import '../../../support/layout_check.dart';

/// Размерът на „Избери вариант“ според съдържанието: броят групи, броят
/// стойности и дължината им — нищо не е написано за конкретен артикул.

const _template = Product(
  id: 'FIL',
  name: 'Пилешко филе от бут без кожа, нарязано на ръка',
  price: 1,
  uom: 'Бр.',
  icon: Icons.circle,
  isTemplate: true,
);

typedef _Groups = List<(String, List<String>)>;

const _storage = ('Метод на съхранение', ['Охладено', 'Замразено']);
const _weight = ('Грамаж', ['200 г', '300 г', '500 г', '1000 г']);
const _pack = (
  'Вид опаковка',
  ['Вакуумна опаковка', 'Стиропорна тарелка с фолио', 'Хартиен плик'],
);
const _origin = ('Произход', ['България', 'Румъния', 'Полша']);
const _cut = ('Нарязване', ['Цяло', 'Филе на парчета']);
const _manyWeights = (
  'Грамаж',
  [
    '100 г', '200 г', '250 г', '300 г', '400 г', '500 г', //
    '600 г', '750 г', '800 г', '900 г', '1000 г', '1200 г',
  ],
);
const _longValues = (
  'Вид мляко',
  [
    'Безлактозно краве мляко с намалено съдържание на мазнини',
    'Овесено мляко',
    'Бадемово мляко без добавена захар',
  ],
);

const Map<String, _Groups> _scenarios = {
  'една група': [_storage],
  'две групи': [_storage, _weight],
  'три групи': [_storage, _weight, _pack],
  'пет групи': [_storage, _weight, _pack, _origin, _cut],
  'дванадесет стойности': [_manyWeights],
  'дълги стойности': [_longValues, _storage],
};

/// Вариант за всяка комбинация на [groups], с атрибутите му.
(List<Product>, Map<String, List<ProductAttribute>>) _catalog(_Groups groups) {
  var combos = <List<String>>[[]];
  for (final (_, values) in groups) {
    combos = [
      for (final combo in combos)
        for (final value in values) [...combo, value],
    ];
  }
  final variants = <Product>[];
  final attributes = <String, List<ProductAttribute>>{};
  for (final (index, combo) in combos.indexed) {
    final id = 'FIL-$index';
    variants.add(
      Product(
        id: id,
        name: '${_template.name} — ${combo.join(', ')}',
        price: 1,
        uom: 'Бр.',
        icon: Icons.circle,
      ),
    );
    attributes[id] = [
      for (final (i, (name, _)) in groups.indexed)
        ProductAttribute(name: name, value: combo[i]),
    ];
  }
  return (variants, attributes);
}

/// Насипните варианти само с метод на
/// съхранение, пакетираните — и с грамаж.
(List<Product>, Map<String, List<ProductAttribute>>) _bulkAndPacked() {
  final (packed, attributes) = _catalog(const [_storage, _weight]);
  final bulk = [
    for (final storage in _storage.$2)
      Product(
        id: 'FIL-$storage',
        name: '${_template.name} — насипно, $storage',
        price: 1,
        uom: 'Кг',
        icon: Icons.circle,
      ),
  ];
  return (
    [...bulk, ...packed],
    {
      ...attributes,
      for (final variant in bulk)
        variant.id: [
          ProductAttribute(
            name: _storage.$1,
            value: _storage.$2.firstWhere(variant.id.endsWith),
          ),
        ],
    },
  );
}

Future<void> _open(WidgetTester tester, _Groups groups, {ThemeData? theme}) =>
    _openWith(tester, _catalog(groups), theme: theme);

Future<void> _openWith(
  WidgetTester tester,
  (List<Product>, Map<String, List<ProductAttribute>>) catalog, {
  ThemeData? theme,
}) async {
  final (variants, attributes) = catalog;
  await tester.pumpWidget(
    MaterialApp(
      theme: theme ?? AppTheme.dark,
      locale: const Locale('bg'),
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      supportedLocales: AppLocalizations.supportedLocales,
      home: Scaffold(
        // Всяко отваряне е нов прозорец, както при нов маршрут на апарата.
        body: VariantPickerDialog(
          key: UniqueKey(),
          template: _template,
          variants: variants,
          attributes: Future.value(attributes),
          quantities: Future.value({for (final v in variants) v.id: 12.0}),
        ),
      ),
    ),
  );
  await tester.pumpAndSettle();
}

/// Натиска [value], като първо го довежда на екрана (групите се превъртат).
Future<void> _tap(WidgetTester tester, String value) async {
  await tester.ensureVisible(find.text(value));
  await tester.pumpAndSettle();
  await tester.tap(find.text(value));
  await tester.pumpAndSettle();
}

/// Избира първата стойност от всяка група.
Future<void> _chooseFirst(WidgetTester tester, _Groups groups) async {
  for (final (_, values) in groups) {
    await _tap(tester, values.first);
  }
}

Rect _window(WidgetTester tester) =>
    Offset.zero & tester.view.physicalSize / tester.view.devicePixelRatio;

/// Кутията на прозореца — без затъмнението около него.
Rect _dialog(WidgetTester tester) => tester.getRect(
  find.descendant(
    of: find.byType(VariantPickerDialog),
    matching: find.byType(IntrinsicWidth),
  ),
);

Rect _button(WidgetTester tester, String value) => tester.getRect(
  find
      .ancestor(of: find.text(value), matching: find.byType(AnimatedContainer))
      .first,
);

PosScrollAreaState _scroll(WidgetTester tester) =>
    tester.state(find.byType(PosScrollArea));

bool _canContinue(WidgetTester tester) =>
    tester.widget<CustomButton>(find.byType(CustomButton)).onPressed != null;

void main() {
  setUpAll(loadPosFonts);

  for (final size in posWindows) {
    for (final MapEntry(key: name, value: groups) in _scenarios.entries) {
      testWidgets('${windowName(size)}, $name: събира се, заглавието и '
          'бутоните са на екрана', (tester) async {
        setWindow(tester, size);
        await _open(tester, groups);
        expectFits(tester);

        await _chooseFirst(tester, groups);
        expect(_canContinue(tester), isTrue);
        expectFits(tester);

        final window = _window(tester);
        expect(
          window.contains(tester.getCenter(find.text('Избери вариант'))),
          isTrue,
        );
        expect(
          window.contains(tester.getCenter(find.text('Продължи'))),
          isTrue,
        );
        expect(window.contains(tester.getCenter(find.text('Отказ'))), isTrue);
        expect(_dialog(tester).height, lessThanOrEqualTo(window.height));
      });
    }
  }

  testWidgets('малко съдържание: прозорецът е компактен, без празно място '
      'над бутоните', (tester) async {
    setWindow(tester, posWindows.first);
    await _open(tester, const [_storage]);

    expect(_dialog(tester).width, PosDimens.dialogSm);
    expect(_scroll(tester).fadesBelow, isFalse);
    final last = _button(tester, _storage.$2.last);
    final divider = tester.getRect(find.byType(Divider));
    expect(divider.top - last.bottom, PosDimens.gapLg);
  });

  testWidgets('повече стойности разширяват прозореца до мястото, повече '
      'групи — височината', (tester) async {
    setWindow(tester, posWindows.first);
    final sizes = <String, Size>{};
    for (final name in ['една група', 'две групи', 'три групи']) {
      await _open(tester, _scenarios[name]!);
      sizes[name] = _dialog(tester).size;
    }
    await _open(tester, _scenarios['дванадесет стойности']!);
    final many = _dialog(tester).size;

    expect(sizes['две групи']!.width, greaterThan(sizes['една група']!.width));
    expect(many.width, greaterThan(sizes['две групи']!.width));
    expect(many.width, lessThanOrEqualTo(PosDimens.dialogLg));
    expect(
      sizes['две групи']!.height,
      greaterThan(sizes['една група']!.height),
    );
    expect(sizes['три групи']!.height, greaterThan(sizes['две групи']!.height));
  });

  testWidgets('дълго име на артикула се пренася, не разширява прозореца', (
    tester,
  ) async {
    setWindow(tester, posWindows.first);
    await _open(tester, const [_storage]);

    expect(_dialog(tester).width, PosDimens.dialogSm);
    expect(
      tester.getSize(find.text(_template.name)).height,
      greaterThan(tester.getSize(find.text('Избери вариант')).height),
    );
  });

  testWidgets('на нисък екран се превъртат само групите', (tester) async {
    setWindow(tester, posWindows.last);
    await _open(tester, _scenarios['пет групи']!);

    expect(_scroll(tester).fadesBelow, isTrue);
    final window = _window(tester);
    expect(
      window.contains(tester.getCenter(find.text('Избери вариант'))),
      isTrue,
    );
    expect(window.contains(tester.getCenter(find.text('Продължи'))), isTrue);
  });

  testWidgets('избраният вариант се появява плавно, ширината не мърда', (
    tester,
  ) async {
    setWindow(tester, posWindows.first);
    await _open(tester, const [_storage, _weight]);
    await _tap(tester, 'Замразено');
    final before = _dialog(tester).size;
    expect(_canContinue(tester), isFalse);

    await tester.tap(find.text('300 г'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 60));
    final middle = _dialog(tester).size;
    await tester.pumpAndSettle();
    final after = _dialog(tester).size;

    expect(_canContinue(tester), isTrue);
    expect(find.text('налични: 12'), findsOneWidget);
    expect(middle.height, greaterThan(before.height));
    expect(after.height, greaterThan(middle.height));
    expect(middle.width, before.width);
    expect(after.width, before.width);

    // Махнатият избор прибира реда пак плавно.
    await tester.tap(find.text('300 г'));
    await tester.pumpAndSettle();
    expect(_dialog(tester).size, before);
  });

  testWidgets('светлата тема: събира се с избран вариант', (tester) async {
    setWindow(tester, posWindows.last);
    await _open(tester, _scenarios['три групи']!, theme: AppTheme.light);
    await _chooseFirst(tester, _scenarios['три групи']!);
    expectFits(tester);
  });

  for (final size in posWindows) {
    testWidgets('${windowName(size)}, насипни и пакетирани: събира се, '
        'грамажът е по избор', (tester) async {
      setWindow(tester, size);
      await _openWith(tester, _bulkAndPacked());
      expect(find.text('${_weight.$1} (по избор)'), findsOneWidget);
      expectFits(tester);

      // Само методът: насипният вариант.
      await _tap(tester, 'Охладено');
      expect(_canContinue(tester), isTrue);
      expect(
        find.text('${_template.name} — насипно, Охладено'),
        findsOneWidget,
      );
      expectFits(tester);

      // И грамаж: пакетираният.
      await _tap(tester, '300 г');
      expect(_canContinue(tester), isTrue);
      expect(find.text('${_template.name} — Охладено, 300 г'), findsOneWidget);
      expectFits(tester);
    });
  }
}
