import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kantin_cerdas/core/network/kc_api_exception.dart';
import 'package:kantin_cerdas/core/network/kc_http_client.dart';
import 'package:kantin_cerdas/core/session/kc_session_epoch.dart';
import 'package:kantin_cerdas/features/customer/application/customer_controllers.dart';
import 'package:kantin_cerdas/features/customer/application/customer_state.dart';

class _Call {
  _Call(this.method, this.path, this.json);
  final String method;
  final String path;
  final Object? json;
  final response = Completer<KcHttpResponse>();

  void complete(Object? data, {int status = 200}) => response.complete(
    KcHttpResponse(
      statusCode: status,
      headers: const {},
      bodyBytes: Uint8List.fromList(
        utf8.encode(
          jsonEncode({
            'success': status == 200,
            if (status == 200) 'data': data,
            if (status == 409)
              'error': {
                'code': 'MENU_UNAVAILABLE',
                'message': 'Menu tidak tersedia.',
              },
          }),
        ),
      ),
    ),
  );
}

class _Transport implements KcHttpTransport {
  final calls = <_Call>[];

  @override
  Future<KcHttpResponse> send({
    required String method,
    required Uri uri,
    required Map<String, String> headers,
    Uint8List? body,
    required Duration timeout,
  }) {
    final call = _Call(
      method,
      uri.path,
      body == null ? null : jsonDecode(utf8.decode(body)),
    );
    calls.add(call);
    return call.response.future;
  }

  @override
  void close() {}
}

Map<String, Object?> _cart(
  int version, {
  int plain = 1,
  int noted = 0,
  bool available = true,
  String stall = 'stall',
}) => {
  'stall': {'id': stall, 'name': 'Kantin QA', 'is_open': true},
  'draft_version': version,
  'items': [
    for (final (id, qty) in [('plain', plain), ('noted', noted)])
      if (qty > 0)
        {
          'id': id,
          'menu_item_id': 'menu',
          'menu_name': 'Menu QA',
          'quantity': qty,
          'item_note': id == 'noted' ? 'pedas' : '',
          'seen_unit_price': 10000,
          'current_unit_price': 10000,
          'line_total': qty * 10000,
          'is_available': available,
          'is_listed': true,
        },
  ],
  'subtotal': (plain + noted) * 10000,
  'item_count': plain + noted,
  'can_checkout': available && (plain + noted) > 0,
  'blockers': [if (!available) 'has_unavailable_item'],
};

class _Fixture {
  _Fixture() {
    container = ProviderContainer(
      overrides: [
        kcHttpTransportProvider.overrideWithValue(transport),
        customerCartSyncDebounceProvider.overrideWithValue(
          const Duration(milliseconds: 350),
        ),
      ],
    );
  }
  final transport = _Transport();
  late final ProviderContainer container;
  CustomerCartController get controller =>
      container.read(customerCartControllerProvider.notifier);
  CustomerCartState get state => container.read(customerCartControllerProvider);
  List<_Call> get calls => transport.calls;

  Future<void> load(Object snapshot) async {
    final loading = controller.loadCart(bearerToken: 'qa');
    calls.last.complete(snapshot);
    await loading;
  }
}

