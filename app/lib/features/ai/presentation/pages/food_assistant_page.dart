import 'package:flutter/material.dart';

import 'package:kantin_cerdas/features/ai/application/ai_state.dart';
import 'package:kantin_cerdas/shared/utils/kc_formatters.dart';
import 'package:kantin_cerdas/shared/widgets/kc_confirm_sheet.dart';
import 'package:kantin_cerdas/shared/widgets/kc_loading_state.dart';
import 'package:kantin_cerdas/shared/widgets/kc_status_text.dart';
import 'package:kantin_cerdas/theme/kc_theme_exports.dart';

/// UI-AI-001 — Food Assistant Chat dan Rekomendasi (STATUS: DRAFT).
///
/// Subhalaman tanpa bottom nav:
/// - AppBar kembali + `Icons.smart_toy_rounded` + judul "Food Assistant";
///   indikator kuota HANYA ditampilkan jika backend mengirim nilai terverifikasi.
/// - Chat bubble sederhana tanpa avatar robot berulang + quick suggestion chips.
/// - Kartu rekomendasi katalog nyata dengan aksi tunggal **Lihat Detail**
///   (menuju `UI-CUSTOMER-003`; DILARANG add-to-cart/checkout otomatis `AI-005`).
/// - Balasan kuliner umum diberi label eksplisit bukan item katalog.
/// - Mendukung penuh mode Catalog Fallback tanpa mengganggu alur pemesanan.
class FoodAssistantPage extends StatefulWidget {
  const FoodAssistantPage({
    super.key,
    required this.aiState,
    required this.onSendMessage,
    required this.onOpenMenuDetail,
    this.onSearchCatalogFallback,
    this.onClearHistory,
  });

  final AiAssistantState aiState;
  final Future<bool> Function(String text) onSendMessage;
  final ValueChanged<AiMenuRecommendationDto> onOpenMenuDetail;
  final Future<bool> Function(String query)? onSearchCatalogFallback;
  final VoidCallback? onClearHistory;

  static const List<String> quickSuggestions = <String>[
    'Rekomendasi makan siang di bawah Rp15.000',
    'Minuman segar yang tersedia sekarang',
    'Menu hemat cepat saji',
    'Ide resep sarapan sederhana',
  ];

  @override
  State<FoodAssistantPage> createState() => _FoodAssistantPageState();
}

class _FoodAssistantPageState extends State<FoodAssistantPage> {
  final _inputController = TextEditingController();
  final _scrollController = ScrollController();
  bool _isConfirmingClear = false;

  @override
  void dispose() {
    _inputController.dispose();
    _scrollController.dispose();
    super.dispose();
  }

  Future<void> _submit([String? presetText]) async {
    if (widget.aiState.isSending) return;
    final text = (presetText ?? _inputController.text).trim();
    if (text.isEmpty) return;

    final sent = await widget.onSendMessage(text);
    if (!mounted) return;
    if (sent && presetText == null) {
      _inputController.clear();
    }
    _scrollToBottom();
  }

  Future<void> _submitCatalogFallback() async {
    final fallback = widget.onSearchCatalogFallback;
    if (fallback == null || widget.aiState.isSending) return;
    final query = _inputController.text.trim();
    final sent = await fallback(query);
    if (!mounted) return;
    if (sent) {
      _inputController.clear();
    }
    _scrollToBottom();
  }

  Future<void> _confirmClearHistory() async {
    final clear = widget.onClearHistory;
    if (clear == null || widget.aiState.isSending || _isConfirmingClear) return;
    _isConfirmingClear = true;
    try {
      final confirmed = await KcConfirmSheet.show(
        context,
        title: 'Hapus riwayat percakapan?',
        description:
            'Percakapan Food Assistant di perangkat ini akan dihapus dari sesi akunmu.',
        confirmLabel: 'Hapus',
        cancelLabel: 'Batal',
        isDestructive: true,
      );
      if (confirmed == true && mounted && !widget.aiState.isSending) {
        clear();
      }
    } finally {
      _isConfirmingClear = false;
    }
  }

