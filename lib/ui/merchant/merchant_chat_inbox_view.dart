// ============================================================
// A2Z HORIZON — صندوق وارد دردشات الزبائن للتاجر والفريق (v16.18)
// «الرد يكون من التاجر أو الكاشير أو مندوب التوصيل أو مدير الفرع أو
// المشرف — بحسب الصلاحيات التي يحددها المالك ومن مسموح له بالرد»
// • قائمة الخيوط مع غير المقروء وآخر رسالة واسم الزبون.
// • صف الرد محمي بصلاحية canReplyChat (المالك يرد دائماً) — تُضبط من
//   شاشة الفريق لدى المالك.
// • الرسائل نص وصور وصوت — مخزنة في chat_messages (تنظيف تلقائي).
// ============================================================
import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:audioplayers/audioplayers.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart' show Clipboard, ClipboardData;
import 'package:path_provider/path_provider.dart';
import 'package:provider/provider.dart';
import 'package:record/record.dart';

import '../../core/format.dart' show Money;
import '../../core/theme.dart';
import '../../data/models.dart';
import '../../state/app_state.dart';
import '../common/image_pick_sheet.dart';
import '../common/widgets.dart';
import '../customer/store_chat_page.dart' show kChatRoleLabels;

class MerchantChatInboxView extends StatefulWidget {
  final int storeId;
  final String storeName;
  final VoidCallback? onOpenInquiries; // فتح الاستفسارات من بوابة التاجر

  const MerchantChatInboxView({super.key, required this.storeId, required this.storeName, this.onOpenInquiries});

  @override
  State<MerchantChatInboxView> createState() => _MerchantChatInboxViewState();
}

class _MerchantChatInboxViewState extends State<MerchantChatInboxView> {
  List<Map<String, Object?>> _threads = [];
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final app = context.read<AppState>();
    try {
      final t = await app.fin.chatStoreThreads(widget.storeId, app.me?.id ?? 0);
      if (!mounted) return;
      setState(() {
        _threads = t;
        _loading = false;
      });
    } catch (_) {
      if (mounted) setState(() => _loading = false);
    }
  }

  String _timeLabel(String iso) {
    final at = DateTime.tryParse(iso);
    if (at == null) return '';
    final now = DateTime.now();
    if (at.day == now.day && at.month == now.month) {
      return '${at.hour.toString().padLeft(2, '0')}:${at.minute.toString().padLeft(2, '0')}';
    }
    return '${at.day}/${at.month}';
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return Scaffold(
      appBar: AppBar(
        title: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text('دردشات الزبائن', style: TextStyle(fontWeight: FontWeight.w900, fontSize: 16)),
            Text(widget.storeName, style: TextStyle(fontSize: 10.5, color: cs.onSurfaceVariant, fontWeight: FontWeight.w700)),
          ],
        ),
        actions: [
          if (widget.onOpenInquiries != null)
            TextButton.icon(
              onPressed: widget.onOpenInquiries,
              icon: const Icon(Icons.help_outline_rounded, size: 18),
              label: const Text('الاستفسارات', style: TextStyle(fontWeight: FontWeight.w900, fontSize: 12)),
            ),
          IconButton(tooltip: 'تحديث الدردشات', icon: const Icon(Icons.refresh_rounded, size: 20), onPressed: _load),
        ],
      ),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : _threads.isEmpty
              ? Center(
                  child: Padding(
                    padding: const EdgeInsets.all(32),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(Icons.forum_outlined, size: 46, color: cs.onSurfaceVariant),
                        const SizedBox(height: 12),
                        Text('لا توجد دردشات بعد', style: TextStyle(fontWeight: FontWeight.w900, fontSize: 14, color: cs.onSurface)),
                        const SizedBox(height: 6),
                        Text(
                          'عندما يراسلك زبون من صفحة متجرك ستظهر محادثته هنا — ويصل ردّه لمن تسمح له بالرد من فريقك',
                          textAlign: TextAlign.center,
                          style: TextStyle(fontSize: 11.5, height: 1.6, color: cs.onSurfaceVariant),
                        ),
                      ],
                    ),
                  ),
                )
              : RefreshIndicator(
                  onRefresh: _load,
                  color: A2Z.primary,
                  child: ListView(
                    padding: const EdgeInsets.fromLTRB(12, 10, 12, 20),
                    children: [
                      for (final t in _threads)
                        Container(
                          margin: const EdgeInsets.only(bottom: 10),
                          decoration: BoxDecoration(
                            color: cs.surface,
                            borderRadius: BorderRadius.circular(14),
                            border: Border.all(color: cs.outline.withValues(alpha: 0.4)),
                          ),
                          child: ListTile(
                            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                            leading: CircleAvatar(
                              backgroundColor: A2Z.primary.withValues(alpha: 0.1),
                              child: Text(
                                ((t['customerName'] ?? 'ز') as String).characters.first.toUpperCase(),
                                style: const TextStyle(fontWeight: FontWeight.w900, color: A2Z.primary),
                              ),
                            ),
                            title: Text(
                              (t['customerName'] ?? 'زبون') as String,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(fontWeight: FontWeight.w900, fontSize: 13.5, color: cs.onSurface),
                            ),
                            subtitle: Text(
                              '${(t['lastBody'] ?? '') as String} • ${_timeLabel((t['lastAt'] ?? '') as String)}',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(fontSize: 11.5, color: cs.onSurfaceVariant),
                            ),
                            trailing: ((t['unread'] ?? 0) as int) > 0
                                ? Container(
                                    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                                    decoration: BoxDecoration(color: A2Z.primary, borderRadius: BorderRadius.circular(12)),
                                    child: Text(
                                      '${t['unread']}',
                                      style: const TextStyle(color: Colors.white, fontSize: 11, fontWeight: FontWeight.w900),
                                    ),
                                )
                                : Icon(Icons.chevron_left_rounded, color: cs.onSurfaceVariant),
                            onTap: () async {
                              await Navigator.push(
                                context,
                                MaterialPageRoute(
                                  builder: (_) => MerchantChatThreadPage(
                                    threadKey: (t['threadKey'] ?? '') as String,
                                    customerId: (t['customerId'] ?? 0) as int,
                                    customerName: (t['customerName'] ?? 'زبون') as String,
                                    storeId: widget.storeId,
                                    storeName: widget.storeName,
                                  ),
                                ),
                              );
                              _load();
                            },
                          ),
                        ),
                    ],
                  ),
                ),
    );
  }
}

