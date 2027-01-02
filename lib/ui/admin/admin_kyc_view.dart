// ============================================================
// A2Z HORIZON — اعرف عميلك ودليل المستخدمين (Screen 16)
// مطابقة كاملة 1:1 مع Next.js (admin-portal.tsx KycAdmin + admin-users.tsx UsersTab & UserDetailSheet)
// 1) طابور طلبات التوثيق الإلزامية (لا توثيق ذاتياً)
// 2) دليل المستخدمين مع فلاتر الأدوار والتوثيق والبحث الفوري
// 3) ورقة ملف المستخدم الكاملة: الجيوب الأربعة + المعادن + الأدوار + القيود
// ============================================================

import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../../core/debounce.dart';
import '../../core/format.dart';
import '../../core/theme.dart';
import '../../data/models.dart';
import '../../state/app_state.dart';
import '../common/widgets.dart';
import '../design/a2z_feedback.dart';

/// نوع المستند المقدَّم (v17) — الرمز الخام لا يظهر للمدير
const Map<String, String> _kycDocTypeLabels = {
  'NATIONAL_ID': 'بطاقة شخصية',
  'PASSPORT': 'جواز سفر',
  'DRIVER_LICENSE': 'رخصة سواقة',
};

class AdminKycView extends StatefulWidget {
  final VoidCallback? onBack;
  const AdminKycView({super.key, this.onBack, this.initialTab = 0});

  /// v16.47.2 (تقرير وكلاء الاختبار ٢٠٢٦/١٢/٢٩): بطاقة «المستخدمون» في لوحة
  /// القيادة تفتح الدليل مباشرة — 0 = طلبات التوثيق، 1 = دليل المستخدمين.
  final int initialTab;

  @override
  State<AdminKycView> createState() => _AdminKycViewState();
}

class _AdminKycViewState extends State<AdminKycView> with SingleTickerProviderStateMixin {
  late TabController _tabController;

  @override
  void initState() {
    super.initState();
    _tabController = TabController(length: 2, vsync: this, initialIndex: widget.initialTab);
  }

  @override
  void dispose() {
    _tabController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('اعرف عميلك والمستخدمين (KYC)', style: TextStyle(fontWeight: FontWeight.w600, fontSize: 16)),
        leading: widget.onBack != null
            ? IconButton(icon: const Icon(Icons.arrow_back), onPressed: widget.onBack)
            : null,
        bottom: TabBar(
          controller: _tabController,
          // v15.4.1: الألوان من tabBarTheme الموحد — كانت بيضاء غير مرئية على الخلفية الفاتحة
          indicatorWeight: 3,
          tabs: const [
            Tab(text: 'طلبات التوثيق (KYC)'),
            Tab(text: 'دليل المستخدمين'),
          ],
        ),
      ),
      body: TabBarView(
        controller: _tabController,
        children: const [
          _KycQueueTab(),
          _UsersDirectoryTab(),
        ],
      ),
    );
  }
}

// ============================================================
// التبويب 1: طابور طلبات التوثيق (KycAdmin)
// ============================================================
class _KycQueueTab extends StatefulWidget {
  const _KycQueueTab();

  @override
  State<_KycQueueTab> createState() => _KycQueueTabState();
}

class _KycQueueTabState extends State<_KycQueueTab> {
  // مفاتيح نصية: id قد يكون uuid من الخادم أو رقماً محلياً
  final Map<String, String> _reasons = {};

  /// v16.46.3 (PERF-ROLES): طلب الخادم (طابور التوثيق) يُنشأ مرة عند التركيب
  /// ويعاد فقط عند السحب أو بعد قرار — كان FutureBuilder في build يعيد طلب
  /// GET /kyc/queue مع كل notifyListeners (استطلاع كل ٢٥ ث، كل مزامنة وحركة).
  late Future<List<Map<String, dynamic>>> _queueFuture = context.read<AppState>().adminFetchKycQueue();

  Future<void> _reload() async {
    if (!mounted) return;
    final Future<List<Map<String, dynamic>>> next = context.read<AppState>().adminFetchKycQueue();
    setState(() => _queueFuture = next);
    try {
      await next;
    } catch (_) {}
  }

