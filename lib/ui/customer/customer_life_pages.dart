// ============================================================
// A2Z HORIZON — صفحات العميل الحياتية: العائلة • الفواتير
// ============================================================
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';
import '../../core/debounce.dart';
import '../../core/format.dart';
import '../../core/pay_pin.dart';
import '../../core/theme.dart';
import '../../data/models.dart';
import '../../state/app_state.dart';
import '../common/widgets.dart';
import '../design/a2z_feedback.dart';

// ==================== مساعدات بصرية وثيم الفواتير والعائلة ====================
const Map<String, String> _serviceIcons = {
  'كهرباء': '⚡',
  'مياه': '💧',
  'إنترنت': '🌐',
  'اتصالات': '📞',
  'غاز': '🔥',
};

String _svcIcon(String category) => _serviceIcons[category] ?? '🧾';

/// أيقونات فئات الفواتير (Material) — تكمل SectionHead.iconForEmoji محلياً
/// للفئات التي لم تُضف إلى الماسح المركزي بعد (💧/📞/🔥)؛ ما عداها يمر بالمسار المركزي.
const Map<String, IconData> _serviceIconData = {
  'كهرباء': Icons.bolt_rounded,
  'مياه': Icons.water_drop_rounded,
  'إنترنت': Icons.language_rounded,
  'اتصالات': Icons.phone_in_talk_rounded,
  'غاز': Icons.local_fire_department_rounded,
};

IconData _svcIconData(String category) =>
    _serviceIconData[category] ?? SectionHead.iconForEmoji(_svcIcon(category));

/// v16.40 (قاعدة الهوية): تدرجات أيقونات الفئات وُحّدت على عائلات هوية A2Z
/// بدل لوحة Tailwind الدخيلة (كهرماني/برتقالي/سماوي/بنفسجي/تيك/روز) — كل
/// فئة بدرجة من الهوية: الكهرباء ذهب (D4AF37→AA771C)، المياء أزرق ملكي
/// فاتح (1976D2→1565C0)، الإنترنت كحلي عميق (0D47A1→0A1F44)، الاتصالات
/// أخضر الهوية (2E7D32→درجة أدكن منه)، الغاز أحمر الهوية (C62828→درجة أدكن).
const Map<String, List<Color>> _serviceGradients = {
  'كهرباء': [Color(0xFFD4AF37), Color(0xFFAA771C)],
  'مياه': [Color(0xFF1976D2), Color(0xFF1565C0)],
  'إنترنت': [Color(0xFF0D47A1), Color(0xFF0A1F44)],
  'اتصالات': [Color(0xFF2E7D32), Color(0xFF1B5E20)],
  'غاز': [Color(0xFFC62828), Color(0xFF8E1B1B)],
};

List<Color> _svcGrad(String category) =>
    _serviceGradients[category] ??
    [const Color(0xFF94A3B8), const Color(0xFF475569)];

/// رسالة خطأ ودية للمستخدم: يعرض نص الاستثناء فقط إذا كان رسالة نظام عربية، وإلا رسالة عامة
String _friendlyError(
  Object e, {
  String fallback = 'تعذر إتمام العملية — حاول مرة أخرى',
}) {
  final msg = e.toString().replaceFirst('Exception: ', '').trim();
  final isSystemMessage =
      RegExp(r'[\u0600-\u06FF]').hasMatch(msg) && msg.length <= 160;
  return isSystemMessage ? msg : fallback;
}

// ==================== 10. مركز العائلة والحسابات الفرعية ====================
class FamilyPage extends StatefulWidget {
  const FamilyPage({super.key});

  @override
  State<FamilyPage> createState() => _FamilyPageState();
}

class _FamilyPageState extends State<FamilyPage> {
  bool _showCreate = false;
  final _groupNameCtrl = TextEditingController();
  int? _addMemberGroupId;
  final _memberPhoneCtrl = TextEditingController();
  bool _busy = false;

