// ============================================================
// A2Z HORIZON — سجل الدردشة المحفوظ لطلب العميل (REQ صاحب التطبيق 30/11)
// «كل طلب يُحفظ بسجل دردشة بدل الملاحظة»
//   showAgentRequestChatSheet: فقاعات الرسائل — رسائلك أنت عندما يكون
//   المُرسِل هو حساب الوكيل في الطلب، وما عداها من العميل — مع حقل إرسال
//   → sendAgentRequestMessage، ثم إعادة جلب الطلبات عبر callback البطاقة الأم
// ============================================================
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';

import '../../core/format.dart';
import '../../core/theme.dart';
import '../../state/app_state.dart';
import '../common/premium.dart';
import '../common/sheets.dart';
import '../common/widgets.dart';

/// رسالة ودّية: الرسائل الخام الخادمية (ALL_CAPS) تُستبدل بنص مفهوم
String _friendly(String? raw, String fallback) {
  final m = (raw ?? '').trim();
  if (m.isEmpty) return fallback;
  if (m.contains('_') && RegExp(r'^[A-Z0-9_:\- ]+$').hasMatch(m)) return fallback;
  return m;
}

String _reqTypeLabel(String? t) => t == 'REFUND' ? 'طلب استرداد الرصيد' : 'طلب تغذية';

void showAgentRequestChatSheet(BuildContext context, Map<String, dynamic> request, {VoidCallback? onSent}) {
  A2ZBottomSheet.show(
    context: context,
    title: 'سجل الدردشة المحفوظ',
    subtitle: 'بديل الملاحظة — كل رسالة محفوظة',
    titleIcon: Icons.forum_rounded,
    builder: (_) => _AgentRequestChatSheet(request: request, onSent: onSent),
  );
}

class _AgentRequestChatSheet extends StatefulWidget {
  final Map<String, dynamic> request;
  final VoidCallback? onSent;
  const _AgentRequestChatSheet({required this.request, this.onSent});

  @override
  State<_AgentRequestChatSheet> createState() => _AgentRequestChatSheetState();
}

class _AgentRequestChatSheetState extends State<_AgentRequestChatSheet> {
  final _inputCtrl = TextEditingController();
  final _scrollCtrl = ScrollController();
  bool _sending = false;
  late List<Map<String, dynamic>> _msgs;

  int? get _agentUserId => int.tryParse('${widget.request['agentUserId']}');

  String get _customerName =>
      (widget.request['customerName'] ?? widget.request['customer']?['fullName'] ?? 'العميل').toString();

  /// رسالتي أنت = المُرسِل هو حساب الوكيل في الطلب (أو أنا المسجَّل في الجهاز)
  bool _isMine(Map<String, dynamic> m) {
    final sender = int.tryParse('${m['senderUserId'] ?? ''}');
    if (sender == null) return false;
    final me = context.read<AppState>().me?.id;
    if (me != null && sender == me) return true;
    final agentId = _agentUserId;
    return agentId != null && sender == agentId;
  }

  @override
  void initState() {
    super.initState();
    _msgs = ((widget.request['messages'] as List?) ?? const [])
        .map((e) => Map<String, dynamic>.from(e as Map))
        .toList()
      ..sort((a, b) => (a['createdAt'] ?? '').toString().compareTo((b['createdAt'] ?? '').toString()));
    WidgetsBinding.instance.addPostFrameCallback((_) => _scrollToBottom(animated: false));
  }

  @override
  void dispose() {
    _inputCtrl.dispose();
    _scrollCtrl.dispose();
    super.dispose();
  }

  void _scrollToBottom({required bool animated}) {
    if (!_scrollCtrl.hasClients) return;
    final to = _scrollCtrl.position.maxScrollExtent;
    if (animated) {
      _scrollCtrl.animateTo(to, duration: const Duration(milliseconds: 260), curve: Curves.easeOut);
    } else {
      _scrollCtrl.jumpTo(to);
    }
  }