  void _scrollToBottom() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || !_scrollController.hasClients) return;
      _scrollController.animateTo(
        _scrollController.position.maxScrollExtent,
        duration: const Duration(milliseconds: 220),
        curve: Curves.easeOut,
      );
    });
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final textTheme = theme.textTheme;
    final state = widget.aiState;
    final quota = state.verifiedQuota;

    return Scaffold(
      backgroundColor: colors.surface,
      resizeToAvoidBottomInset: true,
      appBar: AppBar(
        titleSpacing: 0,
        title: Row(
          children: [
            Icon(
              Icons.smart_toy_rounded,
              color: colors.primary,
              semanticLabel: 'Food Assistant',
            ),
            const SizedBox(width: KcSpacing.xs),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text('Food Assistant', style: textTheme.titleMedium),
                  Text(
                    'Asisten rekomendasi menu kantin',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: textTheme.bodySmall?.copyWith(
                      color: colors.onSurfaceVariant,
                    ),
                  ),
                ],
              ),
            ),
            if (quota != null) ...[
              const SizedBox(width: KcSpacing.xs),
              Padding(
                padding: const EdgeInsets.only(right: KcSpacing.xs),
                child: KcStatusText(
                  label: '${quota.remainingToday}/${quota.dailyLimit} · WIB',
                  tone: quota.isExhausted
                      ? KcStatusTone.warning
                      : KcStatusTone.info,
                ),
              ),
            ],
          ],
        ),
        actions: [
          if (widget.onClearHistory != null && state.messages.isNotEmpty)
            IconButton(
              onPressed: state.isSending ? null : _confirmClearHistory,
              tooltip: 'Hapus riwayat chat',
              constraints: const BoxConstraints(
                minWidth: KcSizes.minimumTouchTarget,
                minHeight: KcSizes.minimumTouchTarget,
              ),
              icon: const Icon(
                Icons.delete_outline_rounded,
                semanticLabel: 'Hapus riwayat chat',
              ),
            ),
        ],
      ),
      body: SafeArea(
        top: false,
        child: Column(
          children: [
            if (state.isFallbackModeActive)
              _FallbackBanner(
                quota: quota,
                reasonMessage: state.statusSnapshot?.reasonMessage,
                isSending: state.isSending,
                onSearchCatalog: widget.onSearchCatalogFallback != null
                    ? _submitCatalogFallback
                    : null,
              ),
            Expanded(
              child: ListView(
                controller: _scrollController,
                padding: const EdgeInsets.all(KcSpacing.pageHorizontal),
                children: [
                  if (state.messages.isEmpty) ...[
                    Text(
                      'Tanyakan rekomendasi menu sesuai selera atau budget, atau coba pertanyaan cepat di bawah:',
                      style: textTheme.bodyMedium?.copyWith(
                        color: colors.onSurfaceVariant,
                      ),
                    ),
                    const SizedBox(height: KcSpacing.sm),
                    Wrap(
                      spacing: KcSpacing.xs,
                      runSpacing: KcSpacing.xs,
                      children: [
                        for (final suggestion
                            in FoodAssistantPage.quickSuggestions)
                          ActionChip(
                            label: Text(suggestion),
                            onPressed: state.isSending
                                ? null
                                : () => _submit(suggestion),
                          ),
                      ],
                    ),
                  ] else
                    for (final message in state.messages) ...[
                      _ChatBubble(
                        message: message,
                        onOpenMenuDetail: widget.onOpenMenuDetail,
                      ),
                      const SizedBox(height: KcSpacing.sm),
                    ],
                  if (state.isSending)
                    const Padding(
                      padding: EdgeInsets.symmetric(vertical: KcSpacing.sm),
                      child: KcLoadingState(
                        message: 'Menyiapkan jawaban dari katalog...',
                      ),
                    ),
                  if (state.errorMessage != null &&
                      state.errorMessage!.trim().isNotEmpty) ...[
                    const SizedBox(height: KcSpacing.xs),
                    Container(
                      padding: const EdgeInsets.all(KcSpacing.sm),
                      decoration: BoxDecoration(
                        color: colors.errorContainer,
                        borderRadius: BorderRadius.circular(KcRadius.control),
                      ),
                      child: Text(
                        state.errorMessage!.trim(),
                        style: textTheme.bodyMedium?.copyWith(
                          color: colors.onErrorContainer,
                        ),
                      ),
                    ),
                  ],
                ],
              ),
            ),
            _ComposerBar(
              controller: _inputController,
              isSending: state.isSending,
              onSend: _submit,
            ),
          ],
        ),
      ),
    );
  }
}

class _FallbackBanner extends StatelessWidget {
  const _FallbackBanner({
    required this.quota,
    required this.reasonMessage,
    this.isSending = false,
    this.onSearchCatalog,
  });

  final AiQuotaSnapshotDto? quota;
  final String? reasonMessage;
  final bool isSending;
  final VoidCallback? onSearchCatalog;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final textTheme = theme.textTheme;
    final isExhausted = quota?.isExhausted == true;

    final message = isExhausted
        ? 'Kuota AI harian habis (reset ${quota!.resetSchedule}). Pencarian Catalog Fallback tetap aktif tanpa mengurangi kuota.'
        : (reasonMessage != null && reasonMessage!.trim().isNotEmpty)
        ? reasonMessage!.trim()
        : 'Mode Catalog Fallback aktif: rekomendasi diambil langsung dari katalog nyata tanpa mengurangi kuota AI.';

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(
        horizontal: KcSpacing.pageHorizontal,
        vertical: KcSpacing.xs,
      ),
      decoration: BoxDecoration(
        color: colors.surfaceContainer,
        border: Border(bottom: BorderSide(color: colors.outlineVariant)),
      ),
      child: Row(
        children: [
          Expanded(
            child: Text(
              message,
              style: textTheme.bodySmall?.copyWith(
                color: colors.onSurfaceVariant,
              ),
            ),
          ),
          if (onSearchCatalog != null) ...[
            const SizedBox(width: KcSpacing.xs),
            TextButton(
              onPressed: isSending ? null : onSearchCatalog,
              child: const Text('Cari Katalog'),
            ),
          ],
        ],
      ),
    );
  }
}

