// ============================================================
// A2Z HORIZON — الطابعة الحرارية بلوتوث (REQ العميل 2/12)
// «وقاراء الباركود والكيبورد والطابعة — هاذولا ضروري علشان نجرب
// الادخال والبيع»
//
// قارئ الباركود والكيبورد الفعليان يعملان أصلاً (HID: يكتبان في حقول
// POS المركزة تلقائياً ويرسلان عند Enter) — هذه الخدمة تكمل الثلاثي:
// طباعة فاتورة نقطة البيع على أي طابعة حرارية 80mm عبر البلوتوث.
//
// الفاتورة تُرسم widget ثم تُصوَّر (RepaintBoundary) وتُحول PNG ثم
// أوامر raster ESC/POS (GS v 0) — هذا يضمن العربية والأرقام والرموز
// تُطبع صحيحة على أي طابعة (لا اعتماد على codepages نادرة للعربية).
// ============================================================

import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:esc_pos_utils_plus/esc_pos_utils_plus.dart';
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:image/image.dart' as imgpkg;
import 'package:print_bluetooth_thermal/print_bluetooth_thermal.dart';

import '../../core/theme.dart';
import '../common/sheets.dart';
import '../common/widgets.dart';

/// جهاز طابعة مقترن (تفويض خفيف فوق BluetoothInfo للفصل عن الحزمة)
class PosPrinterDevice {
  final String name;
  final String mac;
  const PosPrinterDevice({required this.name, required this.mac});

  @override
  String toString() => '$name ($mac)';
}

class PosPrinter {
  PosPrinter._();

  static String? _connectedMac;
  static String? _connectedName;

  static String? get connectedName => _connectedName;
  static bool get hasRememberedDevice => _connectedMac != null;

  /// البلوتوث والطباعة الحرارية غير مدعومين في المتصفح (لا تنفيذ ويب للحزمة)
  static bool get isSupported => !kIsWeb;

  /// هل البلوتوث مفعّل على الجهاز؟ (الويب: لا — بلا نداء منصة يفشل)
  static Future<bool> isBluetoothOn() async {
    if (!isSupported) return false;
    try {
      return await PrintBluetoothThermal.bluetoothEnabled;
    } catch (_) {
      return false;
    }
  }

  /// هل هناك طابعة موصولة حالياً؟
  static Future<bool> isConnected() async {
    try {
      if (_connectedMac == null) return false;
      final ok = await PrintBluetoothThermal.connectionStatus;
      if (!ok) {
        _connectedMac = null;
        _connectedName = null;
      }
      return ok;
    } catch (_) {
      return false;
    }
  }

  /// الأجهزة المقترنة (الأزواج) المتاحة للطباعة
  static Future<List<PosPrinterDevice>> pairedDevices() async {
    if (!isSupported) return [];
    try {
      final list = await PrintBluetoothThermal.pairedBluetooths;
      return list
          .map((d) => PosPrinterDevice(
              name: d.name.isEmpty ? d.macAdress : d.name, mac: d.macAdress))
          .toList();
    } catch (_) {
      return [];
    }
  }

  /// الاتصال بالطابعة — وتبقى مختارة لهذه الجلسة
  static Future<bool> connect(PosPrinterDevice device) async {
    try {
      final ok = await PrintBluetoothThermal.connect(macPrinterAddress: device.mac);
      if (ok) {
        _connectedMac = device.mac;
        _connectedName = device.name;
      }
      return ok;
    } catch (_) {
      return false;
    }
  }

  static Future<void> disconnect() async {
    try {
      await PrintBluetoothThermal.disconnect;
    } catch (_) {}
    _connectedMac = null;
    _connectedName = null;
  }

  /// طباعة PNG الفاتورة — تحويله إلى صورة raster ESC/POS وإرساله
  static Future<void> printPngBytes(Uint8List pngBytes) async {
    if (!await isConnected()) {
      throw Exception('لا توجد طابعة موصولة');
    }
    final decoded = imgpkg.decodePng(pngBytes);
    if (decoded == null) throw Exception('تعذر تجهيز صورة الفاتورة');

    final profile = await CapabilityProfile.load();
    final generator = Generator(PaperSize.mm80, profile);
    final List<int> bytes = [];
    bytes.addAll(generator.reset());
    bytes.addAll(generator.imageRaster(decoded, align: PosAlign.center));
    bytes.addAll(generator.feed(3));
    bytes.addAll(generator.cut());
    final ok = await PrintBluetoothThermal.writeBytes(bytes);
    if (!ok) throw Exception('رفضت الطابعة البيانات');
  }
}

