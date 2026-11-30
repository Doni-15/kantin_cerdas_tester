import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kantin_cerdas/core/network/kc_api_exception.dart';
import 'package:kantin_cerdas/core/network/kc_http_client.dart';
import 'package:kantin_cerdas/core/session/kc_session_epoch.dart';
import 'package:kantin_cerdas/features/admin/application/admin_controllers.dart';
import 'package:kantin_cerdas/features/auth/application/auth_state.dart';
import 'package:kantin_cerdas/features/customer/application/customer_controllers.dart';

enum _Search { customer, users, stalls }

typedef _View = ({String query, List<String> ids, bool loading, String? error});

class _Request {
  _Request(this.uri, this.bearer);
  final Uri uri;
  final String? bearer;
  final response = Completer<KcHttpResponse>();

  void succeed(String label) {
    final menu = uri.path.endsWith('/catalog/menu');
    response.complete(
      KcHttpResponse(
        statusCode: 200,
        headers: const {},
        bodyBytes: Uint8List.fromList(
          utf8.encode(
            jsonEncode({
              'success': true,
              'data': {
                'items': [
                  {
                    'id': menu ? 'menu-$label' : label,
                    'name': label,
                    'display_name': label,
                    'stall_id': 'stall',
                    'price': 10000,
                  },
                ],
              },
            }),
          ),
        ),
      ),
    );
  }
}

class _Transport implements KcHttpTransport {
  final requests = <_Request>[];

  @override
  Future<KcHttpResponse> send({
    required String method,
    required Uri uri,
    required Map<String, String> headers,
    Uint8List? body,
    required Duration timeout,
  }) {
    final request = _Request(uri, headers['authorization']);
    requests.add(request);
    return request.response.future;
  }

  @override
  void close() {}
}

class _Fixture {
  _Fixture(this.kind) {
    container = ProviderContainer(
      overrides: [kcHttpTransportProvider.overrideWithValue(transport)],
    );
  }

  final _Search kind;
  final transport = _Transport();
  late final ProviderContainer container;
  int get requestsPerQuery => kind == _Search.customer ? 2 : 1;

  void type(String query, {String token = 'qa-A'}) {
    switch (kind) {
      case _Search.customer:
        container
            .read(customerSearchControllerProvider.notifier)
            .searchDebounced(query, bearerToken: token);
      case _Search.users:
        container
            .read(adminUsersControllerProvider.notifier)
            .setQueryDebounced(query, bearerToken: token);
      case _Search.stalls:
        container
            .read(adminStallsControllerProvider.notifier)
            .setQueryDebounced(query, bearerToken: token);
    }
  }

  Future<void> immediate(String query) => switch (kind) {
    _Search.customer =>
      container
          .read(customerSearchControllerProvider.notifier)
          .search(query, bearerToken: 'qa-A'),
    _Search.users =>
      container
          .read(adminUsersControllerProvider.notifier)
          .loadUsers(query: query, bearerToken: 'qa-A'),
    _Search.stalls =>
      container
          .read(adminStallsControllerProvider.notifier)
          .loadStalls(query: query, bearerToken: 'qa-A'),
  };

  void invalidate() {
    switch (kind) {
      case _Search.customer:
        container.invalidate(customerSearchControllerProvider);
      case _Search.users:
        container.invalidate(adminUsersControllerProvider);
      case _Search.stalls:
        container.invalidate(adminStallsControllerProvider);
    }
  }

  _View get view {
    switch (kind) {
      case _Search.customer:
        final s = container.read(customerSearchControllerProvider);
        return (
          query: s.query,
          ids: [...s.stalls.map((e) => e.id), ...s.menus.map((e) => e.id)],
          loading: s.isLoading,
          error: s.errorMessage,
        );
      case _Search.users:
        final s = container.read(adminUsersControllerProvider);
        return (
          query: s.query,
          ids: s.items.map((e) => e.id).toList(),
          loading: s.isLoading,
          error: s.errorMessage,
        );
      case _Search.stalls:
        final s = container.read(adminStallsControllerProvider);
        return (
          query: s.query,
          ids: s.items.map((e) => e.id).toList(),
          loading: s.isLoading,
          error: s.errorMessage,
        );
    }
  }

  void complete(
    Iterable<_Request> requests,
    String label, {
    bool error = false,
  }) {
    for (final call in requests) {
      if (error) {
        call.response.completeError(KcApiException.network());
      } else {
        call.succeed(label);
      }
    }
  }
}