  Future<void> _send() async {
    final text = _inputCtrl.text.trim();
    if (text.isEmpty || _sending) return;
    FocusScope.of(context).unfocus();
    setState(() => _sending = true);
    final app = context.read<AppState>();
    final r = await app.sendAgentRequestMessage('${widget.request['id']}', text);
    if (!mounted) return;
    if (!r.ok) {
      setState(() => _sending = false);
      toast(context, _friendly(r.message, 'تعذر إرسال الرسالة — تحقق من الاتصال'), error: true);
      return;
    }
    final serverMsg = r.data['message'];
    setState(() {
      _sending = false;
      _msgs.add(
        serverMsg is Map
            ? Map<String, dynamic>.from(serverMsg)
            : <String, dynamic>{
                'senderUserId': _agentUserId ?? app.me?.id,
                'body': text,
                'createdAt': DateTime.now().toIso8601String(),
              },
      );
      _inputCtrl.clear();
    });
    HapticFeedback.lightImpact();
    widget.onSent?.call();
    _scrollToBottom(animated: true);
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    // final isDark = Theme.of(context).brightness == Brightness.dark;
    final rq = widget.request;
    final mq = MediaQuery.of(context);
    final listHeight = math.min(360.0, mq.size.height * 0.45);
    final mismatch = rq['nameMatchOk'] == false;
    // final badColor = isDark ? const Color(0xFFF87171) : A2Z.destructiveOf(context);
    final meta = '${_reqTypeLabel(rq['type']?.toString())} ${rq['requestNumber'] ?? ''} • ${rq['amount'] ?? ''} ${rq['currency'] ?? ''}'
        .replaceAll(RegExp(r'\s+'), ' ')
        .trim();

    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        // سياق الطلب
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
          decoration: BoxDecoration(
            color: A2Z.softBgOf(context),
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: cs.outline.withValues(alpha: 0.5)),
          ),
          child: Row(
            children: [
              Icon(Icons.receipt_long_rounded, size: 16, color: cs.primary),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  '$meta • العميل: $_customerName',
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.w800, color: cs.onSurface, height: 1.45),
                ),
              ),
            ],
          ),
        ),
        if (mismatch) ...[
          const SizedBox(height: 8),
          const PremiumAlert(
            type: PremiumAlertType.danger,
            title: 'تحذير مطابقة الاسم',
            message: 'اسم المُحوِّل في السند لا يطابق اسم العميل — لا تعتمد قبل التأكد عبر هذه الدردشة.',
          ),
        ],
        const SizedBox(height: 10),

        // الفقاعات
        Container(
          height: listHeight,
          clipBehavior: Clip.antiAlias,
          decoration: BoxDecoration(
            color: A2Z.softBgOf(context),
            borderRadius: BorderRadius.circular(14),
            border: Border.all(color: cs.outline.withValues(alpha: 0.5)),
          ),
          child: _msgs.isEmpty
              ? Center(
                  child: Padding(
                    padding: const EdgeInsets.all(16),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(Icons.chat_bubble_outline_rounded, size: 30, color: cs.onSurfaceVariant),
                        const SizedBox(height: 8),
                        Text(
                          'لا رسائل بعد — أول رسالة تفتح السجل المحفوظ بينك وبين العميل',
                          textAlign: TextAlign.center,
                          style: TextStyle(fontSize: 11, color: cs.onSurfaceVariant, height: 1.5),
                        ),
                      ],
                    ),
                  ),
                )
              : ListView.separated(
                  controller: _scrollCtrl,
                  padding: const EdgeInsets.all(10),
                  itemCount: _msgs.length,
                  separatorBuilder: (_, _) => const SizedBox(height: 6),
                  itemBuilder: (ctx, i) {
                    final m = _msgs[i];
                    final mine = _isMine(m);
                    return _ChatBubble(
                      mine: mine,
                      sender: mine ? 'أنت' : _customerName,
                      body: (m['body'] ?? '').toString(),
                      time: Dates.fmtTime((m['createdAt'] ?? '').toString()),
                    );
                  },
                ),
        ),
        const SizedBox(height: 10),

        // الإدخال
        Row(
          crossAxisAlignment: CrossAxisAlignment.end,
          children: [
            Expanded(
              child: TextField(
                controller: _inputCtrl,
                minLines: 1,
                maxLines: 3,
                textCapitalization: TextCapitalization.sentences,
                decoration: InputDecoration(
                  hintText: 'اكتب رسالة محفوظة للعميل…',
                  prefixIcon: const Icon(Icons.edit_note_rounded, size: 20),
                  filled: true,
                  fillColor: A2Z.softBgOf(context),
                  border: OutlineInputBorder(borderRadius: BorderRadius.circular(14)),
                  contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                ),
                onSubmitted: (_) => _send(),
              ),
            ),
            const SizedBox(width: 8),
            _SendButton(
              busy: _sending,
              onPressed: _sending ? null : _send,
            ),
          ],
        ),
        const SizedBox(height: 6),
        Text(
          'كل رسالة هنا تُحفظ في سجل الطلب وتحل محل الملاحظة — والإدارة ترى السجل كاملاً',
          textAlign: TextAlign.center,
          style: TextStyle(fontSize: 10, color: cs.onSurfaceVariant, height: 1.5),
        ),
      ],
    );
  }
}