  @override
  Widget build(BuildContext context) {
    final app = context.read<AppState>();

    return RefreshIndicator(
      // bump يحدّث باقي حالة التطبيق كما كان؛ _reload يعيد جلب الطابور نفسه
      // ويُبقي مؤشر السحب حتى وصول البيانات (كان يسقط فوراً قبل اكتمال الطلب).
      onRefresh: () async {
        app.bump();
        await _reload();
      },
      // v15.4.3: الخادم أولاً ثم الجهاز — عبر AppState (adminFetchKycQueue)
      child: FutureBuilder<List<Map<String, dynamic>>>(
        future: _queueFuture,
        builder: (context, snap) {
          if (snap.connectionState == ConnectionState.waiting && !snap.hasData) {
            // هيكل تحميل بدل دوّار وسط الشاشة (نفس بنية البطاقات القادمة)
            return ListView(
              padding: const EdgeInsets.all(16),
              children: const <Widget>[
                A2ZSkeleton(height: 84, radius: 16),
                SizedBox(height: 16),
                A2ZSkeletonList(count: 3),
              ],
            );
          }
          if (snap.hasError) {
            return ErrorRetryCard(label: 'تعذر تحميل طلبات التوثيق', onRetry: () {
              app.bump();
              _reload();
            });
          }
          final users = (snap.data ?? []).map(_KycRow.fromMap).toList();

          return ListView(
            padding: const EdgeInsets.all(16),
            children: [
              // لافتة الرقابة الإلزامية
              // v16.47.3 (تقرير وكلاء الهاتف ٣٠/١٢): كانت بتدرج أزرق ثابت
              // (0xFF0D47A1/0xFF1976D2) لا يتبع الوضع الليلي — مخالفة لمواصفة
              // التوحيد (ألوان hex خارج الثيم). الآن ألوان الهوية من الثيم.
              Container(
                padding: const EdgeInsets.all(14),
                decoration: BoxDecoration(
                  color: A2Z.commerceSoftOf(context),
                  borderRadius: BorderRadius.circular(16),
                  border: Border.all(color: A2Z.commerceBorderOf(context)),
                ),
                child: Row(
                  children: [
                    Icon(Icons.verified_user_rounded, size: 26, color: A2Z.commerceOf(context)),
                    SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'طلبات التوثيق (KYC) — اعتماد إداري إلزامي',
                            style: TextStyle(color: A2Z.commerceDeepOf(context), fontWeight: FontWeight.w600, fontSize: 13.5),
                          ),
                          SizedBox(height: 2),
                          Text(
                            'لا توثيق ذاتياً في A2Z إطلاقاً — الاعتماد يرفع السقوف المالية ويُخطر العميل فوراً',
                            style: TextStyle(color: A2Z.ink3Of(context), fontSize: 10.5),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 16),

              if (users.isEmpty)
                Card(
                  child: Padding(
                    padding: const EdgeInsets.symmetric(vertical: 40, horizontal: 20),
                    child: Column(
                      children: [
                        Icon(SectionHead.iconForEmoji('✅'), size: 40, color: A2Z.okOf(context)),
                        const SizedBox(height: 12),
                        const Text('لا طلبات توثيق بانتظار المراجعة', style: TextStyle(fontWeight: FontWeight.w600, fontSize: 15)),
                        const SizedBox(height: 4),
                        Text('ستظهر طلبات التوثيق هنا فور تقديمها من العملاء من صفحة الحساب', style: TextStyle(fontSize: 11.5, color: A2Z.ink3Of(context))),
                      ],
                    ),
                  ),
                )
              else
                ...users.map((u) {
                  return Card(
                    margin: const EdgeInsets.only(bottom: 14),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(16),
                      side: BorderSide(color: A2Z.lineOf(context)),
                    ),
                    child: Padding(
                      padding: const EdgeInsets.all(16),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          Row(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Container(
                                width: 44,
                                height: 44,
                                // v16.47.3: تدرج أزرق ثابت → لون الهوية من الثيم
                                // (يتبع الوضع الليلي — تقرير وكلاء الهاتف ٣٠/١٢)
                                decoration: BoxDecoration(
                                  color: A2Z.commerceOf(context),
                                  borderRadius: BorderRadius.circular(12),
                                  boxShadow: A2ZShadow.card(context),
                                ),
                                alignment: Alignment.center,
                                child: Text(
                                  u.fullName.isNotEmpty ? u.fullName.substring(0, 1) : '—',
                                  style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w600, fontSize: 18),
                                ),
                              ),
                              const SizedBox(width: 12),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(u.fullName, style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 14)),
                                    const SizedBox(height: 2),
                                    Text(u.phone, style: TextStyle(fontFamily: 'monospace', fontSize: 11, color: A2Z.ink3Of(context))),
                                    const SizedBox(height: 6),
                                    Wrap(
                                      spacing: 6,
                                      runSpacing: 4,
                                      children: [
                                        _badge(u.country, A2Z.softBgOf(context), A2Z.inkSoftOf(context)),
                                        if (u.submittedAt.isNotEmpty)
                                          _badge('قُدمّ ${u.submittedAt.split("T").first}', A2Z.softBgOf(context), A2Z.inkSoftOf(context)),
                                        if (u.local) _badge('على الجهاز', A2Z.softBgOf(context), A2Z.inkSoftOf(context)),
                                      ],
                                    ),
                                  ],
                                ),
                              ),
                            ],
                          ),
                          const Divider(height: 24),

                          // المستند + السيلفي (v17): نوع المستند ورقمه + صورة السيلفي للتحقق الحيوي
                          Row(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text('المستند المقدَّم', style: TextStyle(fontWeight: FontWeight.w600, fontSize: 11, color: A2Z.ink3Of(context))),
                                    const SizedBox(height: 6),
                                    Wrap(
                                      spacing: 6,
                                      runSpacing: 4,
                                      children: [
                                        _badge(u.docTypeLabel, A2Z.infoSoftOf(context), A2Z.primaryOf(context)),
                                        if (u.documentNumber.isNotEmpty)
                                          _badge('الرقم: ${u.documentNumber}', A2Z.softBgOf(context), A2Z.inkSoftOf(context)),
                                      ],
                                    ),
                                    if (u.documentRef.isNotEmpty && u.documentRef != '${u.documentType}:${u.documentNumber}')
                                      Padding(
                                        padding: const EdgeInsets.only(top: 6),
                                        child: Text('مرجع المستند: ${u.documentRef}', style: TextStyle(fontFamily: 'monospace', fontSize: 11, color: A2Z.ink3Of(context))),
                                      ),
                                  ],
                                ),
                              ),
                              const SizedBox(width: 12),
                              _KycSelfieBox(ref: u.selfieRef, name: u.fullName),
                            ],
                          ),
                          const SizedBox(height: 14),

                          // حقل سبب الرفض
                          TextField(
                            decoration: const InputDecoration(
                              labelText: 'سبب الرفض (اختياري — يُبلَّغ به العميل)',
                              hintText: 'مثال: صورة المستند غير واضحة أو منتهية الصلاحية',
                              border: OutlineInputBorder(),
                              isDense: true,
                            ),
                            style: const TextStyle(fontSize: 12),
                            onChanged: (val) => _reasons[u.id] = val,
                          ),
                          const SizedBox(height: 12),

                          // أزرار اتخاذ القرار
                          Row(
                            children: [
                              Expanded(
                                child: OutlinedButton.icon(
                                  style: OutlinedButton.styleFrom(
                                    foregroundColor: A2Z.destructiveOf(context),
                                    side: BorderSide(color: A2Z.destructiveOf(context)),
                                    padding: const EdgeInsets.symmetric(vertical: 12),
                                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                                  ),
                                  onPressed: () => _showReviewConfirmation(context, u, false),
                                  icon: const Icon(Icons.close, size: 16),
                                  label: const Text('رفض الطلب', style: TextStyle(fontWeight: FontWeight.w600, fontSize: 12)),
                                ),
                              ),
                              const SizedBox(width: 10),
                              Expanded(
                                flex: 2,
                                child: ElevatedButton.icon(
                                  style: ElevatedButton.styleFrom(
                                    backgroundColor: A2Z.okOf(context),
                                    foregroundColor: Theme.of(context).colorScheme.onPrimary,
                                    padding: const EdgeInsets.symmetric(vertical: 12),
                                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                                  ),
                                  onPressed: () => _showReviewConfirmation(context, u, true),
                                  icon: const Icon(Icons.verified_user_rounded, size: 16),
                                  label: const Text('توثيق (تحقق حيوي)', style: TextStyle(fontWeight: FontWeight.w600, fontSize: 12)),
                                ),
                              ),
                            ],
                          ),
                        ],
                      ),
                    ),
                  );
                }),
            ],
          );
        },
      ),
    );
  }

  void _showReviewConfirmation(BuildContext context, _KycRow u, bool approve) {
    final app = context.read<AppState>();
    final reason = _reasons[u.id];

    showModalBottomSheet(
      context: context,
      backgroundColor: Colors.transparent,
      isScrollControlled: true,
      builder: (ctx) {
        return Container(
          padding: const EdgeInsets.all(20),
          decoration: BoxDecoration(
            color: A2Z.surfaceOf(context),
            borderRadius: const BorderRadius.vertical(top: Radius.circular(24)),
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Center(
                child: Container(width: 40, height: 4, decoration: BoxDecoration(color: A2Z.lineOf(context), borderRadius: BorderRadius.circular(2))),
              ),
              const SizedBox(height: 16),
              Row(
                children: [
                  CircleAvatar(
                    radius: 20,
                    backgroundColor: approve ? A2Z.okSoftOf(context) : A2Z.badSoftOf(context),
     child: Text(approve ? '' : '', style: const TextStyle(fontSize: 18)),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          approve ? 'اعتماد توثيق «${u.fullName}»؟' : 'رفض توثيق «${u.fullName}»؟',
                          style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 15),
                        ),
                        Text(
                          approve
                              ? 'يرتفع سقفه المالي ويرقى حسابه لحساب موثّق ويُخطر فوراً'
                              : 'سيُرسل سبب الرفض للعميل ويمكنه إعادة التقديم مجدداً',
                          style: TextStyle(fontSize: 11, color: A2Z.ink3Of(context)),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
              if (!approve && reason != null && reason.isNotEmpty) ...[
                const SizedBox(height: 12),
                Container(
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(color: A2Z.badSoftOf(context), borderRadius: BorderRadius.circular(10), border: Border.all(color: A2Z.destructiveOf(context).withValues(alpha: 0.3))),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text('سبب الرفض المعتمد:', style: TextStyle(fontWeight: FontWeight.w600, fontSize: 11, color: A2Z.destructiveOf(context))),
                      const SizedBox(height: 2),
                      Text(reason, style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w700)),
                    ],
                  ),
                ),
              ],
              const SizedBox(height: 20),
              Row(
                children: [
                  Expanded(
                    child: OutlinedButton(
                      onPressed: () => Navigator.pop(ctx),
                      child: const Text('إلغاء'),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    flex: 2,
                    child: ElevatedButton(
                      style: ElevatedButton.styleFrom(
                        backgroundColor: approve ? A2Z.okOf(context) : A2Z.destructiveOf(context),
                        foregroundColor: Theme.of(context).colorScheme.onPrimary,
                      ),
                      onPressed: () async {
                        Navigator.pop(ctx);
                        final messenger = ScaffoldMessenger.of(context);
                        try {
                          // الخادم أولاً ثم الجهاز (AppState يوحّد المسارين ويعرض رسالة النتيجة)
                          final res = await app.adminReviewKyc(
                            userId: u.id,
                            approve: approve,
                            reason: reason,
                          );
                          messenger.showSnackBar(SnackBar(
                            content: Text(res.message),
                            backgroundColor: res.ok ? A2Z.okOf(context) : A2Z.destructiveOf(context),
                          ));
                          app.bump();
                          // الطابور يُعاد جلبه صراحةً (لم يعد يعاد مع كل notify)
                          _reload();
                        } catch (_) {
                          messenger.showSnackBar(SnackBar(
                            content: const Text('تعذر تنفيذ قرار التوثيق — تحقق من الاتصال وحاول مجدداً'),
                            backgroundColor: A2Z.destructiveOf(context),
                          ));
                        }
                      },
                      child: Text(approve ? 'اعتماد نهائي' : 'تأكيد الرفض', style: const TextStyle(fontWeight: FontWeight.w600)),
                    ),
                  ),
                ],
              ),
            ],
          ),
        );
      },
    );
  }

  Widget _badge(String text, Color bg, Color fg) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(color: bg, borderRadius: BorderRadius.circular(6)),
      child: Text(text, style: TextStyle(fontSize: 10, fontWeight: FontWeight.w700, color: fg)),
    );
  }
}

