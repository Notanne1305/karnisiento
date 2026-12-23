import 'package:flutter/material.dart';
import 'package:karnisiento/screens/auth/forgot_password_screen.dart';
import 'package:karnisiento/screens/auth/login_screen.dart';
import 'package:karnisiento/screens/auth/register_screen.dart';
import 'package:karnisiento/screens/home/home_screen.dart';
import 'package:karnisiento/screens/inventory/add_inventory_screen.dart';
import 'package:karnisiento/screens/inventory/archived_inventory_screen.dart';
import 'package:karnisiento/screens/more/archived_screen.dart';
import 'package:karnisiento/screens/inventory/inventory_screen.dart';
import 'package:karnisiento/services/inventory_stock_provider.dart';
import 'package:karnisiento/screens/inventory/live_pig_screen.dart';
import 'package:karnisiento/screens/inventory/butchered_meat_screen.dart';
import 'package:karnisiento/screens/sales/pos_screen.dart';
import 'package:karnisiento/screens/sales/receipt_screen.dart';
import 'package:karnisiento/screens/sales/transaction_history_screen.dart';
import 'package:karnisiento/screens/customers/add_customer_screen.dart';
import 'package:karnisiento/screens/customers/customer_details_screen.dart';
import 'package:karnisiento/screens/customers/customer_list_screen.dart';
import 'package:karnisiento/models/customer.dart';
import 'package:karnisiento/screens/customers/record_payment_screen.dart';
import 'package:karnisiento/screens/reports/reports_screen.dart';
import 'package:karnisiento/screens/products/products_screen.dart';
import 'package:karnisiento/screens/settings/settings_screen.dart';
import 'package:karnisiento/screens/settings/pricing_screen.dart';
import 'package:karnisiento/screens/suppliers/supplier_list_screen.dart';
import 'package:karnisiento/screens/suppliers/add_supplier_screen.dart';
import 'package:karnisiento/screens/suppliers/supplier_details_screen.dart';
import 'package:karnisiento/screens/slaughter/slaughter_details_screen.dart';
import 'package:karnisiento/screens/slaughter/meat_yield_screen.dart';
import 'package:karnisiento/screens/slaughter/set_prices_screen.dart';
import 'package:karnisiento/models/live_pig_registration.dart';
import 'package:karnisiento/models/transaction.dart';

/// Named route definitions and route generator for KarniSiento.
class AppRoutes {
  AppRoutes._();

  static const String login = '/login';
  static const String forgotPassword = '/forgot-password';
  static const String register = '/register';
  static const String home = '/home';
  static const String addInventory = '/add-inventory';
  static const String inventory = '/inventory';
  static const String archivedInventory = '/archived-inventory';
  static const String archived = '/archived';
  static const String livePig = '/live-pig';
  static const String butcheredMeat = '/butchered-meat';
  static const String pos = '/pos';
  static const String receipt = '/receipt';
  static const String transactionHistory = '/transactions';
  static const String addCustomer = '/add-customer';
  static const String customerDetails = '/customer-details';
  static const String recordPayment = '/record-payment';
  static const String settings = '/settings';
  static const String pricing = '/pricing';
  static const String reports = '/reports';
  static const String products = '/products';
  static const String suppliers = '/suppliers';
  static const String addSupplier = '/add-supplier';
  static const String supplierDetails = '/supplier-details';
  static const String slaughterDetails = '/slaughter-details';
  static const String meatYield = '/meat-yield';
  static const String setPrices = '/set-prices';
  static const String profile = '/profile';

