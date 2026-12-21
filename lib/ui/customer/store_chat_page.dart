// ============================================================
// A2Z HORIZON — دردشة المتجر (REQ العميل 2/12 + v16.18)
// v16.18: دردشة كاملة — نص + صور + رسائل صوتية (تسجيل وتشغيل) +
// أسماء وأدوار المرسلين (تاجر/كاشير/مندوب/مدير/مشرف) + تحديث تلقائي
// كل 5 ثوانٍ + تعليم الرسائل مقروءة — كل شيء مخزن في قاعدة الجهاز
// (chat_messages) وتنتهي تلقائياً بعد مدة الاحتفاظ (7 أيام / 200 رسالة).
// «علامة دردشة واحدة تفتح المحادثة مباشرة مع المتجر»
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
import '../../data/engine_finance.dart';
import '../../data/models.dart';
import '../../state/app_state.dart';
import '../common/image_pick_sheet.dart';
import '../common/widgets.dart';

/// تسمية أدوار المرسلين في الدردشة — كما يحددها المالك للفريق
const Map<String, String> kChatRoleLabels = {
  'MERCHANT': 'المالك',
  'GENERAL_MANAGER': 'مدير النشاط',
  'SUPERVISOR': 'المشرف',
  'TREASURER': 'أمين الصندوق',
  'CASHIER': 'الكاشير',
  'DELIVERY_CAPTAIN': 'كابتن التوصيل',
  'INVENTORY_MANAGER': 'مسؤول المخزون',
};

class StoreChatPage extends StatefulWidget {
  final int storeId;
  final String storeName;
  final int? storeOwnerId; // صاحب المتجر — يستقبل رسالتك
  // v16.20: رسالة أولى تُرسل تلقائياً عند فتح الدردشة (طلب السعر الخاص)
  final String? initialMessage;

  const StoreChatPage({super.key, required this.storeId, required this.storeName, this.storeOwnerId, this.initialMessage});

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
  Timer? _autoRefresh;

  // التسجيل الصوتي (v16.18)
  // v16.19 (تدقيق): يُنشأ المسجّل عند أول ضغطة على زر التسجيل داخل try/catch
  // بدل إنشائه عند فتح الصفحة — إنشاءه يستدعي منصة الجهاز (com.llfbandit.record)،
  // وعلى منصة لا توفر الإضافة كان الاستثناء غير معالَج عند مجرد فتح الدردشة.
  AudioRecorder? _recorder;
  bool _recording = false;
  int _recSeconds = 0;
  Timer? _recTimer;

  // التشغيل الصوتي — مشغل واحد مشترك (تشغيل مقطع يوقف السابق)
  AudioPlayer? _player;
  String? _playingId;

