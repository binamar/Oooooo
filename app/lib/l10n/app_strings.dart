import 'package:flutter/material.dart';

class AppStrings {
  AppStrings._(this.isArabic);

  final bool isArabic;

  static AppStrings of(BuildContext context) {
    final code = Localizations.localeOf(context).languageCode;
    return AppStrings._(code == 'ar');
  }

  String get appTitle => isArabic ? 'روبن OSINT' : 'Robin OSINT';
  String get disclaimer => isArabic
      ? 'النتائج مؤشرات احتمالية وليست دليلاً قاطعاً؛ استخدمها بشكل قانوني.'
      : 'Results are probabilistic leads, not proof; use lawfully.';

  // Navigation
  String get navSearch => isArabic ? 'بحث' : 'Search';
  String get navHistory => isArabic ? 'السجل' : 'History';
  String get navSettings => isArabic ? 'الإعدادات' : 'Settings';

  // Setup
  String get setupTitle => isArabic ? 'ربط خادم روبن' : 'Connect to Robin Server';
  String get setupSubtitle => isArabic
      ? 'أدخل رابط الخادم ورمز الوصول لحفظهما بشكل مشفر على جهازك.'
      : 'Enter your server URL and API token. Both are stored encrypted on this device.';
  String get serverUrlLabel => isArabic ? 'رابط الخادم (HTTPS)' : 'Server URL (HTTPS)';
  String get serverUrlHint => 'https://robin.example.ts.net';
  String get apiTokenLabel => isArabic ? 'رمز الوصول (Bearer Token)' : 'API Token';
  String get testConnection => isArabic ? 'اختبار الاتصال' : 'Test Connection';
  String get saveAndContinue => isArabic ? 'حفظ والمتابعة' : 'Save & Continue';
  String get invalidUrlError => isArabic
      ? 'أدخل رابط http:// أو https:// صحيحاً'
      : 'Enter a valid http:// or https:// URL';
  String get emptyTokenError => isArabic ? 'أدخل رمز الوصول' : 'API token is required';
  String get connectionSuccess => isArabic
      ? 'تم الاتصال بالخادم بنجاح'
      : 'Connected to server';

  // Search Home
  String get searchHeadline => isArabic
      ? 'تحقيق استخباراتي عبر الويب المظلم'
      : 'Dark Web OSINT Investigation';
  String get searchHint => isArabic
      ? 'أدخل اسماً، نطاقاً، بريدياً، عنوان عملة، أو موضوعاً...'
      : 'Enter a domain, handle, email, wallet, CVE, or topic...';
  String get investigateButton => isArabic ? 'بدء التحقيق' : 'Investigate';
  String get enterQueryWarning => isArabic
      ? 'أدخل استعلاماً لبدء التحقيق'
      : 'Enter a query to start an investigation';

  // Progress
  String get progressTitle => isArabic ? 'جارٍ التحقيق' : 'Investigating';
  String get pollingNote => isArabic
      ? 'يتم التحقق من التقدم كل بضع ثوانٍ...'
      : 'Checking progress every few seconds...';
  String get cancelReturn => isArabic ? 'رجوع' : 'Back';
  String get retryButton => isArabic ? 'إعادة المحاولة' : 'Retry';
  String get openSettings => isArabic ? 'فتح الإعدادات' : 'Open Settings';

  String stageLabel(String stage) {
    switch (stage) {
      case 'queued':
        return isArabic ? 'في قائمة الانتظار...' : 'Queued on server...';
      case 'load_llm':
        return isArabic ? 'تهيئة نموذج الذكاء الاصطناعي...' : 'Preparing AI model...';
      case 'refine':
        return isArabic ? 'صياغة وتحسين كلمات البحث...' : 'Refining search query...';
      case 'search':
        return isArabic ? 'البحث في محركات Tor...' : 'Searching dark web engines...';
      case 'filter':
        return isArabic ? 'تصفية النتائج الأكثر صلة...' : 'Filtering relevant leads...';
      case 'scrape':
        return isArabic ? 'قراءة الصفحات عبر شبكة Tor...' : 'Reading onion pages over Tor...';
      case 'summarize':
        return isArabic ? 'صياغة التقرير الاستخباراتي...' : 'Drafting intelligence report...';
      case 'pivots':
        return isArabic ? 'استخراج مقترحات المتابعة...' : 'Generating suggested pivots...';
      case 'save':
        return isArabic ? 'حفظ التقرير...' : 'Saving report...';
      case 'completed':
        return isArabic ? 'اكتمل التحقيق' : 'Investigation complete';
      default:
        return isArabic ? 'جارٍ المعالجة...' : 'Processing...';
    }
  }

  // Errors
  String get errOffline => isArabic
      ? 'الخادم غير متصل أو يتعذر الوصول إليه. تحقق من الرابط والإنترنت.'
      : 'Server is offline or unreachable. Check the server URL and network.';
  String get errTorDown => isArabic
      ? 'خدمة Tor متوقفة أو لا تزال قيد التشغيل على الخادم.'
      : 'Tor is down or still starting on the server.';
  String get errUnauthorized => isArabic
      ? 'رمز الوصول غير صالح. راجع الإعدادات المتقدمة.'
      : 'Invalid API token. Check your token in Advanced settings.';
  String get errRateLimited => isArabic
      ? 'تم تجاوز حد الطلبات المسموح به. انتظر دقيقة ثم حاول مجدداً.'
      : 'Rate limit exceeded. Wait a moment and try again.';
  String get errGeneric => isArabic ? 'حدث خطأ أثناء العملية.' : 'Request failed.';

