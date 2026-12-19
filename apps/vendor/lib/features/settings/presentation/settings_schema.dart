import 'package:flutter/widgets.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

/// The kind of editor used to render a settings field.
enum SettingsFieldKind { text, number, toggle, image }

/// A single editable platform setting.
///
/// `labelAr`/`labelEn` and `helpAr`/`helpEn` are intentionally self-contained
/// (rather than going through the ARB catalog) so the whole platform-settings
/// catalogue can be described in one place — including the plain-language
/// explanation shown in the "شرح" sheet.
class SettingsField {
  final String key;
  final SettingsFieldKind kind;
  final String labelAr;
  final String labelEn;
  final String helpAr;
  final String helpEn;

  /// Optional sub-group header shown above the field inside a section.
  final String? groupAr;
  final String? groupEn;

  /// For [SettingsFieldKind.image]: the upload type understood by the backend.
  final String? imageType;

  /// For wide image uploads (covers / banners).
  final bool wide;

  /// Optional suffix shown inside numeric inputs (e.g. `%`).
  final String? suffix;

  const SettingsField({
    required this.key,
    required this.kind,
    required this.labelAr,
    required this.labelEn,
    required this.helpAr,
    required this.helpEn,
    this.groupAr,
    this.groupEn,
    this.imageType,
    this.wide = false,
    this.suffix,
  });

  String label(bool isAr) => isAr ? labelAr : labelEn;
  String help(bool isAr) => isAr ? helpAr : helpEn;
  String? group(bool isAr) => isAr ? groupAr : groupEn;
}

/// A logical group of settings shown as a card on the Settings home screen.
class SettingsSection {
  final String id;
  final IconData icon;
  final Color color;
  final String titleAr;
  final String titleEn;
  final String descAr;
  final String descEn;
  final String explainAr;
  final String explainEn;
  final List<SettingsField> fields;

  const SettingsSection({
    required this.id,
    required this.icon,
    required this.color,
    required this.titleAr,
    required this.titleEn,
    required this.descAr,
    required this.descEn,
    required this.explainAr,
    required this.explainEn,
    required this.fields,
  });

  String title(bool isAr) => isAr ? titleAr : titleEn;
  String desc(bool isAr) => isAr ? descAr : descEn;
  String explain(bool isAr) => isAr ? explainAr : explainEn;
}

const Color _moneyColor = Color(0xFF10B981);
const Color _deliveryColor = Color(0xFF3B82F6);
const Color _vehiclesColor = Color(0xFF8B5CF6);
const Color _dispatchColor = Color(0xFF06B6D4);
const Color _loyaltyColor = Color(0xFFF59E0B);
const Color _driversColor = Color(0xFFEF4444);
const Color _breaksColor = Color(0xFF14B8A6);
const Color _appColor = Color(0xFF6366F1);
const Color _customerColor = Color(0xFFEC4899);
const Color _assetsColor = Color(0xFFF97316);
const Color _supportColor = Color(0xFF0EA5E9);
const Color _retentionColor = Color(0xFF64748B);