  static Route<dynamic> onGenerateRoute(RouteSettings routeSettings) {
    switch (routeSettings.name) {
      case login:
        return MaterialPageRoute(
          settings: routeSettings,
          builder: (_) => const LoginScreen(),
        );
      case forgotPassword:
        final initialEmail = routeSettings.arguments as String?;
        return MaterialPageRoute(
          settings: routeSettings,
          builder: (_) => ForgotPasswordScreen(initialEmail: initialEmail),
        );
      case register:
        return MaterialPageRoute(
          settings: routeSettings,
          builder: (_) => const RegisterScreen(),
        );
      case home:
        final initialIndex = routeSettings.arguments is int
            ? routeSettings.arguments as int
            : HomeScreen.homeTab;
        return MaterialPageRoute(
          settings: routeSettings,
          builder: (_) => HomeScreen(initialIndex: initialIndex),
        );
      case addInventory:
        final supplierId = routeSettings.arguments;
        return MaterialPageRoute(
          settings: routeSettings,
          builder: (_) => AddInventoryScreen(
            initialSupplierId: supplierId is String ? supplierId : null,
          ),
        );
      case inventory:
        final arguments = routeSettings.arguments;
        return MaterialPageRoute(
          settings: routeSettings,
          builder: (_) => InventoryScreen(
            arguments: arguments is InventoryArguments ? arguments : null,
          ),
        );
      case archivedInventory:
        return MaterialPageRoute(
          settings: routeSettings,
          builder: (_) => const ArchivedInventoryScreen(),
        );
      case archived:
        return MaterialPageRoute(
          settings: routeSettings,
          builder: (_) => const ArchivedScreen(),
        );
      case reports:
        return MaterialPageRoute(
          settings: routeSettings,
          builder: (_) => const ReportsScreen(),
        );
      case products:
        return MaterialPageRoute(
          settings: routeSettings,
          builder: (_) => const ProductsScreen(),
        );
      case livePig:
        final registration = routeSettings.arguments;
        return MaterialPageRoute(
          settings: routeSettings,
          builder: (_) => LivePigScreen(
            initialRegistration: registration is LivePigRegistration
                ? registration
                : null,
            initialSupplierId: registration is String ? registration : null,
          ),
        );
      case butcheredMeat:
        final supplierId = routeSettings.arguments;
        return MaterialPageRoute(
          settings: routeSettings,
          builder: (_) => ButcheredMeatScreen(
            initialSupplierId: supplierId is String ? supplierId : null,
          ),
        );
      case pos:
        return MaterialPageRoute(
          settings: routeSettings,
          builder: (_) => const PosScreen(),
        );
      case receipt:
        final receipt = routeSettings.arguments;
        return MaterialPageRoute(
          settings: routeSettings,
          builder: (_) =>
              ReceiptScreen(receipt: receipt is SaleReceipt ? receipt : null),
        );
      case transactionHistory:
        return MaterialPageRoute(
          settings: routeSettings,
          builder: (_) => const TransactionHistoryScreen(),
        );
      case addCustomer:
        return MaterialPageRoute(
          settings: routeSettings,
          builder: (_) => const AddCustomerScreen(),
        );
      case customerDetails:
        final customer = routeSettings.arguments;
        return MaterialPageRoute(
          settings: routeSettings,
          builder: (_) => customer is Customer
              ? CustomerDetailsScreen(customer: customer)
              : const CustomerListScreen(),
        );
      case recordPayment:
        return MaterialPageRoute(
          settings: routeSettings,
          builder: (_) => const RecordPaymentScreen(),
        );
      case settings:
        return MaterialPageRoute(
          settings: routeSettings,
          builder: (_) => const SettingsScreen(),
        );
      case pricing:
        return MaterialPageRoute(
          settings: routeSettings,
          builder: (_) => const PricingScreen(),
        );
      case suppliers:
        return MaterialPageRoute(
          settings: routeSettings,
          builder: (_) => const SupplierListScreen(),
        );
      case addSupplier:
        return MaterialPageRoute(
          settings: routeSettings,
          builder: (_) => const AddSupplierScreen(),
        );
      case supplierDetails:
        final supplierId = routeSettings.arguments;
        return MaterialPageRoute(
          settings: routeSettings,
          builder: (_) => SupplierDetailsScreen(
            supplierId: supplierId is String ? supplierId : null,
          ),
        );
      case slaughterDetails:
        return MaterialPageRoute(
          settings: routeSettings,
          builder: (_) => const SlaughterDetailsScreen(),
        );
      case meatYield:
        return MaterialPageRoute(
          settings: routeSettings,
          builder: (_) => const MeatYieldScreen(),
        );
      case setPrices:
        return MaterialPageRoute(
          settings: routeSettings,
          builder: (_) => const SetPricesScreen(),
        );
      case profile:
        return MaterialPageRoute(
          settings: routeSettings,
          builder: (_) => const SettingsScreen(showProfile: true),
        );
      default:
        return MaterialPageRoute(
          settings: routeSettings,
          builder: (_) => const LoginScreen(),
        );
    }
  }
}