  // Report & Pivots & Followup
  String get reportTitle => isArabic ? 'تقرير التحقيق' : 'Investigation Report';
  String get copyReport => isArabic ? 'نسخ' : 'Copy';
  String get shareReport => isArabic ? 'مشاركة' : 'Share';
  String get copiedSnackbar => isArabic ? 'تم نسخ التقرير' : 'Report copied to clipboard';
  String get suggestedPivots => isArabic ? 'تحقيقات متابعة مقترحة' : 'Suggested Follow-up Queries';
  String get sourcesTitle => isArabic ? 'المصادر' : 'Sources';
  String get followupTitle => isArabic ? 'محادثة المتابعة المستندة إلى الأدلة' : 'Grounded Follow-up Chat';
  String get followupHint => isArabic
      ? 'اسأل عن التفاصيل الموجودة في هذا التقرير...'
      : 'Ask a question grounded in this report...';
  String get sendButton => isArabic ? 'إرسال' : 'Send';
  String get noReportContent => isArabic
      ? 'لا يوجد محتوى تقرير متاح.'
      : 'No report content available.';
  String get modelLabel => isArabic ? 'النموذج' : 'Model';
  String get refinedQueryLabel => isArabic ? 'الاستعلام المحسّن' : 'Refined query';

  // History
  String get historyTitle => isArabic ? 'التقارير المحفوظة' : 'Saved Reports';
  String get historyEmpty => isArabic
      ? 'لا توجد تحقيقات محفوظة بعد.'
      : 'No saved investigations yet.';
  String get deleteConfirmTitle => isArabic ? 'حذف التقرير؟' : 'Delete report?';
  String get deleteConfirmBody => isArabic
      ? 'سيتم مسح ملف التحقيق نهائياً من الخادم.'
      : 'This permanently wipes the saved investigation data from the server.';
  String get deleteAction => isArabic ? 'حذف' : 'Delete';
  String get cancelAction => isArabic ? 'إلغاء' : 'Cancel';
  String sourcesCount(int count) => isArabic ? '$count مصادر' : '$count sources';

  // Settings
  String get settingsTitle => isArabic ? 'الإعدادات' : 'Settings';
  String get appearanceTitle => isArabic ? 'المظهر' : 'Appearance';
  String get themeSystem => isArabic ? 'تلقائي (النظام)' : 'System default';
  String get themeLight => isArabic ? 'فاتح' : 'Light';
  String get themeDark => isArabic ? 'داكن' : 'Dark';
  String get languageTitle => isArabic ? 'اللغة' : 'Language';
  String get langSystem => isArabic ? 'تلقائي (الجهاز)' : 'Device default';
  String get langEnglish => 'English';
  String get langArabic => 'العربية';
  String get advancedTitle => isArabic ? 'إعدادات متقدمة' : 'Advanced';
  String get advancedSubtitle => isArabic
      ? 'الخادم، الرمز، النموذج، العمق، والاحتفاظ بالبيانات'
      : 'Server, token, LLM model, depth, and retention';
  String get llmModelLabel => isArabic ? 'نموذج الذكاء الاصطناعي' : 'LLM Model';
  String get modelAutoDefault => isArabic ? 'تلقائي (الافتراضي للخادم)' : 'Server default';
  String get depthLabel => isArabic ? 'عمق التحقيق' : 'Investigation Depth';
  String get depthQuick => isArabic ? 'سريع' : 'Quick';
  String get depthStandard => isArabic ? 'قياسي' : 'Standard';
  String get depthDeep => isArabic ? 'عميق' : 'Deep';
  String get timeLimitLabel => isArabic ? 'الحد الزمني (بالثواني)' : 'Time Limit (seconds)';
  String get autoDeleteLabel => isArabic ? 'حذف التقارير تلقائياً بعد' : 'Auto-delete reports after';
  String autoDeleteDaysOption(int days) {
    if (days <= 0) return isArabic ? 'معطّل' : 'Off';
    return isArabic ? '$days أيام' : '$days days';
  }
  String get enginesFilterLabel => isArabic ? 'تصفية محركات البحث (اختياري)' : 'Search Engine Filter (optional)';
  String get allEnginesLabel => isArabic ? 'جميع المحركات' : 'All engines';
  String get saveSettings => isArabic ? 'حفظ الإعدادات' : 'Save Settings';
  String get settingsSaved => isArabic ? 'تم حفظ الإعدادات' : 'Settings saved';
  String get clearAllData => isArabic ? 'مسح جميع البيانات' : 'Clear All Data';
  String get clearAllTitle => isArabic ? 'مسح جميع البيانات؟' : 'Clear all data?';
  String get clearAllBody => isArabic
      ? 'سيؤدي هذا إلى حذف كل التقارير على الخادم ومسح بيانات الاعتماد من الجهاز.'
      : 'This deletes all saved reports from the server and wipes local credentials.';
  String torStatusText(String status, int? latencyMs) {
    final latency = latencyMs != null ? ' (${latencyMs}ms)' : '';
    if (status == 'up') {
      return isArabic ? 'Tor: متصل$latency' : 'Tor: Up$latency';
    }
    if (status == 'starting') {
      return isArabic ? 'Tor: قيد التشغيل$latency' : 'Tor: Starting$latency';
    }
    return isArabic ? 'Tor: متوقف' : 'Tor: Down';
  }
}
