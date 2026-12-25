import 'package:a2z_horizon/ui/design/a2z_text_field.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('A2ZTextField controller lifecycle', () {
    testWidgets('uses a newly supplied controller after widget update',
        (tester) async {
      final first = TextEditingController(text: 'الأول');
      final second = TextEditingController(text: 'الثاني');
      Widget build(TextEditingController controller) => MaterialApp(
            home: Scaffold(body: A2ZTextField(controller: controller)),
          );

      await tester.pumpWidget(build(first));
      expect(find.text('الأول'), findsOneWidget);
      await tester.pumpWidget(build(second));
      expect(find.text('الثاني'), findsOneWidget);

      second.text = 'تحديث';
      await tester.pump();
      expect(find.text('تحديث'), findsOneWidget);
      await tester.pumpWidget(const SizedBox.shrink());
      first.dispose();
      second.dispose();
    });
  });

  group('A2ZSearchField controller lifecycle', () {
    testWidgets('switches to the replacement controller', (tester) async {
      final first = TextEditingController(text: 'بحث أول');
      final second = TextEditingController(text: 'بحث ثان');
      Widget build(TextEditingController controller) => MaterialApp(
            home: Scaffold(body: A2ZSearchField(controller: controller)),
          );

      await tester.pumpWidget(build(first));
      expect(find.text('بحث أول'), findsOneWidget);
      await tester.pumpWidget(build(second));
      expect(find.text('بحث ثان'), findsOneWidget);
      second.text = 'بحث محدث';
      await tester.pump();
      expect(find.text('بحث محدث'), findsOneWidget);
      await tester.pumpWidget(const SizedBox.shrink());
      first.dispose();
      second.dispose();
    });
  });
}
