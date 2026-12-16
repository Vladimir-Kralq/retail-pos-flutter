import 'package:retail_pos/entities/product/model/product_attribute.dart';
import 'package:retail_pos/shared/api/index.dart';
import 'package:retail_pos/shared/services/index.dart';
import 'package:retail_pos/shared/utils/index.dart';

/// Колко реда връща една страница.
const int _attributePageSize = 500;

/// Атрибутите на [variantCodes] (`Item Variant Attribute`), по код на
/// вариант, всеки списък по реда си в ERP (`idx`).
///
/// Чете се при отварянето на „Избери вариант“ и не се пази: каквото е в ERP
/// сега, това предлага изборът. Child таблицата се чете като баркодовете и
/// единиците при свалянето на каталога (`parent: 'Item'`), със същото право.
///
/// **Не проваля** избора: отказ или изгубен отговор се записва в дневника и
/// връща празна карта — тогава вариантите се предлагат по име.
Future<Map<String, List<ProductAttribute>>> readVariantAttributes(
  PosApiClient client,
  List<String> variantCodes,
) async {
  if (variantCodes.isEmpty) return const {};
  final rows = <Map<String, dynamic>>[];
  try {
    for (var start = 0; ; start += _attributePageSize) {
      final page = await client.listDocuments(
        'Item Variant Attribute',
        parent: 'Item',
        fields: const ['parent', 'idx', 'attribute', 'attribute_value'],
        filters: {
          'parent': ['in', variantCodes],
        },
        start: start,
        pageLength: _attributePageSize,
        orderBy: 'parent asc, idx asc',
      );
      rows.addAll(page);
      if (page.length < _attributePageSize) break;
    }
  } on FrappeApiException catch (e) {
    AppLog.warn(
      'catalog',
      'Атрибутите на вариантите не се прочетоха',
      error: e,
    );
    return const {};
  }
  return attributesByVariant(rows);
}

/// Редовете на `Item Variant Attribute` по вариант (`parent`), по `idx`.
/// Ред без атрибут или стойност се прескача; повторен атрибут във вариант —
/// първият печели.
Map<String, List<ProductAttribute>> attributesByVariant(
  List<Map<String, dynamic>> rows,
) {
  final sorted = [...rows]
    ..sort(
      (a, b) =>
          JsonValue.number(a['idx']).compareTo(JsonValue.number(b['idx'])),
    );
  final byVariant = <String, List<ProductAttribute>>{};
  final seen = <String, Set<String>>{};
  for (final row in sorted) {
    final variant = row['parent']?.toString() ?? '';
    final name = row['attribute']?.toString() ?? '';
    final value = row['attribute_value']?.toString() ?? '';
    if (variant.isEmpty || name.isEmpty || value.trim().isEmpty) continue;
    if (!(seen[variant] ??= {}).add(name)) continue;
    (byVariant[variant] ??= []).add(ProductAttribute(name: name, value: value));
  }
  return byVariant;
}
