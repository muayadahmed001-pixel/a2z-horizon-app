// ============================================================
// A2Z HORIZON — صندوق محادثات العميل الموحّد (v16.25)
// يعرض المتاجر التي تواصل معها العميل (بالاسم والشعار وآخر رسالة)
// بالإضافة إلى «دعم المنصة A2Z» ومؤهّل للربط بمساعد ذكي مستقبلاً.
// ============================================================
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../../core/theme.dart';
import '../../data/models.dart';
import '../../state/app_state.dart';
import '../common/widgets.dart';
import '../design/a2z_feedback.dart';
import 'customer_direct_chat_view.dart';
import 'store_chat_page.dart';

class CustomerChatInboxView extends StatefulWidget {
  const CustomerChatInboxView({super.key});

  @override
  State<CustomerChatInboxView> createState() => _CustomerChatInboxViewState();
}

class _CustomerChatInboxViewState extends State<CustomerChatInboxView> {
  List<Map<String, Object?>> _storeThreads = [];
  List<Store> _stores = [];
  bool _loading = true;
  bool _error = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final app = context.read<AppState>();
    final uid = app.me?.id ?? 0;
    try {
      final results = await Future.wait([
        if (uid > 0) app.fin.chatCustomerThreads(uid) else Future.value(<Map<String, Object?>>[]),
        app.repo.stores(onlyActive: false),
      ]);
      if (!mounted) return;
      setState(() {
        _storeThreads = results[0] as List<Map<String, Object?>>;
        _stores = results[1] as List<Store>;
        _loading = false;
        _error = false;
      });
    } catch (_) {
      // الخطأ لا يُعرض كأنه «لا توجد محادثات» — بطاقة خطأ مع إعادة محاولة
      if (mounted) {
        setState(() {
          _loading = false;
          _error = true;
        });
      }
    }
  }

  /// صيغة عربية سليمة لعدد المحادثات (محادثة/محادثتان/محادثات)
  String _countLabel(int n) {
    if (n == 0) return 'لا محادثات';
    if (n == 1) return 'محادثة واحدة';
    if (n == 2) return 'محادثتان';
    if (n <= 10) return '$n محادثات';
    return '$n محادثة';
  }

  String _timeLabel(String iso) {
    final at = DateTime.tryParse(iso);
    if (at == null) return '';
    final now = DateTime.now();
    if (at.day == now.day && at.month == now.month && at.year == now.year) {
      return '${at.hour.toString().padLeft(2, '0')}:${at.minute.toString().padLeft(2, '0')}';
    }
    return '${at.day}/${at.month}';
  }

  /// نص المعاينة — بلا إيموجي (النوع غير النصي يعرض كنص مع أيقونة)
  String _previewText(Map<String, Object?> t) {
    final kind = (t['lastKind'] ?? 'text').toString();
    if (kind == 'image') return 'صورة';
    if (kind == 'voice') return 'رسالة صوتية';
    final body = (t['lastBody'] ?? '').toString().trim();
    return body.isEmpty ? 'محادثة متجر' : body;
  }

  bool _isMedia(Map<String, Object?> t) {
    final kind = (t['lastKind'] ?? 'text').toString();
    return kind == 'image' || kind == 'voice';
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return Scaffold(
      appBar: A2ZAppBar(
        title: 'المحادثات والدعم',
        subtitle: 'المتاجر التي راسلتها ودعم المنصة المباشر',
      ),
      body: _loading
          // v16.46.3: هيكل قائمة بدل الدوار — المحادثات قائمة صفوف معروفة الشكل
          ? Semantics(
              container: true,
              label: 'جارٍ تحميل المحادثات…',
              excludeSemantics: true,
              child: const Padding(
                padding: EdgeInsets.fromLTRB(16, 16, 16, 24),
                child: A2ZSkeletonList(count: 4),
              ),
            )
          : _error
              ? ErrorRetryCard(label: 'تعذر تحميل المحادثات', onRetry: _load)
              : RefreshIndicator(
              onRefresh: _load,
              child: ListView(
                padding: const EdgeInsets.fromLTRB(16, 12, 16, 28),
                children: [
                  // شريط سياسة الاحتفاظ بالرسائل
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                    decoration: BoxDecoration(
                      color: A2Z.softBgOf(context),
                      borderRadius: BorderRadius.circular(14),
                      border: Border.all(color: A2Z.lineOf(context)),
                    ),
                    child: Row(
                      children: [
                        Icon(Icons.auto_delete_outlined, size: 18, color: A2Z.primaryOf(context)),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Text(
                            'تُحفظ المحادثات تلقائياً لمدة 7 أيام (بحد أقصى 200 رسالة لكل محادثة)',
                            style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.w700, color: A2Z.ink3Of(context)),
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 14),

                  // 1) بطاقة دعم المنصة A2Z + مؤشر المساعد الذكي المستقبلي
                  Text('الدعم الفني للمنصة', style: TextStyle(fontWeight: FontWeight.w600, fontSize: 13.5, color: A2Z.inkOf(context))),
                  const SizedBox(height: 8),
                  Material(
                    color: A2Z.surfaceOf(context),
                    borderRadius: BorderRadius.circular(18),
                    child: InkWell(
                      borderRadius: BorderRadius.circular(18),
                      onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const CustomerDirectChatView())),
                      child: Container(
                        padding: const EdgeInsets.all(14),
                        decoration: BoxDecoration(
                          borderRadius: BorderRadius.circular(18),
                          border: Border.all(color: cs.primary.withValues(alpha: 0.35), width: 1.2),
                          gradient: LinearGradient(
                            colors: [cs.primary.withValues(alpha: 0.08), A2Z.surfaceOf(context)],
                            begin: Alignment.topRight,
                            end: Alignment.bottomLeft,
                          ),
                        ),
                        child: Row(
                          children: [
                            Container(
                              width: 48,
                              height: 48,
                              decoration: BoxDecoration(
                                gradient: LinearGradient(colors: [A2Z.primaryOf(context), A2Z.infoOf(context)]),
                                borderRadius: BorderRadius.circular(14),
                              ),
                              alignment: Alignment.center,
                              child: const Icon(Icons.support_agent_rounded, color: Colors.white, size: 24),
                            ),
                            const SizedBox(width: 12),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Row(
                                    children: [
                                      Text('دعم المنصة A2Z', style: TextStyle(fontWeight: FontWeight.w600, fontSize: 14, color: A2Z.inkOf(context))),
                                      const SizedBox(width: 6),
                                      Container(
                                        padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
                                        decoration: BoxDecoration(
                                          color: A2Z.okOf(context).withValues(alpha: 0.14),
                                          borderRadius: BorderRadius.circular(8),
                                        ),
                                        child: Text('محادثة', style: TextStyle(fontSize: 9.5, fontWeight: FontWeight.w600, color: A2Z.okOf(context))),
                                      ),
                                    ],
                                  ),
                                  const SizedBox(height: 4),
                                  Text(
                                    'محادثة مباشرة مع خدمة العملاء ومتابعة الطلبات والحساب',
                                    style: TextStyle(fontSize: 11.5, color: A2Z.ink3Of(context)),
                                  ),
                                ],
                              ),
                            ),
                            Icon(Icons.chevron_left_rounded, color: A2Z.ink3Of(context)),
                          ],
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(height: 18),

                  // 2) محادثات المتاجر
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Text('محادثاتك مع المتاجر', style: TextStyle(fontWeight: FontWeight.w600, fontSize: 13.5, color: A2Z.inkOf(context))),
                      Text(_countLabel(_storeThreads.length), style: TextStyle(fontSize: 11.5, color: A2Z.ink3Of(context), fontWeight: FontWeight.w700)),
                    ],
                  ),
                  const SizedBox(height: 10),
                  if (_storeThreads.isEmpty)
                    Container(
                      padding: const EdgeInsets.all(24),
                      decoration: BoxDecoration(
                        color: A2Z.surfaceOf(context),
                        borderRadius: BorderRadius.circular(18),
                        border: Border.all(color: A2Z.lineOf(context)),
                      ),
                      child: Column(
                        children: [
                          Icon(Icons.storefront_outlined, size: 42, color: A2Z.ink3Of(context)),
                          const SizedBox(height: 10),
                          Text('لا توجد محادثات متاجر بعد', style: TextStyle(fontWeight: FontWeight.w600, fontSize: 13.5, color: A2Z.inkOf(context))),
                          const SizedBox(height: 4),
                          Text(
                            'عند مراسلة أي متجر من صفحته ستظهر محادثتك معه هنا لسهولة المتابعة',
                            textAlign: TextAlign.center,
                            style: TextStyle(fontSize: 11.5, color: A2Z.ink3Of(context)),
                          ),
                        ],
                      ),
                    )
                  else
                    for (final t in _storeThreads)
                      Builder(builder: (ctx) {
                        final sid = (t['storeId'] as int?) ?? 0;
                        final st = _stores.where((s) => s.id == sid).firstOrNull;
                        final name = st?.name ?? (t['storeName'] ?? 'متجر #$sid').toString();
                        final unread = (t['unread'] as int?) ?? 0;
                        return Container(
                          margin: const EdgeInsets.only(bottom: 10),
                          decoration: BoxDecoration(
                            color: A2Z.surfaceOf(context),
                            borderRadius: BorderRadius.circular(16),
                            border: Border.all(color: unread > 0 ? cs.primary.withValues(alpha: 0.5) : A2Z.lineOf(context)),
                          ),
                          child: ListTile(
                            contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
                            leading: Container(
                              width: 46,
                              height: 46,
                              decoration: BoxDecoration(
                                color: cs.primary.withValues(alpha: 0.1),
                                borderRadius: BorderRadius.circular(13),
                              ),
                              alignment: Alignment.center,
                              child: Icon(SectionHead.iconForEmoji(st?.emoji ?? (t['storeEmoji'] ?? '🏪').toString()), color: A2Z.primaryOf(context), size: 22),
                            ),
                            title: Row(
                              children: [
                                Expanded(
                                  child: Text(name, maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontWeight: FontWeight.w600, fontSize: 13.5, color: A2Z.inkOf(context))),
                                ),
                                Text(_timeLabel((t['lastAt'] ?? '').toString()), style: TextStyle(fontSize: 10.5, color: A2Z.ink3Of(context))),
                              ],
                            ),
                            subtitle: Padding(
                              padding: const EdgeInsets.only(top: 3),
                              child: Row(
                                children: [
                                  Expanded(
                                    child: Row(children: [
                                    if (_isMedia(t)) ...[
                                      Icon((t['lastKind'] ?? '') == 'voice' ? Icons.mic_none_rounded : Icons.image_outlined, size: 14, color: A2Z.ink3Of(context)),
                                      const SizedBox(width: 4),
                                    ],
                                    Expanded(child: Text(_previewText(t), maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 12, color: A2Z.ink3Of(context)))),
                                  ]),
                                  ),
                                  if (unread > 0)
                                    Container(
                                      margin: const EdgeInsets.only(right: 6),
                                      padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
                                      decoration: BoxDecoration(color: cs.primary, borderRadius: BorderRadius.circular(10)),
                                      child: Text('$unread', style: const TextStyle(color: Colors.white, fontSize: 10, fontWeight: FontWeight.w600)),
                                    ),
                                ],
                              ),
                            ),
                            onTap: () async {
                              if (sid <= 0) return;
                              await Navigator.push(
                                context,
                                MaterialPageRoute(
                                  builder: (_) => StoreChatPage(
                                    storeId: sid,
                                    storeName: name,
                                    storeOwnerId: st?.ownerId,
                                  ),
                                ),
                              );
                              if (mounted) _load();
                            },
                          ),
                        );
                      }),
                ],
              ),
            ),
    );
  }
}