// ============================================================
// صفحة محادثة واحدة من جهة المتجر — رد بصلاحية من المالك
// ============================================================
class MerchantChatThreadPage extends StatefulWidget {
  final String threadKey; // u{customer}:s{store}
  final int customerId;
  final String customerName;
  final int storeId;
  final String storeName;

  const MerchantChatThreadPage({
    super.key,
    required this.threadKey,
    required this.customerId,
    required this.customerName,
    required this.storeId,
    required this.storeName,
  });

  @override
  State<MerchantChatThreadPage> createState() => _MerchantChatThreadPageState();
}

class _MerchantChatThreadPageState extends State<MerchantChatThreadPage> {
  final TextEditingController _ctrl = TextEditingController();
  final ScrollController _scroll = ScrollController();
  List<ChatMessage> _msgs = [];
  bool _loading = true;
  bool _sending = false;
  bool _canReply = false;
  String _myRole = 'MERCHANT';
  Timer? _autoRefresh;

  final AudioRecorder _recorder = AudioRecorder();
  bool _recording = false;
  int _recSeconds = 0;
  Timer? _recTimer;

  AudioPlayer? _player;
  String? _playingId;

  @override
  void initState() {
    super.initState();
    _bootstrap();
    _autoRefresh = Timer.periodic(const Duration(seconds: 5), (_) {
      if (mounted && !_recording && !_sending) _load(silent: true);
    });
  }

  @override
  void dispose() {
    _autoRefresh?.cancel();
    _recTimer?.cancel();
    _player?.dispose();
    _ctrl.dispose();
    _scroll.dispose();
    super.dispose();
  }

  Future<void> _bootstrap() async {
    final app = context.read<AppState>();
    // v16.18: صلاحية الرد — المالك دائماً، والموظف حسب ما منحه المالك
    _canReply = await app.repo.canReplyStoreChat(userId: app.me?.id ?? 0, storeId: widget.storeId);
    final perms = await app.repo.staffPermissions(userId: app.me?.id ?? 0, storeId: widget.storeId);
    _myRole = (perms?['roleType'] as String?) ?? 'MERCHANT';
    if (!mounted) return;
    setState(() {});
    await _load();
  }