/// زر إرسال دائري متدرج
class _SendButton extends StatelessWidget {
  final bool busy;
  final VoidCallback? onPressed;
  const _SendButton({required this.busy, this.onPressed});

  @override
  Widget build(BuildContext context) {
    // final cs = Theme.of(context).colorScheme;
    final enabled = onPressed != null && !busy;
    return Semantics(
      button: true,
      enabled: enabled,
      label: 'إرسال',
      child: Opacity(
        opacity: enabled ? 1 : 0.55,
        child: Container(
          width: 46,
          height: 46,
          decoration: BoxDecoration(
            gradient: const LinearGradient(
              colors: [A2Z.gradA, A2Z.gradB],
              begin: Alignment.topRight,
              end: Alignment.bottomLeft,
            ),
            shape: BoxShape.circle,
            boxShadow: [BoxShadow(color: A2Z.gradB.withValues(alpha: 0.35), blurRadius: 10, offset: const Offset(0, 4))],
          ),
          child: Material(
            color: Colors.transparent,
            shape: const CircleBorder(),
            child: InkWell(
              customBorder: const CircleBorder(),
              onTap: busy ? null : onPressed,
              child: Center(
                child: busy
                    ? const SizedBox(
                        width: 18,
                        height: 18,
                        child: CircularProgressIndicator(strokeWidth: 2.2, color: Colors.white),
                      )
                    : const Icon(Icons.send_rounded, color: Colors.white, size: 20, textDirection: TextDirection.ltr),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// فقاعة رسالة — رسائلك (متدرجة) على الطرف المقابل لرسائل العميل
class _ChatBubble extends StatelessWidget {
  final bool mine;
  final String sender;
  final String body;
  final String time;
  const _ChatBubble({required this.mine, required this.sender, required this.body, required this.time});

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final fg = mine ? Colors.white : cs.onSurface;
    final sub = mine ? Colors.white.withValues(alpha: 0.75) : cs.onSurfaceVariant;
    return Align(
      alignment: mine ? AlignmentDirectional.centerEnd : AlignmentDirectional.centerStart,
      child: Container(
        constraints: BoxConstraints(maxWidth: MediaQuery.sizeOf(context).width * 0.78),
        margin: const EdgeInsets.symmetric(horizontal: 2),
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
        decoration: BoxDecoration(
          gradient: mine
              ? const LinearGradient(
                  colors: [A2Z.gradA, A2Z.gradB],
                  begin: Alignment.topRight,
                  end: Alignment.bottomLeft,
                )
              : null,
          color: mine ? null : (isDark ? A2Z.nightCard2 : cs.surface),
          borderRadius: BorderRadiusDirectional.only(
            topStart: const Radius.circular(16),
            topEnd: const Radius.circular(16),
            bottomStart: Radius.circular(mine ? 4 : 16),
            bottomEnd: Radius.circular(mine ? 16 : 4),
          ),
          border: mine ? null : Border.all(color: cs.outline.withValues(alpha: 0.5)),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(sender, style: TextStyle(fontSize: 9.5, fontWeight: FontWeight.w900, color: sub)),
            const SizedBox(height: 3),
            Text(body, style: TextStyle(fontSize: 12.5, color: fg, height: 1.5)),
            const SizedBox(height: 3),
            Align(
              alignment: AlignmentDirectional.centerEnd,
              child: Text(time, textDirection: TextDirection.ltr, style: TextStyle(fontSize: 9, color: sub)),
            ),
          ],
        ),
      ),
    );
  }
}
