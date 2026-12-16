import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:retail_pos/entities/product/index.dart';
import 'package:retail_pos/features/product_catalog/model/index.dart';

const _storage = 'Метод на съхранение';
const _weight = 'Грамаж';
const _pack = 'Вид опаковка';

Product _variant(String id) => Product(
  id: id,
  name: 'Пилешко филе $id',
  price: 1,
  uom: 'Бр.',
  icon: Icons.circle,
);

List<ProductAttribute> _attrs(String storage, String weight, String pack) => [
  ProductAttribute(name: _storage, value: storage),
  ProductAttribute(name: _weight, value: weight),
  ProductAttribute(name: _pack, value: pack),
];

/// Пет варианта, както биха дошли от ERP — не всяка комбинация съществува.
final _variants = [
  for (final id in ['CH-200', 'CH-500', 'CH-1000', 'FR-300', 'FR-1000'])
    _variant(id),
];

final _attributes = {
  'CH-200': _attrs('Охладено', '200 г', 'Вакуум'),
  'CH-500': _attrs('Охладено', '500 г', 'Вакуум'),
  'CH-1000': _attrs('Охладено', '1000 г', 'Тарелка'),
  'FR-300': _attrs('Замразено', '300 г', 'Вакуум'),
  'FR-1000': _attrs('Замразено', '1000 г', 'Плик'),
};

List<String> _labels(VariantChoice choice, String group) => [
  for (final option in choice.groups.firstWhere((g) => g.key == group).options)
    option.label,
];

