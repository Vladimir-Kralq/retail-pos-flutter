import 'package:retail_pos/entities/product/index.dart';

/// Една стойност в група на „Избери вариант“: [value] е както в ERP (с нея
/// се сравнява), [label] — надписът на бутона.
class VariantOption {
  final String value;
  final String label;

  const VariantOption({required this.value, required this.label});
}

/// Една група бутони: атрибутът от ERP и стойностите, които вариантите на
/// шаблона носят. [title] е null, когато вариантите се предлагат по име.
class VariantGroup {
  final String key;
  final String? title;
  final List<VariantOption> options;

  /// Някои варианти нямат този атрибут в ERP (например насипният е без
  /// грамаж): групата може да остане неизбрана.
  final bool optional;

  const VariantGroup({
    required this.key,
    required this.title,
    required this.options,
    this.optional = false,
  });
}

/// Изборът на вариант по атрибутите му от ERP (`Item Variant Attribute`).
///
/// Групите и стойностите са само тези, които вариантите носят: нищо не се
/// измисля и няма комбинация, която да не е вариант. Стойност, която с
/// избраното в другите групи не дава вариант, е несъвместима.
///
/// Вариантите може да имат различен брой атрибути: насипният само „Метод на
/// съхранение“, пакетираният — и „Грамаж“. Липсващ атрибут значи, че
/// вариантът е без тази група, не стойност. Затова изборът сочи варианта
/// ([resolve]), чиито атрибути са точно избраните: „Охладено“ е насипният,
/// „Охладено“ и „200 г“ — пакетираният.
///
/// Когато атрибутите не са дошли (няма връзка или право), вариант е без
/// нито един атрибут или два варианта имат едни и същи атрибути, изборът е
/// една група без заглавие с имената на вариантите.
class VariantChoice {
  /// Ключът на групата с имената, когато атрибути няма.
  static const String _byNameKey = '';

  final List<VariantGroup> groups;
  final List<Product> _variants;

  /// Вариант → група → стойност.
  final Map<String, Map<String, String>> _values;

  const VariantChoice._(this.groups, this._variants, this._values);

  factory VariantChoice(
    List<Product> variants,
    Map<String, List<ProductAttribute>> attributes,
  ) => _byAttributes(variants, attributes) ?? _byName(variants);

  /// Изборът при отварянето: групите с една възможна стойност са избрани.
  Map<String, String> get initial => _settle(const {});

  /// Дава ли [value] в [group] вариант заедно с избраното в другите групи.
  bool isAvailable(Map<String, String> selection, String group, String value) =>
      _matching({...selection, group: value}).isNotEmpty;

  /// Изборът след натискане на [value] в [group]. Избраната стойност се
  /// маха; друга се избира и групите, в които остава една възможност, се
  /// попълват. Несъвместима стойност не мени нищо.
  Map<String, String> toggle(
    Map<String, String> selection,
    String group,
    String value,
  ) {
    if (selection[group] == value) return Map.of(selection)..remove(group);
    if (!isAvailable(selection, group, value)) return selection;
    return _settle({...selection, group: value});
  }

  /// Вариантът, чиито атрибути са точно [selection], или null — изборът
  /// още не сочи вариант.
  Product? resolve(Map<String, String> selection) {
    // [_matching] вече държи всяка избрана стойност; същият брой значи, че
    // вариантът няма и атрибут, който не е избран.
    final exact = [
      for (final variant in _matching(selection))
        if (_values[variant.id]?.length == selection.length) variant,
    ];
    return exact.length == 1 ? exact.single : null;
  }

  /// Вариантът, който натискането на [value] в [group] би избрало; null —
  /// изборът още не би сочил вариант. За задържането на бутон.
  Product? variantWith(
    Map<String, String> selection,
    String group,
    String value,
  ) => resolve(_settle({...selection, group: value}));

  List<Product> _matching(Map<String, String> selection) => [
    for (final variant in _variants)
      if (selection.entries.every(
        (entry) => _values[variant.id]?[entry.key] == entry.value,
      ))
        variant,
  ];

