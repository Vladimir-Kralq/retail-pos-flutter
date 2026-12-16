import 'package:flutter_test/flutter_test.dart';
import 'package:retail_pos/entities/product/index.dart';
import 'package:retail_pos/shared/api/index.dart';
import 'package:retail_pos/shared/config/app_config.dart';

/// Отговаря на `get_list` с [rows] и помни какво е питано.
class _Client extends PosApiClient {
  _Client(this.rows, {this.failure}) : super(config: AppConfig.scratch());

  final List<Map<String, dynamic>> rows;
  final FrappeApiException? failure;
  final calls = <Map<String, Object?>>[];

  @override
  Future<List<Map<String, dynamic>>> listDocuments(
    String doctype, {
    List<String> fields = const ['name'],
    Map<String, dynamic>? filters,
    int start = 0,
    int pageLength = 100,
    String orderBy = 'name asc',
    String? parent,
  }) async {
    calls.add({
      'doctype': doctype,
      'parent': parent,
      'fields': fields,
      'filters': filters,
    });
    final failure = this.failure;
    if (failure != null) throw failure;
    return rows;
  }
}

void main() {
  test('чете Item Variant Attribute на вариантите през Item, по idx', () async {
    final client = _Client([
      {
        'parent': 'FR-300',
        'idx': 2,
        'attribute': 'Грамаж',
        'attribute_value': '300 г',
      },
      {
        'parent': 'FR-300',
        'idx': 1,
        'attribute': 'Метод',
        'attribute_value': 'Замразено',
      },
      {
        'parent': 'CH-200',
        'idx': 1,
        'attribute': 'Метод',
        'attribute_value': 'Охладено',
      },
    ]);

    final result = await readVariantAttributes(client, ['FR-300', 'CH-200']);

    expect(client.calls.single['doctype'], 'Item Variant Attribute');
    expect(client.calls.single['parent'], 'Item');
    expect(client.calls.single['filters'], {
      'parent': [
        'in',
        ['FR-300', 'CH-200'],
      ],
    });
    expect(result['FR-300'], const [
      ProductAttribute(name: 'Метод', value: 'Замразено'),
      ProductAttribute(name: 'Грамаж', value: '300 г'),
    ]);
    expect(result['CH-200'], const [
      ProductAttribute(name: 'Метод', value: 'Охладено'),
    ]);
  });

  test('ред без атрибут или стойност се прескача; повторен атрибут — '
      'първият печели', () {
    final result = attributesByVariant([
      {
        'parent': 'A',
        'idx': 1,
        'attribute': 'Грамаж',
        'attribute_value': '200 г',
      },
      {
        'parent': 'A',
        'idx': 2,
        'attribute': 'Грамаж',
        'attribute_value': '500 г',
      },
      {'parent': 'A', 'idx': 3, 'attribute': '', 'attribute_value': 'x'},
      {
        'parent': 'A',
        'idx': 4,
        'attribute': 'Опаковка',
        'attribute_value': '  ',
      },
      {
        'parent': '',
        'idx': 1,
        'attribute': 'Грамаж',
        'attribute_value': '1 кг',
      },
    ]);

    expect(result, {
      'A': const [ProductAttribute(name: 'Грамаж', value: '200 г')],
    });
  });

  test('отказ на ERP не проваля избора: празна карта', () async {
    final client = _Client(
      const [],
      failure: const FrappeApiException(ApiErrorCode.unreachable, 'offline'),
    );

    expect(await readVariantAttributes(client, ['A']), isEmpty);
  });

  test('без варианти не пита ERP', () async {
    final client = _Client(const []);

    expect(await readVariantAttributes(client, const []), isEmpty);
    expect(client.calls, isEmpty);
  });
}
