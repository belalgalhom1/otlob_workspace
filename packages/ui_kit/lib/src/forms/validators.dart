class FormValidators {
  static String? validateEmail(String? value, {bool isArabic = false}) {
    if (value == null || value.isEmpty) {
      return isArabic ? 'البريد الإلكتروني مطلوب.' : 'Email is required.';
    }
    final regex = RegExp(r'^[\w-\.]+@([\w-]+\.)+[\w-]{2,4}$');
    if (!regex.hasMatch(value)) {
      return isArabic
          ? 'يرجى إدخال عنوان بريد إلكتروني صحيح.'
          : 'Please enter a valid email address.';
    }
    return null;
  }

  static String? validatePassword(String? value, {bool isArabic = false}) {
    if (value == null || value.isEmpty) {
      return isArabic ? 'كلمة المرور مطلوبة.' : 'Password is required.';
    }
    if (value.length < 6) {
      return isArabic
          ? 'يجب ألا تقل كلمة المرور عن 6 أحرف.'
          : 'Password must be at least 6 characters.';
    }
    return null;
  }

  static String? validatePhone(String? value, {bool isArabic = false}) {
    if (value == null || value.isEmpty) {
      return isArabic ? 'رقم الهاتف مطلوب.' : 'Phone number is required.';
    }
    // Basic regex for digits, typically used alongside intl_phone_field
    final regex = RegExp(r'^\+?[0-9]{10,14}$');
    if (!regex.hasMatch(value)) {
      return isArabic
          ? 'يرجى إدخال رقم هاتف صحيح.'
          : 'Please enter a valid phone number.';
    }
    return null;
  }

  static String? validateRequired(
    String? value,
    String fieldName, {
    bool isArabic = false,
  }) {
    if (value == null || value.trim().isEmpty) {
      return isArabic ? 'حقل $fieldName مطلوب.' : '$fieldName is required.';
    }
    return null;
  }
}