void main() {
  testWidgets(
    'QC-001 accepts fresh equal-version availability and rejects older completion',
    (tester) async {
      final f = _Fixture();
      addTearDown(f.container.dispose);
      await f.load(_cart(12));
      final old = f.controller.loadCart(bearerToken: 'qa-old-bearer');
      final oldRequest = f.calls.last;
      final fresh = f.controller.loadCart(bearerToken: 'qa-new-bearer');
      final freshRequest = f.calls.last;
      expect(freshRequest, isNot(same(oldRequest)));
      freshRequest.complete(_cart(12, available: false));
      await fresh;
      expect(f.state.cart.draftVersion, 12);
      expect(f.state.cart.items.single.isAvailable, isFalse);
      expect(f.state.cart.canCheckout, isFalse);
      oldRequest.complete(_cart(12));
      await old;
      expect(f.state.cart.items.single.isAvailable, isFalse);
      expect(f.state.cart.canCheckout, isFalse);
      expect(f.state.isLoading, isFalse);
    },
  );

  testWidgets('QC-001 a failed quantity 2 does not delete later intent 3', (
    tester,
  ) async {
    final f = _Fixture();
    addTearDown(f.container.dispose);
    await f.load(_cart(4));
    final ctrl = f.controller;
    ctrl.adjustCartItemQuantityOptimistic(
      itemId: 'plain',
      delta: 1,
      bearerToken: 'qa',
    );
    await tester.pump(const Duration(milliseconds: 350));
    expect(f.calls.last.json, {'quantity': 2});
    final failed = f.calls.last;
    ctrl.adjustCartItemQuantityOptimistic(
      itemId: 'plain',
      delta: 1,
      bearerToken: 'qa',
    );
    failed.complete(null, status: 409);
    await tester.pump();
    expect(f.state.cart.items.single.quantity, 3);
    expect(f.state.hasPendingSync, isTrue);
    await tester.pump(const Duration(milliseconds: 350));
    expect(f.calls.last.json, {'quantity': 3});
    f.calls.last.complete(_cart(5, plain: 3));
    await tester.pump();
    expect(f.state.cart.items.single.quantity, 3);
    expect(f.state.cart.draftVersion, 5);
    expect(f.state.hasPendingSync, isFalse);
    expect(f.calls.map((call) => call.method), ['GET', 'PUT', 'PUT']);
  });

  testWidgets(
    'QC-001 timeout menahan intent terbaru tanpa mengirimkannya ulang',
    (tester) async {
      final f = _Fixture();
      addTearDown(f.container.dispose);
      await f.load(_cart(4));
      final ctrl = f.controller;
      ctrl.adjustCartItemQuantityOptimistic(
        itemId: 'plain',
        delta: 1,
        bearerToken: 'qa',
      );
      await tester.pump(const Duration(milliseconds: 350));
      final original = f.calls.last;
      expect(original.json, {'quantity': 2});
      ctrl.adjustCartItemQuantityOptimistic(
        itemId: 'plain',
        delta: 1,
        bearerToken: 'qa',
      );
      original.response.completeError(KcApiException.timeout());
      await tester.pump(const Duration(milliseconds: 700));
      expect(f.calls.map((call) => call.method), ['GET', 'PUT']);
      expect(f.state.cart.items.single.quantity, 3);
      expect(f.state.hasPendingSync, isTrue);
      expect(f.state.syncReviewMessage, isNotNull);
      expect(await ctrl.flushPendingSyncs(bearerToken: 'qa'), isFalse);
      expect(f.calls.map((call) => call.method), ['GET', 'PUT']);

      final note = ctrl.updateItem(
        itemId: 'plain',
        quantity: 3,
        itemNote: 'pedas',
        includeItemNote: true,
        bearerToken: 'qa',
      );
      await tester.pump();
      expect(f.calls.map((call) => call.method), ['GET', 'PUT']);
      await note;
      ctrl.adjustMenuQuantityOptimistic(
        stall: const CatalogStallDto(
          id: 'stall',
          name: 'Kantin QA',
          block: '',
          isOpen: true,
        ),
        menu: const CatalogMenuItemDto(
          id: 'menu',
          stallId: 'stall',
          name: 'Menu QA',
          categoryName: '',
          price: 10000,
          isAvailable: true,
        ),
        delta: 1,
        bearerToken: 'qa',
      );
      await tester.pump(const Duration(milliseconds: 350));
      expect(f.calls.map((call) => call.method), ['GET', 'PUT']);
      expect(f.state.hasPendingSync, isTrue);
    },
  );

  testWidgets(
    'QC-001 a partial multi-row decrement preserves committed delete on sibling failure',
    (tester) async {
      final f = _Fixture();
      addTearDown(f.container.dispose);
      await f.load(_cart(4, noted: 1));
      final ctrl = f.controller;
      ctrl.adjustMenuQuantityOptimistic(
        stall: const CatalogStallDto(
          id: 'stall',
          name: 'Kantin QA',
          block: '',
          isOpen: true,
        ),
        menu: const CatalogMenuItemDto(
          id: 'menu',
          stallId: 'stall',
          name: 'Menu QA',
          categoryName: '',
          price: 10000,
          isAvailable: true,
        ),
        delta: -2,
        bearerToken: 'qa',
      );
      final flushing = ctrl.flushPendingSyncs(bearerToken: 'qa');
      expect(f.calls.last.path, endsWith('/plain'));
      f.calls.last.complete(_cart(5, plain: 0, noted: 1));
      await tester.pump();
      expect(f.calls.last.path, endsWith('/noted'));
      f.calls.last.complete(null, status: 409);
      await flushing;
      expect(f.state.cart.items.single.id, 'noted');
      expect(f.state.cart.items.single.quantity, 1);
      expect(f.state.cart.draftVersion, 5);
      expect(f.state.cart.subtotal, 10000);
      expect(f.state.hasPendingSync, isFalse);
      expect(f.calls.map((call) => call.method), ['GET', 'DELETE', 'DELETE']);
    },
  );

  testWidgets('QC-001 pergantian A ke B ke A menolak snapshot A lama', (
    tester,
  ) async {
    final f = _Fixture();
    addTearDown(f.container.dispose);
    await f.load(_cart(3, stall: 'a'));
    final old = f.controller.loadCart(bearerToken: 'qa');
    final stale = f.calls.last;

    final toB = f.controller.addItem(
      menuItemId: 'menu-b',
      replaceStall: true,
      bearerToken: 'qa',
    );
    expect(f.calls.last.method, 'POST');
    f.calls.last.complete(_cart(4, stall: 'b'));
    expect((await toB).status, CartAddStatus.added);

    final toA = f.controller.addItem(
      menuItemId: 'menu-a',
      replaceStall: true,
      bearerToken: 'qa',
    );
    expect(f.calls.last.method, 'POST');
    f.calls.last.complete(_cart(5, stall: 'a', plain: 2));
    expect((await toA).status, CartAddStatus.added);
    stale.complete(_cart(3, stall: 'a'));
    await old;
    expect(f.state.cart.stall?.id, 'a');
    expect(f.state.cart.draftVersion, 5);
    expect(f.state.cart.itemCount, 2);
    expect(f.calls.map((call) => call.method), ['GET', 'GET', 'POST', 'POST']);
  });

  for (final nextUser in ['a', 'b']) {
    testWidgets('QC-001 rejects late write after relogin as $nextUser', (
      tester,
    ) async {
      final f = _Fixture();
      addTearDown(f.container.dispose);
      final epoch = f.container.read(kcSessionEpochProvider);
      epoch.beginSession('a');
      await f.load(_cart(5));
      f.controller.adjustCartItemQuantityOptimistic(
        itemId: 'plain',
        delta: 1,
        bearerToken: 'qa-a',
      );
      final flush = f.controller.flushPendingSyncs();
      final oldWrite = f.calls.last;
      expect(oldWrite.method, 'PUT');

      epoch.beginTermination();
      f.container.invalidate(customerCartControllerProvider);
      epoch.beginSession(nextUser);
      await f.load(_cart(10, stall: 'after-login', plain: 7));
      oldWrite.complete(_cart(6, plain: 2));
      await flush;
      expect(f.state.cart.stall?.id, 'after-login');
      expect(f.state.cart.items.single.quantity, 7);
      expect(f.state.cart.draftVersion, 10);
      expect(f.state.hasPendingSync, isFalse);
    });
  }
}
