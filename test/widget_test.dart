// This is a basic Flutter widget test.
//
// To perform an interaction with a widget in your test, use the WidgetTester
// utility in the flutter_test package. For example, you can send tap and scroll
// gestures. You can also use WidgetTester to find child widgets in the widget
// tree, read text, and verify that the values of widget properties are correct.

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:appliances/main.dart';
import 'package:appliances/pages/catalog_pages.dart';
import 'package:appliances/pages/overview_page.dart';
import 'package:appliances/auth/login.dart';
import 'package:appliances/pages/commerce_pages.dart';
import 'package:appliances/pages/delivery_rates_page.dart';
import 'package:appliances/pages/insights_pages.dart';
import 'package:appliances/shell/admin_shell.dart';
import 'package:appliances/theme.dart';
import 'package:appliances/widgets/shared.dart';

void main() {
  test('notification read IDs persist between page instances', () async {
    SharedPreferences.setMockInitialValues({});
    final firstPageStore = NotificationReadStore(userId: 'admin-user');
    await firstPageStore.save({'order-123'});

    final reopenedPageStore = NotificationReadStore(userId: 'admin-user');
    expect(await reopenedPageStore.load(), contains('order-123'));
    expect(await NotificationReadStore(userId: 'another-user').load(), isEmpty);
  });

  test('only the configured admin user ID grants app access', () {
    expect(hasAdminAccess(adminUserId), isTrue);
    expect(hasAdminAccess('customer-user-id'), isFalse);
    expect(hasAdminAccess(null), isFalse);
  });

  test('delivery fee validation accepts zero and at most two decimals', () {
    expect(validateDeliveryFee('0'), isNull);
    expect(validateDeliveryFee('0.00'), isNull);
    expect(validateDeliveryFee('1250.5'), isNull);
    expect(validateDeliveryFee('1250.50'), isNull);
    expect(validateDeliveryFee(''), isNotNull);
    expect(validateDeliveryFee('-1'), isNotNull);
    expect(validateDeliveryFee('1.001'), isNotNull);
    expect(validateDeliveryFee('NaN'), isNotNull);
  });

  test(
    'delivery discount percentage must be greater than zero and at most 100',
    () {
      expect(validateDeliveryDiscountPercentage('10'), isNull);
      expect(validateDeliveryDiscountPercentage('20.5'), isNull);
      expect(validateDeliveryDiscountPercentage('100'), isNull);
      expect(validateDeliveryDiscountPercentage('0'), isNotNull);
      expect(validateDeliveryDiscountPercentage('100.01'), isNotNull);
      expect(validateDeliveryDiscountPercentage('10.001'), isNotNull);
      expect(validateDeliveryDiscountPercentage('NaN'), isNotNull);
    },
  );

  test('percentage shipping discounts use each municipality base fee', () {
    expect(calculatePercentageDeliveryFee(120, 20), 96);
    expect(calculatePercentageDeliveryFee(55.50, 20), 44.40);
    expect(calculatePercentageDeliveryFee(55.55, 10), 50);
    expect(calculatePercentageDeliveryFee(120, 100), 0);
  });

  test('delivery promotion requires an end time after its start time', () {
    final start = DateTime(2026, 10, 16, 10);
    expect(
      validateDeliveryPromotionDuration(
        start,
        start.add(const Duration(minutes: 1)),
      ),
      isNull,
    );
    expect(validateDeliveryPromotionDuration(start, start), isNotNull);
    expect(
      validateDeliveryPromotionDuration(
        start,
        start.subtract(const Duration(minutes: 1)),
      ),
      isNotNull,
    );
  });

  testWidgets('free shipping promotion can target all municipalities', (
    WidgetTester tester,
  ) async {
    DeliveryPromotionDraft? draft;
    await tester.pumpWidget(
      MaterialApp(
        home: Builder(
          builder: (context) => Scaffold(
            body: TextButton(
              onPressed: () async {
                draft = await showDialog<DeliveryPromotionDraft>(
                  context: context,
                  builder: (_) => const DeliveryPromotionEditorDialog(
                    municipalities: ['Alburquerque', 'Carmen', 'Tagbilaran'],
                  ),
                );
              },
              child: const Text('Open promotion editor'),
            ),
          ),
        ),
      ),
    );

    await tester.tap(find.text('Open promotion editor'));
    await tester.pumpAndSettle();
    expect(find.text('Free shipping'), findsOneWidget);
    expect(find.text('Percentage discount'), findsOneWidget);

    await tester.tap(find.byType(CheckboxListTile).first);
    await tester.pumpAndSettle();
    expect(find.text('3 selected'), findsOneWidget);

    await tester.ensureVisible(find.text('Save promotion'));
    await tester.tap(find.text('Save promotion'));
    await tester.pumpAndSettle();

    expect(draft?.type, 'free');
    expect(draft?.value, 0);
    expect(draft?.municipalities, ['Alburquerque', 'Carmen', 'Tagbilaran']);
    expect(
      validateDeliveryPromotionDuration(draft!.startsAt, draft!.endsAt),
      isNull,
    );
  });

  testWidgets('percentage promotion accepts a percent off each base fee', (
    WidgetTester tester,
  ) async {
    DeliveryPromotionDraft? draft;
    await tester.pumpWidget(
      MaterialApp(
        home: Builder(
          builder: (context) => Scaffold(
            body: TextButton(
              onPressed: () async {
                draft = await showDialog<DeliveryPromotionDraft>(
                  context: context,
                  builder: (_) => const DeliveryPromotionEditorDialog(
                    municipalities: ['Carmen', 'Tagbilaran'],
                  ),
                );
              },
              child: const Text('Open promotion editor'),
            ),
          ),
        ),
      ),
    );

    await tester.tap(find.text('Open promotion editor'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Percentage discount'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextFormField), '20');
    await tester.tap(find.byType(CheckboxListTile).first);
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.text('Save promotion'));
    await tester.tap(find.text('Save promotion'));
    await tester.pumpAndSettle();

    expect(draft?.type, 'percentage');
    expect(draft?.value, 20);
    expect(draft?.municipalities, ['Carmen', 'Tagbilaran']);
  });

  testWidgets('existing shipping promotion opens prefilled for editing', (
    WidgetTester tester,
  ) async {
    DeliveryPromotionDraft? draft;
    final startsAt = DateTime.now().add(const Duration(hours: 1));
    final endsAt = startsAt.add(const Duration(days: 3));
    await tester.pumpWidget(
      MaterialApp(
        home: Builder(
          builder: (context) => Scaffold(
            body: TextButton(
              onPressed: () async {
                draft = await showDialog<DeliveryPromotionDraft>(
                  context: context,
                  builder: (_) => DeliveryPromotionEditorDialog(
                    municipalities: const ['Carmen'],
                    initialPromotion: {
                      'municipality': 'Carmen',
                      'promotion_type': 'percentage',
                      'promotion_percentage': 25,
                      'promotion_fee': 0,
                      'starts_at': startsAt.toUtc().toIso8601String(),
                      'ends_at': endsAt.toUtc().toIso8601String(),
                    },
                  ),
                );
              },
              child: const Text('Edit promotion'),
            ),
          ),
        ),
      ),
    );

    await tester.tap(find.text('Edit promotion'));
    await tester.pumpAndSettle();
    expect(find.text('Edit shipping promotion'), findsOneWidget);
    expect(find.text('Municipality: Carmen'), findsOneWidget);
    expect(find.text('Select all municipalities'), findsNothing);
    expect(
      tester.widget<TextFormField>(find.byType(TextFormField)).controller!.text,
      '25',
    );

    await tester.ensureVisible(find.text('Save changes'));
    await tester.tap(find.text('Save changes'));
    await tester.pumpAndSettle();

    expect(draft?.municipalities, ['Carmen']);
    expect(draft?.type, 'percentage');
    expect(draft?.value, 25);
    expect(draft?.startsAt, startsAt);
    expect(draft?.endsAt, endsAt);
  });

  test('delivery fee save explains empty RLS-filtered updates', () {
    final message = deliveryFeeSaveErrorMessage(
      'PostgrestException(code: PGRST116, details: The result contains 0 rows)',
    );
    expect(message, contains('delivery_rates UPDATE policy'));
    expect(message, contains('app_metadata.role claim is admin'));
  });

  test('delivery rates can be searched and sorted by municipality or fee', () {
    final rates = [
      {'municipality': 'Tagbilaran', 'delivery_fee': 120},
      {'municipality': 'Alburquerque', 'delivery_fee': 0},
      {'municipality': 'Carmen', 'delivery_fee': 55.5},
    ];

    expect(
      filterAndSortDeliveryRates(
        rates,
        query: 'car',
      ).map((rate) => rate['municipality']),
      ['Carmen'],
    );
    expect(
      filterAndSortDeliveryRates(
        rates,
        sort: DeliveryRateSort.municipalityAscending,
      ).map((rate) => rate['municipality']),
      ['Alburquerque', 'Carmen', 'Tagbilaran'],
    );
    expect(
      filterAndSortDeliveryRates(
        rates,
        sort: DeliveryRateSort.feeDescending,
      ).map((rate) => rate['municipality']),
      ['Tagbilaran', 'Carmen', 'Alburquerque'],
    );
  });

  testWidgets(
    'delivery fee editor closes without using a disposed controller',
    (WidgetTester tester) async {
      await tester.pumpWidget(
        MaterialApp(
          home: Builder(
            builder: (context) => Scaffold(
              body: TextButton(
                onPressed: () => showDialog<double>(
                  context: context,
                  builder: (_) => const DeliveryFeeEditorDialog(
                    municipality: 'Tagbilaran',
                    initialFee: '100.00',
                  ),
                ),
                child: const Text('Open editor'),
              ),
            ),
          ),
        ),
      );

      await tester.tap(find.text('Open editor'));
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextFormField), '125');
      await tester.tap(find.text('Save fee'));
      await tester.pumpAndSettle();

      expect(tester.takeException(), isNull);
    },
  );

  test('payment records classify paid and failed states separately', () {
    PaymentRecord makePayment(String status) => PaymentRecord(
      id: 'payment-id',
      orderId: 'order-id',
      paymentMethod: 'Card',
      amount: 1200,
      status: status,
    );

    expect(makePayment('Paid').isSuccessful, isTrue);
    expect(makePayment('Pending').isSuccessful, isFalse);
    expect(makePayment('Pending').isFailed, isFalse);
    expect(makePayment('Expired').isFailed, isTrue);
  });

  testWidgets('admin login does not offer account registration', (
    WidgetTester tester,
  ) async {
    await tester.pumpWidget(
      MaterialApp(home: LoginScreen(onAuthenticated: () {})),
    );

    expect(find.text('Welcome back'), findsOneWidget);
    expect(find.text('Sign in'), findsOneWidget);
    expect(find.text('Create account'), findsNothing);
  });

  testWidgets('desktop login keeps the brand panel beside the form', (
    WidgetTester tester,
  ) async {
    tester.view.physicalSize = const Size(1440, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(
      MaterialApp(home: LoginScreen(onAuthenticated: () {})),
    );
    await tester.pumpAndSettle();

    expect(find.text('Track Products'), findsOneWidget);
    expect(find.text('Monitor Sales'), findsOneWidget);
    expect(find.text('Manage Accounts'), findsOneWidget);
    expect(find.text('Secure & Reliable'), findsOneWidget);
    expect(find.text('Remember me'), findsOneWidget);
    expect(find.text('ADMINISTRATOR ACCESS'), findsOneWidget);
    expect(find.text('Welcome back'), findsOneWidget);
    expect(find.byType(BackdropFilter), findsWidgets);
    expect(find.byKey(const ValueKey('login-brand-banner')), findsOneWidget);
    expect(find.byKey(const ValueKey('login-glass-card')), findsOneWidget);
    expect(find.text('Remember me'), findsOneWidget);
    expect(
      tester.getTopLeft(find.byType(Checkbox)).dy -
          tester
              .getBottomRight(
                find.byKey(const ValueKey('login-sign-in-button')),
              )
              .dy,
      greaterThanOrEqualTo(8),
    );
    expect(
      tester.getSize(find.byKey(const ValueKey('login-glass-card'))).width,
      540,
    );
    final compositionRect = tester.getRect(
      find.byKey(const ValueKey('login-composition')),
    );
    expect(compositionRect.top, closeTo((900 - compositionRect.height) / 2, 1));
    expect(
      tester.getSize(find.byKey(const ValueKey('login-brand-emblem'))).width,
      112,
    );
    expect(
      tester.getTopLeft(find.byKey(const ValueKey('login-brand-banner'))).dx,
      lessThan(
        tester.getTopLeft(find.byKey(const ValueKey('login-glass-card'))).dx,
      ),
    );
    expect(tester.takeException(), isNull);

    tester.view.physicalSize = const Size(820, 800);
    await tester.pumpWidget(
      MaterialApp(home: LoginScreen(onAuthenticated: () {})),
    );
    await tester.pumpAndSettle();

    expect(find.text('ADMINISTRATOR ACCESS'), findsOneWidget);
    expect(find.byKey(const ValueKey('login-brand-banner')), findsOneWidget);
    expect(find.text('Track Products'), findsNothing);
    expect(find.text('Manage Accounts'), findsNothing);
    expect(find.byType(TextField), findsNWidgets(2));
    expect(tester.takeException(), isNull);
  });

  testWidgets('login card slides into place with a soft bounce', (
    WidgetTester tester,
  ) async {
    await tester.pumpWidget(
      MaterialApp(home: LoginScreen(onAuthenticated: () {})),
    );

    final cardEntrance = find.byKey(const ValueKey('login-entrance-0'));
    expect(
      tester.widget<Transform>(cardEntrance).transform.storage[13],
      greaterThan(0),
    );

    await tester.pump(const Duration(milliseconds: 1200));
    expect(
      tester.widget<Transform>(cardEntrance).transform.storage[13],
      closeTo(0, .01),
    );
    expect(tester.takeException(), isNull);
  });

  testWidgets('email and password fields softly bounce as text changes', (
    WidgetTester tester,
  ) async {
    await tester.pumpWidget(
      MaterialApp(home: LoginScreen(onAuthenticated: () {})),
    );
    await tester.pumpAndSettle();

    final emailBounce = find.byKey(const ValueKey('email-typing-bounce'));
    await tester.enterText(find.byType(TextField).at(0), 'admin@example.com');
    await tester.pump(const Duration(milliseconds: 40));
    expect(
      tester.widget<Transform>(emailBounce).transform.storage[13],
      lessThan(0),
    );
    await tester.pumpAndSettle();
    expect(
      tester.widget<Transform>(emailBounce).transform.storage[13],
      closeTo(0, .01),
    );

    final passwordBounce = find.byKey(const ValueKey('password-typing-bounce'));
    await tester.enterText(find.byType(TextField).at(1), 'secure-password');
    await tester.pump(const Duration(milliseconds: 40));
    expect(
      tester.widget<Transform>(passwordBounce).transform.storage[13],
      lessThan(0),
    );
    await tester.pumpAndSettle();
    expect(
      tester.widget<Transform>(passwordBounce).transform.storage[13],
      closeTo(0, .01),
    );
    expect(tester.takeException(), isNull);
  });

  testWidgets('brand logo scales down to fit its available width', (
    WidgetTester tester,
  ) async {
    await tester.pumpWidget(
      MaterialApp(
        key: const ValueKey('ocean-logo-theme'),
        theme: buildWorkspaceTheme(palette: AppThemePalette.ocean, dark: false),
        home: const Scaffold(body: SizedBox(width: 500, child: BrandMark())),
      ),
    );

    final logo = find.bySemanticsLabel('BinSmart Home emblem');
    final card = find.byKey(const ValueKey('brand-mark-card'));
    expect(tester.getSize(card), const Size(144, 144));
    expect(tester.takeException(), isNull);

    await tester.pumpWidget(
      MaterialApp(
        key: const ValueKey('teal-logo-theme'),
        theme: buildWorkspaceTheme(palette: AppThemePalette.teal, dark: false),
        home: const Scaffold(body: SizedBox(width: 100, child: BrandMark())),
      ),
    );

    expect(tester.getSize(card), const Size(100, 100));
    expect(tester.getSize(logo).width, lessThan(100));
    final tealDecoration =
        tester.widget<Container>(card).decoration! as BoxDecoration;
    final tealGradient = tealDecoration.gradient! as LinearGradient;
    expect(
      tealGradient.colors.first,
      Color.lerp(AppThemePalette.teal.color, Colors.white, .28),
    );
    expect(tester.takeException(), isNull);
  });

  testWidgets('compact brand mark places name beside a quarter-size emblem', (
    WidgetTester tester,
  ) async {
    await tester.pumpWidget(
      const MaterialApp(
        home: Scaffold(
          body: SizedBox(
            width: 216,
            child: BrandMark(
              alignment: Alignment.centerLeft,
              horizontal: true,
              horizontalSize: 36,
            ),
          ),
        ),
      ),
    );

    final emblem = find.byKey(const ValueKey('brand-mark-emblem'));
    final name = find.text('BinSmart Home');
    expect(tester.getSize(emblem), const Size(36, 36));
    expect(
      tester.getTopLeft(name).dx,
      greaterThanOrEqualTo(tester.getTopRight(emblem).dx),
    );
    expect(find.byKey(const ValueKey('brand-mark-card')), findsNothing);
    expect(find.text('SMART LIVING  ·  ADMIN WORKSPACE'), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('login and overview fit a narrow mobile viewport', (
    WidgetTester tester,
  ) async {
    tester.view.physicalSize = const Size(320, 640);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(
      MaterialApp(home: LoginScreen(onAuthenticated: () {})),
    );
    expect(find.text('Welcome back'), findsOneWidget);
    expect(find.text('BinSmart Home', findRichText: true), findsOneWidget);
    expect(find.text('Track Products'), findsNothing);
    expect(find.text('Monitor Sales'), findsNothing);
    expect(find.text('Manage Accounts'), findsNothing);
    expect(find.text('Secure & Reliable'), findsNothing);
    expect(find.byKey(const ValueKey('login-brand-banner')), findsOneWidget);
    expect(find.byKey(const ValueKey('login-glass-card')), findsOneWidget);
    expect(find.byType(TextField), findsNWidgets(2));
    expect(
      tester.getTopLeft(find.text('BinSmart Home', findRichText: true)).dy,
      lessThan(tester.getTopLeft(find.text('Welcome back')).dy),
    );
    expect(tester.takeException(), isNull);

    var openedProducts = false;
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: OverviewPage(
            displayName: 'Administrator',
            onNavigate: (page) {
              openedProducts = page == 1;
            },
          ),
        ),
      ),
    );
    expect(find.text('Total Orders'), findsOneWidget);
    expect(find.text('Total Products'), findsOneWidget);
    expect(find.text('Revenue overview'), findsOneWidget);
    expect(find.text('Order status'), findsOneWidget);
    expect(find.text('Quick actions'), findsOneWidget);
    expect(find.text('Recent orders'), findsOneWidget);
    expect(find.text('Top selling products'), findsOneWidget);
    await tester.ensureVisible(find.text('Add product'));
    await tester.tap(find.text('Add product'));
    expect(openedProducts, isTrue);
    expect(tester.takeException(), isNull);

    tester.view.physicalSize = const Size(1440, 900);
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: OverviewPage(displayName: 'Administrator', onNavigate: (_) {}),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('Revenue overview'), findsOneWidget);
    expect(find.text('Order status'), findsOneWidget);
    final topSellingCard = find.byKey(
      const ValueKey('overview-top-selling-card'),
    );
    final recentOrdersCard = find.byKey(
      const ValueKey('overview-recent-orders-card'),
    );
    expect(
      tester.getTopLeft(topSellingCard).dy,
      closeTo(tester.getTopLeft(recentOrdersCard).dy, .1),
    );
    expect(
      tester.getBottomRight(topSellingCard).dy,
      closeTo(tester.getBottomRight(recentOrdersCard).dy, .1),
    );
    expect(tester.takeException(), isNull);
  });

  testWidgets('admin can sign in and see the dashboard', (
    WidgetTester tester,
  ) async {
    await tester.pumpWidget(const AppliancesApp());

    expect(find.bySemanticsLabel('BinSmart Home emblem'), findsOneWidget);
    expect(find.text('BinSmart Home'), findsOneWidget);
    expect(find.text('Developer: John Vince Samijon'), findsNothing);
    expect(find.text('ADMIN OPERATIONS'), findsOneWidget);
    expect(find.byType(CircularProgressIndicator), findsOneWidget);
    expect(find.byType(LinearProgressIndicator), findsNothing);
    expect(find.text('Preparing your workspace'), findsNothing);
    await tester.pump(const Duration(seconds: 5));
    await tester.pump();

    expect(find.text('Welcome back'), findsOneWidget);
    expect(find.byType(AnimatedSwitcher), findsWidgets);
    await tester.enterText(find.byType(TextField).at(0), 'admin@example.com');
    await tester.enterText(find.byType(TextField).at(1), 'password');
    await tester.tap(find.text('Sign in'));
    await tester.pump(const Duration(milliseconds: 400));
    await tester.pump();

    expect(find.text('Good morning, Administrator'), findsOneWidget);
    expect(find.text('Top selling products'), findsOneWidget);
  });

  testWidgets('admin can add a complete product without a dialog crash', (
    WidgetTester tester,
  ) async {
    await tester.pumpWidget(
      const MaterialApp(home: Scaffold(body: ProductsPage())),
    );
    await tester.ensureVisible(find.text('Add product'));
    await tester.tap(find.text('Add product'));
    await tester.pumpAndSettle();

    await tester.tap(find.text('Category *'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Refrigeration').last);
    await tester.enterText(
      find.byType(TextFormField).at(0),
      'Test Refrigerator',
    );
    await tester.enterText(
      find.byType(TextFormField).at(1),
      'test-product.jpg',
    );
    await tester.enterText(
      find.byType(TextFormField).at(2),
      'Test appliance description',
    );
    await tester.enterText(find.byType(TextFormField).at(3), '25000');
    await tester.tap(find.widgetWithText(FilledButton, 'Add product').last);
    await tester.pumpAndSettle();

    expect(find.text('Test Refrigerator'), findsOneWidget);
  });

  testWidgets('inventory filters fit a narrow mobile viewport', (
    WidgetTester tester,
  ) async {
    tester.view.physicalSize = const Size(320, 720);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(
      const MaterialApp(home: Scaffold(body: InventoryPage())),
    );
    await tester.pumpAndSettle();

    expect(find.text('Products tracked'), findsOneWidget);
    expect(find.text('All stock'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('desktop shell shows notifications in the top header', (
    WidgetTester tester,
  ) async {
    tester.view.physicalSize = const Size(1200, 800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(
      MaterialApp(
        home: AdminShell(
          displayName: 'Administrator',
          dark: false,
          onThemeChanged: (_) {},
          onLogout: () {},
        ),
      ),
    );

    expect(find.byTooltip('Notifications'), findsOneWidget);
    expect(find.text('Store workspace'), findsOneWidget);
    expect(find.text('Notifications'), findsNothing);
    expect(find.text('SMART LIVING · ADMIN WORKSPACE'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('settings controls fit and work on a narrow screen', (
    WidgetTester tester,
  ) async {
    tester.view.physicalSize = const Size(320, 720);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    var selectedTheme = false;
    var selectedPalette = AppThemePalette.ocean;
    var signedOut = false;

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: SettingsPage(
            displayName: 'Administrator',
            dark: false,
            onThemeChanged: (value) => selectedTheme = value,
            palette: AppThemePalette.ocean,
            onPaletteChanged: (value) => selectedPalette = value,
            onLogout: () => signedOut = true,
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Administrator account'), findsOneWidget);
    await tester.tap(find.text('Dark'));
    await tester.pump();
    expect(selectedTheme, isTrue);

    await tester.tap(find.text('Teal'));
    expect(selectedPalette, AppThemePalette.teal);

    await tester.ensureVisible(find.text('Sign out'));
    await tester.tap(find.text('Sign out'));
    expect(signedOut, isTrue);
    expect(tester.takeException(), isNull);
  });

  testWidgets('selected left menu option enlarges smoothly', (
    WidgetTester tester,
  ) async {
    tester.view.physicalSize = const Size(1200, 800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(
      MaterialApp(
        home: AdminShell(
          displayName: 'Administrator',
          dark: false,
          onThemeChanged: (_) {},
          onLogout: () {},
        ),
      ),
    );

    Finder scaleFor(String label) => find
        .ancestor(of: find.text(label), matching: find.byType(AnimatedScale))
        .first;

    expect(
      tester.widget<AnimatedScale>(scaleFor('Overview')).scale,
      greaterThan(1),
    );
    await tester.tap(find.text('Products'));
    await tester.pump(const Duration(milliseconds: 100));
    expect(
      tester.widget<AnimatedScale>(scaleFor('Products')).scale,
      greaterThan(1),
    );
    expect(tester.takeException(), isNull);
  });

  testWidgets('selected mobile navigation icon enlarges smoothly', (
    WidgetTester tester,
  ) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(
      MaterialApp(
        home: AdminShell(
          displayName: 'Administrator',
          dark: false,
          onThemeChanged: (_) {},
          onLogout: () {},
        ),
      ),
    );

    expect(
      find.byWidgetPredicate(
        (widget) => widget is AnimatedScale && widget.scale > 1,
      ),
      findsOneWidget,
    );
    await tester.tap(find.text('Products').last);
    await tester.pump(const Duration(milliseconds: 100));
    expect(
      find.byWidgetPredicate(
        (widget) => widget is AnimatedScale && widget.scale > 1,
      ),
      findsOneWidget,
    );
    expect(tester.takeException(), isNull);
  });
}