/// التقاط أي widget (فاتورة ملفوفة بـ RepaintBoundary) كـ PNG جاهز للطباعة
/// عرض الورق الحراري 80mm ≈ 576 نقطة — نكبّر بدقة تكفي لذلك العرض
Future<Uint8List> captureRepaintBoundaryAsPng(GlobalKey key, {double targetWidth = 576}) async {
  final boundary = key.currentContext?.findRenderObject() as RenderRepaintBoundary?;
  if (boundary == null) throw Exception('لم يتم العثور على الفاتورة للطباعة');
  final double ratio = (targetWidth / boundary.size.width).clamp(1.0, 4.0);
  final image = await boundary.toImage(pixelRatio: ratio);
  final data = await image.toByteData(format: ui.ImageByteFormat.png);
  if (data == null) throw Exception('تعذر تصوير الفاتورة');
  return data.buffer.asUint8List();
}

// ============================================================
// ورقة إعدادات الطابعة الحرارية: اختيار الجهاز المقترن + الاتصال +
// طباعة تجريبية — تُفتح من «المزيد» في نقطة البيع
// ============================================================
class PosPrinterSettingsSheet extends StatefulWidget {
  const PosPrinterSettingsSheet({super.key});

  @override
  State<PosPrinterSettingsSheet> createState() => _PosPrinterSettingsSheetState();
}

class _PosPrinterSettingsSheetState extends State<PosPrinterSettingsSheet> {
  bool _loading = true;
  bool _btOn = false;
  bool _connected = false;
  String? _testing;
  List<PosPrinterDevice> _devices = const [];

  @override
  void initState() {
    super.initState();
    _refresh();
  }

  Future<void> _refresh() async {
    setState(() => _loading = true);
    final btOn = await PosPrinter.isBluetoothOn();
    final connected = await PosPrinter.isConnected();
    final devices = btOn ? await PosPrinter.pairedDevices() : const <PosPrinterDevice>[];
    if (!mounted) return;
    setState(() {
      _btOn = btOn;
      _connected = connected;
      _devices = devices;
      _loading = false;
    });
  }

  Future<void> _connect(PosPrinterDevice d) async {
    setState(() => _loading = true);
    final ok = await PosPrinter.connect(d);
    if (!mounted) return;
    if (ok) {
      A2ZToast.success(context, 'تم توصيل الطابعة «${d.name}» — جاهزة للطباعة');
    } else {
      A2ZToast.error(context, 'تعذر الاتصال بالطابعة — تأكد أنها مفعّلة ومقترنة');
    }
    await _refresh();
  }

