import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:digreceipt/features/ai/services/receipt_assistant.dart';
import 'package:digreceipt/features/ai/services/receipt_categorizer.dart';
import 'package:digreceipt/features/receipt/presentation/providers/receipt_provider.dart';

/// main.dart'ta Gemini ile değiştirilir; varsayılan (testler) AI'sızdır.
final receiptAssistantProvider = Provider<ReceiptAssistant>(
  (ref) => UnavailableAssistant('Firebase yapılandırılmadı'),
);

class AssistantChatState {
  const AssistantChatState({this.messages = const [], this.busy = false});

  final List<ChatMessage> messages;
  final bool busy;
}

/// Sohbet sekmeler arasında geçişte kaybolmasın diye provider'da tutulur.
class AssistantChat extends Notifier<AssistantChatState> {
  @override
  AssistantChatState build() => const AssistantChatState();

  Future<void> ask(String question) async {
    final text = question.trim();
    if (text.isEmpty || state.busy) return;

    final history = state.messages;
    state = AssistantChatState(
      messages: [...history, ChatMessage(text: text, fromUser: true)],
      busy: true,
    );

    ChatMessage reply;
    try {
      final answer = await ref
          .read(receiptAssistantProvider)
          .ask(text, ref.read(receiptProvider), history: history);
      reply = ChatMessage(text: answer, fromUser: false);
    } catch (e) {
      reply = ChatMessage(
        text: describeAiError(e),
        fromUser: false,
        isError: true,
      );
    }
    state = AssistantChatState(messages: [...state.messages, reply]);
  }

  void clear() {
    if (!state.busy) state = const AssistantChatState();
  }
}

final assistantChatProvider =
    NotifierProvider<AssistantChat, AssistantChatState>(AssistantChat.new);

const assistantSuggestions = [
  'Bu ay ne kadar harcadım?',
  'En çok hangi mağazada harcıyorum?',
  'Geçen aya göre neler değişti?',
  'Kahveye ne kadar harcadım?',
  'En pahalı alışverişim hangisiydi?',
];

class AssistantView extends ConsumerStatefulWidget {
  const AssistantView({super.key});

  @override
  ConsumerState<AssistantView> createState() => _AssistantViewState();
}

class _AssistantViewState extends ConsumerState<AssistantView> {
  final _controller = TextEditingController();
  final _scroll = ScrollController();

  @override
  void dispose() {
    _controller.dispose();
    _scroll.dispose();
    super.dispose();
  }

  void _send([String? preset]) {
    final text = preset ?? _controller.text;
    if (text.trim().isEmpty) return;
    _controller.clear();
    ref.read(assistantChatProvider.notifier).ask(text);
  }

  void _scrollToEnd() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (_scroll.hasClients) {
        _scroll.animateTo(
          _scroll.position.maxScrollExtent,
          duration: const Duration(milliseconds: 250),
          curve: Curves.easeOut,
        );
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final chat = ref.watch(assistantChatProvider);
    final hasReceipts = ref.watch(receiptProvider).isNotEmpty;
    ref.listen(assistantChatProvider, (_, _) => _scrollToEnd());

    return Column(
      children: [
        Expanded(
          child:
              chat.messages.isEmpty
                  ? _Welcome(hasReceipts: hasReceipts, onPick: _send)
                  : ListView(
                    controller: _scroll,
                    padding: const EdgeInsets.fromLTRB(16, 16, 16, 8),
                    children: [
                      for (final m in chat.messages) _Bubble(message: m),
                      if (chat.busy) const _Thinking(),
                    ],
                  ),
        ),
        _InputBar(
          controller: _controller,
          busy: chat.busy,
          onSend: () => _send(),
        ),
      ],
    );
  }
}

class _Welcome extends StatelessWidget {
  const _Welcome({required this.hasReceipts, required this.onPick});