/// نموذج عرض موحّد لطابور التوثيق — الـ id نص (uuid من الخادم أو رقم محلي)
class _KycRow {
  final String id;
  final String fullName;
  final String phone;
  final String country;
  final String documentRef;
  final String documentType;
  final String documentNumber;
  final String selfieRef;
  final String submittedAt;
  final bool local;

  const _KycRow({
    required this.id,
    required this.fullName,
    required this.phone,
    required this.country,
    required this.documentRef,
    this.documentType = '',
    this.documentNumber = '',
    this.selfieRef = '',
    required this.submittedAt,
    this.local = false,
  });

  /// تسمية عربية لنوع المستند — الخام لا يظهر للمدير
  String get docTypeLabel =>
      _kycDocTypeLabels[documentType] ?? (documentType.isEmpty ? 'نوع المستند غير محدد' : documentType);

  factory _KycRow.fromMap(Map<String, dynamic> m) => _KycRow(
        id: m['id']?.toString() ?? '',
        fullName: m['fullName']?.toString() ?? '',
        phone: m['phone']?.toString() ?? '',
        country: m['country']?.toString() ?? '',
        documentRef: m['documentRef']?.toString() ?? '',
        documentType: m['documentType']?.toString() ?? '',
        documentNumber: m['documentNumber']?.toString() ?? '',
        selfieRef: m['selfieRef']?.toString() ?? '',
        submittedAt: m['submittedAt']?.toString() ?? '',
        local: m['local'] == true,
      );
}

