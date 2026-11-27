import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:kantin_cerdas/core/network/kc_api_exception.dart';
import 'package:kantin_cerdas/features/ai/application/ai_controller.dart';
import 'package:kantin_cerdas/features/ai/application/ai_state.dart';
import 'package:kantin_cerdas/features/ai/data/repositories/ai_repository.dart';
import 'package:kantin_cerdas/features/ai/presentation/pages/food_assistant_page.dart';
import 'package:kantin_cerdas/theme/kc_theme_exports.dart';

Widget _wrap(Widget child) => MaterialApp(theme: KcTheme.light, home: child);

AiMenuRecommendationDto _sampleRecommendation({
  String id = 'menu-1',
  bool isOrderable = true,
}) {
  return AiMenuRecommendationDto(
    id: id,
    name: 'Nasi Goreng Ayam',
    description: 'Nasi goreng hangat dengan telur',
    category: 'Makanan Berat',
    price: 15000,
    hasPhoto: false,
    isAvailable: isOrderable,
    isOrderable: isOrderable,
    availabilityLabel: isOrderable
        ? 'Tersedia · Kantin Buka'
        : 'Kantin Tutup (Informasi)',
    stall: const AiStallSummaryDto(
      id: 'stall-1',
      name: 'Kantin Bu Sari',
      block: 'Blok A',
      waitMinutes: 10,
      isOpen: true,
      ownerIsActive: true,
    ),
  );
}

class _FakeAiRepository implements AiRepository {
  int chatCalls = 0;
  int recommendationCalls = 0;
  KcApiException? nextError;
  AiChatResultDto? nextChatResult;

  @override
  Future<AiStatusSnapshotDto> getStatus({required String bearerToken}) async {
    if (nextError != null) throw nextError!;
    return const AiStatusSnapshotDto(
      providerEnabled: false,
      providerReady: false,
      model: 'gemini',
      fallbackActive: true,
      reasonCode: 'AI_PROVIDER_DISABLED',
      reasonMessage: 'Mode Catalog Fallback aktif.',
      quota: AiQuotaSnapshotDto(
        jakartaDate: '2026-11-27',
        dailyLimit: 10,
        usedToday: 3,
        remainingToday: 7,
        resetSchedule: '00:00 WIB (Asia/Jakarta)',
        projectCapConfigured: false,
        projectQuotaKnown: false,
      ),
    );
  }

  @override
  Future<AiChatResultDto> chat({
    required String bearerToken,
    required String message,
    int? maxBudget,
    bool? includeUnavailable,
  }) async {
    chatCalls++;
    if (nextError != null) throw nextError!;
    return nextChatResult ??
        AiChatResultDto(
          status: AiResponseStatus.catalogFallback,
          reply: 'Berikut menu dari katalog nyata.',
          recommendations: [_sampleRecommendation()],
          isGeneralCulinary: false,
          isVerifiedCatalogData: true,
          hasUncertaintyNotice: false,
          fallbackUsed: true,
          fallbackReason: 'provider_disabled',
          providerEnabled: false,
          providerModel: '',
          quota: const AiQuotaSnapshotDto(
            jakartaDate: '2026-11-27',
            dailyLimit: 10,
            usedToday: 3,
            remainingToday: 7,
            resetSchedule: '00:00 WIB (Asia/Jakarta)',
            projectCapConfigured: false,
            projectQuotaKnown: false,
          ),
        );
  }

  @override
  Future<AiCatalogRecommendationsDto> recommendCatalog({
    required String bearerToken,
    String query = '',
    int? maxBudget,
    bool includeUnavailable = false,
  }) async {
    recommendationCalls++;
    if (nextError != null) throw nextError!;
    return AiCatalogRecommendationsDto(
      items: [_sampleRecommendation(id: 'menu-fallback')],
      quota: const AiQuotaSnapshotDto(
        jakartaDate: '2026-11-27',
        dailyLimit: 10,
        usedToday: 3,
        remainingToday: 7,
        resetSchedule: '00:00 WIB (Asia/Jakarta)',
        projectCapConfigured: false,
        projectQuotaKnown: false,
      ),
    );
  }
}