class _ChatBubble extends StatelessWidget {
  const _ChatBubble({required this.message, required this.onOpenMenuDetail});

  final AiChatMessage message;
  final ValueChanged<AiMenuRecommendationDto> onOpenMenuDetail;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final textTheme = theme.textTheme;
    final isUser = message.sender == AiMessageSender.user;

    return Column(
      crossAxisAlignment: isUser
          ? CrossAxisAlignment.end
          : CrossAxisAlignment.start,
      children: [
        ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 320),
          child: Container(
            padding: const EdgeInsets.all(KcSpacing.sm),
            decoration: BoxDecoration(
              color: isUser
                  ? colors.primaryContainer
                  : colors.surfaceContainerLow,
              borderRadius: BorderRadius.circular(KcRadius.card),
              border: isUser ? null : Border.all(color: colors.outlineVariant),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                if (!isUser && message.isGeneralCulinary) ...[
                  const KcStatusText(
                    label:
                        'Percakapan Kuliner Umum · Bukan item katalog yang dapat dibeli',
                    tone: KcStatusTone.info,
                  ),
                  const SizedBox(height: KcSpacing.xs),
                ] else if (!isUser && message.fallbackUsed) ...[
                  const KcStatusText(
                    label: 'Catalog Fallback · Katalog Nyata',
                    tone: KcStatusTone.neutral,
                  ),
                  const SizedBox(height: KcSpacing.xs),
                ],
                Text(
                  message.text,
                  style: textTheme.bodyMedium?.copyWith(
                    color: isUser
                        ? colors.onPrimaryContainer
                        : colors.onSurface,
                  ),
                ),
              ],
            ),
          ),
        ),
        if (!isUser && message.recommendations.isNotEmpty) ...[
          const SizedBox(height: KcSpacing.xs),
          for (final item in message.recommendations) ...[
            _RecommendationCard(
              item: item,
              onOpenMenuDetail: () => onOpenMenuDetail(item),
            ),
            const SizedBox(height: KcSpacing.xs),
          ],
        ],
      ],
    );
  }
}

class _RecommendationCard extends StatelessWidget {
  const _RecommendationCard({
    required this.item,
    required this.onOpenMenuDetail,
  });

  final AiMenuRecommendationDto item;
  final VoidCallback onOpenMenuDetail;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final textTheme = theme.textTheme;

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(KcSpacing.md),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              item.stall.name,
              style: textTheme.bodySmall?.copyWith(
                color: colors.onSurfaceVariant,
              ),
            ),
            const SizedBox(height: 2),
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(child: Text(item.name, style: textTheme.titleMedium)),
                const SizedBox(width: KcSpacing.xs),
                Text(
                  KcFormatters.idr(item.price),
                  style: textTheme.titleSmall?.copyWith(color: colors.primary),
                ),
              ],
            ),
            const SizedBox(height: KcSpacing.xs),
            Align(
              alignment: Alignment.centerLeft,
              child: KcStatusText(
                label: item.availabilityLabel,
                tone: item.isOrderable
                    ? KcStatusTone.success
                    : KcStatusTone.neutral,
              ),
            ),
            const SizedBox(height: KcSpacing.sm),
            // Aksi tunggal sesuai AI-005: Lihat Detail (tanpa add-to-cart/checkout otomatis)
            Align(
              alignment: Alignment.centerRight,
              child: ConstrainedBox(
                constraints: const BoxConstraints(
                  minHeight: KcSizes.minimumTouchTarget,
                ),
                child: OutlinedButton(
                  onPressed: onOpenMenuDetail,
                  child: const Text('Lihat Detail'),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _ComposerBar extends StatelessWidget {
  const _ComposerBar({
    required this.controller,
    required this.isSending,
    required this.onSend,
  });

  final TextEditingController controller;
  final bool isSending;
  final VoidCallback onSend;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;

    return Container(
      decoration: BoxDecoration(
        color: colors.surface,
        border: Border(top: BorderSide(color: colors.outlineVariant)),
      ),
      padding: const EdgeInsets.fromLTRB(
        KcSpacing.pageHorizontal,
        KcSpacing.xs,
        KcSpacing.xs,
        KcSpacing.xs,
      ),
      child: Row(
        children: [
          Expanded(
            child: TextField(
              controller: controller,
              enabled: !isSending,
              minLines: 1,
              maxLines: 3,
              textInputAction: TextInputAction.send,
              onSubmitted: (_) => onSend(),
              decoration: const InputDecoration(
                hintText: 'Tanya rekomendasi menu atau budget...',
              ),
            ),
          ),
          const SizedBox(width: KcSpacing.xs),
          IconButton.filled(
            onPressed: isSending ? null : onSend,
            tooltip: 'Kirim pertanyaan',
            constraints: const BoxConstraints(
              minWidth: KcSizes.minimumTouchTarget,
              minHeight: KcSizes.minimumTouchTarget,
            ),
            icon: const Icon(
              Icons.send_rounded,
              semanticLabel: 'Kirim pertanyaan',
            ),
          ),
        ],
      ),
    );
  }
}