  /// Попълва групите, в които с избраното остава една стойност. Група, която
  /// някой от възможните варианти няма, не се попълва: иначе насипният
  /// („Охладено“ без грамаж) би станал недостижим, щом има един грамаж.
  Map<String, String> _settle(Map<String, String> selection) {
    final settled = Map.of(selection);
    var changed = true;
    while (changed) {
      changed = false;
      for (final group in groups) {
        if (settled.containsKey(group.key)) continue;
        final everyHasIt = _matching(
          settled,
        ).every((variant) => _values[variant.id]!.containsKey(group.key));
        if (!everyHasIt) continue;
        final open = [
          for (final option in group.options)
            if (isAvailable(settled, group.key, option.value)) option.value,
        ];
        if (open.length != 1) continue;
        settled[group.key] = open.single;
        changed = true;
      }
    }
    return settled;
  }

  /// Групите по атрибутите, или null, ако те не стигат за избор: вариант без
  /// атрибути или два варианта с едни и същи атрибути.
  static VariantChoice? _byAttributes(
    List<Product> variants,
    Map<String, List<ProductAttribute>> attributes,
  ) {
    final values = <String, Map<String, String>>{};
    final names = <String>[];
    for (final variant in variants) {
      final own = attributes[variant.id] ?? const [];
      if (own.isEmpty) return null;
      values[variant.id] = {for (final a in own) a.name: a.value};
      for (final a in own) {
        if (!names.contains(a.name)) names.add(a.name);
      }
    }
    final groups = [
      for (final name in names)
        VariantGroup(
          key: name,
          title: name,
          options: _options(name, variants, attributes),
          optional: variants.any((v) => !values[v.id]!.containsKey(name)),
        ),
    ];
    final choice = VariantChoice._(groups, variants, values);
    // Всеки вариант трябва да се стига точно със своите стойности: няма два
    // с едни и същи атрибути.
    final distinct = variants.every(
      (variant) => choice.resolve(values[variant.id]!) == variant,
    );
    return distinct ? choice : null;
  }

  /// Стойностите на атрибута [name] във вариантите, без повторения.
  static List<VariantOption> _options(
    String name,
    List<Product> variants,
    Map<String, List<ProductAttribute>> attributes,
  ) {
    final byValue = <String, ProductAttribute>{
      for (final variant in variants)
        for (final a in attributes[variant.id] ?? const <ProductAttribute>[])
          if (a.name == name) a.value: a,
    };
    final values = byValue.keys.toList()..sort(_compareValues);
    return [
      for (final value in values)
        VariantOption(value: value, label: byValue[value]!.label),
    ];
  }

  static VariantChoice _byName(List<Product> variants) => VariantChoice._(
    [
      VariantGroup(
        key: _byNameKey,
        title: null,
        options: [
          for (final variant in variants)
            VariantOption(value: variant.id, label: variant.name),
        ],
      ),
    ],
    variants,
    {
      for (final variant in variants) variant.id: {_byNameKey: variant.id},
    },
  );

  static final RegExp _leadingNumber = RegExp(r'^\s*(\d+(?:[.,]\d+)?)');

  /// Числата по стойност („200 г“ преди „1000 г“), после другите по азбука.
  /// Редът на стойностите в ERP (`Item Attribute Value`) иска четене на
  /// `Item Attribute` — отделно право, което изборът не иска.
  static int _compareValues(String a, String b) {
    final x = _number(a);
    final y = _number(b);
    if (x != null && y != null && x != y) return x.compareTo(y);
    if (x != null && y == null) return -1;
    if (x == null && y != null) return 1;
    return a.trim().toLowerCase().compareTo(b.trim().toLowerCase());
  }

  static double? _number(String value) {
    final digits = _leadingNumber.firstMatch(value)?.group(1);
    return digits == null ? null : double.tryParse(digits.replaceAll(',', '.'));
  }
}