  @override
  void initState() {
    super.initState();
    _init();
    // v16.18: تحديث تلقائي كل 5 ثوانٍ — ردود الفريق تصل دون تحديث يدوي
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

  Future<void> _init() async {
    final app = context.read<AppState>();
    // مستلم الرسالة: صاحب المتجر — والدردشة مع الناس تعمل بنفس الخيط
    // إصلاح تدقيق: خيط المتجر دائماً u{customer}:s{store} — إنه المفتاح الذي يعرضه
    // صندوق وارد التاجر (chatStoreThreads: LIKE '%:s<storeId>') وتُكتب فيه ردود
    // الفريق (threadKeyOverride). كان الخيط الشخصي u:a:u:b يجعل رسائل الزبون
    // لا تظهر للمتجر إطلاقاً.
    _peerId = null;
    _threadKey = FinanceEngine.threadKeyStore(app.me!.id, widget.storeId);
    await _load();
    // v16.20 — طلب السعر الخاص يفتح الدردشة مباشرة برسالة أولى جاهزة
    final init = widget.initialMessage;
    if (init != null && init.trim().isNotEmpty && mounted) {
      _ctrl.text = init.trim();
      await _send();
    }
  }

  Future<void> _load({bool silent = false}) async {
    try {
      final app = context.read<AppState>();
      final msgs = await app.fin.chatThread(_threadKey!, meId: app.me?.id);
      if (!mounted) return;
      // v16.18: تعليم الوارد كمقروء
      await app.fin.chatMarkRead(_threadKey!, app.me?.id ?? 0);
      setState(() {
        final grew = msgs.length > _msgs.length;
        _msgs = msgs;
        _loading = false;
        if (grew && !silent) _jumpBottom();
        if (grew && silent) _jumpBottom();
      });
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
    if (_sending) return;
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
      toUserId: _peerId,
      storeId: _peerId == null ? widget.storeId : null,
      body: text,
      kind: kind,
      attachment: attachment,
      audioMs: audioMs,
      senderRole: 'CUSTOMER',
      senderName: app.me?.name,
    );
    if (!mounted) return;
    setState(() => _sending = false);
    if (!r.ok) {
      toast(context, r.message, error: true);
      return;
    }
    await _load();
  }

  // ---------- الصور (v16.18) ----------
  Future<void> _pickImage() async {
    if (_sending) return;
    final f = await A2ZImagePick.pick(context, maxWidth: 900, imageQuality: 60);
    if (f == null || !mounted) return;
    final bytes = await f.readAsBytes();
    if (bytes.length > 260 * 1024) {
      if (mounted) toast(context, 'حجم الصورة كبير — اختر صورة أصغر أو صوّر بإضاءة أفضل', error: true);
      return;
    }
    await _send(kind: 'image', attachment: 'data:image/jpeg;base64,${base64Encode(bytes)}');
  }

  // ---------- التسجيل الصوتي (v16.18) ----------
  Future<void> _startRecording() async {
    try {
      final rec = _recorder ??= AudioRecorder();
      if (!await rec.hasPermission()) {
        if (mounted) toast(context, 'امنح إذن المايكروفون للتسجيل الصوتي من إعدادات التطبيق', error: true);
        return;
      }
      final dir = await getTemporaryDirectory();
      final path = '${dir.path}/a2z_chat_${DateTime.now().millisecondsSinceEpoch}.m4a';
      await rec.start(const RecordConfig(encoder: AudioEncoder.aacLc, bitRate: 32000, sampleRate: 22050), path: path);
      _recSeconds = 0;
      setState(() => _recording = true);
      _recTimer = Timer.periodic(const Duration(seconds: 1), (t) {
        _recSeconds++;
        if (mounted) {
          setState(() {});
          // إيقاف تلقائي عند 90 ثانية
          if (_recSeconds >= 90) _stopRecording(cancel: false);
        }
      });
    } catch (_) {
      if (mounted) toast(context, 'تعذر بدء التسجيل — تحقق من إذن المايكروفون', error: true);
    }
  }

  Future<void> _stopRecording({bool cancel = false}) async {
    _recTimer?.cancel();
    try {
      final path = await _recorder?.stop();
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
      await _send(
        kind: 'voice',
        attachment: 'data:audio/mp4;base64,${base64Encode(bytes)}',
        audioMs: _recSeconds * 1000,
      );
    } catch (_) {
      if (mounted) setState(() => _recording = false);
    }
  }

  // ---------- التشغيل الصوتي (v16.18) ----------
  Future<void> _togglePlay(ChatMessage m) async {
    final player = _player ??= AudioPlayer();
    if (_playingId == m.id.toString()) {
      await player.stop();
      if (mounted) setState(() => _playingId = null);
      return;
    }
    try {
      await player.stop();
      final b64 = m.attachment!.split(',').last;
      await player.play(BytesSource(base64Decode(b64)));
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
    final b64 = m.attachment!.split(',').last;
    await showDialog(
      context: context,
      builder: (_) => Dialog.fullscreen(
        backgroundColor: Colors.black,
        child: Stack(
          children: [
            Center(
              child: InteractiveViewer(
                maxScale: 4,
                child: Image.memory(base64Decode(b64), fit: BoxFit.contain),
              ),
            ),
            Positioned(
              top: 36,
              left: 12,
              child: IconButton(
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
            // v16.19 (تدقيق): Expanded + اقتطاع — صف العنوان كان يتجاوز عرض
            // الشريط على الشاشات الضيقة ومع تكبير خط النظام
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Text(widget.storeName, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontWeight: FontWeight.w900, fontSize: 15)),
                  Text('سجل الدردشة محفوظ • ${_msgs.length} رسالة', maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 10, color: A2Z.ink3Of(context), fontWeight: FontWeight.w700)),
                ],
              ),
            ),
          ],
        ),
        elevation: 0,
        actions: [
          IconButton(
            tooltip: 'تحديث',
            icon: const Icon(Icons.refresh_rounded, size: 20),
            onPressed: () => _load(),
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
                    'رسائلك تصل لفريق المتجر مباشرة — الدردشات محفوظة أسبوعاً ثم تُحذف تلقائياً (أو عند بلوغ 200 رسالة)',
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
                              Text('اسأل عن المنتجات والتوصيل — أو أرسل صورة أو رسالة صوتية', style: TextStyle(fontSize: 10.5, color: A2Z.ink3Of(context))),
                            ],
                          ),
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

  // ============================================================
  // الفقاعة — نص / صورة / صوت + اسم ودور المرسل (v16.18)
  // ============================================================
  Widget _bubble(ChatMessage m, int myId, ColorScheme cs) {
    final mine = m.fromUserId == myId;
    final at = DateTime.tryParse(m.createdAt) ?? DateTime.now();
    final roleLabel = mine ? null : kChatRoleLabels[m.senderRole ?? ''];
    final who = mine ? null : (m.senderName != null && m.senderName!.isNotEmpty ? m.senderName! : 'المتجر');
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
                padding: const EdgeInsets.only(bottom: 2, right: 4),
                child: Text(
                  roleLabel != null ? '$who — $roleLabel' : who!,
                  style: TextStyle(fontSize: 9.5, fontWeight: FontWeight.w900, color: roleLabel != null ? A2Z.primary : cs.onSurfaceVariant),
                ),
              ),
            Container(
              padding: EdgeInsets.symmetric(horizontal: m.hasAttachment ? 6 : 12, vertical: m.hasAttachment ? 6 : 9),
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
                            child: Center(
                              child: Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Icon(Icons.image_outlined, size: 15),
                                  SizedBox(width: 4),
                                  Text('صورة', style: TextStyle(fontSize: 12)),
                                ],
                              ),
                            ),
                          );
                        }
                      }),
                    )
                  else if (m.isDiscount)
                    _buildDiscountCard(m)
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
                            // موجة مبسطة
                            for (final h in [10, 16, 22, 14, 8, 18, 12, 20, 9, 15])
                              Container(
                                width: 3,
                                height: _playingId == m.id.toString() ? h.toDouble() : 8,
                                margin: const EdgeInsets.symmetric(horizontal: 1.5),
                                decoration: BoxDecoration(
                                  color: (mine ? A2Z.primary : A2Z.royalBlue).withValues(alpha: 0.55),
                                  borderRadius: BorderRadius.circular(2),
                                ),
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

  // ============================================================
  // v16.20 — بطاقة كود الخصم الشخصي من التاجر:
  // يراها الزبون في الخيط ويستخدمها عند الدفع (نسخ بلمسة)
  // ============================================================
  Widget _buildDiscountCard(ChatMessage m) {
    int amount = 0;
    String? expires;
    try {
      final j = jsonDecode(m.attachment ?? '{}') as Map<String, dynamic>;
      amount = (j['amount'] as num?)?.toInt() ?? 0;
      expires = j['expiresAt'] as String?;
    } catch (_) {}
    final expDt = expires != null ? DateTime.tryParse(expires) : null;
    final expLabel = expDt != null
        ? '${expDt.day}/${expDt.month} ${expDt.hour.toString().padLeft(2, '0')}:${expDt.minute.toString().padLeft(2, '0')}'
        : '٤٨ ساعة من الآن';
    return Container(
      width: 232,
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
            Text('كود خصم خصيصاً لك', style: TextStyle(fontSize: 10.5, fontWeight: FontWeight.w900, color: Colors.white.withValues(alpha: 0.92))),
          ]),
          const SizedBox(height: 8),
          Container(
            width: double.infinity,
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
            decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(9)),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Expanded(
                  child: Text(m.body,
                      style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w900, letterSpacing: 1.5, color: Color(0xFF0B5D2E)),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      textDirection: TextDirection.ltr),
                ),
                InkWell(
                  onTap: () {
                    Clipboard.setData(ClipboardData(text: m.body));
                    toast(context, 'نُسخ الكود ${m.body} — أدخله في خانة كود الخصم عند الدفع');
                  },
                  child: Tooltip(
                    message: 'نسخ كود الخصم',
                    child: Container(
                      padding: const EdgeInsets.all(4),
                      decoration: BoxDecoration(color: const Color(0xFF0B5D2E), borderRadius: BorderRadius.circular(6)),
                      child: const Icon(Icons.copy_rounded, size: 14, color: Colors.white),
                    ),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 7),
          Text(
            amount > 0 ? 'خصم بقيمة ${Money.fmt(amount, withSymbol: true)} على طلبك من هذا المتجر' : 'خصم بمبلغ ثابت على طلبك',
            style: TextStyle(fontSize: 10.5, fontWeight: FontWeight.w800, color: Colors.white.withValues(alpha: 0.95)),
          ),
          Text('صالح حتى: $expLabel — مرة واحدة', style: TextStyle(fontSize: 9, color: Colors.white.withValues(alpha: 0.75))),
        ],
      ),
    );
  }

  // ============================================================
  // شريط الإرسال — نص + صورة + مايك (v16.18)
  // ============================================================
  Widget _buildComposer(ColorScheme cs) {
    if (_recording) {
      // شريط التسجيل الجاري
      return Container(
        padding: EdgeInsets.fromLTRB(14, 10, 14, 10 + MediaQuery.paddingOf(context).bottom),
        decoration: BoxDecoration(
          color: cs.surface,
          border: Border(top: BorderSide(color: cs.outline.withValues(alpha: 0.3))),
        ),
        child: Row(
          children: [
            Icon(Icons.mic_rounded, color: A2Z.destructiveOf(context), size: 22),
            const SizedBox(width: 8),
            Container(
              width: 10,
              height: 10,
              decoration: BoxDecoration(color: A2Z.destructiveOf(context), shape: BoxShape.circle),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Text(
                'جارٍ التسجيل… ${_recSeconds}s (الحد 90ث)',
                style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w900, color: cs.onSurface),
              ),
            ),
            TextButton(
              onPressed: () => _stopRecording(cancel: true),
              child: Text('إلغاء', style: TextStyle(color: A2Z.destructiveOf(context), fontWeight: FontWeight.w900)),
            ),
            const SizedBox(width: 4),
            Material(
              color: cs.primary,
              borderRadius: BorderRadius.circular(14),
              child: InkWell(
                borderRadius: BorderRadius.circular(14),
                onTap: () => _stopRecording(cancel: false),
                child: Container(
                  width: 46,
                  height: 46,
                  alignment: Alignment.center,
                  child: Icon(Icons.stop_rounded, color: cs.onPrimary, size: 22),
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
          // زر الصورة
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
                hintText: 'اكتب رسالتك إلى ${widget.storeName}…',
                filled: true,
                fillColor: cs.surfaceContainerHighest.withValues(alpha: 0.4),
                border: OutlineInputBorder(borderRadius: BorderRadius.circular(14), borderSide: BorderSide.none),
                contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
              ),
            ),
          ),
          // زر المايك — اضغط للتسجيل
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
                      ? SizedBox(width: 20, height: 20, child: CircularProgressIndicator(strokeWidth: 2.4, color: cs.onPrimary))
                      : Icon(Icons.send_rounded, color: cs.onPrimary, size: 21),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