/// صندوق السيلفي 120px + «فتح الصورة» بحوار أكبر (v17).
/// الخادم يخزن selfieRef كـ data URL (base64) — Image.network لا يفكّ data: على الأجهزة،
/// لذا base64 يُعرض بـ Image.memory وhttp(s) بـ Image.network مع errorBuilder في الحالتين.
class _KycSelfieBox extends StatelessWidget {
  final String ref;
  final String name;
  const _KycSelfieBox({required this.ref, required this.name});

  bool get _hasImage => ref.trim().isNotEmpty;

  static Uint8List? _decodeDataUrl(String r) {
    if (!r.startsWith('data:')) return null;
    final idx = r.indexOf('base64,');
    if (idx < 0) return null;
    try {
      return base64Decode(r.substring(idx + 7).replaceAll(RegExp(r'\s'), ''));
    } catch (_) {
      return null;
    }
  }

  /// الصورة نفسها بأي مقاس — مشتركة بين الصندوق والحوار
  static Widget imageFor(BuildContext context, String ref, {BoxFit fit = BoxFit.cover}) {
    final r = ref.trim();
    Widget fallback() => Container(
          color: A2Z.infoSoftOf(context),
          alignment: Alignment.center,
          child: Icon(Icons.person_off_rounded, color: A2Z.primaryOf(context), size: 28),
        );
    final bytes = _decodeDataUrl(r);
    if (bytes != null) {
      return Image.memory(bytes, fit: fit, gaplessPlayback: true, errorBuilder: (_, __, ___) => fallback());
    }
    if (r.startsWith('http://') || r.startsWith('https://')) {
      return Image.network(r, fit: fit, errorBuilder: (_, __, ___) => fallback());
    }
    return fallback();
  }

  void _open(BuildContext context) {
    showDialog<void>(
      context: context,
      builder: (ctx) => Dialog(
        backgroundColor: Colors.transparent,
        insetPadding: const EdgeInsets.all(16),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ClipRRect(
              borderRadius: BorderRadius.circular(16),
              child: InteractiveViewer(
                maxScale: 4,
                child: ConstrainedBox(
                  constraints: BoxConstraints(maxHeight: MediaQuery.of(ctx).size.height * 0.7),
                  child: imageFor(context, ref),
                ),
              ),
            ),
            const SizedBox(height: 10),
            Text('سيلفي التحقق الحيوي — $name', textAlign: TextAlign.center, style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w600, fontSize: 12)),
            const SizedBox(height: 4),
            TextButton.icon(
              onPressed: () => Navigator.pop(ctx),
              icon: const Icon(Icons.close_rounded, size: 18),
              label: const Text('إغلاق', style: TextStyle(color: Colors.white)),
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Semantics(
          image: true,
          label: _hasImage ? 'سيلفي التحقق الحيوي لـ $name' : 'لا صورة سيلفي مرفقة',
          child: Container(
            width: 120,
            height: 120,
            clipBehavior: Clip.antiAlias,
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(14),
              border: Border.all(color: A2Z.lineOf(context)),
            ),
            child: _hasImage
                ? imageFor(context, ref)
                : Container(
                    color: A2Z.softBgOf(context),
                    alignment: Alignment.center,
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(Icons.no_photography_outlined, color: A2Z.ink3Of(context), size: 26),
                        const SizedBox(height: 4),
                        Text('لا صورة', style: TextStyle(fontSize: 10, color: A2Z.inkSoftOf(context), fontWeight: FontWeight.w700)),
                      ],
                    ),
                  ),
          ),
        ),
        if (_hasImage)
          TextButton.icon(
            onPressed: () => _open(context),
            style: TextButton.styleFrom(foregroundColor: A2Z.primaryOf(context), minimumSize: const Size(44, 44), padding: const EdgeInsets.symmetric(horizontal: 8)), // QA: هدف لمسي 44
            icon: const Icon(Icons.zoom_in_rounded, size: 16),
            label: const Text('فتح الصورة', style: TextStyle(fontWeight: FontWeight.w600, fontSize: 11.5)),
          ),
      ],
    );
  }
}

// ============================================================
// التبويب 2: دليل المستخدمين والبحث الفوري (UsersTab)
// ============================================================
class _UsersDirectoryTab extends StatefulWidget {
  const _UsersDirectoryTab();

  @override
  State<_UsersDirectoryTab> createState() => _UsersDirectoryTabState();
}

class _UsersDirectoryTabState extends State<_UsersDirectoryTab> {
  String _search = '';
  String _roleFilter = 'ALL';
  String _kycFilter = 'ALL';

  /// v16.46.3 (PERF-ROLES): البحث في الدليل يُفلِّر كل المستخدمين مع كل حرف —
  /// مراوغة ٣٥٠ مللي ثانية تمنع إعادة التصفية والبناء مع كل ضغطة مفتاح.
  final Debouncer _d = Debouncer();

