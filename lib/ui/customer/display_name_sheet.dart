// ============================================================
// A2Z HORIZON — اسم العرض (REQ العميل 30/11)
// «اسم المستخدم تقدر تخليه على ماهو ويقدر يفعله إخفاء أو اظهار —
//  مثلاً يحذف الاسم الأول يبقى معه الاسم الأوسط والأخير…»
// الاسم الرباعي المسجل ثابت — هذا اختيار للعرض فقط، وأجزاء اسم العرض
// تُقيد بأن تكون مأخوذة من الاسم المسجل (الخادم يفرض ذلك أيضاً).
// ============================================================
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../../state/app_state.dart';
import '../common/widgets.dart';

void showDisplayNameSheet(BuildContext context) {
  showModalBottomSheet(
    context: context,
    isScrollControlled: true,
    backgroundColor: Theme.of(context).colorScheme.surface,
    shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(24))),
    builder: (ctx) => const _DisplayNameSheet(),
  );
}

class _DisplayNameSheet extends StatefulWidget {
  const _DisplayNameSheet();

  @override
  State<_DisplayNameSheet> createState() => _DisplayNameSheetState();
}

class _DisplayNameSheetState extends State<_DisplayNameSheet> {
  late List<bool> _visible;
  late List<String> _parts;
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    final me = context.read<AppState>().me;
    final name = me?.name ?? '';
    _parts = name.split(RegExp(r'\s+')).where((p) => p.trim().isNotEmpty).toList();
    final shown = (me?.displayName ?? '').trim();
    if (shown.isNotEmpty) {
      final set = shown.split(RegExp(r'\s+')).toSet();
      _visible = _parts.map((p) => set.contains(p)).toList();
    } else {
      _visible = List.filled(_parts.length, true);
    }
  }

  bool get _anyVisible => _visible.any((v) => v);

  String get _preview => [for (var i = 0; i < _parts.length; i++) if (_visible[i]) _parts[i]].join(' ');

  Future<void> _save() async {
    if (!_anyVisible) {
      toast(context, 'اختر جزءاً واحداً على الأقل ليظهر', error: true);
      return;
    }
    setState(() => _busy = true);
    final r = await context.read<AppState>().saveDisplayName(_preview);
    if (!mounted) return;
    setState(() => _busy = false);
    if (r.ok) {
      Navigator.pop(context);
      toast(context, r.message);
    } else {
      toast(context, r.message, error: true);
    }
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return Padding(
      padding: EdgeInsets.only(left: 20, right: 20, top: 18, bottom: MediaQuery.of(context).viewInsets.bottom + 22),
      child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Center(child: Container(width: 44, height: 4, decoration: BoxDecoration(color: cs.outline, borderRadius: BorderRadius.circular(2)))),
            const SizedBox(height: 14),
            Row(
              children: [
                Container(
                  width: 42,
                  height: 42,
                  decoration: BoxDecoration(color: cs.primary.withValues(alpha: 0.10), borderRadius: BorderRadius.circular(12)),
                  child: Icon(Icons.badge_rounded, color: cs.primary),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text('اسم العرض', style: TextStyle(fontFamily: 'A2Z', fontWeight: FontWeight.w900, fontSize: 16)),
                      Text('الاسم الرباعي المسجل لا يتغير — هذا للعرض فقط (مثلاً إخفاء الاسم الأول)', style: TextStyle(fontSize: 11, color: cs.onSurfaceVariant, height: 1.4)),
                    ],
                  ),
                ),
              ],
            ),
            const SizedBox(height: 16),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                for (var i = 0; i < _parts.length; i++)
                  FilterChip(
                    label: Text(_parts[i], style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w800, color: _visible[i] ? Colors.white : cs.onSurface)),
                    selected: _visible[i],
                    onSelected: (v) => setState(() => _visible[i] = v),
                    selectedColor: cs.primary,
                    backgroundColor: cs.surface,
                    side: BorderSide(color: cs.outline),
                    checkmarkColor: Colors.white,
                  ),
              ],
            ),
            const SizedBox(height: 16),
            Container(
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                color: cs.primary.withValues(alpha: 0.06),
                borderRadius: BorderRadius.circular(14),
                border: Border.all(color: cs.primary.withValues(alpha: 0.35)),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('هكذا يظهر اسمك للآخرين:', style: TextStyle(fontSize: 11, color: cs.onSurfaceVariant, fontWeight: FontWeight.w800)),
                  const SizedBox(height: 4),
                  Text(_anyVisible ? _preview : '—', style: const TextStyle(fontFamily: 'A2Z', fontWeight: FontWeight.w900, fontSize: 16)),
                ],
              ),
            ),
            const SizedBox(height: 16),
            FilledButton(
              onPressed: _busy ? null : _save,
              style: FilledButton.styleFrom(padding: const EdgeInsets.symmetric(vertical: 14)),
              child: _busy
                  ? const SizedBox(width: 20, height: 20, child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white))
                  : const Text('حفظ اسم العرض', style: TextStyle(fontFamily: 'A2Z', fontWeight: FontWeight.w900, fontSize: 14.5)),
            ),
          ],
        ),
      ),
    );
  }
}
