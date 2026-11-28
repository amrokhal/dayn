/// كل النصوص العربية الظاهرة للمستخدم في ملف واحد (§1 قرار 9).
///
/// - الواجهة عربية RTL بالكامل؛ الإنجليزية تُضاف لاحقًا بملف مماثل.
/// - الأرقام غربية (0-9) حسب إجابة المستخدم (2026-11-28).
/// - العملة: الجنيه السوداني فقط (SDG).
/// - لا اسم دكان، ولا PIN — لا توجد نصوص لهما إطلاقًا.
class StringsAr {
  StringsAr._();

  // عام
  static const String appName = 'داين';
  static const String appDescription = 'دفتر ديون رقمي لأصحاب البقالات والدكاكين الصغيرة';
  static const String currencySymbol = 'ج.س';
  static const String currencyName = 'جنيه سوداني';
  static const String currencyCode = 'SDG';

  // الشاشات (المرحلة 3)
  static const String dashboard = 'لوحة التحكم';
  static const String customers = 'الزبائن';
  static const String customerDetails = 'تفاصيل الزبون';
  static const String newInvoice = 'فاتورة شراء جديدة';
  static const String recordPayment = 'تسجيل دفعة';
  static const String products = 'المنتجات';
  static const String reports = 'التقارير';
  static const String settings = 'الإعدادات';

  // اقتراحات سريعة للوحدات — حرة، لا إجبار (إجابة المستخدم 2026-11-28).
  // المستخدم يكتب الوصف بنفسه؛ هذه مجرد اقتراحات تظهر عند الكتابة.
  static const List<String> unitSuggestions = [
    'كجم',
    'قطعة',
    'علبة',
    'لتر',
    'رطل',
    'ربطة',
    'كيس',
    'دستة',
  ];

  // أمثلة يوضحها التطبيق للمستخدم عند إدخال صنف (من إجاباته).
  static const String unitExample = 'مثال: سكر بي 10 الف، علبة صلصة، رطل لبن';

  // رسائل الأخطاء (تُستخدم في المرحلة 3 وما بعدها)
  static const String errorInvalidInput = 'إدخال غير صالح، راجع البيانات وحاول مجددًا';
  static const String errorCustomerNotFound = 'الزبون غير موجود';
  static const String errorCustomerArchived = 'الزبون مؤرشف ولا يقبل فواتير أو دفعات جديدة';
  static const String errorPaymentExceedsBalance =
      'المبلغ أكبر من الدين المستحق على الزبون';
  static const String errorEmptyInvoice = 'الفاتورة تحتاج صنفًا واحدًا على الأقل';
  static const String errorInvalidQuantity = 'الكمية يجب أن تكون أكبر من صفر';
  static const String errorInvalidPrice = 'السعر لا يمكن أن يكون سالبًا';
  static const String errorEmptyCustomerName = 'اسم الزبون مطلوب';
  static const String errorLoading = 'حدث خطأ أثناء تحميل البيانات';
  static const String errorInvalidAmount = 'المبلغ غير صالح';
  static const String errorInvalidItem =
      'راجع أصناف الفاتورة: الاسم والوحدة والكمية والسعر مطلوبة';

  // عام (المرحلة 3)
  static const String save = 'حفظ';
  static const String cancel = 'إلغاء';
  static const String edit = 'تعديل';
  static const String editCustomer = 'تعديل بيانات الزبون';
  static const String customerUpdated = 'تم تحديث بيانات الزبون بنجاح';
  static const String retry = 'إعادة المحاولة';
  static const String search = 'بحث';
  static const String searchCustomersHint = 'ابحث عن زبون بالاسم';
  static const String searchProductsHint = 'ابحث عن منتج بالاسم';
  static const String name = 'الاسم';
  static const String phone = 'الهاتف';
  static const String notes = 'ملاحظات';
  static const String optional = 'اختياري';
  static const String date = 'التاريخ';
  static const String note = 'ملاحظة';
  static const String balance = 'الرصيد';
  static const String currentBalance = 'الرصيد الحالي';
  static const String addCustomer = 'إضافة زبون';
  static const String newCustomer = 'زبون جديد';
  static const String archived = 'مؤرشف';
  static const String archivedCustomers = 'الزبائن المؤرشفون';
  static const String unarchive = 'إلغاء الأرشفة';
  static const String archive = 'أرشفة';
  static const String sortByName = 'الترتيب بالاسم';
  static const String sortByBalance = 'الترتيب بالرصيد (الأعلى أولًا)';
  static const String sort = 'ترتيب';

  // لوحة التحكم
  static const String totalOutstanding = 'إجمالي الدين المستحق';
  static const String debtorsCount = 'عدد الزبائن المدينين';
  static const String totalPaymentsReceived = 'إجمالي المدفوعات المستلمة';
  static const String recentTransactions = 'آخر المعاملات';
  static const String topDebtors = 'أعلى الزبائن دينًا';
  static const String noCustomersYet = 'لا يوجد زبائن بعد — أضف أول زبون للبدء';
  static const String noTransactionsYet = 'لا توجد معاملات بعد';
  static const String noDebtors = 'لا يوجد زبائن عليهم دين';
  static const String noCustomersFound = 'لا يوجد زبون بهذا الاسم';
  static const String searchDashboardHint = 'ابحث عن زبون...';

