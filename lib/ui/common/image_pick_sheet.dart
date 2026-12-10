// ============================================================
// A2Z HORIZON — اختيار مصدر الصورة: الكاميرا أو المعرض (v16.16.1)
// طلب العميل: صورة المنتج تقبل الرفع من المعرض أيضاً — لا الكاميرا فقط.
// عقد موحد لكل مواضع رفع الصور في التطبيق:
//   • الويب: المعرض (ملف) مباشرة — لا كاميرا موثوقة في المتصفح.
//   • الجوال: ورقة اختيار موحدة (معرض ← كاميرا) بأسلوب الورقات السفلية الرسمي.
//   • عند رفض صلاحية المصدر المختار يُجرَّب المصدر الآخر تلقائياً
//     (نفس المرونة السابقة دون سلوك مفاجئ).
// ============================================================
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';

import '../../core/theme.dart';
import 'sheets.dart';

class A2ZImagePick {
  A2ZImagePick._();

  static final ImagePicker _picker = ImagePicker();

  /// يفتح ورقة اختيار المصدر على الجوال (معرض/كاميرا)، أو المعرض مباشرة
  /// على الويب، ويعيد الصورة المختارة أو null عند الإلغاء.
  static Future<XFile?> pick(
    BuildContext context, {
    double maxWidth = 800,
    int imageQuality = 65,
  }) async {
    if (kIsWeb) {
      return _picker.pickImage(
        source: ImageSource.gallery,
        maxWidth: maxWidth,
        imageQuality: imageQuality,
      );
    }
    final ImageSource? source = await A2ZBottomSheet.show<ImageSource>(
      context: context,
      title: 'إضافة صورة',
      subtitle: 'اختر مصدر الصورة',
      titleIcon: Icons.add_photo_alternate_outlined,
      builder: (sheetCtx) {
        final ColorScheme cs = Theme.of(sheetCtx).colorScheme;
        return Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            _SourceOption(
              icon: Icons.photo_library_outlined,
              title: 'من المعرض',
              subtitle: 'اختيار صورة موجودة على الجهاز',
              accent: A2Z.primaryOf(sheetCtx),
              cs: cs,
              onTap: () => Navigator.of(sheetCtx).pop(ImageSource.gallery),
            ),
            const SizedBox(height: 10),
            _SourceOption(
              icon: Icons.photo_camera_outlined,
              title: 'التقاط بالكاميرا',
              subtitle: 'تصوير جديدة الآن',
              accent: A2Z.primaryOf(sheetCtx),
              cs: cs,
              onTap: () => Navigator.of(sheetCtx).pop(ImageSource.camera),
            ),
          ],
        );
      },
    );
    if (source == null) return null;
    try {
      return await _picker.pickImage(
        source: source,
        maxWidth: maxWidth,
        imageQuality: imageQuality,
      );
    } catch (_) {
      // رفض صلاحية المصدر المختار أو تعذُّر فتحه → جرِّب المصدر الآخر تلقائياً
      final ImageSource other =
          source == ImageSource.camera ? ImageSource.gallery : ImageSource.camera;
      try {
        return await _picker.pickImage(
          source: other,
          maxWidth: maxWidth,
          imageQuality: imageQuality,
        );
      } catch (_) {
        return null;
      }
    }
  }
}

/// خيار واحد في ورقة اختيار المصدر
class _SourceOption extends StatelessWidget {
  const _SourceOption({
    required this.icon,
    required this.title,
    required this.subtitle,
    required this.accent,
    required this.cs,
    required this.onTap,
  });

  final IconData icon;
  final String title;
  final String subtitle;
  final Color accent;
  final ColorScheme cs;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: cs.surfaceContainerHighest.withValues(alpha: 0.35),
      borderRadius: BorderRadius.circular(14),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(14),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 13),
          child: Row(
            children: [
              Container(
                width: 42,
                height: 42,
                decoration: BoxDecoration(
                  color: accent.withValues(alpha: 0.12),
                  borderRadius: BorderRadius.circular(12),
                ),
                alignment: Alignment.center,
                child: Icon(icon, size: 22, color: accent),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      title,
                      style: TextStyle(
                        fontWeight: FontWeight.w800,
                        fontSize: 14,
                        color: cs.onSurface,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      subtitle,
                      style: TextStyle(
                        fontSize: 11,
                        color: cs.onSurfaceVariant,
                      ),
                    ),
                  ],
                ),
              ),
              Icon(Icons.chevron_left, size: 20, color: cs.onSurfaceVariant),
            ],
          ),
        ),
      ),
    );
  }
}