  @override
  void dispose() {
    _groupNameCtrl.dispose();
    _memberPhoneCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final app = context.watch<AppState>();
    final me = app.me!;

    return Scaffold(
      appBar: AppBar(
        title: const Text('مركز العائلة'),
        actions: [
          IconButton(
            tooltip: 'تحديث',
            icon: const Icon(Icons.refresh),
            onPressed: () => app.bump(),
          ),
        ],
      ),
      body: RefreshIndicator(
        onRefresh: () async => app.bump(),
        child: ListView(
          padding: const EdgeInsets.all(16),
          children: [
            // ترويسة رئيسية مطابقة لـ SectionHead في Next.js
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                const Expanded(
                  child: SectionHead(
                    icon: '👨‍👩‍👧',
                    title: 'مركز العائلة',
                    sub:
                        'أطعم أفراد عائلتك في أي دولة — ضمن سقف شهري مريح وواضح',
                  ),
                ),
                OutlinedButton.icon(
                  onPressed: () => setState(() => _showCreate = !_showCreate),
                  icon: const Icon(Icons.add, size: 18),
                  label: const Text(
                    '+ مجموعة عائلية',
                    style: TextStyle(fontWeight: FontWeight.w600, fontSize: 12),
                  ),
                  style: OutlinedButton.styleFrom(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: 8,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),

            // كارت إنشاء مجموعة جديدة عند النقر
            if (_showCreate) ...[
              Container(
                margin: const EdgeInsets.only(bottom: 16),
                padding: const EdgeInsets.all(16),
                decoration: BoxDecoration(
                  color: A2Z.surfaceOf(context),
                  borderRadius: BorderRadius.circular(20),
                  border: Border.all(
                    color: A2Z.primaryOf(context).withValues(alpha: 0.3),
                  ),
                  boxShadow: A2ZShadow.card(context),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    const SectionHead(
                      icon: '',
                      title: 'مجموعة عائلية جديدة',
                      sub: 'أنشئ مجموعتك وأضف أفراد عائلتك في أي دولة',
                    ),
                    const SizedBox(height: 10),
                    TextField(
                      controller: _groupNameCtrl,
                      decoration: const InputDecoration(
                        labelText: 'اسم المجموعة',
                        hintText: 'عائلة اليماني / عائلة الأفق',
                        prefixIcon: Icon(Icons.family_restroom),
                      ),
                    ),
                    const SizedBox(height: 12),
                    FilledButton(
                      onPressed: _busy
                          ? null
                          : () async {
                              final name = _groupNameCtrl.text.trim();
                              if (name.isEmpty) {
                                toast(
                                  context,
                                  'يرجى إدخال اسم المجموعة',
                                  error: true,
                                );
                                return;
                              }
                              setState(() => _busy = true);
                              try {
                                await app.repo.createFamily(me.id, name);
                                if (!context.mounted) return;
                                setState(() {
                                  _showCreate = false;
                                  _groupNameCtrl.clear();
                                  _busy = false;
                                });
                                toast(
                                  context,
                                  'أُنشئت المجموعة العائلية بنجاح',
                                );
                                app.bump();
                              } catch (e) {
                                if (!context.mounted) return;
                                setState(() => _busy = false);
                                toast(context, _friendlyError(e), error: true);
                              }
                            },
                      child: _busy
                          ? SizedBox(
                              width: 18,
                              height: 18,
                              child: CircularProgressIndicator(
                                strokeWidth: 2,
                                color: Theme.of(context).colorScheme.onPrimary,
                              ),
                            )
                          : const Text('إنشاء المجموعة'),
                    ),
                  ],
                ),
              ),
            ],

            // جلب المجموعات العائلية
            FutureBuilder<FamilyGroup?>(
              future: app.repo.myFamilyGroup(me.id),
              builder: (context, snapGroup) {
                if (snapGroup.hasError) {
                  return Padding(
                    padding: const EdgeInsets.symmetric(vertical: 16),
                    child: ErrorRetryCard(
                      label: 'تعذر تحميل المجموعة العائلية',
                      onRetry: () => app.bump(),
                    ),
                  );
                }
                if (snapGroup.connectionState == ConnectionState.waiting &&
                    !snapGroup.hasData) {
                  // v16.46.3: هيكل بطاقة بدل الدوار — بطاقة المجموعة معروفة الشكل
                  return const Padding(
                    padding: EdgeInsets.symmetric(vertical: 40),
                    child: A2ZSkeleton(height: 110, radius: 20),
                  );
                }
                final group = snapGroup.data;
                if (group == null) {
                  return Container(
                    padding: const EdgeInsets.all(24),
                    decoration: BoxDecoration(
                      color: A2Z.surfaceOf(context),
                      borderRadius: BorderRadius.circular(20),
                      border: Border.all(color: A2Z.lineOf(context)),
                    ),
                    child: Column(
                      children: [
                        Icon(
                          Icons.family_restroom_rounded,
                          size: 48,
                          color: A2Z.primaryOf(context),
                        ),
                        const SizedBox(height: 10),
                        const Text(
                          'لا توجد مجموعات عائلية بعد',
                          style: TextStyle(
                            fontWeight: FontWeight.w600,
                            fontSize: 16,
                          ),
                        ),
                        const SizedBox(height: 6),
                        Text(
                          'أنشئ مجموعتك وأضف أفراد عائلتك في أي دولة ثم غذِّ محافظهم من هنا',
                          textAlign: TextAlign.center,
                          style: TextStyle(
                            fontSize: 12,
                            color: A2Z.ink3Of(context),
                          ),
                        ),
                        const SizedBox(height: 16),
                        FilledButton.icon(
                          onPressed: () => setState(() => _showCreate = true),
                          icon: const Icon(Icons.add),
                          label: const Text('إنشاء مجموعة عائلية الآن'),
                        ),
                      ],
                    ),
                  );
                }

                // المجموعة موجودة
                final isHead = group.headUserId == me.id;
                return Container(
                  padding: const EdgeInsets.all(16),
                  decoration: BoxDecoration(
                    color: A2Z.surfaceOf(context),
                    borderRadius: BorderRadius.circular(20),
                    border: Border.all(color: A2Z.lineOf(context)),
                    boxShadow: A2Z.shadowCardOf(context),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      // رأس كارت المجموعة
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          Row(
                            children: [
                              Container(
                                width: 44,
                                height: 44,
                                decoration: BoxDecoration(
                                  gradient: const LinearGradient(
                                    colors: [
                                      Color(0xFF1E88E5),
                                      Color(0xFF0D47A1),
                                    ],
                                    begin: Alignment.topLeft,
                                    end: Alignment.bottomRight,
                                  ),
                                  borderRadius: BorderRadius.circular(14),
                                  boxShadow: A2ZShadow.card(context),
                                ),
                                alignment: Alignment.center,
                                child: const Icon(
                                  Icons.family_restroom_rounded,
                                  size: 22,
                                  color: Colors.white,
                                ),
                              ),
                              const SizedBox(width: 12),
                              Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    group.name,
                                    style: TextStyle(
                                      fontWeight: FontWeight.w600,
                                      fontSize: 15,
                                      color: A2Z.inkOf(context),
                                    ),
                                  ),
                                  const SizedBox(height: 2),
                                  Row(
                                    children: [
                                      if (isHead)
                                        Container(
                                          padding: const EdgeInsets.symmetric(
                                            horizontal: 6,
                                            vertical: 1.5,
                                          ),
                                          decoration: BoxDecoration(
                                            color: A2Z.infoSoftOf(context),
                                            borderRadius: BorderRadius.circular(
                                              6,
                                            ),
                                          ),
                                          child: Text(
                                            'أنت رب العائلة',
                                            style: TextStyle(
                                              fontSize: 10,
                                              color: A2Z.primaryOf(context),
                                              fontWeight: FontWeight.w600,
                                            ),
                                          ),
                                        ),
                                    ],
                                  ),
                                ],
                              ),
                            ],
                          ),
                          if (isHead)
                            OutlinedButton.icon(
                              onPressed: () => setState(() {
                                _addMemberGroupId =
                                    (_addMemberGroupId == group.id)
                                    ? null
                                    : group.id;
                              }),
                              icon: const Icon(
                                Icons.person_add_alt_1,
                                size: 16,
                              ),
                              label: const Text(
                                '+ عضو',
                                style: TextStyle(
                                  fontSize: 12,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                              style: OutlinedButton.styleFrom(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 10,
                                  vertical: 6,
                                ),
                              ),
                            ),
                        ],
                      ),

                      // نموذج إضافة عضو
                      if (_addMemberGroupId == group.id) ...[
                        const SizedBox(height: 14),
                        Container(
                          padding: const EdgeInsets.all(12),
                          decoration: BoxDecoration(
                            color: A2Z.softBgOf(context),
                            borderRadius: BorderRadius.circular(14),
                            border: Border.all(color: A2Z.lineOf(context)),
                          ),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              const Text(
                                'إضافة عضو برقم الهاتف (يجب أن يكون مسجلاً بالنظام):',
                                style: TextStyle(
                                  fontWeight: FontWeight.w600,
                                  fontSize: 11.5,
                                ),
                              ),
                              const SizedBox(height: 8),
                              Row(
                                children: [
                                  Expanded(
                                    child: TextField(
                                      controller: _memberPhoneCtrl,
                                      keyboardType: TextInputType.phone,
                                      decoration: const InputDecoration(
                                        hintText: '770000004',
                                        prefixIcon: Icon(
                                          Icons.phone_android,
                                          size: 18,
                                        ),
                                      ),
                                    ),
                                  ),
                                  const SizedBox(width: 8),
                                  FilledButton(
                                    onPressed: _busy
                                        ? null
                                        : () async {
                                            final phone = _memberPhoneCtrl.text
                                                .trim();
                                            if (phone.isEmpty) return;
                                            setState(() => _busy = true);
                                            try {
                                              await app.repo.addFamilyMember(
                                                me.id,
                                                group.id,
                                                phone,
                                              );
                                              if (!context.mounted) return;
                                              setState(() {
                                                _addMemberGroupId = null;
                                                _memberPhoneCtrl.clear();
                                                _busy = false;
                                              });
                                              toast(
                                                context,
                                                'أُضيف العضو لمجموعتك العائلية بنجاح',
                                              );
                                              app.bump();
                                            } catch (e) {
                                              if (!context.mounted) return;
                                              setState(() => _busy = false);
                                              toast(
                                                context,
                                                _friendlyError(e),
                                                error: true,
                                              );
                                            }
                                          },
                                    child: const Text('إضافة'),
                                  ),
                                ],
                              ),
                            ],
                          ),
                        ),
                      ],

                      const Divider(height: 24),

                      // قائمة الأعضاء
                      FutureBuilder<List<FamilyMemberView>>(
                        future: app.repo.familyMembersWithLimits(group.id),
                        builder: (context, snapMem) {
                          if (snapMem.hasError) {
                            return Padding(
                              padding: const EdgeInsets.symmetric(vertical: 12),
                              child: ErrorRetryCard(
                                label: 'تعذر تحميل أعضاء المجموعة',
                                onRetry: () => app.bump(),
                              ),
                            );
                          }
                          if (snapMem.connectionState ==
                                  ConnectionState.waiting &&
                              !snapMem.hasData) {
                            // v16.46.3: هيكل قائمة أعضاء بدل الدوار
                            return const Padding(
                              padding: EdgeInsets.symmetric(vertical: 12),
                              child: A2ZSkeletonList(count: 3),
                            );
                          }
                          final members = snapMem.data ?? [];
                          if (members.isEmpty) {
                            return Padding(
                              padding: EdgeInsets.symmetric(vertical: 20),
                              child: Center(
                                child: Text(
                                  'لا يوجد أعضاء مضافون بعد — انقر على "+ عضو" لإضافة أفراد عائلتك',
                                  style: TextStyle(
                                    fontSize: 12,
                                    color: A2Z.ink3Of(context),
                                  ),
                                ),
                              ),
                            );
                          }

                          return Column(
                            children: members.map((m) {
                              final pct =
                                  (m.monthlyUsd / m.monthlyLimitUsd * 100)
                                      .clamp(0.0, 100.0);
                              final isHigh = pct > 85;

                              return Container(
                                margin: const EdgeInsets.only(bottom: 12),
                                padding: const EdgeInsets.all(14),
                                decoration: BoxDecoration(
                                  color: A2Z.softBgOf(context),
                                  borderRadius: BorderRadius.circular(16),
                                  border: Border.all(
                                    color: A2Z.lineOf(context),
                                  ),
                                ),
                                child: Column(
                                  crossAxisAlignment:
                                      CrossAxisAlignment.stretch,
                                  children: [
                                    // بيانات العضو
                                    Row(
                                      children: [
                                        Container(
                                          width: 40,
                                          height: 40,
                                          decoration: BoxDecoration(
                                            gradient: LinearGradient(
                                              colors: m.isVerified
                                                  ? [A2Z.success, A2Z.ok]
                                                  : [
                                                      const Color(0xFF94A3B8),
                                                      const Color(0xFF475569),
                                                    ],
                                              begin: Alignment.topLeft,
                                              end: Alignment.bottomRight,
                                            ),
                                            borderRadius: BorderRadius.circular(
                                              12,
                                            ),
                                          ),
                                          alignment: Alignment.center,
                                          child: m.name.isNotEmpty
                                              ? Text(
                                                  m.name.characters.first,
                                                  style: const TextStyle(
                                                    color: Colors.white,
                                                    fontWeight: FontWeight.w600,
                                                    fontSize: 16,
                                                  ),
                                                )
                                              : Icon(
                                                  SectionHead.iconForEmoji('👤'),
                                                  color: Colors.white,
                                                  size: 16,
                                                ),
                                        ),
                                        const SizedBox(width: 10),
                                        Expanded(
                                          child: Column(
                                            crossAxisAlignment:
                                                CrossAxisAlignment.start,
                                            children: [
                                              Text(
                                                m.name,
                                                style: TextStyle(
                                                  fontWeight: FontWeight.w600,
                                                  fontSize: 13.5,
                                                  color: A2Z.inkOf(context),
                                                ),
                                              ),
                                              const SizedBox(height: 2),
                                              Text(
                                                '${m.country} • ${m.phone}',
                                                style: TextStyle(
                                                  fontSize: 11,
                                                  color: A2Z.ink3Of(context),
                                                  fontFamily: 'A2Z',
                                                ),
                                                textDirection:
                                                    TextDirection.ltr,
                                              ),
                                            ],
                                          ),
                                        ),
                                        // شارة التوثيق
                                        StatusChip(
                                          m.isVerified ? 'موثق' : 'غير موثق',
                                          tone: m.isVerified ? 'ok' : 'warn',
                                          small: true,
                                        ),
                                        const SizedBox(width: 8),
                                        // أزرار العمليات لرب الأسرة
                                        if (isHead) ...[
                                          FilledButton.icon(
                                            style: FilledButton.styleFrom(
                                              backgroundColor: A2Z.primaryOf(
                                                context,
                                              ),
                                              padding:
                                                  const EdgeInsets.symmetric(
                                                    horizontal: 10,
                                                    vertical: 6,
                                                  ),
                                              shape: RoundedRectangleBorder(
                                                borderRadius:
                                                    BorderRadius.circular(10),
                                              ),
                                            ),
                                            onPressed: () =>
                                                _openFundSheet(context, m),
                                            icon: const Icon(
                                              Icons.bolt,
                                              size: 15,
                                            ),
                                            label: const Text(
                                              'تغذية',
                                              style: TextStyle(
                                                fontSize: 11.5,
                                                fontWeight: FontWeight.w600,
                                              ),
                                            ),
                                          ),
                                          if (!m.isVerified) ...[
                                            const SizedBox(width: 4),
                                            IconButton(
                                              tooltip:
                                                  'سحب رب الأسرة (غير موثق)',
                                              icon: Icon(
                                                Icons.arrow_downward,
                                                size: 18,
                                                color: A2Z.warnOf(context),
                                              ),
                                              onPressed: () =>
                                                  _openWithdrawSheet(
                                                    context,
                                                    m,
                                                  ),
                                            ),
                                          ],
                                        ],
                                      ],
                                    ),
                                    const SizedBox(height: 12),

                                    // شريط استهلاك السقف الشهري بالدولار
                                    ClipRRect(
                                      borderRadius: BorderRadius.circular(4),
                                      child: LinearProgressIndicator(
                                        value: pct / 100.0,
                                        minHeight: 6,
                                        backgroundColor: A2Z.lineOf(context),
                                        valueColor:
                                            AlwaysStoppedAnimation<Color>(
                                              isHigh
                                                  ? A2Z.destructiveOf(context)
                                                  : A2Z.primaryOf(context),
                                            ),
                                      ),
                                    ),
                                    const SizedBox(height: 4),
                                    Row(
                                      mainAxisAlignment:
                                          MainAxisAlignment.spaceBetween,
                                      children: [
                                        Text(
                                          'الشهر: ${m.monthlyUsd.toStringAsFixed(1)}\$ / حد ${m.monthlyLimitUsd.toInt()}\$',
                                          style: TextStyle(
                                            fontSize: 10.5,
                                            color: A2Z.ink3Of(context),
                                            fontFamily: 'A2Z',
                                          ),
                                          textDirection: TextDirection.ltr,
                                        ),
                                        Text(
                                          '${pct.round()}%',
                                          style: TextStyle(
                                            fontSize: 10.5,
                                            fontWeight: FontWeight.w600,
                                            color: isHigh
                                                ? A2Z.destructiveOf(context)
                                                : A2Z.ink3Of(context),
                                            fontFamily: 'A2Z',
                                          ),
                                        ),
                                      ],
                                    ),
                                  ],
                                ),
                              );
                            }).toList(),
                          );
                        },
                      ),
                    ],
                  ),
                );
              },
            ),
          ],
        ),
      ),
    );
  }

  // ورق التغذية العائلية المطابق 1:1 لـ DismissSheet
  void _openFundSheet(BuildContext context, FamilyMemberView member) {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (ctx) => _FamilyFundSheet(member: member),
    );
  }

  // ورقة سحب رب الأسرة من فرد غير موثق
  void _openWithdrawSheet(BuildContext context, FamilyMemberView member) {
    final c = TextEditingController();
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (ctx) => Padding(
        padding: EdgeInsets.only(bottom: MediaQuery.of(ctx).viewInsets.bottom),
        child: Container(
          padding: const EdgeInsets.all(22),
          decoration: BoxDecoration(
            color: A2Z.surfaceOf(ctx),
            borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                'سحب من محفظة ${member.name}',
                style: const TextStyle(
                  fontWeight: FontWeight.w600,
                  fontSize: 17,
                ),
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: 4),
              Text(
                'متاح فقط لأفراد غير موثقين ونفس الدولة — حماية لأموال الموثقين',
                style: TextStyle(fontSize: 12, color: A2Z.ink3Of(context)),
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: 14),
              TextField(
                controller: c,
                keyboardType: const TextInputType.numberWithOptions(
                  decimal: true,
                ),
                decoration: const InputDecoration(
                  labelText: 'المبلغ (ر.ي)',
                  prefixIcon: Icon(Icons.money_off),
                ),
              ),
              const SizedBox(height: 16),
              FilledButton(
                style: FilledButton.styleFrom(
                  backgroundColor: A2Z.destructiveOf(context),
                ),
                onPressed: () async {
                  final app = ctx.read<AppState>();
                  final amt = Money.parse(c.text);
                  if (amt <= 0) {
                    toast(ctx, 'يرجى إدخال مبلغ صحيح', error: true);
                    return;
                  }
                  final ok = await confirmMoney(
                    ctx,
                    title: 'سحب رب الأسرة',
                    amountLine:
                        '${Money.fmt(amt, withSymbol: true)} من ${member.name}',
                    confirmLabel: 'سحب',
                    danger: true,
                  );
                  if (!ok || !ctx.mounted) return;
                  final r = await app.eng.familyWithdraw(
                    headUserId: app.me!.id,
                    memberUserId: member.userId,
                    amount: amt,
                  );
                  if (!ctx.mounted) return;
                  Navigator.pop(ctx);
                  toast(context, r.message, error: !r.ok);
                  if (r.ok) app.bump();
                },
                child: const Text('تأكيد السحب الإداري'),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

// نافذة تغذية العضو مع المعاينة والقيد المحاسبي
class _FamilyFundSheet extends StatefulWidget {
  final FamilyMemberView member;
  const _FamilyFundSheet({required this.member});

  @override
  State<_FamilyFundSheet> createState() => _FamilyFundSheetState();
}

class _FamilyFundSheetState extends State<_FamilyFundSheet> {
  int? _pocketId;
  final _amountCtrl = TextEditingController();
  bool _previewMode = false;
  List<dynamic>? _previewLines;
  bool _isCrossBorder = false;
  bool _busy = false;
  String? _receiptEntry;

  @override
  void dispose() {
    _amountCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final app = context.watch<AppState>();
    final me = app.me!;

    return Padding(
      padding: EdgeInsets.only(
        bottom: MediaQuery.of(context).viewInsets.bottom,
      ),
      child: Container(
        padding: const EdgeInsets.all(22),
        decoration: BoxDecoration(
          color: A2Z.surfaceOf(context),
          borderRadius: const BorderRadius.vertical(top: Radius.circular(24)),
        ),
        child: FutureBuilder<List<Pocket>>(
          future: app.repo.pockets(me.id),
          builder: (context, snap) {
            if (snap.hasError) {
              return SizedBox(
                height: 240,
                child: ErrorRetryCard(
                  label: 'تعذر تحميل الجيوب',
                  onRetry: () => app.bump(),
                ),
              );
            }
            if (snap.connectionState == ConnectionState.waiting &&
                !snap.hasData) {
              // v16.46.3: هيكل شبكة الجيوب بدل الدوار (بطاقتان في صفّين)
              return const SizedBox(
                height: 220,
                child: Column(
                  children: [
                    Row(
                      children: [
                        Expanded(child: A2ZSkeleton(height: 100, radius: 16)),
                        SizedBox(width: 10),
                        Expanded(child: A2ZSkeleton(height: 100, radius: 16)),
                      ],
                    ),
                    SizedBox(height: 10),
                    Row(
                      children: [
                        Expanded(child: A2ZSkeleton(height: 100, radius: 16)),
                        SizedBox(width: 10),
                        Expanded(child: A2ZSkeleton(height: 100, radius: 16)),
                      ],
                    ),
                  ],
                ),
              );
            }
            final pockets = (snap.data ?? [])
                .where((p) => p.currency != null)
                .toList();
            if (_pocketId == null && pockets.isNotEmpty) {
              _pocketId = pockets.first.id;
            }
            final selPocket = pockets.firstWhere(
              (p) => p.id == _pocketId,
              orElse: () =>
                  pockets.firstOrNull ??
                  Pocket(
                    id: 1,
                    userId: me.id,
                    number: 1,
                    currency: 'YER',
                    balance: 0,
                  ),
            );

            return Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                // رأس الورقة
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Flexible(
                      child: Row(
                        children: [
                          Icon(
                            Icons.savings_rounded,
                            size: 24,
                            color: A2Z.primaryOf(context),
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  'تغذية ${widget.member.name}',
                                  style: TextStyle(
                                    fontWeight: FontWeight.w600,
                                    fontSize: 16,
                                    color: A2Z.inkOf(context),
                                  ),
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                ),
                                Text(
                                  'السقف اليومي ${widget.member.dailyLimitUsd.toInt()}\$ — والشهري ${widget.member.monthlyLimitUsd.toInt()}\$ حسب التوثيق',
                                  style: TextStyle(
                                    fontSize: 10.5,
                                    color: A2Z.ink3Of(context),
                                  ),
                                  maxLines: 2,
                                  overflow: TextOverflow.ellipsis,
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                    ),
                    IconButton(
                      tooltip: 'إغلاق',
                      icon: const Icon(Icons.close),
                      onPressed: () => Navigator.pop(context),
                    ),
                  ],
                ),
                const Divider(height: 20),

                if (_receiptEntry != null) ...[
                  // إيصال النجاح
                  Container(
                    padding: const EdgeInsets.all(18),
                    decoration: BoxDecoration(
                      color: A2Z.okSoftOf(context),
                      borderRadius: BorderRadius.circular(16),
                      border: Border.all(
                        color: A2Z.okOf(context).withValues(alpha: 0.35),
                      ),
                    ),
                    child: Column(
                      children: [
                        Icon(
                          Icons.check_circle_rounded,
                          size: 36,
                          color: A2Z.okOf(context),
                        ),
                        const SizedBox(height: 8),
                        Text(
                          'وصلت التغذية بنجاح',
                          style: TextStyle(
                            fontWeight: FontWeight.w600,
                            fontSize: 16,
                            color: A2Z.okOf(context),
                          ),
                        ),
                        const SizedBox(height: 4),
                        Text(
                          'رقم القيد المحاسبي: $_receiptEntry',
                          style: TextStyle(
                            fontSize: 12,
                            fontFamily: 'A2Z',
                            color: A2Z.okOf(context),
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 16),
                  FilledButton(
                    onPressed: () {
                      Navigator.pop(context);
                      app.bump();
                    },
                    child: const Text('تم'),
                  ),
                ] else if (_previewMode) ...[
                  // وضع المعاينة والقيد المحاسبي
                  Container(
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(
                      color: A2Z.infoSoftOf(context),
                      borderRadius: BorderRadius.circular(14),
                      border: Border.all(
                        color: A2Z.infoOf(context).withValues(alpha: 0.35),
                      ),
                    ),
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Icon(
                          Icons.public_rounded,
                          size: 20,
                          color: A2Z.brandTextOf(context),
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                _isCrossBorder
                                    ? 'القيد سيمر عبر المقاصة الدولية 1103 (عابر للحدود) — سيتأكد النظام من السقوف والعقوبات تلقائياً'
                                    : 'القيد سيمر عبر المقاصة 1103 — سيتأكد النظام من السقوف والعقوبات تلقائياً',
                                style: TextStyle(
                                  fontWeight: FontWeight.bold,
                                  fontSize: 11,
                                  color: A2Z.primaryOf(context),
                                ),
                              ),
                              const SizedBox(height: 2),
                              Text(
                                'عند التنفيذ: قيد عابر للحدود بعملتين إن اختلفت (جسر بنكي) أو بعملة واحدة عبر المقاصة.',
                                style: TextStyle(
                                  fontSize: 10,
                                  color: A2Z.primaryOf(context),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 12),

                  // جدول خطوط القيد المحاسبي
                  if (_previewLines != null) ...[
                    Text(
                      'ملخص القيد المزدوج:',
                      style: TextStyle(
                        fontWeight: FontWeight.w600,
                        fontSize: 11.5,
                        color: A2Z.ink3Of(context),
                      ),
                    ),
                    const SizedBox(height: 6),
                    Container(
                      padding: const EdgeInsets.all(10),
                      decoration: BoxDecoration(
                        color: A2Z.softBgOf(context),
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(color: A2Z.lineOf(context)),
                      ),
                      child: Column(
                        children: _previewLines!.map((l) {
                          final isDebit = l['side'] == 'DEBIT';
                          return Padding(
                            padding: const EdgeInsets.symmetric(vertical: 3),
                            child: Row(
                              children: [
                                Row(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    Icon(
                                      isDebit
                                          ? Icons.arrow_upward_rounded
                                          : Icons.arrow_downward_rounded,
                                      size: 11,
                                      color: isDebit
                                          ? A2Z.destructiveOf(context)
                                          : A2Z.okOf(context),
                                    ),
                                    const SizedBox(width: 3),
                                    Text(
                                      isDebit ? 'مدين' : 'دائن',
                                      style: TextStyle(
                                        fontWeight: FontWeight.w600,
                                        fontSize: 10.5,
                                        color: isDebit
                                            ? A2Z.destructiveOf(context)
                                            : A2Z.okOf(context),
                                      ),
                                    ),
                                  ],
                                ),
                                const SizedBox(width: 6),
                                Expanded(
                                  child: Text(
                                    l['account'].toString(),
                                    style: const TextStyle(fontSize: 11),
                                  ),
                                ),
                                Text(
                                  l['amount'].toString(),
                                  style: const TextStyle(
                                    fontWeight: FontWeight.bold,
                                    fontSize: 11,
                                    fontFamily: 'A2Z',
                                  ),
                                ),
                              ],
                            ),
                          );
                        }).toList(),
                      ),
                    ),
                  ],
                  const SizedBox(height: 16),
                  Row(
                    children: [
                      Expanded(
                        child: OutlinedButton(
                          onPressed: () => setState(() => _previewMode = false),
                          child: const Text('رجوع وتعديل'),
                        ),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: FilledButton(
                          onPressed: _busy
                              ? null
                              : () => _executeFund(app, me.id, dryRun: false),
                          child: _busy
                              ? SizedBox(
                                  width: 18,
                                  height: 18,
                                  child: CircularProgressIndicator(
                                    strokeWidth: 2,
                                    color: Theme.of(
                                      context,
                                    ).colorScheme.onPrimary,
                                  ),
                                )
                              : const Text('تأكيد التغذية'),
                        ),
                      ),
                    ],
                  ),
                ] else ...[
                  // إدخال البيانات
                  DropdownButtonFormField<int>(
                    initialValue: _pocketId,
                    decoration: const InputDecoration(labelText: 'من جيبك'),
                    items: pockets.map((p) {
                      return DropdownMenuItem<int>(
                        value: p.id,
                        child: Text(
                          'جيب ${p.number} — ${p.currency} (رصيد: ${Money.fmt(p.balance)})',
                          style: const TextStyle(fontSize: 13),
                        ),
                      );
                    }).toList(),
                    onChanged: (val) => setState(() => _pocketId = val),
                  ),
                  const SizedBox(height: 12),
                  TextField(
                    controller: _amountCtrl,
                    keyboardType: const TextInputType.numberWithOptions(
                      decimal: true,
                    ),
                    decoration: InputDecoration(
                      labelText: 'المبلغ (${selPocket.currency})',
                      prefixIcon: const Icon(Icons.payments_outlined),
                    ),
                  ),
                  const SizedBox(height: 8),
                  Wrap(
                    spacing: 8,
                    children: [50, 100, 250, 500].map((amt) {
                      return ActionChip(
                        label: Text(
                          '$amt',
                          style: const TextStyle(
                            fontFamily: 'A2Z',
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                        onPressed: () => _amountCtrl.text = '$amt',
                      );
                    }).toList(),
                  ),
                  const SizedBox(height: 16),
                  FilledButton(
                    onPressed: _busy
                        ? null
                        : () => _executeFund(app, me.id, dryRun: true),
                    child: _busy
                        ? SizedBox(
                            width: 18,
                            height: 18,
                            child: CircularProgressIndicator(
                              strokeWidth: 2,
                              color: Theme.of(context).colorScheme.onPrimary,
                            ),
                          )
                        : const Text('متابعة للمعاينة →'),
                  ),
                ],
              ],
            );
          },
        ),
      ),
    );
  }

  void _executeFund(AppState app, int headId, {required bool dryRun}) async {
    final amt = Money.parse(_amountCtrl.text);
    if (amt <= 0) {
      toast(context, 'يرجى إدخال مبلغ صحيح', error: true);
      return;
    }
    setState(() => _busy = true);
    final r = await app.eng.familyFund(
      headUserId: headId,
      memberUserId: widget.member.userId,
      amount: amt,
      fromPocketId: _pocketId,
      preview: dryRun,
    );
    if (!mounted) return;
    setState(() => _busy = false);

    if (r.ok) {
      if (dryRun) {
        setState(() {
          _previewMode = true;
          _previewLines = r.data['preview'] as List<dynamic>?;
          _isCrossBorder = (r.data['isCrossBorder'] as bool?) ?? false;
        });
      } else {
        setState(() {
          _receiptEntry = (r.data['entryNumber'] as String?) ?? 'JE-SUCCESS';
        });
        app.bump();
      }
    } else {
      toast(context, r.message, error: true);
    }
  }
}

// ==================== 11. سداد الفواتير (نمط جيب المتكامل) ====================
class BillsPage extends StatefulWidget {
  final String? initialCategory;
  const BillsPage({super.key, this.initialCategory});

  @override
  State<BillsPage> createState() => _BillsPageState();
}

class _BillsPageState extends State<BillsPage> {
  final _searchCtrl = TextEditingController();
  late String _selectedCat;
  final List<String> _serviceOrder = [
    'كهرباء',
    'مياه',
    'إنترنت',
    'اتصالات',
    'غاز',
    'ألعاب وتطبيقات',
  ];
  // v16.46.3 (أداء): بحث المزوّدين مراوَج — كل حرف كان يعيد بناء الصفحة
  // فيستعلم FutureBuilder عن المزوّدين والمفضلة والفواتير من القاعدة (٣ استعلامات)
  // لكل ضغطة. الآن يُعاد البناء بعد 350ms من آخر حرف، ورقم تسلسل يمنع نصاً
  // قديماً من أن يُطبَّق بعد المسح.
  final Debouncer _searchDebouncer =
      Debouncer(delay: const Duration(milliseconds: 350));
  int _searchSeq = 0;

  @override
  void initState() {
    super.initState();
    _selectedCat = widget.initialCategory ?? 'الكل';
  }

  @override
  void dispose() {
    _searchDebouncer.dispose();
    _searchCtrl.dispose();
    super.dispose();
  }

  /// يُقرأ النص من المتحكم في البناء — المؤجّل يعيد بناء الصفحة عند الهدوء فقط.
  void _onSearchChanged(String v) {
    // المسح (نص فارغ) فوري ولا ينتظر فترة الهدوء — القائمة تعود كاملة في الإطار التالي
    if (v.trim().isEmpty) {
      _clearSearch();
      return;
    }
    final int seq = ++_searchSeq;
    _searchDebouncer(() {
      if (seq != _searchSeq || !mounted) return;
      setState(() {});
    });
  }

  /// مسح فوري يلغي أي إعادة بناء معلّقة.
  void _clearSearch() {
    _searchSeq++;
    _searchDebouncer.cancel();
    _searchCtrl.clear();
    setState(() {});
  }

  @override
  Widget build(BuildContext context) {
    final app = context.watch<AppState>();
    final me = app.me!;

    return Scaffold(
      appBar: AppBar(
        title: const Text('سداد الفواتير'),
        actions: [
          IconButton(
            tooltip: 'تحديث',
            icon: const Icon(Icons.refresh),
            onPressed: () => app.bump(),
          ),
        ],
      ),
      body: FutureBuilder<List<dynamic>>(
        future: Future.wait([
          app.repo.providersWithUsage(me.id),
          app.repo.billFavorites(me.id),
          app.repo.myBills(me.id),
        ]),
        builder: (context, snap) {
          if (snap.hasError) {
            return ErrorRetryCard(
                label: 'تعذر تحميل مزودي الخدمة والفواتير',
                onRetry: () => app.bump(),
              );
          }
          if (snap.connectionState == ConnectionState.waiting &&
              !snap.hasData) {
            return const LoadingView(
              label: 'جارٍ جلب مزودي الخدمات والفواتير…',
            );
          }

          final providers = snap.data![0] as List<BillProvider>;
          final favorites = snap.data![1] as List<BillFavorite>;
          final bills = snap.data![2] as List<Map<String, Object?>>;

          final query = _searchCtrl.text.trim();
          final filtered = providers.where((p) {
            final matchCat =
                _selectedCat == 'الكل' || p.category == _selectedCat;
            final matchQ =
                query.isEmpty ||
                p.name.contains(query) ||
                p.category.contains(query);
            return matchCat && matchQ;
          }).toList();

          final mostUsed = providers.where((p) => p.myUsage > 0).toList()
            ..sort((a, b) => b.myUsage.compareTo(a.myUsage));

          // الفئات المتاحة فعلياً
          final presentCats = providers.map((p) => p.category).toSet();
          final categories = [
            'الكل',
            ..._serviceOrder.where((c) => presentCats.contains(c)),
            ...presentCats.where((c) => !_serviceOrder.contains(c)),
          ];

          return RefreshIndicator(
            onRefresh: () async => app.bump(),
            child: ListView(
              padding: const EdgeInsets.all(16),
              children: [
                // ترويسة الصفحة
                const SectionHead(
                  icon: '',
                  title: 'سداد الفواتير',
                  sub: 'كهرباء ومياه وإنترنت واتصالات وغاز — فوراً وبأمان',
                ),
                const SizedBox(height: 12),

                // حقل البحث
                TextField(
                  controller: _searchCtrl,
                  onChanged: _onSearchChanged,
                  // زر «تم» على لوحة المفاتيح يطبّق البحث فوراً
                  onSubmitted: (_) => _searchDebouncer.flush(),
                  decoration: InputDecoration(
                    hintText: 'ابحث عن مزود أو خدمة…',
                    prefixIcon: const Icon(Icons.search),
                    suffixIcon: query.isNotEmpty
                        ? IconButton(
                            tooltip: 'مسح البحث',
                            icon: const Icon(Icons.close, size: 18),
                            onPressed: _clearSearch,
                          )
                        : null,
                  ),
                ),
                const SizedBox(height: 14),

                DropdownButtonFormField<String>(
                  key: ValueKey('bill-category-$_selectedCat'),
                  initialValue: _selectedCat,
                  isExpanded: true,
                  borderRadius: BorderRadius.circular(14),
                  decoration: InputDecoration(
                    labelText: 'تصفية حسب نوع الخدمة',
                    prefixIcon: const Icon(Icons.filter_list_rounded),
                    filled: true,
                    fillColor: A2Z.softBgOf(context),
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(14),
                    ),
                  ),
                  items: categories.map((category) {
                    final count = category == 'الكل'
                        ? providers.length
                        : providers
                              .where(
                                (provider) => provider.category == category,
                              )
                              .length;
                    return DropdownMenuItem<String>(
                      value: category,
                      child: Row(
                        children: [
                          if (category != 'الكل') ...[
                            Icon(
                              _svcIconData(category),
                              size: 18,
                            ),
                            const SizedBox(width: 8),
                          ],
                          Expanded(child: Text(category)),
                          Text(
                            '$count خدمة',
                            style: TextStyle(
                              fontSize: 11,
                              color: A2Z.ink3Of(context),
                            ),
                          ),
                        ],
                      ),
                    );
                  }).toList(),
                  onChanged: (category) {
                    if (category != null) {
                      setState(() => _selectedCat = category);
                    }
                  },
                ),
                const SizedBox(height: 18),

                // 1) الأكثر استخداماً (نمط جيب)
                if (mostUsed.isNotEmpty && query.isEmpty) ...[
                  Row(
                    children: [
                      Text(
                        'الأكثر استخداماً',
                        style: TextStyle(
                          fontWeight: FontWeight.w600,
                          fontSize: 13,
                          color: A2Z.inkOf(context),
                        ),
                      ),
                      SizedBox(width: 6),
                      Text(
                        'حسب سجل سدادك',
                        style: TextStyle(
                          fontSize: 10.5,
                          color: A2Z.ink3Of(context),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  SizedBox(
                    height: 110,
                    child: ListView.separated(
                      scrollDirection: Axis.horizontal,
                      itemCount: mostUsed.take(6).length,
                      separatorBuilder: (_, __) => const SizedBox(width: 10),
                      itemBuilder: (context, i) {
                        final p = mostUsed[i];
                        return GestureDetector(
                          onTap: () => _openPayBill(context, p),
                          child: Container(
                            width: 135,
                            padding: const EdgeInsets.all(12),
                            decoration: BoxDecoration(
                              gradient: const LinearGradient(
                                colors: [Color(0xFF1976D2), Color(0xFF0A1F44)],
                                begin: Alignment.topLeft,
                                end: Alignment.bottomRight,
                              ),
                              borderRadius: BorderRadius.circular(16),
                              boxShadow: A2ZShadow.card(context),
                            ),
                            child: Column(
                              mainAxisAlignment: MainAxisAlignment.center,
                              children: [
                                Container(
                                  width: 38,
                                  height: 38,
                                  decoration: BoxDecoration(
                                    gradient: LinearGradient(
                                      colors: _svcGrad(p.category),
                                    ),
                                    borderRadius: BorderRadius.circular(10),
                                  ),
                                  alignment: Alignment.center,
                                  child: Icon(
                                    _svcIconData(p.category),
                                    size: 20,
                                    color: Colors.white,
                                  ),
                                ),
                                const SizedBox(height: 6),
                                Text(
                                  p.name,
                                  style: const TextStyle(
                                    color: Colors.white,
                                    fontWeight: FontWeight.w600,
                                    fontSize: 11,
                                  ),
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                ),
                                Text(
                                  '${p.myUsage} سداد',
                                  style: const TextStyle(
                                    color: Colors.white70,
                                    fontSize: 9.5,
                                    fontFamily: 'A2Z',
                                  ),
                                ),
                              ],
                            ),
                          ),
                        );
                      },
                    ),
                  ),
                  const SizedBox(height: 18),
                ],

                // 2) المفضلة (أرقام الحسابات المحفوظة)
                Row(
                  children: [
                    Text(
                      'المفضلة',
                      style: TextStyle(
                        fontWeight: FontWeight.w600,
                        fontSize: 13,
                        color: A2Z.inkOf(context),
                      ),
                    ),
                    SizedBox(width: 6),
                    Text(
                      'أرقامك وحساباتك المحفوظة',
                      style: TextStyle(
                        fontSize: 10.5,
                        color: A2Z.ink3Of(context),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                if (favorites.isEmpty)
                  Container(
                    padding: const EdgeInsets.all(16),
                    decoration: BoxDecoration(
                      color: Colors.white.withValues(alpha: 0.6),
                      borderRadius: BorderRadius.circular(16),
                      border: Border.all(
                        color: A2Z.lineOf(context),
                        style: BorderStyle.solid,
                      ),
                    ),
                    child: Center(
                      child: Text(
                        'لا مفضلة بعد — اسدد أي فاتورة وسيُعرض عليك حفظ رقم الحساب هنا — كما في جيب تماماً',
                        textAlign: TextAlign.center,
                        style: TextStyle(
                          fontSize: 11.5,
                          color: A2Z.ink3Of(context),
                        ),
                      ),
                    ),
                  )
                else
                  Column(
                    children: favorites.map((f) {
                      return Container(
                        margin: const EdgeInsets.only(bottom: 8),
                        decoration: BoxDecoration(
                          color: A2Z.surfaceOf(context),
                          borderRadius: BorderRadius.circular(16),
                          border: Border.all(color: A2Z.lineOf(context)),
                        ),
                        child: ListTile(
                          onTap: () {
                            final prov = providers.firstWhere(
                              (x) => x.id == f.providerId,
                              orElse: () => BillProvider(
                                id: f.providerId,
                                name: f.providerName,
                                category: f.category,
                                emoji: f.emoji,
                              ),
                            );
                            _openPayBill(
                              context,
                              prov,
                              prefillAcc: f.accountNumber,
                            );
                          },
                          leading: Container(
                            width: 38,
                            height: 38,
                            decoration: BoxDecoration(
                              gradient: LinearGradient(
                                colors: _svcGrad(f.category),
                              ),
                              borderRadius: BorderRadius.circular(10),
                            ),
                            alignment: Alignment.center,
                            child: Icon(
                              _svcIconData(f.category),
                              size: 18,
                              color: Colors.white,
                            ),
                          ),
                          title: Text(
                            f.label ?? f.providerName,
                            style: const TextStyle(
                              fontWeight: FontWeight.w600,
                              fontSize: 13,
                            ),
                          ),
                          subtitle: Text(
                            '${f.providerName} • ${f.accountNumber}',
                            style: TextStyle(
                              fontSize: 11,
                              color: A2Z.ink3Of(context),
                              fontFamily: 'A2Z',
                            ),
                            textDirection: TextDirection.ltr,
                          ),
                          trailing: IconButton(
                            tooltip: 'إزالة من المفضلة',
                            icon: Icon(
                              Icons.delete_outline,
                              size: 20,
                              color: A2Z.destructiveOf(context),
                            ),
                            onPressed: () => _confirmRemoveFav(context, f, app),
                          ),
                        ),
                      );
                    }).toList(),
                  ),
                const SizedBox(height: 18),

                // 3) كافة المزودين والخدمات
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Text(
                      'كافة الخدمات',
                      style: TextStyle(
                        fontWeight: FontWeight.w600,
                        fontSize: 13,
                        color: A2Z.inkOf(context),
                      ),
                    ),
                    Text(
                      '${filtered.length} من ${providers.length}',
                      style: TextStyle(
                        fontSize: 11,
                        color: A2Z.ink3Of(context),
                        fontFamily: 'A2Z',
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                if (filtered.isEmpty)
                  const EmptyState(
                    icon: '',
                    title: 'لا نتائج مطابقة',
                    sub: 'جرب كلمة أخرى أو أزل الفلترة',
                  )
                else
                  GridView.builder(
                    shrinkWrap: true,
                    physics: const NeverScrollableScrollPhysics(),
                    gridDelegate:
                        const SliverGridDelegateWithFixedCrossAxisCount(
                          crossAxisCount: 2,
                          mainAxisSpacing: 10,
                          crossAxisSpacing: 10,
                          childAspectRatio: 1.15,
                        ),
                    itemCount: filtered.length,
                    itemBuilder: (context, i) {
                      final p = filtered[i];
                      return GestureDetector(
                        onTap: () => _openPayBill(context, p),
                        child: Container(
                          padding: const EdgeInsets.all(12),
                          decoration: BoxDecoration(
                            color: A2Z.surfaceOf(context),
                            borderRadius: BorderRadius.circular(16),
                            border: Border.all(
                              color: A2Z.lineOf(context),
                              width: 1.2,
                            ),
                          ),
                          child: Column(
                            mainAxisAlignment: MainAxisAlignment.center,
                            children: [
                              Container(
                                width: 44,
                                height: 44,
                                decoration: BoxDecoration(
                                  gradient: LinearGradient(
                                    colors: _svcGrad(p.category),
                                  ),
                                  borderRadius: BorderRadius.circular(14),
                                  boxShadow: A2ZShadow.card(context),
                                ),
                                alignment: Alignment.center,
                                child: Icon(
                                  _svcIconData(p.category),
                                  size: 22,
                                  color: Colors.white,
                                ),
                              ),
                              const SizedBox(height: 8),
                              Text(
                                p.name,
                                style: TextStyle(
                                  fontWeight: FontWeight.w600,
                                  fontSize: 12,
                                  color: A2Z.inkOf(context),
                                ),
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                              ),
                              Text(
                                p.category,
                                style: TextStyle(
                                  fontSize: 10,
                                  color: A2Z.ink3Of(context),
                                ),
                              ),
                              if (p.myUsage > 0) ...[
                                const SizedBox(height: 2),
                                Text(
                                  '${p.myUsage} سداد',
                                  style: TextStyle(
                                    fontSize: 9.5,
                                    fontWeight: FontWeight.bold,
                                    color: A2Z.primaryOf(context),
                                    fontFamily: 'A2Z',
                                  ),
                                ),
                              ],
                            ],
                          ),
                        ),
                      );
                    },
                  ),
                const SizedBox(height: 20),

                // 4) فواتيري المسددة مع إعادة السداد ↻
                if (bills.isNotEmpty) ...[
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Text(
                        'فواتيري',
                        style: TextStyle(
                          fontWeight: FontWeight.w600,
                          fontSize: 13,
                          color: A2Z.inkOf(context),
                        ),
                      ),
                      Text(
                        '${bills.length} فاتورة — آخرها أولاً',
                        style: TextStyle(
                          fontSize: 11,
                          color: A2Z.ink3Of(context),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  Column(
                    children: bills.take(10).map((b) {
                      final bCategory = (b['category'] as String?) ?? 'اتصالات';
                      return Container(
                        margin: const EdgeInsets.only(bottom: 8),
                        padding: const EdgeInsets.all(12),
                        decoration: BoxDecoration(
                          color: A2Z.softBgOf(context),
                          borderRadius: BorderRadius.circular(14),
                          border: Border.all(color: A2Z.lineOf(context)),
                        ),
                        child: Row(
                          children: [
                            Container(
                              width: 36,
                              height: 36,
                              decoration: BoxDecoration(
                                gradient: LinearGradient(
                                  colors: _svcGrad(bCategory),
                                ),
                                borderRadius: BorderRadius.circular(10),
                              ),
                              alignment: Alignment.center,
                              child: Icon(
                                _svcIconData(bCategory),
                                size: 16,
                                color: Colors.white,
                              ),
                            ),
                            const SizedBox(width: 10),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    (b['providerName'] ?? '') as String,
                                    style: const TextStyle(
                                      fontWeight: FontWeight.w600,
                                      fontSize: 12.5,
                                    ),
                                  ),
                                  Text(
                                    '${b['accountNo']} • ${Dates.ago((b['createdAt'] ?? '') as String)}',
                                    style: TextStyle(
                                      fontSize: 10.5,
                                      color: A2Z.ink3Of(context),
                                      fontFamily: 'A2Z',
                                    ),
                                    textDirection: TextDirection.ltr,
                                  ),
                                ],
                              ),
                            ),
                            Column(
                              crossAxisAlignment: CrossAxisAlignment.end,
                              children: [
                                Text(
                                  Money.fmt(
                                    (b['amount'] ?? 0) as int,
                                    withSymbol: true,
                                    cur: (b['currency'] as String?) ?? 'YER',
                                  ),
                                  style: TextStyle(
                                    fontWeight: FontWeight.w600,
                                    fontSize: 12.5,
                                    color: A2Z.primaryOf(context),
                                    fontFamily: 'A2Z',
                                  ),
                                ),
                                TextButton(
                                  style: TextButton.styleFrom(
                                    padding: EdgeInsets.zero,
                                    minimumSize: const Size(50, 24),
                                    tapTargetSize:
                                        MaterialTapTargetSize.shrinkWrap,
                                  ),
                                  onPressed: () {
                                    final pid = (b['providerId'] as int?) ?? 1;
                                    final p = providers.firstWhere(
                                      (x) => x.id == pid,
                                      orElse: () => BillProvider(
                                        id: pid,
                                        name:
                                            (b['providerName'] ?? '') as String,
                                        category: bCategory,
                                        emoji: _svcIcon(bCategory),
                                      ),
                                    );
                                    _openPayBill(
                                      context,
                                      p,
                                      prefillAcc:
                                          (b['accountNo'] as String?) ?? '',
                                    );
                                  },
                                  child: Text(
                                    'إعادة السداد',
                                    style: TextStyle(
                                      fontSize: 11,
                                      fontWeight: FontWeight.w600,
                                      color: A2Z.primaryOf(context),
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ],
                        ),
                      );
                    }).toList(),
                  ),
                ],
              ],
            ),
          );
        },
      ),
    );
  }

  void _openPayBill(
    BuildContext context,
    BillProvider provider, {
    String? prefillAcc,
  }) async {
    // v16.6 (REQ العميل): شاشة الدفع الكاملة بنمط جيب — صفحة كاملة بـ Scaffold
    // + SafeArea في المسارين (كانت ورقة سفلية هنا ثم استُدعيت كصفحة من مركز
    // «الشحن والسداد» فكانت تُرسم تحت شريط الحالة بلا حماية — الآن موحّدة).
    // وكما في مركز الشحن والسداد: رمز الدفع يُطلب قبل بدء السداد.
    final ok = await PayPin.ensureUnlocked(
      context,
      reason: 'أدخل رمز الدفع لبدء السداد',
    );
    if (!ok || !context.mounted) return;
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) =>
            PayBillScreen(provider: provider, prefillAcc: prefillAcc),
      ),
    );
  }

  void _confirmRemoveFav(BuildContext context, BillFavorite f, AppState app) {
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text(
          'حذف من المفضلة؟',
          style: TextStyle(fontWeight: FontWeight.w600),
        ),
        content: Text('${f.label ?? f.providerName} — ${f.accountNumber}'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('إبقاء'),
          ),
          FilledButton(
            style: FilledButton.styleFrom(
              backgroundColor: A2Z.destructiveOf(context),
            ),
            onPressed: () async {
              await app.repo.removeBillFavorite(f.id, app.me!.id);
              if (!ctx.mounted) return;
              Navigator.pop(ctx);
              app.bump();
            },
            child: const Text('حذف'),
          ),
        ],
      ),
    );
  }
}

// ---------- شاشة دفع فاتورة متكاملة (تفاصيل ← تأكيد ← إيصال ← حفظ بالمفضلة) ----------
// ==================== شاشة الدفع الكاملة — بنمط تطبيق جيب (Jaib) ====================
// REQ العميل: «شحن الرصيد أريد التصميم نفس تطبيق جيب» — v16.6:
//   • صفحة كاملة Scaffold + AppBar + SafeArea (كانت ورقة سفلية تُستدعى أحياناً
//     كصفحة فتُرسم تحت شريط الحالة بلا حماية — الآن موحّدة كصفحة في المسارين)
//   • بطاقة المزوّد أعلى الشاشة بشعارها وتدرّج فئتها + شارات الفئة والعملة
//   • الأرقام المحفوظة (المفضلة) شرائح أفقية سريعة — لمسة واحدة تملأ الرقم
//   • اختيار الجيب كبطاقات أفقية مع العلم والرصيد الظاهر
//   • الباقات السريعة شبكة بطاقات قابلة للاختيار بعلامة صح + مبلغ مخصص
//   • زر التأكيد ثابت أسفل الشاشة (فوق الكيبورد وشريط الإيماءات) كتطبيق جيب
//   • ثلاث مراحل: إدخال ← معاينة وتأكيد ← إيصال برقم القيد
//   • كل الألوان من الثيم (فاتح/ليلي) — لا ألوان صلبة تنكسر في الوضع الليلي
class PayBillScreen extends StatefulWidget {
  final BillProvider provider;
  final String? prefillAcc;

  const PayBillScreen({super.key, required this.provider, this.prefillAcc});

  @override
  State<PayBillScreen> createState() => _PayBillScreenState();
}

class _PayBillScreenState extends State<PayBillScreen> {
  final _accountCtrl = TextEditingController();
  final _amountCtrl = TextEditingController();
  final _favLabelCtrl = TextEditingController();
  int? _selectedPocketId;
  bool _previewMode = false;
  List<dynamic>? _previewLines;
  int? _debitAmountPreview;
  bool _busy = false;
  String? _receiptEntry;
  bool _favSaved = false;
  int? _quickSel; // الباقة السريعة المختارة (ر.ي)
  Future<List<BillFavorite>>? _favsFuture;

  /// بادئات أرقام مشغّلي الاتصالات — تلميح تحقق ناعم كما في تطبيق جيب (startWith)
  static const Map<String, List<String>> _prefixHints = {
    'واي للاتصالات (Y)': ['77', '78'],
    'يمن موبايل': ['73'],
    'سبأفون': ['73', '71'],
    'يو للاتصالات (YOU)': ['70', '71'],
  };

  @override
  void initState() {
    super.initState();
    if (widget.prefillAcc != null) {
      _accountCtrl.text = widget.prefillAcc!;
    }
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      final app = context.read<AppState>();
      setState(() => _favsFuture = app.repo.billFavorites(app.me!.id));
    });
  }

  @override
  void dispose() {
    _accountCtrl.dispose();
    _amountCtrl.dispose();
    _favLabelCtrl.dispose();
    super.dispose();
  }

  // ---------- حزم سريعة لكل فئة (بنمط جيب: مبلغ + اسم الباقة) ----------
  List<({int amount, String name})> _quickBundles() {
    switch (widget.provider.category) {
      case 'اتصالات':
        return [
          (amount: 1000, name: 'رصيد أساسي'),
          (amount: 2500, name: 'مزايا فورجي'),
          (amount: 4500, name: 'سوبر نت'),
          (amount: 9000, name: 'شهرية بلا حدود'),
        ];
      case 'إنترنت':
        return [
          (amount: 1000, name: 'كارت واي فاي'),
          (amount: 3000, name: 'ADSL'),
          (amount: 6500, name: 'باقة برونزية'),
          (amount: 13000, name: 'باقة فضية'),
        ];
      case 'ألعاب وتطبيقات':
        return [
          (amount: 800, name: '60 شدة ببجي'),
          (amount: 1500, name: '100 جوهرة'),
          (amount: 4000, name: '325 شدة ببجي'),
          (amount: 7800, name: '660 شدة'),
          (amount: 10000, name: 'بطاقة جوجل/آبل'),
        ];
      default:
        return [
          (amount: 1000, name: 'قيمة سريعة'),
          (amount: 2000, name: 'قيمة سريعة'),
          (amount: 5000, name: 'قيمة سريعة'),
          (amount: 10000, name: 'قيمة سريعة'),
        ];
    }
  }

  int get _amountMinor => Money.parse(_amountCtrl.text);

  bool get _entryValid =>
      _accountCtrl.text.trim().length >= 3 && _amountMinor > 0;

  @override
  Widget build(BuildContext context) {
    final app = context.watch<AppState>();
    final me = app.me!;
    final cur = widget.provider.currency;
    final prefixHint = _prefixHints[widget.provider.name];

    return Scaffold(
      appBar: AppBar(
        title: const Text(
          'الشحن والسداد',
          style: TextStyle(fontWeight: FontWeight.w600, fontSize: 16),
        ),
        elevation: 0,
      ),
      body: SafeArea(
        // الحماية العلوية من AppBar — والسفلية تُستهلك من الحماية العامة
        // في main.dart (SafeArea هنا عديمة التكرار واحتياطية للأمان)
        top: false,
        child: FutureBuilder<List<Pocket>>(
          future: app.repo.pockets(me.id),
          builder: (context, snap) {
            if (snap.hasError) {
              return ErrorRetryCard(
                label: 'تعذر تحميل الجيوب',
                onRetry: () => app.bump(),
              );
            }
            if (snap.connectionState == ConnectionState.waiting &&
                !snap.hasData) {
              // v16.46.3: هيكل شبكة الجيوب بدل الدوار (بطاقتان في صفّين)
              return Semantics(
                container: true,
                label: 'جارٍ تحميل جيوبك…',
                excludeSemantics: true,
                child: const SizedBox(
                  height: 220,
                  child: Column(
                    children: [
                      Row(
                        children: [
                          Expanded(child: A2ZSkeleton(height: 100, radius: 16)),
                          SizedBox(width: 10),
                          Expanded(child: A2ZSkeleton(height: 100, radius: 16)),
                        ],
                      ),
                      SizedBox(height: 10),
                      Row(
                        children: [
                          Expanded(child: A2ZSkeleton(height: 100, radius: 16)),
                          SizedBox(width: 10),
                          Expanded(child: A2ZSkeleton(height: 100, radius: 16)),
                        ],
                      ),
                    ],
                  ),
                      ),
              );
            }
            final pockets = (snap.data ?? [])
                .where((p) => p.currency != null)
                .toList();
            if (_selectedPocketId == null && pockets.isNotEmpty) {
              final sameCur = pockets.firstWhere(
                (p) => p.currency == cur,
                orElse: () => pockets.first,
              );
              _selectedPocketId = sameCur.id;
            }
            final selPocket = pockets.firstWhere(
              (p) => p.id == _selectedPocketId,
              orElse: () =>
                  pockets.firstOrNull ??
                  Pocket(
                    id: 1,
                    userId: me.id,
                    number: 1,
                    currency: 'YER',
                    balance: 0,
                  ),
            );

            return Column(
              children: [
                Expanded(
                  child: SingleChildScrollView(
                    padding: const EdgeInsets.fromLTRB(16, 14, 16, 16),
                    child: _receiptEntry != null
                        ? _buildReceipt(app)
                        : _previewMode
                        ? _buildPreview(selPocket)
                        : _buildEntry(pockets, selPocket, prefixHint),
                  ),
                ),
                // ===== زر التأكيد الثابت أسفل الشاشة — بنمط جيب =====
                // فوق الكيبورد (الـ Column ينكمش مع resizeToAvoidBottomInset)
                // وفوق شريط الإيماءات (الحماية العامة + SafeArea احتياطية)
                Container(
                  decoration: BoxDecoration(
                    color: A2Z.surfaceOf(context),
                    border: Border(
                      top: BorderSide(
                        color: A2Z.lineOf(context).withValues(alpha: 0.6),
                      ),
                    ),
                  ),
                  child: SafeArea(
                    top: false,
                    child: Padding(
                      padding: const EdgeInsets.fromLTRB(16, 10, 16, 10),
                      child: _buildFooterCta(app, selPocket),
                    ),
                  ),
                ),
              ],
            );
          },
        ),
      ),
    );
  }

  // ==================== المرحلة 1: إدخال البيانات ====================
  Widget _buildEntry(
    List<Pocket> pockets,
    Pocket selPocket,
    List<String>? prefixHint,
  ) {
    final cur = widget.provider.currency;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        // ===== بطاقة المزوّد (بنمط جيب: شعار + اسم + شارات) =====
        Container(
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            gradient: LinearGradient(
              colors: _svcGrad(widget.provider.category),
            ),
            borderRadius: BorderRadius.circular(18),
            boxShadow: A2ZShadow.raised(context),
          ),
          child: Row(
            children: [
              Container(
                width: 52,
                height: 52,
                decoration: BoxDecoration(
                  color: Colors.white.withValues(alpha: 0.92),
                  borderRadius: BorderRadius.circular(14),
                ),
                alignment: Alignment.center,
                child: Icon(
                  _svcIconData(widget.provider.category),
                  size: 26,
                  color: A2Z.primaryOf(context),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      widget.provider.name,
                      style: const TextStyle(
                        fontWeight: FontWeight.w600,
                        fontSize: 16,
                        color: Colors.white,
                      ),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                    const SizedBox(height: 5),
                    Wrap(
                      spacing: 6,
                      runSpacing: 4,
                      children: [
                        _whiteChip(widget.provider.category),
                        _whiteChip('عملة السداد $cur'),
                        if (widget.provider.myUsage > 0)
                          _whiteChip('شحنته ${widget.provider.myUsage}×'),
                      ],
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 14),

        // ===== الأرقام المحفوظة (المفضلة) — شرائح سريعة كما في جيب =====
        if (_favsFuture != null)
          FutureBuilder<List<BillFavorite>>(
            future: _favsFuture,
            builder: (ctx, favSnap) {
              final favs = (favSnap.data ?? const <BillFavorite>[])
                  .where((f) => f.providerId == widget.provider.id)
                  .toList();
              if (favs.isEmpty) return const SizedBox.shrink();
              return Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Icon(
                        Icons.star_rounded,
                        size: 14,
                        color: A2Z.warnOf(context),
                      ),
                      const SizedBox(width: 5),
                      Text(
                        'الأرقام المحفوظة',
                        style: TextStyle(
                          fontSize: 11,
                          fontWeight: FontWeight.w600,
                          color: A2Z.ink3Of(context),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 7),
                  SizedBox(
                    height: 38,
                    child: ListView.separated(
                      scrollDirection: Axis.horizontal,
                      itemCount: favs.length,
                      separatorBuilder: (_, _) => const SizedBox(width: 8),
                      itemBuilder: (_, i) {
                        final f = favs[i];
                        return ActionChip(
                          avatar: Icon(
                            Icons.star_rounded,
                            size: 14,
                            color: A2Z.warnOf(context),
                          ),
                          label: Text(
                            '${f.label ?? f.accountNumber} • ${f.accountNumber}',
                            style: const TextStyle(
                              fontSize: 11,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                          onPressed: () => setState(
                            () => _accountCtrl.text = f.accountNumber,
                          ),
                        );
                      },
                    ),
                  ),
                  const SizedBox(height: 12),
                ],
              );
            },
          ),

        // ===== رقم الحساب / الهاتف / العداد =====
        TextField(
          controller: _accountCtrl,
          keyboardType: widget.provider.category == 'اتصالات'
              ? TextInputType.phone
              : TextInputType.text,
          style: const TextStyle(
            fontWeight: FontWeight.w600,
            fontSize: 15,
            letterSpacing: 0.5,
          ),
          decoration: InputDecoration(
            labelText: 'رقم الحساب / العداد / رقم الهاتف',
            hintText: '12345678',
            prefixIcon: Icon(
              widget.provider.category == 'اتصالات'
                  ? Icons.phone_android_rounded
                  : Icons.numbers_rounded,
            ),
            helperText: widget.provider.category == 'اتصالات'
                ? 'أرقام ${widget.provider.name} تبدأ بـ ${prefixHint?.join(' أو ') ?? '—'}'
                : 'تجده على الفاتورة الورقية أو تطبيق المزود',
            helperMaxLines: 2,
          ),
          onChanged: (_) => setState(() {}),
        ),
        const SizedBox(height: 12),

        // ===== اختيار الجيب — بطاقات أفقية بالرصيد الظاهر (بنمط جيب) =====
        if (pockets.isNotEmpty) ...[
          Row(
            children: [
              Icon(
                Icons.account_balance_wallet_rounded,
                size: 15,
                color: A2Z.ink3Of(context),
              ),
              const SizedBox(width: 5),
              Text(
                'ادفع من جيبك',
                style: TextStyle(
                  fontSize: 11.5,
                  fontWeight: FontWeight.w600,
                  color: A2Z.ink3Of(context),
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          SizedBox(
            height: 56,
            child: ListView.separated(
              scrollDirection: Axis.horizontal,
              itemCount: pockets.length,
              separatorBuilder: (_, _) => const SizedBox(width: 8),
              itemBuilder: (_, i) {
                final p = pockets[i];
                final active = p.id == _selectedPocketId;
                return GestureDetector(
                  onTap: () => setState(() => _selectedPocketId = p.id),
                  child: AnimatedContainer(
                    duration: const Duration(milliseconds: 180),
                    padding: const EdgeInsets.symmetric(horizontal: 12),
                    decoration: BoxDecoration(
                      color: active
                          ? A2Z.primaryOf(context).withValues(alpha: 0.10)
                          : A2Z.surfaceOf(context),
                      borderRadius: BorderRadius.circular(14),
                      border: Border.all(
                        color: active
                            ? A2Z.primaryOf(context)
                            : A2Z.lineOf(context),
                        width: active ? 1.6 : 1,
                      ),
                    ),
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'جيب ${p.number} • ${p.currency}',
                          style: TextStyle(
                            fontSize: 11,
                            fontWeight: FontWeight.w600,
                            color: active
                                ? A2Z.primaryOf(context)
                                : A2Z.inkOf(context),
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          'الرصيد ${Money.fmt(p.balance)}',
                          style: TextStyle(
                            fontSize: 10,
                            fontWeight: FontWeight.w600,
                            color: A2Z.ink3Of(context),
                          ),
                        ),
                      ],
                    ),
                  ),
                );
              },
            ),
          ),
          if (selPocket.currency != cur)
            Padding(
              padding: const EdgeInsets.only(top: 6),
              child: Text(
                'جيبك ${selPocket.currency} يختلف عن عملة السداد $cur — سيتحوّل المبلغ تلقائياً بسعر الصرف',
                style: TextStyle(
                  fontSize: 10,
                  fontWeight: FontWeight.w700,
                  color: A2Z.warnOf(context),
                ),
              ),
            ),
          const SizedBox(height: 14),
        ],

        // ===== الباقات السريعة — شبكة بطاقات بعلامة صح (بنمط جيب) =====
        Text(
          'الباقات والقيم السريعة',
          style: TextStyle(
            fontSize: 11.5,
            fontWeight: FontWeight.w600,
            color: A2Z.ink3Of(context),
          ),
        ),
        const SizedBox(height: 8),
        ..._quickBundles().map((b) {
          final active =
              _quickSel == b.amount && _amountCtrl.text == '${b.amount}';
          return Padding(
            padding: const EdgeInsets.only(bottom: 8),
            child: GestureDetector(
              onTap: () => setState(() {
                _quickSel = b.amount;
                _amountCtrl.text = '${b.amount}';
              }),
              child: AnimatedContainer(
                duration: const Duration(milliseconds: 180),
                padding: const EdgeInsets.symmetric(
                  horizontal: 14,
                  vertical: 11,
                ),
                decoration: BoxDecoration(
                  color: active
                      ? A2Z.primaryOf(context).withValues(alpha: 0.10)
                      : A2Z.surfaceOf(context),
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(
                    color: active
                        ? A2Z.primaryOf(context)
                        : A2Z.lineOf(context),
                    width: active ? 1.6 : 1,
                  ),
                ),
                child: Row(
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            Money.fmtInt(b.amount),
                            style: const TextStyle(
                              fontSize: 14.5,
                              fontWeight: FontWeight.w600,
                              fontFamily: 'A2Z',
                            ),
                          ),
                          const SizedBox(height: 2),
                          Text(
                            b.name,
                            style: TextStyle(
                              fontSize: 10.5,
                              fontWeight: FontWeight.w700,
                              color: A2Z.ink3Of(context),
                            ),
                          ),
                        ],
                      ),
                    ),
                    AnimatedContainer(
                      duration: const Duration(milliseconds: 180),
                      width: 22,
                      height: 22,
                      decoration: BoxDecoration(
                        color: active
                            ? A2Z.primaryOf(context)
                            : Colors.transparent,
                        shape: BoxShape.circle,
                        border: Border.all(
                          color: active
                              ? A2Z.primaryOf(context)
                              : A2Z.lineOf(context),
                          width: 1.6,
                        ),
                      ),
                      child: active
                          ? Icon(
                              Icons.check_rounded,
                              size: 15,
                              color: Theme.of(context).colorScheme.onPrimary,
                            )
                          : null,
                    ),
                  ],
                ),
              ),
            ),
          );
        }),
        const SizedBox(height: 4),

        // ===== المبلغ المخصص =====
        TextField(
          controller: _amountCtrl,
          textDirection: TextDirection.ltr,
          keyboardType: cur == 'YER'
              ? TextInputType.number
              : const TextInputType.numberWithOptions(decimal: true),
          inputFormatters: [
            FilteringTextInputFormatter.allow(
              cur == 'YER' ? RegExp(r'\d') : RegExp(r'[\d.,]'),
            ),
          ],
          onChanged: (_) => setState(() {}),
          style: const TextStyle(
            fontWeight: FontWeight.w600,
            fontSize: 16,
            fontFamily: 'A2Z',
          ),
          decoration: InputDecoration(
            labelText: 'أو أدخل مبلغاً مخصصاً ($cur)',
            prefixIcon: const Icon(Icons.payments_rounded),
            helperText: 'سيُخصم فوراً من الجيب المختار عند التأكيد',
          ),
        ),
        const SizedBox(height: 8),
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 10),
          decoration: BoxDecoration(
            color: A2Z.primaryOf(context).withValues(alpha: 0.07),
            borderRadius: BorderRadius.circular(12),
            border: Border.all(
              color: A2Z.primaryOf(context).withValues(alpha: 0.25),
            ),
          ),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Icon(
                Icons.verified_user_rounded,
                size: 16,
                color: A2Z.primaryOf(context),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  'كل عملية تُقيَّد في دفتر الأستاذ ويصلك إيصال برقم القيد — ولا يمكن إلغاؤها بعد التأكيد.',
                  style: TextStyle(
                    fontSize: 10.5,
                    fontWeight: FontWeight.w600,
                    color: A2Z.inkSoftOf(context),
                    height: 1.5,
                  ),
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }

  // ==================== المرحلة 2: المعاينة والتأكيد ====================
  Widget _buildPreview(Pocket selPocket) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Container(
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(
            color: A2Z.warnSoftOf(context),
            borderRadius: BorderRadius.circular(14),
            border: Border.all(
              color: A2Z.warnOf(context).withValues(alpha: 0.4),
            ),
          ),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Icon(
                Icons.warning_amber_rounded,
                size: 18,
                color: A2Z.warnOf(context),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  'يرجى التحقق من البيانات كون العملية لا يمكن إلغاؤها. سيُخصم المبلغ من جيبك فوراً ويُحوَّل إلى مزود الخدمة.',
                  style: TextStyle(
                    fontSize: 11,
                    color: A2Z.warnOf(context),
                    fontWeight: FontWeight.w600,
                    height: 1.5,
                  ),
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 12),
        Container(
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            color: A2Z.softBgOf(context),
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: A2Z.lineOf(context)),
          ),
          child: Column(
            children: [
              _payRow(
                'المزود',
                widget.provider.name,
              ),
              _payRow('رقم الحساب / العداد', _accountCtrl.text),
              _payRow(
                'من جيب',
                'جيب ${selPocket.number} — ${selPocket.currency}',
              ),
              if (selPocket.currency != widget.provider.currency &&
                  _debitAmountPreview != null)
                Container(
                  margin: const EdgeInsets.symmetric(vertical: 6),
                  padding: const EdgeInsets.all(8),
                  decoration: BoxDecoration(
                    color: A2Z.primaryOf(context).withValues(alpha: 0.08),
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: Row(
                    children: [
                      Icon(
                        Icons.currency_exchange_rounded,
                        size: 14,
                        color: A2Z.primaryOf(context),
                      ),
                      const SizedBox(width: 6),
                      Expanded(
                        child: Text(
                          'سيدفع من جيب ${selPocket.currency} بتحويل تلقائي — سيُخصم ${Money.fmt(_debitAmountPreview!, withSymbol: true, cur: selPocket.currency ?? 'YER')}',
                          style: TextStyle(
                            fontSize: 10.5,
                            color: A2Z.primaryOf(context),
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              _payRow(
                'مبلغ الفاتورة',
                Money.fmt(
                  Money.parse(_amountCtrl.text),
                  withSymbol: true,
                  cur: widget.provider.currency,
                ),
              ),
              _payRow(
                'الرصيد بعد السداد',
                Money.fmt(
                  selPocket.balance -
                      (_debitAmountPreview ?? Money.parse(_amountCtrl.text)),
                  withSymbol: true,
                  cur: selPocket.currency ?? 'YER',
                ),
              ),
            ],
          ),
        ),
        if (_previewLines != null) ...[
          const SizedBox(height: 10),
          Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: A2Z.softBgOf(context),
              borderRadius: BorderRadius.circular(14),
              border: Border.all(color: A2Z.lineOf(context)),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'ملخص العملية والقيد المزدوج:',
                  style: TextStyle(
                    fontWeight: FontWeight.w600,
                    fontSize: 11,
                    color: A2Z.ink3Of(context),
                  ),
                ),
                const SizedBox(height: 4),
                ..._previewLines!.map((l) {
                  final isDebit = l['side'] == 'DEBIT';
                  return Padding(
                    padding: const EdgeInsets.symmetric(vertical: 2),
                    child: Row(
                      children: [
                        Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(
                              isDebit
                                  ? Icons.arrow_upward_rounded
                                  : Icons.arrow_downward_rounded,
                              size: 10,
                              color: isDebit
                                  ? A2Z.destructiveOf(context)
                                  : A2Z.okOf(context),
                            ),
                            const SizedBox(width: 3),
                            Text(
                              isDebit ? 'مدين' : 'دائن',
                              style: TextStyle(
                                fontWeight: FontWeight.w600,
                                fontSize: 10,
                                color: isDebit
                                    ? A2Z.destructiveOf(context)
                                    : A2Z.okOf(context),
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(width: 6),
                        Expanded(
                          child: Text(
                            l['account'].toString(),
                            style: const TextStyle(fontSize: 10.5),
                          ),
                        ),
                        Text(
                          l['amount'].toString(),
                          style: const TextStyle(
                            fontWeight: FontWeight.w600,
                            fontSize: 10.5,
                            fontFamily: 'A2Z',
                          ),
                        ),
                      ],
                    ),
                  );
                }),
              ],
            ),
          ),
        ],
      ],
    );
  }

  // ==================== المرحلة 3: الإيصال برقم القيد ====================
  Widget _buildReceipt(AppState app) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Container(
          padding: const EdgeInsets.all(18),
          decoration: BoxDecoration(
            color: A2Z.okSoftOf(context),
            borderRadius: BorderRadius.circular(18),
            border: Border.all(color: A2Z.okOf(context).withValues(alpha: 0.4)),
          ),
          child: Column(
            children: [
              Container(
                width: 64,
                height: 64,
                decoration: BoxDecoration(
                  color: A2Z.okOf(context).withValues(alpha: 0.15),
                  shape: BoxShape.circle,
                ),
                alignment: Alignment.center,
                child: Icon(
                  Icons.check_circle_rounded,
                  size: 40,
                  color: A2Z.okOf(context),
                ),
              ),
              const SizedBox(height: 10),
              Text(
                'سُددت الفاتورة بنجاح',
                style: TextStyle(
                  fontWeight: FontWeight.w600,
                  fontSize: 16.5,
                  color: A2Z.okOf(context),
                ),
              ),
              const SizedBox(height: 6),
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 14,
                  vertical: 7,
                ),
                decoration: BoxDecoration(
                  color: A2Z.surfaceOf(context),
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(
                    color: A2Z.okOf(context).withValues(alpha: 0.35),
                  ),
                ),
                child: Text(
                  'رقم القيد: $_receiptEntry',
                  style: TextStyle(
                    fontSize: 13,
                    fontFamily: 'A2Z',
                    color: A2Z.okOf(context),
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
              const Divider(height: 20),
              _payRow('المزود', widget.provider.name),
              _payRow('رقم الحساب', _accountCtrl.text),
              _payRow(
                'المبلغ',
                Money.fmt(
                  Money.parse(_amountCtrl.text),
                  withSymbol: true,
                  cur: widget.provider.currency,
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 12),

        // حفظ بالمفضلة — لسداد أسرع في المرة القادمة (بنمط جيب)
        if (!_favSaved)
          Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: A2Z.warnSoftOf(context),
              borderRadius: BorderRadius.circular(14),
              border: Border.all(
                color: A2Z.warnOf(context).withValues(alpha: 0.4),
              ),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  children: [
                    Icon(
                      Icons.star_rounded,
                      size: 16,
                      color: A2Z.warnOf(context),
                    ),
                    const SizedBox(width: 6),
                    Text(
                      'حفظ رقم الحساب في المفضلة؟',
                      style: TextStyle(
                        fontWeight: FontWeight.w600,
                        fontSize: 12,
                        color: A2Z.warnOf(context),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                TextField(
                  controller: _favLabelCtrl,
                  decoration: const InputDecoration(
                    hintText: 'اسم للتمييز: بيتنا / المحل / العداد الرئيسي',
                    isDense: true,
                  ),
                ),
                const SizedBox(height: 8),
                OutlinedButton.icon(
                  onPressed: _busy
                      ? null
                      : () async {
                          setState(() => _busy = true);
                          try {
                            await app.repo.addBillFavorite(
                              app.me!.id,
                              widget.provider.id,
                              _accountCtrl.text,
                              _favLabelCtrl.text,
                            );
                            if (!mounted) return;
                            setState(() {
                              _favSaved = true;
                              _busy = false;
                            });
                            toast(context, 'حُفظ في المفضلة بنجاح');
                            app.bump();
                          } catch (e) {
                            if (!mounted) return;
                            setState(() => _busy = false);
                            toast(context, _friendlyError(e), error: true);
                          }
                        },
                  icon: const Icon(Icons.star_rounded, size: 16),
                  label: const Text('حفظ في المفضلة'),
                ),
              ],
            ),
          ),
      ],
    );
  }

  // ==================== زر التأكيد الثابت حسب المرحلة ====================
  Widget _buildFooterCta(AppState app, Pocket selPocket) {
    if (_receiptEntry != null) {
      return SizedBox(
        height: 52,
        child: FilledButton.icon(
          style: FilledButton.styleFrom(
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(15),
            ),
          ),
          onPressed: () {
            Navigator.pop(context);
            app.bump();
          },
          icon: const Icon(Icons.check_rounded, size: 20),
          label: const Text(
            'تم — عودة للفواتير',
            style: TextStyle(fontSize: 14.5, fontWeight: FontWeight.w600),
          ),
        ),
      );
    }
    if (_previewMode) {
      return Row(
        children: [
          Expanded(
            child: SizedBox(
              height: 52,
              child: OutlinedButton(
                style: OutlinedButton.styleFrom(
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(15),
                  ),
                ),
                onPressed: _busy
                    ? null
                    : () => setState(() => _previewMode = false),
                child: const Text(
                  'رجوع وتعديل',
                  style: TextStyle(fontWeight: FontWeight.w600),
                ),
              ),
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            flex: 2,
            child: SizedBox(
              height: 52,
              child: FilledButton.icon(
                style: FilledButton.styleFrom(
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(15),
                  ),
                ),
                onPressed: _busy
                    ? null
                    : () => _executePay(app, app.me!.id, dryRun: false),
                icon: _busy
                    ? SizedBox(
                        width: 18,
                        height: 18,
                        child: CircularProgressIndicator(
                          strokeWidth: 2,
                          color: Theme.of(context).colorScheme.onPrimary,
                        ),
                      )
                    : const Icon(Icons.lock_outline_rounded, size: 18),
                label: const Text(
                  'تأكيد السداد',
                  style: TextStyle(fontSize: 14.5, fontWeight: FontWeight.w600),
                ),
              ),
            ),
          ),
        ],
      );
    }
    final valid = _entryValid;
    return SizedBox(
      height: 52,
      child: FilledButton.icon(
        style: FilledButton.styleFrom(
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(15),
          ),
          backgroundColor: valid
              ? null
              : A2Z.lineOf(context).withValues(alpha: 0.4),
          foregroundColor: valid ? null : A2Z.ink3Of(context),
        ),
        onPressed: valid && !_busy
            ? () => _executePay(app, app.me!.id, dryRun: true)
            : null,
        icon: _busy
            ? SizedBox(
                width: 18,
                height: 18,
                child: CircularProgressIndicator(
                  strokeWidth: 2,
                  color: Theme.of(context).colorScheme.onPrimary,
                ),
              )
            : const Icon(Icons.arrow_forward_rounded, size: 20),
        label: const Text(
          'متابعة للمعاينة',
          style: TextStyle(fontSize: 14.5, fontWeight: FontWeight.w600),
        ),
      ),
    );
  }

  Widget _whiteChip(String text) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 3),
      decoration: BoxDecoration(
        color: Colors.white.withValues(alpha: 0.22),
        borderRadius: BorderRadius.circular(9),
      ),
      child: Text(
        text,
        style: const TextStyle(
          fontSize: 9.5,
          fontWeight: FontWeight.w600,
          color: Colors.white,
        ),
      ),
    );
  }

  void _executePay(AppState app, int userId, {required bool dryRun}) async {
    final acc = _accountCtrl.text.trim();
    final amt = Money.parse(_amountCtrl.text);
    if (acc.length < 3) {
      toast(context, 'رقم الحساب غير صالح', error: true);
      return;
    }
    if (amt <= 0) {
      toast(context, 'يرجى إدخال مبلغ صحيح', error: true);
      return;
    }
    setState(() => _busy = true);
    final r = await app.eng.payBill(
      userId: userId,
      providerId: widget.provider.id,
      accountNo: acc,
      amount: amt,
      pocketId: _selectedPocketId,
      preview: dryRun,
    );
    if (!mounted) return;
    setState(() => _busy = false);

    if (r.ok) {
      if (dryRun) {
        setState(() {
          _previewMode = true;
          _previewLines = r.data['preview'] as List<dynamic>?;
          _debitAmountPreview = r.data['debitAmount'] as int?;
        });
      } else {
        setState(() {
          _receiptEntry = (r.data['entryNumber'] as String?) ?? 'JE-SUCCESS';
        });
        app.bump();
      }
    } else {
      toast(context, r.message, error: true);
    }
  }

  Widget _payRow(String label, String value) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Text(
            label,
            style: TextStyle(fontSize: 11, color: A2Z.ink3Of(context)),
          ),
          Flexible(
            child: Text(
              value,
              textAlign: TextAlign.end,
              style: TextStyle(
                fontWeight: FontWeight.w600,
                fontSize: 12,
                fontFamily: 'A2Z',
                color: A2Z.inkOf(context),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

// ==================== تقسيم الفاتورة مع الأصدقاء (Split Bill) ====================
class SplitBillPage extends StatefulWidget {
  const SplitBillPage({super.key});

  @override
  State<SplitBillPage> createState() => _SplitBillPageState();
}

class _SplitBillPageState extends State<SplitBillPage> {
  @override
  Widget build(BuildContext context) {
    final app = context.watch<AppState>();
    final me = app.me!;

    return Scaffold(
      appBar: A2ZAppBar(
        title: 'تقسيم الفاتورة',
        actions: [
          IconButton(
            icon: const Icon(Icons.add_circle_outline),
            tooltip: 'تقسيم جديد',
            onPressed: () => _openCreateSplitSheet(context, app),
          ),
        ],
      ),
      body: RefreshIndicator(
        onRefresh: () async => app.bump(),
        child: ListView(
          padding: const EdgeInsets.all(16),
          children: [
            // ترويسة ترويجية
            Container(
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(
                gradient: A2Z.brandGradient,
                borderRadius: BorderRadius.circular(16),
              ),
              child: Row(
                children: [
                  Icon(
                    Icons.receipt_long_rounded,
                    size: 32,
                    color: A2Z.primaryOf(context),
                  ),
                  SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'تقسيم الفواتير مع الأصدقاء',
                          style: TextStyle(
                            color: Colors.white,
                            fontWeight: FontWeight.w600,
                            fontSize: 15,
                          ),
                        ),
                        SizedBox(height: 2),
                        Text(
                          'قسّم فاتورة المطعم أو النزهة وادفع حصتك بنقرة واحدة من المحفظة',
                          style: TextStyle(color: Colors.white70, fontSize: 11),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 16),

            // الحصص المعلقة المطلوبة من المستخدم
            FutureBuilder<List<SplitBillParticipant>>(
              future: app.repo.pendingSplitSharesForPhone(me.phone),
              builder: (ctx, snap) {
                if (snap.hasError) {
                  return Padding(
                    padding: const EdgeInsets.symmetric(vertical: 12),
                    child: ErrorRetryCard(
                      label: 'تعذر تحميل الحصص المعلقة',
                      onRetry: () => app.bump(),
                    ),
                  );
                }
                final pendingShares = snap.data ?? [];
                if (pendingShares.isEmpty) return const SizedBox.shrink();
                return Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const SectionHead(
                      icon: '',
                      title: 'حصص بانتظار سدادك',
                      sub: 'فواتير شاركت بها مع الأصدقاء',
                    ),
                    ...pendingShares.map(
                      (p) => Card(
                        margin: const EdgeInsets.only(bottom: 10),
                        color: A2Z.warnSoftOf(context),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(14),
                          side: BorderSide(color: A2Z.warnOf(context)),
                        ),
                        child: Padding(
                          padding: const EdgeInsets.all(14),
                          child: Row(
                            children: [
                              Icon(
                                Icons.restaurant_rounded,
                                size: 24,
                                color: A2Z.primaryOf(context),
                              ),
                              const SizedBox(width: 10),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      'حصتك المطلوبة: ${Money.fmt(p.amount, withSymbol: true)}',
                                      style: TextStyle(
                                        fontWeight: FontWeight.w600,
                                        fontSize: 14,
                                        color: A2Z.inkOf(context),
                                      ),
                                    ),
                                    Text(
                                      'الاسم المسجل: ${p.name}',
                                      style: TextStyle(
                                        fontSize: 11,
                                        color: A2Z.inkSoftOf(context),
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                              FilledButton.icon(
                                style: FilledButton.styleFrom(
                                  backgroundColor: A2Z.okOf(context),
                                ),
                                onPressed: () async {
                                  final ok = await confirmMoney(
                                    context,
                                    title: 'سداد حصتك من الفاتورة',
                                    amountLine: Money.fmt(
                                      p.amount,
                                      withSymbol: true,
                                    ),
                                    confirmLabel: 'سداد الحصة الآن',
                                  );
                                  if (!ok || !context.mounted) return;
                                  final r = await app.orders
                                      .paySplitBillParticipant(
                                        participantId: p.id,
                                        payerUserId: me.id,
                                      );
                                  if (!context.mounted) return;
                                  toast(context, r.message, error: !r.ok);
                                  if (r.ok) app.bump();
                                },
                                icon: const Icon(Icons.check, size: 16),
                                label: const Text('سدد حصتي'),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(height: 14),
                  ],
                );
              },
            ),

            // الفواتير التي أنشأها المستخدم
            const SectionHead(
              icon: '',
              title: 'فواتيري المقسمة',
              sub: 'سجل الفواتير التي قمت بتقسيمها',
            ),
            FutureBuilder<List<SplitBill>>(
              future: app.repo.splitBills(userId: me.id),
              builder: (ctx, snap) {
                if (snap.hasError) {
                  return Padding(
                    padding: const EdgeInsets.symmetric(vertical: 12),
                    child: ErrorRetryCard(
                      label: 'تعذر تحميل الفواتير المقسمة',
                      onRetry: () => app.bump(),
                    ),
                  );
                }
                final bills = snap.data ?? [];
                if (bills.isEmpty) {
                  return const EmptyState(
                    icon: '',
                    title: 'لا توجد فواتير مقسمة',
                    sub: 'انقر على "تقسيم جديد" لتقسيم أي فاتورة مع الأصدقاء',
                  );
                }
                return Column(
                  children: bills.map((b) => _SplitBillCard(bill: b)).toList(),
                );
              },
            ),
          ],
        ),
      ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => _openCreateSplitSheet(context, app),
        icon: const Icon(Icons.group_add),
        label: const Text('تقسيم فاتورة جديدة'),
      ),
    );
  }

  void _openCreateSplitSheet(BuildContext context, AppState app) {
    final titleCtrl = TextEditingController(text: 'غداء مع الأصدقاء');
    final amountCtrl = TextEditingController();
    final p1Name = TextEditingController(text: 'أحمد');
    final p1Phone = TextEditingController(text: '777111222');
    final p2Name = TextEditingController(text: 'محمد');
    final p2Phone = TextEditingController(text: '777333444');

    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      builder: (ctx) => Padding(
        padding: EdgeInsets.only(bottom: MediaQuery.of(ctx).viewInsets.bottom),
        child: Container(
          padding: const EdgeInsets.all(22),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const Text(
                'تقسيم فاتورة جديدة',
                style: TextStyle(fontWeight: FontWeight.w600, fontSize: 17),
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: 14),
              TextField(
                controller: titleCtrl,
                decoration: const InputDecoration(
                  labelText: 'عنوان الفاتورة أو المناسبة',
                ),
              ),
              const SizedBox(height: 10),
              TextField(
                controller: amountCtrl,
                keyboardType: const TextInputType.numberWithOptions(
                  decimal: true,
                ),
                decoration: const InputDecoration(
                  labelText: 'إجمالي مبلغ الفاتورة (ر.ي)',
                  prefixIcon: Icon(Icons.receipt),
                ),
              ),
              const SizedBox(height: 14),
              const Text(
                'المشاركون في الفاتورة:',
                style: TextStyle(fontWeight: FontWeight.w600, fontSize: 13),
              ),
              const SizedBox(height: 8),
              Row(
                children: [
                  Expanded(
                    child: TextField(
                      controller: p1Name,
                      decoration: const InputDecoration(
                        labelText: 'اسم الصديق 1',
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: TextField(
                      controller: p1Phone,
                      keyboardType: TextInputType.phone,
                      decoration: const InputDecoration(labelText: 'رقم هاتفه'),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              Row(
                children: [
                  Expanded(
                    child: TextField(
                      controller: p2Name,
                      decoration: const InputDecoration(
                        labelText: 'اسم الصديق 2',
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: TextField(
                      controller: p2Phone,
                      keyboardType: TextInputType.phone,
                      decoration: const InputDecoration(labelText: 'رقم هاتفه'),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 16),
              FilledButton(
                onPressed: () async {
                  final total = Money.parse(amountCtrl.text);
                  if (total <= 0) {
                    toast(ctx, 'يرجى إدخال مبلغ صحيح', error: true);
                    return;
                  }
                  // تقسيم بالتساوي على 3 (أنا + 2 أصدقاء)
                  final perPerson = total ~/ 3;
                  final r = await app.orders.createSplitBill(
                    creatorId: app.me!.id,
                    totalAmountMinor: total,
                    currency: 'YER',
                    title: titleCtrl.text,
                    participants: [
                      {
                        'name': p1Name.text.trim(),
                        'phone': p1Phone.text.trim(),
                        'amount': perPerson,
                      },
                      {
                        'name': p2Name.text.trim(),
                        'phone': p2Phone.text.trim(),
                        'amount': perPerson,
                      },
                    ],
                  );
                  if (!ctx.mounted) return;
                  Navigator.pop(ctx);
                  toast(context, r.message, error: !r.ok);
                  if (r.ok) app.bump();
                },
                child: const Text('إنشاء تقسيم الفاتورة وإرسال الدعوات'),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _SplitBillCard extends StatelessWidget {
  final SplitBill bill;
  const _SplitBillCard({required this.bill});

  @override
  Widget build(BuildContext context) {
    final isSettled = bill.status == 'SETTLED';
    return Card(
      margin: const EdgeInsets.only(bottom: 12),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(16),
        side: BorderSide(
          color: isSettled ? A2Z.okOf(context) : A2Z.lineOf(context),
        ),
      ),
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 8,
                    vertical: 4,
                  ),
                  decoration: BoxDecoration(
                    color: A2Z.warnSoftOf(context),
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: Text(
                    bill.code,
                    style: TextStyle(
                      fontWeight: FontWeight.w600,
                      fontSize: 12,
                      color: A2Z.warnOf(context),
                      fontFamily: 'A2Z',
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    bill.title,
                    style: const TextStyle(
                      fontWeight: FontWeight.w600,
                      fontSize: 14,
                    ),
                  ),
                ),
                StatusChip(
                  isSettled ? 'مكتملة بالكامل' : 'قيد السداد',
                  tone: isSettled ? 'ok' : 'warn',
                  small: true,
                ),
              ],
            ),
            const Divider(height: 18),
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text(
                  'إجمالي الفاتورة:',
                  style: TextStyle(fontSize: 12, color: A2Z.ink3Of(context)),
                ),
                Text(
                  Money.fmt(
                    bill.totalAmount,
                    withSymbol: true,
                    cur: bill.currency,
                  ),
                  style: const TextStyle(
                    fontWeight: FontWeight.w600,
                    fontSize: 14,
                    fontFamily: 'A2Z',
                  ),
                ),
              ],
            ),
            const SizedBox(height: 8),
            Text(
              'حالة المشاركين:',
              style: TextStyle(
                fontSize: 11,
                fontWeight: FontWeight.w600,
                color: A2Z.ink3Of(context),
              ),
            ),
            const SizedBox(height: 6),
            ...bill.participants.map(
              (p) => Padding(
                padding: const EdgeInsets.symmetric(vertical: 2),
                child: Row(
                  children: [
                    Icon(
                      p.status == 'PAID'
                          ? Icons.check_circle_rounded
                          : Icons.radio_button_unchecked_rounded,
                      size: 12,
                      color: p.status == 'PAID'
                          ? A2Z.okOf(context)
                          : A2Z.mutedOf(context),
                    ),
                    const SizedBox(width: 6),
                    Text(
                      p.name,
                      style: const TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    const Spacer(),
                    Text(
                      Money.fmt(p.amount, withSymbol: true),
                      style: const TextStyle(fontSize: 12, fontFamily: 'A2Z'),
                    ),
                    const SizedBox(width: 8),
                    Text(
                      p.status == 'PAID' ? 'سدّد' : 'بانتظار',
                      style: TextStyle(
                        fontSize: 11,
                        color: p.status == 'PAID'
                            ? A2Z.okOf(context)
                            : A2Z.warnOf(context),
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

// ==================== الضمان المالي P2P Escrow ====================
class EscrowPage extends StatefulWidget {
  const EscrowPage({super.key});

  @override
  State<EscrowPage> createState() => _EscrowPageState();
}

class _EscrowPageState extends State<EscrowPage> {
  @override
  Widget build(BuildContext context) {
    final app = context.watch<AppState>();
    final me = app.me!;

    return Scaffold(
      appBar: A2ZAppBar(
        title: 'الضمان المالي (P2P Escrow)',
        actions: [
          IconButton(
            icon: const Icon(Icons.add_moderator),
            tooltip: 'إنشاء ضمان مالي',
            onPressed: () => _openCreateEscrowSheet(context, app),
          ),
        ],
      ),
      body: RefreshIndicator(
        onRefresh: () async => app.bump(),
        child: FutureBuilder<List<EscrowLink>>(
          future: app.repo.escrowLinks(creatorId: me.id),
          builder: (ctx, snap) {
            if (snap.hasError) {
              return ErrorRetryCard(
                  label: 'تعذر تحميل عمليات الضمان',
                  onRetry: () => app.bump(),
                );
            }
            if (snap.connectionState == ConnectionState.waiting &&
                !snap.hasData) {
              // v16.46.3: هيكل بدل الدوار — بطاقة تعريفية ثم قائمة معروفة الشكل
              return Semantics(
                container: true,
                label: 'جارٍ تحميل الضمانات…',
                excludeSemantics: true,
                child: const Padding(
                  padding: EdgeInsets.fromLTRB(16, 16, 16, 24),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      A2ZSkeleton(height: 96, radius: 16),
                      SizedBox(height: 16),
                      A2ZSkeletonList(count: 3),
                    ],
                  ),
                ),
              );
            }
            final links = snap.data ?? [];
            return ListView(
              padding: const EdgeInsets.all(16),
              children: [
                Container(
                  padding: const EdgeInsets.all(16),
                  decoration: BoxDecoration(
                    gradient: A2Z.brandGradient,
                    borderRadius: BorderRadius.circular(16),
                  ),
                  child: Row(
                    children: [
                      Icon(
                        Icons.shield_rounded,
                        size: 32,
                        color: A2Z.brandTextOf(context),
                      ),
                      SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              'حماية المعاملات المالية المباشرة',
                              style: TextStyle(
                                color: Colors.white,
                                fontWeight: FontWeight.w600,
                                fontSize: 15,
                              ),
                            ),
                            SizedBox(height: 2),
                            Text(
                              'يُحجز المبلغ في خزنة المنصة الآمنة ولا يُصرف للبائع إلا بعد موافقتك واستلامك للبضاعة',
                              style: TextStyle(
                                color: Colors.white70,
                                fontSize: 11,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 16),
                const SectionHead(
                  icon: '',
                  title: 'عمليات الضمان المالي النشطة',
                  sub: 'المبالغ المحجوزة بحساب الأمانة 2101',
                ),
                if (links.isEmpty)
                  const EmptyState(
                    icon: '',
                    title: 'لا توجد ضمانات مالية',
                    sub:
                        'أنشئ رابط ضمان مالي آمن لمعاملاتك التجارية وبيوعك الشخصية',
                  )
                else
                  ...links.map((esc) => _EscrowCard(esc: esc)),
              ],
            );
          },
        ),
      ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => _openCreateEscrowSheet(context, app),
        icon: const Icon(Icons.add_moderator),
        label: const Text('إنشاء رابط ضمان'),
      ),
    );
  }

  void _openCreateEscrowSheet(BuildContext context, AppState app) {
    final titleCtrl = TextEditingController(text: 'شراء هاتف مستعمل');
    final amountCtrl = TextEditingController();
    final descCtrl = TextEditingController(
      text: 'معاينة الجهاز واستلامه شخصياً قبل تحرير المبلغ',
    );
    // هاتف الطرف الآخر (البائع) — يُحفظ مع الرابط ليكون هو المستفيد عند التحرير
    final partyPhoneCtrl = TextEditingController();

    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      builder: (ctx) => Padding(
        padding: EdgeInsets.only(bottom: MediaQuery.of(ctx).viewInsets.bottom),
        child: Container(
          padding: const EdgeInsets.all(22),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const Text(
                'إنشاء ضمان مالي معلق',
                style: TextStyle(fontWeight: FontWeight.w600, fontSize: 17),
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: 14),
              TextField(
                controller: titleCtrl,
                decoration: const InputDecoration(labelText: 'موضوع المعاملة'),
              ),
              const SizedBox(height: 10),
              TextField(
                controller: amountCtrl,
                keyboardType: const TextInputType.numberWithOptions(
                  decimal: true,
                ),
                decoration: const InputDecoration(
                  labelText: 'مبلغ الضمان المحجوز (ر.ي)',
                  prefixIcon: Icon(Icons.payments),
                ),
              ),
              const SizedBox(height: 10),
              TextField(
                controller: descCtrl,
                decoration: const InputDecoration(
                  labelText: 'شروط تحرير المبلغ',
                ),
              ),
              const SizedBox(height: 10),
              TextField(
                controller: partyPhoneCtrl,
                keyboardType: TextInputType.phone,
                decoration: const InputDecoration(
                  labelText:
                      'هاتف الطرف الآخر (اختياري لكنه مطلوب قبل التحرير)',
                  prefixIcon: Icon(Icons.person_search),
                ),
              ),
              const SizedBox(height: 16),
              FilledButton(
                onPressed: () async {
                  final amt = Money.parse(amountCtrl.text);
                  if (amt <= 0) {
                    toast(ctx, 'يرجى إدخال مبلغ صحيح', error: true);
                    return;
                  }
                  // تحديد الطرف الآخر بالهاتف إن أُدخل — يجب أن يكون مستخدماً مسجلاً
                  User? party;
                  final partyPhone = partyPhoneCtrl.text.trim();
                  if (partyPhone.isNotEmpty) {
                    try {
                      party = await app.repo.userByPhone(partyPhone);
                    } catch (_) {
                      party = null;
                    }
                    if (!ctx.mounted) return;
                    if (party == null) {
                      toast(
                        ctx,
                        'لم يتم العثور على مستخدم مسجل بهذا الرقم — تحقق من رقم هاتف الطرف الآخر',
                        error: true,
                      );
                      return;
                    }
                  }
                  final ok = await confirmMoney(
                    context,
                    title: 'حجز مبلغ الضمان المالي',
                    amountLine:
                        'حجز ${Money.fmt(amt, withSymbol: true)} في أمانة المنصة',
                    sub: party == null
                        ? 'لم تُحدد الطرف الآخر — لن يمكنك تحرير المبلغ إلا بعد تحديده عند الإنشاء'
                        : 'المستفيد عند التحرير: ${party.name} (${party.phone})',
                    confirmLabel: 'حجز وإنشاء الضمان',
                  );
                  if (!ok || !ctx.mounted) return;
                  final r = await app.orders.createEscrowLink(
                    creatorId: app.me!.id,
                    amountMinor: amt,
                    currency: 'YER',
                    title: titleCtrl.text,
                    desc: descCtrl.text,
                  );
                  if (!ctx.mounted) return;
                  if (r.ok && party != null) {
                    // ربط الطرف الآخر بالرابط (buyerUserId) ليُستخدم كمستفيد عند التحرير
                    final escrowId = r.data['id'];
                    if (escrowId is int) {
                      try {
                        final d = await app.orders.db;
                        await d.update(
                          'escrow_links',
                          {'buyerUserId': party.id},
                          where: 'id = ?',
                          whereArgs: [escrowId],
                        );
                      } catch (_) {}
                    }
                  }
                  Navigator.pop(ctx);
                  toast(context, r.message, error: !r.ok);
                  if (r.ok) app.bump();
                },
                child: const Text('حجز المبلغ وتوليد كود الضمان'),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _EscrowCard extends StatelessWidget {
  final EscrowLink esc;
  const _EscrowCard({required this.esc});

  static bool _hasParty(EscrowLink e) =>
      e.buyerUserId != null && e.buyerUserId != 0;

  /// اسم الطرف الآخر المرتبط بالرابط (أو null عند تعذر القراءة)
  static Future<User?> _loadParty(AppState app, int id) async {
    try {
      return await app.repo.user(id);
    } catch (_) {
      return null;
    }
  }

  @override
  Widget build(BuildContext context) {
    final app = context.read<AppState>();
    final isActive = esc.status == 'ACTIVE';

    return Card(
      margin: const EdgeInsets.only(bottom: 12),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(16),
        side: BorderSide(
          color: isActive ? A2Z.primaryOf(context) : A2Z.lineOf(context),
        ),
      ),
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 8,
                    vertical: 4,
                  ),
                  decoration: BoxDecoration(
                    color: A2Z.primary.withValues(alpha: 0.15),
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: Text(
                    esc.code,
                    style: const TextStyle(
                      fontWeight: FontWeight.w600,
                      fontSize: 12,
                      color: A2Z.primary,
                      fontFamily: 'A2Z',
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    esc.title,
                    style: const TextStyle(
                      fontWeight: FontWeight.w600,
                      fontSize: 14,
                    ),
                  ),
                ),
                StatusChip(
                  esc.status == 'ACTIVE'
                      ? 'محجوز بالأمانة'
                      : (esc.status == 'COMPLETED'
                            ? 'محرر للبائع'
                            : 'مسترد ومُلغى'),
                  tone: esc.status == 'ACTIVE'
                      ? 'warn'
                      : (esc.status == 'COMPLETED' ? 'ok' : 'bad'),
                  small: true,
                ),
              ],
            ),
            const Divider(height: 18),
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text(
                  'قيمة الضمان:',
                  style: TextStyle(fontSize: 12, color: A2Z.ink3Of(context)),
                ),
                Text(
                  Money.fmt(esc.amount, withSymbol: true, cur: esc.currency),
                  style: TextStyle(
                    fontWeight: FontWeight.w600,
                    fontSize: 15,
                    fontFamily: 'A2Z',
                    color: A2Z.okOf(context),
                  ),
                ),
              ],
            ),
            if (esc.desc.isNotEmpty) ...[
              const SizedBox(height: 6),
              Text(
                'الشروط: ${esc.desc}',
                style: TextStyle(fontSize: 11.5, color: A2Z.ink3Of(context)),
              ),
            ],
            // الطرف الآخر (المستفيد) — يُحدد برقم هاتفه عند إنشاء الرابط
            Padding(
              padding: const EdgeInsets.only(top: 6),
              child: _hasParty(esc)
                  ? FutureBuilder<User?>(
                      future: _loadParty(app, esc.buyerUserId!),
                      builder: (context, s) => Text(
                        'الطرف الآخر: ${s.data?.name ?? (s.connectionState == ConnectionState.done ? 'مستخدم #${esc.buyerUserId}' : '…')}',
                        style: TextStyle(
                          fontSize: 11.5,
                          fontWeight: FontWeight.w700,
                          color: A2Z.inkSoftOf(context),
                        ),
                      ),
                    )
                  : Text(
                      esc.status == 'ACTIVE'
                          ? 'الطرف الآخر: لم يُحدد — يلزم تحديده عند إنشاء الرابط قبل التحرير'
                          : 'الطرف الآخر: لم يُحدد',
                      style: TextStyle(
                        fontSize: 11.5,
                        color: A2Z.warnOf(context),
                      ),
                    ),
            ),
            if (isActive) ...[
              const SizedBox(height: 12),
              Row(
                children: [
                  Expanded(
                    child: FilledButton.icon(
                      style: FilledButton.styleFrom(
                        backgroundColor: A2Z.okOf(context),
                      ),
                      onPressed: () async {
                        // لا تحرير إلى مستخدم مفترض — المستفيد هو الطرف الآخر المحدد بالرابط فقط
                        if (!_hasParty(esc)) {
                          toast(
                            context,
                            'حدد الطرف الآخر (رقم هاتفه) عند إنشاء الرابط قبل التحرير',
                            error: true,
                          );
                          return;
                        }
                        final ok = await confirmMoney(
                          context,
                          title: 'تحرير مبلغ الضمان',
                          amountLine:
                              'هل استلمت البضاعة وتؤكد تحرير ${Money.fmt(esc.amount, withSymbol: true)} للطرف الآخر؟',
                          confirmLabel: 'تحرير المبلغ فوراً',
                        );
                        if (!ok || !context.mounted) return;
                        // المستفيد هو الطرف الآخر المحفوظ في الرابط (buyerUserId)
                        final r = await app.orders.releaseEscrowLink(
                          escrowId: esc.id,
                          actorId: app.me!.id,
                          beneficiaryUserId: esc.buyerUserId!,
                        );
                        if (!context.mounted) return;
                        toast(context, r.message, error: !r.ok);
                        if (r.ok) app.bump();
                      },
                      icon: const Icon(Icons.lock_open, size: 16),
                      label: const Text('تحرير للبائع'),
                    ),
                  ),
                  const SizedBox(width: 8),
                  OutlinedButton.icon(
                    style: OutlinedButton.styleFrom(
                      foregroundColor: A2Z.destructiveOf(context),
                    ),
                    onPressed: () async {
                      final ok = await confirmMoney(
                        context,
                        title: 'إلغاء واسترداد الضمان',
                        amountLine:
                            'هل تود إلغاء المعاملة واستعادة ${Money.fmt(esc.amount, withSymbol: true)} لمحفظتك؟',
                        confirmLabel: 'إلغاء واسترداد',
                        danger: true,
                      );
                      if (!ok || !context.mounted) return;
                      final r = await app.orders.cancelEscrowLink(
                        escrowId: esc.id,
                        actorId: app.me!.id,
                      );
                      if (!context.mounted) return;
                      toast(context, r.message, error: !r.ok);
                      if (r.ok) app.bump();
                    },
                    icon: const Icon(Icons.cancel_outlined, size: 16),
                    label: const Text('إلغاء'),
                  ),
                ],
              ),
            ],
          ],
        ),
      ),
    );
  }
}

// ==================== الحوالات الدورية المجدولة ====================
class RecurringPage extends StatefulWidget {
  const RecurringPage({super.key});

  @override
  State<RecurringPage> createState() => _RecurringPageState();
}

class _RecurringPageState extends State<RecurringPage> {
  @override
  Widget build(BuildContext context) {
    final app = context.watch<AppState>();
    final me = app.me!;

    return Scaffold(
      appBar: A2ZAppBar(
        title: 'الحوالات الدورية',
        actions: [
          IconButton(
            icon: const Icon(Icons.schedule),
            tooltip: 'جدولة حوالة',
            onPressed: () => _openCreateRecurringSheet(context, app),
          ),
        ],
      ),
      body: RefreshIndicator(
        onRefresh: () async => app.bump(),
        child: FutureBuilder<List<RecurringPayment>>(
          future: app.repo.recurringPayments(userId: me.id),
          builder: (ctx, snap) {
            if (snap.hasError) {
              return ErrorRetryCard(
                  label: 'تعذر تحميل الحوالات الدورية',
                  onRetry: () => app.bump(),
                );
            }
            if (snap.connectionState == ConnectionState.waiting &&
                !snap.hasData) {
              // v16.46.3: هيكل بدل الدوار — بطاقة تعريفية ثم قائمة معروفة الشكل
              return Semantics(
                container: true,
                label: 'جارٍ تحميل الحوالات الدورية…',
                excludeSemantics: true,
                child: const Padding(
                  padding: EdgeInsets.fromLTRB(16, 16, 16, 24),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      A2ZSkeleton(height: 96, radius: 16),
                      SizedBox(height: 16),
                      A2ZSkeletonList(count: 3),
                    ],
                  ),
                ),
              );
            }
            final list = snap.data ?? [];
            return ListView(
              padding: const EdgeInsets.all(16),
              children: [
                Container(
                  padding: const EdgeInsets.all(16),
                  decoration: BoxDecoration(
                    gradient: A2Z.brandGradient,
                    borderRadius: BorderRadius.circular(16),
                  ),
                  child: Row(
                    children: [
                      Icon(
                        Icons.currency_exchange_rounded,
                        size: 32,
                        color: A2Z.primaryOf(context),
                      ),
                      SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              'التحويل التلقائي المجدول',
                              style: TextStyle(
                                color: Colors.white,
                                fontWeight: FontWeight.w600,
                                fontSize: 15,
                              ),
                            ),
                            SizedBox(height: 2),
                            Text(
                              'جدول مصاريف العائلة، إيجار المنزل، أو الاشتراكات بانتظام وبلا قلق من النسيان',
                              style: TextStyle(
                                color: Colors.white70,
                                fontSize: 11,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 16),
                const SectionHead(
                  icon: '',
                  title: 'حوالاتي المجدولة',
                  sub: 'تُنفذ آلياً وفق التوقيت المحدد',
                ),
                if (list.isEmpty)
                  const EmptyState(
                    icon: '',
                    title: 'لا توجد حوالات دورية مجدولة',
                    sub: 'انقر على الزر بالأسفل لجدولة حوالة شهرية أو أسبوعية',
                  )
                else
                  ...list.map(
                    (rec) => Card(
                      margin: const EdgeInsets.only(bottom: 10),
                      child: ListTile(
                        leading: Icon(
                          Icons.autorenew_rounded,
                          size: 24,
                          color: A2Z.primaryOf(context),
                        ),
                        title: Text(
                          rec.title,
                          style: const TextStyle(
                            fontWeight: FontWeight.w600,
                            fontSize: 14,
                          ),
                        ),
                        subtitle: Text(
                          'إلى: ${rec.recipientPhone} • ${rec.frequency == "MONTHLY" ? "شهرياً" : "أسبوعياً"}',
                          style: TextStyle(
                            fontSize: 11.5,
                            color: A2Z.ink3Of(context),
                          ),
                        ),
                        trailing: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Text(
                              Money.fmt(
                                rec.amount,
                                withSymbol: true,
                                cur: rec.currency,
                              ),
                              style: const TextStyle(
                                fontWeight: FontWeight.w600,
                                fontSize: 13,
                                fontFamily: 'A2Z',
                              ),
                            ),
                            const SizedBox(width: 8),
                            Switch(
                              value: rec.active,
                              onChanged: (v) async {
                                final r = await app.orders
                                    .toggleRecurringPayment(
                                      recurringId: rec.id,
                                      userId: me.id,
                                    );
                                if (!context.mounted) return;
                                toast(context, r.message, error: !r.ok);
                                if (r.ok) app.bump();
                              },
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
              ],
            );
          },
        ),
      ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => _openCreateRecurringSheet(context, app),
        icon: const Icon(Icons.add_alarm),
        label: const Text('جدولة حوالة جديدة'),
      ),
    );
  }

  void _openCreateRecurringSheet(BuildContext context, AppState app) {
    final titleCtrl = TextEditingController(text: 'مصروف العائلة الشهري');
    final phoneCtrl = TextEditingController(text: '777000111');
    final amountCtrl = TextEditingController();
    String freq = 'MONTHLY';

    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setSheetState) => Padding(
          padding: EdgeInsets.only(
            bottom: MediaQuery.of(ctx).viewInsets.bottom,
          ),
          child: Container(
            padding: const EdgeInsets.all(22),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                const Text(
                  'جدولة حوالة دورية',
                  style: TextStyle(fontWeight: FontWeight.w600, fontSize: 17),
                  textAlign: TextAlign.center,
                ),
                const SizedBox(height: 14),
                TextField(
                  controller: titleCtrl,
                  decoration: const InputDecoration(
                    labelText: 'مسمى الحوالة (مثال: إيجار، مصروف)',
                  ),
                ),
                const SizedBox(height: 10),
                TextField(
                  controller: phoneCtrl,
                  keyboardType: TextInputType.phone,
                  decoration: const InputDecoration(
                    labelText: 'رقم هاتف المستلم',
                  ),
                ),
                const SizedBox(height: 10),
                TextField(
                  controller: amountCtrl,
                  keyboardType: const TextInputType.numberWithOptions(
                    decimal: true,
                  ),
                  decoration: const InputDecoration(
                    labelText: 'المبلغ المجدول (ر.ي)',
                    prefixIcon: Icon(Icons.payments),
                  ),
                ),
                const SizedBox(height: 10),
                SegmentedButton<String>(
                  segments: const [
                    ButtonSegment(value: 'MONTHLY', label: Text('شهرياً')),
                    ButtonSegment(value: 'WEEKLY', label: Text('أسبوعياً')),
                  ],
                  selected: {freq},
                  onSelectionChanged: (s) =>
                      setSheetState(() => freq = s.first),
                ),
                const SizedBox(height: 16),
                FilledButton(
                  onPressed: () async {
                    final amt = Money.parse(amountCtrl.text);
                    if (amt <= 0) {
                      toast(ctx, 'يرجى إدخال مبلغ صحيح', error: true);
                      return;
                    }
                    final r = await app.orders.createRecurringPayment(
                      userId: app.me!.id,
                      recipientPhone: phoneCtrl.text,
                      amountMinor: amt,
                      currency: 'YER',
                      title: titleCtrl.text,
                      frequency: freq,
                      nextRunAt: DateTime.now()
                          .add(const Duration(days: 30))
                          .toIso8601String(),
                    );
                    if (!ctx.mounted) return;
                    Navigator.pop(ctx);
                    toast(context, r.message, error: !r.ok);
                    if (r.ok) app.bump();
                  },
                  child: const Text('حفظ وجدولة الحوالة'),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

// ==================== عناويني المحفوظة ====================
class SavedAddressesPage extends StatefulWidget {
  const SavedAddressesPage({super.key});

  @override
  State<SavedAddressesPage> createState() => _SavedAddressesPageState();
}

class _SavedAddressesPageState extends State<SavedAddressesPage> {
  @override
  Widget build(BuildContext context) {
    final app = context.watch<AppState>();
    final me = app.me!;

    return Scaffold(
      appBar: A2ZAppBar(
        title: 'عناويني المحفوظة',
        actions: [
          IconButton(
            icon: const Icon(Icons.add_location_alt_outlined),
            tooltip: 'إضافة عنوان',
            onPressed: () => _openAddAddressSheet(context, app),
          ),
        ],
      ),
      body: RefreshIndicator(
        onRefresh: () async => app.bump(),
        child: FutureBuilder<List<SavedAddress>>(
          future: app.repo.savedAddresses(me.id),
          builder: (ctx, snap) {
            if (snap.hasError) {
              return ErrorRetryCard(
                  label: 'تعذر تحميل العناوين',
                  onRetry: () => app.bump(),
                );
            }
            if (snap.connectionState == ConnectionState.waiting &&
                !snap.hasData) {
              // v16.46.3: هيكل بدل الدوار — بطاقة تعريفية ثم قائمة معروفة الشكل
              return Semantics(
                container: true,
                label: 'جارٍ تحميل العناوين…',
                excludeSemantics: true,
                child: const Padding(
                  padding: EdgeInsets.fromLTRB(16, 16, 16, 24),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      A2ZSkeleton(height: 96, radius: 16),
                      SizedBox(height: 16),
                      A2ZSkeletonList(count: 3),
                    ],
                  ),
                ),
              );
            }
            final list = snap.data ?? [];
            return ListView(
              padding: const EdgeInsets.all(16),
              children: [
                const SectionHead(
                  icon: '',
                  title: 'عناوين التوصيل',
                  sub: 'اختر العنوان الافتراضي لتسريع إتمام الطلبات',
                ),
                if (list.isEmpty)
                  const EmptyState(
                    icon: '',
                    title: 'لا توجد عناوين محفوظة',
                    sub: 'أضف عنوان منزلك أو عملك لتوصيل سريع ودقيق',
                  )
                else
                  ...list.map(
                    (addr) => Card(
                      margin: const EdgeInsets.only(bottom: 10),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(14),
                        side: BorderSide(
                          color: addr.isDefault
                              ? A2Z.primary
                              : A2Z.lineOf(context),
                          width: addr.isDefault ? 1.5 : 1,
                        ),
                      ),
                      child: ListTile(
                        leading: Container(
                          width: 40,
                          height: 40,
                          decoration: BoxDecoration(
                            color: A2Z.infoSoftOf(context),
                            borderRadius: BorderRadius.circular(12),
                            border: Border.all(
                              color: A2Z
                                  .infoOf(context)
                                  .withValues(alpha: 0.35),
                            ),
                          ),
                          alignment: Alignment.center,
                          child: Icon(
                            addr.label.contains('عمل') ||
                                    addr.label.contains('مكتب')
                                ? Icons.business_rounded
                                : (addr.label.contains('شقة') ||
                                          addr.label.contains('منزل') ||
                                          addr.label.contains('بيت')
                                      ? Icons.home_rounded
                                      : Icons.location_on_rounded),
                            color: A2Z.primaryOf(context),
                            size: 20,
                          ),
                        ),
                        title: Row(
                          children: [
                            Text(
                              addr.label,
                              style: const TextStyle(
                                fontWeight: FontWeight.w600,
                                fontSize: 14,
                              ),
                            ),
                            if (addr.isDefault) ...[
                              const SizedBox(width: 8),
                              const StatusChip(
                                'الافتراضي',
                                tone: 'ok',
                                small: true,
                              ),
                            ],
                          ],
                        ),
                        subtitle: Text(
                          '${addr.city} — ${addr.street} ${addr.details.isNotEmpty ? "(${addr.details})" : ""}',
                          style: TextStyle(
                            fontSize: 11.5,
                            color: A2Z.ink3Of(context),
                          ),
                        ),
                        trailing: IconButton(
                          tooltip: 'حذف العنوان',
                          icon: Icon(
                            Icons.delete_outline,
                            color: A2Z.destructiveOf(context),
                            size: 20,
                          ),
                          onPressed: () async {
                            final r = await app.orders.deleteSavedAddress(
                              userId: me.id,
                              addressId: addr.id,
                            );
                            if (!context.mounted) return;
                            toast(context, r.message, error: !r.ok);
                            if (r.ok) app.bump();
                          },
                        ),
                      ),
                    ),
                  ),
              ],
            );
          },
        ),
      ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => _openAddAddressSheet(context, app),
        icon: const Icon(Icons.add_location_alt),
        label: const Text('إضافة عنوان جديد'),
      ),
    );
  }

  void _openAddAddressSheet(BuildContext context, AppState app) {
    final labelCtrl = TextEditingController(text: 'المنزل');
    final streetCtrl = TextEditingController(
      text: 'شارع حدة، أمام برج الرويشان',
    );
    final detailsCtrl = TextEditingController(text: 'شقة 4، الدور الثاني');
    String emoji = '🏠';

    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      builder: (ctx) => Padding(
        padding: EdgeInsets.only(bottom: MediaQuery.of(ctx).viewInsets.bottom),
        child: Container(
          padding: const EdgeInsets.all(22),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const Text(
                'إضافة عنوان توصيل جديد',
                style: TextStyle(fontWeight: FontWeight.w600, fontSize: 17),
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: 14),
              TextField(
                controller: labelCtrl,
                decoration: const InputDecoration(
                  labelText: 'مسمى العنوان (مثال: المنزل، المكتب)',
                ),
              ),
              const SizedBox(height: 10),
              TextField(
                controller: streetCtrl,
                decoration: const InputDecoration(labelText: 'الشارع والحي'),
              ),
              const SizedBox(height: 10),
              TextField(
                controller: detailsCtrl,
                decoration: const InputDecoration(
                  labelText: 'تفاصيل إضافية (رقم المبنى، الشقة)',
                ),
              ),
              const SizedBox(height: 16),
              FilledButton(
                onPressed: () async {
                  if (streetCtrl.text.trim().isEmpty) {
                    toast(ctx, 'يرجى كتابة الشارع', error: true);
                    return;
                  }
                  final r = await app.orders.saveDeliveryAddress(
                    userId: app.me!.id,
                    label: labelCtrl.text,
                    street: streetCtrl.text,
                    details: detailsCtrl.text,
                    emoji: emoji,
                    isDefault: true,
                  );
                  if (!ctx.mounted) return;
                  Navigator.pop(ctx);
                  toast(context, r.message, error: !r.ok);
                  if (r.ok) app.bump();
                },
                child: const Text('حفظ العنوان'),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
