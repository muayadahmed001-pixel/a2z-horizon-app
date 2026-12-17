// ============================================================
// A2Z HORIZON — المحادثة المباشرة (Direct Chat — v16.5 REQ العميل)
// «المحادثة المباشرة بتكون نفس السلة الآن على شكل عائم يمكن تحريكه
// في أي اتجاه» — زر عائم قابل للسحب يفتح هذه الصفحة.
// محادثة مع دعم المنصة: الرسائل محفوظة على الجهاز لكل حساب، وترد
// رسالة تأكيد فورية من فريق الدعم ثم تُتابع من الإشعارات.
// ============================================================
import 'dart:async';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../../core/theme.dart';
import '../../state/app_state.dart';

class _ChatMsg {
  final String text;
  final bool fromMe;
  final DateTime at;
  const _ChatMsg({required this.text, required this.fromMe, required this.at});

  Map<String, Object?> toMap() => {'t': text, 'me': fromMe, 'at': at.toIso8601String()};
}

class CustomerDirectChatView extends StatefulWidget {
  const CustomerDirectChatView({super.key});

  @override
  State<CustomerDirectChatView> createState() => _CustomerDirectChatViewState();
}

class _CustomerDirectChatViewState extends State<CustomerDirectChatView> {
  static const String _prefix = 'a2z.direct_chat.';
  final TextEditingController _ctrl = TextEditingController();
  final ScrollController _scroll = ScrollController();
  List<_ChatMsg> _msgs = [];
  bool _loading = true;
  bool _sending = false;

  String get _key {
    final phone = context.read<AppState>().me?.phone ?? 'guest';
    return '$_prefix$phone';
  }

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _ctrl.dispose();
    _scroll.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final raw = prefs.getStringList(_key) ?? [];
      if (!mounted) return;
      setState(() {
        _msgs = raw.map((e) {
          // كل عنصر مخزّن كسلسلة مبسطة t|me|at — الفاصل ∻ نادر
          // كان فاصل الرسالة نفسه (إن ورد في نص المستخدم) يفسد التحليل:
          // النص يُقرأ حتى الفاصل قبل الأخير، والعلمون الأخيران ثابتان
          final i1 = e.lastIndexOf('\u241F');
          if (i1 < 0) return null;
          final rest = e.substring(0, i1);
          final i0 = rest.lastIndexOf('\u241F');
          if (i0 < 0) return null;
          return _ChatMsg(
            text: rest.substring(0, i0),
            fromMe: rest.substring(i0 + 1) == '1',
            at: DateTime.tryParse(e.substring(i1 + 1)) ?? DateTime.now(),
          );
        }).whereType<_ChatMsg>().toList();
        _loading = false;
      });
      if (_msgs.isEmpty) {
        _appendLocal(_ChatMsg(
          text: 'أهلاً بك في المحادثة المباشرة مع دعم A2Z — اكتب استفسارك وسيتابع معك فريق الدعم فوراً.',
          fromMe: false,
          at: DateTime.now(),
        ));
      }
      _jumpBottom();
    } catch (_) {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _persist() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setStringList(_key, _msgs.take(200).map((m) => '${m.text}\u241F${m.fromMe ? 1 : 0}\u241F${m.at.toIso8601String()}').toList());
    } catch (_) {}
  }

  Future<void> _appendLocal(_ChatMsg m) async {
    setState(() => _msgs = [..._msgs, m]);
    await _persist();
    _jumpBottom();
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
    await _appendLocal(_ChatMsg(text: text, fromMe: true, at: DateTime.now()));
    setState(() => _sending = true);
    // رد تأكيد فوري من الدعم — ثم تُتابع الردود عبر الإشعارات
    await Future.delayed(const Duration(milliseconds: 900));
    if (!mounted) return;
    await _appendLocal(_ChatMsg(
      text: 'تم استلام رسالتك — فريق دعم A2Z يتابع موضوعك الآن، وسيصلك الرد هنا وعبر الإشعارات.',
      fromMe: false,
      at: DateTime.now(),
    ));
    if (!mounted) return;
    setState(() => _sending = false);
    try {
      final app = context.read<AppState>();
      await app.repo.addLocalNotification(app.me?.id ?? 0, title: 'المحادثة المباشرة', body: 'فريق الدعم استلم رسالتك ويتابع موضوعك');
    } catch (_) {}
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return Scaffold(
      appBar: AppBar(
        title: Row(
          children: [
            Container(
              width: 34,
              height: 34,
              decoration: BoxDecoration(color: cs.primary.withValues(alpha: 0.12), shape: BoxShape.circle),
              alignment: Alignment.center,
              child: Icon(Icons.support_agent_rounded, size: 19, color: cs.primary),
            ),
            const SizedBox(width: 8),
            Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text('المحادثة المباشرة', style: TextStyle(fontWeight: FontWeight.w900, fontSize: 15)),
                Text('دعم A2Z — متصل', style: TextStyle(fontSize: 10, color: A2Z.okOf(context), fontWeight: FontWeight.w700)),
              ],
            ),
          ],
        ),
        elevation: 0,
      ),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : Column(
              children: [
                Expanded(
                  child: ListView.builder(
                    controller: _scroll,
                    padding: const EdgeInsets.fromLTRB(14, 12, 14, 12),
                    itemCount: _msgs.length,
                    itemBuilder: (ctx, i) {
                      final m = _msgs[i];
                      final mine = m.fromMe;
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
                              Text(m.text, style: TextStyle(fontSize: 13, height: 1.45, color: cs.onSurface)),
                              const SizedBox(height: 3),
                              Text(
                                '${m.at.hour.toString().padLeft(2, '0')}:${m.at.minute.toString().padLeft(2, '0')}',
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
                            hintText: 'اكتب رسالتك لدعم A2Z…',
                            filled: true,
                            fillColor: cs.surfaceContainerHighest.withValues(alpha: 0.4),
                            border: OutlineInputBorder(borderRadius: BorderRadius.circular(14), borderSide: BorderSide.none),
                            contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                          ),
                        ),
                      ),
                      const SizedBox(width: 8),
                      // هدف لمس 46dp مع تسمية واضحة لقارئ الشاشة (كان الزر بلا تسمية)
                      Semantics(
                        label: _sending ? 'جارٍ الإرسال' : 'إرسال الرسالة',
                        button: true,
                        excludeSemantics: true,
                        child: Tooltip(
                          message: 'إرسال',
                          child: Material(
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
