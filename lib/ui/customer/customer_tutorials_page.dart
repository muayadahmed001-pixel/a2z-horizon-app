// ============================================================
// A2Z HORIZON — الدروس بالفيديو (v16.9)
// نمط كاش ONE: دروس قصيرة مصورة لكل خدمة — تقلل دعم العملاء
// وتسرّع التبنّي. تُفتح الروابط الخارجية عبر url_launcher.
// ============================================================
import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';
import '../../core/theme.dart';
import '../../core/tutorials.dart';
import '../common/widgets.dart';

class CustomerTutorialsPage extends StatefulWidget {
  const CustomerTutorialsPage({super.key});

  @override
  State<CustomerTutorialsPage> createState() => _CustomerTutorialsPageState();
}

class _CustomerTutorialsPageState extends State<CustomerTutorialsPage> {
  String _category = Tutorials.categories.first;

  Future<void> _open(VideoLesson lesson) async {
    final uri = Uri.tryParse(lesson.url);
    if (uri == null) return;
    try {
      await launchUrl(uri, mode: LaunchMode.externalApplication);
    } catch (_) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
        content: Text('تعذر فتح الفيديو — تأكد من وجود تطبيق/متصفح مناسب'),
        behavior: SnackBarBehavior.floating,
      ));
    }
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final lessons = Tutorials.byCategory(_category);
    return Scaffold(
      backgroundColor: cs.surface,
      body: SafeArea(
        child: Column(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
              child: SubPageHeader(
                icon: Icons.ondemand_video_rounded,
                title: 'الدروس بالفيديو',
                sub: 'تعلّم كل خدمة في دقائق — نمط كاش ONE',
                onBack: () => Navigator.pop(context),
              ),
            ),
            SizedBox(
              height: 44,
              child: ListView(
                scrollDirection: Axis.horizontal,
                padding: const EdgeInsets.symmetric(horizontal: 16),
                children: Tutorials.categories
                    .map((c) => Padding(
                          padding: const EdgeInsetsDirectional.only(end: 8),
                          child: ChoiceChip(
                            label: Text(c, style: TextStyle(fontWeight: FontWeight.w800, fontSize: 12, color: _category == c ? Colors.white : A2Z.inkOf(context))),
                            selected: _category == c,
                            onSelected: (_) => setState(() => _category = c),
                          ),
                        ))
                    .toList(),
              ),
            ),
            Expanded(
              child: ListView(
                padding: const EdgeInsets.fromLTRB(16, 8, 16, 96),
                children: lessons
                    .map((l) => Container(
                          margin: const EdgeInsets.only(bottom: 10),
                          padding: const EdgeInsets.all(14),
                          decoration: BoxDecoration(
                            color: cs.surface,
                            borderRadius: BorderRadius.circular(14),
                            border: Border.all(color: A2Z.lineOf(context)),
                          ),
                          child: Row(
                            children: [
                              Container(
                                width: 52,
                                height: 52,
                                decoration: BoxDecoration(
                                  color: cs.primaryContainer,
                                  borderRadius: BorderRadius.circular(12),
                                ),
                                alignment: Alignment.center,
                                child: Text(l.icon, style: const TextStyle(fontSize: 24)),
                              ),
                              const SizedBox(width: 12),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Row(
                                      children: [
                                        Expanded(
                                          child: Text(l.title, style: TextStyle(fontWeight: FontWeight.w800, fontSize: 13.5, color: A2Z.inkOf(context)), maxLines: 1, overflow: TextOverflow.ellipsis),
                                        ),
                                        Container(
                                          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                                          decoration: BoxDecoration(color: A2Z.softBgOf(context), borderRadius: BorderRadius.circular(8)),
                                          child: Text(l.duration, style: TextStyle(fontSize: 10.5, fontWeight: FontWeight.w800, color: A2Z.ink3Of(context))),
                                        ),
                                      ],
                                    ),
                                    const SizedBox(height: 4),
                                    Text(l.desc, style: TextStyle(fontSize: 11.5, color: A2Z.ink3Of(context), height: 1.5), maxLines: 2, overflow: TextOverflow.ellipsis),
                                  ],
                                ),
                              ),
                              const SizedBox(width: 8),
                              IconButton.filledTonal(
                                tooltip: 'تشغيل',
                                onPressed: () => _open(l),
                                icon: const Icon(Icons.play_arrow_rounded, size: 22),
                              ),
                            ],
                          ),
                        ))
                    .toList(),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
