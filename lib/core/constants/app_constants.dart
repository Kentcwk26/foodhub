abstract final class AppConstants {
  static const currencyCode = 'MYR';
  static const currencySymbol = 'RM';
  static const reviewWindow = Duration(minutes: 5);
  static const maxCustomerQuantity = 20;
  static const maxImageBytes = 5 * 1024 * 1024;
  static const maxVideoBytes = 25 * 1024 * 1024;
  static const aiAppName = 'theais';
  static const customerRoutePrefix = '/q';

  static const customerWebBaseUrl = String.fromEnvironment(
    'CUSTOMER_WEB_BASE_URL',
    defaultValue: 'https://foodhub-da782.web.app',
  );
}
