import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:appliances/pages/commerce_pages.dart';

void main() {
  Future<Map<String, dynamic>?> noProduct(String id) async => null;

  testWidgets(
    'an order with multiple items renders every item in one section',
    (WidgetTester tester) async {
      final items = Future.value([
        {
          'id': 'item-1',
          'product_id': 'product-1',
          'model': 'CoolAir 12K',
          'category': 'Air Conditioning',
          'quantity': 2,
          'unit_price': 25000,
        },
        {
          'id': 'item-2',
          'product_id': 'product-2',
          'model': 'WashPro 8',
          'category': 'Laundry Appliances',
          'quantity': 1,
          'unit_price': 18000,
          'line_subtotal': 18000,
        },
      ]);

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: OrderItemsSection(
              itemsFuture: items,
              productLoader: noProduct,
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Items (2)'), findsOneWidget);
      expect(find.text('CoolAir 12K'), findsOneWidget);
      expect(find.text('WashPro 8'), findsOneWidget);
      expect(find.text('Category: Air Conditioning'), findsOneWidget);
      expect(find.text('Category: Laundry Appliances'), findsOneWidget);
      expect(find.text('Quantity: 2'), findsOneWidget);
      expect(find.text('Unit price: ₱25000.00'), findsOneWidget);
      expect(find.text('Line subtotal: ₱50000.00'), findsOneWidget);
      expect(find.text('Line subtotal: ₱18000.00'), findsOneWidget);
      expect(find.byKey(const ValueKey('order-item-item-1')), findsOneWidget);
      expect(find.byKey(const ValueKey('order-item-item-2')), findsOneWidget);
    },
  );

  testWidgets(
    'a single-item order keeps its one item and graceful image fallback',
    (WidgetTester tester) async {
      final items = Future.value([
        {
          'id': 'item-single',
          'model': 'QuietCool Fan',
          'category': 'Fans & Cooling',
          'quantity': 1,
          'unit_price': 3499.5,
        },
      ]);

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: OrderItemsSection(
              itemsFuture: items,
              productLoader: noProduct,
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Items (1)'), findsOneWidget);
      expect(find.text('QuietCool Fan'), findsOneWidget);
      expect(find.text('Quantity: 1'), findsOneWidget);
      expect(find.text('Line subtotal: ₱3499.50'), findsOneWidget);
      expect(
        find.byKey(const ValueKey('order-item-item-single')),
        findsOneWidget,
      );
      expect(find.byIcon(Icons.image_outlined), findsOneWidget);
    },
  );

  test('item parsing keeps an explicit line subtotal and product snapshot', () {
    final item = OrderItemRecord.fromMap({
      'id': 'snapshot-item',
      'quantity': '3',
      'unit_price': '1200.50',
      'line_subtotal': '3600',
      'product': {
        'id': 'snapshot-product',
        'model': 'KitchenPro',
        'category': 'Kitchen Appliances',
        'image_url': 'https://example.test/kitchenpro.png',
      },
    });

    expect(item.productId, 'snapshot-product');
    expect(item.model, 'KitchenPro');
    expect(item.category, 'Kitchen Appliances');
    expect(item.imageUrl, 'https://example.test/kitchenpro.png');
    expect(item.quantity, 3);
    expect(item.unitPrice, 1200.5);
    expect(item.subtotalAt(item.unitPrice!), 3600);
  });

  test(
    'collapsed order preview resolves an item image before expansion',
    () async {
      final image = await resolveOrderPreviewImage(
        itemsFuture: Future.value([
          {'id': 'no-image', 'product_id': 'product-without-snapshot-image'},
          {
            'id': 'has-image',
            'product_id': 'product-with-snapshot-image',
            'image_url': 'https://example.test/ordered-product.png',
          },
        ]),
        productLoader: (id) async => {
          'image_url': 'https://example.test/$id.png',
        },
      );

      expect(image, 'https://example.test/product-without-snapshot-image.png');
    },
  );

  test('collapsed order preview falls back to another item image', () async {
    final image = await resolveOrderPreviewImage(
      itemsFuture: Future.value([
        {'id': 'first', 'product_id': 'missing-image'},
        {
          'id': 'second',
          'image_url': 'https://example.test/second-product.png',
        },
      ]),
      productLoader: (id) async => null,
      fallbackImage: 'https://example.test/order-fallback.png',
    );

    expect(image, 'https://example.test/second-product.png');
  });
}