const List<SettingsSection> platformSettingsSections = [
  // ───────────────────────────────────────────────────────────── 1) Money
  SettingsSection(
    id: 'money',
    icon: LucideIcons.wallet,
    color: _moneyColor,
    titleAr: 'الأموال والعمولات',
    titleEn: 'Money & Commissions',
    descAr: 'العمولات، الضريبة، والعملة',
    descEn: 'Commissions, tax and currency',
    explainAr:
        'هنا بتحدد المنصة بتاخد كام من كل عملية، والضريبة كام، وأقل قيمة للطلب. '
        'العمولة بتتخصم من البائع، وعمولة التوصيل بتتخصم من المندوب.',
    explainEn:
        'Control how much the platform earns per operation, the tax rate and the '
        'minimum order value. Vendor commission is taken from the vendor, and the '
        'delivery commission from the driver.',
    fields: [
      SettingsField(
        key: 'currency',
        kind: SettingsFieldKind.text,
        labelAr: 'العملة',
        labelEn: 'Currency',
        helpAr: 'رمز عملة التطبيق، مثال: EGP.',
        helpEn: 'The app currency symbol, e.g. EGP.',
      ),
      SettingsField(
        key: 'defaultCommissionRate',
        kind: SettingsFieldKind.number,
        suffix: '%',
        labelAr: 'عمولة المنصة من الطلب',
        labelEn: 'Order Commission',
        helpAr:
            'نسبة بتتخصم من البائع على قيمة الطلب. لو البائع مش متعاقد، العميل '
            'هو اللي بيدفعها كرسوم خدمة.',
        helpEn:
            'Percentage taken from the vendor on the order value. If the vendor '
            'is not contracted, the customer pays it as a service fee.',
      ),
      SettingsField(
        key: 'deliveryCommissionRate',
        kind: SettingsFieldKind.number,
        suffix: '%',
        labelAr: 'عمولة المنصة من التوصيل',
        labelEn: 'Delivery Commission',
        helpAr:
            'نسبة بتتخصم من المندوب على كل توصيل. المندوب بياخد الباقي '
            '(مثال: 20% يعني المندوب ياخد 80% من رسوم التوصيل).',
        helpEn:
            'Percentage taken from the driver on every delivery. The driver keeps '
            'the rest (e.g. 20% means the driver gets 80% of the delivery fee).',
      ),
      SettingsField(
        key: 'driverManagerCommissionRate',
        kind: SettingsFieldKind.number,
        suffix: '%',
        labelAr: 'نسبة مسؤول السائقين من التوصيل',
        labelEn: 'Driver Manager Cut',
        helpAr:
            'نسبة عمولة مسؤول السائقين من رسوم التوصيل لكل طلب في منطقته (مثال: 10%).',
        helpEn:
            'Percentage of the delivery fee credited to the driver manager for each order in their zone (e.g. 10%).',
      ),
      SettingsField(
        key: 'customOrderPlatformFee',
        kind: SettingsFieldKind.number,
        labelAr: 'رسوم خدمات التوصيل المخصص',
        labelEn: 'Custom Delivery Service Fee',
        helpAr: 'مبلغ ثابت بيدفعه العميل في الطلبات/الرحلات المخصصة.',
        helpEn: 'Fixed amount paid by the customer on custom orders/rides.',
      ),
      SettingsField(
        key: 'defaultTaxRate',
        kind: SettingsFieldKind.number,
        suffix: '%',
        labelAr: 'الضريبة',
        labelEn: 'Tax Rate',
        helpAr: 'نسبة الضريبة المضافة على الفاتورة.',
        helpEn: 'Tax percentage added to the invoice.',
      ),
      SettingsField(
        key: 'minOrderAmount',
        kind: SettingsFieldKind.number,
        labelAr: 'أقل قيمة للطلب',
        labelEn: 'Minimum Order Amount',
        helpAr:
            'أقل قيمة لمنتجات الطلب (بدون توصيل/ضريبة). 0 يعني بدون حد أدنى.',
        helpEn:
            'Minimum product subtotal to place an order (excludes delivery/tax). '
            '0 disables the minimum.',
      ),
      SettingsField(
        key: 'highValueOrderThreshold',
        kind: SettingsFieldKind.number,
        labelAr: 'حد الطلب الكاش الكبير',
        labelEn: 'High-Value Cash Threshold',
        helpAr:
            'لو إجمالي الطلب الكاش أكبر من الرقم ده، بيتطلب دفع مقدم. 0 يعني '
            'معطّل.',
        helpEn:
            'If a cash order total exceeds this value, an upfront payment is '
            'required. 0 disables it.',
      ),
      SettingsField(
        key: 'highValueUpfrontRate',
        kind: SettingsFieldKind.number,
        suffix: '%',
        labelAr: 'نسبة المقدم للطلب الكاش الكبير',
        labelEn: 'High-Value Upfront Rate',
        helpAr:
            'نسبة المقدم المطلوب من إجمالي الطلب الكاش الكبير (مثال: 20% من '
            '1000 = 200).',
        helpEn:
            'Upfront percentage of a high-value cash order total (e.g. 20% of '
            '1000 = 200).',
      ),
    ],
  ),

  // ──────────────────────────────────────────────────────── 2) Delivery fee
  SettingsSection(
    id: 'delivery',
    icon: LucideIcons.truck,
    color: _deliveryColor,
    titleAr: 'أجرة التوصيل',
    titleEn: 'Delivery Fee',
    descAr: 'أجرة الفتح وسعر الكيلو',
    descEn: 'Base fare and price per km',
    explainAr:
        'هنا بتحدد سعر المشوار. المعادلة: «أجرة الفتح + (المسافة × سعر الكيلو)»، '
        'إلا لو المشوار قصير يبقى سعر ثابت. مثال: 15 + (10كم × 3) = 45 ج.',
    explainEn:
        'Control how a trip is priced: base fare + (distance × price per km), '
        'except short trips which use a flat price. Example: 15 + (10km × 3) = 45.',
    fields: [
      SettingsField(
        key: 'baseDeliveryFee',
        kind: SettingsFieldKind.number,
        labelAr: 'أجرة فتح المشوار',
        labelEn: 'Base Delivery Fee',
        helpAr: 'مبلغ ثابت في بداية كل مشوار قبل حساب الكيلوات.',
        helpEn: 'Fixed amount at the start of every delivery, before the kms.',
      ),
      SettingsField(
        key: 'multiVendorDeliveryDiscountPercent',
        kind: SettingsFieldKind.number,
        labelAr: 'نسبة خصم توصيل المتاجر المتعددة (%)',
        labelEn: 'Multi-Vendor Delivery Discount (%)',
        helpAr: 'نسبة خصم تُطبّق على مجموع أجرة التوصيل إذا جُمعت متاجر متعددة مع نفس السائق (مثلاً 20%).',
        helpEn: 'Percentage discount applied to total delivery fee when multiple vendors share the same driver trip (e.g. 20%).',
      ),
      SettingsField(
        key: 'pricePerKm',
        kind: SettingsFieldKind.number,
        labelAr: 'سعر الكيلو',
        labelEn: 'Price Per Km',
        helpAr: 'على كل كيلو بيزيد كام على الأجرة.',
        helpEn: 'How much is added per kilometre.',
      ),
      SettingsField(
        key: 'minOrderKm',
        kind: SettingsFieldKind.number,
        labelAr: 'مسافة المشوار القصير',
        labelEn: 'Short-Trip Distance',
        helpAr:
            'لحد كام كيلو يعتبر المشوار قصير وياخد السعر الثابت. 0 يعني معطّل.',
        helpEn:
            'Below this distance a trip counts as short and uses the flat price. '
            '0 disables it.',
      ),
      SettingsField(
        key: 'minDistanceFixedPrice',
        kind: SettingsFieldKind.number,
        labelAr: 'أجرة المشوار القصير',
        labelEn: 'Short-Trip Flat Price',
        helpAr: 'السعر الثابت لأي مشوار أقل من «مسافة المشوار القصير».',
        helpEn: 'Flat price for any trip shorter than the short-trip distance.',
      ),
      SettingsField(
        key: 'minDeliveryFee',
        kind: SettingsFieldKind.number,
        labelAr: 'أدنى أجرة توصيل',
        labelEn: 'Min Delivery Fee',
        helpAr:
            'الحد الأدنى العام لأجرة التوصيل بالجنيه (يُطبق بعد حدود المركبة؛ 0 يعني معطّل).',
        helpEn:
            'Global minimum customer delivery fee in EGP (applied after per-vehicle overrides; 0 disables).',
      ),
      SettingsField(
        key: 'maxDeliveryFee',
        kind: SettingsFieldKind.number,
        labelAr: 'أقصى أجرة توصيل',
        labelEn: 'Max Delivery Fee',
        helpAr: 'سقف لرسوم التوصيل. 0 يعني بدون حد أقصى.',
        helpEn: 'Upper cap on the delivery fee. 0 means no cap.',
      ),
      SettingsField(
        key: 'maxDeliveryRadiusKm',
        kind: SettingsFieldKind.number,
        labelAr: 'أبعد مسافة للتوصيل',
        labelEn: 'Max Delivery Radius (km)',
        helpAr: 'أي عميل أبعد من المسافة دي ميتقبلش الأوردر.',
        helpEn: 'Orders beyond this distance are rejected.',
      ),
    ],
  ),

  // ─────────────────────────────────────────────────────────── 3) Vehicles
  SettingsSection(
    id: 'vehicles',
    icon: LucideIcons.car,
    color: _vehiclesColor,
    titleAr: 'المركبات',
    titleEn: 'Vehicles',
    descAr: 'السماح والأسعار لكل نوع مركبة',
    descEn: 'Allowance and pricing per vehicle',
    explainAr:
        'لكل نوع مركبة بتحدد: مسموح ولا لأ، سعر الكيلو، وأقل/أقصى أجرة. '
        'الأسعار دي بتُستخدم في الطلبات والرحلات المخصصة.',
    explainEn:
        'For each vehicle type set whether it is allowed, its price per km and '
        'its min/max fare. These apply to custom orders and rides.',
    fields: [
      SettingsField(
        key: 'allowBicycle',
        kind: SettingsFieldKind.toggle,
        groupAr: 'دراجة هوائية',
        groupEn: 'Bicycle',
        labelAr: 'السماح بالدراجة',
        labelEn: 'Allow Bicycle',
        helpAr: 'تشغيل/إيقاف استقبال الطلبات بالدراجات.',
        helpEn: 'Enable/disable bicycle deliveries.',
      ),
      SettingsField(
        key: 'pricePerKmBicycle',
        kind: SettingsFieldKind.number,
        groupAr: 'دراجة هوائية',
        groupEn: 'Bicycle',
        labelAr: 'سعر الكيلو (دراجة)',
        labelEn: 'Price per Km (Bicycle)',
        helpAr: 'سعر الكيلو للدراجة.',
        helpEn: 'Per-km price for bicycles.',
      ),
      SettingsField(
        key: 'minDeliveryFeeBicycle',
        kind: SettingsFieldKind.number,
        groupAr: 'دراجة هوائية',
        groupEn: 'Bicycle',
        labelAr: 'أقل أجرة (دراجة)',
        labelEn: 'Min Fare (Bicycle)',
        helpAr: 'أقل رسوم توصيل للدراجة.',
        helpEn: 'Minimum delivery fee for bicycles.',
      ),
      SettingsField(
        key: 'maxDeliveryFeeBicycle',
        kind: SettingsFieldKind.number,
        groupAr: 'دراجة هوائية',
        groupEn: 'Bicycle',
        labelAr: 'أقصى أجرة (دراجة)',
        labelEn: 'Max Fare (Bicycle)',
        helpAr: 'أقصى رسوم توصيل للدراجة. 0 يعني بدون حد.',
        helpEn: 'Maximum delivery fee for bicycles. 0 means no cap.',
      ),
      SettingsField(
        key: 'maxKmForBicycle',
        kind: SettingsFieldKind.number,
        groupAr: 'دراجة هوائية',
        groupEn: 'Bicycle',
        labelAr: 'أبعد مسافة للدراجة',
        labelEn: 'Max Distance (Bicycle)',
        helpAr: 'أبعد مسافة يُسمح بيها لطلبات الدراجة.',
        helpEn: 'Maximum distance allowed for bicycle deliveries.',
      ),
      SettingsField(
        key: 'allowMotorcycle',
        kind: SettingsFieldKind.toggle,
        groupAr: 'موتوسيكل',
        groupEn: 'Motorcycle',
        labelAr: 'السماح بالموتوسيكل',
        labelEn: 'Allow Motorcycle',
        helpAr: 'تشغيل/إيقاف الطلبات والرحلات بالموتوسيكل.',
        helpEn: 'Enable/disable motorcycle orders and rides.',
      ),
      SettingsField(
        key: 'pricePerKmMotorcycle',
        kind: SettingsFieldKind.number,
        groupAr: 'موتوسيكل',
        groupEn: 'Motorcycle',
        labelAr: 'سعر الكيلو (موتوسيكل)',
        labelEn: 'Price per Km (Motorcycle)',
        helpAr: 'سعر الكيلو للموتوسيكل.',
        helpEn: 'Per-km price for motorcycles.',
      ),
      SettingsField(
        key: 'minDeliveryFeeMotorcycle',
        kind: SettingsFieldKind.number,
        groupAr: 'موتوسيكل',
        groupEn: 'Motorcycle',
        labelAr: 'أقل أجرة (موتوسيكل)',
        labelEn: 'Min Fare (Motorcycle)',
        helpAr: 'أقل أجرة للموتوسيكل.',
        helpEn: 'Minimum fare for motorcycles.',
      ),
      SettingsField(
        key: 'maxDeliveryFeeMotorcycle',
        kind: SettingsFieldKind.number,
        groupAr: 'موتوسيكل',
        groupEn: 'Motorcycle',
        labelAr: 'أقصى أجرة (موتوسيكل)',
        labelEn: 'Max Fare (Motorcycle)',
        helpAr: 'أقصى أجرة للموتوسيكل. 0 يعني بدون حد.',
        helpEn: 'Maximum fare for motorcycles. 0 means no cap.',
      ),
      SettingsField(
        key: 'allowCar',
        kind: SettingsFieldKind.toggle,
        groupAr: 'سيارة خاصة',
        groupEn: 'Private Car',
        labelAr: 'السماح بالسيارة الخاصة',
        labelEn: 'Allow Private Car',
        helpAr: 'تشغيل/إيقاف رحلات السيارة الخاصة.',
        helpEn: 'Enable/disable private car rides.',
      ),
      SettingsField(
        key: 'pricePerKmCar',
        kind: SettingsFieldKind.number,
        groupAr: 'سيارة خاصة',
        groupEn: 'Private Car',
        labelAr: 'سعر الكيلو (سيارة خاصة)',
        labelEn: 'Price per Km (Private Car)',
        helpAr: 'سعر الكيلو للسيارة الخاصة.',
        helpEn: 'Per-km price for private cars.',
      ),
      SettingsField(
        key: 'minDeliveryFeeCar',
        kind: SettingsFieldKind.number,
        groupAr: 'سيارة خاصة',
        groupEn: 'Private Car',
        labelAr: 'أقل أجرة (سيارة خاصة)',
        labelEn: 'Min Fare (Private Car)',
        helpAr: 'أقل أجرة للسيارة الخاصة.',
        helpEn: 'Minimum fare for private cars.',
      ),
      SettingsField(
        key: 'maxDeliveryFeeCar',
        kind: SettingsFieldKind.number,
        groupAr: 'سيارة خاصة',
        groupEn: 'Private Car',
        labelAr: 'أقصى أجرة (سيارة خاصة)',
        labelEn: 'Max Fare (Private Car)',
        helpAr: 'أقصى أجرة للسيارة الخاصة. 0 يعني بدون حد.',
        helpEn: 'Maximum fare for private cars. 0 means no cap.',
      ),
      SettingsField(
        key: 'allowMinibus',
        kind: SettingsFieldKind.toggle,
        groupAr: 'سيارة ميكروباص',
        groupEn: 'Minibus',
        labelAr: 'السماح بالميكروباص',
        labelEn: 'Allow Minibus',
        helpAr: 'تشغيل/إيقاف رحلات الميكروباص.',
        helpEn: 'Enable/disable minibus rides.',
      ),
      SettingsField(
        key: 'pricePerKmMinibus',
        kind: SettingsFieldKind.number,
        groupAr: 'سيارة ميكروباص',
        groupEn: 'Minibus',
        labelAr: 'سعر الكيلو (ميكروباص)',
        labelEn: 'Price per Km (Minibus)',
        helpAr: 'سعر الكيلو للميكروباص.',
        helpEn: 'Per-km price for minibuses.',
      ),
      SettingsField(
        key: 'minDeliveryFeeMinibus',
        kind: SettingsFieldKind.number,
        groupAr: 'سيارة ميكروباص',
        groupEn: 'Minibus',
        labelAr: 'أقل أجرة (ميكروباص)',
        labelEn: 'Min Fare (Minibus)',
        helpAr: 'أقل أجرة للميكروباص.',
        helpEn: 'Minimum fare for minibuses.',
      ),
      SettingsField(
        key: 'maxDeliveryFeeMinibus',
        kind: SettingsFieldKind.number,
        groupAr: 'سيارة ميكروباص',
        groupEn: 'Minibus',
        labelAr: 'أقصى أجرة (ميكروباص)',
        labelEn: 'Max Fare (Minibus)',
        helpAr: 'أقصى أجرة للميكروباص. 0 يعني بدون حد.',
        helpEn: 'Maximum fare for minibuses. 0 means no cap.',
      ),
      SettingsField(
        key: 'allowTukTuk',
        kind: SettingsFieldKind.toggle,
        groupAr: 'توكتوك',
        groupEn: 'Tuk-tuk',
        labelAr: 'السماح بالتوكتوك',
        labelEn: 'Allow Tuk-tuk',
        helpAr: 'تشغيل/إيقاف رحلات التوكتوك.',
        helpEn: 'Enable/disable tuk-tuk rides.',
      ),
      SettingsField(
        key: 'pricePerKmTukTuk',
        kind: SettingsFieldKind.number,
        groupAr: 'توكتوك',
        groupEn: 'Tuk-tuk',
        labelAr: 'سعر الكيلو (توكتوك)',
        labelEn: 'Price per Km (Tuk-tuk)',
        helpAr: 'سعر الكيلو للتوكتوك.',
        helpEn: 'Per-km price for tuk-tuks.',
      ),
      SettingsField(
        key: 'minDeliveryFeeTukTuk',
        kind: SettingsFieldKind.number,
        groupAr: 'توكتوك',
        groupEn: 'Tuk-tuk',
        labelAr: 'أقل أجرة (توكتوك)',
        labelEn: 'Min Fare (Tuk-tuk)',
        helpAr: 'أقل أجرة للتوكتوك.',
        helpEn: 'Minimum fare for tuk-tuks.',
      ),
      SettingsField(
        key: 'maxDeliveryFeeTukTuk',
        kind: SettingsFieldKind.number,
        groupAr: 'توكتوك',
        groupEn: 'Tuk-tuk',
        labelAr: 'أقصى أجرة (توكتوك)',
        labelEn: 'Max Fare (Tuk-tuk)',
        helpAr: 'أقصى أجرة للتوكتوك. 0 يعني بدون حد.',
        helpEn: 'Maximum fare for tuk-tuks. 0 means no cap.',
      ),
      SettingsField(
        key: 'allowMotorTricycle',
        kind: SettingsFieldKind.toggle,
        groupAr: 'تروسيكل',
        groupEn: 'Tricycle',
        labelAr: 'السماح بالتروسيكل',
        labelEn: 'Allow Tricycle',
        helpAr: 'تشغيل/إيقاف التوصيل المخصص بالتروسيكل.',
        helpEn: 'Enable/disable tricycle custom deliveries.',
      ),
      SettingsField(
        key: 'pricePerKmMotorTricycle',
        kind: SettingsFieldKind.number,
        groupAr: 'تروسيكل',
        groupEn: 'Tricycle',
        labelAr: 'سعر الكيلو (تروسيكل)',
        labelEn: 'Price per Km (Tricycle)',
        helpAr: 'سعر الكيلو للتروسيكل.',
        helpEn: 'Per-km price for tricycles.',
      ),
      SettingsField(
        key: 'minDeliveryFeeMotorTricycle',
        kind: SettingsFieldKind.number,
        groupAr: 'تروسيكل',
        groupEn: 'Tricycle',
        labelAr: 'أقل أجرة (تروسيكل)',
        labelEn: 'Min Fare (Tricycle)',
        helpAr: 'أقل رسوم توصيل للتروسيكل.',
        helpEn: 'Minimum delivery fee for tricycles.',
      ),
      SettingsField(
        key: 'maxDeliveryFeeMotorTricycle',
        kind: SettingsFieldKind.number,
        groupAr: 'تروسيكل',
        groupEn: 'Tricycle',
        labelAr: 'أقصى أجرة (تروسيكل)',
        labelEn: 'Max Fare (Tricycle)',
        helpAr: 'أقصى رسوم توصيل للتروسيكل. 0 يعني بدون حد.',
        helpEn: 'Maximum delivery fee for tricycles. 0 means no cap.',
      ),
      SettingsField(
        key: 'allowQuarterTruck',
        kind: SettingsFieldKind.toggle,
        groupAr: 'شاحنة ربع نقل',
        groupEn: 'Quarter-ton Pickup Truck',
        labelAr: 'السماح بشاحنة ربع نقل',
        labelEn: 'Allow Quarter-ton Pickup Truck',
        helpAr: 'تشغيل/إيقاف التوصيل المخصص بشاحنة ربع نقل.',
        helpEn: 'Enable/disable quarter-ton pickup truck deliveries.',
      ),
      SettingsField(
        key: 'pricePerKmQuarterTruck',
        kind: SettingsFieldKind.number,
        groupAr: 'شاحنة ربع نقل',
        groupEn: 'Quarter-ton Pickup Truck',
        labelAr: 'سعر الكيلو (ربع نقل)',
        labelEn: 'Price per Km (Quarter-ton)',
        helpAr: 'سعر الكيلو لشاحنة ربع نقل.',
        helpEn: 'Per-km price for quarter-ton pickup trucks.',
      ),
      SettingsField(
        key: 'minDeliveryFeeQuarterTruck',
        kind: SettingsFieldKind.number,
        groupAr: 'شاحنة ربع نقل',
        groupEn: 'Quarter-ton Pickup Truck',
        labelAr: 'أقل أجرة (ربع نقل)',
        labelEn: 'Min Fare (Quarter-ton)',
        helpAr: 'أقل رسوم توصيل لشاحنة ربع نقل.',
        helpEn: 'Minimum delivery fee for quarter-ton pickup trucks.',
      ),
      SettingsField(
        key: 'maxDeliveryFeeQuarterTruck',
        kind: SettingsFieldKind.number,
        groupAr: 'شاحنة ربع نقل',
        groupEn: 'Quarter-ton Pickup Truck',
        labelAr: 'أقصى أجرة (ربع نقل)',
        labelEn: 'Max Fare (Quarter-ton)',
        helpAr: 'أقصى رسوم توصيل لشاحنة ربع نقل. 0 يعني بدون حد.',
        helpEn: 'Maximum delivery fee for quarter-ton pickup trucks. 0 means no cap.',
      ),
      SettingsField(
        key: 'allowHalfTruck',
        kind: SettingsFieldKind.toggle,
        groupAr: 'شاحنة نص نقل',
        groupEn: 'Half-ton Pickup Truck',
        labelAr: 'السماح بشاحنة نص نقل',
        labelEn: 'Allow Half-ton Pickup Truck',
        helpAr: 'تشغيل/إيقاف التوصيل المخصص بشاحنة نص نقل.',
        helpEn: 'Enable/disable half-ton pickup truck deliveries.',
      ),
      SettingsField(
        key: 'pricePerKmHalfTruck',
        kind: SettingsFieldKind.number,
        groupAr: 'شاحنة نص نقل',
        groupEn: 'Half-ton Pickup Truck',
        labelAr: 'سعر الكيلو (نص نقل)',
        labelEn: 'Price per Km (Half-ton)',
        helpAr: 'سعر الكيلو لشاحنة نص نقل.',
        helpEn: 'Per-km price for half-ton pickup trucks.',
      ),
      SettingsField(
        key: 'minDeliveryFeeHalfTruck',
        kind: SettingsFieldKind.number,
        groupAr: 'شاحنة نص نقل',
        groupEn: 'Half-ton Pickup Truck',
        labelAr: 'أقل أجرة (نص نقل)',
        labelEn: 'Min Fare (Half-ton)',
        helpAr: 'أقل رسوم توصيل لشاحنة نص نقل.',
        helpEn: 'Minimum delivery fee for half-ton pickup trucks.',
      ),
      SettingsField(
        key: 'maxDeliveryFeeHalfTruck',
        kind: SettingsFieldKind.number,
        groupAr: 'شاحنة نص نقل',
        groupEn: 'Half-ton Pickup Truck',
        labelAr: 'أقصى أجرة (نص نقل)',
        labelEn: 'Max Fare (Half-ton)',
        helpAr: 'أقصى رسوم توصيل لشاحنة نص نقل. 0 يعني بدون حد.',
        helpEn: 'Maximum delivery fee for half-ton pickup trucks. 0 means no cap.',
      ),
    ],
  ),

  // ─────────────────────────────────────────────────────────── 4) Dispatch
  SettingsSection(
    id: 'dispatch',
    icon: LucideIcons.navigation,
    color: _dispatchColor,
    titleAr: 'توزيع الطلبات',
    titleEn: 'Dispatch',
    descAr: 'البحث عن مندوب ومهل القبول',
    descEn: 'Driver search and timeouts',
    explainAr:
        'هنا بتحدد إزاي التطبيق يدوّر على مندوب: نطاق البحث، وكل محاولة بيوسّع '
        'كام، ومهلة القبول، وتنبيهات السوبر أدمن للطلبات المعلّقة.',
    explainEn:
        'Control how the app finds a driver: search radius, how much it widens '
        'per attempt, the accept timeout, and Super Admin alerts for stale orders.',
    fields: [
      SettingsField(
        key: 'driverSearchRadiusKm',
        kind: SettingsFieldKind.number,
        labelAr: 'نطاق البحث عن مندوب',
        labelEn: 'Driver Search Radius',
        helpAr: 'بداية نطاق البحث عن مندوب (بالكيلو).',
        helpEn: 'Initial driver search radius (km).',
      ),
      SettingsField(
        key: 'driverSearchRadiusStepKm',
        kind: SettingsFieldKind.number,
        labelAr: 'زيادة النطاق كل محاولة',
        labelEn: 'Search Radius Step',
        helpAr: 'كل محاولة فاشلة بيوسّع النطاق بكام كيلو.',
        helpEn: 'How much the radius widens after each failed attempt.',
      ),
      SettingsField(
        key: 'driverSearchRadiusMaxKm',
        kind: SettingsFieldKind.number,
        labelAr: 'أقصى نطاق بحث',
        labelEn: 'Max Search Radius',
        helpAr: 'أقصى مسافة للبحث عن مندوب.',
        helpEn: 'Maximum radius to search for a driver.',
      ),
      SettingsField(
        key: 'driverSearchMaxAttempts',
        kind: SettingsFieldKind.number,
        labelAr: 'أقصى عدد محاولات بحث',
        labelEn: 'Max Search Attempts',
        helpAr: 'أقصى عدد مرات محاولة إيجاد مندوب.',
        helpEn: 'Maximum number of driver-search attempts.',
      ),
      SettingsField(
        key: 'driverSearchGeoCandidateLimit',
        kind: SettingsFieldKind.number,
        labelAr: 'حد المرشحين الجغرافي للبحث',
        labelEn: 'Driver Search Geo Candidate Limit',
        helpAr:
            'أقصى عدد مندوبين يتم جلبهم من البحث الجغرافي قبل تطبيق الفلاتر (10 - 2000).',
        helpEn:
            'Max candidates fetched from Redis geo-radius before SQL filtering (10 - 2000).',
      ),
      SettingsField(
        key: 'driverLocationFreshnessTtlSecs',
        kind: SettingsFieldKind.number,
        suffix: 'ثانية',
        labelAr: 'مدة صلاحية موقع المندوب',
        labelEn: 'Driver Location Freshness TTL (sec)',
        helpAr:
            'المدة بالثواني التي يُعتبر فيها آخر موقع مُرسل من المندوب حديثاً (15 - 3600 ثانية).',
        helpEn:
            'Seconds a reported driver GPS coordinate remains considered live (15 - 3600s).',
      ),
      SettingsField(
        key: 'driverLocationPrecisionMeters',
        kind: SettingsFieldKind.number,
        suffix: 'متر',
        labelAr: 'تقريب دقة موقع المندوب للعميل',
        labelEn: 'Location Precision Reduction (m)',
        helpAr:
            'تقريب إحداثيات المندوب بالأمتار في شاشة العميل للخصوصية (0 - 5000 متر؛ 0 = دقيق).',
        helpEn:
            'Location precision reduction in meters for customer tracking (0 - 5000m; 0 = exact).',
      ),
      SettingsField(
        key: 'driverAcceptTimeoutSecs',
        kind: SettingsFieldKind.number,
        labelAr: 'مهلة قبول المندوب (ثواني)',
        labelEn: 'Driver Accept Timeout (sec)',
        helpAr: 'قد إيه المندوب عنده وقت عشان يقبل الطلب (5 - 600 ثانية).',
        helpEn: 'How long the driver has to accept the order (5 - 600s).',
      ),
      SettingsField(
        key: 'staleOrderAlertIntervalMins',
        kind: SettingsFieldKind.number,
        labelAr: 'تنبيه السوبر أدمن للطلبات المعلّقة (دقائق)',
        labelEn: 'Stale Order Admin Alert Interval (min)',
        helpAr:
            'الطلبات لا تُلغى تلقائياً؛ يتم إرسال إشعار تذكير متكرر للسوبر أدمن كل هذه المدة (الافتراضي 5 دقائق) للطلبات المعلّقة أو بدون سائق أو بانتظار الدفع.',
        helpEn:
            'Orders are never auto-cancelled; Super Admin receives a recurring alert every N minutes (default: 5 min) for pending, unassigned, or awaiting-payment orders.',
      ),
      SettingsField(
        key: 'mobileWalletTimeoutMins',
        kind: SettingsFieldKind.number,
        labelAr: 'تنبيه تأخر دفع المحفظة (دقائق)',
        labelEn: 'Mobile Wallet Payment Alert Delay (min)',
        helpAr: 'بعد كام دقيقة يتم تنبيه السوبر أدمن عند تأخر الدفع بالمحفظة (بدون إلغاء تلقائي).',
        helpEn: 'Minutes before alerting Super Admin about pending mobile-wallet payment (no auto-cancel).',
      ),
      SettingsField(
        key: 'maxDispatchBatchSize',
        kind: SettingsFieldKind.number,
        labelAr: 'أقصى عدد مندوبين في الدفعة',
        labelEn: 'Max Dispatch Batch Size',
        helpAr: 'أقصى عدد مندوبين بيتم عرض الطلب عليهم في المرة الواحدة (1 - 20).',
        helpEn: 'Maximum number of drivers the order is offered to at once (1 - 20).',
      ),
      SettingsField(
        key: 'maxActiveOrdersPerDriver',
        kind: SettingsFieldKind.number,
        labelAr: 'أقصى عدد طلبات نشطة للمندوب',
        labelEn: 'Max Active Orders Per Driver',
        helpAr: 'أقصى عدد طلبات يقدر المندوب الواحد يوصلها في نفس الوقت (1 - 10).',
        helpEn: 'Maximum concurrent active orders a single driver can carry at once (1 - 10).',
      ),
      SettingsField(
        key: 'stackedOrderDriverPercentage',
        kind: SettingsFieldKind.number,
        suffix: '%',
        labelAr: 'نسبة المندوب من الطلبات المجمعة الإضافية',
        labelEn: 'Stacked Order Driver Cut',
        helpAr:
            'النسبة التي يحصل عليها المندوب من رسوم التوصيل لكل طلب إضافي بعد الطلب الأول (مثال: 50% تعني المندوب يأخذ 50% والباقي للمنصة).',
        helpEn:
            'Percentage of delivery fee the driver keeps on additional concurrent orders beyond order 1 (e.g. 50% means driver keeps 50% and platform retains the rest).',
      ),
      SettingsField(
        key: 'batchedDeliveryCommissionRate',
        kind: SettingsFieldKind.number,
        suffix: '%',
        labelAr: 'نسبة المنصة من الطلبات المجمعة',
        labelEn: 'Batched Order Platform Cut',
        helpAr:
            'نسبة عمولة المنصة المقتطعة من أجر التوصيل للطلبات المجمعة والمكدسة للمندوب (الافتراضي 40%).',
        helpEn:
            'Platform delivery fee commission percentage for batched/stacked orders (default 40%).',
      ),
      SettingsField(
        key: 'batchedDriverManagerCommissionRate',
        kind: SettingsFieldKind.number,
        suffix: '%',
        labelAr: 'نسبة مدير المناديب من الطلبات المجمعة',
        labelEn: 'Batched Order Manager Cut',
        helpAr:
            'نسبة عمولة مشرف/مدير المناديب من أجر التوصيل لكل طلب مجمع للمندوب تحت إشرافه (الافتراضي 10%).',
        helpEn:
            'Driver manager commission percentage on the delivery fee for each batched order (default 10%).',
      ),
      SettingsField(
        key: 'batchMaxVendorDistanceKm',
        kind: SettingsFieldKind.number,
        suffix: 'كم',
        labelAr: 'أقصى مسافة بين المتاجر للتجميع',
        labelEn: 'Max Vendor Batch Distance',
        helpAr:
            'أقصى مسافة مسموح بها بالكيلومتر بين متاجر الاستلام لضم طلبين لنفس المندوب.',
        helpEn:
            'Maximum allowed distance in km between pickup stores for batching orders to the same driver.',
      ),
      SettingsField(
        key: 'batchMaxCustomerDistanceKm',
        kind: SettingsFieldKind.number,
        suffix: 'كم',
        labelAr: 'أقصى مسافة بين العملاء للتجميع',
        labelEn: 'Max Customer Batch Distance',
        helpAr:
            'أقصى مسافة مسموح بها بالكيلومتر بين مواقع تسليم العملاء لضم طلبين لنفس المندوب.',
        helpEn:
            'Maximum allowed distance in km between customer drop-offs for batching orders to the same driver.',
      ),
      SettingsField(
        key: 'assistDecisionTimeoutSecs',
        kind: SettingsFieldKind.number,
        suffix: 'ثانية',
        labelAr: 'مهلة قرار مساعدة السائق',
        labelEn: 'Driver Assist Decision Timeout',
        helpAr:
            'المدة بالثواني المتاحة للعميل أو النظام للبت في طلب مساعدة السائق الإضافي قبل إلغائه تلقائياً (الافتراضي 120 ثانية).',
        helpEn:
            'Seconds allowed for customer or system to decide on an extra driver assistance request before auto-expiring (default 120s).',
      ),
      SettingsField(
        key: 'maxMultiVendorVendors',
        kind: SettingsFieldKind.number,
        suffix: 'متجر/فرع',
        labelAr: 'الحد الأقصى للمتاجر أو الفروع بالطلب',
        labelEn: 'Max Stores or Branches Per Order',
        helpAr:
            'أقصى عدد للمتاجر أو الفروع المختلفة (نقاط الاستلام) المسموح بها في الطلب الواحد (1 إلى 20؛ وضع 1 يقتصر على متجر واحد وفرع واحد فقط، والافتراضي 5).',
        helpEn:
            'Maximum unique stores or branches (pickup stops) allowed in a single order (1-20; setting to 1 restricts orders to a single store and single branch, default 5).',
      ),
      SettingsField(
        key: 'groupingMaxBranchDistanceKm',
        kind: SettingsFieldKind.number,
        suffix: 'كم',
        labelAr: 'أقصى مسافة لتجميع فروع المتاجر',
        labelEn: 'Max Multi-Vendor Branch Grouping Distance',
        helpAr:
            'أقصى مسافة مستقيمة بالكيلومتر بين فروع المتاجر المختلفة لتجميعها في مهمة توصيل واحدة للمندوب في الطلب متعدد المتاجر (الافتراضي 5 كم).',
        helpEn:
            'Maximum straight-line distance in km between different vendor branches to bundle them into a single delivery group (default 5 km).',
      ),
      SettingsField(
        key: 'groupingMaxVendorCustomerDistanceKm',
        kind: SettingsFieldKind.number,
        suffix: 'كم',
        labelAr: 'أقصى مسافة بين المتجر والعميل للتجميع',
        labelEn: 'Max Vendor-to-Customer Grouping Distance',
        helpAr:
            'أقصى مسافة بالكيلومتر بين فرع المتجر وموقع تسليم العميل ليكون مؤهلاً للتجميع في نفس مسار التوصيل (الافتراضي 25 كم).',
        helpEn:
            'Maximum distance in km from a vendor branch to the customer drop-off to be eligible for multi-vendor grouping (default 25 km).',
      ),
      SettingsField(
        key: 'multiVendorDeliveryCommissionRate',
        kind: SettingsFieldKind.number,
        suffix: '%',
        labelAr: 'نسبة المنصة من الطلب متعدد المتاجر',
        labelEn: 'Multi-Vendor Platform Cut',
        helpAr:
            'نسبة عمولة المنصة من صافي أجر التوصيل بعد خصم العميل للطلب متعدد المتاجر (الافتراضي 20%).',
        helpEn:
            'Platform delivery commission percentage on the remaining post-discount multi-vendor delivery fee (default 20%).',
      ),
      SettingsField(
        key: 'multiVendorDriverManagerCommissionRate',
        kind: SettingsFieldKind.number,
        suffix: '%',
        labelAr: 'نسبة مدير المناديب من متعدد المتاجر',
        labelEn: 'Multi-Vendor Manager Cut',
        helpAr:
            'نسبة عمولة مسؤول السائقين من صافي أجر التوصيل بعد خصم العميل للطلب متعدد المتاجر (الافتراضي 10%).',
        helpEn:
            'Driver manager commission percentage on the remaining post-discount multi-vendor delivery fee (default 10%).',
      ),
      SettingsField(
        key: 'multiVendorDriverPercentage',
        kind: SettingsFieldKind.number,
        suffix: '%',
        labelAr: 'نسبة المندوب من متعدد المتاجر',
        labelEn: 'Multi-Vendor Driver Cut',
        helpAr:
            'نسبة أرباح المندوب من صافي أجر التوصيل بعد خصم العميل للطلب متعدد المتاجر (الافتراضي 70%: 100% - المنصة - مسؤول السائقين).',
        helpEn:
            'Driver share of the remaining post-discount multi-vendor delivery fee (default 70%: 100% - platform - manager).',
      ),
      SettingsField(
        key: 'dispatchHandoffDedupeTtlSecs',
        kind: SettingsFieldKind.number,
        suffix: 'ثانية',
        labelAr: 'مهلة منع تكرار إرسال الطلب للمندوب',
        labelEn: 'Handoff Dedupe TTL',
        helpAr:
            'المدة بالثواني التي يتذكر فيها النظام تعيين التوصيل للمندوب لمنع تكرار الإرسال (الافتراضي 300 ثانية).',
        helpEn:
            'How long the system remembers delivery assignment to prevent duplicate offers (default 300s).',
      ),
    ],
  ),

  // ──────────────────────────────────────────────────────────── 5) Loyalty
  SettingsSection(
    id: 'loyalty',
    icon: LucideIcons.coins,
    color: _loyaltyColor,
    titleAr: 'الكوينز والولاء',
    titleEn: 'Coins & Loyalty',
    descAr: 'قيمة الكوين وكسبه واستخدامه',
    descEn: 'Coin value, earning and usage',
    explainAr:
        'نظام النقاط: الكوين بيساوي كام جنيه، بتصرف كام عشان تكسب كوين، '
        'وأقل عدد كوينز مسموح باستخدامها.',
    explainEn:
        'The points system: how much a coin is worth, how much you must spend to '
        'earn one, and the minimum coins allowed per redemption.',
    fields: [
      SettingsField(
        key: 'coinValue',
        kind: SettingsFieldKind.number,
        labelAr: 'قيمة الكوين',
        labelEn: 'Coin Value',
        helpAr: 'الكوين الواحد بيساوي كام من العملة (مثال: 1 = 1 ج).',
        helpEn: 'How much one coin is worth (e.g. 1 = 1 EGP).',
      ),
      SettingsField(
        key: 'amountSpentPerCoin',
        kind: SettingsFieldKind.number,
        labelAr: 'المبلغ لكسب كوين',
        labelEn: 'Spend Per Coin',
        helpAr: 'لازم تصرف كام عشان تكسب كوين واحد (مثال: 10 = كل 10 ج كوين).',
        helpEn: 'How much must be spent to earn one coin (e.g. 10 = 1 coin/10).',
      ),
      SettingsField(
        key: 'minCoinsToUse',
        kind: SettingsFieldKind.number,
        labelAr: 'أقل عدد كوينز للاستخدام',
        labelEn: 'Min Coins To Use',
        helpAr: 'أقل عدد كوينز مسموح يستخدمها العميل في الطلب.',
        helpEn: 'Minimum coins a customer may redeem per order.',
      ),
    ],
  ),

  // ──────────────────────────────────────────────────────────── 6) Drivers
  SettingsSection(
    id: 'drivers',
    icon: LucideIcons.userCog,
    color: _driversColor,
    titleAr: 'المندوبين والحوافز',
    titleEn: 'Drivers & Bonuses',
    descAr: 'الورديات والبونص ومستويات السائقين',
    descEn: 'Shifts, bonus and driver tiers',
    explainAr:
        'هنا بتظبط نظام الورديات، وبونص المندوب (مبلغ وتاريخ ومن يدفعه)، '
        'وبونص المستويات لكل كيلو، وحد التسوية.',
    explainEn:
        'Configure the shifts system, the driver bonus (amount, period and who '
        'pays it), per-km tier bonuses, and the settlement threshold.',
    fields: [
      SettingsField(
        key: 'driverShiftsEnabled',
        kind: SettingsFieldKind.toggle,
        labelAr: 'تشغيل نظام الورديات',
        labelEn: 'Enable Driver Shifts',
        helpAr: 'تشغيل/إيقاف نظام ورديات المندوبين.',
        helpEn: 'Enable/disable the driver shifts system.',
      ),
      SettingsField(
        key: 'driverShiftEarlyStartMinutes',
        kind: SettingsFieldKind.number,
        labelAr: 'البدء المبكر للوردية (دقائق)',
        labelEn: 'Early Shift Start Window (minutes)',
        helpAr:
            'عدد الدقائق المسموح بها للمندوب لبدء ورديته قبل موعدها المجدول (افتراضياً 30 دقيقة).',
        helpEn:
            'Minutes before scheduled start time that drivers are allowed to start their shift early (default 30 min).',
      ),
      SettingsField(
        key: 'driverShiftGraceMinutes',
        kind: SettingsFieldKind.number,
        labelAr: 'سماحية التأخير في بدء الوردية (دقائق)',
        labelEn: 'Shift Late-Start Grace Period (minutes)',
        helpAr:
            'عدد الدقائق بعد موعد بدء الوردية التي يُحسب خلالها البدء في الموعد. البدء بعد هذه المدة يظل مسموحاً حتى نهاية الوردية ويؤثر فقط على تقييم الانضباط الأسبوعي (افتراضياً 5 دقائق).',
        helpEn:
            'Minutes after scheduled start that still count as on-time. Starting later remains allowed until shift end and only affects weekly punctuality ranking (default 5 min).',
      ),
      SettingsField(
        key: 'driverBonusActive',
        kind: SettingsFieldKind.toggle,
        labelAr: 'تفعيل بونص المندوب',
        labelEn: 'Enable Driver Bonus',
        helpAr: 'المفتاح الرئيسي لبونص المندوب.',
        helpEn: 'Master switch for the driver bonus.',
      ),
      SettingsField(
        key: 'driverBonusAmount',
        kind: SettingsFieldKind.number,
        labelAr: 'قيمة بونص المندوب',
        labelEn: 'Driver Bonus Amount',
        helpAr: 'قيمة البونص المضافة للمندوب (مبلغ ثابت).',
        helpEn: 'Bonus amount added for the driver (fixed amount).',
      ),
      SettingsField(
        key: 'driverBonusStartDate',
        kind: SettingsFieldKind.text,
        labelAr: 'بداية فترة البونص',
        labelEn: 'Bonus Start Date',
        helpAr: 'تاريخ بداية البونص (صيغة: YYYY-MM-DD).',
        helpEn: 'Bonus start date (format: YYYY-MM-DD).',
      ),
      SettingsField(
        key: 'driverBonusEndDate',
        kind: SettingsFieldKind.text,
        labelAr: 'نهاية فترة البونص',
        labelEn: 'Bonus End Date',
        helpAr: 'تاريخ نهاية البونص (صيغة: YYYY-MM-DD).',
        helpEn: 'Bonus end date (format: YYYY-MM-DD).',
      ),
      SettingsField(
        key: 'driverBonusPaidByCustomer',
        kind: SettingsFieldKind.toggle,
        labelAr: 'البونص على العميل؟',
        labelEn: 'Bonus Paid By Customer',
        helpAr:
            'لو مفعّل، العميل بيدفع البونص كرسوم. لو مقفول، المنصة هي اللي '
            'بتدفعه.',
        helpEn:
            'If on, the customer pays the bonus as a fee; otherwise the platform '
            'pays it.',
      ),
      SettingsField(
        key: 'goldTierBonusPerOrder',
        kind: SettingsFieldKind.number,
        labelAr: 'بونص الشارة الذهبية لكل طلب',
        labelEn: 'Gold Tier Bonus/Order',
        helpAr:
            'مبلغ ثابت (ج.م) يُضاف مرة واحدة لكل طلب، يحصل عليه المندوب الذهبي بالكامل أو تحتفظ به المنصة للمندوب الفضي/البرونزي.',
        helpEn:
            'Fixed amount (EGP) added once per order; paid 100% to Gold drivers or retained by the platform for Silver/Bronze drivers.',
      ),
      SettingsField(
        key: 'bronzeTierDeductionAmount',
        kind: SettingsFieldKind.number,
        labelAr: 'خصم الشارة البرونزية من المندوب لكل طلب',
        labelEn: 'Bronze Driver Deduction/Order',
        helpAr:
            'مبلغ ثابت (ج.م) يُخصم من أرباح المندوب البرونزي عن الطلب المكتمل وتحتفظ به المنصة.',
        helpEn:
            'Fixed amount (EGP) deducted from a Bronze driver\'s eligible order earnings and retained by the platform.',
      ),
      SettingsField(
        key: 'bronzeSupervisorDeductionAmount',
        kind: SettingsFieldKind.number,
        labelAr: 'خصم الشارة البرونزية من المشرف لكل طلب',
        labelEn: 'Bronze Supervisor Deduction/Order',
        helpAr:
            'مبلغ ثابت (ج.م) يُخصم من عمولة مشرف المندوب البرونزي عن الطلب المكتمل وتحتفظ به المنصة.',
        helpEn:
            'Fixed amount (EGP) deducted from the supervisor\'s commission on a Bronze driver\'s completed order.',
      ),
      SettingsField(
        key: 'driverSettlementOrderThreshold',
        kind: SettingsFieldKind.number,
        labelAr: 'عدد الطلبات قبل التسوية',
        labelEn: 'Settlement Order Threshold',
        helpAr:
            'بعد كام طلب، المندوب اللي عليه فلوس لازم يسوّي قبل ما يستلم طلبات '
            'جديدة. 0 يعني معطّل.',
        helpEn:
            'After this many orders, a driver who owes money must settle before '
            'receiving new orders. 0 disables it.',
      ),
      SettingsField(
        key: 'driverRankingAutoEvalEnabled',
        kind: SettingsFieldKind.toggle,
        groupAr: 'التصنيف الأسبوعي للمندوبين',
        groupEn: 'Weekly Driver Ranking',
        labelAr: 'تفعيل التقييم الأسبوعي التلقائي',
        labelEn: 'Enable Automatic Weekly Ranking Evaluation',
        helpAr:
            'تشغيل/إيقاف التقييم التلقائي لشارات المندوبين (ذهبية، فضية، برونزية) كل يوم جمعة بناءً على أداء الأسبوع المنتهي.',
        helpEn:
            'Enable/disable automatic Friday weekly badge evaluation (Gold, Silver, Bronze) based on the previous completed week.',
      ),
      SettingsField(
        key: 'driverRankingEvalTime',
        kind: SettingsFieldKind.text,
        groupAr: 'التصنيف الأسبوعي للمندوبين',
        groupEn: 'Weekly Driver Ranking',
        labelAr: 'وقت التقييم الأسبوعي يوم الجمعة (HH:mm)',
        labelEn: 'Friday Weekly Evaluation Time (HH:mm)',
        helpAr:
            'وقت تشغيل التقييم الأسبوعي يوم الجمعة بتوقيت القاهرة بصيغة 24 ساعة HH:mm (مثال: 00:05).',
        helpEn:
            'Friday evaluation time in Cairo timezone in 24-hour HH:mm format (e.g. 00:05).',
      ),
      SettingsField(
        key: 'driverRankingGoldThreshold',
        kind: SettingsFieldKind.number,
        groupAr: 'التصنيف الأسبوعي للمندوبين',
        groupEn: 'Weekly Driver Ranking',
        labelAr: 'الحد الأدنى للشارة الذهبية (%)',
        labelEn: 'Gold Tier Minimum Score (%)',
        helpAr:
            'النسبة المئوية الدنيا لاستحقاق الشارة الذهبية (افتراضياً 95%). يجب أن تكون أعلى من الفضية.',
        helpEn:
            'Minimum percentage score required for Gold tier (default 95%). Must be greater than Silver.',
      ),
      SettingsField(
        key: 'driverRankingSilverThreshold',
        kind: SettingsFieldKind.number,
        groupAr: 'التصنيف الأسبوعي للمندوبين',
        groupEn: 'Weekly Driver Ranking',
        labelAr: 'الحد الأدنى للشارة الفضية (%)',
        labelEn: 'Silver Tier Minimum Score (%)',
        helpAr:
            'النسبة المئوية الدنيا لاستحقاق الشارة الفضية (افتراضياً 85%). المندوبون تحت هذا الحد يحصلون على البرونزية.',
        helpEn:
            'Minimum percentage score required for Silver tier (default 85%). Drivers below this receive Bronze.',
      ),
    ],
  ),

  // ───────────────────────────────────────────────────────────── 7) Breaks
  SettingsSection(
    id: 'breaks',
    icon: LucideIcons.coffee,
    color: _breaksColor,
    titleAr: 'الاستراحات',
    titleEn: 'Breaks',
    descAr: 'استراحات المندوبين وحدودها',
    descEn: 'Driver breaks and limits',
    explainAr:
        'هنا بتظبط استراحات المندوب: مسموحة ولا لأ، ومدة أقصى إجمالية، وعددها، '
        'وأقصى مدة استراحة واحدة، ومهلة الموافقة.',
    explainEn:
        'Configure driver breaks: whether allowed, total duration cap, count '
        'cap, max single-break length and the approval expiry.',
    fields: [
      SettingsField(
        key: 'breaksEnabled',
        kind: SettingsFieldKind.toggle,
        labelAr: 'تشغيل الاستراحات',
        labelEn: 'Enable Breaks',
        helpAr:
            'لو مقفول، المندوب ميقدرش يطلب استراحة. (إيقاف استراحة شغّالة '
            'ممكن دايمًا).',
        helpEn:
            'If off, drivers cannot request breaks. (An active break can always '
            'be ended.)',
      ),
      SettingsField(
        key: 'maxBreakMinutesPerShift',
        kind: SettingsFieldKind.number,
        labelAr: 'أقصى دقايق استراحة في الوردية',
        labelEn: 'Max Break Minutes/Shift',
        helpAr: 'أقصى إجمالي دقايق استراحة في الوردية الواحدة.',
        helpEn: 'Maximum total break minutes per shift.',
      ),
      SettingsField(
        key: 'maxBreaksPerShift',
        kind: SettingsFieldKind.number,
        labelAr: 'أقصى عدد استراحات في الوردية',
        labelEn: 'Max Breaks/Shift',
        helpAr: 'أقصى عدد مرات الاستراحة في الوردية الواحدة.',
        helpEn: 'Maximum number of breaks per shift.',
      ),
      SettingsField(
        key: 'maxSingleBreakMinutes',
        kind: SettingsFieldKind.number,
        labelAr: 'أقصى مدة استراحة واحدة',
        labelEn: 'Max Single Break Minutes',
        helpAr: 'بعدها النظام بيقفل الاستراحة تلقائيًا.',
        helpEn: 'After this the system auto-ends the break.',
      ),
      SettingsField(
        key: 'pendingBreakExpiryMins',
        kind: SettingsFieldKind.number,
        labelAr: 'انتهاء صلاحية طلب الاستراحة',
        labelEn: 'Pending Break Expiry (min)',
        helpAr: 'بعد كام دقيقة طلب الاستراحة المعلّق يتم رفضه تلقائيًا.',
        helpEn: 'Minutes before a pending break request auto-rejects.',
      ),
    ],
  ),

  // ────────────────────────────────────────────────────────────── 8) App
  SettingsSection(
    id: 'app',
    icon: LucideIcons.smartphone,
    color: _appColor,
    titleAr: 'التطبيق والتحديث',
    titleEn: 'App & Updates',
    descAr: 'وضع الصيانة وإصدارات كل تطبيق',
    descEn: 'Maintenance mode and per-app versions',
    explainAr:
        'هنا بتظبط وضع الصيانة، وإصدارات كل تطبيق على حدة (العميل، السائق، المتجر والإدارة) '
        'مع رابط جوجل بلاي و App Store وخيار التحديث الإجباري. عند تفعيل التحديث الإجباري ورفع '
        'الإصدار يتم إيقاف النسخ الأقدم تلقائياً حتى يقوم المستخدم بالتحديث.',
    explainEn:
        'Configure maintenance mode and independent versions, store links, and force-update '
        'toggles for each app (Customer, Driver, Vendor Admin). When Force Update is enabled '
        'and you raise the version, users on older versions are immediately required to update.',
    fields: [
      SettingsField(
        key: 'isMaintenanceMode',
        kind: SettingsFieldKind.toggle,
        labelAr: 'وضع الصيانة',
        labelEn: 'Maintenance Mode',
        helpAr: 'لو مفعّل، التطبيق بيتقفل للصيانة على كل المستخدمين.',
        helpEn: 'If on, the app is closed for maintenance for all users.',
      ),

      // ─── Customer App (Android) ────────────────────────────────────────
      SettingsField(
        key: 'androidMinVersion',
        kind: SettingsFieldKind.text,
        groupAr: 'تطبيق العميل — أندرويد',
        groupEn: 'Customer App — Android',
        labelAr: 'أقل إصدار مسموح',
        labelEn: 'Min Version',
        helpAr: 'أقل إصدار مسموح لتطبيق العميل (مثال: 1.0.0).',
        helpEn: 'Minimum allowed version for the Customer App (e.g. 1.0.0).',
      ),
      SettingsField(
        key: 'androidLatestVersion',
        kind: SettingsFieldKind.text,
        groupAr: 'تطبيق العميل — أندرويد',
        groupEn: 'Customer App — Android',
        labelAr: 'أحدث إصدار متاح',
        labelEn: 'Latest Version',
        helpAr: 'أحدث إصدار على جوجل بلاي؛ عند زيادته مع التحديث الإجباري يُلزم الجميع بالتحديث فوراً.',
        helpEn: 'Latest Google Play version; raising it with Force Update blocks older builds immediately.',
      ),
      SettingsField(
        key: 'androidForceUpdate',
        kind: SettingsFieldKind.toggle,
        groupAr: 'تطبيق العميل — أندرويد',
        groupEn: 'Customer App — Android',
        labelAr: 'تحديث إجباري',
        labelEn: 'Force Update',
        helpAr: 'لو مفعّل، لا يمكن للعميل استخدام التطبيق قبل التحديث لأحدث إصدار.',
        helpEn: 'If on, customers on older versions cannot use the app until they update.',
      ),
      SettingsField(
        key: 'androidStoreUrl',
        kind: SettingsFieldKind.text,
        groupAr: 'تطبيق العميل — أندرويد',
        groupEn: 'Customer App — Android',
        labelAr: 'رابط Google Play',
        labelEn: 'Google Play URL',
        helpAr: 'رابط تطبيق العميل على متجر جوجل بلاي.',
        helpEn: 'Google Play link for the Customer App.',
      ),

      // ─── Customer App (iOS) ────────────────────────────────────────────
      SettingsField(
        key: 'iosMinVersion',
        kind: SettingsFieldKind.text,
        groupAr: 'تطبيق العميل — iOS',
        groupEn: 'Customer App — iOS',
        labelAr: 'أقل إصدار مسموح',
        labelEn: 'Min Version',
        helpAr: 'أقل إصدار مسموح لتطبيق العميل على iOS.',
        helpEn: 'Minimum allowed iOS version for the Customer App.',
      ),
      SettingsField(
        key: 'iosLatestVersion',
        kind: SettingsFieldKind.text,
        groupAr: 'تطبيق العميل — iOS',
        groupEn: 'Customer App — iOS',
        labelAr: 'أحدث إصدار متاح',
        labelEn: 'Latest Version',
        helpAr: 'أحدث إصدار لتطبيق العميل على App Store.',
        helpEn: 'Latest App Store version for the Customer App.',
      ),
      SettingsField(
        key: 'iosForceUpdate',
        kind: SettingsFieldKind.toggle,
        groupAr: 'تطبيق العميل — iOS',
        groupEn: 'Customer App — iOS',
        labelAr: 'تحديث إجباري',
        labelEn: 'Force Update',
        helpAr: 'لو مفعّل، يُلزم مستخدمو iOS بالتحديث قبل استخدام تطبيق العميل.',
        helpEn: 'If on, iOS users on older versions must update to use the Customer App.',
      ),
      SettingsField(
        key: 'iosStoreUrl',
        kind: SettingsFieldKind.text,
        groupAr: 'تطبيق العميل — iOS',
        groupEn: 'Customer App — iOS',
        labelAr: 'رابط App Store',
        labelEn: 'App Store URL',
        helpAr: 'رابط تطبيق العميل على متجر App Store.',
        helpEn: 'App Store link for the Customer App.',
      ),

      // ─── Driver App (Android) ──────────────────────────────────────────
      SettingsField(
        key: 'driverAndroidMinVersion',
        kind: SettingsFieldKind.text,
        groupAr: 'تطبيق السائق — أندرويد',
        groupEn: 'Driver App — Android',
        labelAr: 'أقل إصدار مسموح',
        labelEn: 'Min Version',
        helpAr: 'أقل إصدار مسموح لتطبيق السائق (مثال: 1.0.0).',
        helpEn: 'Minimum allowed version for the Driver App (e.g. 1.0.0).',
      ),
      SettingsField(
        key: 'driverAndroidLatestVersion',
        kind: SettingsFieldKind.text,
        groupAr: 'تطبيق السائق — أندرويد',
        groupEn: 'Driver App — Android',
        labelAr: 'أحدث إصدار متاح',
        labelEn: 'Latest Version',
        helpAr: 'أحدث إصدار لتطبيق السائق على جوجل بلاي.',
        helpEn: 'Latest Google Play version for the Driver App.',
      ),
      SettingsField(
        key: 'driverAndroidForceUpdate',
        kind: SettingsFieldKind.toggle,
        groupAr: 'تطبيق السائق — أندرويد',
        groupEn: 'Driver App — Android',
        labelAr: 'تحديث إجباري',
        labelEn: 'Force Update',
        helpAr: 'لو مفعّل، لا يمكن للسائق استخدام التطبيق قبل التحديث لأحدث إصدار.',
        helpEn: 'If on, drivers on older versions cannot use the app until they update.',
      ),
      SettingsField(
        key: 'driverAndroidStoreUrl',
        kind: SettingsFieldKind.text,
        groupAr: 'تطبيق السائق — أندرويد',
        groupEn: 'Driver App — Android',
        labelAr: 'رابط Google Play',
        labelEn: 'Google Play URL',
        helpAr: 'رابط تطبيق السائق على متجر جوجل بلاي.',
        helpEn: 'Google Play link for the Driver App.',
      ),

      // ─── Driver App (iOS) ──────────────────────────────────────────────
      SettingsField(
        key: 'driverIosMinVersion',
        kind: SettingsFieldKind.text,
        groupAr: 'تطبيق السائق — iOS',
        groupEn: 'Driver App — iOS',
        labelAr: 'أقل إصدار مسموح',
        labelEn: 'Min Version',
        helpAr: 'أقل إصدار مسموح لتطبيق السائق على iOS.',
        helpEn: 'Minimum allowed iOS version for the Driver App.',
      ),
      SettingsField(
        key: 'driverIosLatestVersion',
        kind: SettingsFieldKind.text,
        groupAr: 'تطبيق السائق — iOS',
        groupEn: 'Driver App — iOS',
        labelAr: 'أحدث إصدار متاح',
        labelEn: 'Latest Version',
        helpAr: 'أحدث إصدار لتطبيق السائق على App Store.',
        helpEn: 'Latest App Store version for the Driver App.',
      ),
      SettingsField(
        key: 'driverIosForceUpdate',
        kind: SettingsFieldKind.toggle,
        groupAr: 'تطبيق السائق — iOS',
        groupEn: 'Driver App — iOS',
        labelAr: 'تحديث إجباري',
        labelEn: 'Force Update',
        helpAr: 'لو مفعّل، يُلزم السائقون على iOS بالتحديث قبل استخدام التطبيق.',
        helpEn: 'If on, iOS drivers on older versions must update before using the app.',
      ),
      SettingsField(
        key: 'driverIosStoreUrl',
        kind: SettingsFieldKind.text,
        groupAr: 'تطبيق السائق — iOS',
        groupEn: 'Driver App — iOS',
        labelAr: 'رابط App Store',
        labelEn: 'App Store URL',
        helpAr: 'رابط تطبيق السائق على متجر App Store.',
        helpEn: 'App Store link for the Driver App.',
      ),

      // ─── Vendor Admin App (Android) ────────────────────────────────────
      SettingsField(
        key: 'vendorAndroidMinVersion',
        kind: SettingsFieldKind.text,
        groupAr: 'تطبيق المتجر والإدارة — أندرويد',
        groupEn: 'Vendor Admin App — Android',
        labelAr: 'أقل إصدار مسموح',
        labelEn: 'Min Version',
        helpAr: 'أقل إصدار مسموح لتطبيق المتجر والإدارة (مثال: 1.0.0).',
        helpEn: 'Minimum allowed version for the Vendor Admin App (e.g. 1.0.0).',
      ),
      SettingsField(
        key: 'vendorAndroidLatestVersion',
        kind: SettingsFieldKind.text,
        groupAr: 'تطبيق المتجر والإدارة — أندرويد',
        groupEn: 'Vendor Admin App — Android',
        labelAr: 'أحدث إصدار متاح',
        labelEn: 'Latest Version',
        helpAr: 'أحدث إصدار لتطبيق المتجر والإدارة على جوجل بلاي.',
        helpEn: 'Latest Google Play version for the Vendor Admin App.',
      ),
      SettingsField(
        key: 'vendorAndroidForceUpdate',
        kind: SettingsFieldKind.toggle,
        groupAr: 'تطبيق المتجر والإدارة — أندرويد',
        groupEn: 'Vendor Admin App — Android',
        labelAr: 'تحديث إجباري',
        labelEn: 'Force Update',
        helpAr: 'لو مفعّل، لا يمكن استخدام تطبيق المتجر والإدارة قبل التحديث لأحدث إصدار.',
        helpEn: 'If on, users on older Vendor Admin builds cannot use the app until they update.',
      ),
      SettingsField(
        key: 'vendorAndroidStoreUrl',
        kind: SettingsFieldKind.text,
        groupAr: 'تطبيق المتجر والإدارة — أندرويد',
        groupEn: 'Vendor Admin App — Android',
        labelAr: 'رابط Google Play',
        labelEn: 'Google Play URL',
        helpAr: 'رابط تطبيق المتجر والإدارة على متجر جوجل بلاي.',
        helpEn: 'Google Play link for the Vendor Admin App.',
      ),

      // ─── Vendor Admin App (iOS) ────────────────────────────────────────
      SettingsField(
        key: 'vendorIosMinVersion',
        kind: SettingsFieldKind.text,
        groupAr: 'تطبيق المتجر والإدارة — iOS',
        groupEn: 'Vendor Admin App — iOS',
        labelAr: 'أقل إصدار مسموح',
        labelEn: 'Min Version',
        helpAr: 'أقل إصدار مسموح لتطبيق المتجر والإدارة على iOS.',
        helpEn: 'Minimum allowed iOS version for the Vendor Admin App.',
      ),
      SettingsField(
        key: 'vendorIosLatestVersion',
        kind: SettingsFieldKind.text,
        groupAr: 'تطبيق المتجر والإدارة — iOS',
        groupEn: 'Vendor Admin App — iOS',
        labelAr: 'أحدث إصدار متاح',
        labelEn: 'Latest Version',
        helpAr: 'أحدث إصدار لتطبيق المتجر والإدارة على App Store.',
        helpEn: 'Latest App Store version for the Vendor Admin App.',
      ),
      SettingsField(
        key: 'vendorIosForceUpdate',
        kind: SettingsFieldKind.toggle,
        groupAr: 'تطبيق المتجر والإدارة — iOS',
        groupEn: 'Vendor Admin App — iOS',
        labelAr: 'تحديث إجباري',
        labelEn: 'Force Update',
        helpAr: 'لو مفعّل، يُلزم مستخدمو iOS بالتحديث قبل استخدام تطبيق المتجر والإدارة.',
        helpEn: 'If on, iOS users on older Vendor Admin builds must update before using the app.',
      ),
      SettingsField(
        key: 'vendorIosStoreUrl',
        kind: SettingsFieldKind.text,
        groupAr: 'تطبيق المتجر والإدارة — iOS',
        groupEn: 'Vendor Admin App — iOS',
        labelAr: 'رابط App Store',
        labelEn: 'App Store URL',
        helpAr: 'رابط تطبيق المتجر والإدارة على متجر App Store.',
        helpEn: 'App Store link for the Vendor Admin App.',
      ),
    ],
  ),

  // ───────────────────────────────────────────────────────── 9) Customer
  SettingsSection(
    id: 'customer',
    icon: LucideIcons.user,
    color: _customerColor,
    titleAr: 'سياسات العميل',
    titleEn: 'Customer Policies',
    descAr: 'حدود الطلبات وتأكيد OTP',
    descEn: 'Order limits and OTP',
    explainAr:
        'هنا بتحدد أقصى عدد طلبات نشطة للعميل، وهل لازم توصيل سابق قبل تعدد '
        'الطلبات، وإعدادات كود التحقق (OTP).',
    explainEn:
        'Set the maximum active orders per customer, whether a prior delivery is '
        'required before multiple orders, and the OTP settings.',
    fields: [
      SettingsField(
        key: 'maxActiveOrdersPerCustomer',
        kind: SettingsFieldKind.number,
        labelAr: 'أقصى عدد طلبات نشطة للعميل',
        labelEn: 'Max Active Orders',
        helpAr: 'أقصى عدد طلبات نشطة مسموح للعميل في نفس الوقت.',
        helpEn: 'Maximum active orders allowed per customer at once.',
      ),
      SettingsField(
        key: 'requirePriorDeliveryForMultipleOrders',
        kind: SettingsFieldKind.toggle,
        labelAr: 'اشتراط توصيل سابق لتعدد الطلبات',
        labelEn: 'Require Prior Delivery',
        helpAr: 'لو مفعّل، العميل لازم يكون عنده توصيل مُسلّم قبل تعدد الطلبات.',
        helpEn:
            'If on, a customer must have a delivered order before placing '
            'multiple orders.',
      ),
      SettingsField(
        key: 'maxOtpAttempts',
        kind: SettingsFieldKind.number,
        labelAr: 'أقصى محاولات كود التحقق',
        labelEn: 'Max OTP Attempts',
        helpAr: 'أقصى عدد محاولات قبل حظر مؤقت.',
        helpEn: 'Maximum attempts before a temporary block.',
      ),
      SettingsField(
        key: 'otpExpirySeconds',
        kind: SettingsFieldKind.number,
        labelAr: 'صلاحية كود التحقق (ثواني)',
        labelEn: 'OTP Expiry (sec)',
        helpAr: 'قد إيه كود التحقق فاضل صالح.',
        helpEn: 'How long the OTP stays valid.',
      ),
    ],
  ),

  // ──────────────────────────────────────────────────────────── 10) Assets
  SettingsSection(
    id: 'assets',
    icon: LucideIcons.image,
    color: _assetsColor,
    titleAr: 'الصور والأيقونات',
    titleEn: 'Images & Icons',
    descAr: 'الغلاف وبانر التوصيل وأيقونات المركبات',
    descEn: 'Cover, banner and vehicle icons',
    explainAr:
        'هنا بترفع الصور اللي بتظهر في تطبيق العميل: الغلاف الرئيسي، بانر '
        'التوصيل، وأيقونة كل نوع مركبة.',
    explainEn:
        'Upload the images shown in the customer app: the home cover, the '
        'delivery banner and each vehicle icon.',
    fields: [
      SettingsField(
        key: 'homeCoverUrl',
        kind: SettingsFieldKind.image,
        imageType: 'home-cover',
        wide: true,
        labelAr: 'صورة الغلاف الرئيسية',
        labelEn: 'Home Cover',
        helpAr: 'الصورة الكبيرة أعلى الصفحة الرئيسية.',
        helpEn: 'The large image at the top of the home screen.',
      ),
      SettingsField(
        key: 'bicycleIconUrl',
        kind: SettingsFieldKind.image,
        imageType: 'bicycle',
        labelAr: 'أيقونة دراجة',
        labelEn: 'Bicycle Icon',
        helpAr: 'أيقونة الدراجة الهوائية.',
        helpEn: 'The bicycle icon.',
      ),
      SettingsField(
        key: 'motorcycleIconUrl',
        kind: SettingsFieldKind.image,
        imageType: 'motorcycle',
        labelAr: 'أيقونة موتوسيكل',
        labelEn: 'Motorcycle Icon',
        helpAr: 'أيقونة الموتوسيكل.',
        helpEn: 'The motorcycle icon.',
      ),
      SettingsField(
        key: 'carIconUrl',
        kind: SettingsFieldKind.image,
        imageType: 'car',
        labelAr: 'أيقونة سيارة خاصة',
        labelEn: 'Private Car Icon',
        helpAr: 'أيقونة السيارة الخاصة.',
        helpEn: 'The private car icon.',
      ),
      SettingsField(
        key: 'minibusIconUrl',
        kind: SettingsFieldKind.image,
        imageType: 'minibus',
        labelAr: 'أيقونة سيارة ميكروباص',
        labelEn: 'Minibus Icon',
        helpAr: 'أيقونة الميكروباص.',
        helpEn: 'The minibus icon.',
      ),
      SettingsField(
        key: 'tukTukIconUrl',
        kind: SettingsFieldKind.image,
        imageType: 'tuk_tuk',
        labelAr: 'أيقونة توكتوك',
        labelEn: 'Tuk-tuk Icon',
        helpAr: 'أيقونة التوكتوك.',
        helpEn: 'The tuk-tuk icon.',
      ),
      SettingsField(
        key: 'motorTricycleIconUrl',
        kind: SettingsFieldKind.image,
        imageType: 'motor_tricycle',
        labelAr: 'أيقونة تروسيكل',
        labelEn: 'Tricycle Icon',
        helpAr: 'أيقونة التروسيكل.',
        helpEn: 'The tricycle icon.',
      ),
      SettingsField(
        key: 'quarterTruckIconUrl',
        kind: SettingsFieldKind.image,
        imageType: 'quarter_truck',
        labelAr: 'أيقونة شاحنة ربع نقل',
        labelEn: 'Quarter-ton Pickup Icon',
        helpAr: 'أيقونة شاحنة ربع نقل.',
        helpEn: 'The quarter-ton pickup truck icon.',
      ),
      SettingsField(
        key: 'halfTruckIconUrl',
        kind: SettingsFieldKind.image,
        imageType: 'half_truck',
        labelAr: 'أيقونة شاحنة نص نقل',
        labelEn: 'Half-ton Pickup Icon',
        helpAr: 'أيقونة شاحنة نص نقل.',
        helpEn: 'The half-ton pickup truck icon.',
      ),
      SettingsField(
        key: 'deliveryBannerIconUrl',
        kind: SettingsFieldKind.image,
        imageType: 'delivery-banner',
        wide: true,
        labelAr: 'بانر التوصيل',
        labelEn: 'Delivery Banner',
        helpAr: 'بانر قسم التوصيل.',
        helpEn: 'The delivery section banner.',
      ),
    ],
  ),

  // ─────────────────────────────────────────────────────────── 11) Support
  SettingsSection(
    id: 'support',
    icon: LucideIcons.helpCircle,
    color: _supportColor,
    titleAr: 'الدعم والقوانين',
    titleEn: 'Support & Legal',
    descAr: 'بيانات التواصل والروابط القانونية',
    descEn: 'Contact details and legal links',
    explainAr:
        'بيانات التواصل مع الدعم (إيميل/تليفون/واتساب) وروابط الشروط وسياسة '
        'الخصوصية.',
    explainEn:
        'Support contact details (email/phone/WhatsApp) and the terms & privacy '
        'links.',
    fields: [
      SettingsField(
        key: 'supportEmail',
        kind: SettingsFieldKind.text,
        labelAr: 'إيميل الدعم',
        labelEn: 'Support Email',
        helpAr: 'البريد الإلكتروني للدعم.',
        helpEn: 'The support email address.',
      ),
      SettingsField(
        key: 'supportPhone',
        kind: SettingsFieldKind.text,
        labelAr: 'تليفون الدعم',
        labelEn: 'Support Phone',
        helpAr: 'رقم تليفون الدعم.',
        helpEn: 'The support phone number.',
      ),
      SettingsField(
        key: 'supportWhatsapp',
        kind: SettingsFieldKind.text,
        labelAr: 'واتساب الدعم',
        labelEn: 'Support WhatsApp',
        helpAr: 'رقم واتساب الدعم.',
        helpEn: 'The support WhatsApp number.',
      ),
      SettingsField(
        key: 'termsUrl',
        kind: SettingsFieldKind.text,
        labelAr: 'رابط الشروط والأحكام',
        labelEn: 'Terms URL',
        helpAr: 'رابط صفحة الشروط والأحكام.',
        helpEn: 'The terms & conditions page link.',
      ),
      SettingsField(
        key: 'privacyUrl',
        kind: SettingsFieldKind.text,
        labelAr: 'رابط سياسة الخصوصية',
        labelEn: 'Privacy URL',
        helpAr: 'رابط صفحة سياسة الخصوصية.',
        helpEn: 'The privacy policy page link.',
      ),
    ],
  ),

  // ────────────────────────────────────────────────────────── 12) Retention
  SettingsSection(
    id: 'retention',
    icon: LucideIcons.database,
    color: _retentionColor,
    titleAr: 'الاحتفاظ بالبيانات',
    titleEn: 'Data Retention',
    descAr: 'مدة الاحتفاظ بالبيانات بالأيام',
    descEn: 'How long data is kept (days)',
    explainAr:
        'هنا بتحدد مدة الاحتفاظ بكل نوع بيانات بالأيام، وبعدها بيتم حذفها '
        'تلقائيًا.',
    explainEn:
        'Set how many days each kind of data is kept before it is deleted '
        'automatically.',
    fields: [
      SettingsField(
        key: 'retentionOrdersDays',
        kind: SettingsFieldKind.number,
        labelAr: 'مدة حفظ الطلبات',
        labelEn: 'Orders Retention (days)',
        helpAr: 'بعد كام يوم تتشال الطلبات القديمة.',
        helpEn: 'Days before old orders are hard-deleted.',
      ),
      SettingsField(
        key: 'retentionArchivedChatsDays',
        kind: SettingsFieldKind.number,
        labelAr: 'مدة حفظ الشاتات',
        labelEn: 'Archived Chats Retention (days)',
        helpAr: 'بعد كام يوم تتشال المحادثات المؤرشفة.',
        helpEn: 'Days before archived chats are hard-deleted.',
      ),
      SettingsField(
        key: 'retentionNotificationsDays',
        kind: SettingsFieldKind.number,
        labelAr: 'مدة حفظ الإشعارات',
        labelEn: 'Notifications Retention (days)',
        helpAr: 'بعد كام يوم تتشال الإشعارات القديمة.',
        helpEn: 'Days before old notifications are hard-deleted.',
      ),
      SettingsField(
        key: 'retentionExpiredSessionsDays',
        kind: SettingsFieldKind.number,
        labelAr: 'مدة حفظ الجلسات المنتهية',
        labelEn: 'Sessions Retention (days)',
        helpAr: 'بعد انتهاء الجلسة بكام يوم تتشال.',
        helpEn: 'Days after expiry before sessions are hard-deleted.',
      ),
      SettingsField(
        key: 'retentionAuditLogsDays',
        kind: SettingsFieldKind.number,
        labelAr: 'مدة حفظ سجل التغييرات',
        labelEn: 'Audit Logs Retention (days)',
        helpAr: 'بعد كام يوم تتشال سجلات التغييرات.',
        helpEn: 'Days before audit logs are hard-deleted.',
      ),
      SettingsField(
        key: 'retentionAbandonedCartsDays',
        kind: SettingsFieldKind.number,
        labelAr: 'مدة حفظ السلات المتروكة',
        labelEn: 'Abandoned Carts Retention (days)',
        helpAr: 'بعد كام يوم تتشال السلات المتروكة.',
        helpEn: 'Days before abandoned carts are hard-deleted.',
      ),
      SettingsField(
        key: 'retentionWalletTransactionsDays',
        kind: SettingsFieldKind.number,
        labelAr: 'مدة حفظ حركات المحفظة',
        labelEn: 'Wallet Transactions Retention (days)',
        helpAr: 'بعد كام يوم تتشال حركات المحفظة.',
        helpEn: 'Days before wallet transactions are hard-deleted.',
      ),
      SettingsField(
        key: 'retentionStatisticsDays',
        kind: SettingsFieldKind.number,
        labelAr: 'مدة حفظ الإحصائيات',
        labelEn: 'Statistics Retention (days)',
        helpAr: 'بعد كام يوم تتشال الإحصائيات.',
        helpEn: 'Days before statistics are hard-deleted.',
      ),
      SettingsField(
        key: 'retentionPaymentReceiptsDays',
        kind: SettingsFieldKind.number,
        labelAr: 'مدة حفظ إيصالات الدفع',
        labelEn: 'Payment Receipts Retention (days)',
        helpAr: 'أيام الاحتفاظ بصور إيصالات المحافظ بعد تسوية الطلب.',
        helpEn: 'Days after order settlement before payment receipt photos are deleted.',
      ),
      SettingsField(
        key: 'retentionShiftStartPhotosDays',
        kind: SettingsFieldKind.number,
        labelAr: 'مدة حفظ صور بدء الوردية',
        labelEn: 'Shift Start Photos Retention (days)',
        helpAr: 'أيام الاحتفاظ بصورة بدء وردية السائق بعد انتهائها.',
        helpEn: 'Days after a shift ends before its start selfie photo is deleted.',
      ),
      SettingsField(
        key: 'retentionPickupPhotosDays',
        kind: SettingsFieldKind.number,
        labelAr: 'مدة حفظ صور الاستلام',
        labelEn: 'Pickup Proof Photos Retention (days)',
        helpAr: 'أيام الاحتفاظ بصورة استلام الطلب بعد التسوية.',
        helpEn: 'Days after order settlement before pickup proof photos are deleted.',
      ),
      SettingsField(
        key: 'retentionDeliveryPhotosDays',
        kind: SettingsFieldKind.number,
        labelAr: 'مدة حفظ صور التسليم',
        labelEn: 'Delivery Proof Photos Retention (days)',
        helpAr: 'أيام الاحتفاظ بصورة تسليم الطلب بعد التسوية.',
        helpEn: 'Days after order settlement before delivery proof photos are deleted.',
      ),
    ],
  ),
];