  // تفاصيل الزبون
  static const String addPurchase = 'إضافة شراء';
  static const String recordPaymentButton = 'تسجيل دفعة';
  static const String history = 'السجل';
  static const String noHistoryYet = 'لا يوجد سجل بعد لهذا الزبون';
  static const String voided = 'ملغاة';
  static const String voidAction = 'إلغاء';
  static const String voidReason = 'سبب الإلغاء';
  static const String voidReasonHint = 'اكتب سبب الإلغاء';
  static const String voidInvoiceTitle = 'إلغاء الفاتورة';
  static const String voidPaymentTitle = 'إلغاء الدفعة';
  static const String voidConfirm =
      'سيتم إلغاء هذا السجل بقيد عكسي ويبقى في السجل. هل أنت متأكد؟';
  static const String invoice = 'فاتورة';
  static const String payment = 'دفعة';
  static const String correction = 'تصحيح';
  static const String reversal = 'قيد عكسي';

  // فاتورة جديدة
  static const String productName = 'اسم المنتج';
  static const String productNameHint = 'مثال: سكر';
  static const String unit = 'الوحدة';
  static const String unitHint = 'مثال: كجم، علبة، رطل';
  static const String quantity = 'الكمية';
  static const String quantityHint = 'مثال: 1.5';
  static const String unitPrice = 'سعر الوحدة (بالجنيه)';
  static const String unitPriceHint = 'مثال: 20';
  static const String lineTotal = 'إجمالي السطر';
  static const String invoiceTotal = 'إجمالي الفاتورة';
  static const String addItem = 'إضافة صنف';
  static const String removeItem = 'حذف الصنف';
  static const String invoiceSaved = 'تم حفظ الفاتورة بنجاح';
  static const String invoiceNumber = 'فاتورة رقم';

  // تسجيل دفعة
  static const String amountPounds = 'المبلغ (بالجنيه)';
  static const String amountHint = 'مثال: 50';
  static const String payFull = 'دفع كامل';
  static const String paymentSaved = 'تم تسجيل الدفعة بنجاح';
  static const String customerAdded = 'تمت إضافة الزبون بنجاح';
  static const String voidDone = 'تم الإلغاء بنجاح';

  // المنتجات
  static const String noProductsYet = 'لا توجد منتجات محفوظة بعد';
  static const String productsNote =
      'المنتجات هنا ذاكرة اقتراحات فقط: أسماء وأسعار سبق استخدامها لتسريع إدخال الفواتير. السعر يُثبَّت في كل فاتورة وقت البيع ولا يتغير بتغير هذه القائمة.';
  static const String lastPrice = 'آخر سعر';
  static const String defaultUnit = 'الوحدة الافتراضية';
  static const String noPrice = '—';

  // التقارير
  static const String thisMonth = 'هذا الشهر';
  static const String today = 'اليوم';
  static const String monthPurchases = 'مشتريات الشهر';
  static const String monthPayments = 'دفعات الشهر';
  static const String todayPurchases = 'مشتريات اليوم';
  static const String todayPayments = 'دفعات اليوم';
  static const String debtors = 'الزبائن المدينون';
  static const String customerStatement = 'كشف حساب';
  static const String exportPdf = 'تصدير PDF';
  static const String exportSummaryPdf = 'تصدير ملخص PDF';
  static const String summaryReportTitle = 'ملخص التقرير';
  static const String statementEntry = 'البيان';
  static const String amount = 'المبلغ';
  static const String statementGeneratedAt = 'تاريخ الإنشاء';
  static const String pdfGenerating = 'جارٍ إنشاء ملف PDF...';
  static const String pdfError = 'تعذّر إنشاء ملف PDF، حاول مجددًا';
  static const String runningBalance = 'الرصيد بعد المعاملة';
  static const String totalPurchases = 'إجمالي المشتريات';
  static const String totalPayments = 'إجمالي الدفعات';

  // الإعدادات
  static const String currency = 'العملة';
  static const String currencyValue = 'جنيه سوداني (SDG)';
  static const String language = 'اللغة';
  static const String languageValue = 'العربية';
  static const String backup = 'نسخ احتياطي';
  static const String restore = 'استعادة نسخة احتياطية';
  static const String backupDone =
      'تم إنشاء النسخة الاحتياطية — شاركها واحفظها في مكان آمن';
  static const String backupError = 'تعذّر إنشاء النسخة الاحتياطية';
  static const String backupInvalid =
      'ملف النسخة الاحتياطية غير صالح أو تالف';
  static const String chooseBackupFile = 'اختر ملف النسخة الاحتياطية';
  static const String restoreConfirmTitle = 'استعادة نسخة احتياطية';
  static const String restoreConfirmMessage =
      'سيتم استبدال جميع البيانات الحالية ببيانات النسخة الاحتياطية. هل أنت متأكد؟';
  static const String restoreDone = 'تمت الاستعادة بنجاح';
  static const String restoreError = 'تعذّرت الاستعادة';
  static const String about = 'حول التطبيق';
  static const String version = 'الإصدار';
  static const String versionValue = '1.0.0';
}