  Future<void> _load({bool silent = false}) async {
    try {
      final app = context.read<AppState>();
      final msgs = await app.fin.chatThread(widget.threadKey, meId: app.me?.id);
      if (!mounted) return;
      await app.fin.chatMarkRead(widget.threadKey, app.me?.id ?? 0);
      setState(() {
        _msgs = msgs;
        _loading = false;
      });
      _jumpBottom();
    } catch (_) {
      if (mounted && !silent) setState(() => _loading = false);
    }
  }

  void _jumpBottom() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (_scroll.hasClients) {
        _scroll.animateTo(_scroll.position.maxScrollExtent, duration: const Duration(milliseconds: 250), curve: Curves.easeOut);
      }
    });
  }

  Future<void> _send({String kind = 'text', String? attachment, int? audioMs}) async {
    if (_sending || !_canReply) return;
    final text = _ctrl.text.trim();
    if (kind == 'text' && text.isEmpty) return;
    if (kind == 'text') {
      _ctrl.clear();
      FocusScope.of(context).unfocus();
    }
    setState(() => _sending = true);
    final app = context.read<AppState>();
    final r = await app.fin.chatSend(
      fromUserId: app.me!.id,
      storeId: widget.storeId,
      body: text,
      kind: kind,
      attachment: attachment,
      audioMs: audioMs,
      senderRole: _myRole,
      senderName: app.me?.name,
      // v16.18: رد الفريق يُكتب في خيط الزبون نفسه — لا خيط منفصل للتاجر
      threadKeyOverride: widget.threadKey,
    );
    if (!mounted) return;
    setState(() => _sending = false);
    if (!r.ok) {
      toast(context, r.message, error: true);
      return;
    }
    await _load();
  }

  Future<void> _pickImage() async {
    if (_sending || !_canReply) return;
    final f = await A2ZImagePick.pick(context, maxWidth: 900, imageQuality: 60);
    if (f == null || !mounted) return;
    final bytes = await f.readAsBytes();
    if (bytes.length > 260 * 1024) {
      if (mounted) toast(context, 'حجم الصورة كبير — اختر صورة أصغر', error: true);
      return;
    }
    await _send(kind: 'image', attachment: 'data:image/jpeg;base64,${base64Encode(bytes)}');
  }

  /// v16.20 — إرسال كود خصم شخصي داخل الدردشة:
  /// الكود مبلغ ثابت مخصص لهذا الزبون، مرة واحدة، صالح ٤٨ ساعة —
  /// يظهر له كبطاقة قابلة للنسخ يستخدمها قبل الدفع.
  Future<void> _sendDiscountCode() async {
    if (_sending || !_canReply) return;
    final amountCtrl = TextEditingController();
    final cs = Theme.of(context).colorScheme;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text('إرسال كود خصم لـ ${widget.customerName}', style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w900)),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'كود خصم بمبلغ ثابت يخصّ هذا الزبون وحده — صالح للاستخدام مرة واحدة خلال ٤٨ ساعة على طلبات متجرك.',
              style: TextStyle(fontSize: 11.5, height: 1.7, color: cs.onSurfaceVariant),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: amountCtrl,
              keyboardType: TextInputType.number,
              autofocus: true,
              decoration: InputDecoration(
                labelText: 'مبلغ الخصم (ر.ي)',
                hintText: 'مثال: 500',
                filled: true,
                fillColor: cs.surfaceContainerHighest.withValues(alpha: 0.4),
                border: OutlineInputBorder(borderRadius: BorderRadius.circular(12), borderSide: BorderSide.none),
              ),
            ),
          ],
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('إلغاء')),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('إنشاء وإرسال', style: TextStyle(fontWeight: FontWeight.w900)),
          ),
        ],
      ),
    );
    if (confirmed != true) return;
    final amountYer = int.tryParse(amountCtrl.text.trim()) ?? 0;
    if (amountYer <= 0) {
      toast(context, 'أدخل مبلغاً صحيحاً بالريال', error: true);
      return;
    }
    final app = context.read<AppState>();
    setState(() => _sending = true);
    // ١) إنشاء الكود الشخصي
    final r = await app.repo.createChatDiscountCode(
      storeId: widget.storeId,
      boundUserId: widget.customerId,
      amount: amountYer * 100,
    );
    if (!mounted) return;
    setState(() => _sending = false);
    if (!r.ok) {
      toast(context, r.message, error: true);
      return;
    }
    final code = r.message; // الكود نفسه في الرسالة
    final c = await app.repo.couponByCode(code);
    // ٢) إرساله في الخيط كبطاقة كود خصم + شرح
    final payload = jsonEncode({
      'amount': c?.discountAmount ?? amountYer * 100,
      'expiresAt': c?.expiresAt,
    });
    await app.fin.chatSend(
      fromUserId: app.me!.id,
      storeId: widget.storeId,
      body: code,
      kind: 'discount',
      attachment: payload,
      senderRole: _myRole,
      senderName: app.me?.name,
      threadKeyOverride: widget.threadKey,
    );
    await app.fin.chatSend(
      fromUserId: app.me!.id,
      storeId: widget.storeId,
      body: 'كود خصم بمبلغ $amountYer ر.ي خصيصاً لك — استخدمه عند الدفع قبل إتمام الطلب (صالح ٤٨ ساعة)',
      senderRole: _myRole,
      senderName: app.me?.name,
      threadKeyOverride: widget.threadKey,
    );
    if (!mounted) return;
    toast(context, 'أُرسل كود الخصم $code إلى ${widget.customerName}');
    await _load();
  }

  Future<void> _startRecording() async {
    try {
      if (!await _recorder.hasPermission()) {
        if (mounted) toast(context, 'امنح إذن المايكروفون للتسجيل الصوتي', error: true);
        return;
      }
      final dir = await getTemporaryDirectory();
      final path = '${dir.path}/a2z_mchat_${DateTime.now().millisecondsSinceEpoch}.m4a';
      await _recorder.start(const RecordConfig(encoder: AudioEncoder.aacLc, bitRate: 32000, sampleRate: 22050), path: path);
      _recSeconds = 0;
      setState(() => _recording = true);
      _recTimer = Timer.periodic(const Duration(seconds: 1), (t) {
        _recSeconds++;
        if (mounted) {
          setState(() {});
          if (_recSeconds >= 90) _stopRecording(cancel: false);
        }
      });
    } catch (_) {
      if (mounted) toast(context, 'تعذر بدء التسجيل', error: true);
    }
  }

  Future<void> _stopRecording({bool cancel = false}) async {
    _recTimer?.cancel();
    try {
      final path = await _recorder.stop();
      setState(() => _recording = false);
      if (cancel || path == null) {
        final f = File(path ?? '');
        if (await f.exists()) await f.delete();
        return;
      }
      final f = File(path);
      final bytes = await f.readAsBytes();
      if (await f.exists()) await f.delete();
      if (bytes.length > 260 * 1024) {
        if (mounted) toast(context, 'المقطع طويل — قصّره أقل من دقيقة تقريباً', error: true);
        return;
      }
      await _send(kind: 'voice', attachment: 'data:audio/mp4;base64,${base64Encode(bytes)}', audioMs: _recSeconds * 1000);
    } catch (_) {
      if (mounted) setState(() => _recording = false);
    }
  }

  Future<void> _togglePlay(ChatMessage m) async {
    final player = _player ??= AudioPlayer();
    if (_playingId == m.id.toString()) {
      await player.stop();
      if (mounted) setState(() => _playingId = null);
      return;
    }
    try {
      await player.stop();
      await player.play(BytesSource(base64Decode(m.attachment!.split(',').last)));
      if (mounted) {
        setState(() => _playingId = m.id.toString());
        player.onPlayerComplete.first.then((_) {
          if (mounted) setState(() => _playingId = null);
        });
      }
    } catch (_) {
      if (mounted) toast(context, 'تعذر تشغيل المقطع', error: true);
    }
  }

  Future<void> _openImage(ChatMessage m) async {
    await showDialog(
      context: context,
      builder: (_) => Dialog.fullscreen(
        backgroundColor: Colors.black,
        child: Stack(
          children: [
            Center(
              child: InteractiveViewer(
                maxScale: 4,
                child: Image.memory(base64Decode(m.attachment!.split(',').last), fit: BoxFit.contain),
              ),
            ),
            Positioned(
              top: 36,
              left: 12,
              child: IconButton(
                // v16.29.1 (QA): زر بلا تسمية في شجرة الدلالات — أُضيف tooltip
                tooltip: 'إغلاق معاينة الصورة',
                icon: const Icon(Icons.close_rounded, color: Colors.white, size: 26),
                onPressed: () => Navigator.pop(context),
              ),
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final me = context.read<AppState>().me;
    final roleLabel = kChatRoleLabels[_myRole] ?? 'الفريق';
    return Scaffold(
      appBar: AppBar(
        title: Row(
          children: [
            CircleAvatar(
              radius: 16,
              backgroundColor: A2Z.primary.withValues(alpha: 0.12),
              child: Text(
                widget.customerName.characters.first.toUpperCase(),
                style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w900, color: A2Z.primary),
              ),
            ),
            const SizedBox(width: 8),
            Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(widget.customerName, style: const TextStyle(fontWeight: FontWeight.w900, fontSize: 15)),
                Text('${widget.storeName} • ${_msgs.length} رسالة', style: TextStyle(fontSize: 10, color: cs.onSurfaceVariant, fontWeight: FontWeight.w700)),
              ],
            ),
          ],
        ),
        elevation: 0,
        actions: [
          IconButton(tooltip: 'تحديث الدردشات', icon: const Icon(Icons.refresh_rounded, size: 20), onPressed: () => _load()),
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
                    'ردك يظهر للزبون باسمك ودورك: ${me?.name ?? ''} — $roleLabel${_canReply ? '' : ' • لا تملك صلاحية الرد'}',
                    textAlign: TextAlign.center,
                    style: TextStyle(fontSize: 10, fontWeight: FontWeight.w800, color: cs.onSurfaceVariant),
                  ),
                ),
                Expanded(
                  child: _msgs.isEmpty
                      ? Center(
                          child: Text('لا رسائل في هذه المحادثة بعد', style: TextStyle(fontSize: 12, color: cs.onSurfaceVariant)),
                        )
                      : ListView.builder(
                          controller: _scroll,
                          padding: const EdgeInsets.fromLTRB(14, 12, 14, 12),
                          itemCount: _msgs.length,
                          itemBuilder: (ctx, i) => _bubble(_msgs[i], me?.id ?? 0, cs),
                        ),
                ),
                _buildComposer(cs),
              ],
            ),
    );
  }

  Widget _bubble(ChatMessage m, int myId, ColorScheme cs) {
    final mine = m.fromUserId == myId;
    final at = DateTime.tryParse(m.createdAt) ?? DateTime.now();
    final who = mine ? null : widget.customerName;
    return Align(
      alignment: mine ? Alignment.centerLeft : Alignment.centerRight,
      child: Container(
        margin: const EdgeInsets.only(bottom: 8),
        constraints: BoxConstraints(maxWidth: MediaQuery.of(context).size.width * 0.78),
        child: Column(
          crossAxisAlignment: mine ? CrossAxisAlignment.start : CrossAxisAlignment.end,
          children: [
            if (!mine)
              Padding(
                padding: const EdgeInsets.only(bottom: 2, left: 4),
                child: Text(who ?? '', style: TextStyle(fontSize: 9.5, fontWeight: FontWeight.w900, color: cs.onSurfaceVariant)),
              ),
            Container(
              padding: EdgeInsets.symmetric(horizontal: m.hasAttachment ? 6 : 12, vertical: m.hasAttachment ? 6 : 9),
              decoration: BoxDecoration(
                color: mine ? A2Z.primary.withValues(alpha: 0.12) : cs.surface,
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
                  if (m.isImage && m.hasAttachment)
                    InkWell(
                      borderRadius: BorderRadius.circular(10),
                      onTap: () => _openImage(m),
                      child: Builder(builder: (ctx) {
                        try {
                          return ClipRRect(
                            borderRadius: BorderRadius.circular(10),
                            child: Image.memory(
                              base64Decode(m.attachment!.split(',').last),
                              width: 190,
                              height: 190,
                              fit: BoxFit.cover,
                              gaplessPlayback: true,
                            ),
                          );
                        } catch (_) {
                          return const SizedBox(
                            width: 190,
                            height: 60,
                            child: Center(child: Text('صورة', style: TextStyle(fontSize: 12))),
                          );
                        }
                      }),
                    )
                  else if (m.isDiscount)
                    _buildDiscountCard(m, cs)
                  else if (m.isVoice && m.hasAttachment)
                    InkWell(
                      borderRadius: BorderRadius.circular(10),
                      onTap: () => _togglePlay(m),
                      child: Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 2),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(
                              _playingId == m.id.toString() ? Icons.pause_circle_rounded : Icons.play_circle_rounded,
                              size: 30,
                              color: mine ? A2Z.primary : A2Z.royalBlue,
                            ),
                            const SizedBox(width: 8),
                            Text(
                              '${((m.audioMs ?? 0) / 1000).round()} ث',
                              style: TextStyle(fontSize: 10.5, fontWeight: FontWeight.w800, color: cs.onSurfaceVariant),
                            ),
                          ],
                        ),
                      ),
                    )
                  else
                    Text(m.body, style: TextStyle(fontSize: 13, height: 1.45, color: cs.onSurface)),
                  const SizedBox(height: 3),
                  Text(
                    '${at.hour.toString().padLeft(2, '0')}:${at.minute.toString().padLeft(2, '0')}',
                    style: TextStyle(fontSize: 9, color: cs.onSurfaceVariant),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  /// v16.20 — بطاقة كود الخصم في الخيط: الكود + المبلغ + الصلاحية + نسخ
  Widget _buildDiscountCard(ChatMessage m, ColorScheme cs) {
    int amount = 0;
    String? expires;
    try {
      final j = jsonDecode(m.attachment ?? '{}') as Map<String, dynamic>;
      amount = (j['amount'] as num?)?.toInt() ?? 0;
      expires = j['expiresAt'] as String?;
    } catch (_) {}
    final expLabel = expires != null && DateTime.tryParse(expires) != null
        ? '${DateTime.parse(expires).day}/${DateTime.parse(expires).month} ${DateTime.parse(expires).hour.toString().padLeft(2, '0')}:${DateTime.parse(expires).minute.toString().padLeft(2, '0')}'
        : '٤٨ ساعة من الآن';
    return Container(
      width: 230,
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(12),
        gradient: const LinearGradient(colors: [Color(0xFF0F7B3D), Color(0xFF0B5D2E)], begin: Alignment.topRight, end: Alignment.bottomLeft),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(children: [
            const Icon(Icons.sell_rounded, color: Colors.white, size: 15),
            const SizedBox(width: 5),
            Text('كود خصم شخصي', style: TextStyle(fontSize: 10.5, fontWeight: FontWeight.w900, color: Colors.white.withValues(alpha: 0.9))),
          ]),
          const SizedBox(height: 8),
          Container(
            width: double.infinity,
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
            decoration: BoxDecoration(
              color: A2Z.surfaceOf(context),
              borderRadius: BorderRadius.circular(9),
            ),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Expanded(
                  child: Text(m.body, style: TextStyle(fontSize: 15, fontWeight: FontWeight.w900, letterSpacing: 1.5, color: A2Z.okOf(context), fontFeatures: []), maxLines: 1, overflow: TextOverflow.ellipsis, textDirection: TextDirection.ltr),
                ),
                InkWell(
                  onTap: () {
                    Clipboard.setData(ClipboardData(text: m.body));
                    toast(context, 'نُسخ الكود ${m.body} — استخدمه عند الدفع');
                  },
                  child: Container(
                    padding: const EdgeInsets.all(4),
                    decoration: BoxDecoration(color: A2Z.okOf(context), borderRadius: BorderRadius.circular(6)),
                    child: Icon(Icons.copy_rounded, size: 14, color: Theme.of(context).brightness == Brightness.dark ? Colors.black : Colors.white),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 7),
          Text(
            amount > 0 ? 'قيمة الخصم: ${Money.fmt(amount, withSymbol: true)}' : 'خصم بمبلغ ثابت',
            style: TextStyle(fontSize: 10.5, fontWeight: FontWeight.w800, color: Colors.white.withValues(alpha: 0.95)),
          ),
          Text('صالح حتى: $expLabel — مرة واحدة', style: TextStyle(fontSize: 9, color: Colors.white.withValues(alpha: 0.75))),
        ],
      ),
    );
  }

  Widget _buildComposer(ColorScheme cs) {
    // v16.18: بلا صلاحية — شريط توضيحي بدل صندوق رد وهمي
    if (!_canReply) {
      return Container(
        width: double.infinity,
        padding: EdgeInsets.fromLTRB(16, 12, 16, 12 + MediaQuery.paddingOf(context).bottom),
        decoration: BoxDecoration(
          color: cs.surface,
          border: Border(top: BorderSide(color: cs.outline.withValues(alpha: 0.3))),
        ),
        child: Text(
          'الرد على الزبائن محصور بمن يسمح له مالك المتجر — اطلب صلاحية «الرد على دردشات الزبائن» من المالك من شاشة الفريق',
          textAlign: TextAlign.center,
          style: TextStyle(fontSize: 11, height: 1.6, color: cs.onSurfaceVariant, fontWeight: FontWeight.w700),
        ),
      );
    }
    if (_recording) {
      return Container(
        padding: EdgeInsets.fromLTRB(14, 10, 14, 10 + MediaQuery.paddingOf(context).bottom),
        decoration: BoxDecoration(
          color: cs.surface,
          border: Border(top: BorderSide(color: cs.outline.withValues(alpha: 0.3))),
        ),
        child: Row(
          children: [
            Icon(Icons.mic_rounded, color: A2Z.destructiveOf(context), size: 22),
            const SizedBox(width: 10),
            Expanded(
              child: Text('جارٍ التسجيل… ${_recSeconds}s', style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w900, color: cs.onSurface)),
            ),
            TextButton(
              onPressed: () => _stopRecording(cancel: true),
              child: Text('إلغاء', style: TextStyle(color: A2Z.destructiveOf(context), fontWeight: FontWeight.w900)),
            ),
            Material(
              color: A2Z.royalBlue,
              borderRadius: BorderRadius.circular(14),
              child: InkWell(
                borderRadius: BorderRadius.circular(14),
                onTap: () => _stopRecording(cancel: false),
                child: Container(
                  width: 46,
                  height: 46,
                  alignment: Alignment.center,
                  child: const Icon(Icons.stop_rounded, color: Colors.white, size: 22),
                ),
              ),
            ),
          ],
        ),
      );
    }
    return Container(
      padding: EdgeInsets.fromLTRB(12, 8, 12, 8 + MediaQuery.paddingOf(context).bottom),
      decoration: BoxDecoration(
        color: cs.surface,
        border: Border(top: BorderSide(color: cs.outline.withValues(alpha: 0.3))),
      ),
      child: Row(
        children: [
          // v16.20 — إرسال كود خصم شخصي داخل الدردشة (طلب سعر خاص)
          InkWell(
            borderRadius: BorderRadius.circular(12),
            onTap: _sending ? null : _sendDiscountCode,
            child: Container(
              width: 42,
              height: 46,
              alignment: Alignment.center,
              child: Tooltip(
                message: 'إرسال كود خصم لـ ${widget.customerName}',
                child: Icon(Icons.sell_outlined, size: 22, color: A2Z.okOf(context)),
              ),
            ),
          ),
          InkWell(
            borderRadius: BorderRadius.circular(12),
            onTap: _sending ? null : _pickImage,
            child: Tooltip(
              message: 'إرسال صورة',
              child: Container(
                width: 42,
                height: 46,
                alignment: Alignment.center,
                child: Icon(Icons.add_photo_alternate_outlined, size: 22, color: cs.onSurfaceVariant),
              ),
            ),
          ),
          Expanded(
            child: TextField(
              controller: _ctrl,
              minLines: 1,
              maxLines: 4,
              textInputAction: TextInputAction.send,
              onSubmitted: (_) => _send(),
              decoration: InputDecoration(
                hintText: 'رد على ${widget.customerName}…',
                filled: true,
                fillColor: cs.surfaceContainerHighest.withValues(alpha: 0.4),
                border: OutlineInputBorder(borderRadius: BorderRadius.circular(14), borderSide: BorderSide.none),
                contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
              ),
            ),
          ),
          InkWell(
            borderRadius: BorderRadius.circular(12),
            onTap: _sending ? null : _startRecording,
            child: Tooltip(
              message: 'رسالة صوتية',
              child: Container(
                width: 42,
                height: 46,
                alignment: Alignment.center,
                child: Icon(Icons.mic_none_rounded, size: 22, color: cs.onSurfaceVariant),
              ),
            ),
          ),
          const SizedBox(width: 4),
          Material(
            color: cs.primary,
            borderRadius: BorderRadius.circular(14),
            child: InkWell(
              borderRadius: BorderRadius.circular(14),
              onTap: _sending ? null : () => _send(),
              child: Tooltip(
                message: 'إرسال',
                child: Container(
                  width: 46,
                  height: 46,
                  alignment: Alignment.center,
                  child: _sending
                      ? SizedBox(width: 20, height: 20, child: CircularProgressIndicator(strokeWidth: 2.4, color: Theme.of(context).colorScheme.onPrimary))
                      : Icon(Icons.send_rounded, color: Theme.of(context).colorScheme.onPrimary, size: 21),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
