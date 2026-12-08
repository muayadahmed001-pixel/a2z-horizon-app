// ============================================================
// A2Z HORIZON — دردشة المتجر (REQ العميل 2/12)
// «المراسلات تكون موجودة هنا — موجودة في شاشة التسوق الثانية برضه»
// + «علامة الدردشة والدردشات تكون محفوظة لمدة معينة مثلاً أسبوع
// أو نربطه بحد معين مثلاً حجم مساحة معينة»
// الرسائل تُخزن في قاعدة الجهاز (chat_messages) وتنتهي تلقائياً
// بعد مدة الاحتفاظ (7 أيام افتراضياً) أو بحد عدد الرسائل (200).
// ============================================================
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../../core/theme.dart';
import '../../data/engine_finance.dart';
import '../../data/models.dart';
import '../../state/app_state.dart';
import '../common/widgets.dart';

class StoreChatPage extends StatefulWidget {
  final int storeId;
  final String storeName;
  final int? storeOwnerId; // صاحب المتجر — يستقبل رسالتك

  const StoreChatPage({super.key, required this.storeId, required this.storeName, this.storeOwnerId});

  @override
  State<StoreChatPage> createState() => _StoreChatPageState();
}

class _StoreChatPageState extends State<StoreChatPage> {
  final TextEditingController _ctrl = TextEditingController();
  final ScrollController _scroll = ScrollController();
  List<ChatMessage> _msgs = [];
  bool _loading = true;
  bool _sending = false;
  String? _threadKey;
  int? _peerId;

  @override
  void initState() {
    super.initState();
    _init();
  }

  Future<void> _init() async {
    final app = context.read<AppState>();
    // مستلم الرسالة: صاحب المتجر — والدردشة مع الناس تعمل بنفس الخيط
    int? peer = widget.storeOwnerId;
    if (peer != null && peer == app.me?.id) {
      // لا تُراسل نفسك إن كنت أنت صاحب المتجر — رسالة للنظام تُخزن محلياً فقط
      peer = null;
    }
    _peerId = peer;
    _threadKey = peer != null
        ? FinanceEngine.threadKeyUsers(app.me!.id, peer)
        : FinanceEngine.threadKeyStore(app.me!.id, widget.storeId);
    await _load();
  }

  Future<void> _load() async {
    try {
      final app = context.read<AppState>();
      final msgs = await app.fin.chatThread(_threadKey!, meId: app.me?.id);
      if (!mounted) return;
      setState(() {
        _msgs = msgs;
        _loading = false;
      });
      _jumpBottom();
    } catch (_) {
      if (mounted) setState(() => _loading = false);
    }
  }