void main() {
  late VariantChoice choice;

  setUp(() => choice = VariantChoice(_variants, _attributes));

  test('групите са атрибутите от ERP по реда им, със стойностите на '
      'вариантите — числата по стойност', () {
    expect(choice.groups.map((g) => g.title), [_storage, _weight, _pack]);
    expect(_labels(choice, _weight), ['200 г', '300 г', '500 г', '1000 г']);
    expect(_labels(choice, _storage), ['Замразено', 'Охладено']);
    expect(_labels(choice, _pack), ['Вакуум', 'Плик', 'Тарелка']);
  });

  test('при отварянето нищо не е избрано и вариантът не е ясен', () {
    expect(choice.initial, isEmpty);
    expect(choice.resolve(choice.initial), isNull);
  });

  test('несъвместимите стойности са недостъпни и натискането им не мени '
      'нищо', () {
    final frozen = choice.toggle(choice.initial, _storage, 'Замразено');

    expect(choice.isAvailable(frozen, _weight, '200 г'), isFalse);
    expect(choice.isAvailable(frozen, _weight, '500 г'), isFalse);
    expect(choice.isAvailable(frozen, _weight, '300 г'), isTrue);
    expect(choice.isAvailable(frozen, _weight, '1000 г'), isTrue);
    expect(choice.isAvailable(frozen, _pack, 'Тарелка'), isFalse);
    // Другата стойност в същата група остава достъпна: тя сменя избора.
    expect(choice.isAvailable(frozen, _storage, 'Охладено'), isTrue);

    expect(choice.toggle(frozen, _weight, '500 г'), frozen);
    expect(choice.resolve(frozen), isNull);
  });

  test('изборът сочи точния вариант; групата с една възможност се попълва', () {
    var selection = choice.toggle(choice.initial, _storage, 'Замразено');
    selection = choice.toggle(selection, _weight, '300 г');

    expect(selection, {
      _storage: 'Замразено',
      _weight: '300 г',
      _pack: 'Вакуум',
    });
    expect(choice.resolve(selection)?.id, 'FR-300');
  });

  test('една стойност, която стига за варианта, попълва другите групи', () {
    final selection = choice.toggle(choice.initial, _weight, '200 г');

    expect(selection, {
      _weight: '200 г',
      _storage: 'Охладено',
      _pack: 'Вакуум',
    });
    expect(choice.resolve(selection)?.id, 'CH-200');
  });

  test('повторно натискане маха стойността и вариантът вече не е ясен', () {
    var selection = choice.toggle(choice.initial, _weight, '200 г');
    selection = choice.toggle(selection, _weight, '200 г');

    expect(selection, {_storage: 'Охладено', _pack: 'Вакуум'});
    expect(choice.resolve(selection), isNull);
    // Махнатата стойност не се връща сама.
    expect(selection.containsKey(_weight), isFalse);
  });

  test('друга стойност в групата сменя избора', () {
    var selection = choice.toggle(choice.initial, _storage, 'Охладено');
    selection = choice.toggle(selection, _storage, 'Замразено');

    expect(selection[_storage], 'Замразено');
  });

  test('задържането сочи варианта само когато той е един', () {
    expect(choice.variantWith(const {}, _weight, '300 г')?.id, 'FR-300');
    expect(choice.variantWith(const {}, _storage, 'Охладено'), isNull);
    expect(
      choice.variantWith({_storage: 'Замразено'}, _weight, '1000 г')?.id,
      'FR-1000',
    );
  });

  test('група с една стойност е избрана още при отварянето', () {
    final choice = VariantChoice(
      [_variant('A'), _variant('B')],
      {
        'A': _attrs('Охладено', '200 г', 'Вакуум'),
        'B': _attrs('Охладено', '500 г', 'Вакуум'),
      },
    );

    expect(choice.initial, {_storage: 'Охладено', _pack: 'Вакуум'});
    expect(choice.resolve(choice.initial), isNull);
  });

  test('надписът е без интервалите по краищата, сравнява се с ERP '
      'стойността', () {
    final choice = VariantChoice(
      [_variant('A'), _variant('B')],
      {
        'A': const [ProductAttribute(name: _weight, value: ' 200 г ')],
        'B': const [ProductAttribute(name: _weight, value: '500 г')],
      },
    );

    expect(_labels(choice, _weight), ['200 г', '500 г']);
    final selection = choice.toggle(choice.initial, _weight, ' 200 г ');
    expect(choice.resolve(selection)?.id, 'A');
  });

  group('по име, когато атрибутите не стигат', () {
    void expectByName(VariantChoice choice, List<Product> variants) {
      expect(choice.groups, hasLength(1));
      expect(choice.groups.single.title, isNull);
      expect(
        choice.groups.single.options.map((o) => o.label),
        variants.map((v) => v.name),
      );
    }

    test('без атрибути (няма връзка или право)', () {
      final choice = VariantChoice(_variants, const {});

      expectByName(choice, _variants);
      final key = choice.groups.single.key;
      final selection = choice.toggle(choice.initial, key, 'FR-300');
      expect(choice.resolve(selection)?.id, 'FR-300');
    });

    test('вариант без атрибути', () {
      final choice = VariantChoice(_variants, {
        ..._attributes,
        'FR-1000': const <ProductAttribute>[],
      });

      expectByName(choice, _variants);
    });

    test('два варианта с едни и същи атрибути', () {
      final variants = [_variant('A'), _variant('B')];
      final choice = VariantChoice(variants, {
        'A': _attrs('Охладено', '200 г', 'Вакуум'),
        'B': _attrs('Охладено', '200 г', 'Вакуум'),
      });

      expectByName(choice, variants);
    });

    test('единственият вариант е избран при отварянето', () {
      final choice = VariantChoice([_variant('A')], const {});

      expect(choice.resolve(choice.initial)?.id, 'A');
    });
  });

  // Насипните варианти имат в ERP само метод
  // на съхранение, пакетираните — и грамаж. Липсващият грамаж е липса на
  // група, не стойност; нищо не се измисля.
  group('варианти с различен брой атрибути', () {
    List<ProductAttribute> bulk(String storage) => [
      ProductAttribute(name: _storage, value: storage),
    ];
    List<ProductAttribute> packed(String storage, String weight) => [
      ProductAttribute(name: _storage, value: storage),
      ProductAttribute(name: _weight, value: weight),
    ];

    final variants = [
      for (final id in [
        'CH',
        'FR',
        'CH-200',
        'CH-300',
        'CH-500',
        'FR-200',
        'FR-300',
        'FR-500',
        'FR-1000',
      ])
        _variant(id),
    ];
    final attributes = {
      'CH': bulk('Охладено'),
      'FR': bulk('Замразено'),
      'CH-200': packed('Охладено', '200 г'),
      'CH-300': packed('Охладено', '300 г'),
      'CH-500': packed('Охладено', '500 г'),
      'FR-200': packed('Замразено', '200 г'),
      'FR-300': packed('Замразено', '300 г'),
      'FR-500': packed('Замразено', '500 г'),
      'FR-1000': packed('Замразено', '1000 г'),
    };

    late VariantChoice choice;
    setUp(() => choice = VariantChoice(variants, attributes));

    test('групите са по атрибутите, не по имена; грамажът е по избор', () {
      expect(choice.groups.map((g) => g.title), [_storage, _weight]);
      expect(choice.groups.map((g) => g.optional), [false, true]);
      expect(_labels(choice, _weight), ['200 г', '300 г', '500 г', '1000 г']);
      expect(choice.initial, isEmpty);
    });

    test('само методът сочи насипния; грамажът не се попълва сам', () {
      final chilled = choice.toggle(choice.initial, _storage, 'Охладено');

      expect(chilled, {_storage: 'Охладено'});
      expect(choice.resolve(chilled)?.id, 'CH');
      expect(choice.isAvailable(chilled, _weight, '300 г'), isTrue);
      expect(choice.isAvailable(chilled, _weight, '1000 г'), isFalse);
    });

    test('методът и грамажът сочат пакетирания; махнатият грамаж връща '
        'насипния', () {
      var selection = choice.toggle(choice.initial, _storage, 'Охладено');
      selection = choice.toggle(selection, _weight, '300 г');
      expect(choice.resolve(selection)?.id, 'CH-300');

      selection = choice.toggle(selection, _storage, 'Замразено');
      expect(choice.resolve(selection)?.id, 'FR-300');

      selection = choice.toggle(selection, _weight, '300 г');
      expect(choice.resolve(selection)?.id, 'FR');
    });

    test('грамаж първо: методът се попълва само ако е един', () {
      final only = choice.toggle(choice.initial, _weight, '1000 г');
      expect(only, {_weight: '1000 г', _storage: 'Замразено'});
      expect(choice.resolve(only)?.id, 'FR-1000');

      final two = choice.toggle(choice.initial, _weight, '200 г');
      expect(two, {_weight: '200 г'});
      expect(choice.resolve(two), isNull);
    });

    test('насипният е достижим и при един-единствен грамаж', () {
      final choice = VariantChoice(
        [_variant('CH'), _variant('CH-200')],
        {'CH': bulk('Охладено'), 'CH-200': packed('Охладено', '200 г')},
      );

      // Методът е общ и е избран; грамажът, който насипният няма, — не.
      expect(choice.initial, {_storage: 'Охладено'});
      expect(choice.resolve(choice.initial)?.id, 'CH');
      final packedChoice = choice.toggle(choice.initial, _weight, '200 г');
      expect(choice.resolve(packedChoice)?.id, 'CH-200');
    });

    test('задържането сочи варианта, който натискането би избрало', () {
      expect(choice.variantWith(const {}, _storage, 'Охладено')?.id, 'CH');
      expect(choice.variantWith(const {}, _weight, '1000 г')?.id, 'FR-1000');
      expect(choice.variantWith(const {}, _weight, '200 г'), isNull);
    });

    test('вариант с част от атрибутите на друг също е достижим', () {
      final variants = [_variant('A'), _variant('B')];
      final choice = VariantChoice(variants, {
        'A': const [ProductAttribute(name: _weight, value: '200 г')],
        'B': _attrs('Охладено', '200 г', 'Вакуум'),
      });

      expect(choice.groups.map((g) => g.title), [_weight, _storage, _pack]);
      final a = choice.toggle(const {}, _weight, '200 г');
      expect(choice.resolve(a)?.id, 'A');
      final b = choice.toggle(a, _storage, 'Охладено');
      expect(choice.resolve(b)?.id, 'B');
    });
  });
}
