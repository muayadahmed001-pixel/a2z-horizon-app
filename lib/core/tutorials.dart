// ============================================================
// A2Z HORIZON — كتالوج الدروس بالفيديو — v16.9
//
// آلية كاش ONE: دروس قصيرة مصورة تشرح كل خدمة — تقلّل دعم العملاء
// وتسرّع التبنّي. تُفتح الروابط عبر url_launcher (YouTube/الخادم).
// ============================================================

class VideoLesson {
  final String key;
  final String title;
  final String desc;
  final String url;
  final String icon;
  final String category;
  final String duration;

  const VideoLesson({
    required this.key,
    required this.title,
    required this.desc,
    required this.url,
    required this.icon,
    required this.category,
    required this.duration,
  });
}

class Tutorials {
  Tutorials._();

  static const List<String> categories = ['البداية', 'المحفظة', 'التسوق', 'الأعمال'];

  static const List<VideoLesson> lessons = [
    VideoLesson(
      key: 'intro',
      title: 'ما هو A2Z Horizon؟',
      desc: 'جولة سريعة: محفظة + سوق + توصيل في تطبيق واحد يعمل حتى بدون نت',
      url: 'https://www.youtube.com/results?search_query=a2z+horizon+%D8%AA%D8%B7%D8%A8%D9%8A%D9%82',
      icon: '🚀',
      category: 'البداية',
      duration: '2:30',
    ),
    VideoLesson(
      key: 'first_topup',
      title: 'أول تغذية لحسابك',
      desc: 'التغذية عبر وكيل أو بنك أو محفظة إلكترونية خطوة بخطوة',
      url: 'https://www.youtube.com/results?search_query=%D8%AA%D8%BA%D8%B0%D9%8A%D8%A9+%D8%A7%D9%84%D8%AD%D8%B3%D8%A7%D8%A8+%D8%B9%D8%A8%D8%B1+%D9%88%D9%83%D9%8A%D9%84',
      icon: '💰',
      category: 'المحفظة',
      duration: '3:10',
    ),
    VideoLesson(
      key: 'transfer',
      title: 'التحويل والإهداء',
      desc: 'أرسل لأي رقم أو رقم بديل، وأخفِ اسمك عند التحويل إن أردت',
      url: 'https://www.youtube.com/results?search_query=%D8%AA%D8%AD%D9%88%D9%8A%D9%84+%D8%A7%D9%84%D8%A3%D9%85%D9%88%D8%A7%D9%84+%D8%A7%D9%84%D8%B1%D9%82%D9%85%D9%8A',
      icon: '💸',
      category: 'المحفظة',
      duration: '2:45',
    ),
    VideoLesson(
      key: 'money_boxes',
      title: 'حصالات الإدخار',
      desc: 'أنشئ حصالة بهدف ولون، وفعّل الإدخار الآلي اليومي أو الأسبوعي',
      url: 'https://www.youtube.com/results?search_query=%D8%AD%D8%B5%D8%A7%D9%84%D8%A9+%D8%A7%D9%84%D8%A5%D8%AF%D8%AE%D8%A7%D8%B1',
      icon: '🏺',
      category: 'المحفظة',
      duration: '3:20',
    ),
    VideoLesson(
      key: 'shopping',
      title: 'التسوق من السوق',
      desc: 'تصفح المتاجر، أضف للسلة، وادفع برمز الدفع السري',
      url: 'https://www.youtube.com/results?search_query=%D8%A7%D9%84%D8%AA%D8%B3%D9%88%D9%82+%D8%A7%D9%84%D8%A5%D9%84%D9%83%D8%AA%D8%B1%D9%88%D9%86%D9%8A',
      icon: '🛒',
      category: 'التسوق',
      duration: '4:00',
    ),
    VideoLesson(
      key: 'paybill',
      title: 'الشحن والسداد',
      desc: 'اشحن رصيد هاتفك وسدد كهرباء وإنترنت ومياه في دقيقة',
      url: 'https://www.youtube.com/results?search_query=%D8%B3%D8%AF%D8%A7%D8%AF+%D8%A7%D9%84%D9%81%D9%88%D8%A7%D8%AA%D9%8A%D8%B1',
      icon: '📱',
      category: 'التسوق',
      duration: '2:20',
    ),
    VideoLesson(
      key: 'merchant',
      title: 'افتح متجرك',
      desc: 'انضم كتاجر، أضف منتجاتك، وتابع طلباتك وفريقك',
      url: 'https://www.youtube.com/results?search_query=%D9%81%D8%AA%D8%AD+%D9%85%D8%AA%D8%AC%D8%B1+%D8%A7%D9%84%D9%83%D8%AA%D8%B1%D9%88%D9%86%D9%8A',
      icon: '🏪',
      category: 'الأعمال',
      duration: '5:30',
    ),
    VideoLesson(
      key: 'pos',
      title: 'نقطة البيع POS',
      desc: 'سجل بيعاً بأي طريقة دفع واطبع الفاتورة على الطابعة الحرارية',
      url: 'https://www.youtube.com/results?search_query=%D9%86%D9%82%D8%B7%D8%A9+%D8%A7%D9%84%D8%A8%D9%8A%D8%B9+POS',
      icon: '🧾',
      category: 'الأعمال',
      duration: '3:45',
    ),
  ];

  static List<VideoLesson> byCategory(String c) => lessons.where((l) => l.category == c).toList();
}