void main() {
  group('AiAssistantController (Kuota Terverifikasi & Catalog Fallback)', () {
    test(
      'tidak hardcode 10/10 sebelum loadStatus; fallback katalog tidak memanggil /ai/chat',
      () async {
        final fakeRepo = _FakeAiRepository();
        final container = ProviderContainer(
          overrides: [aiRepositoryProvider.overrideWithValue(fakeRepo)],
        );
        addTearDown(container.dispose);

        expect(
          container.read(aiAssistantControllerProvider).verifiedQuota,
          isNull,
        );

        await container
            .read(aiAssistantControllerProvider.notifier)
            .loadStatus(bearerToken: 'token-cust');

        final afterStatus = container.read(aiAssistantControllerProvider);
        expect(afterStatus.verifiedQuota?.remainingToday, 7);
        expect(afterStatus.isFallbackModeActive, isTrue);

        // Catalog fallback langsung ke /ai/recommendations (0 panggilan /ai/chat)
        final ok = await container
            .read(aiAssistantControllerProvider.notifier)
            .searchCatalogFallback('nasi', bearerToken: 'token-cust');

        expect(ok, isTrue);
        expect(fakeRepo.recommendationCalls, 1);
        expect(fakeRepo.chatCalls, 0);
        final state = container.read(aiAssistantControllerProvider);
        expect(state.verifiedQuota?.remainingToday, 7);
        expect(state.messages.last.recommendations.first.id, 'menu-fallback');
      },
    );

    test(
      'sendMessage saat error mengembalikan false agar input user tidak hilang',
      () async {
        final fakeRepo = _FakeAiRepository()
          ..nextError = KcApiException.network();
        final container = ProviderContainer(
          overrides: [aiRepositoryProvider.overrideWithValue(fakeRepo)],
        );
        addTearDown(container.dispose);

        final ok = await container
            .read(aiAssistantControllerProvider.notifier)
            .sendMessage('Rekomendasi hemat', bearerToken: 'token-cust');

        expect(ok, isFalse);
        final state = container.read(aiAssistantControllerProvider);
        expect(state.messages, isEmpty);
        expect(state.errorMessage, isNotNull);
      },
    );
  });

  group('UI-AI-001 FoodAssistantPage', () {
    testWidgets(
      'tanpa kuota hardcoded 10/10 bila null, kartu katalog hanya punya Lihat Detail tanpa tambah keranjang',
      (tester) async {
        AiMenuRecommendationDto? openedMenu;
        await tester.pumpWidget(
          _wrap(
            FoodAssistantPage(
              aiState: AiAssistantState(
                messages: [
                  AiChatMessage(
                    id: 'm1',
                    sender: AiMessageSender.assistant,
                    text: 'Ditemukan 1 menu dari katalog nyata.',
                    createdAt: DateTime.utc(2026, 11, 27, 5),
                    recommendations: [_sampleRecommendation()],
                    fallbackUsed: true,
                  ),
                ],
              ),
              onSendMessage: (_) async => true,
              onOpenMenuDetail: (item) => openedMenu = item,
            ),
          ),
        );

        expect(find.byIcon(Icons.smart_toy_rounded), findsOneWidget);
        expect(find.text('Food Assistant'), findsOneWidget);
        expect(find.textContaining('10/10'), findsNothing);
        expect(find.text('Kantin Bu Sari'), findsOneWidget);
        expect(find.text('Nasi Goreng Ayam'), findsOneWidget);
        expect(find.text('Rp15.000'), findsOneWidget);
        expect(find.text('Lihat Detail'), findsOneWidget);
        expect(find.textContaining('Tambah ke Keranjang'), findsNothing);
        expect(find.textContaining('Checkout'), findsNothing);

        await tester.tap(find.text('Lihat Detail'));
        await tester.pumpAndSettle();
        expect(openedMenu?.id, 'menu-1');
      },
    );

    testWidgets(
      'balasan kuliner umum menampilkan label bukan item katalog & kuota terverifikasi tampil jika ada',
      (tester) async {
        await tester.pumpWidget(
          _wrap(
            FoodAssistantPage(
              aiState: AiAssistantState(
                verifiedQuota: const AiQuotaSnapshotDto(
                  jakartaDate: '2026-11-27',
                  dailyLimit: 10,
                  usedToday: 4,
                  remainingToday: 6,
                  resetSchedule: '00:00 WIB (Asia/Jakarta)',
                  projectCapConfigured: false,
                  projectQuotaKnown: false,
                ),
                messages: [
                  AiChatMessage(
                    id: 'm-gen',
                    sender: AiMessageSender.assistant,
                    text: 'Kamu bisa membuat telur dadar sayur sederhana.',
                    createdAt: DateTime.utc(2026, 11, 27, 5),
                    isGeneralCulinary: true,
                  ),
                ],
              ),
              onSendMessage: (_) async => true,
              onOpenMenuDetail: (_) {},
            ),
          ),
        );

        expect(find.text('6/10 · WIB'), findsOneWidget);
        expect(
          find.textContaining('Bukan item katalog yang dapat dibeli'),
          findsOneWidget,
        );
      },
    );

    testWidgets('ketikan user tetap dipertahankan ketika onSendMessage gagal', (
      tester,
    ) async {
      await tester.pumpWidget(
        _wrap(
          FoodAssistantPage(
            aiState: const AiAssistantState(),
            onSendMessage: (_) async => false,
            onOpenMenuDetail: (_) {},
          ),
        ),
      );

      await tester.enterText(find.byType(TextField), 'Menu pedas di bawah 20k');
      await tester.tap(find.byTooltip('Kirim pertanyaan'));
      await tester.pumpAndSettle();

      expect(find.text('Menu pedas di bawah 20k'), findsOneWidget);
    });
  });
}