  Future<void> _testPrint() async {
    setState(() => _testing = 'now');
    try {
      final profile = await CapabilityProfile.load();
      final generator = Generator(PaperSize.mm80, profile);
      final List<int> bytes = [];
      bytes.addAll(generator.reset());
      bytes.addAll(generator.text('A2Z HORIZON',
          styles: const PosStyles(align: PosAlign.center, bold: true, height: PosTextSize.size2)));
      bytes.addAll(generator.text('طباعة تجريبية — طابعة نقطة البيع تعمل بنجاح',
          styles: const PosStyles(align: PosAlign.center)));
      bytes.addAll(generator.feed(3));
      bytes.addAll(generator.cut());
      final ok = await PrintBluetoothThermal.writeBytes(bytes);
      if (!mounted) return;
      if (ok) {
        A2ZToast.success(context, 'أُرسلت الصفحة التجريبية للطابعة');
      } else {
        A2ZToast.error(context, 'رفضت الطابعة البيانات — تحقق من الورق والاتصال');
      }
    } catch (_) {
      if (!mounted) return;
      A2ZToast.error(context, 'فشل الاتصال: تحقق من البلوتوث والطابعة');
    } finally {
      if (mounted) setState(() => _testing = null);
    }
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    if (!PosPrinter.isSupported) {
      // المتصفح: لا بلوتوث — رسالة صادقة بلا «فعّل البلوتوث» ولا زر تحديث بلا عمل
      return Padding(
        padding: const EdgeInsets.fromLTRB(16, 4, 16, 16),
        child: Container(
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            color: A2Z.warnSoftOf(context),
            borderRadius: BorderRadius.circular(14),
            border: Border.all(color: A2Z.warnOf(context).withValues(alpha: 0.5)),
          ),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Icon(Icons.print_disabled_rounded, color: A2Z.warnOf(context)),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text('الطباعة الحرارية غير متاحة في المتصفح', style: TextStyle(fontWeight: FontWeight.w900, fontSize: 13.5)),
                    const SizedBox(height: 4),
                    Text(
                      'طباعة الفواتير عبر البلوتوث تعمل من تطبيق A2Z على الجوال أو التابلت. من المتصفح: بعد كل بيع انسخ نص الفاتورة أو شاركها عبر واتساب.',
                      style: TextStyle(fontSize: 12, color: A2Z.inkSoftOf(context), height: 1.5),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      );
    }
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 4, 16, 16),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // حالة الاتصال
          Container(
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              color: _connected ? A2Z.okSoftOf(context) : A2Z.warnSoftOf(context),
              borderRadius: BorderRadius.circular(14),
              border: Border.all(
                color: _connected
                    ? A2Z.okOf(context).withValues(alpha: 0.5)
                    : A2Z.warnOf(context).withValues(alpha: 0.5),
              ),
            ),
            child: Row(
              children: [
                Icon(
                  _connected ? Icons.print_rounded : Icons.print_disabled_rounded,
                  color: _connected ? A2Z.okOf(context) : A2Z.warnOf(context),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    _connected
                        ? 'الطابعة موصولة: ${PosPrinter.connectedName ?? '—'}'
                        : 'لا توجد طابعة موصولة',
                    style: TextStyle(
                      fontWeight: FontWeight.w900,
                      fontSize: 12.5,
                      color: _connected ? A2Z.okOf(context) : A2Z.warnOf(context),
                    ),
                  ),
                ),
                IconButton(
                  tooltip: 'تحديث',
                  onPressed: _loading ? null : _refresh,
                  icon: const Icon(Icons.refresh_rounded, size: 20),
                ),
              ],
            ),
          ),
          const SizedBox(height: 12),
          if (!_btOn) ...[
            Row(
              children: [
                Icon(Icons.bluetooth_disabled_rounded, size: 18, color: A2Z.destructiveOf(context)),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    'البلوتوث معطّل — فعّله من إعدادات الجهاز ثم اضغط تحديث',
                    style: TextStyle(fontSize: 11.5, color: A2Z.inkSoftOf(context)),
                  ),
                ),
              ],
            ),
          ] else if (_loading) ...[
            const Center(child: Padding(padding: EdgeInsets.all(14), child: CircularProgressIndicator())),
          ] else ...[
            Text(
              'الأجهزة المقترنة (${_devices.length})',
              style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.w900, color: A2Z.ink3Of(context)),
            ),
            const SizedBox(height: 6),
            if (_devices.isEmpty)
              Text(
                'لا توجد أجهزة بلوتوث مقترنة — اقترن الطابعة الحرارية من إعدادات الجهاز أولاً',
                style: TextStyle(fontSize: 11, color: A2Z.ink3Of(context), height: 1.5),
              ),
            ..._devices.map((d) => Card(
                  margin: const EdgeInsets.only(bottom: 6),
                  child: ListTile(
                    dense: true,
                    leading: Icon(Icons.print_outlined, color: cs.primary, size: 22),
                    title: Text(d.name, maxLines: 1, overflow: TextOverflow.ellipsis,
                        style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 13)),
                    subtitle: Text(d.mac, style: const TextStyle(fontSize: 10.5, fontFamily: 'monospace')),
                    trailing: FilledButton(
                      onPressed: () => _connect(d),
                      style: FilledButton.styleFrom(
                        minimumSize: const Size(64, 44),
                        backgroundColor: cs.primary,
                        padding: const EdgeInsets.symmetric(horizontal: 14),
                      ),
                      child: const Text('توصيل', style: TextStyle(fontSize: 12)),
                    ),
                  ),
                )),
            const SizedBox(height: 8),
            OutlinedButton.icon(
              onPressed: _connected && _testing == null ? _testPrint : null,
              style: OutlinedButton.styleFrom(
                side: BorderSide(color: cs.primary),
                foregroundColor: cs.primary,
                padding: const EdgeInsets.symmetric(vertical: 12),
              ),
              icon: _testing == 'now'
                  ? const SizedBox(width: 14, height: 14, child: CircularProgressIndicator(strokeWidth: 2))
                  : const Icon(Icons.print_rounded, size: 18),
              label: const Text('طباعة تجريبية'),
            ),
          ],
          const SizedBox(height: 10),
          Text(
            'بعد التوصيل: كل فاتورة بيع تظهر مع زر «طباعة» يرسلها للطابعة مباشرة — الفاتورة تُطبع كصورة دقيقة فتُعرض العربية والرموز بلا تشويه على أي طابعة حرارية 80mm.',
            style: TextStyle(fontSize: 10, color: A2Z.ink3Of(context), height: 1.6),
          ),
        ],
      ),
    );
  }
}

/// فتح ورقة إعدادات الطابعة الحرارية
void showPosPrinterSettingsSheet(BuildContext context) {
  A2ZBottomSheet.show(
    context: context,
    title: 'الطابعة الحرارية بلوتوث',
    subtitle: PosPrinter.isSupported ? 'اختر الطابعة المقترنة ووصّلها ثم جرّب طباعة تجريبية' : 'تعمل من تطبيق الجوال/التابلت — المتصفح لا يدعم البلوتوث',
    titleIcon: Icons.print_rounded,
    builder: (_) => const PosPrinterSettingsSheet(),
  );
}