void main() {
  for (final kind in _Search.values) {
    for (final staleError in [false, true]) {
      testWidgets(
        'QC-002 ${kind.name} menolak ${staleError ? 'error' : 'data'} lama di debounce',
        (tester) async {
          final f = _Fixture(kind);
          addTearDown(f.container.dispose);
          final first = f.immediate('lama');
          expect(f.transport.requests, hasLength(f.requestsPerQuery));
          f.type('b');
          f.type('ba');
          f.type('baru');
          f.complete(f.transport.requests.toList(), 'lama', error: staleError);
          await first;

          expect(f.view.query, 'baru');
          expect(f.view.ids, isEmpty);
          expect(f.view.error, isNull);
          expect(f.view.loading, isTrue);
          await tester.pump(const Duration(milliseconds: 349));
          expect(f.transport.requests, hasLength(f.requestsPerQuery));
          await tester.pump(const Duration(milliseconds: 1));
          final requests = f.transport.requests
              .skip(f.requestsPerQuery)
              .toList();
          expect(requests, hasLength(f.requestsPerQuery));
          expect(
            requests.map((r) => r.uri.queryParameters['q']),
            everyElement('baru'),
          );
          f.complete(requests, 'baru');
          await tester.pump();
          expect(f.view.ids, [
            'baru',
            if (kind == _Search.customer) 'menu-baru',
          ]);
          expect(f.view.loading, isFalse);
        },
      );
    }

    testWidgets(
      'QC-002 ${kind.name} mengabaikan error setelah hasil baru dan setelah clear',
      (tester) async {
        final f = _Fixture(kind);
        addTearDown(f.container.dispose);
        final slow = f.immediate('lama');
        final old = f.transport.requests.toList();
        final newer = f.immediate('baru');
        f.complete(f.transport.requests.skip(f.requestsPerQuery), 'baru');
        await newer;
        f.complete(old, 'lama', error: true);
        await slow;
        expect(f.view.ids, ['baru', if (kind == _Search.customer) 'menu-baru']);
        expect(f.view.error, isNull);

        final clearing = f.immediate('dihapus');
        final toDiscard = f.transport.requests
            .skip(f.requestsPerQuery * 2)
            .toList();
        f.type('');
        f.complete(toDiscard, 'dihapus');
        await clearing;
        final afterClear = f.transport.requests
            .skip(f.requestsPerQuery * 3)
            .toList();
        if (kind != _Search.customer) {
          expect(afterClear, hasLength(1));
          f.complete(afterClear, 'tanpa-filter');
        } else {
          expect(afterClear, isEmpty);
        }
        await tester.pump();
        expect(f.view.query, isEmpty);
        expect(
          f.view.ids,
          kind == _Search.customer ? isEmpty : ['tanpa-filter'],
        );
        expect(f.view.error, isNull);
        expect(f.view.loading, isFalse);
      },
    );

    testWidgets(
      'QC-002 ${kind.name} mengganti provider saat respons lama berjalan',
      (tester) async {
        final f = _Fixture(kind);
        addTearDown(f.container.dispose);
        final first = f.immediate('lama');
        final old = f.transport.requests.toList();
        f.invalidate();
        final next = f.immediate('baru');
        f.complete(f.transport.requests.skip(f.requestsPerQuery), 'baru');
        await next;
        f.complete(old, 'lama');
        await first;
        await tester.pump();

        expect(f.view.query, 'baru');
        expect(f.view.ids, ['baru', if (kind == _Search.customer) 'menu-baru']);
        expect(f.view.loading, isFalse);
        expect(tester.takeException(), isNull);
      },
    );

    testWidgets(
      'QC-002 ${kind.name} membatalkan timer lintas login dan saat dispose',
      (tester) async {
        final f = _Fixture(kind);
        final epoch = f.container.read(kcSessionEpochProvider);
        epoch.beginSession('a');
        f.type('milik-a');
        epoch.beginTermination();
        epoch.beginSession('b');
        await tester.pump(const Duration(milliseconds: 350));
        final staleCount = f.transport.requests.length;
        if (staleCount > 0) {
          f.complete(f.transport.requests, 'milik-a');
          await tester.pump();
        }

        f.type('milik-b', token: 'qa-B');
        await tester.pump(const Duration(milliseconds: 350));
        final newCalls = f.transport.requests.skip(staleCount).toList();
        expect(newCalls, hasLength(f.requestsPerQuery));
        expect(newCalls.map((r) => r.bearer), everyElement('Bearer qa-B'));
        f.type('timer-dispose', token: 'qa-B');
        f.container.dispose();
        f.complete(newCalls, 'milik-b');
        await tester.pump(const Duration(milliseconds: 350));
        expect(tester.takeException(), isNull);
        expect(f.transport.requests, hasLength(f.requestsPerQuery));
      },
    );
  }

  testWidgets('QC-002 filter Admin terbaru menjaga query dan hasilnya', (
    tester,
  ) async {
    final f = _Fixture(_Search.users);
    addTearDown(f.container.dispose);
    final ctrl = f.container.read(adminUsersControllerProvider.notifier);
    f.type('nama');
    final first = ctrl.loadUsers(
      roleFilter: KcAccountRole.owner,
      bearerToken: 'qa-A',
    );
    final second = ctrl.loadUsers(
      roleFilter: KcAccountRole.customer,
      bearerToken: 'qa-A',
    );
    final calls = f.transport.requests;
    expect(calls.map((r) => r.uri.queryParameters['role']), [
      'owner',
      'customer',
    ]);
    calls.last.succeed('pelanggan');
    await second;
    calls.first.succeed('pemilik');
    await first;
    await tester.pump(const Duration(milliseconds: 350));
    expect(calls, hasLength(2));
    expect(f.view.query, 'nama');
    expect(f.view.ids, ['pelanggan']);
    expect(f.view.loading, isFalse);
  });
}