  final bool hasReceipts;
  final ValueChanged<String> onPick;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final text = Theme.of(context).textTheme;
    return ListView(
      padding: const EdgeInsets.fromLTRB(24, 40, 24, 16),
      children: [
        Center(
          child: CircleAvatar(
            radius: 32,
            backgroundColor: colors.primaryContainer,
            child: Icon(
              Icons.auto_awesome,
              size: 32,
              color: colors.onPrimaryContainer,
            ),
          ),
        ),
        const SizedBox(height: 16),
        Text(
          'Fişlerine soru sor',
          textAlign: TextAlign.center,
          style: text.titleLarge?.copyWith(fontWeight: FontWeight.w600),
        ),
        const SizedBox(height: 8),
        Text(
          hasReceipts
              ? 'Harcamaların hakkında merak ettiğini yaz; asistan '
                  'fişlerine bakarak yanıtlasın.'
              : 'Henüz fişin yok. Fiş ekledikten sonra harcamaların '
                  'hakkında soru sorabilirsin.',
          textAlign: TextAlign.center,
          style: text.bodyMedium?.copyWith(color: colors.onSurfaceVariant),
        ),
        const SizedBox(height: 24),
        if (hasReceipts)
          Wrap(
            alignment: WrapAlignment.center,
            spacing: 8,
            runSpacing: 8,
            children: [
              for (final s in assistantSuggestions)
                ActionChip(label: Text(s), onPressed: () => onPick(s)),
            ],
          ),
        const SizedBox(height: 24),
        Text(
          'Yanıtlar yalnızca fişlerine dayanır. AI hata yapabilir; '
          'önemli rakamları Aylık Rapor’dan kontrol et.',
          textAlign: TextAlign.center,
          style: text.bodySmall?.copyWith(color: colors.onSurfaceVariant),
        ),
      ],
    );
  }
}

class _Bubble extends StatelessWidget {
  const _Bubble({required this.message});

  final ChatMessage message;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final user = message.fromUser;
    final background =
        user
            ? colors.primary
            : message.isError
            ? colors.errorContainer
            : colors.surfaceContainerHigh;
    final foreground =
        user
            ? colors.onPrimary
            : message.isError
            ? colors.onErrorContainer
            : colors.onSurface;
    const radius = Radius.circular(18);

    return Align(
      alignment: user ? Alignment.centerRight : Alignment.centerLeft,
      child: Container(
        constraints: BoxConstraints(
          maxWidth: MediaQuery.sizeOf(context).width * 0.8,
        ),
        margin: const EdgeInsets.only(bottom: 10),
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
        decoration: BoxDecoration(
          color: background,
          borderRadius: BorderRadius.only(
            topLeft: radius,
            topRight: radius,
            bottomLeft: user ? radius : const Radius.circular(4),
            bottomRight: user ? const Radius.circular(4) : radius,
          ),
        ),
        child: SelectableText(
          message.text,
          style: TextStyle(color: foreground, fontSize: 15, height: 1.35),
        ),
      ),
    );
  }
}

class _Thinking extends StatelessWidget {
  const _Thinking();

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return Align(
      alignment: Alignment.centerLeft,
      child: Container(
        margin: const EdgeInsets.only(bottom: 10),
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
        decoration: BoxDecoration(
          color: colors.surfaceContainerHigh,
          borderRadius: BorderRadius.circular(18),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            SizedBox(
              width: 14,
              height: 14,
              child: CircularProgressIndicator(
                strokeWidth: 2,
                color: colors.primary,
              ),
            ),
            const SizedBox(width: 10),
            Text(
              'Fişlerine bakıyor...',
              style: TextStyle(color: colors.onSurfaceVariant),
            ),
          ],
        ),
      ),
    );
  }
}

class _InputBar extends StatelessWidget {
  const _InputBar({
    required this.controller,
    required this.busy,
    required this.onSend,
  });

  final TextEditingController controller;
  final bool busy;
  final VoidCallback onSend;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return SafeArea(
      top: false,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(12, 4, 8, 8),
        child: Row(
          children: [
            Expanded(
              child: TextField(
                controller: controller,
                minLines: 1,
                maxLines: 4,
                maxLength: 300,
                // Çok satırlı görünse de Enter yeni satır değil "gönder" olsun
                keyboardType: TextInputType.text,
                textCapitalization: TextCapitalization.sentences,
                textInputAction: TextInputAction.send,
                onSubmitted: (_) => onSend(),
                decoration: InputDecoration(
                  hintText: 'Harcamaların hakkında sor...',
                  counterText: '',
                  filled: true,
                  fillColor: colors.surfaceContainerHighest,
                  contentPadding: const EdgeInsets.symmetric(
                    horizontal: 16,
                    vertical: 12,
                  ),
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(24),
                    borderSide: BorderSide.none,
                  ),
                ),
              ),
            ),
            const SizedBox(width: 4),
            IconButton.filled(
              tooltip: 'Gönder',
              onPressed: busy ? null : onSend,
              icon: const Icon(Icons.arrow_upward),
            ),
          ],
        ),
      ),
    );
  }
}