  /// دليل المستخدمين يُستعلم مرة عند التركيب ويعاد فقط عند السحب — كان
  /// FutureBuilder في build يعيد استعلام كل المستخدمين مع كل notify (كل ٢٥ ث).
  late Future<List<User>> _usersFuture = context.read<AppState>().repo.users();

  Future<void> _reload() async {
    if (!mounted) return;
    final Future<List<User>> next = context.read<AppState>().repo.users();
    setState(() => _usersFuture = next);
    try {
      await next;
    } catch (_) {}
  }

  @override
  void dispose() {
    _d.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final app = context.read<AppState>();

    return RefreshIndicator(
      // bump يحدّث باقي حالة التطبيق كما كان؛ _reload يعيد جلب الدليل نفسه
      // ويُبقي مؤشر السحب حتى وصول البيانات.
      onRefresh: () async {
        app.bump();
        await _reload();
      },
      child: FutureBuilder<List<User>>(
        future: _usersFuture,
        builder: (context, snap) {
          if (snap.connectionState == ConnectionState.waiting && !snap.hasData) {
            // هيكل تحميل يشبه بنية الدليل (إحصاءات + صفوف) بدل دوّار
            return ListView(
              padding: const EdgeInsets.all(16),
              children: const <Widget>[
                A2ZSkeleton(height: 56, radius: 14),
                SizedBox(height: 16),
                A2ZSkeletonList(count: 4),
              ],
            );
          }
          if (snap.hasError) {
            return ErrorRetryCard(label: 'تعذر تحميل دليل المستخدمين', error: snap.error, onRetry: () {
              app.bump();
              _reload();
            });
          }
          final allUsers = snap.data ?? [];

          // الفلترة الفورية
          final filtered = allUsers.where((u) {
            if (_roleFilter != 'ALL' && u.role != _roleFilter) return false;
            if (_kycFilter != 'ALL') {
              if (_kycFilter == 'VERIFIED' && !u.isVerified) return false;
              if (_kycFilter == 'SUBMITTED' && !u.isSubmitted) return false;
              if (_kycFilter == 'PENDING' && !u.isPending) return false;
              if (_kycFilter == 'REJECTED' && !u.isRejected) return false;
            }
            if (_search.trim().isNotEmpty) {
              final q = _search.trim().toLowerCase();
              return u.name.toLowerCase().contains(q) || u.phone.contains(q);
            }
            return true;
          }).toList();

          final statsTotal = allUsers.length;
          final statsVerified = allUsers.where((u) => u.isVerified).length;
          final statsSubmitted = allUsers.where((u) => u.isSubmitted).length;
          final statsAdmins = allUsers.where((u) => u.role == 'ADMIN').length;

          // v16.46.3 (PERF-ROLES): CustomScrollView + SliverList.builder — كانت
          // ListView(children: filtered.map(…)) تبني كل بطاقات المستخدمين (قد
          // يكونون مئات) مع كل حرف بحث؛ الآن يُبنى المرئي فقط.
          return CustomScrollView(
            slivers: [
              SliverPadding(
                padding: const EdgeInsets.all(16),
                sliver: SliverToBoxAdapter(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      // P3-12 (UX): توضيح مصدر الأرقام — هذا الدليل من قاعدة
                      // بيانات هذا الجهاز، وأرقام مركز القيادة من الخادم عند الاتصال.
                      Text(
                        'أرقام هذا الدليل من قاعدة بيانات هذا الجهاز — قد تختلف عن مركز القيادة عند الاتصال بالخادم',
                        style: TextStyle(fontSize: 10.5, color: A2Z.ink3Of(context)),
                      ),
                      const SizedBox(height: 8),
                      // إحصاءات المستخدمين المصغرة (MiniStats)
                      Row(
                        children: [
                          _statCard('إجمالي المستخدمين', '$statsTotal', '👥', A2Z.primaryOf(context)),
                          const SizedBox(width: 8),
                          _statCard('موثّقون (KYC)', '$statsVerified', '✅', A2Z.okOf(context)),
                        ],
                      ),
                      const SizedBox(height: 8),
                      Row(
                        children: [
                          _statCard('قيد المراجعة', '$statsSubmitted', '⏳', A2Z.warnOf(context)),
                          const SizedBox(width: 8),
                          _statCard('مديرو المنصة', '$statsAdmins', '🛡️', A2Z.primaryOf(context)),
                        ],
                      ),
                      const SizedBox(height: 14),

                      // شريط البحث
                      TextField(
                        decoration: InputDecoration(
                          prefixIcon: const Icon(Icons.search, size: 20),
                          hintText: 'بحث بالاسم أو رقم الهاتف…',
                          border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
                          filled: true,
                          fillColor: A2Z.surfaceOf(context),
                          isDense: true,
                        ),
                        style: const TextStyle(fontSize: 13),
                        onChanged: (v) {
                          // المسح فوري — لا ينتظر فترة الهدوء
                          if (v.trim().isEmpty) {
                            _d.cancel();
                            if (mounted) setState(() => _search = '');
                            return;
                          }
                          _d(() {
                            if (mounted) setState(() => _search = v);
                          });
                        },
                      ),
                      const SizedBox(height: 10),

                      // فلاتر الأدوار — v16.45 QA: شرائح أفقية → قائمة منسدلة واحدة
                      DropdownButtonFormField<String>(
                        key: ValueKey('kyc-role-$_roleFilter'),
                        initialValue: _roleFilter,
                        isExpanded: true,
                        borderRadius: BorderRadius.circular(14),
                        decoration: InputDecoration(
                          labelText: 'فلتر الدور',
                          prefixIcon: const Icon(Icons.groups_rounded, size: 18),
                          filled: true,
                          fillColor: A2Z.softBgOf(context),
                          border: OutlineInputBorder(borderRadius: BorderRadius.circular(14)),
                        ),
                        items: [
                          DropdownMenuItem(
                            value: 'ALL',
                            child: Row(children: [
                              const Icon(Icons.list_alt_rounded, size: 17),
                              const SizedBox(width: 8),
                              Expanded(child: Text('كل الأدوار')),
                            ]),
                          ),
                          DropdownMenuItem(
                            value: 'CLIENT',
                            child: Row(children: [
                              const Icon(Icons.person_rounded, size: 17),
                              const SizedBox(width: 8),
                              Expanded(child: Text('العملاء')),
                            ]),
                          ),
                          DropdownMenuItem(
                            value: 'ADMIN',
                            child: Row(children: [
                              const Icon(Icons.admin_panel_settings_rounded, size: 17),
                              const SizedBox(width: 8),
                              Expanded(child: Text('المديرون')),
                            ]),
                          ),
                        ],
                        onChanged: (v) {
                          if (v == null) return;
                          setState(() => _roleFilter = v);
                        },
                      ),
                      const SizedBox(height: 6),

                      // فلاتر التوثيق — v16.45 QA: شرائح أفقية → قائمة منسدلة واحدة
                      DropdownButtonFormField<String>(
                        key: ValueKey('kyc-status-$_kycFilter'),
                        initialValue: _kycFilter,
                        isExpanded: true,
                        borderRadius: BorderRadius.circular(14),
                        decoration: InputDecoration(
                          labelText: 'فلتر حالة التوثيق',
                          prefixIcon: const Icon(Icons.fact_check_rounded, size: 18),
                          filled: true,
                          fillColor: A2Z.softBgOf(context),
                          border: OutlineInputBorder(borderRadius: BorderRadius.circular(14)),
                        ),
                        items: [
                          DropdownMenuItem(
                            value: 'ALL',
                            child: Row(children: [
                              const Icon(Icons.list_alt_rounded, size: 17),
                              const SizedBox(width: 8),
                              Expanded(child: Text('كل الحالات')),
                            ]),
                          ),
                          DropdownMenuItem(
                            value: 'VERIFIED',
                            child: Row(children: [
                              const Icon(Icons.verified_rounded, size: 17),
                              const SizedBox(width: 8),
                              Expanded(child: Text('موثّق')),
                            ]),
                          ),
                          DropdownMenuItem(
                            value: 'SUBMITTED',
                            child: Row(children: [
                              const Icon(Icons.hourglass_top_rounded, size: 17),
                              const SizedBox(width: 8),
                              Expanded(child: Text('قيد المراجعة')),
                            ]),
                          ),
                          DropdownMenuItem(
                            value: 'PENDING',
                            child: Row(children: [
                              const Icon(Icons.schedule_rounded, size: 17),
                              const SizedBox(width: 8),
                              Expanded(child: Text('بانتظار')),
                            ]),
                          ),
                          DropdownMenuItem(
                            value: 'REJECTED',
                            child: Row(children: [
                              const Icon(Icons.cancel_outlined, size: 17),
                              const SizedBox(width: 8),
                              Expanded(child: Text('مرفوض')),
                            ]),
                          ),
                        ],
                        onChanged: (v) {
                          if (v == null) return;
                          setState(() => _kycFilter = v);
                        },
                      ),
                      const SizedBox(height: 12),

                      ],
                  ),
                ),
              ),
              // قائمة المستخدمين
              if (filtered.isEmpty)
                SliverToBoxAdapter(
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 16),
                    child: Card(
                      child: Padding(
                        padding: const EdgeInsets.all(32),
                        child: Center(
                          child: Text('لا نتائج مطابقة — جرّب تغيير البحث أو الفلاتر', style: TextStyle(fontSize: 12, color: A2Z.ink3Of(context))),
                        ),
                      ),
                    ),
                  ),
                )
              else
                SliverPadding(
                  padding: const EdgeInsets.symmetric(horizontal: 16),
                  sliver: SliverList.builder(
                    itemCount: filtered.length,
                    itemBuilder: (BuildContext context, int i) => _userTile(filtered[i]),
                  ),
                ),
            ],
          );
        },
      ),
    );
  }

  /// بلاطة مستخدم واحدة (تُبنى كسلاسل كسول: المرئي فقط)
  Widget _userTile(User u) {
    return Card(
      margin: const EdgeInsets.only(bottom: 8),
      child: ListTile(
        contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 4),
        leading: CircleAvatar(
          radius: 20,
          backgroundColor: u.role == 'ADMIN' ? A2Z.primaryOf(context).withValues(alpha: 0.14) : A2Z.infoSoftOf(context),
          child: Text(
            u.name.isNotEmpty ? u.name.substring(0, 1) : '—',
            style: TextStyle(
              fontWeight: FontWeight.w600,
              color: u.role == 'ADMIN' ? A2Z.primaryOf(context) : A2Z.infoOf(context),
            ),
          ),
        ),
        title: Row(
          children: [
            Flexible(
              child: Text(
                u.name,
                style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 13),
                overflow: TextOverflow.ellipsis,
              ),
            ),
            const SizedBox(width: 6),
            _kycStatusPill(u.kyc),
          ],
        ),
        subtitle: Text(
          '${u.phone} • ${u.country} • ${u.role == "ADMIN" ? "مدير" : "عميل"}',
          style: TextStyle(fontSize: 11, color: A2Z.ink3Of(context)),
        ),
        trailing: ElevatedButton(
          style: ElevatedButton.styleFrom(
            backgroundColor: A2Z.softBgOf(context),
            foregroundColor: A2Z.primaryOf(context),
            elevation: 0,
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
            // QA: كان Size.zero + shrinkWrap (هدف لمسي ~28dp) → 44dp
            minimumSize: const Size(44, 44),
            tapTargetSize: MaterialTapTargetSize.padded,
          ),
          onPressed: () => _showUserDetailSheet(context, u.id),
          child: const Text('عرض', style: TextStyle(fontSize: 11, fontWeight: FontWeight.w600)),
        ),
      ),
    );
  }

  void _showUserDetailSheet(BuildContext context, int userId) {
    final app = context.read<AppState>();

    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (ctx) {
        return DraggableScrollableSheet(
          initialChildSize: 0.85,
          minChildSize: 0.5,
          maxChildSize: 0.95,
          builder: (_, scrollController) {
            return Container(
              decoration: BoxDecoration(
                color: A2Z.surfaceOf(context),
                borderRadius: const BorderRadius.vertical(top: Radius.circular(24)),
              ),
              child: FutureBuilder<AdminUserDetail>(
                future: app.repo.adminUserDetail(userId),
                builder: (context, snap) {
                  if (!snap.hasData) return const LoadingView(label: 'جارٍ فتح ملف المستخدم…');
                  final d = snap.data!;
                  final u = d.user;

                  return ListView(
                    controller: scrollController,
                    padding: const EdgeInsets.all(20),
                    children: [
                      Center(
                        child: Container(width: 40, height: 4, decoration: BoxDecoration(color: A2Z.lineOf(context), borderRadius: BorderRadius.circular(2))),
                      ),
                      const SizedBox(height: 14),

                      // هيدر البطاقة الشخصية
                      Container(
                        padding: const EdgeInsets.all(16),
                        decoration: BoxDecoration(
                          gradient: LinearGradient(
                            colors: [A2Z.infoSoftOf(context), A2Z.softBgOf(context)],
                            begin: Alignment.topRight,
                            end: Alignment.bottomLeft,
                          ),
                          borderRadius: BorderRadius.circular(16),
                          border: Border.all(color: A2Z.lineOf(context)),
                        ),
                        child: Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            CircleAvatar(
                              radius: 26,
                              backgroundColor: u.role == 'ADMIN' ? A2Z.primaryOf(context) : A2Z.infoOf(context),
                              child: Text(
                                u.name.isNotEmpty ? u.name.substring(0, 1) : '—',
                                style: TextStyle(color: Theme.of(context).colorScheme.onPrimary, fontWeight: FontWeight.w600, fontSize: 22),
                              ),
                            ),
                            const SizedBox(width: 14),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Row(
                                    children: [
                                      Expanded(
                                        child: Text(
                                          u.name,
                                          style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 15),
                                        ),
                                      ),
                                      _kycStatusPill(u.kyc),
                                    ],
                                  ),
                                  const SizedBox(height: 2),
                                  Text(u.phone, style: TextStyle(fontFamily: 'monospace', fontSize: 11, color: A2Z.ink3Of(context))),
                                  const SizedBox(height: 8),
                                  Wrap(
                                    spacing: 6,
                                    runSpacing: 4,
                                    children: [
                                      _pill('الدولة: ${u.country}'),
                                      _pill('الصفة: ${u.role == "ADMIN" ? "مدير" : "عميل"}'),
                                      _pill('${Money.fmtInt(d.ordersCount)} طلباً'),
                                      _pill('انضم ${u.createdAt.split("T").first}'),
                                    ],
                                  ),
                                ],
                              ),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(height: 16),

                      // المحافظ والجيوب
                      const SectionHead(icon: '💼', title: 'المحافظ والجيوب الأربعة', sub: 'أرصدة النقد والمعادن المحفوظة'),
                      ...d.wallets.map((w) {
                        final pockets = (w['pockets'] as List<Map<String, Object?>>?) ?? [];
                        return Card(
                          margin: const EdgeInsets.only(top: 8),
                          child: Padding(
                            padding: const EdgeInsets.all(14),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.stretch,
                              children: [
                                Row(
                                  children: [
                                    const Icon(Icons.account_balance_wallet_outlined, size: 18, color: A2Z.primary),
                                    const SizedBox(width: 8),
                                    Text(
                                      (w['merchantName'] as String?) ?? 'محفظة الحساب الشخصية',
                                      style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 13),
                                    ),
                                  ],
                                ),
                                const SizedBox(height: 12),
                                GridView.count(
                                  crossAxisCount: 2,
                                  shrinkWrap: true,
                                  physics: const NeverScrollableScrollPhysics(),
                                  childAspectRatio: 2.3,
                                  mainAxisSpacing: 8,
                                  crossAxisSpacing: 8,
                                  children: pockets.map((p) {
                                    final pNum = p['pocketNumber'] as String;
                                    if (pNum == 'POCKET_4') {
                                      final g = p['goldGrams'] as double? ?? 0.0;
                                      final s = p['silverGrams'] as double? ?? 0.0;
                                      return Container(
                                        padding: const EdgeInsets.all(8),
                                        decoration: BoxDecoration(color: A2Z.warnSoftOf(context), borderRadius: BorderRadius.circular(10), border: Border.all(color: A2Z.warnOf(context).withValues(alpha: 0.35))),
                                        child: Column(
                                          mainAxisAlignment: MainAxisAlignment.center,
                                          children: [
           Text('خزنة المعادن ', style: TextStyle(fontSize: 10, fontWeight: FontWeight.w700, color: A2Z.warnOf(context))),
                                            Text('${g.toStringAsFixed(2)}g ذهب • ${s.toStringAsFixed(2)}g فضة', style: TextStyle(fontSize: 11, fontWeight: FontWeight.w600, color: A2Z.warnOf(context))),
                                          ],
                                        ),
                                      );
                                    }
                                    final cur = (p['currency'] as String?) ?? 'YER';
                                    final bal = (p['cashBalance'] as int?) ?? 0;
                                    return Container(
                                      padding: const EdgeInsets.all(8),
                                      decoration: BoxDecoration(color: A2Z.softBgOf(context), borderRadius: BorderRadius.circular(10), border: Border.all(color: A2Z.lineOf(context))),
                                      child: Column(
                                        mainAxisAlignment: MainAxisAlignment.center,
                                        children: [
                                          Text('جيب $cur', style: TextStyle(fontSize: 10, color: A2Z.ink3Of(context), fontWeight: FontWeight.w700)),
                                          Text(Money.fmt(bal, withSymbol: true, cur: cur), style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: A2Z.inkOf(context))),
                                        ],
                                      ),
                                    );
                                  }).toList(),
                                ),
                              ],
                            ),
                          ),
                        );
                      }),
                      const SizedBox(height: 16),

                      // الأدوار التجارية إن وجدت
                      if (d.merchantRoles.isNotEmpty) ...[
            const SectionHead(icon: '', title: 'الأدوار التجارية', sub: 'الربط بمراكز وفروع المتاجر'),
                        ...d.merchantRoles.map((mr) => Card(
                              margin: const EdgeInsets.only(top: 6),
                              child: ListTile(
                                dense: true,
                                leading: const Icon(Icons.storefront, color: A2Z.primary),
                                title: Text((mr['merchantName'] as String?) ?? 'متجر', style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 12)),
                                subtitle: Text('الصفة: ${mr["role"]} • المدينة: ${mr["city"]}', style: TextStyle(fontSize: 10.5, color: A2Z.ink3Of(context))),
                              ),
                            )),
                        const SizedBox(height: 16),
                      ],

                      // آخر 5 قيود محاسبية
                      const SectionHead(icon: '📒', title: 'آخر 5 قيود محاسبية في الدفتر', sub: 'سجل القيود المزدوجة الخاصة بالمستخدم'),
                      if (d.entries.isEmpty)
                        Padding(padding: const EdgeInsets.all(12), child: Text('لا توجد قيود مسجلة بعد', style: TextStyle(fontSize: 11, color: A2Z.ink3Of(context))))
                      else
                        ...d.entries.map((e) => Card(
                              margin: const EdgeInsets.only(top: 6),
                              child: Padding(
                                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                                child: Row(
                                  children: [
                                    Container(
                                      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                                      decoration: BoxDecoration(color: A2Z.softBgOf(context), borderRadius: BorderRadius.circular(4)),
                                      child: Text(e['entryNumber'] as String, style: TextStyle(fontFamily: 'monospace', fontWeight: FontWeight.w700, fontSize: 10, color: A2Z.primaryOf(context))),
                                    ),
                                    const SizedBox(width: 8),
                                    Expanded(
                                      child: Column(
                                        crossAxisAlignment: CrossAxisAlignment.start,
                                        children: [
                                          Text(e['operation'] as String, style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 11.5)),
                                          Text(e['description'] as String, style: TextStyle(fontSize: 9.5, color: A2Z.ink3Of(context)), maxLines: 1, overflow: TextOverflow.ellipsis),
                                        ],
                                      ),
                                    ),
                                    Text(
                                      Money.fmt((e['amountFrom'] as int?) ?? 0, withSymbol: true, cur: (e['currencyFrom'] as String?) ?? 'YER'),
                                      style: TextStyle(fontWeight: FontWeight.w600, fontSize: 11.5, color: A2Z.inkOf(context)),
                                    ),
                                  ],
                                ),
                              ),
                            )),
                      const SizedBox(height: 20),

                      ElevatedButton(
                        style: ElevatedButton.styleFrom(backgroundColor: A2Z.softBgOf(context), foregroundColor: A2Z.inkOf(context)),
                        onPressed: () => Navigator.pop(ctx),
                        child: const Text('إغلاق ملف المستخدم', style: TextStyle(fontWeight: FontWeight.w600)),
                      ),
                    ],
                  );
                },
              ),
            );
          },
        );
      },
    );
  }

  Widget _statCard(String label, String value, String icon, Color color) {
    return Expanded(
      child: Container(
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(color: A2Z.surfaceOf(context), borderRadius: BorderRadius.circular(14), border: Border.all(color: A2Z.lineOf(context))),
        child: Row(
          children: [
            Icon(SectionHead.iconForEmoji(icon), size: 22, color: color), // QA: أيقونة Material بدل إيموجي
            const SizedBox(width: 10),
            Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(value, style: TextStyle(fontWeight: FontWeight.w600, fontSize: 16, color: color)),
                Text(label, style: TextStyle(fontSize: 10, color: A2Z.ink3Of(context), fontWeight: FontWeight.w700)),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _kycStatusPill(String status) {
    Color bg;
    Color fg;
    String label;
    if (status == 'VERIFIED') {
      bg = A2Z.okSoftOf(context);
      fg = A2Z.okOf(context);
      label = 'موثّق';
    } else if (status == 'SUBMITTED') {
      bg = A2Z.warnSoftOf(context);
      fg = A2Z.warnOf(context);
      label = 'قيد المراجعة';
    } else if (status == 'REJECTED') {
      bg = A2Z.badSoftOf(context);
      fg = A2Z.destructiveOf(context);
      label = 'مرفوض';
    } else {
      bg = A2Z.softBgOf(context);
      fg = A2Z.inkSoftOf(context);
      label = 'بانتظار';
    }
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
      decoration: BoxDecoration(color: bg, borderRadius: BorderRadius.circular(12)),
      child: Text(label, style: TextStyle(fontSize: 9.5, fontWeight: FontWeight.w600, color: fg)),
    );
  }

  Widget _pill(String text) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(color: A2Z.softBgOf(context), borderRadius: BorderRadius.circular(6), border: Border.all(color: A2Z.lineOf(context))),
      child: Text(text, style: TextStyle(fontSize: 10, fontWeight: FontWeight.w700, color: A2Z.inkSoftOf(context))),
    );
  }
}