  void _jumpBottom() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (_scroll.hasClients) {
        _scroll.animateTo(_scroll.position.maxScrollExtent, duration: const Duration(milliseconds: 250), curve: Curves.easeOut);
      }
    });
  }

  Future<void> _send() async {
    final text = _ctrl.text.trim();
    if (text.isEmpty || _sending) return;
    _ctrl.clear();
    FocusScope.of(context).unfocus();
    setState(() => _sending = true);
    final app = context.read<AppState>();
    final r = await app.fin.chatSend(
      fromUserId: app.me!.id,
      toUserId: _peerId,
      storeId: _peerId == null ? widget.storeId : null,
      body: text,
    );
    if (!mounted) return;
    setState(() => _sending = false);
    if (!r.ok) {
      toast(context, r.message, error: true);
      return;
    }
    await _load();
  }

  @override
  void dispose() {
    _ctrl.dispose();
    _scroll.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final me = context.read<AppState>().me;
    return Scaffold(
      appBar: AppBar(
        title: Row(
          children: [
            Container(
              width: 34,
              height: 34,
              decoration: BoxDecoration(color: cs.primary.withValues(alpha: 0.12), shape: BoxShape.circle),
              alignment: Alignment.center,
              child: const Icon(Icons.storefront_rounded, size: 18, color: A2Z.primary),
            ),
            const SizedBox(width: 8),
            Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(widget.storeName, style: const TextStyle(fontWeight: FontWeight.w900, fontSize: 15)),
                Text('دردشة محفوظة أسبوعاً • ${_msgs.length} رسالة', style: TextStyle(fontSize: 10, color: A2Z.ink3Of(context), fontWeight: FontWeight.w700)),
              ],
            ),
          ],
        ),
        elevation: 0,
        actions: [
          IconButton(
            tooltip: 'تحديث',
            icon: const Icon(Icons.refresh_rounded, size: 20),
            onPressed: _load,
          ),
        ],
      ),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : Column(
              children: [
                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 7),
                  color: cs.primary.withValues(alpha: 0.06),
                  child: Text(
                    'الدردشات محفوظة لمدة أسبوع ثم تُحذف تلقائياً (أو عند بلوغ 200 رسالة)',
                    textAlign: TextAlign.center,
                    style: TextStyle(fontSize: 10, fontWeight: FontWeight.w800, color: cs.onSurfaceVariant),
                  ),
                ),
                Expanded(
                  child: _msgs.isEmpty
                      ? Center(
                          child: Column(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Icon(Icons.chat_bubble_outline_rounded, size: 44, color: A2Z.ink3Of(context)),
                              const SizedBox(height: 10),
                              Text('ابدأ المحادثة مع ${widget.storeName}', style: TextStyle(fontSize: 12.5, color: A2Z.ink3Of(context))),
                              const SizedBox(height: 4),
                              Text('اسأل عن المنتجات والتوصيل وكل ما يخص طلبك', style: TextStyle(fontSize: 10.5, color: A2Z.ink3Of(context))),
                            ],
                          ),
                        )
                      : ListView.builder(
                          controller: _scroll,
                          padding: const EdgeInsets.fromLTRB(14, 12, 14, 12),
                          itemCount: _msgs.length,
                          itemBuilder: (ctx, i) {
                            final m = _msgs[i];
                            final mine = m.fromUserId == me?.id;
                            final at = DateTime.tryParse(m.createdAt) ?? DateTime.now();
                            return Align(
                              alignment: mine ? Alignment.centerLeft : Alignment.centerRight,
                              child: Container(
                                margin: const EdgeInsets.only(bottom: 8),
                                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
                                constraints: BoxConstraints(maxWidth: MediaQuery.of(context).size.width * 0.78),
                                decoration: BoxDecoration(
                                  color: mine ? cs.primary.withValues(alpha: 0.12) : cs.surface,
                                  borderRadius: BorderRadius.only(
                                    topLeft: const Radius.circular(14),
                                    topRight: const Radius.circular(14),
                                    bottomLeft: Radius.circular(mine ? 4 : 14),
                                    bottomRight: Radius.circular(mine ? 14 : 4),
                                  ),
                                  border: Border.all(color: cs.outline.withValues(alpha: 0.4)),
                                ),
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(m.body, style: TextStyle(fontSize: 13, height: 1.45, color: cs.onSurface)),
                                    const SizedBox(height: 3),
                                    Text(
                                      '${at.hour.toString().padLeft(2, '0')}:${at.minute.toString().padLeft(2, '0')}',
                                      style: TextStyle(fontSize: 9, color: cs.onSurfaceVariant),
                                    ),
                                  ],
                                ),
                              ),
                            );
                          },
                        ),
                ),
                Container(
                  padding: EdgeInsets.fromLTRB(12, 8, 12, 8 + MediaQuery.paddingOf(context).bottom),
                  decoration: BoxDecoration(
                    color: cs.surface,
                    border: Border(top: BorderSide(color: cs.outline.withValues(alpha: 0.3))),
                  ),
                  child: Row(
                    children: [
                      Expanded(
                        child: TextField(
                          controller: _ctrl,
                          minLines: 1,
                          maxLines: 4,
                          textInputAction: TextInputAction.send,
                          onSubmitted: (_) => _send(),
                          decoration: InputDecoration(
                            hintText: 'اكتب رسالتك إلى ${widget.storeName}…',
                            filled: true,
                            fillColor: cs.surfaceContainerHighest.withValues(alpha: 0.4),
                            border: OutlineInputBorder(borderRadius: BorderRadius.circular(14), borderSide: BorderSide.none),
                            contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                          ),
                        ),
                      ),
                      const SizedBox(width: 8),
                      Material(
                        color: cs.primary,
                        borderRadius: BorderRadius.circular(14),
                        child: InkWell(
                          borderRadius: BorderRadius.circular(14),
                          onTap: _sending ? null : _send,
                          child: Container(
                            width: 46,
                            height: 46,
                            alignment: Alignment.center,
                            child: _sending
                                ? const SizedBox(width: 20, height: 20, child: CircularProgressIndicator(strokeWidth: 2.4, color: Colors.white))
                                : const Icon(Icons.send_rounded, color: Colors.white, size: 21),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
    );
  }
}
